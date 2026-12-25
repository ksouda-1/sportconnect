const jwt = require('jsonwebtoken');
const config = require('../src/config');
const { api, db, PASSWORD, registerUser, auth } = require('./helpers');

afterAll(() => db.pool.end());

const NEW_PASSWORD = 'NewPass99!';
const forgot = (email) => api().post('/api/v1/auth/forgot-password').send({ email });
const reset = (token, password = NEW_PASSWORD) => api().post('/api/v1/auth/reset-password').send({ token, password });
const login = (email, password) => api().post('/api/v1/auth/login').send({ email, password });

describe('forgot my password', () => {
  test('a link resets the password, logs the user in, and the old password stops working', async () => {
    const user = await registerUser();
    const asked = await forgot(user.email.toUpperCase()); // email case does not matter
    expect(asked.status).toBe(202);
    expect(asked.body).toMatchObject({ sent: true, expires_in_minutes: 30 });

    // Only the hash is stored
    const stored = await db.query('SELECT token_hash FROM password_resets WHERE user_id = $1', [user.id]);
    expect(stored.rows[0].token_hash).not.toBe(asked.body.debug_token);

    const done = await reset(asked.body.debug_token);
    expect(done.status).toBe(200);
    expect(done.body.token).toEqual(expect.any(String));
    expect(done.body.user.id).toBe(user.id);
    expect((await api().get('/api/v1/me').set('Authorization', `Bearer ${done.body.token}`)).status).toBe(200);

    expect((await login(user.email, PASSWORD)).status).toBe(401);
    expect((await login(user.email, NEW_PASSWORD)).status).toBe(200);
  });

  test('unknown addresses get the same answer and no link', async () => {
    const res = await forgot(`nobody${Date.now()}@example.com`);
    expect(res.status).toBe(202);
    expect(res.body).toEqual({ sent: true, expires_in_minutes: 30 });
  });

  test('suspended and deleted accounts get no link', async () => {
    const suspended = await registerUser();
    await db.query("UPDATE users SET status = 'suspended' WHERE id = $1", [suspended.id]);
    expect((await forgot(suspended.email)).body.debug_token).toBeUndefined();

    const deleted = await registerUser();
    await auth(api().delete('/api/v1/me'), deleted).send({ password: PASSWORD }).expect(204);
    expect((await forgot(deleted.email)).body.debug_token).toBeUndefined();
  });

  test('an invalid email address is a validation error', async () => {
    const res = await forgot('not-an-email');
    expect(res.status).toBe(400);
    expect(res.body.error.fields.email).toBeDefined();
  });

  test('at most 3 links an hour, and the 4th request looks the same from outside', async () => {
    const user = await registerUser();
    for (let i = 0; i < 3; i += 1) expect((await forgot(user.email)).body.debug_token).toEqual(expect.any(String));
    const fourth = await forgot(user.email);
    expect(fourth.status).toBe(202);
    expect(fourth.body).toEqual({ sent: true, expires_in_minutes: 30 });
    const count = await db.query('SELECT count(*)::int AS n FROM password_resets WHERE user_id = $1', [user.id]);
    expect(count.rows[0].n).toBe(3);
  });

  test('a link works once, and using it closes the other open links', async () => {
    const user = await registerUser();
    const first = (await forgot(user.email)).body.debug_token;
    const second = (await forgot(user.email)).body.debug_token;

    expect((await reset(second)).status).toBe(200);
    const again = await reset(second, 'Another1!');
    expect(again.status).toBe(400);
    expect(again.body.error.code).toBe('RESET_LINK_USED');
    expect((await reset(first, 'Another1!')).body.error.code).toBe('RESET_LINK_USED');
    expect((await login(user.email, NEW_PASSWORD)).status).toBe(200);
  });

  test('expired and made-up links are refused', async () => {
    const user = await registerUser();
    const token = (await forgot(user.email)).body.debug_token;
    await db.query("UPDATE password_resets SET expires_at = now() - interval '1 second' WHERE user_id = $1", [user.id]);
    expect((await reset(token)).body.error.code).toBe('RESET_LINK_EXPIRED');

    expect((await reset('0'.repeat(64))).body.error.code).toBe('RESET_LINK_INVALID');
    expect((await reset(undefined)).body.error.code).toBe('RESET_LINK_INVALID');
    expect((await login(user.email, PASSWORD)).status).toBe(200); // nothing changed
  });

  test('the new password must follow the same rules as at sign-up, and a weak one keeps the link usable', async () => {
    const user = await registerUser();
    const token = (await forgot(user.email)).body.debug_token;
    const weak = await reset(token, 'short1!');
    expect(weak.status).toBe(400);
    expect(weak.body.error.fields.password).toBeDefined();
    expect((await reset(token)).status).toBe(200);
  });

  test('a new password logs out devices that logged in before it', async () => {
    const user = await registerUser();
    // A login from a minute ago (tokens count whole seconds, so the test must not depend on timing)
    const oldToken = jwt.sign({ id: user.id, role: 'user', iat: Math.floor(Date.now() / 1000) - 60 }, config.jwtSecret);
    expect((await api().get('/api/v1/me').set('Authorization', `Bearer ${oldToken}`)).status).toBe(200);

    await reset((await forgot(user.email)).body.debug_token);
    const after = await api().get('/api/v1/me').set('Authorization', `Bearer ${oldToken}`);
    expect(after.status).toBe(401);
    expect(after.body.error.code).toBe('INVALID_TOKEN');
  });

  test('a reset also lifts a login lock', async () => {
    const user = await registerUser();
    for (let i = 0; i < 5; i += 1) await login(user.email, 'Wrong123!');
    expect((await login(user.email, PASSWORD)).status).toBe(423);

    await reset((await forgot(user.email)).body.debug_token);
    expect((await login(user.email, NEW_PASSWORD)).status).toBe(200);
  });

  test('reset requests are in the data export and go when the account is deleted', async () => {
    const user = await registerUser();
    await forgot(user.email);
    const exported = (await auth(api().get('/api/v1/me/export'), user)).body;
    expect(exported.password_reset_requests).toHaveLength(1);
    expect(exported.password_reset_requests[0].token_hash).toBeUndefined();

    await auth(api().delete('/api/v1/me'), user).send({ password: PASSWORD }).expect(204);
    const left = await db.query('SELECT 1 FROM password_resets WHERE user_id = $1', [user.id]);
    expect(left.rowCount).toBe(0);
  });
});
