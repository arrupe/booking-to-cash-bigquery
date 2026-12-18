-- My own verification of Step 7, written and run by me in the BigQuery console.
-- Compares the planted copy of the invoice lines directly with the eligible
-- bookings in the raw data, without using Claude's test files.
-- Run date: 2026-12-18
--
-- The planted copy has the same line count and total commission as the real
-- table, on every month and on the invoice where the errors were planted
-- (INV-H0025-202610: 33,132 lines, $2,291,207.95). So every total-level check
-- passes. This query checks at the row level, in both directions.
--
-- Result: exactly the four planted bookings and nothing else.
--   billed twice   B20261031-174533   (B: valid line billed a second time)
--   missing        B20261009-196721   (A: valid line removed)
--   missing        B20261019-070741   (C: valid line removed, replaced by D)
--   not eligible   B20261025-030259   (D: cancelled booking billed in place of C)

WITH eligible AS (
  -- Bookings that should be billed: agency model and confirmed.
  SELECT booking_id
  FROM `adroit-petal-473200-g7.raw.bookings`
  WHERE business_model = 'agency' AND status = 'confirmed'
),
planted AS (
  SELECT booking_id
  FROM `adroit-petal-473200-g7.test.commission_invoice_lines_planted`
)

-- Should be billed but isn't.
SELECT 'missing' AS problem, e.booking_id
FROM eligible AS e
LEFT JOIN planted AS p ON p.booking_id = e.booking_id
WHERE p.booking_id IS NULL

UNION ALL

-- Billed but shouldn't be.
SELECT 'not eligible', p.booking_id
FROM planted AS p
LEFT JOIN eligible AS e ON e.booking_id = p.booking_id
WHERE e.booking_id IS NULL

UNION ALL

-- Billed more than once.
SELECT 'billed twice', booking_id
FROM planted
GROUP BY booking_id
HAVING COUNT(*) > 1

ORDER BY problem, booking_id;