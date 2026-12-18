-- Purpose: Aging summary as of 2026-11-30, in report order.
-- Inputs:  mart.ar_aging
-- Outputs: one row per report line

SELECT
  line_label,
  item_count,
  FORMAT("%'.2f", amount_usd) AS amount_usd,
  pct_of_invoices
FROM mart.ar_aging
ORDER BY line_no;
