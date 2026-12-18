-- Purpose: Confirm each month's closing AR is the next month's opening AR.
-- Inputs:  mart.ar_rollforward
-- Outputs: check_name, status, details (one row)

WITH paired AS (
  SELECT
    ar_month,
    closing_ar_usd,
    LEAD(opening_ar_usd) OVER (ORDER BY ar_month) AS next_opening
  FROM mart.ar_rollforward
),
result AS (
  SELECT
    COUNT(*) AS months,
    COUNTIF(closing_ar_usd = next_opening) AS matched,
    COALESCE(SUM(ABS(closing_ar_usd - next_opening)), 0) AS difference
  FROM paired
)
SELECT
  "2. Closing equals the next month's opening" AS check_name,
  IF(months = 3 AND matched = 2, 'PASS', 'FAIL') AS status,
  FORMAT("%d of 2 month pairs match; difference $%'.2f", matched, difference) AS details
FROM result;
