/**
 * Raise the load step by step until the local API breaks, and record where and how.
 *
 *   DB_NAME=sportconnect_stress node stress/breaking.js browse   # reading: match list, pitches, health
 *   DB_NAME=sportconnect_stress node stress/breaking.js book     # writing: players joining and leaving matches
 *
 * Each "user" sends one request after another, nonstop, on a kept-open connection (no pause to read the
 * screen), so a real user counts for much less. Every failure is recorded by its cause:
 *   ECONNREFUSED  the server's queue for new connections was full
 *   ETIMEDOUT     a connection couldn't even be opened in time
 *   TIMEOUT_10S   no answer within 10 s
 *   5xx           the server answered with an error
 *   EADDRINUSE    THIS computer ran out of ports to connect from: a limit of the test, not the server
 * The ramp stops once over half the requests fail. Between steps it waits for Windows to free the ports
 * of closed connections (they stay taken for about 2 minutes).
 * Settings: STEPS=1000,2000 (users at once), STEP_SECONDS=20.
 */
const fs = require('fs');
const path = require('path');
const http = require('http');
const { execSync } = require('child_process');
const { BASE, db, makeUsers, freeSlots, call } = require('./lib');

const MODE = process.argv[2] || 'browse';
const STEP_SECONDS = Number(process.env.STEP_SECONDS) || 20;
const DEFAULT_STEPS = { browse: '1000,2000,4000,6000,8000,10000,12000', book: '100,250,500,1000,2000,4000,8000' };
const STEPS = (process.env.STEPS || DEFAULT_STEPS[MODE]).split(',').map(Number);
const { hostname, port } = new URL(BASE);

const powershell = (cmd) => { try { return execSync(`powershell -NoProfile -Command "${cmd}"`).toString().trim(); } catch { return null; } };
const serverPid = () => Number(powershell(`(Get-NetTCPConnection -LocalPort ${port} -State Listen).OwningProcess`)) || null;
const serverMemoryMb = (pid) => Math.round(Number(powershell(`(Get-Process -Id ${pid}).WorkingSet64`)) / 1048576) || null;
const closedPortsWaiting = () => Number(powershell('(Get-NetTCPConnection -State TimeWait -ErrorAction SilentlyContinue | Measure-Object).Count')) || 0;
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

async function healthy() {
  try { return (await fetch(`${BASE}/health`, { signal: AbortSignal.timeout(5000) })).ok; } catch { return false; }
}

/** `users` loops, each sending request after request until the time is up. `next(i)` gives user i's next request. */
async function load(users, next) {
  const agent = new http.Agent({ keepAlive: true, maxSockets: Infinity });
  const outcomes = {}; const times = []; const end = Date.now() + STEP_SECONDS * 1000;
  const add = (k) => { outcomes[k] = (outcomes[k] || 0) + 1; };
  const one = ({ method = 'GET', path: p, token }) => new Promise((resolve) => {
    const started = Date.now();
    const req = http.request({ host: hostname, port, path: p, method, agent, timeout: 10000,
      headers: token ? { Authorization: `Bearer ${token}` } : {} }, (res) => {
      res.resume();
      res.on('end', () => { add(String(res.statusCode)); times.push(Date.now() - started); resolve(); });
    });
    req.on('timeout', () => req.destroy(Object.assign(new Error('timeout'), { code: 'TIMEOUT_10S' })));
    req.on('error', (e) => { add(e.code || e.message); resolve(); });
    req.end();
  });
  await Promise.all(Array.from({ length: users }, async (_, i) => { let k = 0; while (Date.now() < end) await one(next(i, k++)); }));
  agent.destroy();
  times.sort((a, b) => a - b);
  const total = Object.values(outcomes).reduce((a, b) => a + b, 0);
  const failedBy = (keys) => keys.reduce((n, k) => n + (outcomes[k] || 0), 0);
  const fiveXX = Object.keys(outcomes).filter((k) => /^5\d\d$/.test(k));
  // Every outcome that isn't an HTTP answer under 500 is a failure, except running out of local ports (the test's limit)
  const ofTest = failedBy(['EADDRINUSE']);
  const failed = failedBy([...fiveXX, ...Object.keys(outcomes).filter((k) => !/^\d{3}$/.test(k) && k !== 'EADDRINUSE')]);
  return {
    users,
    answered_per_second: Math.round(times.length / STEP_SECONDS),
    latency_ms: { p50: times[times.length >> 1] ?? null, p99: times[Math.floor(times.length * 0.99)] ?? null, max: times.at(-1) ?? null },
    requests: total,
    failed_pct: total ? +((failed / total) * 100).toFixed(2) : 100,
    test_machine_limit_pct: total ? +((ofTest / total) * 100).toFixed(2) : 0,
    outcomes,
  };
}

