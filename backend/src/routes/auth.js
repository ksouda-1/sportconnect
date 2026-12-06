const express = require('express');
const { hashPassword, checkPassword } = require('../services/passwords');
const jwt = require('jsonwebtoken');
const db = require('../db');
const config = require('../config');
const { ApiError, unauthorized, forbidden, conflict } = require('../errors');
const { passwordProblem, isEmail, normalizeEmail, optionalText, throwIfAny } = require('../validation');
const { getProfile } = require('../services/profiles');

const router = express.Router();

const MAX_FAILED_LOGINS = 5;
const LOCK_MINUTES = 15;

const signToken = (user) => jwt.sign({ id: user.id, role: user.role }, config.jwtSecret, { expiresIn: config.jwtExpiresIn });

// POST /api/v1/auth/register
router.post('/register', async (req, res) => {
  const { email, password, full_name, privacy_accepted } = req.body || {};
  const fields = {};

  if (!isEmail(email)) fields.email = 'A valid email address is required.';
  const pwProblem = passwordProblem(password);
  if (pwProblem) fields.password = pwProblem;
  if (typeof full_name !== 'string' || !full_name.trim() || full_name.trim().length > 100) {
    fields.full_name = 'Full name is required (at most 100 characters).';
  }
  const district = optionalText(req.body?.district, 'district', 100, fields);
  if (privacy_accepted !== true) fields.privacy_accepted = 'You must accept the privacy notice (KVKK).';
  throwIfAny(fields);

  const normalized = normalizeEmail(email);
  const existing = await db.query('SELECT 1 FROM users WHERE email = $1', [normalized]);
  if (existing.rowCount > 0) throw conflict('EMAIL_TAKEN', 'This email is already registered.');

  const passwordHash = await hashPassword(password);
  const { rows } = await db.query(
    `INSERT INTO users (email, password_hash, full_name, district, privacy_accepted_at)
     VALUES ($1, $2, $3, $4, now())
     RETURNING id, role`,
    [normalized, passwordHash, full_name.trim(), district ?? null]
  );

  res.status(201).json({ token: signToken(rows[0]), user: await getProfile(rows[0].id) });
});

// POST /api/v1/auth/login
router.post('/login', async (req, res) => {
  const { email, password } = req.body || {};
  if (typeof email !== 'string' || typeof password !== 'string') {
    throw unauthorized('INVALID_CREDENTIALS', 'Invalid email or password.');
  }

  const { rows } = await db.query(
    `SELECT id, role, status, password_hash, failed_login_count, last_failed_login_at, locked_until
     FROM users WHERE email = $1`,
    [normalizeEmail(email)]
  );
  const user = rows[0];
  if (!user || user.status === 'deleted') throw unauthorized('INVALID_CREDENTIALS', 'Invalid email or password.');

  // FR-1.7: locked for 15 minutes after 5 consecutive failures within 15 minutes
  if (user.locked_until && user.locked_until > new Date()) {
    const err = new ApiError(423, 'ACCOUNT_LOCKED', 'Too many failed attempts. Try again later.');
    err.details = { locked_until: user.locked_until };
    throw err;
  }

  const ok = await checkPassword(password, user.password_hash);
  if (!ok) {
    const windowStart = Date.now() - LOCK_MINUTES * 60 * 1000;
    const recent = user.last_failed_login_at && user.last_failed_login_at.getTime() > windowStart;
    const count = (recent ? user.failed_login_count : 0) + 1;
    const lock = count >= MAX_FAILED_LOGINS;
    await db.query(
      `UPDATE users SET failed_login_count = $2, last_failed_login_at = now(),
              locked_until = CASE WHEN $3 THEN now() + make_interval(mins => $4) ELSE NULL END
       WHERE id = $1`,
      [user.id, lock ? 0 : count, lock, LOCK_MINUTES]
    );
    throw unauthorized('INVALID_CREDENTIALS', 'Invalid email or password.');
  }

  if (user.status !== 'active') throw forbidden('ACCOUNT_SUSPENDED', 'This account is suspended.');

  await db.query(
    'UPDATE users SET failed_login_count = 0, last_failed_login_at = NULL, locked_until = NULL WHERE id = $1',
    [user.id]
  );
  res.json({ token: signToken(user), user: await getProfile(user.id) });
});

module.exports = router;
