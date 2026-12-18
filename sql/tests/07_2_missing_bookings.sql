-- TEST COPY of sql/checks/04_2_missing_bookings.sql. Only the lines table name is changed.
-- Purpose: Find eligible bookings that were never billed.
-- Inputs:  raw.bookings, test.commission_invoice_lines_planted
-- Outputs: check_name, status, details (one row)

WITH billed AS (
  SELECT DISTINCT booking_id
  FROM test.commission_invoice_lines_planted
),
result AS (
  SELECT
    COUNT(*) AS eligible,
    COUNTIF(l.booking_id IS NULL) AS missing,
    COALESCE(SUM(IF(l.booking_id IS NULL, b.room_revenue_usd, 0)), 0) AS missing_revenue
  FROM raw.bookings AS b
  LEFT JOIN billed AS l
    ON b.booking_id = l.booking_id
  WHERE b.business_model = 'agency'
    AND b.status = 'confirmed'
    AND b.check_out_date BETWEEN DATE '2026-09-01' AND DATE '2026-11-30'
)
SELECT
  '2. Eligible bookings missing from invoice lines' AS check_name,
  IF(eligible > 0 AND missing = 0, 'PASS', 'FAIL') AS status,
  FORMAT("%'d missing of %'d eligible; unbilled room revenue $%'.2f",
    missing, eligible, missing_revenue) AS details
FROM result;
