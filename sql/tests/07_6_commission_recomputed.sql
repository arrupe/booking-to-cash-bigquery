-- TEST COPY of sql/checks/04_6_commission_recomputed.sql. Only the lines table name is changed.
-- Purpose: Recompute commission line by line from bookings and partner rates.
-- Inputs:  raw.bookings, raw.hotel_partners, test.commission_invoice_lines_planted
-- Outputs: check_name, status, details (one row)
-- Notes:   Uses whole-number math (cents x tenths of a percent, half rounded up) instead of
--          the ROUND in the build, so a rounding mistake there would not be repeated here.

WITH recomputed AS (
  SELECT
    l.commission_usd AS billed,
    l.commission_rate AS billed_rate,
    p.commission_rate AS master_rate,
    CAST(DIV(
      CAST(b.room_revenue_usd * 100 AS INT64) * CAST(p.commission_rate * 1000 AS INT64) + 500,
      1000
    ) AS NUMERIC) / 100 AS expected
  FROM test.commission_invoice_lines_planted AS l
  LEFT JOIN raw.bookings AS b
    ON l.booking_id = b.booking_id
  LEFT JOIN raw.hotel_partners AS p
    ON b.partner_id = p.partner_id
),
result AS (
  SELECT
    COUNT(*) AS line_count,
    COUNTIF(billed IS NULL OR billed IS DISTINCT FROM expected) AS wrong_amount,
    COUNTIF(billed_rate IS DISTINCT FROM master_rate) AS wrong_rate,
    COALESCE(SUM(expected), 0) AS expected_total,
    COALESCE(SUM(billed), 0) AS billed_total,
    COALESCE(SUM(ABS(billed - expected)), 0) AS absolute_difference
  FROM recomputed
)
SELECT
  '6. Commission recomputed vs billed' AS check_name,
  IF(line_count > 0 AND wrong_amount = 0 AND wrong_rate = 0, 'PASS', 'FAIL') AS status,
  FORMAT("%'d lines, %'d wrong amounts, %'d wrong rates; recomputed $%'.2f, billed $%'.2f, absolute difference $%'.2f",
    line_count, wrong_amount, wrong_rate, expected_total, billed_total, absolute_difference) AS details
FROM result;
