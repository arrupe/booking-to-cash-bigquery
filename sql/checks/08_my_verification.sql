-- My own verification of Step 8, written and run by me in the BigQuery console.
-- Rebuilds the key report numbers from source tables verified in earlier steps,
-- without using Claude's report queries or AR tables.
-- Run date: 2026-12-18

-- A. November DSO from the source tables.
--    Net AR = opening AR + billed - all cash received (applied and unapplied).
--    Result: net AR $497,890,817.33, billed $823,923,677.79, DSO 55.0 days
--    (54.99 unrounded). Matched Claude's November DSO and my calculator check.
SELECT
  opening + billed - received AS net_ar,
  billed,
  ROUND((opening + billed - received) / billed * 91, 1) AS dso_days
FROM (
  SELECT
    (SELECT SUM(open_amount_usd) FROM `adroit-petal-473200-g7.staging.legacy_open_ar`) AS opening,
    (SELECT SUM(commission_usd) FROM `adroit-petal-473200-g7.mart.commission_invoice_lines`) AS billed,
    (SELECT SUM(amount) FROM `adroit-petal-473200-g7.raw.bank_receipts`) AS received
);

-- B. Unapplied cash from the raw receipts: no invoice reference.
--    Result: 36 receipts, $18,452,218.54, oldest 89 days.
--    Matched Claude's unapplied cash report.
SELECT
  COUNT(*) AS receipts,
  SUM(amount) AS unapplied_total,
  MAX(DATE_DIFF(DATE '2026-11-30', receipt_date, DAY)) AS oldest_days
FROM `adroit-petal-473200-g7.raw.bank_receipts`
WHERE COALESCE(invoice_reference, '') = '';

-- C. Past-due balance rebuilt from invoices and receipts.
--    Open balance = invoice amount - receipts that reference it. Past due = due before 2026-11-30.
--    Credit memos are excluded (they're negative, so the > 0 filter drops them).
--    Result: $81,340,400.47 across 215 partners, matching the aging and
--    Claude's collections worklist.
WITH items AS (
  SELECT invoice_id, partner_id, due_date, invoice_amount_usd AS amount
  FROM `adroit-petal-473200-g7.mart.commission_invoices`
  UNION ALL
  SELECT invoice_id, partner_id, due_date, open_amount_usd
  FROM `adroit-petal-473200-g7.staging.legacy_open_ar`
),
paid AS (
  SELECT invoice_reference AS invoice_id, SUM(amount) AS paid
  FROM `adroit-petal-473200-g7.raw.bank_receipts`
  WHERE COALESCE(invoice_reference, '') != ''
  GROUP BY invoice_reference
)
SELECT
  COUNT(DISTINCT i.partner_id) AS partners_past_due,
  SUM(i.amount - COALESCE(p.paid, 0)) AS past_due_total
FROM items AS i
LEFT JOIN paid AS p ON p.invoice_id = i.invoice_id
WHERE i.due_date < DATE '2026-11-30'
  AND i.amount - COALESCE(p.paid, 0) > 0;