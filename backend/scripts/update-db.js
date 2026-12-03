/**
 * Adds what is new in the schema to an existing database. Keeps all data.
 *
 *   npm run db:update
 */
const fs = require('fs');
const path = require('path');
const db = require('../src/db');

const sql = fs.readFileSync(path.join(__dirname, '..', 'db', 'update-ratings.sql'), 'utf8');

db.withTransaction((client) => client.query(sql))
  .then(() => console.log('✅ Database is up to date'))
  .catch((err) => {
    console.error('❌ Nothing was changed:', err.message);
    process.exitCode = 1;
  })
  .finally(() => db.pool.end());
