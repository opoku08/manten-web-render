import { Buffer } from 'node:buffer';

export const RESOURCE_CONFIG = Object.freeze({
  assignments: {
    table: 'work_assignments',
    fields: { userId: 'user_id', workId: 'work_id' },
    requiredOnCreate: ['userId', 'workId'],
  },
  settings: {
    table: 'app_settings',
    fields: { maintenanceThreshold: 'maintenance_threshold' },
  },
  audit: {
    table: 'audit_events',
    fields: { actor: 'actor', action: 'action', resource: 'resource', recordId: 'record_id', createdAt: 'created_at' },
  },
  users: {
    table: 'users',
    fields: { name: 'name', username: 'username', role: 'role', active: 'active' },
    requiredOnCreate: ['name', 'username', 'role', 'active'],
    immutable: 'username',
  },
  operators: {
    table: 'users',
    fields: { name: 'name' },
  },
  engineers: {
    table: 'active_engineers',
    fields: { name: 'name' },
  },
  works: {
    table: 'works',
    fields: { code: 'code', name: 'name', engineer: 'engineer', engineerId: 'engineer_id', status: 'status' },
    readOnlyOnWrite: ['code', 'engineer'],
    requiredOnCreate: ['name', 'engineerId'],
    immutable: 'code',
  },
  machines: {
    table: 'machines',
    readTable: 'machine_overview',
    fields: { code: 'code', name: 'name', type: 'type', brand: 'brand', model: 'model', description: 'description', workId: 'work_id', status: 'status', operationalStatus: 'operational_status', hours: 'hours' },
    writeColumns: { operationalStatus: 'status' },
    immutable: 'code',
    readOnlyOnWrite: ['hours', 'status', 'operationalStatus'],
    requiredOnCreate: ['code', 'name', 'type', 'brand', 'model'],
  },
  hours: {
    table: 'hours',
    fields: { machineId: 'machine_id', date: 'date', value: 'value', notes: 'notes', recordedBy: 'recorded_by_name', workId: 'work_id', workAtRegistration: 'work_at_registration' },
    readOnlyOnWrite: ['recordedBy', 'workAtRegistration'],
    requiredOnCreate: ['machineId', 'date', 'value'],
  },
  maintenance: {
    table: 'maintenance_records',
    fields: { machineId: 'machine_id', type: 'type', date: 'date', status: 'status', responsible: 'responsible', observations: 'observations', completedDate: 'completed_date' },
    requiredOnCreate: ['machineId', 'type', 'date', 'responsible'],
  },
  downtimes: {
    table: 'downtimes',
    fields: { machineId: 'machine_id', start: 'started_at', end: 'ended_at', reason: 'reason', maintenanceGenerated: 'maintenance_generated', workGenerated: 'work_generated' },
    readOnlyOnWrite: ['maintenanceGenerated', 'workGenerated'],
    requiredOnCreate: ['machineId', 'reason'],
  },
  partUses: {
    table: 'part_uses',
    fields: { machineId: 'machine_id', part: 'part', quantity: 'quantity', date: 'date', notes: 'notes' },
    requiredOnCreate: ['machineId', 'part', 'quantity', 'date'],
  },
  requests: {
    table: 'spare_part_requests',
    fields: { machineId: 'machine_id', part: 'part', quantity: 'quantity', requester: 'requester', date: 'date', status: 'status', purchaseDate: 'purchase_date' },
    readOnlyOnWrite: ['requester'],
    requiredOnCreate: ['machineId', 'part', 'quantity', 'date', 'status'],
  },
});

export class InputError extends Error {
  constructor(message, statusCode = 400) {
    super(message);
    this.name = 'InputError';
    this.statusCode = statusCode;
  }
}

export function toClientRow(resourceName, row) {
  const config = RESOURCE_CONFIG[resourceName];
  if (!Object.hasOwn(RESOURCE_CONFIG, resourceName)) throw new InputError('Recurso no permitido.', 404);
  const result = { id: row.id };
  for (const [clientKey, databaseKey] of Object.entries(config.fields)) {
    if (Object.hasOwn(row, databaseKey)) result[clientKey] = row[databaseKey];
  }
  return result;
}

