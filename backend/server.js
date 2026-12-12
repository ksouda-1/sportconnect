const app = require('./src/app');
const config = require('./src/config');
const { setUpEmptyDatabase } = require('./src/services/setup');
const { startSlotJob } = require('./src/services/slots');
const { startRatingJob } = require('./src/services/ratings');
const { startSampleJob } = require('./src/services/samples');
const { startChatCleanupJob } = require('./src/services/chat');

async function start() {
  try {
    if (await setUpEmptyDatabase()) console.log('🆕 Empty database: tables and venues created');
    console.log('✅ Connected to PostgreSQL');
  } catch (err) {
    console.error('❌ Database connection failed:', err.message);
  }

  startSlotJob();
  startRatingJob();
  startChatCleanupJob();
  if (config.sampleMatches) startSampleJob();

  app.listen(config.port, () => {
    console.log(`🚀 SportConnect API running on ${config.publicApiUrl}/api/v1`);
  });
}

start();
