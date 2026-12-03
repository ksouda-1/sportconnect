const { api, db, PASSWORD, registerUser, quickUsers, createSlot, createMatch, auth } = require('./helpers');
const { openRatings, revealClosed, updateScores } = require('../src/services/ratings');

afterAll(() => db.pool.end());

/** A match with these players (the first one hosts) that ended `hoursAgo` hours ago. */
async function playedMatch(ids, hoursAgo = 1) {
  const slot = await createSlot({ hoursFromNow: -hoursAgo - 1 });
  const { rows } = await db.query(
    `INSERT INTO matches (host_id, venue_slot_id, format, min_players, max_players) VALUES ($1, $2, '5v5', 8, 12) RETURNING id`,
    [ids[0], slot]
  );
  await db.query('INSERT INTO match_participants (match_id, user_id) SELECT $1, unnest($2::uuid[])', [rows[0].id, ids]);
  return rows[0].id;
}

/** Move a match so that it ended `hours` hours (and a minute, to stay clear of the edge) ago. */
const endedAgo = (matchId, hours) => db.query(
  `UPDATE venue_time_slots SET start_time = now() - make_interval(hours => $2::int + 1, mins => 1), end_time = now() - make_interval(hours => $2::int, mins => 1)
   WHERE id = (SELECT venue_slot_id FROM matches WHERE id = $1)`,
  [matchId, hours]
);

const rate = (user, matchId, ratings) => auth(api().put(`/api/v1/matches/${matchId}/ratings`), user).send({ ratings });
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
    const first = await rate(a, match, [{ player_id: b.id, score: 3, tag: 'on_time' }]);
    expect(first.status).toBe(200);
    expect(first.body.ratings).toMatchObject({ status: 'open', given: [{ player_id: b.id, score: 3, tag: 'on_time' }], received: null });

    await rate(a, match, [{ player_id: b.id, score: 5 }]);
    expect((await ratingsOf(a, match)).given).toEqual([{ player_id: b.id, score: 5, tag: null }]);

    await endedAgo(match, 25);
    const late = await rate(a, match, [{ player_id: c.id, score: 5 }]);
    expect([late.status, late.body.error.code]).toEqual([409, 'RATING_CLOSED']);
  });

  test('not before the end, not after a cancellation, and only by players', async () => {
    const [host, other] = [await registerUser(), await registerUser()];
    const upcoming = (await createMatch(host.token, { slot_id: await createSlot({ hoursFromNow: 20 }), format: '5v5' })).body.match;
    await auth(api().post(`/api/v1/matches/${upcoming.id}/join`), other);
    const code = async (user, id) => (await rate(user, id, [{ player_id: other.id, score: 5 }])).body.error.code;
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
      { player_id: a.id, score: 5 }, { player_id: stranger, score: 5 }, { player_id: 'x', score: 5 },
      { player_id: b }, { player_id: b, score: 6 }, { player_id: b, score: 2.5 }, { player_id: b, score: 5, tag: 'nice' },
      { player_id: b, score: 1, tag: 'no_show' }, null,
    ]) {
      expect((await rate(a, match, [bad])).status).toBe(400);
    }
    expect((await rate(a, match, [])).status).toBe(400);
    expect((await ratingsOf(a, match)).given).toEqual([]);
  });

  test('the job completes the match and invites its players once', async () => {
    const [a, b] = [await registerUser(), await registerUser()];
    const match = await playedMatch([a.id, b.id]);
    const old = await playedMatch([a.id, b.id], 30);
    await openRatings();
    await openRatings();
    const notes = (await auth(api().get('/api/v1/notifications'), b)).body.notifications;
    expect(notes.map((n) => [n.type, n.payload.match_id])).toEqual([['ratings_open', match]]);
    const { rows } = await db.query('SELECT status FROM matches WHERE id = ANY($1)', [[match, old]]);
    expect(rows.map((r) => r.status)).toEqual(['completed', 'completed']);
  });

  test('past matches say whether there is someone left to rate', async () => {
    const [a, b] = [await registerUser(), await registerUser()];
    const match = await playedMatch([a.id, b.id]);
    const toRate = async () => (await auth(api().get('/api/v1/me/matches?scope=past'), a)).body.matches.map((m) => m.to_rate);
    expect(await toRate()).toEqual([true]);
    await rate(a, match, [{ player_id: b.id, score: 4 }]);
    expect(await toRate()).toEqual([false]);
  });
});

describe('reveal (FR-2.17, TC-RATE-02)', () => {
  test('ratings stay hidden until everyone has rated everyone', async () => {
    const [a, b] = [await registerUser(), await registerUser()];
    const match = await playedMatch([a.id, b.id]);
    await rate(a, match, [{ player_id: b.id, score: 5, tag: 'good_sportsmanship' }]);
    expect(await ratingsOf(b, match)).toMatchObject({ status: 'open', given: [], received: null });
    expect(await reliability(b)).toEqual({ score: 4, is_new: true, rated_matches: 0, no_shows: 0 });

    const last = await rate(b, match, [{ player_id: a.id, score: 2 }]);
    expect(last.body.ratings).toMatchObject({ status: 'revealed', received: { count: 1, average: 5, tags: { good_sportsmanship: 1 } } });
    expect((await ratingsOf(a, match)).received).toEqual({ count: 1, average: 2, tags: {} });
    // One rater has half the weight: (12 + 0.5 × 5) / 3.5
    expect(await score(b.id)).toBeCloseTo(4.14, 2);
    expect((await rate(a, match, [{ player_id: b.id, score: 1 }])).body.error.code).toBe('RATING_CLOSED');
    const notes = (await auth(api().get('/api/v1/notifications'), a)).body.notifications;
    expect(notes.map((n) => n.type)).toEqual(['ratings_revealed']);
  });

  test('or until the 24 hours are over', async () => {
    const [a, b] = [await registerUser(), await registerUser()];
    const match = await playedMatch([a.id, b.id, ...await quickUsers(3)]);
    await rate(a, match, [{ player_id: b.id, score: 5 }]);
    await revealClosed();
    expect((await ratingsOf(b, match)).status).toBe('open');
    await endedAgo(match, 24);
    expect((await ratingsOf(b, match))).toMatchObject({ status: 'closed', received: null });
    await revealClosed();
    expect((await ratingsOf(b, match))).toMatchObject({ status: 'revealed', received: { count: 1, average: 5 } });
  });
});

