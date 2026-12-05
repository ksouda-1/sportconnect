const { api, db } = require('./helpers');
const { setUpEmptyDatabase } = require('../src/services/setup');
const { addSamples, SAMPLE_EMAILS } = require('../src/services/samples');

afterAll(() => db.pool.end());

describe('public beta setup', () => {
  test('first-start setup leaves an existing database alone', async () => {
    const before = (await db.query('SELECT count(*)::int AS n FROM venues')).rows[0].n;
    await expect(setUpEmptyDatabase()).resolves.toBe(false);
    expect((await db.query('SELECT count(*)::int AS n FROM venues')).rows[0].n).toBe(before);
  });

  describe('sample matches', () => {
    afterAll(async () => {
      // Leave the shared test database as it was
      const slots = await db.query(
        `DELETE FROM matches WHERE host_id IN (SELECT id FROM users WHERE email = ANY($1)) RETURNING venue_slot_id`,
        [SAMPLE_EMAILS]
      );
      await db.query(`UPDATE venue_time_slots SET status = 'open' WHERE id = ANY($1)`, [slots.rows.map((r) => r.venue_slot_id)]);
      await db.query('DELETE FROM users WHERE email = ANY($1)', [SAMPLE_EMAILS]);
    });

    test('are added, and nobody can log in as a sample player in the beta', async () => {
      expect(await addSamples()).toBeGreaterThan(0);
      const login = await api().post('/api/v1/auth/login').send({ email: SAMPLE_EMAILS[0], password: 'Demo1234!' });
      expect(login.status).toBe(401);
    });

    test('running again adds nothing at the same hours and changes no one', async () => {
      const users = (await db.query('SELECT count(*)::int AS n FROM users')).rows[0].n;
      expect(await addSamples()).toBe(0);
      expect((await db.query('SELECT count(*)::int AS n FROM users')).rows[0].n).toBe(users);
    });
  });
});
