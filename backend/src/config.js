require('dotenv').config({ quiet: true });

const env = process.env;

module.exports = {
  port: Number(env.PORT) || 5000,
  publicApiUrl: env.PUBLIC_API_URL || `http://localhost:${Number(env.PORT) || 5000}`,
  // Where the web app runs; links in emails ("reset your password") open it
  publicAppUrl: (env.PUBLIC_APP_URL || 'http://localhost:8080').replace(/\/+$/, ''),
  jwtSecret: env.JWT_SECRET,
  jwtExpiresIn: '7d',
  bcryptRounds: 12,
  timeZone: 'Europe/Istanbul',
  slotDaysAhead: 14,
  // A hosted database (Neon, Render...) gives one address: DATABASE_URL. Tests always use the local test database.
  db: env.DATABASE_URL && env.NODE_ENV !== 'test'
    ? { connectionString: env.DATABASE_URL, ssl: { rejectUnauthorized: true } }
    : {
      host: env.DB_HOST,
      port: Number(env.DB_PORT) || 5432,
      database: env.DB_NAME,
      user: env.DB_USER,
      password: env.DB_PASSWORD,
    },
  // Public beta: keep a few sample matches on the site (see src/services/samples.js)
  sampleMatches: env.SAMPLE_MATCHES === 'true',
  // Brevo's email API; the live site uses it because Render's free plan blocks SMTP
  brevoApiKey: env.BREVO_API_KEY,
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
