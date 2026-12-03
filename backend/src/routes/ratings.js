const express = require('express');
const db = require('../db');
const { conflict, validation } = require('../errors');
const { throwIfAny } = require('../validation');
const { requireAuth } = require('../middleware/auth');
const { lockMatch } = require('../services/matches');
const { HONOR_SCORE, ratingClosesAt, ratablePlayers, revealIfDue } = require('../services/ratings');

const router = express.Router({ mergeParams: true });
router.use(requireAuth);

/** Only the players of a finished match can see or give its ratings. */
async function assertPlayedIn(client, match, userId) {
  if (match.status === 'cancelled') throw conflict('MATCH_CANCELLED', 'This match has been cancelled.');
  const { rowCount } = await client.query(
    `SELECT 1 FROM match_participants WHERE match_id = $1 AND user_id = $2 AND status <> 'left'`,
    [match.id, userId]
  );
  if (rowCount === 0) throw conflict('NOT_IN_MATCH', 'You are not in this match.');
  if (match.end_time > new Date()) throw conflict('MATCH_NOT_OVER', 'You can rate the match when the match is over.');
}

const isRevealed = async (client, matchId) =>
  (await client.query('SELECT 1 FROM match_ratings WHERE match_id = $1 AND is_revealed LIMIT 1', [matchId])).rowCount > 0;

/** What this player gave and, after the reveal, the results. Honors are counted without names. */
async function ratingsFor(client, match, userId) {
  const revealed = await isRevealed(client, match.id);
  const closesAt = ratingClosesAt(match);
  const rows = async (sql, params) => (await client.query(sql, params)).rows;
  const ids = async (sql, params) => (await rows(sql, params)).map((r) => r.id);
  const gave = (tag) => ids(
    'SELECT ratee_id AS id FROM ratings WHERE match_id = $1 AND rater_id = $2 AND feedback_tag = $3', [match.id, userId, tag]
  );
  const [mine] = await rows('SELECT score FROM match_ratings WHERE match_id = $1 AND user_id = $2', [match.id, userId]);
  const given = { match_score: mine?.score ?? null, honors: await gave('honor'), no_shows: await gave('no_show') };
  let results = null;
  if (revealed) {
    [results] = await rows(
      `SELECT count(*)::int AS match_raters, avg(score)::float AS match_average,
              (SELECT count(*)::int FROM ratings WHERE match_id = $1 AND ratee_id = $2 AND feedback_tag = 'honor') AS honors
       FROM match_ratings WHERE match_id = $1`,
      [match.id, userId]
    );
    results.no_shows = await ids(
      `SELECT user_id AS id FROM match_participants WHERE match_id = $1 AND status = 'no_show'`, [match.id]
    );
  }
  return {
    status: revealed ? 'revealed' : (closesAt > new Date() ? 'open' : 'closed'),
    closes_at: closesAt,
    players: (await ratablePlayers(client, match.id)).filter((id) => id !== userId),
    given,
    results,
  };
}

// GET /api/v1/matches/:id/ratings — for the players of a finished match
router.get('/', async (req, res) => {
  const ratings = await db.withTransaction(async (client) => {
    const match = await lockMatch(client, req.params.id);
    await assertPlayedIn(client, match, req.user.id);
    return ratingsFor(client, match, req.user.id);
  });
  res.json({ ratings });
});

// PUT /api/v1/matches/:id/ratings { match_score, honors: [player_id], no_shows: [player_id] }
// Replaces what this player gave before. Possible until everything is revealed.
router.put('/', async (req, res) => {
  const { match_score: score, honors = [], no_shows: noShows = [] } = req.body || {};
  const ratings = await db.withTransaction(async (client) => {
    const match = await lockMatch(client, req.params.id);
    await assertPlayedIn(client, match, req.user.id);
    if (ratingClosesAt(match) <= new Date() || await isRevealed(client, match.id)) {
      throw conflict('RATING_CLOSED', 'The ratings of this match are closed.');
    }

    const others = (await ratablePlayers(client, match.id)).filter((id) => id !== req.user.id);
    const fields = {};
    if (!(Number.isInteger(score) && score >= 1 && score <= 5)) fields.match_score = 'Must be 1 to 5.';
    for (const [name, list] of Object.entries({ honors, no_shows: noShows })) {
      if (!Array.isArray(list) || new Set(list).size !== list.length || !list.every((id) => others.includes(id))) {
        fields[name] = 'Must be other players of this match.';
      }
    }
    throwIfAny(fields);
    if (honors.some((id) => noShows.includes(id))) throw validation({ honors: "A player can't be honored and absent." });

    await client.query(
      `INSERT INTO match_ratings (match_id, user_id, score) VALUES ($1, $2, $3)
       ON CONFLICT (match_id, user_id) DO UPDATE SET score = EXCLUDED.score`,
      [match.id, req.user.id, score]
    );
    await client.query('DELETE FROM ratings WHERE match_id = $1 AND rater_id = $2', [match.id, req.user.id]);
    await client.query(
      `INSERT INTO ratings (match_id, rater_id, ratee_id, score, feedback_tag)
       SELECT $1::uuid, $2::uuid, unnest($3::uuid[]), $5::int, 'honor'
       UNION ALL SELECT $1::uuid, $2::uuid, unnest($4::uuid[]), NULL, 'no_show'`,
      [match.id, req.user.id, honors, noShows, HONOR_SCORE]
    );
    // The invitation is done, so the app stops asking
    await client.query(
      `UPDATE notifications SET read_at = now()
       WHERE user_id = $1 AND type = 'ratings_open' AND read_at IS NULL AND payload->>'match_id' = $2::text`,
      [req.user.id, match.id]
    );
    await revealIfDue(client, match);
    return ratingsFor(client, match, req.user.id);
  });
  res.json({ ratings });
});

module.exports = router;
