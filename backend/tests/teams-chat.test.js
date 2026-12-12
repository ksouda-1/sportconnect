const { api, db, registerUser, quickUsers, createSlot, createMatch, auth } = require('./helpers');
const { deleteOldMessages } = require('../src/services/chat');

afterAll(() => db.pool.end());

let hour = 500; // a new kickoff time for every match, so players never clash with their other matches

const join = (user, matchId, team) =>
  auth(api().post(`/api/v1/matches/${matchId}/join`), user).send(team ? { team } : {});
const switchTeam = (user, matchId, team) => auth(api().post(`/api/v1/matches/${matchId}/team`), user).send({ team });
const leave = (user, matchId) => auth(api().post(`/api/v1/matches/${matchId}/leave`), user);
const read = (user, matchId, room, after) =>
  auth(api().get(`/api/v1/matches/${matchId}/chat`).query(after ? { room, after } : { room }), user);
const say = (user, matchId, room, body) => auth(api().post(`/api/v1/matches/${matchId}/chat`), user).send({ room, body });

async function newMatch({ format = '5v5', host, ...rest } = {}) {
  host = host || await registerUser();
  hour += 2;
  const res = await createMatch(host.token, { slot_id: await createSlot({ hoursFromNow: hour }), format, ...rest });
  if (res.status !== 201) throw new Error(`create failed: ${JSON.stringify(res.body)}`);
  return { host, match: res.body.match };
}

/** Fill a team directly in the database with n quick players. */
async function fillTeam(matchId, team, n) {
  const ids = await quickUsers(n);
  await db.query(
    'INSERT INTO match_participants (match_id, user_id, team) SELECT $1, unnest($2::uuid[]), $3', [matchId, ids, team]
  );
}

const endMatch = (matchId, hoursAgo) => db.query(
  `UPDATE venue_time_slots SET start_time = now() - make_interval(secs => $2) - interval '1 hour',
                               end_time = now() - make_interval(secs => $2)
   WHERE id = (SELECT venue_slot_id FROM matches WHERE id = $1)`,
  [matchId, hoursAgo * 3600]
);

describe('teams', () => {
  test('the host is in team A unless they choose B; the roster shows teams', async () => {
    const { match } = await newMatch();
    expect(match.players[0].team).toBe('A');
    expect(match).toMatchObject({ team_size: 6, teams: { A: 1, B: 0 } });

    const { match: other } = await newMatch({ team: 'B' });
    expect(other.players[0].team).toBe('B');
  });

  test('a player can pick a side; without one they go to the side with more room', async () => {
    const { match } = await newMatch();
    const [a, b] = [await registerUser(), await registerUser()];
    expect((await join(a, match.id, 'A')).body.match.teams).toEqual({ A: 2, B: 0 });
    const res = await join(b, match.id);
    expect(res.body.match.players.find((p) => p.id === b.id).team).toBe('B');
  });

  test('a full team refuses new players, but the other side still has room', async () => {
    const { match } = await newMatch();
    await fillTeam(match.id, 'A', 5); // 6 of 6 with the host
    const player = await registerUser();
    const res = await join(player, match.id, 'A');
    expect(res.status).toBe(409);
    expect(res.body.error.code).toBe('TEAM_FULL');
    expect((await join(player, match.id, 'B')).status).toBe(200);
  });

  test('rejects a team that is not A or B', async () => {
    const { match } = await newMatch();
    const res = await join(await registerUser(), match.id, 'C');
    expect(res.status).toBe(400);
    expect(res.body.error.fields.team).toBeDefined();
  });

  test('racing for the last place in one team: exactly one gets it', async () => {
    const { match } = await newMatch();
    await fillTeam(match.id, 'A', 4); // 5 of 6
    const players = await Promise.all([registerUser(), registerUser(), registerUser()]);
    const results = await Promise.all(players.map((p) => join(p, match.id, 'A')));
    expect(results.map((r) => r.status).sort()).toEqual([200, 409, 409]);
    const { rows } = await db.query(
      `SELECT count(*)::int AS n FROM match_participants WHERE match_id = $1 AND team = 'A' AND status = 'confirmed'`,
      [match.id]
    );
    expect(rows[0].n).toBe(6);
  });

  test('a player can switch to the other team if it has room', async () => {
    const { match } = await newMatch();
    const player = await registerUser();
    await join(player, match.id, 'A');
    const res = await switchTeam(player, match.id, 'B');
    expect(res.status).toBe(200);
    expect(res.body.match.teams).toEqual({ A: 1, B: 1 });

    await fillTeam(match.id, 'A', 5);
    const back = await switchTeam(player, match.id, 'A');
    expect(back.status).toBe(409);
    expect(back.body.error.code).toBe('TEAM_FULL');
  });

  test('only players in the match can switch teams', async () => {
    const { match } = await newMatch();
    const res = await switchTeam(await registerUser(), match.id, 'B');
    expect(res.status).toBe(409);
    expect(res.body.error.code).toBe('NOT_IN_MATCH');
  });
});

