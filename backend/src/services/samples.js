/**
 * Sample players and upcoming matches, so the site looks alive in a demo or the public beta.
 * Used by scripts/add-samples.js (local, password Demo1234!) and by the server when SAMPLE_MATCHES=true.
 */
const bcrypt = require('bcryptjs');
const crypto = require('crypto');
const db = require('../db');
const { FORMATS } = require('./matches');
const { generateSlots } = require('./slots');

const PLAYERS = [
  ['Deniz Arslan', 'midfielder'], ['Mert Aydın', 'goalkeeper'], ['Emre Koç', 'defender'], ['Selin Acar', 'midfielder'],
  ['Kerem Şahin', 'forward'], ['Onur Yıldız', 'defender'], ['Tuna Güneş', 'goalkeeper'], ['Ege Polat', 'midfielder'],
  ['Baran Çelik', 'forward'], ['Yusuf Er', 'defender'], ['İrem Şen', 'defender'], ['Umut Sarı', 'midfielder'],
  ['Burak Taş', 'defender'], ['Zeynep Kurt', 'defender'], ['Ömer Kılıç', null], ['Elif Doğan', 'defender'],
  ['Arda Yalçın', null], ['Cem Özkan', 'forward'],
].map(([name, position], i) => ({ name, position, email: `sample${i + 1}@example.com` }));
const LEVELS = ['intermediate', 'beginner', 'advanced'];

// Days from today, hour in Istanbul, players; who hosts is different every time
const MATCHES = [
  { day: 1, hour: 20, venue: 'Edirnekapı Surdibi Halısahalar', format: '7v7', players: 13, skill: 'intermediate', note: 'Friendly game. Bring one dark and one light shirt.' },
  { day: 1, hour: 21, venue: 'Göztepe Spor Tesisleri', format: '5v5', players: 9, campus: true, note: 'Altınbaş students, all levels welcome.' },
  { day: 2, hour: 22, venue: 'Futbol Center Halı Saha', format: '7v7', players: 16 },
  { day: 3, hour: 13, venue: 'Burak Spor Tesisleri', format: '5v5', players: 4, skill: 'beginner', note: 'First time? Perfect, come along.' },
  { day: 3, hour: 20, venue: 'Vezirspor', format: '5v5', players: 11, skill: 'advanced', note: 'Fast game, please be on time.' },
  { day: 4, hour: 19, venue: 'Asil Spor Tesisleri', format: '7v7', players: 8 },
  { day: 6, hour: 21, venue: 'Göztepe Spor Tesisleri', format: '7v7', players: 10, skill: 'intermediate' },
];

/**
 * Adds the sample players (if missing) and sample matches on free hours. Deletes and changes nothing else.
 * Without a password the players get a random one that is never kept or shown, so nobody can log in as them.
 */
async function addSamples({ password } = {}) {
  await generateSlots();
  const hash = await bcrypt.hash(password ?? crypto.randomBytes(24).toString('base64'), 12);

  return db.withTransaction(async (client) => {
    const campus = (await client.query(`SELECT id FROM universities WHERE domain = 'altinbas.edu.tr'`)).rows[0].id;
    for (const [i, p] of PLAYERS.entries()) {
      await client.query(
        `INSERT INTO users (email, password_hash, full_name, district, position, skill_level,
                            edu_email, is_edu_verified, university_id, privacy_accepted_at)
         VALUES ($1, $2, $3, 'Bakırköy', $4, $5, $6, TRUE, $7, now())
         ON CONFLICT (email) DO NOTHING`,
        [p.email, hash, p.name, p.position, LEVELS[i % 3], `sample${i + 1}@ogr.altinbas.edu.tr`, campus]
      );
    }

    let added = 0;
    for (const [i, m] of MATCHES.entries()) {
      const slot = (await client.query(
        `SELECT s.id, s.start_time, s.end_time FROM venue_time_slots s JOIN venues v ON v.id = s.venue_id
         WHERE v.name = $1 AND s.status = 'open' AND s.start_time =
           ((date_trunc('day', now() AT TIME ZONE 'Europe/Istanbul') + $2 * interval '1 day' + $3 * interval '1 hour')
             AT TIME ZONE 'Europe/Istanbul')
         FOR UPDATE OF s`,
        [m.venue, m.day, m.hour]
      )).rows[0];
      if (!slot) continue; // already taken, for example by an earlier run

      // Sample players who are not in another match at that time
      const free = (await client.query(
        `SELECT u.id FROM users u
         WHERE u.email = ANY($1) AND NOT EXISTS (
           SELECT 1 FROM match_participants p
           JOIN matches x ON x.id = p.match_id AND x.status <> 'cancelled'
           JOIN venue_time_slots s ON s.id = x.venue_slot_id
           WHERE p.user_id = u.id AND p.status = 'confirmed' AND s.start_time < $3 AND s.end_time > $2)
         ORDER BY array_position($1, u.email::text)`,
        [PLAYERS.map((p) => p.email), slot.start_time, slot.end_time]
      )).rows.map((r) => r.id);
      const players = [...free.slice(i), ...free.slice(0, i)].slice(0, m.players);
      if (players.length === 0) continue;

      const { min, max } = FORMATS[m.format];
      const match = (await client.query(
        `INSERT INTO matches (host_id, venue_slot_id, format, min_players, max_players, skill_level,
                              description, is_campus_only, university_id, status)
         VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10) RETURNING id`,
        [players[0], slot.id, m.format, min, max, m.skill ?? null, m.note ?? null, !!m.campus,
          m.campus ? campus : null, players.length >= max ? 'full' : 'open']
      )).rows[0];
      await client.query(`UPDATE venue_time_slots SET status = 'booked' WHERE id = $1`, [slot.id]);
      for (const [n, id] of players.entries()) {
        await client.query(
          `INSERT INTO match_participants (match_id, user_id, team, joined_at)
           VALUES ($1, $2, $4, now() + $3 * interval '1 second')`,
          [match.id, id, n, n % 2 === 0 ? 'A' : 'B']
        );
      }
      added++;
    }
    return added;
  });
}


const SAMPLE_EMAILS = PLAYERS.map((p) => p.email);
const ENOUGH_UPCOMING = 5;

/** Public beta: tops the sample matches up when fewer than ENOUGH_UPCOMING are still ahead, now and twice a day. */
function startSampleJob() {
  const run = async () => {
    try {
      const { rows } = await db.query(
        `SELECT count(*)::int AS n FROM matches m
         JOIN users u ON u.id = m.host_id
         JOIN venue_time_slots s ON s.id = m.venue_slot_id
         WHERE u.email = ANY($1) AND m.status <> 'cancelled' AND s.start_time > now()`,
        [SAMPLE_EMAILS]
      );
      if (rows[0].n >= ENOUGH_UPCOMING) return;
      const added = await addSamples();
      if (added > 0) console.log(`🎲 Added ${added} sample matches`);
    } catch (err) {
      console.error('❌ Adding sample matches failed:', err.message);
    }
  };
  run();
  return setInterval(run, 12 * 60 * 60 * 1000);
}

module.exports = { addSamples, startSampleJob, SAMPLE_EMAILS };
