-- Purpose: Open receivables by item as of 2026-11-30, aged by days past due.
-- Inputs:  staging.legacy_open_ar, mart.commission_invoices, mart.cash_applications
-- Outputs: mart.ar_open_items, one row per item with a balance (fully paid items drop out)
-- Notes:   open_balance_usd = original_amount_usd - applied_amount_usd.
--          For legacy items, original_amount_usd is the balance brought forward at 2026-08-31,
--          because some were partly paid before then. invoice_face_amount_usd keeps the amount
--          first billed.
--          Credit memos stay as negative lines with is_credit = TRUE. They carry a bucket like
--          any other item, but mart.ar_aging reports them on their own line.
--          days_past_due is 0 when an item is not yet due, or is due on the as-of date.

CREATE OR REPLACE TABLE mart.ar_open_items
CLUSTER BY partner_id, aging_bucket
AS
WITH items AS (
  SELECT
    invoice_id,
    partner_id,
    partner_name,
    'legacy' AS item_source,
    item_type,
    invoice_date,
    due_date,
    original_amount_usd AS invoice_face_amount_usd,
    open_amount_usd AS original_amount_usd,
    notes AS legacy_note
  FROM staging.legacy_open_ar
  UNION ALL
  SELECT
    invoice_id,
    partner_id,
    partner_name,
    'commission' AS item_source,
    'invoice' AS item_type,
    invoice_date,
    due_date,
    invoice_amount_usd AS invoice_face_amount_usd,
    invoice_amount_usd AS original_amount_usd,
    CAST(NULL AS STRING) AS legacy_note
  FROM mart.commission_invoices
  WHERE invoice_date <= DATE '2026-11-30'
),
applied AS (
  SELECT invoice_id, SUM(applied_amount_usd) AS applied_amount_usd
  FROM mart.cash_applications
  WHERE receipt_date <= DATE '2026-11-30'
  GROUP BY invoice_id
),
balances AS (
  SELECT
    i.invoice_id,
    i.partner_id,
    i.partner_name,
    i.item_source,
    i.item_type,
    i.invoice_date,
    i.due_date,
    i.invoice_face_amount_usd,
    i.original_amount_usd,
    COALESCE(a.applied_amount_usd, 0) AS applied_amount_usd,
    i.original_amount_usd - COALESCE(a.applied_amount_usd, 0) AS open_balance_usd,
    GREATEST(DATE_DIFF(DATE '2026-11-30', i.due_date, DAY), 0) AS days_past_due,
    i.legacy_note
  FROM items AS i
  LEFT JOIN applied AS a
    ON i.invoice_id = a.invoice_id
)
SELECT
  DATE '2026-11-30' AS as_of_date,
  invoice_id,
  partner_id,
  partner_name,
  item_source,
  item_type,
  item_type = 'credit_memo' AS is_credit,
  invoice_date,
  due_date,
  invoice_face_amount_usd,
  original_amount_usd,
  applied_amount_usd,
  open_balance_usd,
  days_past_due,
  CASE
    WHEN days_past_due = 0 THEN 'Current'
    WHEN days_past_due <= 30 THEN '1-30'
    WHEN days_past_due <= 60 THEN '31-60'
    WHEN days_past_due <= 90 THEN '61-90'
    WHEN days_past_due <= 120 THEN '91-120'
    WHEN days_past_due > 120 THEN 'Over 120'
  END AS aging_bucket,
  legacy_note
FROM balances
WHERE open_balance_usd != 0;
