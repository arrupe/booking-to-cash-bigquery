-- My own verification of the numbers in the November month-end summary,
-- written and run by me in the BigQuery console. Rebuilds them from source
-- tables verified in earlier steps, without using Claude's AR tables or reports.
-- Run date: 2026-12-18

-- A. Aging buckets as of 2026-11-30.
--    Open balance = invoice amount - receipts that reference it.
--    Expected: Current 815 / $435,317,630.01; 1-30 101 / $37,537,282.82;
--    31-60 114 / $33,738,408.37; 61-90 61 / $6,112,197.43;
--    91-120 11 / $1,807,389.48; Over 120 26 / $2,145,122.37;
--    Credit memos 12 / -$314,994.61.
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
),
open_items AS (
  SELECT
    i.partner_id,
    i.amount - COALESCE(p.paid, 0) AS open_balance,
    DATE_DIFF(DATE '2026-11-30', i.due_date, DAY) AS days_past_due
  FROM items AS i
  LEFT JOIN paid AS p ON p.invoice_id = i.invoice_id
  WHERE i.amount - COALESCE(p.paid, 0) != 0
)
SELECT
  CASE
    WHEN open_balance < 0 THEN '7 Credit memos'
    WHEN days_past_due <= 0 THEN '1 Current'
    WHEN days_past_due <= 30 THEN '2 1-30'
    WHEN days_past_due <= 60 THEN '3 31-60'
    WHEN days_past_due <= 90 THEN '4 61-90'
    WHEN days_past_due <= 120 THEN '5 91-120'
    ELSE '6 Over 120'
  END AS bucket,
  COUNT(*) AS items,
  SUM(open_balance) AS amount
FROM open_items
GROUP BY bucket
ORDER BY bucket;

-- B. Past due by hotel group, and the top 10's share.
--    Expected: 215 hotel groups, $81,340,400.47 past due, top 10 = 35.5%.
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
),
group_past_due AS (
  SELECT i.partner_id, SUM(i.amount - COALESCE(p.paid, 0)) AS past_due
  FROM items AS i
  LEFT JOIN paid AS p ON p.invoice_id = i.invoice_id
  WHERE i.due_date < DATE '2026-11-30'
    AND i.amount - COALESCE(p.paid, 0) > 0
  GROUP BY i.partner_id
)
SELECT
  COUNT(*) AS hotel_groups,
  SUM(g.past_due) AS total_past_due,
  ROUND(100 * SUM(IF(g.rnk <= 10, g.past_due, 0)) / SUM(g.past_due), 1) AS top10_pct
FROM (
  SELECT d.past_due, ROW_NUMBER() OVER (ORDER BY d.past_due DESC) AS rnk
  FROM group_past_due AS d
) AS g;

-- C. Hotel groups whose unapplied cash covers their whole past-due balance
--    (the "Match cash first" group).
--    Expected: 24 hotel groups, $11,429,198.55 of past due.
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
),
past_due AS (
  SELECT i.partner_id, SUM(i.amount - COALESCE(p.paid, 0)) AS past_due
  FROM items AS i
  LEFT JOIN paid AS p ON p.invoice_id = i.invoice_id
  WHERE i.due_date < DATE '2026-11-30'
    AND i.amount - COALESCE(p.paid, 0) > 0
  GROUP BY i.partner_id
),
unapplied AS (
  SELECT partner_id, SUM(amount) AS unapplied
  FROM `adroit-petal-473200-g7.raw.bank_receipts`
  WHERE COALESCE(invoice_reference, '') = ''
  GROUP BY partner_id
)
SELECT
  COUNT(*) AS hotel_groups_covered,
  SUM(pd.past_due) AS past_due_covered
FROM past_due AS pd
JOIN unapplied AS u ON u.partner_id = pd.partner_id
WHERE u.unapplied >= pd.past_due;