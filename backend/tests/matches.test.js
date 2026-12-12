const { api, db, registerUser, quickUsers, verifyStudent, createSlot, createMatch, auth } = require('./helpers');

afterAll(() => db.pool.end());

const join = (user, matchId) => auth(api().post(`/api/v1/matches/${matchId}/join`), user);
const leave = (user, matchId) => auth(api().post(`/api/v1/matches/${matchId}/leave`), user);
const cancel = (user, matchId) => auth(api().post(`/api/v1/matches/${matchId}/cancel`), user);

/** Host creates a match on a new slot; returns { host, match }. */
async function newMatch({ format = '5v5', hoursFromNow = 48, host, ...rest } = {}) {
  host = host || await registerUser();
  const slotId = await createSlot({ hoursFromNow });
  const res = await createMatch(host.token, { slot_id: slotId, format, ...rest });
  if (res.status !== 201) throw new Error(`create failed: ${JSON.stringify(res.body)}`);
  return { host, match: res.body.match, slotId };
}

/** Move a match's slot so it starts `hours` from now (negative = already started). */
const moveKickoff = (matchId, hours) => db.query(
  `UPDATE venue_time_slots SET start_time = now() + make_interval(secs => $2),
                               end_time = now() + make_interval(secs => $2) + interval '1 hour'
   WHERE id = (SELECT venue_slot_id FROM matches WHERE id = $1)`,
  [matchId, hours * 3600]
);

describe('creating a match', () => {
  test('host is on the roster, slot becomes booked, capacity follows the format', async () => {
    const { host, match, slotId } = await newMatch({ format: '7v7', skill_level: 'intermediate', description: 'Friendly' });
    expect(match).toMatchObject({
      status: 'open', format: '7v7', player_count: 1, min_players: 12, max_players: 16, spots_left: 15,
      skill_level: 'intermediate', description: 'Friendly', host: { id: host.id },
    });
    expect(match.players.map((p) => p.id)).toEqual([host.id]);
    expect(match.price_per_player).toBe(1200);
    const slot = await db.query('SELECT status FROM venue_time_slots WHERE id = $1', [slotId]);
    expect(slot.rows[0].status).toBe('booked');
  });

  test('rejects a format the venue does not offer', async () => {
    const host = await registerUser();
    const slotId = await createSlot({ formats: ['5v5'] });
    const res = await createMatch(host.token, { slot_id: slotId, format: '11v11' });
    expect(res.status).toBe(400);
    expect(res.body.error.code).toBe('FORMAT_NOT_OFFERED');
  });

  test('rejects a slot that is already booked (pitch double-booking lock)', async () => {
    const { slotId } = await newMatch();
    const other = await registerUser();
    const res = await createMatch(other.token, { slot_id: slotId, format: '5v5' });
    expect(res.status).toBe(409);
    expect(res.body.error.code).toBe('SLOT_UNAVAILABLE');
  });

  test('two hosts racing for the same slot: exactly one wins', async () => {
    const slotId = await createSlot();
    const [a, b] = await Promise.all([registerUser(), registerUser()]);
    const results = await Promise.all([a, b].map((u) => createMatch(u.token, { slot_id: slotId, format: '5v5' })));
    expect(results.map((r) => r.status).sort()).toEqual([201, 409]);
  });

  test('rejects a slot that has already started', async () => {
    const host = await registerUser();
    const slotId = await createSlot({ hoursFromNow: -0.5 });
    const res = await createMatch(host.token, { slot_id: slotId, format: '5v5' });
    expect(res.status).toBe(400);
    expect(res.body.error.code).toBe('SLOT_IN_PAST');
  });

  test('rejects missing or invalid fields', async () => {
    const host = await registerUser();
    const res = await createMatch(host.token, { format: '6v6', skill_level: 'pro' });
    expect(res.status).toBe(400);
    expect(Object.keys(res.body.error.fields).sort()).toEqual(['format', 'skill_level', 'slot_id']);
  });

  test('host with a clashing match gets 409', async () => {
    const { host } = await newMatch({ hoursFromNow: 72 });
    const slotId = await createSlot({ hoursFromNow: 72.5 });
    const res = await createMatch(host.token, { slot_id: slotId, format: '5v5' });
    expect(res.status).toBe(409);
    expect(res.body.error.code).toBe('SCHEDULE_CONFLICT');
  });
});

