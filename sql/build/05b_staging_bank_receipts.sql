-- Purpose: Clean bank receipts for cash application.
-- Inputs:  raw.bank_receipts
-- Outputs: staging.bank_receipts, one row per receipt
-- Notes:   Blank references become NULL, so "no reference" is tested one way downstream.

CREATE OR REPLACE TABLE staging.bank_receipts
CLUSTER BY partner_id
AS
SELECT
  receipt_id,
  partner_id,
  receipt_date,
  CAST(amount AS NUMERIC) AS amount_usd,
  NULLIF(UPPER(TRIM(invoice_reference)), '') AS invoice_reference
FROM raw.bank_receipts;
