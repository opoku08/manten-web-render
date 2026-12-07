import { pool } from '../config/database.js';
import { InputError, isUuid } from '../models/resource_model.js';

const uuid = (value) => isUuid(value);
const text = (value, max = 500) => typeof value === 'string' ? value.trim().slice(0, max) : '';

function limaShiftTime(date) {
  const parts = Object.fromEntries(new Intl.DateTimeFormat('en-US', {
    timeZone: 'America/Lima',
    weekday: 'short',
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
    hour: '2-digit',
    minute: '2-digit',
    hourCycle: 'h23',
  }).formatToParts(date).map(({ type, value }) => [type, value]));
  return {
    day: parts.year + '-' + parts.month + '-' + parts.day,
    weekday: parts.weekday,
    minutes: Number(parts.hour) * 60 + Number(parts.minute),
  };
}

export async function getWorkflowRequests(req, res, next) {
  try {
    const { id, role } = req.user;
    const result = await pool.query(`
      SELECT r.id, r.requester_id, r.requester_role, r.request_kind, r.request_type,
        r.work_id, r.current_machine_id, r.requested_machine_id, r.subject,
        r.justification, r.status, r.response, r.reviewed_by, r.created_at,
        r.reviewed_at, u.name AS requester_name, w.code AS work_code,
        w.name AS work_name, cm.code AS current_machine_code,
        cm.name AS current_machine_name, nm.code AS requested_machine_code,
        nm.name AS requested_machine_name, reviewer.name AS reviewer_name,
        r.shift_name, r.scheduled_start, r.scheduled_end,
        r.checked_out_at, r.returned_at
      FROM workflow_requests r
      JOIN users u ON u.id = r.requester_id
      LEFT JOIN works w ON w.id = r.work_id
      LEFT JOIN machines cm ON cm.id = r.current_machine_id
      LEFT JOIN machines nm ON nm.id = r.requested_machine_id
      LEFT JOIN users reviewer ON reviewer.id = r.reviewed_by
      WHERE $1 = 'Administrador'
         OR r.requester_id = $2
         OR ($1 = 'Ingeniero' AND r.request_kind = 'machine'
             AND w.engineer_id = $2)
      ORDER BY r.created_at DESC
      LIMIT 300
    `, [role, id]);
    return res.json({ data: result.rows });
  } catch (error) { return next(error); }
}

