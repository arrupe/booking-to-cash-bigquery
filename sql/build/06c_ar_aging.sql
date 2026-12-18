-- Purpose: AR aging summary as of 2026-11-30.
-- Inputs:  mart.ar_open_items, mart.unapplied_cash
-- Outputs: mart.ar_aging, ten rows in report order (sort by line_no)
-- Notes:   Bucket lines hold invoices only. Credit memos and unapplied cash are shown as
--          negative amounts on their own lines below the invoice total.
--          Invoices + credit memos = closing AR in mart.ar_rollforward.
--          Net AR also takes off unapplied cash.

CREATE OR REPLACE TABLE mart.ar_aging
AS
WITH bucket_list AS (
  SELECT line_no, line_label
  FROM UNNEST([
    STRUCT(1 AS line_no, 'Current' AS line_label),
    (2, '1-30'), (3, '31-60'), (4, '61-90'), (5, '91-120'), (6, 'Over 120')
  ])
),
bucket_lines AS (
  SELECT
    b.line_no,
    'bucket' AS line_type,
    b.line_label,
    COUNT(i.invoice_id) AS item_count,
    COALESCE(SUM(i.open_balance_usd), 0) AS amount_usd
  FROM bucket_list AS b
  LEFT JOIN mart.ar_open_items AS i
    ON b.line_label = i.aging_bucket
    AND NOT i.is_credit
  GROUP BY b.line_no, b.line_label
),
invoice_total AS (
  SELECT 7 AS line_no, 'invoice_total' AS line_type, 'Total open invoices' AS line_label,
    SUM(item_count) AS item_count, SUM(amount_usd) AS amount_usd
  FROM bucket_lines
),
credits AS (
  SELECT 8 AS line_no, 'credits' AS line_type, 'Credit memos' AS line_label,
    COUNT(*) AS item_count, COALESCE(SUM(open_balance_usd), 0) AS amount_usd
  FROM mart.ar_open_items
  WHERE is_credit
),
unapplied AS (
  SELECT 9 AS line_no, 'unapplied_cash' AS line_type, 'Unapplied cash' AS line_label,
    COUNT(*) AS item_count, -COALESCE(SUM(unapplied_amount_usd), 0) AS amount_usd
  FROM mart.unapplied_cash
  WHERE receipt_date <= DATE '2026-11-30'
),
body AS (
  SELECT line_no, line_type, line_label, item_count, amount_usd FROM bucket_lines
  UNION ALL
  SELECT line_no, line_type, line_label, item_count, amount_usd FROM invoice_total
  UNION ALL
  SELECT line_no, line_type, line_label, item_count, amount_usd FROM credits
  UNION ALL
  SELECT line_no, line_type, line_label, item_count, amount_usd FROM unapplied
),
with_net AS (
  SELECT line_no, line_type, line_label, item_count, amount_usd FROM body
  UNION ALL
  SELECT 10, 'net_ar', 'Net AR', CAST(NULL AS INT64), SUM(amount_usd)
  FROM body
  WHERE line_type IN ('invoice_total', 'credits', 'unapplied_cash')
)
SELECT
  DATE '2026-11-30' AS as_of_date,
  w.line_no,
  w.line_type,
  w.line_label,
  w.item_count,
  w.amount_usd,
  IF(w.line_type IN ('bucket', 'invoice_total'),
    ROUND(100 * w.amount_usd / t.amount_usd, 2), NULL) AS pct_of_invoices
FROM with_net AS w
CROSS JOIN invoice_total AS t;
