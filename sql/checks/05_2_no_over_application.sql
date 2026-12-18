-- Purpose: Confirm no invoice has more cash applied than its amount.
-- Inputs:  mart.cash_applications, mart.commission_invoices, staging.legacy_open_ar
-- Outputs: check_name, status, details (one row)

WITH items AS (
  SELECT invoice_id, invoice_amount_usd AS item_amount FROM mart.commission_invoices
  UNION ALL
  SELECT invoice_id, open_amount_usd AS item_amount FROM staging.legacy_open_ar
),
applied AS (
  SELECT
    invoice_id,
    SUM(applied_amount_usd) AS applied,
    COUNTIF(applied_amount_usd <= 0) AS not_positive
  FROM mart.cash_applications
  GROUP BY invoice_id
),
result AS (
  SELECT
    COUNT(*) AS invoices,
    COUNTIF(a.applied > i.item_amount) AS over_applied,
    COUNTIF(a.applied = i.item_amount) AS fully_paid,
    COUNTIF(a.applied < i.item_amount) AS partly_paid,
    SUM(a.not_positive) AS not_positive
  FROM applied AS a
  LEFT JOIN items AS i
    ON a.invoice_id = i.invoice_id
)
SELECT
  '2. No invoice over-applied' AS check_name,
  IF(invoices > 0 AND over_applied = 0 AND not_positive = 0, 'PASS', 'FAIL') AS status,
  FORMAT("%'d over-applied of %'d invoices with cash; %'d fully paid, %'d partly paid; %'d zero or negative applications",
    over_applied, invoices, fully_paid, partly_paid, not_positive) AS details
FROM result;
