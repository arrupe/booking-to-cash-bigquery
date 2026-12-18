-- Purpose: One sample billed booking ID from each invoice month (the lowest ID, so it repeats).
-- Inputs:  mart.commission_invoice_lines
-- Outputs: one row per month

SELECT
  FORMAT_DATE('%Y-%m', invoice_month) AS month,
  MIN(booking_id) AS sample_booking_id
FROM mart.commission_invoice_lines
GROUP BY invoice_month
ORDER BY invoice_month;
