-- Purpose: Confirm every application points to a real invoice for the same partner.
-- Inputs:  mart.cash_applications, mart.commission_invoices, staging.legacy_open_ar
-- Outputs: check_name, status, details (one row)
-- Notes:   Also fails cash applied to a credit memo.

WITH items AS (
  SELECT invoice_id, partner_id, 'invoice' AS item_type FROM mart.commission_invoices
  UNION ALL
  SELECT invoice_id, partner_id, item_type FROM staging.legacy_open_ar
),
result AS (
  SELECT
    COUNT(*) AS applications,
    COUNTIF(i.invoice_id IS NULL) AS no_invoice,
    COUNTIF(i.partner_id != a.partner_id) AS wrong_partner,
    COUNTIF(i.item_type = 'credit_memo') AS on_credit_memo
  FROM mart.cash_applications AS a
  LEFT JOIN items AS i
    ON a.invoice_id = i.invoice_id
)
SELECT
  '3. Every applied invoice exists' AS check_name,
  IF(applications > 0 AND no_invoice + wrong_partner + on_credit_memo = 0, 'PASS', 'FAIL') AS status,
  FORMAT("%'d applications: %'d with no invoice, %'d wrong partner, %'d on credit memos",
    applications, no_invoice, wrong_partner, on_credit_memo) AS details
FROM result;
