/**
 * Create in-app notifications. Pass the transaction client so the notification
 * is saved only if the action that caused it succeeds.
 * Types: player_joined, player_left (to the host); match_cancelled, ratings_open, ratings_revealed (to participants).
 * The payload carries what the app needs to build a translated message.
 */
async function notify(client, userIds, type, payload) {
  const ids = [...new Set(userIds.filter(Boolean))];
  if (ids.length === 0) return;
  await client.query(
    `INSERT INTO notifications (user_id, type, payload)
     SELECT unnest($1::uuid[]), $2, $3`,
    [ids, type, JSON.stringify(payload)]
  );
}

module.exports = { notify };