export async function createWorkflowRequest(req, res, next) {
  try {
    const body = req.body ?? {};
    const kind = req.user.role === 'Operador' ? 'machine'
      : req.user.role === 'Ingeniero' ? 'administrative' : text(body.requestKind, 20);
    if (!['machine', 'administrative'].includes(kind)) throw new InputError('Tipo de solicitud no permitido.', 403);
    const justification = text(body.justification, 1000);
    if (justification.length < 12) throw new InputError('Explica el motivo de la solicitud (mínimo 12 caracteres).');
    let values;
    if (kind === 'machine') {
      if (req.user.role !== 'Operador') throw new InputError('Solo el operario puede crear solicitudes de maquinaria.', 403);
      const type = text(body.requestType, 30);
      const workId = body.workId;
      const currentMachineId = body.currentMachineId || null;
      const requestedMachineId = body.requestedMachineId || null;
      const shiftName = body.shiftName ? text(body.shiftName, 20) : null;
      const scheduledStart = body.scheduledStart ? new Date(body.scheduledStart) : null;
      const scheduledEnd = body.scheduledEnd ? new Date(body.scheduledEnd) : null;
      if (!['additional', 'replacement', 'return'].includes(type)) throw new InputError('Selecciona el tipo de solicitud.');
      if (!uuid(workId)) throw new InputError('Selecciona una obra válida.');
      if (type === 'return' && !uuid(currentMachineId)) throw new InputError('Selecciona la máquina que deseas devolver.');
      if (type !== 'return' && !uuid(requestedMachineId)) throw new InputError('Selecciona una máquina operativa.');
      if (type === 'replacement' && !uuid(currentMachineId)) throw new InputError('Selecciona la máquina que deseas cambiar.');
      if (type !== 'return') {
        if (!['mañana', 'tarde'].includes(shiftName) ||
            !scheduledStart || !Number.isFinite(scheduledStart.getTime()) ||
            !scheduledEnd || !Number.isFinite(scheduledEnd.getTime()) ||
            scheduledEnd <= scheduledStart) {
          throw new InputError('Selecciona mañana o tarde y un horario válido.');
        }
        const start = limaShiftTime(scheduledStart);
        const end = limaShiftTime(scheduledEnd);
        const [windowStart, windowEnd] = shiftName === 'mañana' ? [420, 720] : [720, 1020];
        if (start.weekday === 'Sun' || start.day !== end.day ||
            start.minutes < windowStart || end.minutes > windowEnd) {
          throw new InputError(shiftName === 'mañana'
            ? 'El turno mañana es de lunes a sábado, entre 07:00 y 12:00.'
            : 'El turno tarde es de lunes a sábado, entre 12:00 y 17:00.');
        }
        if (scheduledEnd <= new Date()) throw new InputError('El horario de la reserva ya terminó.');
      }
      const work = await pool.query(`
        SELECT w.id FROM works w
        JOIN work_assignments a ON a.work_id = w.id AND a.user_id = $2
        WHERE w.id = $1 AND w.status IN ('En ejecución', 'Programada')
        LIMIT 1
      `, [workId, req.user.id]);
      if (!work.rows.length) throw new InputError('La obra no está asignada a tu usuario o no está disponible.', 403);
      if (currentMachineId) {
        const current = await pool.query('SELECT id FROM machines WHERE id = $1 AND work_id = $2 FOR UPDATE', [currentMachineId, workId]);
        if (!current.rows.length) throw new InputError('La máquina actual no pertenece a la obra seleccionada.');
      }
      if (requestedMachineId) {
        const requested = await pool.query("SELECT id FROM machines WHERE id = $1 AND status = 'Operativa' FOR UPDATE", [requestedMachineId]);
        if (!requested.rows.length) throw new InputError('La máquina solicitada ya no está operativa.', 409);
        const active = await pool.query(`SELECT id FROM workflow_requests
          WHERE requested_machine_id = $1 AND request_kind = 'machine'
            AND request_type IN ('additional','replacement')
            AND status IN ('pending','approved','checked_out') LIMIT 1`, [requestedMachineId]);
        if (active.rows.length) throw new InputError('La máquina ya tiene una reserva pendiente de devolución.', 409);
      }
      values = [req.user.id, req.user.role, kind, type, workId, currentMachineId, requestedMachineId, null, justification,
        shiftName, scheduledStart?.toISOString() ?? null, scheduledEnd?.toISOString() ?? null];
    } else {
      if (req.user.role !== 'Ingeniero') throw new InputError('Solo el ingeniero puede enviar solicitudes administrativas.', 403);
      const requestType = text(body.requestType, 40);
      const subject = text(body.subject, 140);
      if (!['create', 'modify', 'delete', 'other'].includes(requestType)) throw new InputError('Selecciona qué necesitas solicitar.');
      if (subject.length < 4) throw new InputError('Describe brevemente qué necesitas.');
      values = [req.user.id, req.user.role, kind, requestType, null, null, null, subject, justification, null, null, null];
    }
    const result = await pool.query(`
      INSERT INTO workflow_requests
        (requester_id, requester_role, request_kind, request_type, work_id,
         current_machine_id, requested_machine_id, subject, justification,
         shift_name, scheduled_start, scheduled_end)
      VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12)
      RETURNING *
    `, values, req.user.username);
    return res.status(201).json({ data: result.rows[0] });
  } catch (error) { return next(error); }
}

