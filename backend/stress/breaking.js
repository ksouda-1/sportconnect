/**
 * Raise the load step by step until the local API breaks, and record where and how.
 *
 *   DB_NAME=sportconnect_stress node stress/breaking.js browse   # reading: match list, pitches, health
 *   DB_NAME=sportconnect_stress node stress/breaking.js book     # writing: players joining and leaving matches
 *
 * Each "user" sends one request after another, nonstop, on a kept-open connection (no pause to read the
 * screen), so a real user counts for much less. Every request is recorded by its outcome:
 *   200, 409...   the server answered (5xx answers count as failures)
 *   ECONNREFUSED  the server's queue for new connections was full
 *   ETIMEDOUT     a connection couldn't even be opened in time
 *   TIMEOUT_10S   no answer within 10 s
 *   EADDRINUSE    THIS computer ran out of ports to connect from: a limit of the test, not the server.
 *                 Reported as port_limited_pct and left out of failed_pct entirely.
 *
 * What a step reports:
 *   answers_per_second  HTTP answers divided by the real window: from the start of the step until the last
 *                       request finished (requests still running at the 20 s mark are waited for)
 *   latency_ms          every request, failed ones included (a timeout counts as the time it waited)
 *   server_peak_memory_mb  sampled every second during the step, not only at its end
 * After the book ramp, the rosters of its matches are checked: no match may have more players than places,
 * and a match is "full" exactly when it has no place left.
 *
 * The ramp stops once over half the requests fail. Between steps it waits (at most 5 minutes) for Windows to
 * free the ports of closed connections to the API (they stay taken for about 2 minutes).
 * Settings: STEPS=1000,2000 (users at once), STEP_SECONDS=20.
 */
const fs = require('fs');
const path = require('path');
const http = require('http');
const { exec, execSync } = require('child_process');
const { BASE, db, makeUsers, freeSlots, call } = require('./lib');

const MODE = process.argv[2] || 'browse';
const STEP_SECONDS = Number(process.env.STEP_SECONDS) || 20;
const DEFAULT_STEPS = { browse: '1000,2000,4000,6000,8000,10000,12000', book: '100,250,500,1000,2000,4000,8000' };
const STEPS = (process.env.STEPS || DEFAULT_STEPS[MODE]).split(',').map(Number);
const { hostname, port } = new URL(BASE);
const TIMEOUT_MS = 10000;
const MAX_PORT_WAIT_MS = 5 * 60 * 1000;
const PORTS_OK = 300;      // closed connections still holding a port that we accept before a step
const LIST_LIMIT = 100;    // GET /matches returns at most this many (routes/matches.js)

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

// Windows PowerShell; null when it fails (for example on another system). The async one doesn't block the load.
const command = (cmd) => `powershell -NoProfile -Command "${cmd}"`;
const powershellSync = (cmd) => { try { return execSync(command(cmd)).toString().trim(); } catch { return null; } };
const powershell = (cmd) => new Promise((resolve) => exec(command(cmd), (err, out) => resolve(err ? null : out.trim())));

const serverPid = () => Number(powershellSync(`(Get-NetTCPConnection -LocalPort ${port} -State Listen).OwningProcess`)) || null;
async function memoryMb(pid) {
  if (!pid) return null;
  const bytes = Number(await powershell(`(Get-Process -Id ${pid}).WorkingSet64`));
  return bytes ? Math.round(bytes / 1048576) : null;
}
/** Closed connections to the API still holding one of this computer's ports; null if it can't be read. */
function closedPortsWaiting() {
  const out = powershellSync(`(Get-NetTCPConnection -State TimeWait -RemotePort ${port} -ErrorAction SilentlyContinue | Measure-Object).Count`);
  return out === null ? null : Number(out);
}

async function waitForFreePorts() {
  const until = Date.now() + MAX_PORT_WAIT_MS;
  let waiting = closedPortsWaiting();
  if (waiting === null) { console.log('   (cannot read connection states here: not waiting for ports)'); return; }
  while (waiting > PORTS_OK && Date.now() < until) {
    console.log(`   waiting for ${waiting} closed connections to free their ports...`);
    await sleep(10000);
    waiting = closedPortsWaiting() ?? 0;
  }
  if (waiting > PORTS_OK) console.log(`   still ${waiting} after 5 minutes; going on (EADDRINUSE is counted separately)`);
}

async function healthy() {
  try { return (await fetch(`${BASE}/health`, { signal: AbortSignal.timeout(5000) })).ok; } catch { return false; }
}

