// Rebuilds the test database once before the whole test run (no demo data).
module.exports = async () => {
  require('./env');
  const { resetDatabase } = require('../scripts/reset-db');
  await resetDatabase({ demo: false, quiet: true });
  await require('../src/db').pool.end();
};
