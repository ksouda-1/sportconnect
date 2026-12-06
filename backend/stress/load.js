/**
 * Load tests with autocannon: how many requests per second the API handles, how fast it answers,
 * and at what load it starts to slow down or fail.
 *
 *   DB_NAME=sportconnect_stress node stress/load.js
 *
 * Browsing:  logged-in players browsing (match list, a match, pitches, my matches), more and more of them at once.
 * Login:     everyone logging in at once. Password checks are slow on purpose (bcrypt), so this is the expensive one.
 * While logging in: how fast simple browsing answers during a login rush.
 */
const fs = require('fs');
const path = require('path');
const autocannon = require('autocannon');
const { BASE, PASSWORD, db, makeUsers, call } = require('./lib');

const STEP_SECONDS = Number(process.env.STEP_SECONDS) || 15;
const STEPS = (process.env.STEPS || '10,50,100,250,500,1000').split(',').map(Number);
const LOGIN_STEPS = (process.env.LOGIN_STEPS || '1,5,20,50').split(',').map(Number);

const run = (opts) => new Promise((resolve, reject) => {
  autocannon({ url: BASE, duration: STEP_SECONDS, timeout: 10, ...opts }, (err, res) => (err ? reject(err) : resolve(res)));
});

const summary = (res, connections) => ({
  connections,
  requests_per_second: Math.round(res.requests.average),
  latency_ms: { p50: res.latency.p50, p90: res.latency.p90, p99: res.latency.p99, max: res.latency.max },
  total: res.requests.total,
  errors: res.errors + res.timeouts,
  non_2xx: res.non2xx,
  status_codes: Object.fromEntries(Object.entries(res.statusCodeStats || {}).map(([code, v]) => [code, v.count])),
  error_rate: res.requests.total ? +(((res.errors + res.timeouts + res.non2xx) / (res.requests.total + res.errors)) * 100).toFixed(2) : 100,
});

const line = (s) => console.log(
  `   ${String(s.connections).padStart(5)} at once: ${String(s.requests_per_second).padStart(6)} req/s, ` +
  `median ${s.latency_ms.p50} ms, p99 ${s.latency_ms.p99} ms, errors ${s.error_rate}%  ` +
  Object.entries(s.status_codes).map(([code, n]) => `${code}×${n}`).join(' ')
);

(async () => {
  const report = { started: new Date().toISOString(), step_seconds: STEP_SECONDS, browsing: [], login: [], browsing_during_login: null };
  const users = await makeUsers(200, 'load');
  const { matches } = (await call('GET', '/api/v1/matches')).json;
  const matchId = matches[0].id;
  let i = 0;
  const nextUser = () => users[i++ % users.length];

  // A logged-in player's browsing: the four most common screens
  const paths = ['/api/v1/matches', `/api/v1/matches/${matchId}`, '/api/v1/venues', '/api/v1/me/matches?scope=upcoming'];
  console.log(`\nBrowsing (${paths.length} screens, ${STEP_SECONDS} s per step)`);
  for (const connections of STEPS) {
    const res = await run({
      connections,
      requests: paths.map((p) => ({ method: 'GET', path: p, setupRequest: (r) => ({ ...r, headers: { Authorization: `Bearer ${nextUser().token}` } }) })),
    });
    const s = summary(res, connections);
    line(s);
    report.browsing.push(s);
    if (s.error_rate > 5 || s.latency_ms.p99 > 5000) { console.log('   stopping: the server is overloaded'); break; }
  }

  // autocannon only reads method, path, headers and setupRequest inside `requests`
  const loginRequest = {
    method: 'POST',
    path: '/api/v1/auth/login',
    headers: { 'Content-Type': 'application/json' },
    setupRequest: (r) => ({ ...r, body: JSON.stringify({ email: nextUser().email, password: PASSWORD }) }),
  };
  console.log(`\nLogin rush (${STEP_SECONDS} s per step)`);
  for (const connections of LOGIN_STEPS) {
    const res = await run({ connections, requests: [loginRequest] });
    const s = summary(res, connections);
    line(s);
    report.login.push(s);
  }

  // Does a login rush slow everyone else down? Browse with 20 users while 20 others log in.
  console.log('\nBrowsing (20 at once) during a login rush (20 at once)');
  const venuesRequest = { method: 'GET', path: '/api/v1/venues' };
  const [during] = await Promise.all([
    run({ connections: 20, requests: [venuesRequest] }),
    run({ connections: 20, requests: [loginRequest] }),
  ]);
  const alone = await run({ connections: 20, requests: [venuesRequest] });
  report.browsing_during_login = { during: summary(during, 20), alone: summary(alone, 20) };
  line(report.browsing_during_login.alone);
  console.log('   ↑ alone   ↓ during the login rush');
  line(report.browsing_during_login.during);

  fs.mkdirSync(path.join(__dirname, 'results'), { recursive: true });
  fs.writeFileSync(path.join(__dirname, 'results', 'load.json'), JSON.stringify(report, null, 2));
  console.log('\nSaved stress/results/load.json');
})()
  .catch((err) => { console.error('❌', err); process.exitCode = 1; })
  .finally(() => db.pool.end());
