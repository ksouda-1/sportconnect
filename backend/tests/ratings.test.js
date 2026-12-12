const { api, db, PASSWORD, registerUser, quickUsers, createSlot, createMatch, auth } = require('./helpers');
const { openRatings, revealClosed } = require('../src/services/ratings');

afterAll(() => db.pool.end());

/** A match with these players (the first one hosts) that ended `hoursAgo` hours ago. */
async function playedMatch(ids, hoursAgo = 1) {
  const slot = await createSlot({ hoursFromNow: -hoursAgo - 1 });
  const { rows } = await db.query(
    `INSERT INTO matches (host_id, venue_slot_id, format, min_players, max_players) VALUES ($1, $2, '5v5', 8, 12) RETURNING id`,
    [ids[0], slot]
  );
  await db.query("INSERT INTO match_participants (match_id, user_id, team) SELECT $1, u, CASE WHEN n % 2 = 1 THEN 'A' ELSE 'B' END FROM unnest($2::uuid[]) WITH ORDINALITY AS t(u, n)", [rows[0].id, ids]);
  return rows[0].id;
}

/** Move a match so that it ended `hours` hours (and a minute, to stay clear of the edge) ago. */
const endedAgo = (matchId, hours) => db.query(
  `UPDATE venue_time_slots SET start_time = now() - make_interval(hours => $2::int + 1, mins => 1), end_time = now() - make_interval(hours => $2::int, mins => 1)
   WHERE id = (SELECT venue_slot_id FROM matches WHERE id = $1)`,
  [matchId, hours]
);

const rate = (user, matchId, match_score, honors, no_shows) =>
  auth(api().put(`/api/v1/matches/${matchId}/ratings`), user).send({ match_score, honors, no_shows });
const ratingsOf = async (user, matchId) => (await auth(api().get(`/api/v1/matches/${matchId}/ratings`), user)).body.ratings;
const reliability = async (user, id = user.id) => (await auth(api().get(`/api/v1/users/${id}`), user)).body.user.reliability;
const score = async (id) => Number((await db.query('SELECT reliability_score AS s FROM users WHERE id = $1', [id])).rows[0].s);
const insertRatings = (matchId, raters, ratee, value, tag = null) => db.query(
  'INSERT INTO ratings (match_id, rater_id, ratee_id, score, feedback_tag) SELECT $1, unnest($2::uuid[]), $3, $4, $5',
  [matchId, raters, ratee, value, tag]
);

