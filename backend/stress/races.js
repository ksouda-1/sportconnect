/**
 * Race tests: many requests for the same thing at the same instant. After each one, the database is checked
 * directly, so a bug can't hide behind a friendly API answer.
 *
 *   DB_NAME=sportconnect_stress node stress/races.js
 */
const fs = require('fs');
const path = require('path');
const { db, makeUsers, freeSlots, call, tally } = require('./lib');

const ROUNDS = Number(process.env.ROUNDS) || 5;
const report = { started: new Date().toISOString(), scenarios: [] };
let failures = 0;

function check(ok, text) {
  console.log(`   ${ok ? '✅' : '❌'} ${text}`);
  if (!ok) failures++;
  return ok;
}

const confirmedCount = async (matchId) =>
  Number((await db.query(`SELECT count(*) FROM match_participants WHERE match_id = $1 AND status = 'confirmed'`, [matchId])).rows[0].count);

async function hostMatch(host, slot, format = '5v5') {
  const res = await call('POST', '/api/v1/matches', { user: host, body: { slot_id: slot.id, format } });
  if (res.status !== 201) throw new Error(`Could not create a match: ${res.status} ${res.code}`);
  return res.json.match;
}

/** 1. The last spots: a 5v5 (12 places, host already in) and N players press Join at the same moment. */
async function lastSpotRush(players) {
  console.log(`\n1. ${players} players join the same 5v5 at once (11 free places), ${ROUNDS} rounds`);
  const rounds = [];
  for (let r = 0; r < ROUNDS; r++) {
    const [host, ...users] = await makeUsers(players + 1, `rush${r}`);
    const match = await hostMatch(host, (await freeSlots(1))[0]);
    const results = await Promise.all(users.map((u) => call('POST', `/api/v1/matches/${match.id}/join`, { user: u })));
    const ok = results.filter((x) => x.status === 200).length;
    const inDb = await confirmedCount(match.id);
    const status = (await db.query('SELECT status FROM matches WHERE id = $1', [match.id])).rows[0].status;
    console.log(`   round ${r + 1}: ${JSON.stringify(tally(results))}`);
    check(ok === 11 && inDb === 12 && status === 'full', `round ${r + 1}: ${ok} joined, ${inDb}/12 in the database, match is "${status}"`);
    rounds.push({ joined: ok, in_db: inDb, max: 12, status, outcomes: tally(results), slowest_ms: Math.round(Math.max(...results.map((x) => x.ms))) });
  }
  report.scenarios.push({ name: 'last_spot_rush', players, rounds });
}

/** 2. One pitch-hour: N hosts try to book the same slot at the same moment. */
async function samePitchHour(hosts) {
  console.log(`\n2. ${hosts} hosts book the same pitch hour at once, ${ROUNDS} rounds`);
  const rounds = [];
  for (let r = 0; r < ROUNDS; r++) {
    const users = await makeUsers(hosts, `book${r}`);
    const slot = (await freeSlots(1))[0];
    const results = await Promise.all(users.map((u) => call('POST', '/api/v1/matches', { user: u, body: { slot_id: slot.id, format: '5v5' } })));
    const created = results.filter((x) => x.status === 201).length;
    const active = Number((await db.query(`SELECT count(*) FROM matches WHERE venue_slot_id = $1 AND status <> 'cancelled'`, [slot.id])).rows[0].count);
    console.log(`   round ${r + 1}: ${JSON.stringify(tally(results))}`);
    check(created === 1 && active === 1, `round ${r + 1}: ${created} booking accepted, ${active} active match for that hour`);
    rounds.push({ created, active_in_db: active, outcomes: tally(results) });
  }
  report.scenarios.push({ name: 'same_pitch_hour', hosts, rounds });
}

