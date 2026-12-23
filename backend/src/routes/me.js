const express = require('express');
const { checkPassword } = require('../services/passwords');
const db = require('../db');
const { unauthorized, validation } = require('../errors');
const { optionalText, optionalEnum, throwIfAny, POSITIONS, SKILL_LEVELS } = require('../validation');
const { requireAuth } = require('../middleware/auth');
const { getProfile } = require('../services/profiles');
const { MATCH_SELECT, shapeMatch, lockMatch } = require('../services/matches');
const { matchesToRate } = require('../services/ratings');
const { notify } = require('../services/notifications');
const { cancelMatch } = require('./matches');

const router = express.Router();
router.use(requireAuth);

// GET /api/v1/me
router.get('/', async (req, res) => {
  res.json({ user: await getProfile(req.user.id) });
});

// PATCH /api/v1/me { full_name, district, position, skill_level }
router.patch('/', async (req, res) => {
  const body = req.body || {};
  const fields = {};
  const updates = {};

  if (body.full_name !== undefined) {
    if (typeof body.full_name !== 'string' || !body.full_name.trim() || body.full_name.trim().length > 100) {
      fields.full_name = 'Full name is required (at most 100 characters).';
    } else updates.full_name = body.full_name.trim();
  }
  const district = optionalText(body.district, 'district', 100, fields);
  if (district !== undefined) updates.district = district;
  const position = optionalEnum(body.position, 'position', POSITIONS, fields);
  if (position !== undefined) updates.position = position;
  const skill = optionalEnum(body.skill_level, 'skill_level', SKILL_LEVELS, fields);
  if (skill !== undefined) updates.skill_level = skill;
  throwIfAny(fields);

  const keys = Object.keys(updates);
  if (keys.length > 0) {
    const sets = keys.map((k, i) => `${k} = $${i + 2}`).join(', ');
    await db.query(`UPDATE users SET ${sets} WHERE id = $1`, [req.user.id, ...keys.map((k) => updates[k])]);
  }
  res.json({ user: await getProfile(req.user.id) });
});

// GET /api/v1/me/matches?scope=upcoming|past — matches I'm playing in (or hosted); to_rate: I can still rate it
router.get('/matches', async (req, res) => {
  const past = req.query.scope === 'past';
  const { rows } = await db.query(
    `${MATCH_SELECT}
     WHERE EXISTS (SELECT 1 FROM match_participants p
                   WHERE p.match_id = m.id AND p.user_id = $1 AND p.status <> 'left')
       AND ${past ? `(s.end_time <= now() OR m.status = 'cancelled')` : `s.end_time > now() AND m.status <> 'cancelled'`}
     ORDER BY s.start_time ${past ? 'DESC' : 'ASC'} LIMIT 100`,
    [req.user.id]
  );
  const toRate = past ? await matchesToRate(req.user.id) : new Set();
  res.json({ matches: rows.map((r) => ({ ...shapeMatch(r), to_rate: toRate.has(r.id) })) });
});

// GET /api/v1/me/export — KVKK: all personal data as a downloadable JSON file
router.get('/export', async (req, res) => {
  const id = req.user.id;
  const [user, matches, verifications, notifications, matchRatings, given, received, messages, resets] = await Promise.all([
    db.query(
      `SELECT u.id, u.email, u.full_name, u.role, u.status, u.district, u.position, u.skill_level,
              u.edu_email, u.is_edu_verified, un.name AS university_name,
              u.reliability_score, u.privacy_accepted_at, u.created_at
       FROM users u LEFT JOIN universities un ON un.id = u.university_id WHERE u.id = $1`,
      [id]
    ),
    db.query(
      `SELECT m.id AS match_id, (m.host_id = $1) AS was_host, m.format, m.status AS match_status,
              v.name AS venue_name, s.start_time, s.end_time,
              p.status AS participation_status, p.joined_at, p.left_at, p.left_late
       FROM match_participants p
       JOIN matches m ON m.id = p.match_id
       JOIN venue_time_slots s ON s.id = m.venue_slot_id
       JOIN venues v ON v.id = s.venue_id
       WHERE p.user_id = $1 ORDER BY s.start_time`,
      [id]
    ),
    db.query(
      `SELECT target_edu_email, is_used, expires_at, created_at FROM user_verifications
       WHERE user_id = $1 ORDER BY created_at`,
      [id]
    ),
    db.query('SELECT type, payload, read_at, created_at FROM notifications WHERE user_id = $1 ORDER BY created_at', [id]),
    db.query('SELECT match_id, score, created_at FROM match_ratings WHERE user_id = $1 ORDER BY created_at', [id]),
    db.query('SELECT match_id, ratee_id AS player_id, score::float, feedback_tag, created_at FROM ratings WHERE rater_id = $1 ORDER BY created_at', [id]),
    // Without the names of the raters, and not before everyone can see them
    db.query('SELECT match_id, score::float, feedback_tag, is_counted FROM ratings WHERE ratee_id = $1 AND is_revealed ORDER BY match_id, score', [id]),
    db.query(
      `SELECT match_id, CASE room WHEN 'all' THEN 'all' ELSE 'team' END AS room, body, created_at
       FROM match_messages WHERE user_id = $1 ORDER BY id`,
      [id]
    ),
    db.query('SELECT created_at, expires_at, used_at FROM password_resets WHERE user_id = $1 ORDER BY created_at', [id]),
  ]);

  res.attachment('sportconnect-my-data.json').json({
    exported_at: new Date().toISOString(),
    profile: user.rows[0],
    matches: matches.rows,
    verification_requests: verifications.rows,
    notifications: notifications.rows,
    match_ratings: matchRatings.rows,
    ratings_given: given.rows,
    ratings_received: received.rows,
    chat_messages: messages.rows,
    password_reset_requests: resets.rows,
  });
});

