-- Insert Sample Venues (Halı Sahas in Istanbul)
INSERT INTO venues (name, district, address, pitch_type, recommended_capacity, base_price_per_hour)
VALUES 
    ('Kağıthane Metro Halı Saha', 'Kağıthane', 'Gürsel Mah., Kağıthane, İstanbul', 'Outdoor Artificial Turf', 14, 1400.00),
    ('Beşiktaş Sahil Spor Tesisleri', 'Beşiktaş', 'Çırağan Cad. No:45, Beşiktaş, İstanbul', 'Indoor Synthetic', 10, 1600.00),
    ('Kadıköy Moda Halı Saha', 'Kadıköy', 'Caferağa Mah., Kadıköy, İstanbul', 'Outdoor Artificial Turf', 14, 1300.00);

-- Insert Sample Time Slots for the First Venue
INSERT INTO venue_time_slots (venue_id, start_time, end_time, is_hot_slot, price, status)
VALUES 
    ((SELECT id FROM venues WHERE name = 'Kağıthane Metro Halı Saha'), '2026-11-10 18:00:00+03', '2026-11-10 19:00:00+03', false, 1400.00, 'open'),
    ((SELECT id FROM venues WHERE name = 'Kağıthane Metro Halı Saha'), '2026-11-10 19:00:00+03', '2026-11-10 20:00:00+03', true, 1600.00, 'open'),
    ((SELECT id FROM venues WHERE name = 'Kağıthane Metro Halı Saha'), '2026-11-10 20:00:00+03', '2026-11-10 21:00:00+03', true, 1600.00, 'open');