describe('no-shows (FR-2.20, TC-RATE-04)', () => {
  test.each([[2, false], [4, false], [5, true]])('%i of 9 others say so: no-show %s', async (claims, expected) => {
    const ids = await quickUsers(9);
    const viewer = await registerUser();
    const match = await playedMatch([viewer.id, ...ids]);
    const raters = [viewer.id, ...ids.slice(1)];
    await insertRatings(match, raters.slice(0, claims), ids[0], null, 'no_show');
    await insertRatings(match, raters.slice(claims), ids[0], 5);
    await endedAgo(match, 24);
    await revealClosed();
    expect((await reliability(viewer, ids[0])).no_shows).toBe(expected ? 1 : 0);
    expect((await ratingsOf(viewer, match)).no_shows).toEqual(expected ? [ids[0]] : []);
    // A no-show replaces the stars of the others
    expect(await score(ids[0])).toBeCloseTo(expected ? 3.25 : 4.25, 2);
    // The player stays in the line-up and in their own past matches
    expect((await api().get(`/api/v1/matches/${match}`)).body.match.player_count).toBe(10);
  });

  test('one player alone can never report a no-show', async () => {
    const a = await registerUser();
    const [b] = await quickUsers(1);
    const match = await playedMatch([a.id, b]);
    await rate(a, match, [{ player_id: b, tag: 'no_show' }]);
    await endedAgo(match, 24);
    await revealClosed();
    expect(await score(b)).toBe(4);
  });
});

describe('reliability score (BR-1.2 to 1.6, TC-RATE-03)', () => {
  /** A player with these match results: 1 to 5 stars from 2 players, or 'no_show'. */
  async function playerWith(results) {
    const [player] = await quickUsers(1);
    for (const r of results) {
      const raters = await quickUsers(2);
      const match = await playedMatch([player, ...raters], 0);
      await insertRatings(match, raters, player, r === 'no_show' ? null : r, r === 'no_show' ? r : null);
      await endedAgo(match, 24);
    }
    await revealClosed();
    return player;
  }

  test.each([
    ['no evidence', [], 4],
    ['one no-show', ['no_show'], 3.25],
    ['three matches with 5 stars', [5, 5, 5], 4.5],
    ['three matches with 2 stars', [2, 2, 2], 3],
    ['five matches with 5 stars, then a no-show', [5, 5, 5, 5, 5, 'no_show'], 4.22],
  ])('worked example: %s', async (_, results, expected) => {
    expect(Math.abs(await score(await playerWith(results)) - expected)).toBeLessThanOrEqual(0.011);
  });

  test('"new" ends after 3 rated matches; no-shows do not count for it', async () => {
    const viewer = await registerUser();
    expect(await reliability(viewer, await playerWith([5, 5, 'no_show']))).toMatchObject({ is_new: true, rated_matches: 2, no_shows: 1 });
    expect(await reliability(viewer, await playerWith([5, 5, 5]))).toEqual({ score: 4.5, is_new: false, rated_matches: 3, no_shows: 0 });
  });

  test('old evidence counts less than new evidence', async () => {
    const [player, r1, r2] = await quickUsers(3);
    for (const [stars, days] of [[1, 400], [5, 2]]) {
      const match = await playedMatch([player, r1, r2]);
      await insertRatings(match, [r1, r2], player, stars);
      await endedAgo(match, days * 24);
      await revealClosed();
    }
    expect(await score(player)).toBeGreaterThan(4); // without ageing: (12 + 2 × 3) / 5 = 3.6
  });

  test('stars from the same player count once in 14 days', async () => {
    const [player, rater] = await quickUsers(2);
    const matches = [];
    for (const daysAgo of [20, 10, 3]) {
      const match = await playedMatch([player, rater]);
      await insertRatings(match, [rater], player, 1);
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
    await rate(a, match, [{ player_id: b.id, score: 5 }]);
    expect((await exported(a)).ratings_given).toMatchObject([{ match_id: match, player_id: b.id, score: 5 }]);
    expect((await exported(b)).ratings_received).toEqual([]);
    await rate(b, match, [{ player_id: a.id, score: 4 }]);
    expect((await exported(b)).ratings_received).toEqual([{ match_id: match, score: 5, feedback_tag: null, is_counted: true }]);
  });

  test('deleting an account removes what others said about it; the others can still finish', async () => {
    const [a, b, gone] = [await registerUser(), await registerUser(), await registerUser()];
    const match = await playedMatch([a.id, b.id, gone.id]);
    await rate(a, match, [{ player_id: b.id, score: 5 }, { player_id: gone.id, score: 1 }]);
    await auth(api().delete('/api/v1/me'), gone).send({ password: PASSWORD });
    expect((await db.query('SELECT 1 FROM ratings WHERE ratee_id = $1', [gone.id])).rowCount).toBe(0);
    expect((await rate(b, match, [{ player_id: gone.id, score: 1 }])).status).toBe(400);
    expect((await rate(b, match, [{ player_id: a.id, score: 5 }])).body.ratings.status).toBe('revealed');
  });
});
