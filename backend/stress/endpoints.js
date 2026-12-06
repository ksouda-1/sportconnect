/**
 * Each screen on its own: requests per second and response times for one address at a time,
 * so a slow one stands out.
 *
 *   DB_NAME=sportconnect_stress node stress/endpoints.js
 */
const fs = require('fs');
const path = require('path');
const autocannon = require('autocannon');
const { BASE, db, makeUsers, call } = require('./lib');

const CONNECTIONS = Number(process.env.CONNECTIONS) || 50;
const SECONDS = Number(process.env.STEP_SECONDS) || 10;

(async () => {
  const users = await makeUsers(50, 'endpoints');
  const { matches } = (await call('GET', '/api/v1/matches')).json;
  let i = 0;
  const auth = (r) => ({ ...r, headers: { Authorization: `Bearer ${users[i++ % users.length].token}` } });
  const paths = ['/health', '/api/v1/venues', '/api/v1/matches', `/api/v1/matches/${matches[0].id}`, '/api/v1/me/matches?scope=upcoming'];

  console.log(`\n${CONNECTIONS} at once, ${SECONDS} s each (${matches.length} matches in the list)`);
  const out = { started: new Date().toISOString(), connections: CONNECTIONS, matches_in_list: matches.length, endpoints: [] };
  for (const p of paths) {
    const res = await new Promise((resolve, reject) => autocannon(
      { url: BASE, connections: CONNECTIONS, duration: SECONDS, requests: [{ method: 'GET', path: p, setupRequest: auth }] },
      (err, r) => (err ? reject(err) : resolve(r)),
    ));
    const row = { path: p.replace(/matches\/[0-9a-f-]{36}/, 'matches/:id'), requests_per_second: Math.round(res.requests.average),
      p50: res.latency.p50, p99: res.latency.p99, errors: res.errors + res.timeouts + res.non2xx };
    out.endpoints.push(row);
    console.log(`   ${row.path.padEnd(34)} ${String(row.requests_per_second).padStart(6)} req/s   median ${row.p50} ms   p99 ${row.p99} ms   errors ${row.errors}`);
  }
  fs.mkdirSync(path.join(__dirname, 'results'), { recursive: true });
  fs.writeFileSync(path.join(__dirname, 'results', 'endpoints.json'), JSON.stringify(out, null, 2));
})()
  .catch((err) => { console.error('❌', err); process.exitCode = 1; })
  .finally(() => db.pool.end());
