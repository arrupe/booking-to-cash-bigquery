-- Purpose: Monthly DSO trend, September to November 2026.
-- Inputs:  mart.ar_rollforward, mart.unapplied_cash
-- Outputs: one row per month (saved to outputs/dso_trend.csv)
-- Notes:   DSO = month-end net AR / that month's billing x days in the month.
--          Net AR = closing AR (already net of credit memos) less unapplied cash to date.
-- Limits:  1. Three points show direction only.
--          2. Invoices are dated the last day of the month, so a full month of billing is
--             always in closing AR and the result cannot fall much below one month.
--          3. Closing AR includes balances billed in earlier months, divided by one month of
--             billing. September AR also includes the Aug 31 legacy balance.
--          4. Unapplied cash counts every receipt that is still unapplied today. It would
--             miss any cash that was unapplied at a month-end and applied later.

WITH unapplied_to_date AS (
  SELECT r.ar_month, COALESCE(SUM(u.unapplied_amount_usd), 0) AS unapplied_cash_usd
  FROM mart.ar_rollforward AS r
  LEFT JOIN mart.unapplied_cash AS u
    ON u.receipt_date <= LAST_DAY(r.ar_month, MONTH)
  GROUP BY r.ar_month
)
SELECT
  LAST_DAY(r.ar_month, MONTH) AS month_end,
  r.closing_ar_usd,
  -u.unapplied_cash_usd AS unapplied_cash_usd,
  r.closing_ar_usd - u.unapplied_cash_usd AS net_ar_usd,
  r.billed_usd,
  DATE_DIFF(LAST_DAY(r.ar_month, MONTH), r.ar_month, DAY) + 1 AS days_in_month,
  ROUND((r.closing_ar_usd - u.unapplied_cash_usd) / r.billed_usd
    * (DATE_DIFF(LAST_DAY(r.ar_month, MONTH), r.ar_month, DAY) + 1), 2) AS dso_days
FROM mart.ar_rollforward AS r
INNER JOIN unapplied_to_date AS u
  ON r.ar_month = u.ar_month
ORDER BY month_end;
