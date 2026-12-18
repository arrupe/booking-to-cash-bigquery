-- Purpose: Find bookings billed more than once, on any invoice.
-- Inputs:  mart.commission_invoice_lines
-- Outputs: check_name, status, details (one row)

WITH per_booking AS (
  SELECT booking_id, COUNT(*) AS times_billed
  FROM mart.commission_invoice_lines
  GROUP BY booking_id
),
result AS (
  SELECT
    SUM(times_billed) AS line_count,
    COUNT(*) AS bookings,
    COUNTIF(times_billed > 1) AS duplicated
  FROM per_booking
)
SELECT
  '4. Bookings billed more than once' AS check_name,
  IF(line_count > 0 AND duplicated = 0, 'PASS', 'FAIL') AS status,
  FORMAT("%'d billed more than once; %'d lines for %'d bookings",
    duplicated, line_count, bookings) AS details
FROM result;