describe('rating window (FR-2.15 to 2.18, TC-RATE-01)', () => {
  test('players can rate for 24 hours after the end, and change it', async () => {
    const [a, b, c] = [await registerUser(), await registerUser(), await registerUser()];
    const match = await playedMatch([a.id, b.id, c.id], 23);
    const first = await rate(a, match, 3, [b.id], [c.id]);
    expect(first.status).toBe(200);
    expect(first.body.ratings).toMatchObject({
      status: 'open', given: { match_score: 3, honors: [b.id], no_shows: [c.id] }, results: null,
    });
    await rate(a, match, 5, [c.id]);
    expect((await ratingsOf(a, match)).given).toEqual({ match_score: 5, honors: [c.id], no_shows: [] });

    await endedAgo(match, 25);
    const late = await rate(a, match, 4);
    expect([late.status, late.body.error.code]).toEqual([409, 'RATING_CLOSED']);
  });

  test('not before the end, not after a cancellation, and only by players', async () => {
    const [host, other] = [await registerUser(), await registerUser()];
    const upcoming = (await createMatch(host.token, { slot_id: await createSlot({ hoursFromNow: 20 }), format: '5v5' })).body.match;
    await auth(api().post(`/api/v1/matches/${upcoming.id}/join`), other);
    const code = async (user, id) => (await rate(user, id, 5)).body.error.code;
    expect(await code(host, upcoming.id)).toBe('MATCH_NOT_OVER');

    const played = await playedMatch([other.id, ...await quickUsers(1)]);
    expect(await code(host, played)).toBe('NOT_IN_MATCH');
    expect((await auth(api().get(`/api/v1/matches/${played}/ratings`), host)).status).toBe(409);
    await db.query(`UPDATE matches SET status = 'cancelled' WHERE id = $1`, [played]);
    expect(await code(other, played)).toBe('MATCH_CANCELLED');
    expect((await api().get(`/api/v1/matches/${played}/ratings`)).status).toBe(401);
  });

  test('rejects wrong ratings', async () => {
    const a = await registerUser();
    const [b, stranger] = await quickUsers(2);
    const match = await playedMatch([a.id, b]);
    for (const bad of [
      [], [0], [6], [2.5], ['5'], [5, [a.id]], [5, [stranger]], [5, ['x']], [5, [null]], [5, [b, b]], [5, b], [5, [b], [b]], [5, [], [a.id]],
    ]) {
      expect((await rate(a, match, ...bad)).status).toBe(400);
    }
    expect((await ratingsOf(a, match)).given).toEqual({ match_score: null, honors: [], no_shows: [] });
  });

  test('the job completes the match and invites its players once', async () => {
    const [a, b] = [await registerUser(), await registerUser()];
    const match = await playedMatch([a.id, b.id]);
    const old = await playedMatch([a.id, b.id], 30);
    await openRatings();
    await openRatings();
    const notes = (await auth(api().get('/api/v1/notifications'), b)).body.notifications;
    expect(notes.map((n) => [n.type, n.payload.match_id])).toEqual([['ratings_open', match]]);
    await rate(b, match, 5); // also answers the invitation
    expect((await auth(api().get('/api/v1/notifications'), b)).body.unread_count).toBe(0);
    const { rows } = await db.query('SELECT status FROM matches WHERE id = ANY($1)', [[match, old]]);
    expect(rows.map((r) => r.status)).toEqual(['completed', 'completed']);
  });

  test('past matches say whether they can still be rated', async () => {
    const [a, b] = [await registerUser(), await registerUser()];
    const match = await playedMatch([a.id, b.id]);
    const toRate = async () => (await auth(api().get('/api/v1/me/matches?scope=past'), a)).body.matches.map((m) => m.to_rate);
    expect(await toRate()).toEqual([true]);
    await rate(a, match, 4);
    expect(await toRate()).toEqual([false]);
  });
});

describe('reveal (FR-2.17, TC-RATE-02)', () => {
  test('everything stays hidden until everyone has rated the match', async () => {
    const [a, b] = [await registerUser(), await registerUser()];
    const match = await playedMatch([a.id, b.id]);
    await rate(a, match, 5, [b.id]);
    expect(await ratingsOf(b, match)).toMatchObject({ status: 'open', given: { match_score: null }, results: null });
    expect(await reliability(b)).toEqual({ score: 4, is_new: true, rated_matches: 0, no_shows: 0, honors: 0 });

    const last = await rate(b, match, 2);
    expect(last.body.ratings).toMatchObject({
      status: 'revealed', results: { match_raters: 2, match_average: 3.5, honors: 1, no_shows: [] },
    });
    expect((await ratingsOf(a, match)).results.honors).toBe(0);
    expect(await reliability(b)).toMatchObject({ honors: 1, rated_matches: 1 });
    // One rater has half the weight: (12 + 0.5 × 5) / 3.5
    expect(await score(b.id)).toBeCloseTo(4.14, 2);
    // B didn't like the match, which says nothing about A
    expect(await score(a.id)).toBe(4);
    expect((await rate(a, match, 1)).body.error.code).toBe('RATING_CLOSED');
    const notes = (await auth(api().get('/api/v1/notifications'), a)).body.notifications;
    expect(notes.map((n) => n.type)).toEqual(['ratings_revealed']);
  });

  test('or until the 24 hours are over', async () => {
    const [a, b] = [await registerUser(), await registerUser()];
    const match = await playedMatch([a.id, b.id, ...await quickUsers(3)]);
    await rate(a, match, 1);
    await revealClosed();
    expect((await ratingsOf(b, match)).status).toBe('open');
    await endedAgo(match, 24);
    expect(await ratingsOf(b, match)).toMatchObject({ status: 'closed', results: null });
    await revealClosed();
    expect(await ratingsOf(b, match)).toMatchObject({ status: 'revealed', results: { match_raters: 1, match_average: 1 } });
  });

  test('a good match counts a bit for players who were neither honored nor reported', async () => {
    const [a, b] = [await registerUser(), await registerUser()];
    const [honored, skipped, reported] = await quickUsers(3);
    const match = await playedMatch([a.id, b.id, honored, skipped, reported]);
    await rate(a, match, 5, [honored], [reported]);
    await rate(b, match, 5, [honored]);
    await endedAgo(match, 24);
    await revealClosed();
    expect(await score(honored)).toBeCloseTo(4.25, 2);  // (12 + 5) / 4
    expect(await score(skipped)).toBeCloseTo(4.08, 2);  // (12 + 0.25 × 5) / 3.25
    expect(await score(reported)).toBeCloseTo(4.08, 2); // one report is not enough; B liked the match
    expect((await ratingsOf(a, match)).given).toEqual({ match_score: 5, honors: [honored], no_shows: [reported] });
  });
});

