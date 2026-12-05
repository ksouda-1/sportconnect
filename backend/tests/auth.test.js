const jwt = require('jsonwebtoken');
const { api, db, PASSWORD, registerUser } = require('./helpers');

afterAll(() => db.pool.end());

const register = (body) => api().post('/api/v1/auth/register').send({
  email: `new${Date.now()}${Math.random()}@example.com`, password: PASSWORD, full_name: 'New Player', privacy_accepted: true, ...body,
});

describe('registration (FR-1.1 to 1.5)', () => {
  test('valid data creates an active account and returns a token', async () => {
    const res = await register({ district: 'Kadıköy' });
    expect(res.status).toBe(201);
    expect(res.body.token).toEqual(expect.any(String));
    expect(res.body.user).toMatchObject({ full_name: 'New Player', district: 'Kadıköy', campus: null, role: 'user' });
    expect(res.body.user.password_hash).toBeUndefined();
  });

  test.each([
    ['Ab1!xyz', 'too short'],
    ['Abcdefg!', 'no digit'],
    ['Abcdefg1', 'no special character'],
  ])('rejects weak password %s (%s) and creates nothing', async (password) => {
    const email = `weak${Date.now()}@example.com`;
    const res = await register({ email, password });
    expect(res.status).toBe(400);
    expect(res.body.error.code).toBe('VALIDATION_ERROR');
    expect(res.body.error.fields.password).toBeDefined();
    const rows = await db.query('SELECT 1 FROM users WHERE email = $1', [email]);
    expect(rows.rowCount).toBe(0);
  });

  test('requires KVKK privacy acceptance and stores the time', async () => {
    const declined = await register({ privacy_accepted: false });
    expect(declined.status).toBe(400);
    expect(declined.body.error.fields.privacy_accepted).toBeDefined();

    const accepted = await register({});
    expect(accepted.status).toBe(201);
    expect(new Date(accepted.body.user.privacy_accepted_at).getTime()).toBeGreaterThan(Date.now() - 60e3);
  });

  test('hashes passwords with bcrypt cost 12', async () => {
    const user = await registerUser();
    const { rows } = await db.query('SELECT password_hash, status, reliability_score FROM users WHERE id = $1', [user.id]);
    expect(rows[0].password_hash).toMatch(/^\$2[aby]\$12\$/);
    expect(rows[0].status).toBe('active');
    expect(Number(rows[0].reliability_score)).toBe(4);
  });

  test('rejects an email that is already registered (case-insensitive)', async () => {
    const user = await registerUser();
    const res = await register({ email: user.email.toUpperCase() });
    expect(res.status).toBe(409);
    expect(res.body.error.code).toBe('EMAIL_TAKEN');
  });
});

describe('login (FR-1.6, 1.7)', () => {
  test('valid credentials return a token carrying the role', async () => {
    const user = await registerUser();
    const res = await api().post('/api/v1/auth/login').send({ email: user.email, password: PASSWORD });
    expect(res.status).toBe(200);
    const payload = jwt.decode(res.body.token);
    expect(payload).toMatchObject({ id: user.id, role: 'user' });
  });

  test('wrong password is rejected with 401', async () => {
    const user = await registerUser();
    const res = await api().post('/api/v1/auth/login').send({ email: user.email, password: 'Wrong123!' });
    expect(res.status).toBe(401);
    expect(res.body.error.code).toBe('INVALID_CREDENTIALS');
  });

  test('five failed attempts lock the account for 15 minutes, even for the right password', async () => {
    const user = await registerUser();
    for (let i = 0; i < 5; i += 1) {
      const res = await api().post('/api/v1/auth/login').send({ email: user.email, password: 'Wrong123!' });
      expect(res.status).toBe(401);
    }
    const locked = await api().post('/api/v1/auth/login').send({ email: user.email, password: PASSWORD });
    expect(locked.status).toBe(423);
    expect(locked.body.error.code).toBe('ACCOUNT_LOCKED');
    const minutes = (new Date(locked.body.error.locked_until) - Date.now()) / 60e3;
    expect(minutes).toBeGreaterThan(14);
    expect(minutes).toBeLessThanOrEqual(15.01); // the database and Node clocks can differ by a few ms

    // After the lock expires, the right password works again
    await db.query(`UPDATE users SET locked_until = now() - interval '1 second' WHERE id = $1`, [user.id]);
    const ok = await api().post('/api/v1/auth/login').send({ email: user.email, password: PASSWORD });
    expect(ok.status).toBe(200);
  });

  test('a successful login resets the failure counter', async () => {
    const user = await registerUser();
    for (let i = 0; i < 4; i += 1) {
      await api().post('/api/v1/auth/login').send({ email: user.email, password: 'Wrong123!' });
    }
    expect((await api().post('/api/v1/auth/login').send({ email: user.email, password: PASSWORD })).status).toBe(200);
    await api().post('/api/v1/auth/login').send({ email: user.email, password: 'Wrong123!' });
    expect((await api().post('/api/v1/auth/login').send({ email: user.email, password: PASSWORD })).status).toBe(200);
  });
});

describe('protected routes (NFR-3.4)', () => {
  test('reject requests without a valid token', async () => {
    expect((await api().get('/api/v1/me')).status).toBe(401);
    const bad = await api().get('/api/v1/me').set('Authorization', 'Bearer not-a-token');
    expect(bad.status).toBe(401);
    expect(bad.body.error.code).toBe('INVALID_TOKEN');
  });

  test('suspended accounts lose access immediately', async () => {
    const user = await registerUser();
    await db.query(`UPDATE users SET status = 'suspended' WHERE id = $1`, [user.id]);
    const res = await api().get('/api/v1/me').set('Authorization', `Bearer ${user.token}`);
    expect(res.status).toBe(403);
    expect(res.body.error.code).toBe('ACCOUNT_SUSPENDED');
  });
});
