const db = require('../db');
const { notFound, conflict } = require('../errors');
const { photoUrl } = require('./venuePhotos');

/** Capacity per format (SRS BR-5.1). The minimum is shown as a hint only in Project I. */
const FORMATS = {
  '5v5': { min: 8, max: 12 },
  '7v7': { min: 12, max: 16 },
  '11v11': { min: 18, max: 24 },
};

/** Each match has two teams; each holds half the places. */
const TEAMS = ['A', 'B'];
const teamSize = (match) => Math.floor(match.max_players / 2);

const LATE_LEAVE_HOURS = 4;   // leaving within 4h of kickoff is recorded as late
const LATE_CANCEL_HOURS = 6;  // cancelling within 6h of kickoff is recorded as late

const MATCH_SELECT = `
  SELECT m.id, m.host_id, m.format, m.min_players, m.max_players, m.skill_level, m.description,
         m.is_campus_only, m.university_id, un.name AS university_name,
         m.status, m.cancelled_at, m.cancelled_late, m.created_at,
         s.id AS slot_id, s.start_time, s.end_time, s.price,
         v.id AS venue_id, v.name AS venue_name, v.district, v.address, v.pitch_type, v.phone, v.is_estimate,
         v.photo, v.photo_credit,
         h.full_name AS host_name,
         (SELECT count(*)::int FROM match_participants p
           WHERE p.match_id = m.id AND p.status <> 'left') AS player_count
  FROM matches m
  JOIN venue_time_slots s ON s.id = m.venue_slot_id
  JOIN venues v ON v.id = s.venue_id
  LEFT JOIN users h ON h.id = m.host_id
  LEFT JOIN universities un ON un.id = m.university_id`;

/** Turn a row from MATCH_SELECT into the API shape. */
function shapeMatch(row, now = new Date()) {
  let status = row.status;
  if ((status === 'open' || status === 'full') && row.end_time <= now) status = 'completed';
  const price = Number(row.price);
  return {
    id: row.id,
    format: row.format,
    status,
    has_started: row.start_time <= now,
    start_time: row.start_time,
    end_time: row.end_time,
    skill_level: row.skill_level,
    description: row.description,
    is_campus_only: row.is_campus_only,
    campus: row.is_campus_only ? { university_id: row.university_id, university_name: row.university_name } : null,
    player_count: row.player_count,
    min_players: row.min_players,
    max_players: row.max_players,
    spots_left: Math.max(row.max_players - row.player_count, 0),
    price,
    // Indicative share only: players pay at the venue (SRS BR-6.6)
    price_per_player: Math.round(price / Math.max(row.player_count, 1)),
    host: row.host_id ? { id: row.host_id, full_name: row.host_name } : null,
    venue: {
      id: row.venue_id,
      name: row.venue_name,
      district: row.district,
      address: row.address,
      pitch_type: row.pitch_type,
      phone: row.phone,
      is_estimate: row.is_estimate,
      photo_url: photoUrl(row.photo),
      photo_credit: photoUrl(row.photo) && row.photo_credit,
    },
    slot_id: row.slot_id,
    cancelled_at: row.cancelled_at,
    cancelled_late: row.cancelled_late,
  };
}

async function getMatch(matchId, client = db) {
  const { rows } = await client.query(`${MATCH_SELECT} WHERE m.id = $1`, [matchId]);
  if (!rows[0]) throw notFound('Match');
  const match = shapeMatch(rows[0]);
  const roster = await client.query(
    `SELECT u.id, u.full_name, u.position, u.skill_level, p.team, p.joined_at,
            (u.id = $2) AS is_host
     FROM match_participants p JOIN users u ON u.id = p.user_id
     WHERE p.match_id = $1 AND p.status <> 'left'
     ORDER BY is_host DESC, p.joined_at`,
    [matchId, rows[0].host_id]
  );
  match.players = roster.rows;
  match.team_size = teamSize(match);
  match.teams = Object.fromEntries(TEAMS.map((t) => [t, roster.rows.filter((p) => p.team === t).length]));
  return match;
}

/** Lock and load the match row with its slot times. */
async function lockMatch(client, matchId) {
  const row = (await client.query(
    `SELECT m.id, m.host_id, m.status, m.max_players, m.is_campus_only, m.university_id,
            s.id AS slot_id, s.start_time, s.end_time, v.name AS venue_name
     FROM matches m
     JOIN venue_time_slots s ON s.id = m.venue_slot_id
     JOIN venues v ON v.id = s.venue_id
     WHERE m.id = $1 FOR UPDATE OF m`,
    [matchId]
  )).rows[0];
  if (!row) throw notFound('Match');
  return row;
}

/** Players in each team of a locked match, counting only those still coming. */
async function teamCounts(client, matchId) {
  const { rows } = await client.query(
    `SELECT team, count(*)::int AS n FROM match_participants
     WHERE match_id = $1 AND status = 'confirmed' GROUP BY team`,
    [matchId]
  );
  const counts = { A: 0, B: 0 };
  for (const r of rows) counts[r.team] = r.n;
  return counts;
}

/**
 * The team a new player goes to: the one asked for if it has room, otherwise the one with more room.
 * Call only after checking that the match isn't full.
 */
function pickTeam(requested, counts, size) {
  if (requested) {
    if (counts[requested] >= size) throw conflict('TEAM_FULL', 'This team is full. Pick the other one.');
    return requested;
  }
  return counts.B < counts.A ? 'B' : 'A';
}

/**
 * Find a non-cancelled, not-yet-finished match the user plays in that overlaps [start, end).
 * Design spec Rule 2: such a sign-up is rejected with 409.
 */
async function findOverlappingMatch(client, userId, start, end, excludeMatchId = null) {
  const { rows } = await client.query(
    `SELECT m.id, s.start_time, s.end_time, v.name AS venue_name
     FROM match_participants p
     JOIN matches m ON m.id = p.match_id
     JOIN venue_time_slots s ON s.id = m.venue_slot_id
     JOIN venues v ON v.id = s.venue_id
     WHERE p.user_id = $1 AND p.status = 'confirmed'
       AND m.status IN ('open', 'full')
       AND tstzrange(s.start_time, s.end_time) && tstzrange($2, $3)
       AND ($4::uuid IS NULL OR m.id <> $4)
     LIMIT 1`,
    [userId, start, end, excludeMatchId]
  );
  return rows[0] || null;
}

module.exports = {
  FORMATS, TEAMS, teamSize, LATE_LEAVE_HOURS, LATE_CANCEL_HOURS, MATCH_SELECT,
  shapeMatch, getMatch, lockMatch, teamCounts, pickTeam, findOverlappingMatch,
};
