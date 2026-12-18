-- Purpose: Show how much is left on partly paid open invoices, to define "short-paid".
-- Inputs:  mart.ar_open_items
-- Outputs: one row per source, legacy note and share of the invoice still open
-- Notes:   Share left = open balance / amount first billed. Uses only what a collections team
--          could see. It does not use pay_profile.

WITH partly_paid AS (
  SELECT
    item_source,
    COALESCE(legacy_note, '(none)') AS legacy_note,
    applied_amount_usd > 0 AS paid_since_aug_31,
    days_past_due,
    open_balance_usd,
    100 * open_balance_usd / invoice_face_amount_usd AS pct_left
  FROM mart.ar_open_items
  WHERE NOT is_credit
    AND open_balance_usd < invoice_face_amount_usd
)
SELECT
  item_source,
  legacy_note,
  paid_since_aug_31,
  CASE
    WHEN pct_left <= 10 THEN 'a. up to 10%'
    WHEN pct_left <= 40 THEN 'b. 10% to 40%'
    WHEN pct_left <= 60 THEN 'c. 40% to 60%'
    ELSE 'd. over 60%'
  END AS share_left,
  COUNT(*) AS items,
  COUNTIF(days_past_due > 0) AS past_due_items,
  ROUND(MIN(pct_left), 2) AS min_pct,
  ROUND(MAX(pct_left), 2) AS max_pct,
  SUM(open_balance_usd) AS open_usd
FROM partly_paid
GROUP BY item_source, legacy_note, paid_since_aug_31, share_left
ORDER BY item_source, legacy_note, paid_since_aug_31, share_left;
