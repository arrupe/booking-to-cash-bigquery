-- Purpose: Monthly billing summary, plus a test of the invoice ID and date rules.
-- Inputs:  mart.commission_invoices, raw.hotel_partners
-- Outputs: one row per month; header_rule_errors should be 0

SELECT
  FORMAT_DATE('%Y-%m', i.invoice_month) AS invoice_month,
  COUNT(*) AS invoices,
  COUNT(DISTINCT i.partner_id) AS partners,
  SUM(i.booking_count) AS bookings,
  SUM(i.room_revenue_usd) AS room_revenue_usd,
  SUM(i.invoice_amount_usd) AS commission_usd,
  MIN(i.due_date) AS first_due_date,
  MAX(i.due_date) AS last_due_date,
  COUNTIF(
    i.invoice_id IS DISTINCT FROM CONCAT('INV-', i.partner_id, '-', FORMAT_DATE('%Y%m', i.invoice_month))
    OR i.invoice_date IS DISTINCT FROM DATE_SUB(DATE_ADD(i.invoice_month, INTERVAL 1 MONTH), INTERVAL 1 DAY)
    OR DATE_DIFF(i.due_date, i.invoice_date, DAY) IS DISTINCT FROM p.payment_terms_days
    OR i.partner_name IS DISTINCT FROM p.partner_name
  ) AS header_rule_errors
FROM mart.commission_invoices AS i
LEFT JOIN raw.hotel_partners AS p
  ON i.partner_id = p.partner_id
GROUP BY i.invoice_month
ORDER BY i.invoice_month;
