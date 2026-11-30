const express = require('express');
const { requireAuth } = require('../middleware/auth');
const { getPublicProfile } = require('../services/profiles');

const router = express.Router();

// GET /api/v1/users/:id — another player's public profile (signed-in users only)
router.get('/:id', requireAuth, async (req, res) => {
  res.json({ user: await getPublicProfile(req.params.id) });
});

module.exports = router;
