import { createHash } from 'node:crypto';
import { pool } from '../config/database.js';

export function hashToken(token) {
  return createHash('sha256').update(token).digest('hex');
}

export async function authenticate(req, res, next) {
  try {
    const match = /^Bearer ([A-Za-z0-9_-]{43})$/i.exec(req.get('authorization') ?? '');
    if (!match) return invalidSession(res);
    const sessionHash = hashToken(match[1]);
    const result = await pool.query(
      `SELECT u.id, u.name, u.username, u.role, u.active
       FROM app_sessions AS s JOIN users AS u ON u.id = s.user_id
       WHERE s.token_hash = $1 AND s.expires_at > now() AND u.active`,
      [sessionHash],
    );
    if (!result.rows[0]) return invalidSession(res);
    req.user = result.rows[0];
    req.sessionHash = sessionHash;
    return next();
  } catch (error) {
    return next(error);
  }
}

function invalidSession(res) {
  return res.status(401).json({ error: 'La sesión no es válida. Inicia sesión nuevamente.' });
}
