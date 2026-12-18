-- Purpose: Confirm no receipt is dated after 2026-11-30 (or before 2026-09-01).
-- Inputs:  raw.bank_receipts, mart.cash_applications, mart.unapplied_cash
-- Outputs: check_name, status, details (one row)

WITH all_dates AS (
  SELECT 'raw' AS source, receipt_date FROM raw.bank_receipts
  UNION ALL
  SELECT 'mart' AS source, receipt_date FROM mart.cash_applications
  UNION ALL
  SELECT 'mart' AS source, receipt_date FROM mart.unapplied_cash
),
result AS (
  SELECT
    COUNTIF(source = 'raw') AS receipts,
    MIN(receipt_date) AS first_date,
    MAX(receipt_date) AS last_date,
    COUNTIF(receipt_date > DATE '2026-11-30') AS too_late,
    COUNTIF(receipt_date < DATE '2026-09-01') AS too_early,
    COUNTIF(receipt_date IS NULL) AS missing
  FROM all_dates
)
SELECT
  '4. No receipt after 2026-11-30' AS check_name,
  IF(receipts > 0 AND too_late + too_early + missing = 0, 'PASS', 'FAIL') AS status,
  FORMAT("%'d receipts from %t to %t; %'d after Nov 30, %'d before Sep 1, %'d with no date",
    receipts, first_date, last_date, too_late, too_early, missing) AS details
FROM result;
