-- Purpose: Totals for raw.bookings, run before and after a rebuild to prove the
--          generator gives the same data every time.
-- Inputs:  raw.bookings (guest_email is never read)
-- Outputs: query result only, one row
-- Notes:   row_fingerprint combines a hash of every row, so it changes if any value in
--          any column except guest_email changes, even when the totals still match.

SELECT
  COUNT(*) AS row_count,
  SUM(room_revenue_usd) AS total_room_revenue_usd,
  BIT_XOR(FARM_FINGERPRINT(FORMAT(
    '%s|%t|%t|%t|%d|%s|%s|%s|%t',
    booking_id, booking_date, check_in_date, check_out_date, nights,
    partner_id, business_model, status, room_revenue_usd
  ))) AS row_fingerprint
FROM raw.bookings;
