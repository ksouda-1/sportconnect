/**
 * Adds what is new in the schema to an existing database. Keeps all data.
 *
 *   npm run db:update
 */
const fs = require('fs');
const path = require('path');
const db = require('../src/db');

// In the order they were added. Each file is safe to run again.
const FILES = ['update-ratings.sql', 'update-chat.sql', 'update-password-reset.sql'];

db.withTransaction(async (client) => {
  for (const file of FILES) {
    await client.query(fs.readFileSync(path.join(__dirname, '..', 'db', file), 'utf8'));
  }
})
  .then(() => console.log('✅ Database is up to date'))
  .catch((err) => {
    console.error('❌ Nothing was changed:', err.message);
    process.exitCode = 1;
  })
  .finally(() => db.pool.end());
