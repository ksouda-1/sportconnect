const { api, db, PASSWORD, registerUser, verifyStudent, createSlot, createMatch, auth } = require('./helpers');

afterAll(() => db.pool.end());

describe('profiles (FR-1.12, 1.13)', () => {
  test('edit own profile', async () => {
    const user = await registerUser();
    const res = await auth(api().patch('/api/v1/me'), user)
      .send({ full_name: 'Can Öztürk', district: 'Şişli', position: 'defender', skill_level: 'advanced' });
    expect(res.status).toBe(200);
    expect(res.body.user).toMatchObject({ full_name: 'Can Öztürk', district: 'Şişli', position: 'defender', skill_level: 'advanced' });

    const cleared = await auth(api().patch('/api/v1/me'), user).send({ position: null });
    expect(cleared.body.user.position).toBeNull();
  });

  test('rejects invalid profile values', async () => {
    const user = await registerUser();
    const res = await auth(api().patch('/api/v1/me'), user).send({ full_name: '', position: 'striker', skill_level: 'pro' });
    expect(res.status).toBe(400);
    expect(Object.keys(res.body.error.fields).sort()).toEqual(['full_name', 'position', 'skill_level']);
  });

  test("another player's profile shows the campus tag but no email addresses", async () => {
    const viewer = await registerUser();
    const other = await registerUser();
    await verifyStudent(other.id);
    const res = await auth(api().get(`/api/v1/users/${other.id}`), viewer);
    expect(res.status).toBe(200);
    expect(res.body.user.campus).toEqual({ university_id: expect.any(String), university_name: 'Altınbaş Üniversitesi' });
    expect(res.body.user.email).toBeUndefined();
    expect(res.body.user.edu_email).toBeUndefined();
  });

  test('unknown user id returns 404', async () => {
    const viewer = await registerUser();
    expect((await auth(api().get('/api/v1/users/not-a-uuid'), viewer)).status).toBe(404);
    expect((await auth(api().get('/api/v1/users/00000000-0000-0000-0000-000000000000'), viewer)).status).toBe(404);
  });
});

describe('KVKK data export and deletion (FR-1.14, 1.15)', () => {
  test('export returns personal data and matches as a JSON download', async () => {
    const user = await registerUser();
    const slotId = await createSlot();
    await createMatch(user.token, { slot_id: slotId, format: '5v5' });

    const res = await auth(api().get('/api/v1/me/export'), user);
    expect(res.status).toBe(200);
    expect(res.headers['content-disposition']).toMatch(/^attachment; filename="?sportconnect-my-data\.json"?$/);
    expect(res.body.profile).toMatchObject({ id: user.id, email: user.email });
    expect(res.body.profile.password_hash).toBeUndefined();
    expect(res.body.matches).toHaveLength(1);
    expect(res.body.matches[0].was_host).toBe(true);
  });

  test('deletion requires the password', async () => {
    const user = await registerUser();
    const res = await auth(api().delete('/api/v1/me'), user).send({ password: 'Wrong123!' });
    expect(res.status).toBe(401);
  });

  test('deletion anonymizes the account, cancels hosted matches and leaves joined ones', async () => {
    const user = await registerUser();
    const other = await registerUser();

    const hostedSlot = await createSlot({ hoursFromNow: 200 });
    const hosted = (await createMatch(user.token, { slot_id: hostedSlot, format: '5v5' })).body.match;
    await auth(api().post(`/api/v1/matches/${hosted.id}/join`), other);

    const joinedSlot = await createSlot({ hoursFromNow: 210 });
    const joined = (await createMatch(other.token, { slot_id: joinedSlot, format: '5v5' })).body.match;
    await auth(api().post(`/api/v1/matches/${joined.id}/join`), user);

    const res = await auth(api().delete('/api/v1/me'), user).send({ password: PASSWORD });
    expect(res.status).toBe(204);

    const row = (await db.query('SELECT email, full_name, status, deleted_at FROM users WHERE id = $1', [user.id])).rows[0];
    expect(row.email).toMatch(/^deleted\+.*@deleted\.invalid$/);
    expect(row.full_name).toBe('Deleted player');
    expect(row.status).toBe('deleted');

    expect((await api().get(`/api/v1/matches/${hosted.id}`)).body.match.status).toBe('cancelled');
    const joinedNow = (await api().get(`/api/v1/matches/${joined.id}`)).body.match;
    expect(joinedNow.player_count).toBe(1);

    const notes = (await auth(api().get('/api/v1/notifications'), other)).body.notifications;
    expect(notes.map((n) => n.type)).toEqual(expect.arrayContaining(['match_cancelled', 'player_left', 'player_joined']));
    // The name is also gone from notifications sent before the deletion
    for (const n of notes.filter((x) => x.payload.player_id === user.id)) {
      expect(n.payload.player_name).toBe('Deleted player');
    }

    // The old token and the old login no longer work
    expect((await auth(api().get('/api/v1/me'), user)).status).toBe(401);
    const login = await api().post('/api/v1/auth/login').send({ email: user.email, password: PASSWORD });
    expect(login.status).toBe(401);
  });
});