// DELETE /api/v1/me { password } — KVKK: anonymize the account right away.
// Future matches the user hosts are cancelled; future matches they joined are left.
router.delete('/', async (req, res) => {
  if (typeof req.body?.password !== 'string') throw validation({ password: 'Confirm with your password.' });

  await db.withTransaction(async (client) => {
    const user = (await client.query(
      'SELECT id, full_name, password_hash FROM users WHERE id = $1 FOR UPDATE', [req.user.id]
    )).rows[0];
    if (!(await checkPassword(req.body.password, user.password_hash))) {
      throw unauthorized('INVALID_CREDENTIALS', 'Password is incorrect.');
    }

    const upcoming = await client.query(
      `SELECT m.id, m.host_id FROM match_participants p
       JOIN matches m ON m.id = p.match_id
       JOIN venue_time_slots s ON s.id = m.venue_slot_id
       WHERE p.user_id = $1 AND p.status = 'confirmed' AND m.status IN ('open', 'full') AND s.start_time > now()`,
      [user.id]
    );
    for (const row of upcoming.rows) {
      const match = await lockMatch(client, row.id);
      if (match.host_id === user.id) {
        await cancelMatch(client, match);
      } else {
        await client.query(
          `UPDATE match_participants SET status = 'left', left_at = now(), left_late = FALSE
           WHERE match_id = $1 AND user_id = $2`,
          [match.id, user.id]
        );
        if (match.status === 'full') await client.query(`UPDATE matches SET status = 'open' WHERE id = $1`, [match.id]);
        await notify(client, [match.host_id], 'player_left', {
          match_id: match.id, venue_name: match.venue_name, start_time: match.start_time,
          player_id: user.id, player_name: 'Deleted player', late: false,
        });
      }
    }

    await client.query('DELETE FROM user_verifications WHERE user_id = $1', [user.id]);
    await client.query('DELETE FROM password_resets WHERE user_id = $1', [user.id]);
    await client.query('DELETE FROM notifications WHERE user_id = $1', [user.id]);
    await client.query('DELETE FROM match_messages WHERE user_id = $1', [user.id]);
    // What others said about this user goes; the ratings they gave stay, without a name
    await client.query('DELETE FROM ratings WHERE ratee_id = $1', [user.id]);
    // Other players' notifications mention this user by name ("... joined your match")
    await client.query(
      `UPDATE notifications SET payload = jsonb_set(payload, '{player_name}', '"Deleted player"')
       WHERE payload->>'player_id' = $1::text`,
      [user.id]
    );
    await client.query(
      `UPDATE users SET email = 'deleted+' || id || '@deleted.invalid', full_name = 'Deleted player',
              password_hash = '!', district = NULL, position = NULL, skill_level = NULL,
              edu_email = NULL, is_edu_verified = FALSE, university_id = NULL, reliability_score = 4,
              status = 'deleted', deleted_at = now()
       WHERE id = $1`,
      [user.id]
    );
  });

  res.status(204).end();
});

module.exports = router;
