const request = require('supertest');
const app = require('../src/app');
const db = require('../src/db');

const api = () => request(app);
const PASSWORD = 'Test1234!';
let counter = 0;

/** Register a fresh user and return { id, token, email }. */
async function registerUser(overrides = {}) {
  counter += 1;
  const email = overrides.email || `player${Date.now()}${counter}@example.com`;
  const res = await api().post('/api/v1/auth/register').send({
    email, password: PASSWORD, full_name: `Player ${counter}`, privacy_accepted: true, ...overrides,
  });
  if (res.status !== 201) throw new Error(`register failed: ${res.status} ${JSON.stringify(res.body)}`);
  return { id: res.body.user.id, token: res.body.token, email };
}

/** Insert n users directly (no bcrypt, no token) — for filling rosters quickly. Returns their ids. */
async function quickUsers(n) {
  const { rows } = await db.query(
    `INSERT INTO users (email, password_hash, full_name, privacy_accepted_at)
     SELECT 'filler' || gen_random_uuid() || '@example.com', '!', 'Filler', now() FROM generate_series(1, $1)
     RETURNING id`,
    [n]
  );
  return rows.map((r) => r.id);
}

/** Mark a user as a verified student of the university with this domain (skips the email step). */
async function verifyStudent(userId, domain = 'altinbas.edu.tr') {
  await db.query(
    `UPDATE users SET is_edu_verified = TRUE, edu_email = $2,
            university_id = (SELECT id FROM universities WHERE domain = $3) WHERE id = $1`,
    [userId, `${userId}@ogr.${domain}`, domain]
  );
}

/**
 * Create a 60-minute slot starting `hoursFromNow` hours from now (negative = already started).
 * Each slot gets its own throwaway venue, so test slots never clash with generated ones.
 * Its opening hours are 00:00–01:00 so the slot job (run by the sample-match tests) adds only a few slots there.
 */
async function createSlot({ hoursFromNow = 48, formats = ['5v5', '7v7', '11v11'], price = 1200 } = {}) {
  const venue = (await db.query(
    `INSERT INTO venues (name, district, address, formats, base_price_per_hour, open_hour, close_hour)
     VALUES ('Test Arena', 'Testköy', 'Test address', $1, $2, 0, 1) RETURNING id`,
    [formats, price]
  )).rows[0];
  const start = new Date(Date.now() + hoursFromNow * 3600e3);
  const { rows } = await db.query(
    `INSERT INTO venue_time_slots (venue_id, start_time, end_time, price)
     VALUES ($1, $2, $2::timestamptz + interval '1 hour', $3) RETURNING id`,
    [venue.id, start, price]
  );
  return rows[0].id;
}

async function createMatch(token, body) {
  return api().post('/api/v1/matches').set('Authorization', `Bearer ${token}`).send(body);
}

const auth = (req, user) => req.set('Authorization', `Bearer ${user.token}`);

module.exports = { api, db, PASSWORD, registerUser, quickUsers, verifyStudent, createSlot, createMatch, auth };
