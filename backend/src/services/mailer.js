const nodemailer = require('nodemailer');
const config = require('../config');

let transport = null;
if (config.smtp.host && config.smtp.user) {
  transport = nodemailer.createTransport({
    host: config.smtp.host,
    port: config.smtp.port,
    secure: config.smtp.port === 465,
    auth: { user: config.smtp.user, pass: config.smtp.pass },
  });
}

/** Sends through SMTP when configured; otherwise prints the email to the console (development). */
async function sendMail({ to, subject, text }) {
  if (!transport) {
    if (process.env.NODE_ENV !== 'test') {
      console.log(`\n📧 [email not sent: SMTP not configured]\nTo: ${to}\nSubject: ${subject}\n${text}\n`);
    }
    return { delivered: false };
  }
  await transport.sendMail({ from: config.smtp.from, to, subject, text });
  return { delivered: true };
}

module.exports = { sendMail };
