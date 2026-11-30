const express = require('express');
const cors = require('cors');
require('dotenv').config();
const db = require('./db');

// Route Imports
const venueRoutes = require('./routes/venues');
const authRoutes = require('./routes/auth'); // <-- 1. Import Auth Routes

const app = express();
const PORT = process.env.PORT || 5000;

// Middleware
app.use(cors());
app.use(express.json());

// API Routes
app.use('/api/venues', venueRoutes);
app.use('/api/auth', authRoutes); // <-- 2. Mount Auth Routes

// Health Check Endpoint
app.get('/health', async (req, res) => {
  try {
    const dbResult = await db.query('SELECT NOW()');
    res.status(200).json({
      status: 'OK',
      message: 'SportConnect Istanbul API and Database are running successfully!',
      db_time: dbResult.rows[0].now,
      timestamp: new Date().toISOString()
    });
  } catch (err) {
    res.status(500).json({
      status: 'ERROR',
      message: 'Database connection failed',
      error: err.message
    });
  }
});

// Start Server
app.listen(PORT, () => {
  console.log(`🚀 Server running on http://localhost:${PORT}`);
});