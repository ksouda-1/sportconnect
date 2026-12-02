/**
 * Adds sample players and upcoming matches, so the site looks alive in a demo. Deletes and changes nothing else.
 * Run it again when the matches are over: the players are reused and new matches are added on free hours.
 *
 *   npm run db:samples
 *
 * The players log in as sample1@example.com, sample2@example.com... with Demo1234!  (local development only).
 */
const bcrypt = require('bcryptjs');
const db = require('../src/db');
const { FORMATS } = require('../src/services/matches');
const { generateSlots } = require('../src/services/slots');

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

async function addSamples() {
  if (process.env.NODE_ENV === 'production') throw new Error('Sample data is for local development only.');
  await generateSlots();
  const hash = await bcrypt.hash('Demo1234!', 12);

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
          `INSERT INTO match_participants (match_id, user_id, joined_at) VALUES ($1, $2, now() + $3 * interval '1 second')`,
          [match.id, id, n]
        );
      }
      added++;
    }
    return added;
  });
}

addSamples()
  .then((n) => console.log(`✅ ${n} sample matches added`))
  .catch((err) => {
    console.error('❌ Nothing was added:', err.message);
    process.exitCode = 1;
  })
  .finally(() => db.pool.end());
