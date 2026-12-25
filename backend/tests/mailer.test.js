// The mailer on its own: Brevo is never really called; fetch is replaced in each test.
const loadMailer = (env) => {
  let mailer;
  const saved = { ...process.env };
  Object.assign(process.env, env);
  jest.isolateModules(() => { mailer = require('../src/services/mailer'); });
  process.env = saved;
  return mailer;
};

afterEach(() => jest.restoreAllMocks());

const email = { to: 'player@example.com', subject: 'Hello', text: 'Line one\nLine two' };

describe('sending email', () => {
  test('with a Brevo key, it calls Brevo with the sender from MAIL_FROM and never SMTP', async () => {
    const fetch = jest.spyOn(global, 'fetch').mockResolvedValue(new Response('{"messageId":"x"}', { status: 201 }));
    const { sendMail } = loadMailer({
      BREVO_API_KEY: 'test-key', MAIL_FROM: 'SportConnect Istanbul <team@example.com>', SMTP_HOST: 'smtp.example.com', SMTP_USER: 'u',
    });

    await expect(sendMail(email)).resolves.toEqual({ delivered: true });
    expect(fetch).toHaveBeenCalledTimes(1);
    const [url, options] = fetch.mock.calls[0];
    expect(url).toBe('https://api.brevo.com/v3/smtp/email');
    expect(options.headers['api-key']).toBe('test-key');
    expect(JSON.parse(options.body)).toEqual({
      sender: { name: 'SportConnect Istanbul', email: 'team@example.com' },
      to: [{ email: 'player@example.com' }],
      subject: 'Hello',
      textContent: 'Line one\nLine two',
    });
  });

  test('without MAIL_FROM the SMTP user is the sender', async () => {
    const fetch = jest.spyOn(global, 'fetch').mockResolvedValue(new Response('{}', { status: 201 }));
    const { sendMail } = loadMailer({ BREVO_API_KEY: 'k', MAIL_FROM: '', SMTP_HOST: '', SMTP_USER: 'me@example.com' });
    await sendMail(email);
    expect(JSON.parse(fetch.mock.calls[0][1].body).sender).toEqual({ name: 'SportConnect Istanbul', email: 'me@example.com' });
  });

  test('a Brevo refusal becomes an error with its reason, without the key', async () => {
    jest.spyOn(global, 'fetch').mockResolvedValue(
      new Response('{"code":"unauthorized","message":"Key not found"}', { status: 401 })
    );
    const { sendMail } = loadMailer({ BREVO_API_KEY: 'secret-key', MAIL_FROM: 'a@example.com' });
    const error = await sendMail(email).catch((e) => e);
    expect(error.message).toBe('Brevo answered 401: Key not found');
    expect(error.message).not.toContain('secret-key');
  });

  test('with nothing set, nothing is sent', async () => {
    const fetch = jest.spyOn(global, 'fetch');
    const { sendMail } = loadMailer({ BREVO_API_KEY: '', SMTP_HOST: '' });
    await expect(sendMail(email)).resolves.toEqual({ delivered: false });
    expect(fetch).not.toHaveBeenCalled();
  });

  test.each([
    ['SportConnect Istanbul <team@example.com>', { name: 'SportConnect Istanbul', email: 'team@example.com' }],
    ['"SportConnect" <team@example.com>', { name: 'SportConnect', email: 'team@example.com' }],
    ['team@example.com', { name: 'SportConnect Istanbul', email: 'team@example.com' }],
  ])('reads the sender %s', (from, expected) => {
    expect(loadMailer({}).parseSender(from)).toEqual(expected);
  });
});