/** 3. One player, many matches at the same hour (different pitches): presses Join on all of them at once. */
async function samePlayerSameHour(matches) {
  console.log(`\n3. One player joins ${matches} matches at the same hour at once, ${ROUNDS} rounds`);
  const rounds = [];
  for (let r = 0; r < ROUNDS; r++) {
    // A time with enough different pitches free
    const { rows: [time] } = await db.query(
      `SELECT s.start_time FROM venue_time_slots s JOIN venues v ON v.id = s.venue_id
       WHERE s.status = 'open' AND '5v5' = ANY (v.formats) AND s.start_time > now() + interval '2 days'
       GROUP BY s.start_time HAVING count(*) >= $1 ORDER BY random() LIMIT 1`,
      [matches]
    );
    if (!time) throw new Error('No hour with enough free pitches');
    const slots = (await db.query(
      `SELECT s.id FROM venue_time_slots s JOIN venues v ON v.id = s.venue_id
       WHERE s.status = 'open' AND '5v5' = ANY (v.formats) AND s.start_time = $1 LIMIT $2`,
      [time.start_time, matches]
    )).rows;
    const hosts = await makeUsers(slots.length, `host${r}`);
    const created = await Promise.all(slots.map((s, i) => hostMatch(hosts[i], s)));
    const [player] = await makeUsers(1, `player${r}`);
    const results = await Promise.all(created.map((m) => call('POST', `/api/v1/matches/${m.id}/join`, { user: player })));
    const ok = results.filter((x) => x.status === 200).length;
    const inDb = Number((await db.query(
      `SELECT count(*) FROM match_participants WHERE user_id = $1 AND status = 'confirmed'`, [player.id])).rows[0].count);
    console.log(`   round ${r + 1}: ${JSON.stringify(tally(results))}`);
    check(ok === 1 && inDb === 1, `round ${r + 1}: joined ${ok} of ${slots.length}, in ${inDb} match in the database`);
    rounds.push({ matches: slots.length, joined: ok, in_db: inDb, outcomes: tally(results) });
  }
  report.scenarios.push({ name: 'same_player_same_hour', matches, rounds });
}

/** 4. Churn: players keep joining and leaving one 5v5 for a while; the count is sampled the whole time. */
async function joinLeaveChurn(players, seconds) {
  console.log(`\n4. ${players} players keep joining and leaving one 5v5 for ${seconds} s`);
  const [host, ...users] = await makeUsers(players + 1, 'churn');
  const match = await hostMatch(host, (await freeSlots(1))[0]);
  const until = Date.now() + seconds * 1000;
  let maxSeen = 0;
  let samples = 0;
  const sampler = (async () => {
    while (Date.now() < until) {
      maxSeen = Math.max(maxSeen, await confirmedCount(match.id));
      samples++;
      await new Promise((r) => setTimeout(r, 20));
    }
  })();
  const all = [];
  await Promise.all(users.map(async (u) => {
    while (Date.now() < until) {
      all.push(await call('POST', `/api/v1/matches/${match.id}/join`, { user: u }));
      all.push(await call('POST', `/api/v1/matches/${match.id}/leave`, { user: u }));
    }
  }));
  await sampler;
  const final = await confirmedCount(match.id);
  const { status } = (await db.query('SELECT status FROM matches WHERE id = $1', [match.id])).rows[0];
  const expectedStatus = final >= 12 ? 'full' : 'open';
  console.log(`   ${all.length} requests: ${JSON.stringify(tally(all))}`);
  check(maxSeen <= 12, `never more than 12 players (highest of ${samples} samples: ${maxSeen})`);
  check(status === expectedStatus, `ends with ${final} players and status "${status}" (expected "${expectedStatus}")`);
  check(!all.some((x) => x.status >= 500 || x.status === 0), 'no server errors');
  report.scenarios.push({ name: 'join_leave_churn', players, seconds, requests: all.length, max_seen: maxSeen, samples, final, status, outcomes: tally(all) });
}

(async () => {
  await lastSpotRush(Number(process.env.RUSH) || 200);
  await samePitchHour(Number(process.env.HOSTS) || 100);
  await samePlayerSameHour(Number(process.env.SAME_HOUR) || 5);
  await joinLeaveChurn(Number(process.env.CHURN) || 40, Number(process.env.CHURN_SECONDS) || 15);
  report.failures = failures;
  fs.mkdirSync(path.join(__dirname, 'results'), { recursive: true });
  fs.writeFileSync(path.join(__dirname, 'results', 'races.json'), JSON.stringify(report, null, 2));
  console.log(failures ? `\n❌ ${failures} checks failed` : '\n✅ All race checks passed');
  process.exitCode = failures ? 1 : 0;
})()
  .catch((err) => { console.error('❌', err.message); process.exitCode = 1; })
  .finally(() => db.pool.end());
