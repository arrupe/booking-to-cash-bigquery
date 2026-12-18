-- Purpose: Monthly AR rollforward, September to November 2026.
-- Inputs:  staging.legacy_open_ar, mart.commission_invoices, mart.cash_applications
-- Outputs: mart.ar_rollforward, one row per month
-- Notes:   Opening AR + billed - cash applied = closing AR. No new credits after 2026-08-31.
--          The two sides are worked out differently, so difference_usd is a real test:
--            opening = legacy total plus the net movement of earlier months
--            closing = item-by-item balances at the month-end
--          AR here is before unapplied cash, which is shown separately in mart.ar_aging.

CREATE OR REPLACE TABLE mart.ar_rollforward
AS
WITH months AS (
  SELECT month_start, LAST_DAY(month_start, MONTH) AS month_end
  FROM UNNEST([DATE '2026-09-01', DATE '2026-10-01', DATE '2026-11-01']) AS month_start
),
legacy AS (
  SELECT SUM(open_amount_usd) AS legacy_total
  FROM staging.legacy_open_ar
),
billed AS (
  SELECT DATE_TRUNC(invoice_date, MONTH) AS month_start, SUM(invoice_amount_usd) AS billed_usd
  FROM mart.commission_invoices
  GROUP BY month_start
),
cash AS (
  SELECT DATE_TRUNC(receipt_date, MONTH) AS month_start, SUM(applied_amount_usd) AS cash_applied_usd
  FROM mart.cash_applications
  GROUP BY month_start
),
movements AS (
  SELECT
    m.month_start,
    m.month_end,
    COALESCE(b.billed_usd, 0) AS billed_usd,
    COALESCE(c.cash_applied_usd, 0) AS cash_applied_usd
  FROM months AS m
  LEFT JOIN billed AS b ON m.month_start = b.month_start
  LEFT JOIN cash AS c ON m.month_start = c.month_start
),
openings AS (
  SELECT
    v.month_start,
    v.month_end,
    l.legacy_total + COALESCE(SUM(v.billed_usd - v.cash_applied_usd) OVER (
      ORDER BY v.month_start ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING
    ), 0) AS opening_ar_usd,
    v.billed_usd,
    v.cash_applied_usd
  FROM movements AS v
  CROSS JOIN legacy AS l
),
items AS (
  SELECT invoice_id, invoice_date, open_amount_usd AS amount_usd
  FROM staging.legacy_open_ar
  UNION ALL
  SELECT invoice_id, invoice_date, invoice_amount_usd AS amount_usd
  FROM mart.commission_invoices
),
applied_to_date AS (
  SELECT m.month_start, a.invoice_id, SUM(a.applied_amount_usd) AS applied_usd
  FROM months AS m
  INNER JOIN mart.cash_applications AS a
    ON a.receipt_date <= m.month_end
  GROUP BY m.month_start, a.invoice_id
),
closings AS (
  SELECT
    m.month_start,
    SUM(i.amount_usd - COALESCE(a.applied_usd, 0)) AS closing_ar_usd
  FROM months AS m
  INNER JOIN items AS i
    ON i.invoice_date <= m.month_end
  LEFT JOIN applied_to_date AS a
    ON a.month_start = m.month_start
    AND a.invoice_id = i.invoice_id
  GROUP BY m.month_start
)
SELECT
  o.month_start AS ar_month,
  o.opening_ar_usd,
  o.billed_usd,
  o.cash_applied_usd,
  c.closing_ar_usd,
  o.opening_ar_usd + o.billed_usd - o.cash_applied_usd - c.closing_ar_usd AS difference_usd
FROM openings AS o
LEFT JOIN closings AS c
  ON o.month_start = c.month_start;
