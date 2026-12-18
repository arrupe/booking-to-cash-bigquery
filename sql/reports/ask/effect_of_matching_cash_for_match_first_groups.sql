-- Question: If we matched the unapplied cash for the 24 "Match cash first" hotel groups today,
--           what would past-due AR, net AR and DSO be?
-- Inputs:   mart.ar_open_items, mart.unapplied_cash, mart.ar_aging, mart.ar_rollforward
-- Outputs:  three rows: as reported, suggested matches only, full past-due balance covered
-- Notes:    Balances as of 2026-11-30. "Match cash first" = unapplied cash covers the hotel
--           group's full past-due balance, as in the collections worklist.
--           Matching moves cash from unapplied to applied. Open invoices and unapplied cash
--           fall by the same amount, and net AR is worked out from both.
--           DSO = net AR / September to November billing x 91 days.

WITH past_due AS (
  SELECT partner_id, SUM(open_balance_usd) AS past_due_usd
  FROM mart.ar_open_items
  WHERE NOT is_credit AND days_past_due > 0
  GROUP BY partner_id
),
unapplied AS (
  SELECT partner_id, SUM(unapplied_amount_usd) AS unapplied_usd
  FROM mart.unapplied_cash
  GROUP BY partner_id
),
match_first AS (
  SELECT p.partner_id, p.past_due_usd, u.unapplied_usd
  FROM past_due AS p
  INNER JOIN unapplied AS u ON p.partner_id = u.partner_id
  WHERE u.unapplied_usd >= p.past_due_usd
),
suggested AS (
  SELECT
    COUNT(DISTINCT m.partner_id) AS hotel_groups,
    SUM(c.unapplied_amount_usd) AS cash_matched_usd,
    SUM(IF(i.days_past_due > 0, c.unapplied_amount_usd, 0)) AS past_due_cleared_usd
  FROM match_first AS m
  INNER JOIN mart.unapplied_cash AS c ON m.partner_id = c.partner_id
  INNER JOIN mart.ar_open_items AS i ON c.suggested_invoice_id = i.invoice_id
),
covered AS (
  SELECT COUNT(*) AS hotel_groups, SUM(past_due_usd) AS cash_matched_usd,
    SUM(past_due_usd) AS past_due_cleared_usd
  FROM match_first
),
scenarios AS (
  SELECT 1 AS sort_no, 'As reported' AS scenario, 0 AS hotel_groups,
    NUMERIC '0' AS cash_matched_usd, NUMERIC '0' AS past_due_cleared_usd
  UNION ALL
  SELECT 2, 'Suggested matches only', hotel_groups, cash_matched_usd, past_due_cleared_usd FROM suggested
  UNION ALL
  SELECT 3, 'Full past-due balance covered', hotel_groups, cash_matched_usd, past_due_cleared_usd FROM covered
),
aging AS (
  SELECT
    SUM(IF(line_type = 'bucket' AND line_label != 'Current', amount_usd, 0)) AS past_due_usd,
    SUM(IF(line_type = 'invoice_total', amount_usd, 0)) AS open_invoices_usd,
    SUM(IF(line_type = 'credits', amount_usd, 0)) AS credits_usd,
    SUM(IF(line_type = 'unapplied_cash', amount_usd, 0)) AS unapplied_usd
  FROM mart.ar_aging
),
billing AS (
  SELECT SUM(billed_usd) AS billed_usd FROM mart.ar_rollforward
),
results AS (
  SELECT
    s.sort_no, s.scenario, s.hotel_groups, s.cash_matched_usd,
    a.past_due_usd - s.past_due_cleared_usd AS past_due_ar_usd,
    a.open_invoices_usd - s.cash_matched_usd AS open_invoices_usd,
    a.unapplied_usd + s.cash_matched_usd AS unapplied_cash_usd,
    (a.open_invoices_usd - s.cash_matched_usd) + a.credits_usd
      + (a.unapplied_usd + s.cash_matched_usd) AS net_ar_usd,
    b.billed_usd
  FROM scenarios AS s
  CROSS JOIN aging AS a
  CROSS JOIN billing AS b
)
SELECT
  scenario, hotel_groups, cash_matched_usd, past_due_ar_usd,
  ROUND(100 * past_due_ar_usd / open_invoices_usd, 2) AS past_due_pct,
  unapplied_cash_usd, net_ar_usd,
  ROUND(net_ar_usd / billed_usd * 91, 2) AS dso_days
FROM results
ORDER BY sort_no;
