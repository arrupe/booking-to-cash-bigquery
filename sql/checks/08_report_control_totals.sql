-- Purpose: Control totals from the Step 6 tables, used to check the report CSVs.
-- Inputs:  mart.ar_aging, mart.ar_rollforward, mart.unapplied_cash, mart.ar_open_items
-- Outputs: one row per control (read by scripts/check_reports.py)

SELECT CONCAT('aging|', line_label) AS control, amount_usd AS amount FROM mart.ar_aging
UNION ALL
SELECT CONCAT('closing|', FORMAT_DATE('%Y-%m', ar_month)), closing_ar_usd FROM mart.ar_rollforward
UNION ALL
SELECT CONCAT('billed|', FORMAT_DATE('%Y-%m', ar_month)), billed_usd FROM mart.ar_rollforward
UNION ALL
SELECT 'unapplied|amount', SUM(unapplied_amount_usd) FROM mart.unapplied_cash
UNION ALL
SELECT 'unapplied|receipts', COUNT(*) FROM mart.unapplied_cash
UNION ALL
SELECT 'unapplied|suggested', COUNT(suggested_invoice_id) FROM mart.unapplied_cash
UNION ALL
SELECT CONCAT('unapplied_to_date|', FORMAT_DATE('%Y-%m', r.ar_month)), SUM(u.unapplied_amount_usd)
FROM mart.ar_rollforward AS r
INNER JOIN mart.unapplied_cash AS u ON u.receipt_date <= LAST_DAY(r.ar_month, MONTH)
GROUP BY r.ar_month
UNION ALL
SELECT 'past_due|partners', COUNT(DISTINCT partner_id)
FROM mart.ar_open_items
WHERE NOT is_credit AND days_past_due > 0;
