-- Purpose: Compare the affected invoice and the whole table, real vs planted.
-- Inputs:  mart.commission_invoice_lines, test.commission_invoice_lines_planted,
--          checks.planted_errors
-- Outputs: one row per scope

WITH both_tables AS (
  SELECT 'real' AS source, invoice_id, room_revenue_usd, commission_usd
  FROM mart.commission_invoice_lines
  UNION ALL
  SELECT 'planted' AS source, invoice_id, room_revenue_usd, commission_usd
  FROM test.commission_invoice_lines_planted
),
by_invoice AS (
  SELECT
    invoice_id,
    COUNTIF(source = 'real') AS real_lines,
    COUNTIF(source = 'planted') AS planted_lines,
    SUM(IF(source = 'real', room_revenue_usd, 0)) AS real_revenue,
    SUM(IF(source = 'planted', room_revenue_usd, 0)) AS planted_revenue,
    SUM(IF(source = 'real', commission_usd, 0)) AS real_commission,
    SUM(IF(source = 'planted', commission_usd, 0)) AS planted_commission
  FROM both_tables
  GROUP BY invoice_id
)
SELECT
  invoice_id AS scope, real_lines, planted_lines, real_revenue, planted_revenue,
  real_commission, planted_commission
FROM by_invoice
WHERE invoice_id IN (SELECT invoice_id FROM checks.planted_errors)
UNION ALL
SELECT 'All invoices', SUM(real_lines), SUM(planted_lines), SUM(real_revenue), SUM(planted_revenue),
  SUM(real_commission), SUM(planted_commission)
FROM by_invoice;
