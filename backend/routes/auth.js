const express = require('express');
const router = express.Router();
const bcrypt = require('bcryptjs');
const jwt = require('jsonwebtoken');
const db = require('../db');

// POST /api/auth/register - Register a new user
router.post('/register', async (req, res) => {
  const { email, password, full_name, edu_email, university_name } = req.body;

  if (!email || !password || !full_name) {
    return res.status(400).json({ success: false, message: 'Email, password, and full name are required.' });
  }

  try {
    // Check if user already exists
    const existingUser = await db.query('SELECT id FROM users WHERE email = $1', [email]);
    if (existingUser.rows.length > 0) {
      return res.status(400).json({ success: false, message: 'Email is already registered.' });
    }

    // Hash password
    const saltRounds = 10;
    const password_hash = await bcrypt.hash(password, saltRounds);

    // Insert new user into database
    const newUser = await db.query(
      `INSERT INTO users (email, password_hash, full_name, edu_email, university_name)
       VALUES ($1, $2, $3, $4, $5)
       RETURNING id, email, full_name, role, is_edu_verified, university_name, reliability_score, created_at`,
      [email, password_hash, full_name, edu_email || null, university_name || null]
    );

    const user = newUser.rows[0];

    // Generate JWT Token
    const token = jwt.sign(
      { id: user.id, email: user.email, role: user.role },
      process.env.JWT_SECRET,
      { expiresIn: '7d' }
    );

    res.status(201).json({
      success: true,
      message: 'User registered successfully!',
      token,
      user
    });
  } catch (err) {
    console.error('❌ Error registering user:', err);
    res.status(500).json({ success: false, message: 'Server error during registration.' });
  }
});

// POST /api/auth/login - User Login
router.post('/login', async (req, res) => {
  const { email, password } = req.body;

  if (!email || !password) {
    return res.status(400).json({ success: false, message: 'Email and password are required.' });
  }

  try {
    // Check if user exists
    const result = await db.query('SELECT * FROM users WHERE email = $1', [email]);
    if (result.rows.length === 0) {
      return res.status(400).json({ success: false, message: 'Invalid email or password.' });
    }

    const user = result.rows[0];

    // Verify password match
    const isMatch = await bcrypt.compare(password, user.password_hash);
    if (!isMatch) {
      return res.status(400).json({ success: false, message: 'Invalid email or password.' });
    }

    // Generate JWT Token
    const token = jwt.sign(
      { id: user.id, email: user.email, role: user.role },
      process.env.JWT_SECRET,
      { expiresIn: '7d' }
    );

    // Remove password_hash from response object
    delete user.password_hash;

    res.status(200).json({
      success: true,
      message: 'Login successful!',
      token,
      user
    });
  } catch (err) {
    console.error('❌ Error logging in:', err);
    res.status(500).json({ success: false, message: 'Server error during login.' });
  }
});

module.exports = router;