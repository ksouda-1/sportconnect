const express = require('express');
const db = require('../db');
const { conflict } = require('../errors');
const { throwIfAny } = require('../validation');
const { requireAuth } = require('../middleware/auth');
const { lockMatch } = require('../services/matches');
const { TAGS, ratingClosesAt, ratablePlayers, revealIfDue } = require('../services/ratings');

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
  if (match.end_time > new Date()) throw conflict('MATCH_NOT_OVER', 'You can rate the players when the match is over.');
}

const isRevealed = async (client, matchId) =>
  (await client.query('SELECT 1 FROM ratings WHERE match_id = $1 AND is_revealed LIMIT 1', [matchId])).rowCount > 0;

/**
 * What this player gave and, after the reveal, what they received. Received ratings are summed up without names,
 * so that people can be honest.
 */
async function ratingsFor(client, match, userId) {
  const revealed = await isRevealed(client, match.id);
  const closesAt = ratingClosesAt(match);
  const rows = async (sql, params) => (await client.query(sql, params)).rows;
  const given = await rows(
    'SELECT ratee_id AS player_id, score, feedback_tag AS tag FROM ratings WHERE match_id = $1 AND rater_id = $2',
    [match.id, userId]
  );
  const [received] = await rows(
    `SELECT count(score)::int AS count, avg(score)::float AS average FROM ratings
     WHERE match_id = $1 AND ratee_id = $2 AND is_revealed`,
    [match.id, userId]
  );
  const tags = await rows(
    `SELECT feedback_tag AS tag, count(*)::int AS n FROM ratings
     WHERE match_id = $1 AND ratee_id = $2 AND is_revealed AND feedback_tag <> 'no_show' GROUP BY 1 ORDER BY 1`,
    [match.id, userId]
  );
  const noShows = await rows(`SELECT user_id FROM match_participants WHERE match_id = $1 AND status = 'no_show'`, [match.id]);
  return {
    status: revealed ? 'revealed' : (closesAt > new Date() ? 'open' : 'closed'),
    closes_at: closesAt,
    players: (await ratablePlayers(client, match.id)).filter((id) => id !== userId),
    given,
    received: revealed
      ? { ...received, tags: Object.fromEntries(tags.map((t) => [t.tag, t.n])) }
      : null,
    no_shows: noShows.map((r) => r.user_id),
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

// PUT /api/v1/matches/:id/ratings { ratings: [{ player_id, score, tag }] }
// Saves or changes ratings until they are revealed. Players left out keep the rating they had.
router.put('/', async (req, res) => {
  const list = req.body?.ratings;
  const ratings = await db.withTransaction(async (client) => {
    const match = await lockMatch(client, req.params.id);
    await assertPlayedIn(client, match, req.user.id);
    if (ratingClosesAt(match) <= new Date() || await isRevealed(client, match.id)) {
      throw conflict('RATING_CLOSED', 'The ratings of this match are closed.');
    }

    const fields = {};
    if (!Array.isArray(list) || list.length === 0) fields.ratings = 'Rate at least one player.';
    else {
      const others = (await ratablePlayers(client, match.id)).filter((id) => id !== req.user.id);
      const seen = new Set();
      for (const [i, r] of list.entries()) {
        const tag = r?.tag ?? null;
        if (!others.includes(r?.player_id) || seen.has(r.player_id)) fields[`ratings.${i}.player_id`] = 'Must be another player of this match, once.';
        else if (tag !== null && !TAGS.includes(tag)) fields[`ratings.${i}.tag`] = `Must be one of: ${TAGS.join(', ')}.`;
        else if (tag === 'no_show' ? r.score != null : !(Number.isInteger(r.score) && r.score >= 1 && r.score <= 5)) {
          fields[`ratings.${i}.score`] = 'Must be 1 to 5, or left out for a no-show.';
        }
        seen.add(r?.player_id);
      }
    }
    throwIfAny(fields);

    for (const r of list) {
      await client.query(
        `INSERT INTO ratings (match_id, rater_id, ratee_id, score, feedback_tag) VALUES ($1, $2, $3, $4, $5)
         ON CONFLICT (match_id, rater_id, ratee_id) DO UPDATE SET score = EXCLUDED.score, feedback_tag = EXCLUDED.feedback_tag`,
        [match.id, req.user.id, r.player_id, r.score ?? null, r.tag ?? null]
      );
    }
    await revealIfDue(client, match);
    return ratingsFor(client, match, req.user.id);
  });
  res.json({ ratings });
});

module.exports = router;
