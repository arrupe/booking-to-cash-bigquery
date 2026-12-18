-- My own verification of Step 4, written and run by me in the BigQuery console.
-- These checks don't rely on Claude's checks. They recompute billing straight from the raw data.
-- Run date: 2026-12-18

-- 1. Expected commission by month, calculated from the raw bookings and partner rates.
--    Result: matched the invoices to the cent for September, October and November.
SELECT
  DATE_TRUNC(b.check_out_date, MONTH) AS month,
  COUNT(*) AS eligible_bookings,
  SUM(ROUND(b.room_revenue_usd * p.commission_rate, 2)) AS expected_commission
FROM `adroit-petal-473200-g7.raw.bookings` AS b
JOIN `adroit-petal-473200-g7.raw.hotel_partners` AS p
  ON p.partner_id = b.partner_id
WHERE b.business_model = 'agency'
  AND b.status = 'confirmed'
GROUP BY month
ORDER BY month;

-- 2. Billed lines by month, counted from the line table (not the invoice headers).
--    Result: same counts and amounts as check 1.
SELECT
  invoice_month,
  COUNT(*) AS invoice_lines,
  SUM(commission_usd) AS billed_commission
FROM `adroit-petal-473200-g7.mart.commission_invoice_lines`
GROUP BY invoice_month
ORDER BY invoice_month;

-- 3. Spot check: one booking from each month, expected vs billed side by side.
--    Result: all three matched, each on the right month's invoice.
SELECT
  b.booking_id,
  b.check_out_date,
  b.room_revenue_usd,
  p.commission_rate,
  ROUND(b.room_revenue_usd * p.commission_rate, 2) AS expected_commission,
  l.commission_usd AS billed_commission,
  l.invoice_id
FROM `adroit-petal-473200-g7.raw.bookings` AS b
JOIN `adroit-petal-473200-g7.raw.hotel_partners` AS p
  ON p.partner_id = b.partner_id
JOIN `adroit-petal-473200-g7.mart.commission_invoice_lines` AS l
  ON l.booking_id = b.booking_id
WHERE b.booking_id IN ('B20260901-000001', 'B20261001-000001', 'B20261101-000004');

-- 4. Every billed line checked against the raw data.
--    Result: 9,704,383 lines checked; 0 wrong amounts, 0 wrong months, 0 wrong partners.
--    (My first version used USING (partner_id), which failed as ambiguous; switched to ON.)
SELECT
  COUNT(*) AS lines_checked,
  COUNTIF(l.commission_usd != ROUND(b.room_revenue_usd * p.commission_rate, 2)) AS amount_mismatches,
  COUNTIF(l.invoice_month != DATE_TRUNC(b.check_out_date, MONTH)) AS wrong_month,
  COUNTIF(l.partner_id != b.partner_id) AS wrong_partner
FROM `adroit-petal-473200-g7.mart.commission_invoice_lines` AS l
JOIN `adroit-petal-473200-g7.raw.bookings` AS b
  ON l.booking_id = b.booking_id
JOIN `adroit-petal-473200-g7.raw.hotel_partners` AS p
  ON p.partner_id = b.partner_id;

-- 5. Nothing billed that shouldn't be, and nothing billed twice.
--    Result: 0 ineligible, 0 duplicates. With the counts matching in check 1, nothing eligible is missing.
SELECT
  COUNTIF(b.status != 'confirmed' OR b.business_model != 'agency') AS ineligible_billed,
  COUNT(*) - COUNT(DISTINCT l.booking_id) AS duplicate_lines
FROM `adroit-petal-473200-g7.mart.commission_invoice_lines` AS l
JOIN `adroit-petal-473200-g7.raw.bookings` AS b
  ON l.booking_id = b.booking_id;

-- 6. Every invoice total equals the sum of its lines.
--    Result: 1,500 invoices, 0 mismatches.
SELECT
  COUNT(*) AS invoices,
  COUNTIF(i.invoice_amount_usd != x.line_total) AS header_mismatches
FROM `adroit-petal-473200-g7.mart.commission_invoices` AS i
JOIN (
  SELECT invoice_id, SUM(commission_usd) AS line_total
  FROM `adroit-petal-473200-g7.mart.commission_invoice_lines`
  GROUP BY invoice_id
) AS x
  ON i.invoice_id = x.invoice_id;