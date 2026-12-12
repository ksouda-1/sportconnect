const express = require('express');
const db = require('../db');
const { badRequest, forbidden, notFound, conflict } = require('../errors');
const { optionalText, optionalEnum, throwIfAny, SKILL_LEVELS } = require('../validation');
const { requireAuth } = require('../middleware/auth');
const { notify } = require('../services/notifications');
const {
  FORMATS, TEAMS, teamSize, LATE_LEAVE_HOURS, LATE_CANCEL_HOURS, MATCH_SELECT,
  shapeMatch, getMatch, lockMatch, teamCounts, pickTeam, findOverlappingMatch,
} = require('../services/matches');
const { updateScores } = require('../services/ratings');
const config = require('../config');

const router = express.Router();
const HOUR = 60 * 60 * 1000;
const DATE_RE = /^\d{4}-\d{2}-\d{2}$/;

function scheduleConflict(clash) {
  const err = conflict('SCHEDULE_CONFLICT', 'You already have a match at this time.');
  err.details = { conflicting_match: { id: clash.id, start_time: clash.start_time, end_time: clash.end_time, venue_name: clash.venue_name } };
  return err;
}

// GET /api/v1/matches — upcoming matches, filterable
//   ?district=Kadıköy &format=7v7 &date=2026-12-05 | &from=2026-12-01&to=2026-12-07
//   &venue_id=... &has_space=true &campus_only=true
router.get('/', async (req, res) => {
  const q = req.query;
  const where = [`m.status IN ('open', 'full')`, 's.start_time > now()'];
  const params = [];
  const add = (sql, value) => { params.push(value); where.push(sql.replace('?', `$${params.length}`)); };
  const fields = {};

  if (q.district) add('v.district = ?', q.district);
  if (q.format) {
    if (!FORMATS[q.format]) fields.format = `Must be one of: ${Object.keys(FORMATS).join(', ')}.`;
    else add('m.format = ?', q.format);
  }
  if (q.venue_id) add('v.id = ?', q.venue_id);
  for (const key of ['date', 'from', 'to']) {
    if (q[key] && !DATE_RE.test(q[key])) fields[key] = 'Use the format YYYY-MM-DD.';
  }
  throwIfAny(fields);

  // Dates are calendar days in Istanbul time
  const tz = config.timeZone;
  const from = q.date || q.from;
  const to = q.date || q.to;
  if (from) { params.push(from, tz); where.push(`s.start_time >= ($${params.length - 1}::date)::timestamp AT TIME ZONE $${params.length}`); }
  if (to) { params.push(to, tz); where.push(`s.start_time < ($${params.length - 1}::date + 1)::timestamp AT TIME ZONE $${params.length}`); }
  if (q.has_space === 'true') where.push(`m.status = 'open'`);
  if (q.campus_only === 'true') where.push('m.is_campus_only');

  const { rows } = await db.query(
    `${MATCH_SELECT} WHERE ${where.join(' AND ')} ORDER BY s.start_time LIMIT 100`,
    params
  );
  res.json({ matches: rows.map((r) => shapeMatch(r)) });
});

// GET /api/v1/matches/:id — details with roster
router.get('/:id', async (req, res) => {
  res.json({ match: await getMatch(req.params.id) });
});

