-- Purpose: Apply receipts to open items by invoice reference.
-- Inputs:  staging.bank_receipts, mart.commission_invoices, staging.legacy_open_ar
-- Outputs: mart.cash_applications, one row per receipt applied to an item
-- Notes:   A receipt is applied only if its reference and partner both match an open item.
--          Receipts apply in date order and never exceed the item balance. Any excess, and
--          every receipt with no reference, goes to mart.unapplied_cash.
--          Credit memos are not payable, so cash is never applied to them.

CREATE OR REPLACE TABLE mart.cash_applications
CLUSTER BY partner_id, invoice_id
AS
WITH payable_items AS (
  SELECT invoice_id, partner_id, 'commission' AS item_source, invoice_amount_usd AS item_amount_usd
  FROM mart.commission_invoices
  UNION ALL
  SELECT invoice_id, partner_id, 'legacy' AS item_source, open_amount_usd AS item_amount_usd
  FROM staging.legacy_open_ar
  WHERE item_type = 'invoice'
),
matched AS (
  SELECT
    r.receipt_id,
    r.partner_id,
    r.receipt_date,
    r.amount_usd,
    i.invoice_id,
    i.item_source,
    i.item_amount_usd,
    COALESCE(SUM(r.amount_usd) OVER (
      PARTITION BY i.invoice_id
      ORDER BY r.receipt_date, r.receipt_id
      ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING
    ), 0) AS received_before
  FROM staging.bank_receipts AS r
  INNER JOIN payable_items AS i
    ON r.invoice_reference = i.invoice_id
    AND r.partner_id = i.partner_id
),
applied AS (
  SELECT
    receipt_id, invoice_id, partner_id, item_source, receipt_date,
    LEAST(amount_usd, GREATEST(item_amount_usd - received_before, 0)) AS applied_amount_usd
  FROM matched
)
SELECT
  receipt_id,
  invoice_id,
  partner_id,
  item_source,
  receipt_date,
  applied_amount_usd
FROM applied
WHERE applied_amount_usd > 0;
