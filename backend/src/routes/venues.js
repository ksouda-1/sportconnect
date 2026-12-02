const express = require('express');
const db = require('../db');
const config = require('../config');
const { notFound, validation } = require('../errors');
const { photoUrl } = require('../services/venuePhotos');

const router = express.Router();
const DATE_RE = /^\d{4}-\d{2}-\d{2}$/;

const VENUE_COLUMNS = `id, name, district, address, pitch_type, formats,
  base_price_per_hour::float AS base_price_per_hour, open_hour, close_hour,
  phone, is_estimate, photo, photo_credit`;

const shapeVenue = ({ photo, photo_credit, ...venue }) => {
  const url = photoUrl(photo);
  return { ...venue, photo_url: url, photo_credit: url && photo_credit };
};

// GET /api/v1/venues?district=Kadıköy&format=7v7
router.get('/', async (req, res) => {
  const where = [];
  const params = [];
  if (req.query.district) { params.push(req.query.district); where.push(`district = $${params.length}`); }
  if (req.query.format) { params.push(req.query.format); where.push(`$${params.length} = ANY(formats)`); }

  const { rows } = await db.query(
    `SELECT ${VENUE_COLUMNS} FROM venues ${where.length ? `WHERE ${where.join(' AND ')}` : ''} ORDER BY name`,
    params
  );
  res.json({ venues: rows.map(shapeVenue) });
});

// GET /api/v1/venues/districts — distinct districts, for filter dropdowns
router.get('/districts', async (req, res) => {
  const { rows } = await db.query('SELECT DISTINCT district FROM venues ORDER BY district');
  res.json({ districts: rows.map((r) => r.district) });
});

// GET /api/v1/venues/:id
router.get('/:id', async (req, res) => {
  const { rows } = await db.query(`SELECT ${VENUE_COLUMNS} FROM venues WHERE id = $1`, [req.params.id]);
  if (!rows[0]) throw notFound('Venue');
  res.json({ venue: shapeVenue(rows[0]) });
});

// GET /api/v1/venues/:id/slots?date=2026-12-05 — that day's slots (Istanbul time); default today
router.get('/:id/slots', async (req, res) => {
  const date = req.query.date;
  if (date && !DATE_RE.test(date)) throw validation({ date: 'Use the format YYYY-MM-DD.' });

  const venue = await db.query('SELECT id FROM venues WHERE id = $1', [req.params.id]);
  if (venue.rowCount === 0) throw notFound('Venue');

  const { rows } = await db.query(
    `SELECT s.id, s.start_time, s.end_time, s.price::float AS price, s.is_hot_slot,
            CASE WHEN s.start_time <= now() THEN 'past' ELSE s.status END AS status,
            m.id AS match_id, m.format AS match_format, m.max_players,
            (SELECT count(*)::int FROM match_participants p
              WHERE p.match_id = m.id AND p.status = 'confirmed') AS player_count
     FROM venue_time_slots s
     LEFT JOIN matches m ON m.venue_slot_id = s.id AND m.status <> 'cancelled'
     WHERE s.venue_id = $1
       AND s.start_time >= (COALESCE($2::date, (now() AT TIME ZONE $3)::date))::timestamp AT TIME ZONE $3
       AND s.start_time <  (COALESCE($2::date, (now() AT TIME ZONE $3)::date) + 1)::timestamp AT TIME ZONE $3
     ORDER BY s.start_time`,
    [req.params.id, date || null, config.timeZone]
  );

  res.json({
    slots: rows.map((r) => ({
      id: r.id,
      start_time: r.start_time,
      end_time: r.end_time,
      price: r.price,
      is_hot_slot: r.is_hot_slot,
      status: r.status,
      match: r.match_id
        ? { id: r.match_id, format: r.match_format, player_count: r.player_count, max_players: r.max_players }
        : null,
    })),
  });
});

module.exports = router;