export async function reviewWorkflowRequest(req, res, next) {
  const db = await pool.connect();
  try {
    const { id } = req.params;
    if (!uuid(id)) throw new InputError('El identificador no es válido.');
    const status = text(req.body?.status, 20);
    const response = text(req.body?.response, 1000);
    if (!['approved', 'rejected', 'fulfilled'].includes(status)) throw new InputError('Selecciona una resolución válida.');
    if (response.length < 3) throw new InputError('Escribe una respuesta antes de resolver la solicitud.');
    await db.query('BEGIN');
    const selected = await db.query('SELECT * FROM workflow_requests WHERE id = $1 FOR UPDATE', [id]);
    const request = selected.rows[0];
    if (!request) throw new InputError('La solicitud ya no existe.', 404);
    if (request.status !== 'pending' && !(req.user.role === 'Administrador' && request.request_kind === 'administrative' && request.status === 'approved' && status === 'fulfilled')) {
      throw new InputError('La solicitud ya fue atendida.');
    }
    if (req.user.role === 'Ingeniero') {
      if (request.request_kind !== 'machine') throw new InputError('No puedes resolver solicitudes administrativas.', 403);
      const owner = await db.query('SELECT 1 FROM works WHERE id = $1 AND engineer_id = $2', [request.work_id, req.user.id]);
      if (!owner.rows.length) throw new InputError('Esta solicitud no pertenece a tus obras.', 403);
    } else if (req.user.role !== 'Administrador') {
      throw new InputError('No tienes permiso para resolver solicitudes.', 403);
    }
    if (request.request_kind === 'machine' && status === 'approved') {
      const work = await db.query("SELECT id FROM works WHERE id = $1 AND status IN ('En ejecución','Programada') FOR UPDATE", [request.work_id]);
      if (!work.rows.length) throw new InputError('La obra ya no está activa o programada.', 409);
      if (request.request_type === 'return') {
        const released = await db.query('UPDATE machines SET work_id = NULL WHERE id = $1 AND work_id = $2 RETURNING id', [request.current_machine_id, request.work_id]);
        if (!released.rows.length) throw new InputError('La máquina ya no está asignada a esta obra.', 409);
      } else {
        const available = await db.query("SELECT id FROM machines WHERE id = $1 AND status = 'Operativa' FOR UPDATE", [request.requested_machine_id]);
        if (!available.rows.length) throw new InputError('La máquina solicitada ya no está operativa.', 409);
        if (!validShiftWindow(request.shift_name, new Date(request.scheduled_start), new Date(request.scheduled_end))) throw new InputError('La solicitud no respeta el horario de la empresa; recházala y solicita otro turno.'); if (request.scheduled_end <= new Date()) throw new InputError('El horario reservado ya terminó; solicita otro turno.');
      }
    }
    if (request.request_kind === 'administrative' && req.user.role !== 'Administrador') {
      throw new InputError('Solo el administrador puede resolver solicitudes administrativas.', 403);
    }
    const updated = await db.query(`
      UPDATE workflow_requests SET status = $1, response = $2,
        reviewed_by = $3, reviewed_at = now(), updated_at = now()
      WHERE id = $4 RETURNING *
    `, [status, response, req.user.id, id], req.user.username);
    await db.query('COMMIT');
    return res.json({ data: updated.rows[0] });
  } catch (error) {
    await db.query('ROLLBACK');
    return next(error);
  } finally { db.release(); }
}

export async function checkoutWorkflowRequest(req, res, next) {
  try {
    if (req.user.role !== 'Operador') throw new InputError('Solo el operario solicitante puede retirar la máquina.', 403);
    const { id } = req.params;
    if (!uuid(id)) throw new InputError('El identificador no es válido.');
    const result = await pool.query(`
      UPDATE workflow_requests r SET status = 'checked_out', checked_out_at = now(), updated_at = now()
      WHERE r.id = $1 AND r.requester_id = $2 AND r.request_kind = 'machine'
        AND r.request_type IN ('additional','replacement') AND r.status = 'approved'
        AND now() >= r.scheduled_start - interval '30 minutes' AND now() < r.scheduled_end
        AND EXISTS (SELECT 1 FROM work_assignments a WHERE a.work_id = r.work_id AND a.user_id = $2)
      RETURNING r.id
    `, [id, req.user.id], req.user.username);
    if (!result.rows.length) throw new InputError('Solo puedes retirar la máquina dentro del horario aprobado si la obra sigue asignada a tu usuario.', 409);
    return res.json({ data: { id, status: 'checked_out' } });
  } catch (error) { return next(error); }
}

export async function returnWorkflowRequest(req, res, next) {
  try {
    if (req.user.role !== 'Operador') throw new InputError('Solo el operario solicitante puede registrar la devolución.', 403);
    const { id } = req.params;
    if (!uuid(id)) throw new InputError('El identificador no es válido.');
    const result = await pool.query(`
      UPDATE workflow_requests r SET status = 'fulfilled', returned_at = now(), updated_at = now()
      WHERE r.id = $1 AND r.requester_id = $2 AND r.request_kind = 'machine'
        AND r.request_type IN ('additional','replacement') AND r.status = 'checked_out'
      RETURNING r.id
    `, [id, req.user.id], req.user.username);
    if (!result.rows.length) throw new InputError('La solicitud no está retirada o ya fue devuelta.', 409);
    return res.json({ data: { id, status: 'fulfilled' } });
  } catch (error) { return next(error); }
}

export async function deleteWorkflowRequest(req, res, next) {
  try {
    if (req.user.role !== 'Administrador') throw new InputError('Solo el administrador puede eliminar definitivamente solicitudes.', 403);
    const { id } = req.params;
    if (!uuid(id)) throw new InputError('El identificador no es válido.');
    const result = await pool.query('DELETE FROM workflow_requests WHERE id = $1 RETURNING id', [id], req.user.username);
    if (!result.rows.length) throw new InputError('La solicitud ya no existe.', 404);
    return res.json({ deleted: true, id });
  } catch (error) { return next(error); }
}
