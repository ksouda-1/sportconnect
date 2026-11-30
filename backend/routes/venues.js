const express = require('express');
const router = express.Router();
const db = require('../db');

// GET /api/venues - Fetch all football pitches
router.get('/', async (req, res) => {
  try {
    const result = await db.query('SELECT * FROM venues ORDER BY created_at DESC');
    
    res.status(200).json({
      success: true,
      count: result.rows.length,
      data: result.rows
    });
  } catch (err) {
    console.error('❌ Error fetching venues:', err);
    res.status(500).json({
      success: false,
      message: 'Server error fetching venues'
    });
  }
});

module.exports = router;