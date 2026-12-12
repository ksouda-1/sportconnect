const express = require('express');
const cors = require('cors');
const db = require('./db');
const { PHOTO_DIR } = require('./services/venuePhotos');
const { errorHandler, notFound } = require('./errors');

const app = express();

app.use(cors());
app.use(express.json({ limit: '100kb' }));

app.get('/health', async (req, res) => {
  try {
    const { rows } = await db.query('SELECT NOW() AS now');
    res.json({ status: 'OK', db_time: rows[0].now, timestamp: new Date().toISOString() });
  } catch (err) {
    res.status(500).json({ status: 'ERROR', message: 'Database connection failed', error: err.message });
  }
});

const api = express.Router();
api.use('/auth', require('./routes/auth'));
api.use('/me', require('./routes/me'));
api.use('/users', require('./routes/users'));
api.use('/venues', require('./routes/venues'));
api.use('/matches/:id/ratings', require('./routes/ratings'));
api.use('/matches/:id/chat', require('./routes/chat'));
api.use('/matches', require('./routes/matches'));
api.use('/verification', require('./routes/verification'));
api.use('/notifications', require('./routes/notifications'));
app.use('/api/v1', api);
app.use('/venue-photos', express.static(PHOTO_DIR, { maxAge: '1d' }));

app.use((req, res, next) => next(notFound('Route')));
app.use(errorHandler);

module.exports = app;
