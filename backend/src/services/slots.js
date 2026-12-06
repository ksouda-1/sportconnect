const db = require('../db');
const config = require('../config');

/**
 * Make sure every venue has 60-minute slots for the next `days` days (Istanbul time),
 * based on its opening hours. Safe to run repeatedly: existing slots are left alone.
 * Returns the number of slots created.
 */
async function generateSlots(days = config.slotDaysAhead) {
  const result = await db.query(
    `INSERT INTO venue_time_slots (venue_id, start_time, end_time, price)
     SELECT v.id, s.start_time, s.start_time + INTERVAL '1 hour', v.base_price_per_hour
     FROM venues v
     CROSS JOIN generate_series(0, $1::int - 1) AS d(day)
     CROSS JOIN LATERAL generate_series(v.open_hour, v.close_hour - 1) AS h(hour)
     CROSS JOIN LATERAL (
       SELECT ((date_trunc('day', now() AT TIME ZONE $2) + d.day * INTERVAL '1 day' + h.hour * INTERVAL '1 hour')
               AT TIME ZONE $2) AS start_time
     ) s
     WHERE s.start_time > now()
     ON CONFLICT DO NOTHING -- the hour is there already, or it overlaps a slot that isn't on the hour`,
    [days, config.timeZone]
  );
  return result.rowCount;
}

/** Run generateSlots now and then every hour, so there are always ~14 days of slots. */
function startSlotJob() {
  const run = () =>
    generateSlots()
      .then((n) => n > 0 && console.log(`🗓️  Generated ${n} new time slots`))
      .catch((err) => console.error('❌ Slot generation failed:', err.message));
  run();
  return setInterval(run, 60 * 60 * 1000);
}

module.exports = { generateSlots, startSlotJob };
