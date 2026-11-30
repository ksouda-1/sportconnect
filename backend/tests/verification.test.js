const { api, db, registerUser, auth } = require('./helpers');

afterAll(() => db.pool.end());

const request = (user, edu_email) => auth(api().post('/api/v1/verification'), user).send({ edu_email });
const confirm = (token) => api().get(`/api/v1/verification/confirm?token=${token}`);
let n = 0;
const eduAddress = (domain = 'ogr.altinbas.edu.tr') => { n += 1; return `student${Date.now()}${n}@${domain}`; };

describe('.edu.tr verification (FR-1.9, 1.10)', () => {
  test('a recognized address (including subdomains) gets a link; opening it verifies the account', async () => {
    const user = await registerUser();
    const address = eduAddress();
    const res = await request(user, address);
    expect(res.status).toBe(202);
    expect(res.body).toMatchObject({ sent_to: address, university_name: 'Altınbaş Üniversitesi', expires_in_minutes: 15 });

    // Only the hash is stored
    const stored = await db.query('SELECT token_hash FROM user_verifications WHERE target_edu_email = $1', [address]);
    expect(stored.rows[0].token_hash).not.toBe(res.body.debug_token);

    const page = await confirm(res.body.debug_token);
    expect(page.status).toBe(200);
    expect(page.text).toContain('Email verified');

    const me = (await auth(api().get('/api/v1/me'), user)).body.user;
    expect(me.campus.university_name).toBe('Altınbaş Üniversitesi');
    expect(me.edu_email).toBe(address);
  });

  test('a used link cannot be reused', async () => {
    const user = await registerUser();
    const { debug_token } = (await request(user, eduAddress())).body;
    await confirm(debug_token);
    const again = await confirm(debug_token);
    expect(again.status).toBe(400);
    expect(again.text).toContain('already used');
  });

  test('a link older than 15 minutes is rejected', async () => {
    const user = await registerUser();
    const address = eduAddress();
    const { debug_token } = (await request(user, address)).body;
    await db.query(`UPDATE user_verifications SET expires_at = now() - interval '1 minute' WHERE target_edu_email = $1`, [address]);
    const res = await api().post('/api/v1/verification/confirm').send({ token: debug_token });
    expect(res.status).toBe(400);
    expect(res.body.error.code).toBe('TOKEN_EXPIRED');
  });

  test('non-university and unrecognized addresses are rejected', async () => {
    const user = await registerUser();
    const gmail = await request(user, 'someone@gmail.com');
    expect(gmail.status).toBe(400);
    expect(gmail.body.error.fields.edu_email).toBeDefined();

    const unknown = await request(user, eduAddress('unknown-uni.edu.tr'));
    expect(unknown.status).toBe(422);
    expect(unknown.body.error.code).toBe('UNIVERSITY_NOT_RECOGNIZED');
  });

  test('an address already linked to another account is rejected', async () => {
    const first = await registerUser();
    const address = eduAddress();
    await confirm((await request(first, address)).body.debug_token);

    const second = await registerUser();
    const res = await request(second, address);
    expect(res.status).toBe(409);
    expect(res.body.error.code).toBe('EDU_EMAIL_TAKEN');
  });

  test('at most 3 requests per hour', async () => {
    const user = await registerUser();
    for (let i = 0; i < 3; i += 1) expect((await request(user, eduAddress())).status).toBe(202);
    const res = await request(user, eduAddress());
    expect(res.status).toBe(429);
  });

  test('an invalid token is rejected', async () => {
    const res = await confirm('not-a-real-token');
    expect(res.status).toBe(400);
    expect(res.text).toContain('not valid');
  });
});