describe('match chat', () => {
  test('everyone in the match shares one room; each team has its own', async () => {
    const { host, match } = await newMatch();
    const mate = await registerUser();
    const rival = await registerUser();
    await join(mate, match.id, 'A');
    await join(rival, match.id, 'B');

    expect((await say(host, match.id, 'all', 'Hi all, see you at 8')).status).toBe(201);
    expect((await say(host, match.id, 'team', 'Team A: I can play in goal')).status).toBe(201);
    expect((await say(rival, match.id, 'team', 'Team B secret plan')).status).toBe(201);

    const all = await read(rival, match.id, 'all');
    expect(all.body.messages.map((m) => m.body)).toEqual(['Hi all, see you at 8']);
    expect(all.body.messages[0].user).toEqual({ id: host.id, full_name: expect.any(String) });

    const teamA = await read(mate, match.id, 'team');
    expect(teamA.body).toMatchObject({ team: 'A', can_post: true });
    expect(teamA.body.messages.map((m) => m.body)).toEqual(['Team A: I can play in goal']);

    // The other team can't see team A's room
    const teamB = await read(rival, match.id, 'team');
    expect(teamB.body.messages.map((m) => m.body)).toEqual(['Team B secret plan']);
    expect(teamB.body.messages[0].is_mine).toBe(true);
  });

  test('"after" returns only newer messages, oldest first', async () => {
    const { host, match } = await newMatch();
    const first = (await say(host, match.id, 'all', 'one')).body.message;
    await say(host, match.id, 'all', 'two');
    await say(host, match.id, 'all', 'three');
    const res = await read(host, match.id, 'all', first.id);
    expect(res.body.messages.map((m) => m.body)).toEqual(['two', 'three']);
  });

  test('switching teams moves a player to the other team room', async () => {
    const { host, match } = await newMatch();
    const player = await registerUser();
    await join(player, match.id, 'B');
    await say(host, match.id, 'team', 'only for A');
    expect((await read(player, match.id, 'team')).body.messages).toEqual([]);
    await switchTeam(player, match.id, 'A');
    expect((await read(player, match.id, 'team')).body.messages.map((m) => m.body)).toEqual(['only for A']);
  });

  test('people outside the match, and players who left, cannot read or write', async () => {
    const { host, match } = await newMatch();
    await say(host, match.id, 'all', 'hello');
    const stranger = await registerUser();
    for (const res of [await read(stranger, match.id, 'all'), await say(stranger, match.id, 'all', 'hi')]) {
      expect(res.status).toBe(403);
      expect(res.body.error.code).toBe('NOT_IN_MATCH');
    }
    const quitter = await registerUser();
    await join(quitter, match.id);
    expect((await read(quitter, match.id, 'all')).status).toBe(200);
    await leave(quitter, match.id);
    expect((await read(quitter, match.id, 'all')).status).toBe(403);
  });

  test('a visitor without a token gets 401', async () => {
    const { match } = await newMatch();
    expect((await api().get(`/api/v1/matches/${match.id}/chat?room=all`)).status).toBe(401);
  });

  test('checks the room and the text', async () => {
    const { host, match } = await newMatch();
    const bad = await say(host, match.id, 'B', 'x');
    expect(bad.status).toBe(400);
    expect(bad.body.error.fields.room).toBeDefined();
    expect((await say(host, match.id, 'all', '   ')).status).toBe(400);
    expect((await say(host, match.id, 'all', 'x'.repeat(501))).status).toBe(400);
    const trimmed = await say(host, match.id, 'all', '  see you  ');
    expect(trimmed.body.message.body).toBe('see you');
  });

  test('writing closes 24 hours after the match ends, and after a cancellation; reading still works', async () => {
    const { host, match } = await newMatch();
    await endMatch(match.id, 23);
    expect((await say(host, match.id, 'all', 'good game')).status).toBe(201);
    await endMatch(match.id, 25);
    const late = await say(host, match.id, 'all', 'too late');
    expect(late.status).toBe(409);
    expect(late.body.error.code).toBe('CHAT_CLOSED');
    expect((await read(host, match.id, 'all')).body).toMatchObject({ can_post: false, messages: [{ body: 'good game' }] });

    const { host: other, match: cancelled } = await newMatch();
    await auth(api().post(`/api/v1/matches/${cancelled.id}/cancel`), other);
    expect((await say(other, cancelled.id, 'all', 'anyone?')).body.error.code).toBe('CHAT_CLOSED');
  });

  test('at most 20 messages a minute', async () => {
    const { host, match } = await newMatch();
    for (let i = 0; i < 20; i += 1) expect((await say(host, match.id, 'all', `m${i}`)).status).toBe(201);
    const res = await say(host, match.id, 'all', 'one more');
    expect(res.status).toBe(429);
    expect(res.body.error.code).toBe('CHAT_TOO_FAST');
  });

  test('messages are deleted 30 days after the match', async () => {
    const { host, match } = await newMatch();
    const { match: recent } = await newMatch({ host });
    await say(host, match.id, 'all', 'old');
    await say(host, recent.id, 'all', 'recent');
    await endMatch(match.id, 31 * 24);
    await endMatch(recent.id, 29 * 24);
    await deleteOldMessages();
    const { rows } = await db.query('SELECT match_id FROM match_messages WHERE match_id = ANY($1)', [[match.id, recent.id]]);
    expect(rows.map((r) => r.match_id)).toEqual([recent.id]);
  });

  test('the data export lists my messages, and deleting the account removes them', async () => {
    const { host, match } = await newMatch();
    const player = await registerUser();
    await join(player, match.id);
    await say(player, match.id, 'all', 'mine');
    await say(player, match.id, 'team', 'mine too');
    await say(host, match.id, 'all', 'not mine');

    const exported = await auth(api().get('/api/v1/me/export'), player);
    expect(exported.body.chat_messages.map((m) => [m.room, m.body])).toEqual([['all', 'mine'], ['team', 'mine too']]);

    const del = await auth(api().delete('/api/v1/me'), player).send({ password: 'Test1234!' });
    expect(del.status).toBe(204);
    expect((await read(host, match.id, 'all')).body.messages.map((m) => m.body)).toEqual(['not mine']);
  });
});
