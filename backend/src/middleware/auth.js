const jwt = require('jsonwebtoken');
const config = require('../config');
const db = require('../db');
const { unauthorized, forbidden } = require('../errors');

/**
 * Requires a valid "Authorization: Bearer <token>" header.
 * The account is re-checked on every request, so suspended or deleted
 * accounts lose access immediately even though tokens last 7 days.
 * The same goes for logins from before a password reset.
 */
async function requireAuth(req, res, next) {
  const header = req.headers.authorization || '';
  const [scheme, token] = header.split(' ');
  if (scheme !== 'Bearer' || !token) throw unauthorized();

  let payload;
  try {
    payload = jwt.verify(token, config.jwtSecret);
  } catch {
    throw unauthorized('INVALID_TOKEN', 'Token is invalid or expired.');
  }

  const { rows } = await db.query('SELECT id, role, status, password_changed_at FROM users WHERE id = $1', [payload.id]);
  const user = rows[0];
  if (!user || user.status === 'deleted') throw unauthorized('INVALID_TOKEN', 'Token is invalid or expired.');
  // A new password logs out every device that logged in before it (iat is in whole seconds)
  if (user.password_changed_at && payload.iat < Math.floor(user.password_changed_at.getTime() / 1000)) {
    throw unauthorized('INVALID_TOKEN', 'Token is invalid or expired.');
  }
  if (user.status !== 'active') throw forbidden('ACCOUNT_SUSPENDED', 'This account is suspended.');

  req.user = { id: user.id, role: user.role };
  next();
}

module.exports = { requireAuth };
