-- Purpose: List cash that was received but not applied, with a likely match for review.
-- Inputs:  staging.bank_receipts, mart.cash_applications, mart.commission_invoices,
--          staging.legacy_open_ar
-- Outputs: mart.unapplied_cash, one row per receipt with an unapplied amount
-- Notes:   suggested_invoice_id is filled only when the unapplied amount equals the remaining
--          balance of exactly one open item for that partner, invoiced on or before the
--          receipt date. It is a suggestion for a person to review. It is never applied.

CREATE OR REPLACE TABLE mart.unapplied_cash
CLUSTER BY partner_id
AS
WITH payable_items AS (
  SELECT invoice_id, partner_id, invoice_date, invoice_amount_usd AS item_amount_usd
  FROM mart.commission_invoices
  UNION ALL
  SELECT invoice_id, partner_id, invoice_date, open_amount_usd AS item_amount_usd
  FROM staging.legacy_open_ar
  WHERE item_type = 'invoice'
),
applied_by_invoice AS (
  SELECT invoice_id, SUM(applied_amount_usd) AS applied_usd
  FROM mart.cash_applications
  GROUP BY invoice_id
),
balances AS (
  SELECT
    i.invoice_id,
    i.partner_id,
    i.invoice_date,
    i.item_amount_usd - COALESCE(a.applied_usd, 0) AS balance_usd
  FROM payable_items AS i
  LEFT JOIN applied_by_invoice AS a
    ON i.invoice_id = a.invoice_id
),
applied_by_receipt AS (
  SELECT receipt_id, SUM(applied_amount_usd) AS applied_usd
  FROM mart.cash_applications
  GROUP BY receipt_id
),
unapplied AS (
  SELECT
    r.receipt_id,
    r.partner_id,
    r.receipt_date,
    r.invoice_reference,
    r.amount_usd AS receipt_amount_usd,
    r.amount_usd - COALESCE(a.applied_usd, 0) AS unapplied_amount_usd,
    CASE
      WHEN r.invoice_reference IS NULL THEN 'no reference'
      WHEN a.receipt_id IS NULL THEN 'reference not matched'
      ELSE 'overpayment'
    END AS reason
  FROM staging.bank_receipts AS r
  LEFT JOIN applied_by_receipt AS a
    ON r.receipt_id = a.receipt_id
  WHERE r.amount_usd - COALESCE(a.applied_usd, 0) != 0
),
suggestions AS (
  SELECT u.receipt_id, COUNT(*) AS match_count, MIN(b.invoice_id) AS invoice_id
  FROM unapplied AS u
  INNER JOIN balances AS b
    ON u.partner_id = b.partner_id
    AND u.unapplied_amount_usd = b.balance_usd
    AND b.invoice_date <= u.receipt_date
  GROUP BY u.receipt_id
)
SELECT
  u.receipt_id,
  u.partner_id,
  u.receipt_date,
  u.invoice_reference,
  u.receipt_amount_usd,
  u.unapplied_amount_usd,
  u.reason,
  IF(s.match_count = 1, s.invoice_id, NULL) AS suggested_invoice_id
FROM unapplied AS u
LEFT JOIN suggestions AS s
  ON u.receipt_id = s.receipt_id;
