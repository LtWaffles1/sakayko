ALTER TABLE reservations
  ADD COLUMN IF NOT EXISTS passenger_count int(11) unsigned NOT NULL DEFAULT 1;

UPDATE reservations res
SET passenger_count = (
  SELECT COUNT(*)
  FROM reservation_seats rs
  WHERE rs.reservation_id = res.reservation_id
)
WHERE EXISTS (
  SELECT 1
  FROM reservation_seats rs
  WHERE rs.reservation_id = res.reservation_id
);

UPDATE buses
SET bus_type = 'Economy'
WHERE LOWER(bus_type) = 'standard';
