import bcrypt from 'bcryptjs';
import { pool } from '../config/database.js';
import {
  InputError,
  isUuid,
  normalizeInput,
  toClientRow,
} from '../models/resource_model.js';

function assignedWork(workId, userId) {
  return 'EXISTS (SELECT 1 FROM work_assignments AS a WHERE a.user_id = ' + userId + ' AND a.work_id = ' + workId + ')';
}

function assignedMachine(machineId, userId) {
  return 'EXISTS (SELECT 1 FROM machines AS m WHERE m.id = ' + machineId + ' AND ' +
    assignedWork('m.work_id', userId) + ')';
}

function eligibleFreeMachine(userId) {
  return `EXISTS (
    SELECT 1 FROM work_assignments a JOIN works w ON w.id = a.work_id
    WHERE a.user_id = ${userId} AND w.status IN ('En ejecución', 'Programada')
  )`;
}

export async function getResources(req, res, next) {
  try {
    const { resource } = req.params;
    const cfg = req.resourceConfig;

    const fields = ['id', ...Object.values(cfg.fields)];
    // The shared machine catalog is visible to operators so they can request
    // time-limited use across works; write access remains separately guarded.
    const scoped = req.user.role === 'Operador' && !['settings', 'machines'].includes(resource);
    if (resource === 'hours') {
      fields.push("(SELECT m.code || ' · ' || m.name FROM machines m WHERE m.id = r.machine_id) AS machine_label");
    }
    const assigned = resource === 'works' ? assignedWork('r.id', '$1')
      : resource === 'machines' ? assignedWork('r.work_id', '$1') +
        ` OR (r.work_id IS NULL AND r.status = 'Operativa' AND ${eligibleFreeMachine('$1')})`
      : resource === 'hours' ? `(r.work_id IS NOT NULL AND ${assignedWork('r.work_id', '$1')})
        OR (r.work_id IS NULL AND ${assignedMachine('r.machine_id', '$1')})`
      : assignedMachine('r.machine_id', '$1');
    const filter = scoped ? 'WHERE ' + assigned
      : resource === 'operators' ? "WHERE r.active AND r.role = 'Operador'"
      : '';
    const result = await pool.query(
      `SELECT ${fields.join(', ')} FROM ${cfg.readTable ?? cfg.table} r ${filter} ORDER BY created_at DESC ${resource === 'audit' ? 'LIMIT 100' : ''}`,
      scoped ? [req.user.id] : [],
    );
    return res.json({ data: result.rows.map((row) => ({
      ...toClientRow(resource, row),
      ...(resource === 'hours' ? { machineLabel: row.machine_label } : {}),
    })) });
  } catch (error) {
    return next(error);
  }
}

export async function createResource(req, res, next) {
  try {
    const { resource } = req.params;
    const cfg = req.resourceConfig;

    const body = resource === 'maintenance' &&
      (req.body.responsible == null || (typeof req.body.responsible === 'string' && !req.body.responsible.trim()))
      ? { ...req.body, responsible: req.user.name }
      : req.body;
    const normalized = normalizeInput(resource, body, { creating: true });
    const columns = [...normalized.columns];
    const values = [...normalized.values];

    if (['works', 'maintenance'].includes(resource)) {
      columns.push('status');
      values.push(resource === 'works' ? 'Programada' : 'Programado');
    }
    if (resource === 'hours') {
      if (!columns.includes('work_id')) {
        columns.push('work_id');
        values.push(null);
      }
      columns.push('recorded_by_id', 'recorded_by_name');
      values.push(req.user.id, req.user.name);
    }
    if (resource === 'requests') {
      columns.push('requester');
      values.push(req.user.name);
    }

    if (resource === 'users') {
      columns.push('password_hash');
      values.push(await bcrypt.hash(req.body.password, 12));
    }

    if (resource === 'downtimes' && !columns.includes('started_at')) {
      columns.push('started_at');
      values.push(new Date().toISOString());
    }

    const returningFields = Object.entries(cfg.fields).map(
      ([key, column]) => cfg.writeColumns?.[key] ? cfg.writeColumns[key] + ' AS ' + column : column,
    );
    const placeholders = values.map((_, index) => `$${index + 1}`);
    let source = 'VALUES (' + placeholders.join(', ') + ')';
    if (req.user.role === 'Operador') {
      const machine = '$' + (columns.indexOf('machine_id') + 1);
      values.push(req.user.id);
      const actor = '$' + values.length;
      if (resource === 'hours') {
        const work = '$' + (columns.indexOf('work_id') + 1);
        source = `SELECT ${placeholders.join(', ')} FROM machines m
          WHERE m.id = ${machine} AND ${assignedWork(`coalesce(m.work_id, ${work}::uuid)`, actor)}
          FOR UPDATE OF m`;
      } else {
        source = 'SELECT ' + placeholders.join(', ') + ' WHERE ' + assignedMachine(machine, actor);
      }
    } else if (resource === 'assignments') {
      const user = '$' + (columns.indexOf('user_id') + 1);
      if (!isUuid(req.body.workId)) throw new InputError('Selecciona una obra válida.');
      const eligibility = `EXISTS (SELECT 1 FROM users WHERE id = ${user} AND active AND role = 'Operador' FOR SHARE)`;
      source = `SELECT ${placeholders.join(', ')} WHERE ${eligibility}`;
      // La obra se valida y bloquea en el trigger de asignaciones.
    }
    const sql = `
      INSERT INTO ${cfg.table} (${columns.join(', ')})
      ${source}
      RETURNING id, ${returningFields.join(', ')}
    `;
    const result = await pool.query(sql, values, req.user.username);
    if (!result.rows[0]) throw new InputError('La asignación indicada no está permitida.', 403);
    return res.status(201).json({ data: toClientRow(resource, await readAfterWrite(cfg, result.rows[0])) });
  } catch (error) {
    return next(error);
  }
}

