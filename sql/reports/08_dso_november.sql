-- Purpose: DSO as of 2026-11-30.
-- Inputs:  mart.ar_aging, mart.ar_rollforward
-- Outputs: one row (saved to outputs/dso_november.csv)
-- Notes:   DSO = net AR / September to November billings x 91 days.
--          Net AR = open invoices less credit memos less unapplied cash.

WITH aging AS (
  SELECT
    MAX(as_of_date) AS as_of_date,
    SUM(IF(line_type = 'invoice_total', amount_usd, 0)) AS open_invoices_usd,
    SUM(IF(line_type = 'credits', amount_usd, 0)) AS credit_memos_usd,
    SUM(IF(line_type = 'unapplied_cash', amount_usd, 0)) AS unapplied_cash_usd
  FROM mart.ar_aging
),
billing AS (
  SELECT
    SUM(billed_usd) AS billed_usd,
    SUM(DATE_DIFF(LAST_DAY(ar_month, MONTH), ar_month, DAY) + 1) AS days_in_period
  FROM mart.ar_rollforward
)
SELECT
  a.as_of_date,
  a.open_invoices_usd,
  a.credit_memos_usd,
  a.unapplied_cash_usd,
  a.open_invoices_usd + a.credit_memos_usd + a.unapplied_cash_usd AS net_ar_usd,
  b.billed_usd AS sep_to_nov_billed_usd,
  b.days_in_period,
  ROUND((a.open_invoices_usd + a.credit_memos_usd + a.unapplied_cash_usd)
    / b.billed_usd * b.days_in_period, 2) AS dso_days
FROM aging AS a
CROSS JOIN billing AS b;