export function normalizeInput(resourceName, body, { creating = false } = {}) {
  const config = RESOURCE_CONFIG[resourceName];
  if (!Object.hasOwn(RESOURCE_CONFIG, resourceName)) throw new InputError('Recurso no permitido.', 404);
  if (!body || typeof body !== 'object' || Array.isArray(body)) throw new InputError('El cuerpo debe ser un objeto JSON.');

  if (!creating && config.immutable && Object.hasOwn(body, config.immutable)) {
    throw new InputError('El identificador del registro no se puede cambiar.');
  }

  if (resourceName === 'machines' && Object.hasOwn(body, 'operationalStatus')) {
    throw new InputError('El estado se actualiza desde Paradas y Mantenimiento.');
  }

  if (creating) {
    const requiredFields = resourceName === 'users' ? [...config.requiredOnCreate, 'password'] : config.requiredOnCreate;
    const missing = requiredFields.filter((key) => body[key] === undefined || body[key] === null || body[key] === '');
    if (missing.length) throw new InputError(`Faltan campos obligatorios: ${missing.join(', ')}.`);
  }

  const values = [];
  const columns = [];
  for (const [clientKey, dbKey] of Object.entries(config.fields)) {
    if (config.readOnlyOnWrite?.includes(clientKey)) continue;
    if (creating && ['works', 'maintenance'].includes(resourceName) && ['status', 'completedDate'].includes(clientKey)) continue;
    if (!Object.hasOwn(body, clientKey)) continue;
    let value = body[clientKey];
    if (value === undefined) continue;
    if (clientKey === 'userId' && !isUuid(value)) throw new InputError('El usuario no es válido.');
    if (clientKey === 'maintenanceThreshold') {
      value = Number(value);
      if (!Number.isInteger(value) || value < 1 || value > 100000) {
        throw new InputError('El umbral debe ser un número entero entre 1 y 100000.');
      }
    }
    if (clientKey === 'value') {
      value = typeof value === 'number' || typeof value === 'string' ? Number(value) : NaN;
      if (!Number.isFinite(value) || value <= 0 || value > 9) {
        throw new InputError('Las horas trabajadas deben ser mayores que 0 y como máximo 9.');
      }
    }
    if (clientKey === 'quantity') {
      value = typeof value === 'number' || typeof value === 'string' ? Number(value) : NaN;
      if (!Number.isInteger(value) || value < 1 || value > 2147483647) throw new InputError('La cantidad debe ser un entero mayor que 0.');
      if (resourceName === 'requests' && value > 100) {
        throw new InputError('Puedes solicitar hasta 100 unidades por solicitud.');
      }
    }
    if (clientKey === 'active' && typeof value !== 'boolean') throw new InputError('El estado activo debe ser verdadero o falso.');
    if (['name', 'username', 'code', 'type', 'brand', 'model', 'engineer', 'role', 'part', 'requester', 'responsible', 'reason'].includes(clientKey)) {
      if (typeof value !== 'string' || value.trim().length === 0) throw new InputError(`El campo ${clientKey} no puede estar vacío.`);
      value = value.trim();
      const catalogLabel = (clientKey === 'name' && ['works', 'machines'].includes(resourceName)) ||
        clientKey === 'part';
      const technicalLabel = resourceName === 'machines' && ['type', 'brand', 'model'].includes(clientKey);
      if ((catalogLabel || technicalLabel) && !validLabel(value, catalogLabel ? 3 : 1, technicalLabel ? 30 : 50, catalogLabel)) {
        throw new InputError('Usa un nombre válido de hasta 30 caracteres para datos técnicos o 50 para nombres, con letras, números y separadores comunes.');
      }
      if (resourceName === 'machines' && clientKey === 'code' && !/^[A-Za-z0-9][A-Za-z0-9-]{0,11}$/.test(value)) {
        throw new InputError('El código de máquina admite hasta 12 letras, números y guiones.');
      }
      if (resourceName === 'users' && clientKey === 'name' && !/^\p{L}[\p{L}\p{M} .’'-]*$/u.test(value)) {
        throw new InputError('El nombre debe contener letras y separadores de nombre, sin números ni otros signos.');
      }
      if (clientKey === 'username') {
        if (value.length > 128) throw new InputError('El usuario admite hasta 128 caracteres.');
        value = value.toLowerCase();
      }
    }
    if (['notes', 'observations'].includes(clientKey) && typeof value !== 'string' && value !== null) {
      throw new InputError(`El campo ${clientKey} debe ser texto.`);
    }
    const textLimit = { reason: 100, description: 150, observations: 150, notes: 150 }[clientKey];
    if (textLimit && value !== null && (typeof value !== 'string' || value.trim().length > textLimit)) {
      throw new InputError(`El campo ${clientKey} admite hasta ${textLimit} caracteres.`);
    }
    if (clientKey === 'engineerId' && !isUuid(value)) throw new InputError('Selecciona un ingeniero activo.');
    if (clientKey === 'workId' && value === '') value = null;
    if (['machineId', 'workId'].includes(clientKey) && value !== null && value !== '' && !isUuid(value)) {
      throw new InputError(`El identificador ${clientKey} no tiene un formato válido.`);
    }
    if (['date', 'completedDate', 'purchaseDate'].includes(clientKey)) {
      if (value === '' && clientKey !== 'date') value = null;
      if (value !== null || clientKey === 'date') {
        if (typeof value !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(value) ||
            value.startsWith('0000') || Number.isNaN(Date.parse(value)) ||
            new Date(value).toISOString().slice(0, 10) !== value) {
          throw new InputError('Ingresa una fecha válida en formato AAAA-MM-DD.');
        }
        const today = new Intl.DateTimeFormat('sv-SE', { timeZone: 'America/Lima' }).format(new Date());
        const operationDate = ['hours', 'requests', 'partUses'].includes(resourceName) || clientKey === 'completedDate';
        if (operationDate && value < '2000-01-01') {
          throw new InputError('La fecha debe ser del año 2000 en adelante.');
        }
        if (operationDate && value > today) {
          throw new InputError('La fecha no puede ser futura.');
        }
      }
    }
    if (['start', 'end'].includes(clientKey) && value !== null) {
      if (typeof value !== 'string' || !/(Z|[+-]\d{2}:\d{2})$/i.test(value) || Number.isNaN(Date.parse(value))) {
        throw new InputError('La fecha y hora deben incluir una zona horaria válida.');
      }
      value = new Date(value).toISOString();
    }
    if (['notes', 'observations'].includes(clientKey) && value === null) value = '';
    columns.push(config.writeColumns?.[clientKey] ?? dbKey);
    values.push(value);
  }

  if (resourceName === 'users' && Object.hasOwn(body, 'password')) {
    if (typeof body.password !== 'string') throw new InputError('La contraseña debe ser texto.');
    if ((creating || body.password.length > 0) && (body.password.length < 10 || Buffer.byteLength(body.password) > 72)) {
      throw new InputError('La contraseña debe tener al menos 10 caracteres y ocupar como máximo 72 bytes.');
    }
  }
  if (creating && values.length === 0) throw new InputError('No hay campos válidos para guardar.');
  return { columns, values };
}

function validLabel(value, minimum, maximum, requireLetter) {
  return value.length >= minimum && value.length <= maximum &&
    /^[\p{L}\p{N}][\p{L}\p{M}\p{N} .,'’()/+-]*$/u.test(value) &&
    (!requireLetter || /\p{L}/u.test(value));
}

export function isUuid(value) {
  return typeof value === 'string' && /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(value);
}

export function isAdministrator(role) {
  return String(role ?? '').toLocaleLowerCase('es') === 'administrador';
}
