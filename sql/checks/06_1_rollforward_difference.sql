-- Purpose: Confirm opening AR + billed - cash applied = closing AR in every month.
-- Inputs:  mart.ar_rollforward
-- Outputs: check_name, status, details (one row per month)
-- Notes:   Recomputes the difference. September must also open at the Excel footer total.

WITH months AS (
  SELECT ar_month
  FROM UNNEST([DATE '2026-09-01', DATE '2026-10-01', DATE '2026-11-01']) AS ar_month
),
recomputed AS (
  SELECT
    m.ar_month,
    r.opening_ar_usd,
    r.closing_ar_usd,
    r.opening_ar_usd + r.billed_usd - r.cash_applied_usd - r.closing_ar_usd AS difference
  FROM months AS m
  LEFT JOIN mart.ar_rollforward AS r
    ON m.ar_month = r.ar_month
)
SELECT
  CONCAT('1. Rollforward difference is zero, ', FORMAT_DATE('%b %Y', ar_month)) AS check_name,
  IF(COALESCE(difference = 0, FALSE)
    AND (ar_month != DATE '2026-09-01' OR opening_ar_usd = NUMERIC '322776267.95'),
    'PASS', 'FAIL') AS status,
  FORMAT("opening $%'.2f, closing $%'.2f, difference $%'.2f",
    opening_ar_usd, closing_ar_usd, difference) AS details
FROM recomputed
ORDER BY ar_month;
