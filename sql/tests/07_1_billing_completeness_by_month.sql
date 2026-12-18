-- TEST COPY of sql/checks/04_1_billing_completeness_by_month.sql. Only the lines table name is changed.
-- Purpose: Count and amount of eligible bookings vs invoice lines, by month.
-- Inputs:  raw.bookings, raw.hotel_partners, test.commission_invoice_lines_planted
-- Outputs: check_name, status, details (one row per month)
-- Notes:   Reads raw.bookings, not staging, so it also covers the raw to staging step.
--          This is a summary check. Errors that offset each other can pass it, which is
--          why checks 2 to 4 and 6 work row by row.

WITH months AS (
  SELECT invoice_month
  FROM UNNEST([DATE '2026-09-01', DATE '2026-10-01', DATE '2026-11-01']) AS invoice_month
),
eligible AS (
  SELECT
    DATE_TRUNC(b.check_out_date, MONTH) AS invoice_month,
    COUNT(*) AS bookings,
    SUM(ROUND(b.room_revenue_usd * p.commission_rate, 2)) AS commission
  FROM raw.bookings AS b
  LEFT JOIN raw.hotel_partners AS p
    ON b.partner_id = p.partner_id
  WHERE b.business_model = 'agency'
    AND b.status = 'confirmed'
    AND b.check_out_date BETWEEN DATE '2026-09-01' AND DATE '2026-11-30'
  GROUP BY invoice_month
),
billed AS (
  SELECT invoice_month, COUNT(*) AS line_count, SUM(commission_usd) AS commission
  FROM test.commission_invoice_lines_planted
  GROUP BY invoice_month
),
compared AS (
  SELECT
    COALESCE(m.invoice_month, l.invoice_month) AS invoice_month,
    COALESCE(e.bookings, 0) AS bookings,
    COALESCE(l.line_count, 0) AS line_count,
    COALESCE(e.commission, 0) AS eligible_commission,
    COALESCE(l.commission, 0) AS billed_commission
  FROM months AS m
  LEFT JOIN eligible AS e ON m.invoice_month = e.invoice_month
  FULL OUTER JOIN billed AS l ON m.invoice_month = l.invoice_month
)
SELECT
  CONCAT('1. Eligible bookings = invoice lines, ', FORMAT_DATE('%b %Y', invoice_month)) AS check_name,
  IF(bookings > 0 AND bookings = line_count AND eligible_commission = billed_commission,
    'PASS', 'FAIL') AS status,
  FORMAT("eligible %'d / $%'.2f; billed %'d / $%'.2f; difference %'d / $%'.2f",
    bookings, eligible_commission, line_count, billed_commission,
    line_count - bookings, billed_commission - eligible_commission) AS details
FROM compared
ORDER BY invoice_month;