async function browseSetup() {
  const paths = ['/api/v1/matches', '/api/v1/venues', '/health'];
  return (i, k) => ({ path: paths[(i + k) % paths.length] });
}

async function bookSetup() {
  // 7v7 matches have 16 places, so most joins get in and every request writes to the database
  const MATCHES = 100;
  const hosts = await makeUsers(MATCHES, 'break-host');
  const slots = await freeSlots(MATCHES, '7v7');
  const matches = [];
  for (let i = 0; i < MATCHES; i++) {
    const res = await call('POST', '/api/v1/matches', { user: hosts[i], body: { slot_id: slots[i].id, format: '7v7' } });
    if (res.status !== 201) throw new Error(`could not create a match: ${res.status} ${res.code}`);
    matches.push(res.json.match.id);
  }
  const players = await makeUsers(Math.max(...STEPS), 'break-player');
  console.log(`   ${MATCHES} 7v7 matches and ${players.length} players ready`);
  // Each user joins and leaves the same match, over and over
  return (i, k) => ({ method: 'POST', path: `/api/v1/matches/${matches[i % MATCHES]}/${k % 2 ? 'leave' : 'join'}`, token: players[i].token });
}

(async () => {
  const pid = serverPid();
  const report = { mode: MODE, started: new Date().toISOString(), step_seconds: STEP_SECONDS, idle_memory_mb: serverMemoryMb(pid), steps: [] };
  console.log(`\nRamp: ${MODE}, ${STEP_SECONDS} s per step, server using ${report.idle_memory_mb} MB at rest`);
  const next = MODE === 'book' ? await bookSetup() : await browseSetup();

  for (const users of STEPS) {
    while (closedPortsWaiting() > 300) await sleep(10000);
    const s = await load(users, next);
    s.server_memory_mb = serverMemoryMb(pid);
    s.healthy_after = await healthy();
    report.steps.push(s);
    console.log(
      `   ${String(users).padStart(6)} users: ${String(s.answered_per_second).padStart(5)} answers/s, ` +
      `median ${s.latency_ms.p50} ms, p99 ${s.latency_ms.p99} ms, failed ${s.failed_pct}%, ` +
      `memory ${s.server_memory_mb} MB  ${JSON.stringify(s.outcomes)}${s.healthy_after ? '' : '  ✗ health check failed'}`
    );
    if (s.failed_pct > 50) { console.log('   stopping: the server has fallen over'); break; }
  }

  const find = (test) => report.steps.find(test)?.users ?? null;
  report.slow_from = find((s) => s.latency_ms.p99 > 2000);
  report.unusable_from = find((s) => s.latency_ms.p50 > 5000);
  report.breaking_point = find((s) => s.failed_pct > 1);
  report.peak_answers_per_second = Math.max(...report.steps.map((s) => s.answered_per_second));
  report.server_survived = await healthy();
  console.log(`\nSlow (p99 over 2 s) from ${report.slow_from ?? 'never'} users; median over 5 s from ${report.unusable_from ?? 'never'}; ` +
    `over 1% failing from ${report.breaking_point ?? 'never'}; peak ${report.peak_answers_per_second} answers/s; ` +
    `server ${report.server_survived ? 'still running' : 'NOT answering'}`);

  fs.mkdirSync(path.join(__dirname, 'results'), { recursive: true });
  fs.writeFileSync(path.join(__dirname, 'results', `breaking-${MODE}.json`), JSON.stringify(report, null, 2));
  console.log(`Saved stress/results/breaking-${MODE}.json`);
})()
  .catch((err) => { console.error('❌', err); process.exitCode = 1; })
  .finally(() => db.pool.end());
