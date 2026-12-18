-- Purpose: Tie November closing AR to the open items and the aging, and net AR to unapplied cash.
-- Inputs:  mart.ar_rollforward, mart.ar_open_items, mart.ar_aging, mart.unapplied_cash
-- Outputs: check_name, status, details (one row)
-- Notes:   Aging total = the six buckets + credit memos. Unapplied cash is not in the
--          rollforward, so it is tested separately through net AR.

WITH closing AS (
  SELECT SUM(closing_ar_usd) AS amount FROM mart.ar_rollforward WHERE ar_month = DATE '2026-11-01'
),
open_items AS (
  SELECT SUM(open_balance_usd) AS amount FROM mart.ar_open_items
),
aging AS (
  SELECT
    SUM(IF(line_type IN ('bucket', 'credits'), amount_usd, 0)) AS amount,
    SUM(IF(line_type = 'net_ar', amount_usd, 0)) AS net_ar
  FROM mart.ar_aging
),
unapplied AS (
  SELECT SUM(unapplied_amount_usd) AS amount FROM mart.unapplied_cash
)
SELECT
  '3. Nov closing = open items = aging total' AS check_name,
  IF(COALESCE(c.amount = o.amount AND c.amount = a.amount AND a.net_ar = c.amount - u.amount, FALSE),
    'PASS', 'FAIL') AS status,
  FORMAT("closing $%'.2f, open items $%'.2f, aging $%'.2f; less unapplied $%'.2f = net AR $%'.2f",
    c.amount, o.amount, a.amount, u.amount, a.net_ar) AS details
FROM closing AS c
CROSS JOIN open_items AS o
CROSS JOIN aging AS a
CROSS JOIN unapplied AS u;
