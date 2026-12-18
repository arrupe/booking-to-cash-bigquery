-- Question: How much unapplied cash arrived in the last five days of November, and which
--           hotel groups does it belong to?
-- Inputs:   mart.unapplied_cash, mart.commission_invoices (hotel group name)
-- Outputs:  one row per receipt, with the total on every row
-- Notes:    The last five days are 2026-11-26 to 2026-11-30.

WITH names AS (
  SELECT partner_id, MAX(partner_name) AS partner_name
  FROM mart.commission_invoices
  GROUP BY partner_id
)
SELECT
  u.receipt_date,
  u.receipt_id,
  u.partner_id,
  n.partner_name,
  u.unapplied_amount_usd,
  u.suggested_invoice_id,
  COUNT(*) OVER () AS total_receipts,
  SUM(u.unapplied_amount_usd) OVER () AS total_unapplied_usd
FROM mart.unapplied_cash AS u
LEFT JOIN names AS n
  ON u.partner_id = n.partner_id
WHERE u.receipt_date BETWEEN DATE '2026-11-26' AND DATE '2026-11-30'
ORDER BY u.receipt_date, u.unapplied_amount_usd DESC;
