require('dotenv').config({ quiet: true });

const env = process.env;

module.exports = {
  port: Number(env.PORT) || 5000,
  publicApiUrl: env.PUBLIC_API_URL || `http://localhost:${Number(env.PORT) || 5000}`,
  jwtSecret: env.JWT_SECRET,
  jwtExpiresIn: '7d',
  bcryptRounds: 12,
  timeZone: 'Europe/Istanbul',
  slotDaysAhead: 14,
  db: {
    host: env.DB_HOST,
    port: Number(env.DB_PORT) || 5432,
    database: env.DB_NAME,
    user: env.DB_USER,
    password: env.DB_PASSWORD,
  },
  smtp: {
    host: env.SMTP_HOST,
    port: Number(env.SMTP_PORT) || 587,
    user: env.SMTP_USER,
    pass: env.SMTP_PASS,
    from: env.MAIL_FROM || env.SMTP_USER,
  },
};

if (!module.exports.jwtSecret) {
  throw new Error('JWT_SECRET is not set. Copy .env.example to .env and fill it in.');
}