describe('no-shows (FR-2.20, TC-RATE-04)', () => {
  test.each([[2, false], [4, false], [5, true]])('%i of 9 others say so: no-show %s', async (claims, expected) => {
    const ids = await quickUsers(9);
    const viewer = await registerUser();
    const match = await playedMatch([viewer.id, ...ids]);
    const raters = [viewer.id, ...ids.slice(1)];
    await rate(viewer, match, 3, [], [ids[0]]);
    await insertRatings(match, raters.slice(1, claims), ids[0], null, 'no_show');
    await insertRatings(match, raters.slice(claims), ids[0], 5, 'honor');
    await endedAgo(match, 24);
    await revealClosed();
    expect((await reliability(viewer, ids[0])).no_shows).toBe(expected ? 1 : 0);
    expect((await ratingsOf(viewer, match)).results.no_shows).toEqual(expected ? [ids[0]] : []);
    // A no-show replaces what the others gave
    expect(await score(ids[0])).toBeCloseTo(expected ? 3.25 : 4.25, 2);
    // The player stays in the line-up and in their own past matches
    expect((await api().get(`/api/v1/matches/${match}`)).body.match.player_count).toBe(10);
  });

  test('one player alone can never report a no-show', async () => {
    const a = await registerUser();
    const [b] = await quickUsers(1);
    const match = await playedMatch([a.id, b]);
    await rate(a, match, 3, [], [b]);
    await endedAgo(match, 24);
    await revealClosed();
    expect(await score(b)).toBe(4);
  });
});

