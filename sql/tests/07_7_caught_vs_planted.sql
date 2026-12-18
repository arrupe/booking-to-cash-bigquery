-- Purpose: Name every booking the row-level checks catch and compare it to what was planted.
-- Inputs:  raw.bookings, test.commission_invoice_lines_planted, checks.planted_errors
-- Outputs: one row per booking caught or planted: CAUGHT, NOT CAUGHT or UNEXPECTED
-- Notes:   Uses the same rules as test checks 2, 3 and 4. UNEXPECTED means a check flagged a
--          booking that was not planted, or flagged a planted one for the wrong reason.

WITH lines_per_booking AS (
  SELECT
    booking_id,
    COUNT(*) AS times_billed,
    MIN(invoice_month) AS first_month,
    MAX(invoice_month) AS last_month
  FROM test.commission_invoice_lines_planted
  GROUP BY booking_id
),
compared AS (
  SELECT
    COALESCE(b.booking_id, l.booking_id) AS booking_id,
    l.booking_id IS NULL
      AND b.business_model = 'agency' AND b.status = 'confirmed'
      AND b.check_out_date BETWEEN DATE '2026-09-01' AND DATE '2026-11-30' AS is_missing,
    COALESCE(l.times_billed, 0) > 1 AS is_duplicate,
    l.booking_id IS NOT NULL AND (
      b.booking_id IS NULL OR b.status != 'confirmed' OR b.business_model != 'agency'
      OR b.check_out_date > LAST_DAY(l.first_month, MONTH)
      OR b.check_out_date < l.last_month) AS is_ineligible
  FROM raw.bookings AS b
  FULL OUTER JOIN lines_per_booking AS l
    ON b.booking_id = l.booking_id
),
caught AS (
  SELECT booking_id, 'missing' AS check_type FROM compared WHERE is_missing
  UNION ALL
  SELECT booking_id, 'duplicate' FROM compared WHERE is_duplicate
  UNION ALL
  SELECT booking_id, 'ineligible' FROM compared WHERE is_ineligible
)
SELECT
  p.label,
  COALESCE(c.booking_id, p.booking_id) AS booking_id,
  p.what_was_done,
  p.expected_check,
  c.check_type AS caught_by,
  CASE
    WHEN p.booking_id IS NULL THEN 'UNEXPECTED'
    WHEN c.booking_id IS NULL THEN 'NOT CAUGHT'
    ELSE 'CAUGHT'
  END AS result
FROM caught AS c
FULL OUTER JOIN checks.planted_errors AS p
  ON c.booking_id = p.booking_id
  AND c.check_type = p.expected_check
ORDER BY p.label NULLS LAST, booking_id
LIMIT 20;
