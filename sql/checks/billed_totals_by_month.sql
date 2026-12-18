-- Purpose: Billed totals by month: invoices, invoice lines and commission.
-- Inputs:  mart.commission_invoices
-- Outputs: one row per month plus a total row

SELECT
  IF(GROUPING(invoice_month) = 1, 'Total', FORMAT_DATE('%Y-%m', invoice_month)) AS month,
  COUNT(*) AS invoices,
  SUM(booking_count) AS invoice_lines,
  FORMAT("%'.2f", SUM(invoice_amount_usd)) AS total_commission_usd
FROM mart.commission_invoices
GROUP BY ROLLUP(invoice_month)
ORDER BY month;
