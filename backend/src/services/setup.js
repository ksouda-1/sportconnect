const fs = require('fs');
const path = require('path');
const db = require('../db');

const sql = (file) => fs.readFileSync(path.join(__dirname, '..', '..', 'db', file), 'utf8');

/**
 * Builds the tables and venues on a brand-new, empty database (for example a fresh hosted one).
 * Does nothing when the tables already exist, so it never touches real data.
 * Returns true when it built them.
 */
async function setUpEmptyDatabase() {
  const { rows } = await db.query(`SELECT to_regclass('public.users') IS NOT NULL AS ready`);
  if (rows[0].ready) return false;
  await db.withTransaction(async (client) => {
    await client.query("SET LOCAL client_min_messages = 'warning'");
    await client.query(sql('schema.sql'));
    await client.query(sql('seed.sql'));
  });
  return true;
}

module.exports = { setUpEmptyDatabase };
