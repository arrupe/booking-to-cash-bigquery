-- Purpose: Total cash received, applied and unapplied, with suggested matches.
-- Inputs:  mart.cash_applications, mart.unapplied_cash
-- Outputs: one row
-- Notes:   Receipts are the applied and unapplied receipts combined. Step 5 check 1 ties this
--          to raw.bank_receipts.

WITH cash AS (
  SELECT receipt_id, applied_amount_usd AS applied, NUMERIC '0' AS unapplied,
    CAST(NULL AS STRING) AS suggested_invoice_id
  FROM mart.cash_applications
  UNION ALL
  SELECT receipt_id, NUMERIC '0', unapplied_amount_usd, suggested_invoice_id
  FROM mart.unapplied_cash
)
SELECT
  COUNT(DISTINCT receipt_id) AS receipts,
  FORMAT("%'.2f", SUM(applied + unapplied)) AS received_usd,
  COUNTIF(applied != 0) AS applications,
  FORMAT("%'.2f", SUM(applied)) AS applied_usd,
  COUNTIF(unapplied != 0) AS unapplied_receipts,
  FORMAT("%'.2f", SUM(unapplied)) AS unapplied_usd,
  COUNT(suggested_invoice_id) AS with_suggestion,
  FORMAT("%'.2f", SUM(IF(suggested_invoice_id IS NOT NULL, unapplied, 0))) AS suggested_usd
FROM cash;
