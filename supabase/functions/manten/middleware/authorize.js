import { InputError, RESOURCE_CONFIG } from '../models/resource_model.js';

export function canAccess(role, method, resource, body) {
  if (resource === 'engineers' || resource === 'operators') return method === 'GET' && ['Administrador', 'Ingeniero'].includes(role);
  if (resource === 'audit') return role === 'Administrador' && method === 'GET';
  if (resource === 'settings') return method === 'GET' || (role === 'Administrador' && method === 'PATCH');
  if (resource === 'assignments') return ['Administrador', 'Ingeniero'].includes(role) && ['GET', 'POST', 'DELETE'].includes(method);
  if (role === 'Administrador') return true;
  if (resource === 'users') return false;
  if (role === 'Ingeniero') {
    return method !== 'DELETE' || resource !== 'machines';
  }
  if (role !== 'Operador') return false;
  if (method === 'GET') return true;
  if (method === 'POST') {
    return resource === 'hours' ||
      (resource === 'downtimes' && !Object.hasOwn(body ?? {}, 'end'));
  }
  return method === 'PATCH' && resource === 'downtimes' &&
    Object.keys(body ?? {}).length === 1 &&
    typeof body.end === 'string' && body.end.trim().length > 0;
}

export function authorizeResource(req, _res, next) {
  const { resource } = req.params;
  if (!Object.hasOwn(RESOURCE_CONFIG, resource)) {
    return next(new InputError('Recurso no encontrado.', 404));
  }
  if (!canAccess(req.user.role, req.method, resource, req.body)) {
    return next(new InputError('Tu rol no tiene permiso para realizar esta operación.', 403));
  }
  req.resourceConfig = RESOURCE_CONFIG[resource];
  return next();
}
