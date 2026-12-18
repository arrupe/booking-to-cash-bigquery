-- Purpose: AR rollforward, September to November 2026.
-- Inputs:  mart.ar_rollforward
-- Outputs: one row per month

SELECT
  FORMAT_DATE('%Y-%m', ar_month) AS month,
  FORMAT("%'.2f", opening_ar_usd) AS opening_ar,
  FORMAT("%'.2f", billed_usd) AS billed,
  FORMAT("%'.2f", cash_applied_usd) AS cash_applied,
  FORMAT("%'.2f", closing_ar_usd) AS closing_ar,
  FORMAT("%'.2f", difference_usd) AS difference
FROM mart.ar_rollforward
ORDER BY ar_month;