/** How many matches GET /matches returns right now (same filter as routes/matches.js, capped like it). */
async function matchListSize() {
  const { rows } = await db.query(
    `SELECT count(*)::int AS n FROM matches m JOIN venue_time_slots s ON s.id = m.venue_slot_id
     WHERE m.status IN ('open', 'full') AND s.start_time > now()`
  );
  return Math.min(rows[0].n, LIST_LIMIT);
}

/** `users` loops, each sending request after request until the time is up. `next(i, k)` gives user i's k-th request. */
async function load(users, next, pid) {
  const agent = new http.Agent({ keepAlive: true, maxSockets: Infinity });
  const outcomes = {};
  const latencies = [];
  const add = (k) => { outcomes[k] = (outcomes[k] || 0) + 1; };
  const start = Date.now();
  const end = start + STEP_SECONDS * 1000;
  let lastDone = start;

  let peakMb = null;
  let sampling = false;
  const sampler = setInterval(async () => {
    if (sampling) return;
    sampling = true;
    const m = await memoryMb(pid);
    if (m && m > (peakMb ?? 0)) peakMb = m;
    sampling = false;
  }, 1000);

  const one = ({ method = 'GET', path: p, token }) => new Promise((resolve) => {
    const started = Date.now();
    let finished = false;
    const done = (key) => {
      if (finished) return; // an error after the answer, or an answer after the error, is the same request
      finished = true;
      add(key);
      latencies.push(Date.now() - started);
      lastDone = Date.now();
      resolve();
    };
    const req = http.request({ host: hostname, port, path: p, method, agent, timeout: TIMEOUT_MS,
      headers: token ? { Authorization: `Bearer ${token}` } : {} }, (res) => {
      res.resume();
      res.on('end', () => done(String(res.statusCode)));
    });
    req.on('timeout', () => req.destroy(Object.assign(new Error('timeout'), { code: 'TIMEOUT_10S' })));
    req.on('error', (e) => done(e.code || e.message));
    req.end();
  });
  await Promise.all(Array.from({ length: users }, async (_, i) => { let k = 0; while (Date.now() < end) await one(next(i, k++)); }));
  clearInterval(sampler);
  agent.destroy();

  latencies.sort((a, b) => a - b);
  const at = (q) => (latencies.length ? latencies[Math.min(latencies.length - 1, Math.floor(latencies.length * q))] : null);
  const count = (test) => Object.entries(outcomes).filter(([k]) => test(k)).reduce((n, [, v]) => n + v, 0);
  const total = count(() => true);
  const portLimited = count((k) => k === 'EADDRINUSE');
  const attempts = total - portLimited;                 // what the server was actually asked
  const answered = count((k) => /^\d{3}$/.test(k));      // any HTTP answer, errors included
  const failed = count((k) => k !== 'EADDRINUSE' && !/^[1-4]\d\d$/.test(k)); // 5xx and no answer at all
  const windowSeconds = Math.max(lastDone - start, 1) / 1000;
  return {
    users,
    window_seconds: +windowSeconds.toFixed(1),
    answers_per_second: Math.round(answered / windowSeconds),
    latency_ms: { p50: at(0.5), p99: at(0.99), max: latencies.at(-1) ?? null },
    requests: total,
    failed_pct: attempts ? +((failed / attempts) * 100).toFixed(2) : 100,
    port_limited_pct: total ? +((portLimited / total) * 100).toFixed(2) : 0,
    server_peak_memory_mb: peakMb,
    outcomes,
  };
}

async function browseSetup() {
  const paths = ['/api/v1/matches', '/api/v1/venues', '/health'];
  return { next: (i, k) => ({ path: paths[(i + k) % paths.length] }), matchIds: [] };
}

async function bookSetup() {
  // 7v7 matches have 16 places, so most joins get in and every request writes to the database
  const MATCHES = 100;
  const hosts = await makeUsers(MATCHES, 'break-host');
  const slots = await freeSlots(MATCHES, '7v7');
  const matchIds = [];
  for (let i = 0; i < MATCHES; i++) {
    const res = await call('POST', '/api/v1/matches', { user: hosts[i], body: { slot_id: slots[i].id, format: '7v7' } });
    if (res.status !== 201) throw new Error(`could not create a match: ${res.status} ${res.code}`);
    matchIds.push(res.json.match.id);
  }
  const players = await makeUsers(Math.max(...STEPS), 'break-player');
  console.log(`   ${MATCHES} 7v7 matches and ${players.length} players ready`);
  // Each user joins and leaves the same match, over and over
  const next = (i, k) => ({
    method: 'POST', path: `/api/v1/matches/${matchIds[i % MATCHES]}/${k % 2 ? 'leave' : 'join'}`, token: players[i].token,
  });
  return { next, matchIds };
}