export async function updateResource(req, res, next) {
  try {
    const { resource, id } = req.params;
    const cfg = req.resourceConfig;
    if (!isUuid(id)) throw new InputError('El identificador del registro no es válido.');

    const engineerWork = resource === 'works' && req.user.role === 'Ingeniero';
    const body = engineerWork ? { ...req.body } : req.body;
    if (engineerWork) delete body.engineerId;
    const normalized = normalizeInput(resource, body);
    const operatorClosing = resource === 'downtimes' && req.user.role === 'Operador';
    const columns = [...normalized.columns];
    const values = [...normalized.values];

    if (resource === 'users' && typeof req.body.password === 'string' && req.body.password.length > 0) {
      columns.push('password_hash');
      values.push(await bcrypt.hash(req.body.password, 12));
    }

    if (columns.length === 0) throw new InputError('No hay cambios para guardar.');
    const assignments = columns.map((column, index) => `${column} = $${index + 1}`);
    values.push(id);
    const idIndex = values.length;
    if (operatorClosing) values.push(req.user.id);
    let guard = resource === 'downtimes' ? ' AND NOT work_generated' : '';
    if (operatorClosing) {
      guard += ' AND ended_at IS NULL AND ' + assignedMachine('downtimes.machine_id', '$' + values.length);
    }
    const selectedFields = ['id', ...Object.entries(cfg.fields).map(
      ([key, column]) => cfg.writeColumns?.[key] ? cfg.writeColumns[key] + ' AS ' + column : column,
    )].join(', ');
    const result = await pool.query(
      `UPDATE ${cfg.table}
       SET ${assignments.join(', ')}
       WHERE id = $${idIndex}${guard}
       RETURNING ${selectedFields}`,
      values,
      req.user.username,
    );
    if (!result.rows[0]) throw new InputError('El registro ya no existe.', 404);
    return res.json({ data: toClientRow(resource, await readAfterWrite(cfg, result.rows[0])) });
  } catch (error) {
    return next(error);
  }
}

export async function deleteResource(req, res, next) {
  try {
    const { resource, id } = req.params;
    const cfg = req.resourceConfig;
    if (!isUuid(id)) throw new InputError('El identificador del registro no es válido.');

    const guard = resource === 'assignments'
      ? " AND EXISTS (SELECT 1 FROM works w WHERE w.id = work_assignments.work_id AND w.status <> 'Finalizada' FOR SHARE)"
      : resource === 'downtimes' ? ' AND NOT work_generated' : '';
    const result = resource === 'works'
      ? await deleteUnassignedWork(id, req.user.username, req.user.role === 'Ingeniero' ? req.user.id : null)
      : await pool.query(`DELETE FROM ${cfg.table} WHERE id = $1${guard} RETURNING id`,
        [id], req.user.username);
    if (!result.rows[0]) throw new InputError('El registro ya no existe.', 404);
    return res.json({ deleted: true, id });
  } catch (error) {
    return next(error);
  }
}

async function deleteUnassignedWork(id, actor, engineerId) {
  const db = await pool.connect();
  try {
    await db.query('BEGIN');
    const work = await db.query(
      'SELECT id FROM works WHERE id = $1' + (engineerId ? ' AND engineer_id = $2' : '') + ' FOR UPDATE',
      engineerId ? [id, engineerId] : [id],
    );
    if (work.rows.length) {
      const assigned = await db.query('SELECT 1 FROM machines WHERE work_id = $1 LIMIT 1', [id]);
      if (assigned.rows.length) {
        throw new InputError('Reasigna las máquinas de esta obra antes de eliminarla.', 409);
      }
      await db.query("SELECT set_config('manten.actor', $1, true)", [actor]);
      await db.query('DELETE FROM works WHERE id = $1', [id]);
    }
    await db.query('COMMIT');
    return work;
  } catch (error) {
    await db.query('ROLLBACK');
    throw error;
  } finally {
    db.release();
  }
}

async function readAfterWrite(config, row) {
  if (!config.readTable) return row;
  const result = await pool.query(
    `SELECT id, ${Object.values(config.fields).join(', ')} FROM ${config.readTable} WHERE id = $1`,
    [row.id],
  );
  return result.rows[0] ?? row;
}
