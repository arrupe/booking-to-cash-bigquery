-- Purpose: Bill commission on earned bookings for September to November 2026.
-- Inputs:  staging.bookings, raw.hotel_partners
-- Outputs: mart.commission_invoice_lines, one row per billed booking
-- Notes:   Earned = agency, confirmed, and checked out by the end of the invoice month.
--          Each booking is billed in its check-out month, so it is billed once.
--          Commission is rounded to cents per booking. NUMERIC ROUND rounds half away from zero.
--          Production would partition by invoice_month. The sandbox expires partitions
--          after 60 days, so this table is clustered only.

CREATE OR REPLACE TABLE mart.commission_invoice_lines
CLUSTER BY partner_id, invoice_month
AS
WITH earned AS (
  SELECT
    booking_id,
    partner_id,
    DATE_TRUNC(check_out_date, MONTH) AS invoice_month,
    check_out_date,
    nights,
    room_revenue_usd
  FROM staging.bookings
  WHERE business_model = 'agency'
    AND status = 'confirmed'
    AND check_out_date BETWEEN DATE '2026-09-01' AND DATE '2026-11-30'
)
SELECT
  CONCAT('INV-', e.partner_id, '-', FORMAT_DATE('%Y%m', e.invoice_month)) AS invoice_id,
  e.booking_id,
  e.partner_id,
  e.invoice_month,
  e.check_out_date,
  e.nights,
  e.room_revenue_usd,
  p.commission_rate,
  ROUND(e.room_revenue_usd * p.commission_rate, 2) AS commission_usd
FROM earned AS e
-- LEFT JOIN so a booking with no partner shows up in the checks instead of disappearing
LEFT JOIN raw.hotel_partners AS p
  ON e.partner_id = p.partner_id;
