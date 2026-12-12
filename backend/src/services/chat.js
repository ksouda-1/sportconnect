const db = require('../db');

/** Players can write until this long after the match ends (the same time they have to rate it). */
const POST_HOURS_AFTER = 24;
/** Messages are deleted this long after the match ends: they are only needed to organize the game. */
const KEEP_DAYS = 30;
/** At most this many messages per player per match in one minute. */
const MAX_PER_MINUTE = 20;
const MAX_LENGTH = 500;

/** Delete the messages of matches that ended more than KEEP_DAYS ago. */
async function deleteOldMessages() {
  const { rowCount } = await db.query(
    `DELETE FROM match_messages msg USING matches m, venue_time_slots s
     WHERE m.id = msg.match_id AND s.id = m.venue_slot_id AND s.end_time < now() - make_interval(days => $1)`,
    [KEEP_DAYS]
  );
  return rowCount;
}

/** Run deleteOldMessages now and then every hour. */
function startChatCleanupJob() {
  const run = () =>
    deleteOldMessages()
      .then((n) => n > 0 && console.log(`🧹 Deleted ${n} old chat messages`))
      .catch((err) => console.error('❌ Chat clean-up failed:', err.message));
  run();
  return setInterval(run, 60 * 60 * 1000);
}

module.exports = { POST_HOURS_AFTER, KEEP_DAYS, MAX_PER_MINUTE, MAX_LENGTH, deleteOldMessages, startChatCleanupJob };
