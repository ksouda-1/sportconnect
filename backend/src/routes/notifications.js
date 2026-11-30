const express = require('express');
const db = require('../db');
const { requireAuth } = require('../middleware/auth');
const { notFound } = require('../errors');

const router = express.Router();
router.use(requireAuth);

// GET /api/v1/notifications — latest 50, plus unread count for the bell badge
router.get('/', async (req, res) => {
  const [list, unread] = await Promise.all([
    db.query(
      `SELECT id, type, payload, read_at, created_at FROM notifications
       WHERE user_id = $1 ORDER BY created_at DESC LIMIT 50`,
      [req.user.id]
    ),
    db.query('SELECT count(*)::int AS n FROM notifications WHERE user_id = $1 AND read_at IS NULL', [req.user.id]),
  ]);
  res.json({ notifications: list.rows, unread_count: unread.rows[0].n });
});

// POST /api/v1/notifications/read-all
router.post('/read-all', async (req, res) => {
  await db.query('UPDATE notifications SET read_at = now() WHERE user_id = $1 AND read_at IS NULL', [req.user.id]);
  res.status(204).end();
});

// POST /api/v1/notifications/:id/read
router.post('/:id/read', async (req, res) => {
  const { rowCount } = await db.query(
    'UPDATE notifications SET read_at = COALESCE(read_at, now()) WHERE id = $1 AND user_id = $2',
    [req.params.id, req.user.id]
  );
  if (rowCount === 0) throw notFound('Notification');
  res.status(204).end();
});

module.exports = router;