/** Straight from the database: no match over capacity, and "full" exactly when no place is left. */
async function rosterCheck(matchIds) {
  if (matchIds.length === 0) return null;
  try {
    const { rows } = await db.query(
      `SELECT m.id, m.status, m.max_players,
              count(p.user_id) FILTER (WHERE p.status = 'confirmed')::int AS players
       FROM matches m LEFT JOIN match_participants p ON p.match_id = m.id
       WHERE m.id = ANY($1::uuid[])
       GROUP BY m.id`,
      [matchIds]
    );
    const active = rows.filter((r) => r.status === 'open' || r.status === 'full');
    return {
      matches_checked: rows.length,
      overbooked: rows.filter((r) => r.players > r.max_players).length,
      wrong_status: active.filter((r) => (r.status === 'full') !== (r.players >= r.max_players)).length,
    };
  } catch (err) {
    return { error: err.message };
  }
}

(async () => {
  const pid = serverPid();
  const setup = MODE === 'book' ? await bookSetup() : await browseSetup();
  const report = {
    mode: MODE,
    started: new Date().toISOString(),
    step_seconds: STEP_SECONDS,
    match_list_size: await matchListSize(),
    idle_memory_mb: await memoryMb(pid),
    steps: [],
  };
  console.log(`\nRamp: ${MODE}, ${STEP_SECONDS} s per step, ${report.match_list_size} matches in the list, ` +
    `server using ${report.idle_memory_mb} MB at rest`);

  for (const users of STEPS) {
    await waitForFreePorts();
    const s = await load(users, setup.next, pid);
    s.server_memory_mb = await memoryMb(pid);
    s.server_peak_memory_mb = Math.max(s.server_peak_memory_mb ?? 0, s.server_memory_mb ?? 0) || null;
    s.healthy_after = await healthy();
    report.steps.push(s);
    console.log(
      `   ${String(users).padStart(6)} users: ${String(s.answers_per_second).padStart(5)} answers/s over ${s.window_seconds} s, ` +
      `median ${s.latency_ms.p50} ms, p99 ${s.latency_ms.p99} ms, failed ${s.failed_pct}%, ` +
      `port limit ${s.port_limited_pct}%, memory peak ${s.server_peak_memory_mb} MB  ${JSON.stringify(s.outcomes)}` +
      `${s.healthy_after ? '' : '  ✗ health check failed'}`
    );
    if (s.failed_pct > 50) { console.log('   stopping: the server has fallen over'); break; }
  }

  const find = (test) => report.steps.find(test)?.users ?? null;
  report.slow_from = find((s) => s.latency_ms.p99 > 2000);
  report.unusable_from = find((s) => s.latency_ms.p50 > 5000);
  report.breaking_point = find((s) => s.failed_pct > 1);
  report.peak_answers_per_second = Math.max(...report.steps.map((s) => s.answers_per_second));
  report.peak_memory_mb = Math.max(...report.steps.map((s) => s.server_peak_memory_mb ?? 0)) || null;
  report.server_survived = await healthy();
  report.roster_check = await rosterCheck(setup.matchIds);
  console.log(`\nSlow (p99 over 2 s) from ${report.slow_from ?? 'never'} users; median over 5 s from ${report.unusable_from ?? 'never'}; ` +
    `over 1% failing from ${report.breaking_point ?? 'never'}; peak ${report.peak_answers_per_second} answers/s; ` +
    `memory peak ${report.peak_memory_mb} MB; server ${report.server_survived ? 'still running' : 'NOT answering'}`);
  if (report.roster_check) console.log(`Rosters: ${JSON.stringify(report.roster_check)}`);

  fs.mkdirSync(path.join(__dirname, 'results'), { recursive: true });
  fs.writeFileSync(path.join(__dirname, 'results', `breaking-${MODE}.json`), JSON.stringify(report, null, 2));
  console.log(`Saved stress/results/breaking-${MODE}.json`);
})()
  .catch((err) => { console.error('❌', err); process.exitCode = 1; })
  .finally(() => db.pool.end());
