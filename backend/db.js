const { Pool } = require('pg');
require('dotenv').config();

const pool = new Pool({
  user: process.env.DB_USER,
  host: process.env.DB_HOST,
  database: process.env.DB_NAME,
  password: process.env.DB_PASSWORD,
  port: process.env.DB_PORT,
});

// Test query to verify connection
pool.connect((err, client, release) => {
  if (err) {
    return console.error('❌ Error acquiring database client:', err.stack);
  }
  console.log('✅ Connected successfully to PostgreSQL database:', process.env.DB_NAME);
  release();
});

module.exports = pool;