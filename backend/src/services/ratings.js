/**
 * Ratings after a match, honor, no-shows and the reliability score.
 * Rules: SRS v2.1 BR-1 to BR-3, with honor in place of stars for players. People complain sooner than they praise,
 * so an opinion can only raise a player's score. Only no-shows, late leaves and late cancellations lower it.
 *
 * 1. When a match ends, its players get 24 hours to rate the match (1 to 5 stars), honor others and report who didn't come.
 * 2. Nobody sees anything until everyone has rated the match, or the 24 hours are over. Then all is revealed together.
 * 3. A player counts as a no-show when at least 2 players, and at least half of the others, say so.
 * 4. Honors and good match ratings (4 or 5 stars) both count as 5 stars; only their weight differs: 1 for two or more
 *    honors, 0.5 for one, 0.25 for a player nobody honored in a match someone liked. Always 5, because anything less
 *    would pull a higher score down. A worse match says nothing about its players.
 * 5. The score of every player is worked out again from all the evidence about them.
 */
const db = require('../db');
const { lockMatch } = require('./matches');
const { notify } = require('./notifications');

const RATING_HOURS = 24;
const HONOR_SCORE = 5;
const GOOD_MATCH = 4;          // from this many stars, a match rating also counts for its players
const GOOD_MATCH_WEIGHT = 0.25; // what that counts for a player nobody honored; an honor is 0.5, two or more are 1
const VERIFIED_AFTER = 3;      // rated matches until a player is no longer a "new member" (BR-1.6)
const REPEAT_DAYS = 14;        // what the same player gives the same player counts once in this time (BR-1.5)
const NO_SHOW_CLAIMS = 2;      // BR-3.2, together with "at least half of the others"

/** The score starts at 4.0, which weighs as much as 3 matches; evidence halves in value in about 139 days (BR-1.2). */
const PRIOR = 4.0;
const PRIOR_WEIGHT = 3.0;
const DECAY_PER_DAY = 0.005;

const ratingClosesAt = (match) => new Date(match.end_time.getTime() + RATING_HOURS * 3600e3);

/** Players of a match whose account still exists. Deleted players can't rate and are not rated. */
async function ratablePlayers(client, matchId) {
  const { rows } = await client.query(
    `SELECT p.user_id FROM match_participants p JOIN users u ON u.id = p.user_id
     WHERE p.match_id = $1 AND p.status <> 'left' AND u.status <> 'deleted'`,
    [matchId]
  );
  return rows.map((r) => r.user_id);
}

/**
 * Work out the reliability score of these users from all the evidence (BR-1.1, 1.2, 1.4):
 * each rated match, no-show, late leave and late cancellation has a value (q), a weight (v) and a date.
 */
async function updateScores(client, userIds) {
  await client.query(
    `WITH evidence AS (
       SELECT r.ratee_id AS user_id, $5::float AS q, s.end_time AS at,
              CASE count(*) FILTER (WHERE r.feedback_tag = 'honor') WHEN 0 THEN $6::float WHEN 1 THEN 0.5 ELSE 1 END AS v
       FROM ratings r JOIN matches m ON m.id = r.match_id JOIN venue_time_slots s ON s.id = m.venue_slot_id
       WHERE r.ratee_id = ANY($1) AND r.is_counted
       GROUP BY r.ratee_id, r.match_id, s.end_time
       UNION ALL
       SELECT p.user_id, 1, s.end_time, 1
       FROM match_participants p JOIN matches m ON m.id = p.match_id JOIN venue_time_slots s ON s.id = m.venue_slot_id
       WHERE p.user_id = ANY($1) AND p.status = 'no_show'
       UNION ALL
       SELECT user_id, 2, left_at, 0.5 FROM match_participants WHERE user_id = ANY($1) AND status = 'left' AND left_late
       UNION ALL
       SELECT host_id, 2, cancelled_at, 1 FROM matches WHERE host_id = ANY($1) AND cancelled_late
     ), totals AS (
       SELECT user_id, sum(v) AS mass, sum(w * v * q) / sum(w * v) AS mean
       FROM (SELECT *, exp(-$4::float * extract(epoch FROM now() - at)::float / 86400) AS w FROM evidence) e
       GROUP BY user_id
     )
     UPDATE users u SET reliability_score =
       COALESCE((SELECT ($2::float * $3::float + mass * mean) / ($3::float + mass) FROM totals t WHERE t.user_id = u.id), $2::float)
     WHERE u.id = ANY($1)`,
    [userIds, PRIOR, PRIOR_WEIGHT, DECAY_PER_DAY, HONOR_SCORE, GOOD_MATCH_WEIGHT]
  );
}

/**
 * Reveal the ratings of a match locked by the caller, if it is time.
 * Marks no-shows, updates the scores and tells the players.
 */
