/**
 * Drops and rebuilds the database from db/schema.sql + db/seed.sql, generates time slots,
 * and (unless --no-demo) adds demo players and matches.
 *
 *   npm run db:reset            → database from .env (DB_NAME)
 *   npm run db:reset -- --no-demo
 *
 * Creates the database first if it does not exist.
 * Demo accounts all use the password Demo1234!  (local development only).
 */
const fs = require('fs');
const path = require('path');
const { Client } = require('pg');
const bcrypt = require('bcryptjs');

async function ensureDatabase(dbConfig) {
  const admin = new Client({ ...dbConfig, database: 'postgres' });
  await admin.connect();
  const exists = await admin.query('SELECT 1 FROM pg_database WHERE datname = $1', [dbConfig.database]);
  if (exists.rowCount === 0) {
    await admin.query(`CREATE DATABASE "${dbConfig.database.replace(/"/g, '')}"`);
    console.log(`🆕 Created database ${dbConfig.database}`);
  }
  await admin.end();
}

async function resetDatabase({ demo = true, quiet = false } = {}) {
  const config = require('../src/config');
  if (config.db.connectionString) {
    throw new Error('db:reset deletes everything, so it only runs on a local database. Remove DATABASE_URL from .env.');
  }
  await ensureDatabase(config.db);

  const client = new Client(config.db);
  await client.connect();
  const sql = (file) => fs.readFileSync(path.join(__dirname, '..', 'db', file), 'utf8');
  await client.query("SET client_min_messages = 'warning'");
  await client.query(sql('schema.sql'));
  await client.query(sql('seed.sql'));
  await client.end();

  const { generateSlots } = require('../src/services/slots');
  const slots = await generateSlots();
  if (demo) await addDemoData();
  if (!quiet) console.log(`✅ Database ${config.db.database} rebuilt (${slots} slots${demo ? ', demo data' : ''})`);
}

async function addDemoData() {
  const db = require('../src/db');
  const hash = await bcrypt.hash('Demo1234!', 12);
  const altinbas = (await db.query(`SELECT id FROM universities WHERE domain = 'altinbas.edu.tr'`)).rows[0].id;

  const users = [
    ['ali@example.com', 'Ali Yılmaz', 'Kağıthane', 'midfielder', 'intermediate', 'ali.yilmaz@ogr.altinbas.edu.tr'],
    ['ayse@example.com', 'Ayşe Demir', 'Beşiktaş', 'forward', 'advanced', 'ayse.demir@ogr.altinbas.edu.tr'],
    ['mehmet@example.com', 'Mehmet Kaya', 'Kadıköy', 'goalkeeper', 'beginner', null],
  ];
  const ids = [];
  for (const [email, name, district, position, skill, edu] of users) {
    const { rows } = await db.query(
      `INSERT INTO users (email, password_hash, full_name, district, position, skill_level,
                          edu_email, is_edu_verified, university_id, privacy_accepted_at)
       VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, now()) RETURNING id`,
      [email, hash, name, district, position, skill, edu, !!edu, edu ? altinbas : null]
    );
    ids.push(rows[0].id);
  }

  // Two matches tomorrow evening: an open 7v7 in Eyüpsultan and a campus-only 5v5 in Kadıköy
  const demoMatches = [
    ['Edirnekapı Surdibi Halısahalar', 20, '7v7', 12, 16, false, ids[0], [ids[2]]],
    ['Göztepe Spor Tesisleri', 21, '5v5', 8, 12, true, ids[1], [ids[0]]],
  ];
  for (const [venue, hour, format, min, max, campus, host, others] of demoMatches) {
    const slot = (await db.query(
      `SELECT s.id FROM venue_time_slots s JOIN venues v ON v.id = s.venue_id
       WHERE v.name = $1 AND s.start_time =
         ((date_trunc('day', now() AT TIME ZONE 'Europe/Istanbul') + interval '1 day' + $2 * interval '1 hour')
           AT TIME ZONE 'Europe/Istanbul')`,
      [venue, hour]
    )).rows[0];
    const match = (await db.query(
      `INSERT INTO matches (host_id, venue_slot_id, format, min_players, max_players, skill_level,
                            description, is_campus_only, university_id)
       VALUES ($1, $2, $3, $4, $5, 'any', 'Demo match — friendly game, all welcome!', $6, $7) RETURNING id`,
      [host, slot.id, format, min, max, campus, campus ? altinbas : null]
    )).rows[0];
    await db.query(`UPDATE venue_time_slots SET status = 'booked' WHERE id = $1`, [slot.id]);
    for (const [n, player] of [host, ...others].entries()) {
      await db.query('INSERT INTO match_participants (match_id, user_id, team) VALUES ($1, $2, $3)',
        [match.id, player, n % 2 === 0 ? 'A' : 'B']);
    }
  }
}

module.exports = { resetDatabase };

if (require.main === module) {
  resetDatabase({ demo: !process.argv.includes('--no-demo') })
    .then(() => require('../src/db').pool.end())
    .catch((err) => {
      console.error('❌ Reset failed:', err.message);
      process.exit(1);
    });
}