describe('joining (capacity, overlap, concurrency)', () => {
  test('players can join until the match is full; leaving reopens it', async () => {
    const { match } = await newMatch({ format: '5v5' }); // max 12
    const players = [];
    for (let i = 0; i < 11; i += 1) players.push(await registerUser());
    for (const p of players) expect((await join(p, match.id)).status).toBe(200);

    const full = (await api().get(`/api/v1/matches/${match.id}`)).body.match;
    expect(full).toMatchObject({ status: 'full', player_count: 12, spots_left: 0, price_per_player: 100 });

    const late = await registerUser();
    const rejected = await join(late, match.id);
    expect(rejected.status).toBe(409);
    expect(rejected.body.error.code).toBe('MATCH_FULL');

    expect((await leave(players[0], match.id)).status).toBe(200);
    expect((await api().get(`/api/v1/matches/${match.id}`)).body.match.status).toBe('open');
    expect((await join(late, match.id)).status).toBe(200);
  });

  test('two players racing for the last place: exactly one is admitted (repeated)', async () => {
    const [host, a, b] = await Promise.all([registerUser(), registerUser(), registerUser()]);
    for (let round = 0; round < 10; round += 1) {
      // A new kickoff time each round, so a and b never clash with their earlier matches
      const { match } = await newMatch({ format: '5v5', host, hoursFromNow: 300 + round * 2 });
      // Fill to 11 of 12 directly in the database
      const fillers = await quickUsers(10);
      await db.query(
        "INSERT INTO match_participants (match_id, user_id, team) SELECT $1, u, CASE WHEN n % 2 = 1 THEN 'A' ELSE 'B' END FROM unnest($2::uuid[]) WITH ORDINALITY AS t(u, n)", [match.id, fillers]
      );
      const results = await Promise.all([join(a, match.id), join(b, match.id)]);
      expect(results.map((r) => r.status).sort()).toEqual([200, 409]);
      const count = await db.query(
        `SELECT count(*)::int AS n FROM match_participants WHERE match_id = $1 AND status = 'confirmed'`, [match.id]
      );
      expect(count.rows[0].n).toBe(12);
    }
  });

  test('cannot join the same match twice', async () => {
    const { match } = await newMatch();
    const p = await registerUser();
    await join(p, match.id);
    const again = await join(p, match.id);
    expect(again.status).toBe(409);
    expect(again.body.error.code).toBe('ALREADY_JOINED');
  });

  test('joining a match that overlaps one you are in returns 409 with the clashing match', async () => {
    const { match: first } = await newMatch({ hoursFromNow: 96 });
    const { match: second } = await newMatch({ hoursFromNow: 96.5 });
    const p = await registerUser();
    expect((await join(p, first.id)).status).toBe(200);
    const res = await join(p, second.id);
    expect(res.status).toBe(409);
    expect(res.body.error.code).toBe('SCHEDULE_CONFLICT');
    expect(res.body.error.conflicting_match.id).toBe(first.id);
  });

  test('back-to-back matches do not count as overlapping', async () => {
    const { match: first } = await newMatch({ hoursFromNow: 120 });
    const { match: second } = await newMatch({ hoursFromNow: 121 });
    const p = await registerUser();
    expect((await join(p, first.id)).status).toBe(200);
    expect((await join(p, second.id)).status).toBe(200);
  });

  test('cannot join a cancelled or started match', async () => {
    const { host, match } = await newMatch();
    const p = await registerUser();
    await cancel(host, match.id);
    expect((await join(p, match.id)).body.error.code).toBe('MATCH_CANCELLED');

    const { match: started } = await newMatch();
    await moveKickoff(started.id, -0.2);
    expect((await join(p, started.id)).body.error.code).toBe('MATCH_STARTED');
  });
});