// POST /api/v1/matches — create a match on a free slot; the host joins automatically
router.post('/', requireAuth, async (req, res) => {
  const body = req.body || {};
  const fields = {};
  if (typeof body.slot_id !== 'string') fields.slot_id = 'A slot is required.';
  if (!FORMATS[body.format]) fields.format = `Must be one of: ${Object.keys(FORMATS).join(', ')}.`;
  const skill = optionalEnum(body.skill_level, 'skill_level', [...SKILL_LEVELS, 'any'], fields);
  const description = optionalText(body.description, 'description', 500, fields);
  if (body.is_campus_only !== undefined && typeof body.is_campus_only !== 'boolean') {
    fields.is_campus_only = 'Must be true or false.';
  }
  const team = optionalEnum(body.team, 'team', TEAMS, fields) ?? 'A';
  throwIfAny(fields);
  const campusOnly = body.is_campus_only === true;

  const matchId = await db.withTransaction(async (client) => {
    // Lock the host row so the same user can't create/join two clashing matches at once
    const host = (await client.query(
      'SELECT id, is_edu_verified, university_id FROM users WHERE id = $1 FOR UPDATE', [req.user.id]
    )).rows[0];

    const slot = (await client.query(
      `SELECT s.id, s.start_time, s.end_time, s.status, s.price, v.formats
       FROM venue_time_slots s JOIN venues v ON v.id = s.venue_id
       WHERE s.id = $1 FOR UPDATE OF s`,
      [body.slot_id]
    )).rows[0];
    if (!slot) throw notFound('Slot');
    if (slot.start_time <= new Date()) throw badRequest('SLOT_IN_PAST', 'This slot has already started.');
    if (slot.status !== 'open') throw conflict('SLOT_UNAVAILABLE', 'This slot is no longer available.');
    if (!slot.formats.includes(body.format)) {
      throw badRequest('FORMAT_NOT_OFFERED', `This venue offers: ${slot.formats.join(', ')}.`);
    }
    if (campusOnly && !host.is_edu_verified) {
      throw forbidden('NOT_STUDENT_VERIFIED', 'Verify your university email to create campus-only matches.');
    }

    const clash = await findOverlappingMatch(client, host.id, slot.start_time, slot.end_time);
    if (clash) throw scheduleConflict(clash);

    const { min, max } = FORMATS[body.format];
    let match;
    try {
      match = (await client.query(
        `INSERT INTO matches (host_id, venue_slot_id, format, min_players, max_players, skill_level,
                              description, is_campus_only, university_id)
         VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9) RETURNING id`,
        [host.id, slot.id, body.format, min, max, skill ?? null, description ?? null,
          campusOnly, campusOnly ? host.university_id : null]
      )).rows[0];
    } catch (err) {
      if (err.code === '23505') throw conflict('SLOT_UNAVAILABLE', 'This slot is no longer available.');
      throw err;
    }
    await client.query(`UPDATE venue_time_slots SET status = 'booked' WHERE id = $1`, [slot.id]);
    await client.query('INSERT INTO match_participants (match_id, user_id, team) VALUES ($1, $2, $3)', [match.id, host.id, team]);
    return match.id;
  });

  res.status(201).json({ match: await getMatch(matchId) });
});

function assertNotOverOrCancelled(match) {
  if (match.status === 'cancelled') throw conflict('MATCH_CANCELLED', 'This match has been cancelled.');
  if (match.start_time <= new Date()) throw conflict('MATCH_STARTED', 'This match has already started.');
}

const notificationPayload = (match, extra = {}) => ({
  match_id: match.id, venue_name: match.venue_name, start_time: match.start_time, ...extra,
});

// POST /api/v1/matches/:id/join { team?: 'A' | 'B' } — without a team, the one with more room
router.post('/:id/join', requireAuth, async (req, res) => {
  const fields = {};
  const requested = optionalEnum(req.body?.team, 'team', TEAMS, fields);
  throwIfAny(fields);

  await db.withTransaction(async (client) => {
    const user = (await client.query(
      'SELECT id, full_name, is_edu_verified, university_id FROM users WHERE id = $1 FOR UPDATE', [req.user.id]
    )).rows[0];
    const match = await lockMatch(client, req.params.id);
    assertNotOverOrCancelled(match);

    const already = await client.query(
      `SELECT 1 FROM match_participants WHERE match_id = $1 AND user_id = $2 AND status = 'confirmed'`,
      [match.id, user.id]
    );
    if (already.rowCount > 0) throw conflict('ALREADY_JOINED', 'You are already in this match.');

    if (match.is_campus_only && !(user.is_edu_verified && user.university_id === match.university_id)) {
      throw forbidden('CAMPUS_ONLY', 'Only verified students of this university can join this match.');
    }

    const clash = await findOverlappingMatch(client, user.id, match.start_time, match.end_time, match.id);
    if (clash) throw scheduleConflict(clash);

    const count = (await client.query(
      `SELECT count(*)::int AS n FROM match_participants WHERE match_id = $1 AND status = 'confirmed'`, [match.id]
    )).rows[0].n;
    if (count >= match.max_players) throw conflict('MATCH_FULL', 'This match is full.');
    const team = pickTeam(requested, await teamCounts(client, match.id), teamSize(match));

    await client.query(
      `INSERT INTO match_participants (match_id, user_id, team) VALUES ($1, $2, $3)
       ON CONFLICT (match_id, user_id)
       DO UPDATE SET status = 'confirmed', team = $3, joined_at = now(), left_at = NULL, left_late = NULL`,
      [match.id, user.id, team]
    );
    await updateScores(client, [user.id]); // coming back undoes a late leave
    if (count + 1 >= match.max_players) {
      await client.query(`UPDATE matches SET status = 'full' WHERE id = $1`, [match.id]);
    }
    await notify(client, [match.host_id], 'player_joined',
      notificationPayload(match, { player_id: user.id, player_name: user.full_name }));
  });

  res.json({ match: await getMatch(req.params.id) });
});

