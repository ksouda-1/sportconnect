const nodemailer = require('nodemailer');
const config = require('../config');

/*
 * Three ways to send, in this order:
 * 1. Brevo's web API, when BREVO_API_KEY is set. Render's free plan blocks the ports that mail servers
 *    use (SMTP), so the live site sends over HTTPS instead.
 * 2. SMTP (for example Gmail), when SMTP_HOST and SMTP_USER are set. Works on a home computer.
 * 3. Neither: the email is printed in the console (development).
 */
const BREVO_URL = 'https://api.brevo.com/v3/smtp/email';
const TIMEOUT_MS = 10_000;

let transport = null;
if (!config.brevoApiKey && config.smtp.host && config.smtp.user) {
  transport = nodemailer.createTransport({
    host: config.smtp.host,
    port: config.smtp.port,
    secure: config.smtp.port === 465,
    auth: { user: config.smtp.user, pass: config.smtp.pass },
    connectionTimeout: TIMEOUT_MS,
  });
}

/** "SportConnect Istanbul <a@b.com>" → { name, email }; a bare address gets the app's name. */
function parseSender(from) {
  const match = /^\s*"?([^"<]*?)"?\s*<([^>]+)>\s*$/.exec(from || '');
  if (match) return { name: match[1].trim() || 'SportConnect Istanbul', email: match[2].trim() };
  return { name: 'SportConnect Istanbul', email: (from || '').trim() };
}

async function sendWithBrevo({ to, subject, text }) {
  const sender = parseSender(config.smtp.from);
  if (!sender.email) throw new Error('Set MAIL_FROM (or SMTP_USER) to the sender address confirmed in Brevo.');
  const res = await fetch(BREVO_URL, {
    method: 'POST',
    headers: { 'api-key': config.brevoApiKey, 'content-type': 'application/json', accept: 'application/json' },
    body: JSON.stringify({ sender, to: [{ email: to }], subject, textContent: text }),
    signal: AbortSignal.timeout(TIMEOUT_MS),
  });
  if (!res.ok) {
    // Brevo answers { code, message }; never include the key in the error
    let detail = '';
    try { detail = (await res.json()).message || ''; } catch { /* not JSON */ }
    throw new Error(`Brevo answered ${res.status}${detail ? `: ${detail}` : ''}`);
  }
}

/** Sends through Brevo or SMTP when configured; otherwise prints the email to the console (development). */
async function sendMail({ to, subject, text }) {
  if (config.brevoApiKey) {
    await sendWithBrevo({ to, subject, text });
    return { delivered: true };
  }
  if (!transport) {
    if (process.env.NODE_ENV !== 'test') {
      console.log(`\n📧 [email not sent: no BREVO_API_KEY or SMTP settings]\nTo: ${to}\nSubject: ${subject}\n${text}\n`);
    }
    return { delivered: false };
  }
  await transport.sendMail({ from: config.smtp.from, to, subject, text });
  return { delivered: true };
}

module.exports = { sendMail, parseSender };
