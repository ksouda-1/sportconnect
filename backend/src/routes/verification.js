const express = require('express');
const crypto = require('crypto');
const db = require('../db');
const config = require('../config');
const { ApiError, validation, conflict } = require('../errors');
const { isEmail, normalizeEmail } = require('../validation');
const { requireAuth } = require('../middleware/auth');
const { sendMail } = require('../services/mailer');

const router = express.Router();

const TOKEN_MINUTES = 15;
const MAX_REQUESTS_PER_HOUR = 3;

const hashToken = (token) => crypto.createHash('sha256').update(token).digest('hex');

/** Find the recognized university for an address; subdomains count (ogr.altinbas.edu.tr → altinbas.edu.tr). */
async function findUniversity(email) {
  const domain = email.split('@')[1];
  const { rows } = await db.query(
    `SELECT id, name, domain FROM universities
     WHERE $1 = domain OR $1 LIKE '%.' || domain
     ORDER BY length(domain) DESC LIMIT 1`,
    [domain]
  );
  return rows[0] || null;
}

// POST /api/v1/verification — send a single-use link to a .edu.tr address
router.post('/', requireAuth, async (req, res) => {
  const raw = req.body?.edu_email;
  if (!isEmail(raw)) throw validation({ edu_email: 'A valid email address is required.' });
  const eduEmail = normalizeEmail(raw);
  if (!eduEmail.endsWith('.edu.tr')) throw validation({ edu_email: 'Use your university (.edu.tr) email address.' });

  const me = (await db.query('SELECT is_edu_verified FROM users WHERE id = $1', [req.user.id])).rows[0];
  if (me.is_edu_verified) throw conflict('ALREADY_VERIFIED', 'Your account is already student-verified.');

  const university = await findUniversity(eduEmail);
  if (!university) throw new ApiError(422, 'UNIVERSITY_NOT_RECOGNIZED', 'This university is not recognized yet.');

  const taken = await db.query('SELECT 1 FROM users WHERE edu_email = $1 AND id <> $2', [eduEmail, req.user.id]);
  if (taken.rowCount > 0) throw conflict('EDU_EMAIL_TAKEN', 'This address is linked to another account.');

  const recent = await db.query(
    `SELECT count(*)::int AS n FROM user_verifications WHERE user_id = $1 AND created_at > now() - interval '1 hour'`,
    [req.user.id]
  );
  if (recent.rows[0].n >= MAX_REQUESTS_PER_HOUR) {
    throw new ApiError(429, 'TOO_MANY_REQUESTS', 'You can request at most 3 verification emails per hour.');
  }

  const token = crypto.randomBytes(32).toString('hex');
  await db.query(
    `INSERT INTO user_verifications (user_id, university_id, target_edu_email, token_hash, expires_at)
     VALUES ($1, $2, $3, $4, now() + make_interval(mins => $5))`,
    [req.user.id, university.id, eduEmail, hashToken(token), TOKEN_MINUTES]
  );

  const link = `${config.publicApiUrl}/api/v1/verification/confirm?token=${token}`;
  await sendMail({
    to: eduEmail,
    subject: 'SportConnect Istanbul — verify your student email / öğrenci e-postanı doğrula',
    text:
      `Open this link within ${TOKEN_MINUTES} minutes to verify your ${university.name} email:\n` +
      `${university.name} e-postanı doğrulamak için bu bağlantıyı ${TOKEN_MINUTES} dakika içinde aç:\n\n${link}\n`,
  });

  const body = { sent_to: eduEmail, university_name: university.name, expires_in_minutes: TOKEN_MINUTES };
  if (process.env.NODE_ENV === 'test') body.debug_token = token; // lets automated tests follow the link
  res.status(202).json(body);
});

/** Validate a token and mark the account verified. Returns { ok, reason, university_name }. */
async function confirmToken(token) {
  if (typeof token !== 'string' || !token) return { ok: false, reason: 'INVALID_TOKEN' };
  return db.withTransaction(async (client) => {
    const v = (await client.query(
      `SELECT uv.id, uv.user_id, uv.university_id, uv.target_edu_email, uv.expires_at, uv.is_used, un.name
       FROM user_verifications uv JOIN universities un ON un.id = uv.university_id
       WHERE uv.token_hash = $1 FOR UPDATE OF uv`,
      [hashToken(token)]
    )).rows[0];
    if (!v) return { ok: false, reason: 'INVALID_TOKEN' };
    if (v.is_used) return { ok: false, reason: 'TOKEN_USED' };
    if (v.expires_at <= new Date()) return { ok: false, reason: 'TOKEN_EXPIRED' };

    const taken = await client.query('SELECT 1 FROM users WHERE edu_email = $1 AND id <> $2', [v.target_edu_email, v.user_id]);
    if (taken.rowCount > 0) return { ok: false, reason: 'EDU_EMAIL_TAKEN' };

    await client.query('UPDATE user_verifications SET is_used = TRUE WHERE id = $1', [v.id]);
    await client.query(
      `UPDATE users SET is_edu_verified = TRUE, edu_email = $2, university_id = $3 WHERE id = $1`,
      [v.user_id, v.target_edu_email, v.university_id]
    );
    return { ok: true, university_name: v.name };
  });
}

const PAGE_TEXT = {
  ok: ['Email verified ✅', 'E-posta doğrulandı ✅', 'You now have the campus tag for', 'Kampüs etiketin eklendi:'],
  INVALID_TOKEN: ['Link not valid', 'Bağlantı geçersiz', 'This verification link is not valid.', 'Bu doğrulama bağlantısı geçersiz.'],
  TOKEN_USED: ['Link already used', 'Bağlantı zaten kullanıldı', 'This link was already used.', 'Bu bağlantı daha önce kullanıldı.'],
  TOKEN_EXPIRED: ['Link expired', 'Bağlantının süresi doldu', 'Request a new link in the app.', 'Uygulamadan yeni bir bağlantı iste.'],
  EDU_EMAIL_TAKEN: ['Address already in use', 'Adres zaten kullanımda', 'This address is linked to another account.', 'Bu adres başka bir hesaba bağlı.'],
};

const escapeHtml = (s) => String(s).replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`);

// GET /api/v1/verification/confirm?token=... — the link in the email; answers with a small bilingual page
router.get('/confirm', async (req, res) => {
  const result = await confirmToken(req.query.token);
  const [titleEn, titleTr, textEn, textTr] = PAGE_TEXT[result.ok ? 'ok' : result.reason];
  const uni = result.ok ? ` <b>${escapeHtml(result.university_name)}</b>` : '';
  res.status(result.ok ? 200 : 400).type('html').send(`<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>SportConnect Istanbul</title>
<style>body{font-family:system-ui,sans-serif;max-width:32rem;margin:4rem auto;padding:0 1rem;line-height:1.5}h1{font-size:1.4rem}</style>
</head><body>
<h1>${titleEn}</h1><p>${textEn}${uni}.</p>
<h1 lang="tr">${titleTr}</h1><p lang="tr">${textTr}${uni}.</p>
</body></html>`);
});

// POST /api/v1/verification/confirm { token } — same as the link, for the app
router.post('/confirm', async (req, res) => {
  const result = await confirmToken(req.body?.token);
  if (!result.ok) throw new ApiError(400, result.reason, 'Verification failed.');
  res.json({ verified: true, university_name: result.university_name });
});

module.exports = router;
