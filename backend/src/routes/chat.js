const express = require('express');
const db = require('../db');
const { conflict, forbidden, notFound, ApiError } = require('../errors');
const { throwIfAny } = require('../validation');
const { requireAuth } = require('../middleware/auth');
const { POST_HOURS_AFTER, MAX_PER_MINUTE, MAX_LENGTH } = require('../services/chat');

/*
 * The chat of a match has two rooms for each player: "all" (everyone in the match) and "team"
 * (only their own team; the other team can't read it). Only players in the match can read or write.
 * The app asks for new messages every few seconds with ?after=<id of the last one it has>.
 */
const router = express.Router({ mergeParams: true });
router.use(requireAuth);

const ROOMS = ['all', 'team'];
const PAGE = 200;

/** The match and this player's place in it. Players who left can't see the chat any more. */
async function chatAccess(matchId, userId) {
  const { rows } = await db.query(
    `SELECT m.id, m.status, s.end_time, p.team
     FROM matches m
     JOIN venue_time_slots s ON s.id = m.venue_slot_id
     LEFT JOIN match_participants p ON p.match_id = m.id AND p.user_id = $2 AND p.status <> 'left'
     WHERE m.id = $1`,
    [matchId, userId]
  );
  const row = rows[0];
  if (!row) throw notFound('Match');
  if (!row.team) throw forbidden('NOT_IN_MATCH', 'Only players in this match can use its chat.');
  const canPost = row.status !== 'cancelled' && Date.now() < row.end_time.getTime() + POST_HOURS_AFTER * 3600e3;
  return { team: row.team, canPost };
}

function roomOf(value, fields) {
  if (!ROOMS.includes(value)) fields.room = `Must be one of: ${ROOMS.join(', ')}.`;
  return value;
}

const stored = (room, team) => (room === 'team' ? team : 'all');

const shape = (row, userId) => ({
  id: row.id,
  body: row.body,
  created_at: row.created_at,
  user: { id: row.user_id, full_name: row.full_name },
  is_mine: row.user_id === userId,
});

// GET /api/v1/matches/:id/chat?room=all|team&after=<message id>
// Without "after": the last 200 messages. With it: the ones after that message, oldest first.
router.get('/', async (req, res) => {
  const fields = {};
  const room = roomOf(req.query.room, fields);
  const after = req.query.after;
  if (after !== undefined && !/^\d{1,18}$/.test(after)) fields.after = 'Must be a message id.';
  throwIfAny(fields);

  const { team, canPost } = await chatAccess(req.params.id, req.user.id);
  const params = [req.params.id, stored(room, team), PAGE];
  const { rows } = await db.query(
    after === undefined
      ? `SELECT * FROM (
           SELECT msg.id, msg.body, msg.created_at, u.id AS user_id, u.full_name
           FROM match_messages msg JOIN users u ON u.id = msg.user_id
           WHERE msg.match_id = $1 AND msg.room = $2 ORDER BY msg.id DESC LIMIT $3) last ORDER BY id`
      : `SELECT msg.id, msg.body, msg.created_at, u.id AS user_id, u.full_name
         FROM match_messages msg JOIN users u ON u.id = msg.user_id
         WHERE msg.match_id = $1 AND msg.room = $2 AND msg.id > $4 ORDER BY msg.id LIMIT $3`,
    after === undefined ? params : [...params, after]
  );
  res.json({ room, team, can_post: canPost, messages: rows.map((r) => shape(r, req.user.id)) });
});

// POST /api/v1/matches/:id/chat { room: 'all' | 'team', body }
router.post('/', async (req, res) => {
  const fields = {};
  const room = roomOf(req.body?.room, fields);
  const text = typeof req.body?.body === 'string' ? req.body.body.trim() : '';
  if (text.length === 0 || text.length > MAX_LENGTH) fields.body = `Must be text of 1 to ${MAX_LENGTH} characters.`;
  throwIfAny(fields);

  const { team, canPost } = await chatAccess(req.params.id, req.user.id);
  if (!canPost) throw conflict('CHAT_CLOSED', 'This chat is closed.');

  const recent = (await db.query(
    `SELECT count(*)::int AS n FROM match_messages
     WHERE match_id = $1 AND user_id = $2 AND created_at > now() - interval '1 minute'`,
    [req.params.id, req.user.id]
  )).rows[0].n;
  if (recent >= MAX_PER_MINUTE) throw new ApiError(429, 'CHAT_TOO_FAST', 'Too many messages. Wait a moment.');

  const { rows } = await db.query(
    `WITH msg AS (
       INSERT INTO match_messages (match_id, user_id, room, body) VALUES ($1, $2, $3, $4)
       RETURNING id, body, created_at, user_id)
     SELECT msg.*, u.full_name FROM msg JOIN users u ON u.id = msg.user_id`,
    [req.params.id, req.user.id, stored(room, team), text]
  );
  res.status(201).json({ message: shape(rows[0], req.user.id) });
});

module.exports = router;
