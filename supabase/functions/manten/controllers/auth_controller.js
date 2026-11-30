import bcrypt from 'bcryptjs';
import { Buffer } from 'node:buffer';
import { createHash, randomBytes } from 'node:crypto';
import { pool } from '../config/database.js';
import { config } from '../config/env.js';
import { InputError } from '../models/resource_model.js';
import { hashToken } from '../middleware/authenticate.js';

export async function login(req, res, next) {
  try {
    const username = typeof req.body?.username === 'string' ? req.body.username.trim() : '';
    const password = typeof req.body?.password === 'string' ? req.body.password : '';
    if (!username || username.length > 128 || !password || Buffer.byteLength(password) > 72) {
      throw new InputError('Ingresa un usuario y una contraseña válidos.');
    }

    const bucket = 'account:' + createHash('sha256').update(username.toLowerCase()).digest('hex');
    const attempt = await pool.query(`
      INSERT INTO login_windows (bucket, window_started, attempts)
      VALUES ($1, now(), 1)
      ON CONFLICT (bucket) DO UPDATE
      SET attempts = CASE WHEN login_windows.window_started <= now() - interval '5 minutes' THEN 1
                          ELSE least(login_windows.attempts + 1, 1000) END,
          window_started = CASE WHEN login_windows.window_started <= now() - interval '5 minutes'
                                THEN now() ELSE login_windows.window_started END
      RETURNING attempts
    `, [bucket]);
    if (attempt.rows[0].attempts > 5) {
      throw new InputError('Demasiados intentos. Vuelve a intentarlo en unos minutos.', 429);
    }

    const result = await pool.query(
      'SELECT id, password_hash FROM users WHERE lower(username) = lower($1) AND active',
      [username],
    );
    const account = result.rows[0];
    if (!account || !(await bcrypt.compare(password, account.password_hash))) {
      return invalidCredentials(res);
    }

    const token = randomBytes(32).toString('base64url');
    const user = await createSession(account, hashToken(token));
    if (!user) return invalidCredentials(res);
    await pool.query('DELETE FROM login_windows WHERE bucket = $1', [bucket]);
    return res.set('Cache-Control', 'no-store').json({ token, user });
  } catch (error) {
    return next(error);
  }
}

async function createSession(account, tokenHash) {
  const db = await pool.connect();
  try {
    await db.query('BEGIN');
    const result = await db.query(
      'SELECT id, name, username, role, active FROM users WHERE id = $1 AND password_hash = $2 AND active FOR UPDATE',
      [account.id, account.password_hash],
    );
    const user = result.rows[0];
    if (user) {
      await db.query('DELETE FROM app_sessions WHERE user_id = $1 AND expires_at <= now()', [user.id]);
      await db.query(
        "INSERT INTO app_sessions (token_hash, user_id, expires_at) VALUES ($1, $2, now() + $3 * interval '1 hour')",
        [tokenHash, user.id, config.sessionHours],
      );
    }
    await db.query('COMMIT');
    return user;
  } catch (error) {
    await db.query('ROLLBACK');
    throw error;
  } finally {
    db.release();
  }
}

function invalidCredentials(res) {
  return res.status(401).json({ error: 'Usuario o contraseña incorrectos.' });
}

export function getCurrentUser(req, res) {
  return res.set('Cache-Control', 'no-store').json({ user: req.user });
}

export async function logout(req, res, next) {
  try {
    await pool.query('DELETE FROM app_sessions WHERE token_hash = $1', [req.sessionHash]);
    return res.status(204).end();
  } catch (error) {
    return next(error);
  }
}
