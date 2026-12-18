-- Purpose: Compare simulated receipts to the Step 5 payment rules.
-- Inputs:  staging.bank_receipts, mart.cash_applications, mart.unapplied_cash,
--          mart.commission_invoices, staging.legacy_open_ar, raw.hotel_partners
-- Outputs: one row per measure
-- Notes:   Timing and short-pay rows use applied receipts on the new commission invoices, since
--          legacy items that were already overdue have their dates moved into the window.

WITH commission_cash AS (
  SELECT
    p.pay_profile,
    i.invoice_id,
    i.invoice_amount_usd,
    a.applied_amount_usd,
    DATE_DIFF(a.receipt_date, i.due_date, DAY) AS days_late
  FROM mart.cash_applications AS a
  INNER JOIN mart.commission_invoices AS i ON a.invoice_id = i.invoice_id
  INNER JOIN raw.hotel_partners AS p ON i.partner_id = p.partner_id
),
legacy AS (
  SELECT
    l.invoice_id,
    l.item_type,
    l.notes,
    DATE_DIFF(DATE '2026-08-31', l.due_date, DAY) > 120 AS over_120,
    COALESCE(SUM(a.applied_amount_usd), 0) AS applied,
    MIN(a.receipt_date) AS first_receipt
  FROM staging.legacy_open_ar AS l
  LEFT JOIN mart.cash_applications AS a ON l.invoice_id = a.invoice_id
  GROUP BY l.invoice_id, l.item_type, l.notes, over_120
)
SELECT 1 AS sort_no, 'Receipts with no reference' AS measure,
  FORMAT("%d of %'d (%.2f%%)", COUNTIF(invoice_reference IS NULL), COUNT(*),
    100 * COUNTIF(invoice_reference IS NULL) / COUNT(*)) AS value
FROM staging.bank_receipts
UNION ALL
SELECT 2, CONCAT('Applied to ', item_source, ' items'),
  FORMAT("%'d applications, $%'.2f", COUNT(*), SUM(applied_amount_usd))
FROM mart.cash_applications GROUP BY item_source
UNION ALL
SELECT 3, CONCAT('Unapplied: ', reason),
  FORMAT("%d receipts, $%'.2f; %d with a suggestion worth $%'.2f; %d distinct suggested invoices",
    COUNT(*), SUM(unapplied_amount_usd), COUNT(suggested_invoice_id),
    SUM(IF(suggested_invoice_id IS NOT NULL, unapplied_amount_usd, 0)),
    COUNT(DISTINCT suggested_invoice_id))
FROM mart.unapplied_cash GROUP BY reason
UNION ALL
SELECT 4, CONCAT('Timing, ', pay_profile, IF(pay_profile = 'late', IF(days_late <= 0, ' (first half)', ' (rest)'), '')),
  FORMAT("%d receipts, %d to %d days from due date, %.1f%% to %.1f%% of invoice",
    COUNT(*), MIN(days_late), MAX(days_late),
    100 * MIN(applied_amount_usd / invoice_amount_usd),
    100 * MAX(applied_amount_usd / invoice_amount_usd))
FROM commission_cash GROUP BY 2
UNION ALL
SELECT 5, 'Legacy invoices over 120 days past due at Aug 31',
  FORMAT("%d items, %d with no cash applied", COUNT(*), COUNTIF(applied = 0))
FROM legacy WHERE over_120 AND item_type = 'invoice'
UNION ALL
SELECT 6, 'Legacy "Paid 9/2 - not posted"',
  FORMAT("%d items, %d with cash applied on Sep 2", COUNT(*), COUNTIF(first_receipt = DATE '2026-09-02'))
FROM legacy WHERE notes = 'Paid 9/2 - not posted'
UNION ALL
SELECT 7, 'Legacy credit memos',
  FORMAT("%d items, $%'.2f applied", COUNT(*), SUM(applied))
FROM legacy WHERE item_type = 'credit_memo'
ORDER BY sort_no, measure;
