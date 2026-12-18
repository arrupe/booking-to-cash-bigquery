-- Question: Which ten hotel groups have the most past-due AR, and which of them also have
--           unapplied cash we haven't matched yet?
-- Inputs:   mart.ar_open_items, mart.unapplied_cash
-- Outputs:  ten rows, largest past-due balance first
-- Notes:    As of 2026-11-30. Past due counts invoices only, not credit memos.

WITH past_due AS (
  SELECT
    partner_id,
    MAX(partner_name) AS partner_name,
    SUM(open_balance_usd) AS past_due_usd,
    MAX(days_past_due) AS oldest_days_past_due
  FROM mart.ar_open_items
  WHERE NOT is_credit
    AND days_past_due > 0
  GROUP BY partner_id
),
unapplied AS (
  SELECT
    partner_id,
    COUNT(*) AS receipts,
    SUM(unapplied_amount_usd) AS unapplied_usd,
    STRING_AGG(suggested_invoice_id, ', ' ORDER BY suggested_invoice_id) AS suggested_invoices
  FROM mart.unapplied_cash
  GROUP BY partner_id
)
SELECT
  ROW_NUMBER() OVER (ORDER BY p.past_due_usd DESC, p.partner_id) AS position,
  p.partner_id,
  p.partner_name,
  p.past_due_usd,
  p.oldest_days_past_due,
  COALESCE(u.receipts, 0) AS unapplied_receipts,
  COALESCE(u.unapplied_usd, 0) AS unapplied_usd,
  u.suggested_invoices
FROM past_due AS p
LEFT JOIN unapplied AS u
  ON p.partner_id = u.partner_id
ORDER BY position
LIMIT 10;