describe('campus-only matches', () => {
  test('only verified students can create them', async () => {
    const host = await registerUser();
    const slotId = await createSlot();
    const res = await createMatch(host.token, { slot_id: slotId, format: '5v5', is_campus_only: true });
    expect(res.status).toBe(403);
    expect(res.body.error.code).toBe('NOT_STUDENT_VERIFIED');
  });

  test("only verified students of the host's university can join", async () => {
    const host = await registerUser();
    await verifyStudent(host.id, 'altinbas.edu.tr');
    const { match } = await newMatch({ host, is_campus_only: true });
    expect(match.campus.university_name).toBe('Altınbaş Üniversitesi');

    const unverified = await registerUser();
    expect((await join(unverified, match.id)).body.error.code).toBe('CAMPUS_ONLY');

    const otherUni = await registerUser();
    await verifyStudent(otherUni.id, 'itu.edu.tr');
    expect((await join(otherUni, match.id)).body.error.code).toBe('CAMPUS_ONLY');

    const sameUni = await registerUser();
    await verifyStudent(sameUni.id, 'altinbas.edu.tr');
    expect((await join(sameUni, match.id)).status).toBe(200);
  });
});

describe('leaving (FR-2.9, 2.10)', () => {
  test('the host cannot leave', async () => {
    const { host, match } = await newMatch();
    const res = await leave(host, match.id);
    expect(res.status).toBe(400);
    expect(res.body.error.code).toBe('HOST_CANNOT_LEAVE');
  });

  test('leaving 5 hours before is on time; 3 hours before is recorded as late', async () => {
    const { match } = await newMatch({ hoursFromNow: 5 });
    const early = await registerUser();
    await join(early, match.id);
    const res5 = await leave(early, match.id);
    expect(res5.status).toBe(200);
    expect(res5.body.left_late).toBe(false);

    const { match: soon } = await newMatch({ hoursFromNow: 3 });
    const lateLeaver = await registerUser();
    await join(lateLeaver, soon.id);
    const res3 = await leave(lateLeaver, soon.id);
    expect(res3.body.left_late).toBe(true);
    const row = await db.query('SELECT status, left_late FROM match_participants WHERE match_id = $1 AND user_id = $2', [soon.id, lateLeaver.id]);
    expect(row.rows[0]).toEqual({ status: 'left', left_late: true });
  });

  test('cannot leave after kickoff or a match you are not in', async () => {
    const { match } = await newMatch();
    const p = await registerUser();
    expect((await leave(p, match.id)).body.error.code).toBe('NOT_IN_MATCH');
    await join(p, match.id);
    await moveKickoff(match.id, -0.2);
    expect((await leave(p, match.id)).body.error.code).toBe('MATCH_STARTED');
  });
});

describe('cancelling (FR-2.11, 2.12)', () => {
  test('only the host can cancel', async () => {
    const { match } = await newMatch();
    const p = await registerUser();
    await join(p, match.id);
    const res = await cancel(p, match.id);
    expect(res.status).toBe(403);
    expect(res.body.error.code).toBe('NOT_HOST');
  });

  test('cancelling 8 hours before frees the slot and notifies players', async () => {
    const { host, match, slotId } = await newMatch({ hoursFromNow: 8 });
    const p = await registerUser();
    await join(p, match.id);

    const res = await cancel(host, match.id);
    expect(res.status).toBe(200);
    expect(res.body.match).toMatchObject({ status: 'cancelled', cancelled_late: false });

    const slot = await db.query('SELECT status FROM venue_time_slots WHERE id = $1', [slotId]);
    expect(slot.rows[0].status).toBe('open');
    // The freed slot can be booked again
    const other = await registerUser();
    expect((await createMatch(other.token, { slot_id: slotId, format: '5v5' })).status).toBe(201);

    const notes = (await auth(api().get('/api/v1/notifications'), p)).body;
    expect(notes.notifications[0]).toMatchObject({ type: 'match_cancelled', payload: { match_id: match.id } });
  });

  test('cancelling 4 hours before is recorded as late', async () => {
    const { host, match } = await newMatch({ hoursFromNow: 4 });
    const res = await cancel(host, match.id);
    expect(res.body.match.cancelled_late).toBe(true);
  });

  test('cannot cancel after kickoff', async () => {
    const { host, match } = await newMatch();
    await moveKickoff(match.id, -0.2);
    expect((await cancel(host, match.id)).body.error.code).toBe('MATCH_STARTED');
  });
});

