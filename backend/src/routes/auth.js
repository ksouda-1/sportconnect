const express = require('express');
const crypto = require('crypto');
const { hashPassword, checkPassword } = require('../services/passwords');
const jwt = require('jsonwebtoken');
const db = require('../db');
const config = require('../config');
const { ApiError, unauthorized, forbidden, conflict, validation } = require('../errors');
const { passwordProblem, isEmail, normalizeEmail, optionalText, throwIfAny } = require('../validation');
const { getProfile } = require('../services/profiles');
const { sendMail } = require('../services/mailer');

const router = express.Router();

const MAX_FAILED_LOGINS = 5;
const LOCK_MINUTES = 15;
const RESET_MINUTES = 30;
const MAX_RESETS_PER_HOUR = 3;

const hashToken = (token) => crypto.createHash('sha256').update(token).digest('hex');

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

// POST /api/v1/auth/forgot-password { email }
// Always the same answer, so nobody can use it to find out who has an account.
router.post('/forgot-password', async (req, res) => {
  const { email } = req.body || {};
  if (!isEmail(email)) throw validation({ email: 'A valid email address is required.' });
  const answer = { sent: true, expires_in_minutes: RESET_MINUTES };

  const mail = await db.withTransaction(async (client) => {
    const user = (await client.query(
      'SELECT id, email, status FROM users WHERE email = $1 FOR UPDATE', [normalizeEmail(email)]
    )).rows[0];
    if (!user || user.status !== 'active') return null;

    const recent = await client.query(
      `SELECT count(*)::int AS n FROM password_resets WHERE user_id = $1 AND created_at > now() - interval '1 hour'`,
      [user.id]
    );
    if (recent.rows[0].n >= MAX_RESETS_PER_HOUR) return null; // quietly: no more emails this hour

    const token = crypto.randomBytes(32).toString('hex');
    await client.query(
      `INSERT INTO password_resets (user_id, token_hash, expires_at)
       VALUES ($1, $2, now() + make_interval(mins => $3))`,
      [user.id, hashToken(token), RESET_MINUTES]
    );
    return { to: user.email, token };
  });

  if (mail) {
    const link = `${config.publicAppUrl}/#/reset-password?token=${mail.token}`;
    // Not awaited: a slow mail server must not make the answer slower for real accounts than for unknown ones
    sendMail({
      to: mail.to,
      subject: 'SportConnect Istanbul — reset your password / şifreni sıfırla',
      text:
        `Someone asked to reset the password of your SportConnect account. ` +
        `Open this link within ${RESET_MINUTES} minutes to choose a new one:\n` +
        `SportConnect hesabının şifresini sıfırlamak için bir istek geldi. ` +
        `Yeni şifreni seçmek için bu bağlantıyı ${RESET_MINUTES} dakika içinde aç:\n\n${link}\n\n` +
        `If this was not you, ignore this email. Your password stays the same.\n` +
        `Bu istek senden gelmediyse bu e-postayı dikkate alma. Şifren değişmez.\n`,
    }).catch((err) => console.error('Password reset email failed:', err.message));
    if (process.env.NODE_ENV === 'test') answer.debug_token = mail.token; // lets automated tests follow the link
  }
  res.status(202).json(answer);
});

// POST /api/v1/auth/reset-password { token, password } — sets the new password and logs the user in
router.post('/reset-password', async (req, res) => {
  const { token, password } = req.body || {};
  const pwProblem = passwordProblem(password);
  if (pwProblem) throw validation({ password: pwProblem });
  if (typeof token !== 'string' || !token) throw new ApiError(400, 'RESET_LINK_INVALID', 'This reset link is not valid.');

  const user = await db.withTransaction(async (client) => {
    const r = (await client.query(
      `SELECT pr.user_id, pr.expires_at, pr.used_at, u.role, u.status
       FROM password_resets pr JOIN users u ON u.id = pr.user_id
       WHERE pr.token_hash = $1 FOR UPDATE OF pr, u`,
      [hashToken(token)]
    )).rows[0];
    if (!r || r.status !== 'active') throw new ApiError(400, 'RESET_LINK_INVALID', 'This reset link is not valid.');
    if (r.used_at) throw new ApiError(400, 'RESET_LINK_USED', 'This reset link was already used.');
    if (r.expires_at <= new Date()) throw new ApiError(400, 'RESET_LINK_EXPIRED', 'This reset link has expired.');

    const passwordHash = await hashPassword(password);
    // Every open link of this user stops working, and so do logins from before now
    await client.query('UPDATE password_resets SET used_at = now() WHERE user_id = $1 AND used_at IS NULL', [r.user_id]);
    await client.query(
      `UPDATE users SET password_hash = $2, password_changed_at = $3,
              failed_login_count = 0, last_failed_login_at = NULL, locked_until = NULL
       WHERE id = $1`,
      // The API's clock, not the database's: the token signed below must not count as older than this
      [r.user_id, passwordHash, new Date()]
    );
    return { id: r.user_id, role: r.role };
  });

  res.json({ token: signToken(user), user: await getProfile(user.id) });
});

module.exports = router;
