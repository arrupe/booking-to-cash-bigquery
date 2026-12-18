-- My own verification of Step 6, written and run by me in the BigQuery console.
-- Rebuilds the AR rollforward in one query from three source tables I verified
-- in earlier steps, without using Claude's AR tables.
-- Run date: 2026-12-18

-- Closing AR = opening AR (legacy, Step 3) + commission billed (Step 4)
--              - cash applied (receipts with an invoice reference, Step 5).
-- Result:
--   opening     $322,776,267.95
--   billed      $823,923,677.79
--   applied     $630,356,909.87
--   closing_ar  $516,343,035.87  = Claude's November closing AR, exactly.
-- Less unapplied cash of $18,452,218.54, net AR is $497,890,817.33.
SELECT
  opening, billed, applied,
  opening + billed - applied AS closing_ar
FROM (
  SELECT
    (SELECT SUM(open_amount_usd) FROM `adroit-petal-473200-g7.staging.legacy_open_ar`) AS opening,
    (SELECT SUM(commission_usd) FROM `adroit-petal-473200-g7.mart.commission_invoice_lines`) AS billed,
    (SELECT SUM(amount) FROM `adroit-petal-473200-g7.raw.bank_receipts`
      WHERE COALESCE(invoice_reference, '') != '') AS applied
);