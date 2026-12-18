-- Purpose: Roll invoice lines up to one commission invoice per partner per month.
-- Inputs:  mart.commission_invoice_lines, raw.hotel_partners
-- Outputs: mart.commission_invoices, one row per partner per check-out month
-- Notes:   invoice_date = last day of the month.
--          due_date = invoice_date + the partner's payment_terms_days.

CREATE OR REPLACE TABLE mart.commission_invoices
CLUSTER BY partner_id
AS
WITH line_totals AS (
  SELECT
    invoice_id,
    partner_id,
    invoice_month,
    COUNT(*) AS booking_count,
    SUM(room_revenue_usd) AS room_revenue_usd,
    SUM(commission_usd) AS invoice_amount_usd
  FROM mart.commission_invoice_lines
  GROUP BY invoice_id, partner_id, invoice_month
)
SELECT
  t.invoice_id,
  t.partner_id,
  p.partner_name,
  t.invoice_month,
  LAST_DAY(t.invoice_month, MONTH) AS invoice_date,
  p.payment_terms_days,
  DATE_ADD(LAST_DAY(t.invoice_month, MONTH), INTERVAL p.payment_terms_days DAY) AS due_date,
  t.booking_count,
  t.room_revenue_usd,
  t.invoice_amount_usd
FROM line_totals AS t
LEFT JOIN raw.hotel_partners AS p
  ON t.partner_id = p.partner_id;