async function revealIfDue(client, match) {
  const players = await ratablePlayers(client, match.id);
  const { rows } = await client.query(
    `SELECT EXISTS (SELECT 1 FROM match_ratings WHERE match_id = $1 AND NOT is_revealed)
         OR EXISTS (SELECT 1 FROM ratings WHERE match_id = $1 AND NOT is_revealed) AS pending,
            (SELECT count(*)::int FROM match_ratings WHERE match_id = $1 AND user_id = ANY($2)) AS n`,
    [match.id, players]
  );
  if (!rows[0].pending) return false;
  const complete = rows[0].n === players.length;
  if (!complete && ratingClosesAt(match) > new Date()) return false;

  // Always in the same order, so that two matches with the same players can't block each other
  await client.query('SELECT 1 FROM users WHERE id = ANY($1) ORDER BY id FOR UPDATE', [players]);

  await client.query(
    `UPDATE match_participants p SET status = 'no_show'
     WHERE p.match_id = $1 AND p.status = 'confirmed' AND p.user_id = ANY($2) AND EXISTS (
       SELECT 1 FROM ratings r WHERE r.match_id = $1 AND r.ratee_id = p.user_id AND r.feedback_tag = 'no_show'
       HAVING count(*) >= $3
          AND count(*) * 2 >= (SELECT count(*) - 1 FROM match_participants o WHERE o.match_id = $1 AND o.status <> 'left'))`,
    [match.id, players, NO_SHOW_CLAIMS]
  );
  await client.query(
    `INSERT INTO ratings (match_id, rater_id, ratee_id, score)
     SELECT $1, mr.user_id, p.user_id, mr.score
     FROM match_ratings mr
     JOIN match_participants me ON me.match_id = mr.match_id AND me.user_id = mr.user_id AND me.status = 'confirmed'
     JOIN match_participants p ON p.match_id = mr.match_id AND p.user_id <> mr.user_id AND p.status = 'confirmed'
     WHERE mr.match_id = $1 AND mr.score >= $3 AND p.user_id = ANY($2)
     ON CONFLICT (match_id, rater_id, ratee_id) DO NOTHING`,
    [match.id, players, GOOD_MATCH]
  );
  await client.query('UPDATE match_ratings SET is_revealed = TRUE WHERE match_id = $1', [match.id]);
  // It counts unless the player turned out to be a no-show, or the same rater already counted for them recently.
  // Only another honor can stand in the way of an honor.
  await client.query(
    `UPDATE ratings r SET is_revealed = TRUE, is_counted = (
         r.score IS NOT NULL
         AND EXISTS (SELECT 1 FROM match_participants p
                     WHERE p.match_id = r.match_id AND p.user_id = r.ratee_id AND p.status = 'confirmed')
         AND NOT EXISTS (
           SELECT 1 FROM ratings o JOIN matches m ON m.id = o.match_id JOIN venue_time_slots s ON s.id = m.venue_slot_id
           WHERE o.rater_id = r.rater_id AND o.ratee_id = r.ratee_id AND o.is_counted
             AND (r.feedback_tag IS NULL OR o.feedback_tag = 'honor')
             AND s.end_time > $2::timestamptz - make_interval(days => $3)
             AND s.end_time < $2::timestamptz + make_interval(days => $3)))
     WHERE r.match_id = $1`,
    [match.id, match.end_time, REPEAT_DAYS]
  );
  await updateScores(client, players);
  await notify(client, players, 'ratings_revealed', {
    match_id: match.id, venue_name: match.venue_name, start_time: match.start_time,
  });
  return true;
}

/** Mark finished matches as completed and invite their players to rate them (FR-2.15). */
async function openRatings() {
  return db.withTransaction(async (client) => {
    const { rows } = await client.query(
      `UPDATE matches m SET status = 'completed'
       FROM venue_time_slots s JOIN venues v ON v.id = s.venue_id
       WHERE s.id = m.venue_slot_id AND m.status IN ('open', 'full') AND s.end_time <= now()
       RETURNING m.id, v.name AS venue_name, s.start_time, s.end_time`
    );
    for (const match of rows) {
      if (ratingClosesAt(match) <= new Date()) continue; // the server was off for a day
      const players = await ratablePlayers(client, match.id);
      if (players.length < 2) continue;
      await notify(client, players, 'ratings_open', {
        match_id: match.id, venue_name: match.venue_name, start_time: match.start_time,
      });
    }
    return rows.length;
  });
}

/** Reveal the ratings of every match whose 24 hours are over (FR-2.17). */
async function revealClosed() {
  const { rows } = await db.query(
    `SELECT m.id FROM matches m JOIN venue_time_slots s ON s.id = m.venue_slot_id
     WHERE s.end_time <= now() - make_interval(hours => $1)
       AND (EXISTS (SELECT 1 FROM match_ratings r WHERE r.match_id = m.id AND NOT r.is_revealed)
         OR EXISTS (SELECT 1 FROM ratings r WHERE r.match_id = m.id AND NOT r.is_revealed))
     ORDER BY s.end_time`,
    [RATING_HOURS]
  );
  for (const { id } of rows) {
    await db.withTransaction(async (client) => revealIfDue(client, await lockMatch(client, id)));
  }
  return rows.length;
}

/** Do both now and then every 5 minutes. */
function startRatingJob() {
  const run = () =>
    openRatings()
      .then(revealClosed)
      .catch((err) => console.error('❌ Rating job failed:', err.message));
  run();
  return setInterval(run, 5 * 60 * 1000);
}

/** The finished matches this user can still rate, and has not rated yet. */
async function matchesToRate(userId) {
  const { rows } = await db.query(
    `SELECT m.id FROM matches m
     JOIN venue_time_slots s ON s.id = m.venue_slot_id
     JOIN match_participants me ON me.match_id = m.id AND me.user_id = $1 AND me.status <> 'left'
     WHERE m.status <> 'cancelled' AND s.end_time <= now() AND s.end_time > now() - make_interval(hours => $2)
       AND NOT EXISTS (SELECT 1 FROM match_ratings r WHERE r.match_id = m.id AND (r.is_revealed OR r.user_id = $1))
       AND EXISTS (SELECT 1 FROM match_participants p WHERE p.match_id = m.id AND p.status <> 'left' AND p.user_id <> $1)`,
    [userId, RATING_HOURS]
  );
  return new Set(rows.map((r) => r.id));
}

module.exports = {
  HONOR_SCORE, VERIFIED_AFTER, ratingClosesAt, ratablePlayers, updateScores, revealIfDue, openRatings, revealClosed,
  startRatingJob, matchesToRate,
};
