import { pool } from './config/database.js';
import { login, logout, getCurrentUser } from './controllers/auth_controller.js';
import { getResources, createResource, updateResource, deleteResource } from './controllers/resource_controller.js';
import { authenticate } from './middleware/authenticate.js';
import { authorizeResource } from './middleware/authorize.js';
import { InputError } from './models/resource_model.js';
import { getWorkflowRequests, createWorkflowRequest, reviewWorkflowRequest, deleteWorkflowRequest, checkoutWorkflowRequest, returnWorkflowRequest } from './controllers/workflow_request_controller.js';

const baseHeaders = {
  'Cache-Control': 'no-store',
  'X-Content-Type-Options': 'nosniff',
  'Vary': 'Origin',
  'Access-Control-Allow-Methods': 'GET, POST, PATCH, DELETE, OPTIONS',
  'Access-Control-Allow-Headers': 'authorization, apikey, content-type',
};
const handlers = { GET: getResources, POST: createResource, PATCH: updateResource, DELETE: deleteResource };

async function json(request: Request) {
  const reader = request.body?.getReader();
  if (!reader) return {};
  const decoder = new TextDecoder();
  let content = '';
  let size = 0;
  while (true) {
    const { value, done } = await reader.read();
    if (done) break;
    size += value.byteLength;
    if (size > 32768) {
      await reader.cancel();
      throw new InputError('La solicitud es demasiado grande.', 413);
    }
    content += decoder.decode(value, { stream: true });
  }
  try {
    const body = JSON.parse(content + decoder.decode());
    if (!body || Array.isArray(body) || typeof body !== 'object') throw new Error();
    return body;
  } catch {
    throw new InputError('La solicitud debe contener un objeto JSON válido.');
  }
}

async function limitLogin(request: Request) {
  const address = (request.headers.get('cf-connecting-ip') ?? 'unknown').slice(0, 64);
  const result = await pool.query(`
    INSERT INTO login_windows (bucket, window_started, attempts)
    VALUES ('global', date_trunc('minute', now()), 1),
           ('ip:' || $1, date_trunc('minute', now()), 1)
    ON CONFLICT (bucket) DO UPDATE
    SET attempts = CASE WHEN login_windows.window_started = excluded.window_started
                         THEN least(login_windows.attempts + 1, 1000) ELSE 1 END,
        window_started = excluded.window_started
    RETURNING bucket, attempts
  `, [address]);
  if (result.rows.some(row => row.attempts > (row.bucket === 'global' ? 90 : 12))) {
    throw new InputError('Demasiados intentos. Vuelve a intentarlo en un minuto.', 429);
  }
}

Deno.serve(async (request) => {
  const { method } = request;
  const origin = request.headers.get('Origin');
  const allowedOrigins = (Deno.env.get('CORS_ORIGIN') ?? 'https://manten-web.onrender.com')
    .split(',').map(value => value.trim());
  const headers = new Headers(baseHeaders);
  const respond = (value: unknown, status = 200) => Response.json(value, { status, headers });
  if (origin && !allowedOrigins.includes(origin)) return respond({ error: 'Origen no autorizado.' }, 403);
  if (origin) headers.set('Access-Control-Allow-Origin', origin);
  if (method === 'OPTIONS') return new Response(null, { status: 204, headers });
  const path = new URL(request.url).pathname.replace(/^\/(?:functions\/v1\/)?manten(?=\/|$)/, '');
  let response: Response | undefined;
  let status = 200;
  const req = { method, params: {}, body: undefined, get: (name: string) => request.headers.get(name) };
  const res = {
    status(code: number) { status = code; return res; },
    set() { return res; },
    json(value: unknown) { response = respond(value, status); return response; },
    end() { response = new Response(null, { status, headers }); return response; },
  };
  const next = (error?: unknown) => { if (error) throw error; };
  try {
    if (path === '/health' && method === 'GET') {
      await pool.query('SELECT 1 FROM machine_overview LIMIT 0');
      return respond({ status: 'ok', database: 'connected' });
    }
    if (path === '/auth/login' && method === 'POST') {
      await limitLogin(request);
      Object.assign(req, { body: await json(request) });
      await login(req, res, next);
    } else {
      await authenticate(req, res, next);
      if (response) return response;
      if (path === '/auth/me' && method === 'GET') return getCurrentUser(req, res);
      if (path === '/auth/logout' && method === 'POST') return await logout(req, res, next);
      const workflowMatch = /^\/workflowRequests(?:\/([A-Za-z0-9-]+))?$/.exec(path);
      if (workflowMatch) {
        const id = workflowMatch[1];
        if (method === 'GET' && !id) return await getWorkflowRequests(req, res, next);
        if (method === 'POST' && !id) {
          Object.assign(req, { body: await json(request) });
          return await createWorkflowRequest(req, res, next);
        }
        if (method === 'PATCH' && id) {
          Object.assign(req, { params: { id }, body: await json(request) });
          return await reviewWorkflowRequest(req, res, next);
        }
        if (method === 'DELETE' && id) {
          Object.assign(req, { params: { id } });
          return await deleteWorkflowRequest(req, res, next);
        }
        return respond({ error: 'Método no permitido para solicitudes.' }, 405);
      }
      const machineUseMatch = /^\/workflowRequests\/([A-Za-z0-9-]+)\/(checkout|return)$/.exec(path);
      if (machineUseMatch && method === 'POST') {
        Object.assign(req, { params: { id: machineUseMatch[1] } });
        return machineUseMatch[2] === 'checkout'
          ? await checkoutWorkflowRequest(req, res, next)
          : await returnWorkflowRequest(req, res, next);
      }
      const match = /^\/([A-Za-z]+)(?:\/([A-Za-z0-9-]+))?$/.exec(path);
      const hasId = method === 'PATCH' || method === 'DELETE';
      if (!match || !Object.hasOwn(handlers, method) || !!match[2] !== hasId) {
        return respond({ error: 'Ruta no encontrada.' }, 404);
      }
      Object.assign(req, {
        params: { resource: match[1], id: match[2] },
        body: method === 'POST' || method === 'PATCH' ? await json(request) : undefined,
      });
      authorizeResource(req, res, next);
      await handlers[method as keyof typeof handlers](req, res, next);
    }
    return response ?? respond({ error: 'Ruta no encontrada.' }, 404);
  } catch (error) {
    if (error instanceof InputError) return respond({ error: error.message }, error.statusCode);
    const code = (error as { code?: string }).code;
    if (code === 'P0001') return respond({ error: (error as Error).message }, 409);
    if (code === '23505' && (error as { constraint?: string }).constraint === 'one_open_downtime_per_machine') {
      return respond({ error: 'Esta máquina ya tiene una parada abierta.' }, 409);
    }
    if (code === '23505' && (error as { constraint?: string }).constraint === 'one_active_machine_shift_reservation') {
      return respond({ error: 'La máquina ya tiene una reserva pendiente de devolución.' }, 409);
    }
    if (code === '23505') return respond({ error: 'Ya existe un registro con ese código o usuario.' }, 409);
    if (code === '40P01' || code === '40001') return respond({ error: 'El registro cambió durante la operación. Actualiza y vuelve a intentar.' }, 409);
    if (code === '23503') return respond({ error: 'El registro está relacionado con otros datos.' }, 409);
    if (code === '23514' || code === '22P02') return respond({ error: 'Los datos no cumplen las reglas del registro.' }, 400);
    console.error('Error de MANTEN:', code ?? 'interno');
    return respond({ error: 'Error interno del servidor.' }, 500);
  }
});