describe('browsing and status', () => {
  test('a match whose end time has passed shows as completed and is not listed', async () => {
    const { match } = await newMatch();
    await moveKickoff(match.id, -2);
    const res = await api().get(`/api/v1/matches/${match.id}`);
    expect(res.body.match.status).toBe('completed');
    const list = await api().get('/api/v1/matches');
    expect(list.body.matches.find((m) => m.id === match.id)).toBeUndefined();
  });

  test('filters by format and open places', async () => {
    const { match: open7 } = await newMatch({ format: '7v7' });
    const res = await api().get('/api/v1/matches?format=7v7&has_space=true');
    expect(res.status).toBe(200);
    expect(res.body.matches.every((m) => m.format === '7v7' && m.status === 'open')).toBe(true);
    expect(res.body.matches.map((m) => m.id)).toContain(open7.id);
    expect((await api().get('/api/v1/matches?date=05-12-2026')).status).toBe(400);
  });

  test('venue slots show booked status and the match', async () => {
    const venues = (await api().get('/api/v1/venues?district=Kadıköy')).body.venues;
    expect(venues).toHaveLength(1);
    const today = new Date(Date.now() + 2 * 24 * 3600e3).toISOString().slice(0, 10);
    const slots = (await api().get(`/api/v1/venues/${venues[0].id}/slots?date=${today}`)).body.slots;
    expect(slots.length).toBe(15); // Kadıköy: 09:00–24:00
    expect(slots[0]).toMatchObject({ status: 'open', price: 3500, match: null });
  });
});

test('venues have contact details; a photo only when the file is on this computer', async () => {
  const { venues } = (await api().get('/api/v1/venues')).body;
  expect(venues).toContainEqual(expect.objectContaining({ name: 'Vezirspor', phone: '(0216) 321 91 90', is_estimate: false }));
  const { id } = venues.find((v) => v.name === 'Vezirspor');

  const { forgetPhotos } = require('../src/services/venuePhotos');
  const exists = jest.spyOn(require('fs'), 'existsSync').mockReturnValue(false);
  forgetPhotos();
  const without = (await api().get(`/api/v1/venues/${id}`)).body.venue;
  exists.mockReturnValue(true);
  forgetPhotos();
  const withPhoto = (await api().get(`/api/v1/venues/${id}`)).body.venue;
  const checks = exists.mock.calls.length;
  await api().get(`/api/v1/venues/${id}`);
  const checksAfter = exists.mock.calls.length;
  exists.mockRestore();
  forgetPhotos();
  expect(checksAfter).toBe(checks); // remembered, not checked again
  expect(without).toMatchObject({ photo_url: null, photo_credit: null });
  expect(withPhoto.photo_url).toMatch(/\/venue-photos\/vezirspor\.jpg$/);
  expect(withPhoto.photo_credit).toBe('vezirspor.com.tr');
});

describe('notifications', () => {
  test('host is notified when players join and leave; read-all clears the badge', async () => {
    const { host, match } = await newMatch();
    const p = await registerUser();
    await join(p, match.id);
    await leave(p, match.id);

    const res = await auth(api().get('/api/v1/notifications'), host);
    expect(res.body.unread_count).toBe(2);
    expect(res.body.notifications.map((n) => n.type)).toEqual(['player_left', 'player_joined']);

    expect((await auth(api().post('/api/v1/notifications/read-all'), host)).status).toBe(204);
    expect((await auth(api().get('/api/v1/notifications'), host)).body.unread_count).toBe(0);
  });
});
