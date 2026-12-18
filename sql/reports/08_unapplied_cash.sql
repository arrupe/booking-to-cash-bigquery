-- Purpose: Unapplied cash detail as of 2026-11-30, oldest first.
-- Inputs:  mart.unapplied_cash, mart.commission_invoices (partner name)
-- Outputs: one row per receipt (saved to outputs/unapplied_cash.csv)
-- Notes:   suggested_invoice_id is a likely match for a person to review. It is blank when
--          the amount does not equal the balance of exactly one open item.

WITH partners AS (
  SELECT partner_id, MAX(partner_name) AS partner_name
  FROM mart.commission_invoices
  GROUP BY partner_id
)
SELECT
  u.receipt_id,
  u.partner_id,
  p.partner_name,
  u.receipt_date,
  u.unapplied_amount_usd,
  DATE_DIFF(DATE '2026-11-30', u.receipt_date, DAY) AS age_days,
  u.reason,
  u.suggested_invoice_id
FROM mart.unapplied_cash AS u
LEFT JOIN partners AS p
  ON u.partner_id = p.partner_id
WHERE u.receipt_date <= DATE '2026-11-30'
ORDER BY age_days DESC, u.unapplied_amount_usd DESC, u.receipt_id;
