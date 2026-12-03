const app = require('./src/app');
const config = require('./src/config');
const db = require('./src/db');
const { startSlotJob } = require('./src/services/slots');
const { startRatingJob } = require('./src/services/ratings');

db.query('SELECT 1')
  .then(() => console.log(`✅ Connected to PostgreSQL database: ${config.db.database}`))
  .catch((err) => console.error('❌ Database connection failed:', err.message));

startSlotJob();
startRatingJob();

app.listen(config.port, () => {
  console.log(`🚀 SportConnect API running on http://localhost:${config.port}/api/v1`);
});
