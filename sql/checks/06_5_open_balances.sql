-- Purpose: Confirm open balance = original - applied for every item, and no invoice is negative.
-- Inputs:  mart.ar_open_items, staging.legacy_open_ar, mart.commission_invoices,
--          mart.cash_applications
-- Outputs: check_name, status, details (one row)
-- Notes:   Rebuilds each balance from the source tables, so it also finds items that are
--          missing from ar_open_items or should not be there.

WITH source_items AS (
  SELECT invoice_id, open_amount_usd AS original, item_type = 'credit_memo' AS is_credit
  FROM staging.legacy_open_ar
  UNION ALL
  SELECT invoice_id, invoice_amount_usd AS original, FALSE AS is_credit
  FROM mart.commission_invoices
),
applied AS (
  SELECT invoice_id, SUM(applied_amount_usd) AS applied
  FROM mart.cash_applications
  GROUP BY invoice_id
),
expected AS (
  SELECT
    s.invoice_id,
    s.is_credit,
    s.original,
    COALESCE(a.applied, 0) AS applied,
    s.original - COALESCE(a.applied, 0) AS balance
  FROM source_items AS s
  LEFT JOIN applied AS a
    ON s.invoice_id = a.invoice_id
),
result AS (
  SELECT
    COUNT(o.invoice_id) AS items,
    COUNTIF(o.open_balance_usd IS DISTINCT FROM o.original_amount_usd - o.applied_amount_usd
      AND o.invoice_id IS NOT NULL) AS bad_math,
    COUNTIF(o.invoice_id IS NOT NULL AND e.invoice_id IS NOT NULL AND (
      o.original_amount_usd != e.original OR o.applied_amount_usd != e.applied
      OR o.is_credit != e.is_credit)) AS differs_from_source,
    COUNTIF(o.invoice_id IS NULL AND e.balance != 0) AS missing,
    COUNTIF(e.invoice_id IS NULL) AS not_in_source,
    COUNTIF(NOT o.is_credit AND o.open_balance_usd < 0) AS negative_invoices,
    COUNTIF(o.is_credit) AS credit_items,
    COUNTIF(o.is_credit AND o.open_balance_usd >= 0) AS bad_credits
  FROM mart.ar_open_items AS o
  FULL OUTER JOIN expected AS e
    ON o.invoice_id = e.invoice_id
)
SELECT
  '5. Open = original - applied, no negative invoices' AS check_name,
  IF(items > 0 AND bad_math + differs_from_source + missing + not_in_source
    + negative_invoices + bad_credits = 0, 'PASS', 'FAIL') AS status,
  FORMAT("%'d items: %'d wrong balance, %'d differ from source, %'d missing, %'d not in source, %'d negative invoices; %'d credit memos",
    items, bad_math, differs_from_source, missing, not_in_source, negative_invoices, credit_items) AS details
FROM result;
