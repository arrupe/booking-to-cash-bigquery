-- My own verification of Step 5, written and run by me in the BigQuery console.
-- These checks use the raw bank receipts and the invoices verified in Step 4,
-- so they don't depend on how Claude built the cash application.
-- Run date: 2026-12-18

-- A. The receipts themselves: count, total, date range and share with no reference.
--    Result: 1,475 receipts, $648,809,128.41, dated 2026-09-01 to 2026-11-30,
--    [no_reference] with no invoice reference (about 3%). Matched Claude's totals exactly.
SELECT
  COUNT(*) AS receipts,
  SUM(amount) AS total_received,
  MIN(receipt_date) AS first_receipt,
  MAX(receipt_date) AS last_receipt,
  COUNTIF(COALESCE(invoice_reference, '') = '') AS no_reference,
  ROUND(100 * COUNTIF(COALESCE(invoice_reference, '') = '') / COUNT(*), 2) AS pct_no_reference
FROM `adroit-petal-473200-g7.raw.bank_receipts`;

-- B. Cash ties out. Receipts with no reference are never auto-applied, so
--    receipts with a reference should equal total applied, and receipts
--    without one should equal total unapplied.
--    Result: both matched Claude's applied and unapplied totals to the cent
--    [with_reference $X, no_reference $Y].
SELECT
  SUM(IF(COALESCE(invoice_reference, '') != '', amount, 0)) AS with_reference,
  SUM(IF(COALESCE(invoice_reference, '') = '', amount, 0)) AS no_reference
FROM `adroit-petal-473200-g7.raw.bank_receipts`;

-- C. Dispute partners short-pay 3% to 8%, and the difference stays open.
--    Result: every row between 3% and 8%.
SELECT
  i.invoice_id,
  i.invoice_amount_usd,
  SUM(r.amount) AS paid,
  i.invoice_amount_usd - SUM(r.amount) AS still_open,
  ROUND(100 * (1 - SUM(r.amount) / i.invoice_amount_usd), 2) AS short_pay_pct
FROM `adroit-petal-473200-g7.mart.commission_invoices` AS i
JOIN `adroit-petal-473200-g7.raw.bank_receipts` AS r
  ON r.invoice_reference = i.invoice_id
JOIN `adroit-petal-473200-g7.raw.hotel_partners` AS p
  ON p.partner_id = i.partner_id
WHERE p.pay_profile = 'dispute'
GROUP BY i.invoice_id, i.invoice_amount_usd
ORDER BY i.invoice_id
LIMIT 20;

-- D. Payment timing by profile, for the new commission invoices.
--    Result:
--      dispute  75 receipts, avg -0.3 days, range -5 to +5  (on time, but short)
--      late    144 receipts, avg  0.9 days, range -5 to +46
--      prompt  370 receipts, avg -0.7 days, range -5 to +5
--      slow     88 receipts, avg 20.5 days, range 10 to 38
--    Late payers average under a day because most of their second payments fall
--    30 to 60 days after the due date, which is after 2026-11-30. Those balances
--    stay open and should show as past due in the Step 6 aging.
SELECT
  p.pay_profile,
  COUNT(*) AS receipts,
  ROUND(AVG(DATE_DIFF(r.receipt_date, i.due_date, DAY)), 1) AS avg_days_after_due,
  MIN(DATE_DIFF(r.receipt_date, i.due_date, DAY)) AS earliest,
  MAX(DATE_DIFF(r.receipt_date, i.due_date, DAY)) AS latest
FROM `adroit-petal-473200-g7.raw.bank_receipts` AS r
JOIN `adroit-petal-473200-g7.mart.commission_invoices` AS i
  ON r.invoice_reference = i.invoice_id
JOIN `adroit-petal-473200-g7.raw.hotel_partners` AS p
  ON p.partner_id = i.partner_id
GROUP BY p.pay_profile
ORDER BY p.pay_profile;