describe('reliability score (BR-1.2 to 1.6, TC-RATE-03)', () => {
  /** A player with these match results, each from 2 players: 'honor', 'no_show' or the stars of a good match. */
  async function playerWith(results) {
    const [player] = await quickUsers(1);
    for (const r of results) {
      const raters = await quickUsers(2);
      const match = await playedMatch([player, ...raters], 0);
      const tag = typeof r === 'string' ? r : null;
      await insertRatings(match, raters, player, r === 'honor' ? 5 : (tag ? null : r), tag);
      await endedAgo(match, 24);
    }
    await revealClosed();
    return player;
  }

  test.each([
    ['no evidence', [], 4],
    ['one no-show', ['no_show'], 3.25],
    ['one good match without an honor', [4], 4.08],
    ['honored in three matches', ['honor', 'honor', 'honor'], 4.5],
    ['honored in five matches, then a no-show', ['honor', 'honor', 'honor', 'honor', 'honor', 'no_show'], 4.22],
  ])('worked example: %s', async (_, results, expected) => {
    expect(Math.abs(await score(await playerWith(results)) - expected)).toBeLessThanOrEqual(0.011);
  });

  test.each([
    ['a new player', []],
    ['a player with a high score', ['honor', 'honor', 'honor']],
    ['a player who missed a match', ['no_show']],
  ])('a good match without an honor raises the score of %s', async (_, results) => {
    const before = await playerWith(results);
    expect(await score(await playerWith([...results, 4]))).toBeGreaterThan(await score(before));
  });

  test('a good match does not use up a later honor; an honor does', async () => {
    const [player, rater] = await quickUsers(2);
    const counted = [];
    for (const [tag, daysAgo] of [[null, 12], ['honor', 8], [null, 5], ['honor', 2]]) {
      const match = await playedMatch([player, rater]);
      await insertRatings(match, [rater], player, 5, tag);
      await endedAgo(match, daysAgo * 24);
      await revealClosed();
      counted.push((await db.query('SELECT is_counted FROM ratings WHERE match_id = $1', [match])).rows[0].is_counted);
    }
    expect(counted).toEqual([true, true, false, false]);
  });

  test('"new" ends after 3 rated matches; no-shows do not count for it', async () => {
    const viewer = await registerUser();
    expect(await reliability(viewer, await playerWith(['honor', 'honor', 'no_show']))).toMatchObject({ is_new: true, rated_matches: 2, no_shows: 1 });
    expect(await reliability(viewer, await playerWith(['honor', 'honor', 'honor']))).toEqual({ score: 4.5, is_new: false, rated_matches: 3, no_shows: 0, honors: 6 });
  });

  test('old evidence counts less than new evidence', async () => {
    const [player, r1, r2] = await quickUsers(3);
    for (const [tag, days] of [['no_show', 400], ['honor', 2]]) {
      const match = await playedMatch([player, r1, r2]);
      await insertRatings(match, [r1, r2], player, tag === 'honor' ? 5 : null, tag);
      await endedAgo(match, days * 24);
      await revealClosed();
    }
    expect(await score(player)).toBeGreaterThan(4); // without ageing: (12 + 2 × 3) / 5 = 3.6
  });

  test('the same player counts once in 14 days', async () => {
    const [player, rater] = await quickUsers(2);
    const matches = [];
    for (const daysAgo of [20, 10, 3]) {
      const match = await playedMatch([player, rater]);
      await insertRatings(match, [rater], player, 5, 'honor');
      await endedAgo(match, daysAgo * 24);
      matches.push(match);
    }
    await revealClosed();
    const { rows } = await db.query('SELECT match_id, is_counted FROM ratings WHERE ratee_id = $1', [player]);
    const counted = Object.fromEntries(rows.map((r) => [r.match_id, r.is_counted]));
    expect(matches.map((m) => counted[m])).toEqual([true, false, true]);
  });

  test('leaving late lowers the score, coming back restores it', async () => {
    const [host, player] = [await registerUser(), await registerUser()];
    const match = (await createMatch(host.token, { slot_id: await createSlot({ hoursFromNow: 2 }), format: '5v5' })).body.match;
    await auth(api().post(`/api/v1/matches/${match.id}/join`), player);
    await auth(api().post(`/api/v1/matches/${match.id}/leave`), player);
    expect(await score(player.id)).toBeCloseTo(3.71, 2); // (12 + 0.5 × 2) / 3.5
    await auth(api().post(`/api/v1/matches/${match.id}/join`), player);
    expect(await score(player.id)).toBe(4);

    await auth(api().post(`/api/v1/matches/${match.id}/cancel`), host);
    expect(await score(host.id)).toBe(3.5); // (12 + 2) / 4
  });
});

describe('personal data', () => {
  test('the export has given ratings and, without names, revealed ones', async () => {
    const [a, b] = [await registerUser(), await registerUser()];
    const match = await playedMatch([a.id, b.id]);
    const exported = async (user) => (await auth(api().get('/api/v1/me/export'), user)).body;
    await rate(a, match, 3, [b.id]);
    expect(await exported(a)).toMatchObject({
      match_ratings: [{ match_id: match, score: 3 }], ratings_given: [{ match_id: match, player_id: b.id, feedback_tag: 'honor' }],
    });
    expect((await exported(b)).ratings_received).toEqual([]);
    await rate(b, match, 4);
    expect((await exported(b)).ratings_received).toEqual([{ match_id: match, score: 5, feedback_tag: 'honor', is_counted: true }]);
  });

  test('deleting an account removes what others said about it; the others can still finish', async () => {
    const [a, b, gone] = [await registerUser(), await registerUser(), await registerUser()];
    const match = await playedMatch([a.id, b.id, gone.id]);
    await rate(a, match, 5, [b.id, gone.id]);
    await auth(api().delete('/api/v1/me'), gone).send({ password: PASSWORD });
    expect((await db.query('SELECT 1 FROM ratings WHERE ratee_id = $1', [gone.id])).rowCount).toBe(0);
    expect((await rate(b, match, 5, [gone.id])).status).toBe(400);
    expect((await rate(b, match, 5)).body.ratings.status).toBe('revealed');
  });
});
