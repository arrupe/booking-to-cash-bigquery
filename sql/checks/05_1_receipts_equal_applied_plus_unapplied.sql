-- Purpose: Confirm every dollar received is either applied or unapplied.
-- Inputs:  raw.bank_receipts, staging.bank_receipts, mart.cash_applications, mart.unapplied_cash
-- Outputs: check_name, status, details (one row)
-- Notes:   Tests the total and each receipt, so offsetting errors cannot pass.

WITH raw_receipts AS (
  SELECT receipt_id, COUNT(*) AS copies, SUM(amount) AS amount
  FROM raw.bank_receipts
  GROUP BY receipt_id
),
accounted AS (
  SELECT receipt_id, SUM(applied) AS applied, SUM(unapplied) AS unapplied
  FROM (
    SELECT receipt_id, applied_amount_usd AS applied, NUMERIC '0' AS unapplied
    FROM mart.cash_applications
    UNION ALL
    SELECT receipt_id, NUMERIC '0' AS applied, unapplied_amount_usd AS unapplied
    FROM mart.unapplied_cash
  )
  GROUP BY receipt_id
),
staging_total AS (
  SELECT COUNT(*) AS receipts, SUM(amount_usd) AS amount
  FROM staging.bank_receipts
),
result AS (
  SELECT
    COUNT(r.receipt_id) AS receipts,
    COALESCE(SUM(r.amount), 0) AS received,
    COALESCE(SUM(a.applied), 0) AS applied,
    COALESCE(SUM(a.unapplied), 0) AS unapplied,
    COUNTIF(r.copies > 1) AS repeated,
    COUNTIF(r.amount IS DISTINCT FROM a.applied + a.unapplied) AS receipts_off
  FROM raw_receipts AS r
  FULL OUTER JOIN accounted AS a
    ON r.receipt_id = a.receipt_id
)
SELECT
  '1. Receipts = applied + unapplied' AS check_name,
  IF(c.receipts > 0 AND c.received = c.applied + c.unapplied AND c.receipts_off = 0
    AND c.repeated = 0 AND s.receipts = c.receipts AND s.amount = c.received,
    'PASS', 'FAIL') AS status,
  FORMAT("%'d receipts $%'.2f = applied $%'.2f + unapplied $%'.2f; difference $%'.2f; %'d receipts off",
    c.receipts, c.received, c.applied, c.unapplied,
    c.received - c.applied - c.unapplied, c.receipts_off) AS details
FROM result AS c
CROSS JOIN staging_total AS s;