// POST /api/v1/matches/:id/team { team: 'A' | 'B' } — a player in the match moves to the other side, before kickoff
router.post('/:id/team', requireAuth, async (req, res) => {
  const fields = {};
  const team = optionalEnum(req.body?.team, 'team', TEAMS, fields);
  if (!team) fields.team = fields.team || 'Must be one of: A, B.';
  throwIfAny(fields);

  await db.withTransaction(async (client) => {
    await client.query('SELECT 1 FROM users WHERE id = $1 FOR UPDATE', [req.user.id]);
    const match = await lockMatch(client, req.params.id);
    assertNotOverOrCancelled(match);
    const me = (await client.query(
      `SELECT team FROM match_participants WHERE match_id = $1 AND user_id = $2 AND status = 'confirmed'`,
      [match.id, req.user.id]
    )).rows[0];
    if (!me) throw conflict('NOT_IN_MATCH', 'You are not in this match.');
    if (me.team === team) return;
    const counts = await teamCounts(client, match.id);
    if (counts[team] >= teamSize(match)) throw conflict('TEAM_FULL', 'This team is full. Pick the other one.');
    await client.query(
      'UPDATE match_participants SET team = $3 WHERE match_id = $1 AND user_id = $2', [match.id, req.user.id, team]
    );
  });

  res.json({ match: await getMatch(req.params.id) });
});

// POST /api/v1/matches/:id/leave — non-host players, before kickoff
router.post('/:id/leave', requireAuth, async (req, res) => {
  let leftLate;
  await db.withTransaction(async (client) => {
    const user = (await client.query('SELECT id, full_name FROM users WHERE id = $1 FOR UPDATE', [req.user.id])).rows[0];
    const match = await lockMatch(client, req.params.id);
    if (match.host_id === req.user.id) {
      throw badRequest('HOST_CANNOT_LEAVE', 'The host cannot leave. Cancel the match instead.');
    }
    assertNotOverOrCancelled(match);

    leftLate = match.start_time.getTime() - Date.now() < LATE_LEAVE_HOURS * HOUR;
    const { rowCount } = await client.query(
      `UPDATE match_participants SET status = 'left', left_at = now(), left_late = $3
       WHERE match_id = $1 AND user_id = $2 AND status = 'confirmed'`,
      [match.id, req.user.id, leftLate]
    );
    if (rowCount === 0) throw conflict('NOT_IN_MATCH', 'You are not in this match.');

    if (match.status === 'full') await client.query(`UPDATE matches SET status = 'open' WHERE id = $1`, [match.id]);

    if (leftLate) await updateScores(client, [user.id]);
    await notify(client, [match.host_id], 'player_left',
      notificationPayload(match, { player_id: user.id, player_name: user.full_name, late: leftLate }));
  });

  res.json({ left_late: leftLate, match: await getMatch(req.params.id) });
});

// POST /api/v1/matches/:id/cancel — host only, before kickoff; frees the slot
router.post('/:id/cancel', requireAuth, async (req, res) => {
  await db.withTransaction(async (client) => {
    await client.query('SELECT 1 FROM users WHERE id = $1 FOR UPDATE', [req.user.id]);
    const match = await lockMatch(client, req.params.id);
    if (match.host_id !== req.user.id) throw forbidden('NOT_HOST', 'Only the host can cancel this match.');
    assertNotOverOrCancelled(match);
    await cancelMatch(client, match);
  });

  res.json({ match: await getMatch(req.params.id) });
});

/** Cancel a locked match: frees its slot and notifies the other players. Also used by account deletion. */
async function cancelMatch(client, match) {
  const late = match.start_time.getTime() - Date.now() < LATE_CANCEL_HOURS * HOUR;
  await client.query(
    `UPDATE matches SET status = 'cancelled', cancelled_at = now(), cancelled_late = $2 WHERE id = $1`,
    [match.id, late]
  );
  if (late) await updateScores(client, [match.host_id]);
  await client.query(`UPDATE venue_time_slots SET status = 'open' WHERE id = $1`, [match.slot_id]);
  const players = await client.query(
    `SELECT user_id FROM match_participants WHERE match_id = $1 AND status = 'confirmed' AND user_id <> $2`,
    [match.id, match.host_id]
  );
  await notify(client, players.rows.map((p) => p.user_id), 'match_cancelled', notificationPayload(match));
}

module.exports = router;
module.exports.cancelMatch = cancelMatch;
