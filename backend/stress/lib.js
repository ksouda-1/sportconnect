/**
 * Shared helpers for the stress tests. They talk to a running API (STRESS_URL) and look straight into its
 * database to check the results, so both must point at the same throwaway database.
 */
const bcrypt = require('bcryptjs');
const jwt = require('jsonwebtoken');

if (!/_stress$/.test(process.env.DB_NAME || '') || process.env.DATABASE_URL) {
  console.error('❌ Run the stress tests with DB_NAME=sportconnect_stress (see stress/README.md). They create hundreds of users.');
  process.exit(1);
}

const config = require('../src/config');
const db = require('../src/db');

const BASE = process.env.STRESS_URL || 'http://localhost:5055';
const PASSWORD = 'Stress123!';

/** Creates `n` players straight in the database (much faster than registering) and gives each a login token. */
async function makeUsers(n, tag) {
  const hash = await bcrypt.hash(PASSWORD, config.bcryptRounds);
  const { rows } = await db.query(
    `INSERT INTO users (email, password_hash, full_name, privacy_accepted_at)
     SELECT 'stress-' || $1 || '-' || i || '@example.com', $2, 'Stress ' || i, now() FROM generate_series(1, $3) i
     RETURNING id, email, role`,
    [`${tag}-${Date.now()}`, hash, n]
  );
  return rows.map((u) => ({ ...u, token: jwt.sign({ id: u.id, role: u.role }, config.jwtSecret, { expiresIn: '1h' }) }));
}

/** `n` open slots, each at a different hour, between 2 and 14 days from now, at venues that offer `format`. */
async function freeSlots(n, format = '5v5') {
  const { rows } = await db.query(
    `SELECT DISTINCT ON (s.start_time) s.id, s.start_time FROM venue_time_slots s JOIN venues v ON v.id = s.venue_id
     WHERE s.status = 'open' AND $2 = ANY (v.formats) AND s.start_time > now() + interval '2 days'
     ORDER BY s.start_time, random() LIMIT $1`,
    [n, format]
  );
  if (rows.length < n) throw new Error(`Only ${rows.length} free slots left; run db:reset on the stress database`);
  return rows;
}

/** One API call. Never throws: network errors come back as status 0. */
async function call(method, path, { user, body } = {}) {
  const started = performance.now();
  try {
    const res = await fetch(BASE + path, {
      method,
      headers: { 'Content-Type': 'application/json', ...(user && { Authorization: `Bearer ${user.token}` }) },
      body: body && JSON.stringify(body),
    });
    const json = await res.json().catch(() => null);
    return { status: res.status, code: json?.error?.code, json, ms: performance.now() - started };
  } catch (err) {
    return { status: 0, code: err.cause?.code || err.message, ms: performance.now() - started };
  }
}

/** Counts of each outcome, like { '200': 11, '409 MATCH_FULL': 189 }. */
function tally(results) {
  const out = {};
  for (const r of results) {
    const key = r.code ? `${r.status} ${r.code}` : String(r.status);
    out[key] = (out[key] || 0) + 1;
  }
  return out;
}

const percentile = (values, p) => {
  const s = [...values].sort((a, b) => a - b);
  return s.length ? s[Math.min(s.length - 1, Math.floor((p / 100) * s.length))] : 0;
};

module.exports = { BASE, PASSWORD, db, config, makeUsers, freeSlots, call, tally, percentile };
