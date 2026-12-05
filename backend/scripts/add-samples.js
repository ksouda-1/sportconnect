/**
 * Adds sample players and upcoming matches, so the site looks alive in a demo. Deletes and changes nothing else.
 * Run it again when the matches are over: the players are reused and new matches are added on free hours.
 *
 *   npm run db:samples
 *
 * The players log in as sample1@example.com, sample2@example.com... with Demo1234!  (local development only).
 */
const db = require('../src/db');
const { addSamples } = require('../src/services/samples');

if (require('../src/config').db.connectionString) {
  console.error('❌ This script is for a local database. The public beta adds its own sample matches (SAMPLE_MATCHES=true).');
  process.exit(1);
}

addSamples({ password: 'Demo1234!' })
  .then((n) => console.log(`✅ ${n} sample matches added`))
  .catch((err) => {
    console.error('❌ Nothing was added:', err.message);
    process.exitCode = 1;
  })
  .finally(() => db.pool.end());
