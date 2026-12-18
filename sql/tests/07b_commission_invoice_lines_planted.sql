-- Purpose: Copy the invoice lines and plant the three errors in the copy.
-- Inputs:  mart.commission_invoice_lines (read only), checks.planted_errors,
--          staging.bookings, raw.hotel_partners
-- Outputs: test.commission_invoice_lines_planted
-- Notes:   The real table is never changed. Drop the test copy when Step 7 is done.

CREATE OR REPLACE TABLE test.commission_invoice_lines_planted
CLUSTER BY partner_id, invoice_month
AS
-- Every real line except A and C
SELECT
  l.invoice_id, l.booking_id, l.partner_id, l.invoice_month, l.check_out_date,
  l.nights, l.room_revenue_usd, l.commission_rate, l.commission_usd
FROM mart.commission_invoice_lines AS l
LEFT JOIN checks.planted_errors AS e
  ON l.booking_id = e.booking_id
  AND e.action = 'removed'
WHERE e.booking_id IS NULL
UNION ALL
-- B a second time
SELECT
  l.invoice_id, l.booking_id, l.partner_id, l.invoice_month, l.check_out_date,
  l.nights, l.room_revenue_usd, l.commission_rate, l.commission_usd
FROM mart.commission_invoice_lines AS l
INNER JOIN checks.planted_errors AS e
  ON l.booking_id = e.booking_id
  AND e.action = 'duplicated'
UNION ALL
-- D, a cancelled booking, priced the same way as a real line
SELECT
  CONCAT('INV-', b.partner_id, '-', FORMAT_DATE('%Y%m', b.check_out_date)) AS invoice_id,
  b.booking_id,
  b.partner_id,
  DATE_TRUNC(b.check_out_date, MONTH) AS invoice_month,
  b.check_out_date,
  b.nights,
  b.room_revenue_usd,
  p.commission_rate,
  ROUND(b.room_revenue_usd * p.commission_rate, 2) AS commission_usd
FROM staging.bookings AS b
INNER JOIN checks.planted_errors AS e
  ON b.booking_id = e.booking_id
  AND e.action = 'added'
INNER JOIN raw.hotel_partners AS p
  ON b.partner_id = p.partner_id;
