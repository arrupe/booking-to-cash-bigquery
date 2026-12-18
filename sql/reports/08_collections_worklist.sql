-- Purpose: Collections worklist as of 2026-11-30, ranked by past-due amount.
-- Inputs:  mart.ar_open_items, mart.unapplied_cash
-- Outputs: one row per partner with a past-due invoice (saved to outputs/collections_worklist.csv)
-- Notes:   Past-due amounts are invoices only. Credit memos and unapplied cash are shown in
--          their own columns, so a collector can see them before calling.
--          Short-paid = an open invoice where money has come in and 10% or less of the billed
--          amount is left, or whose legacy note says "Short pay" or "DISPUTED". Half-paid
--          invoices are not short-paid. See 08_short_pay_analysis.sql.
--          Next action, first rule that fits:
--            unapplied cash covers the full past-due balance  Match cash first
--            short-paid invoice open  Dispute review
--            over 60 days past due    Escalate to partner manager
--            31 to 60 days            Call
--            1 to 30 days             Reminder email
--          dispute_has_over_60 = Yes when a Dispute review partner also has a balance more than
--          60 days past due, so the older debt is not hidden. over_60_usd gives the amount.
--          pay_profile is not used, because a real collections team would not know it.

WITH invoices AS (
  SELECT
    partner_id,
    partner_name,
    open_balance_usd,
    days_past_due,
    aging_bucket,
    (open_balance_usd < invoice_face_amount_usd
      AND open_balance_usd <= invoice_face_amount_usd * NUMERIC '0.10')
      OR COALESCE(legacy_note IN ('Short pay - rate dispute', 'DISPUTED'), FALSE) AS is_short_paid
  FROM mart.ar_open_items
  WHERE NOT is_credit
),
by_partner AS (
  SELECT
    partner_id,
    MAX(partner_name) AS partner_name,
    SUM(IF(days_past_due > 0, open_balance_usd, 0)) AS past_due_usd,
    SUM(IF(aging_bucket = '1-30', open_balance_usd, 0)) AS past_due_1_30_usd,
    SUM(IF(aging_bucket = '31-60', open_balance_usd, 0)) AS past_due_31_60_usd,
    SUM(IF(aging_bucket = '61-90', open_balance_usd, 0)) AS past_due_61_90_usd,
    SUM(IF(aging_bucket = '91-120', open_balance_usd, 0)) AS past_due_91_120_usd,
    SUM(IF(aging_bucket = 'Over 120', open_balance_usd, 0)) AS past_due_over_120_usd,
    COUNTIF(days_past_due > 0) AS past_due_invoices,
    MAX(days_past_due) AS oldest_days_past_due,
    COUNTIF(is_short_paid) AS short_paid_invoices,
    SUM(IF(is_short_paid, open_balance_usd, 0)) AS short_paid_open_usd
  FROM invoices
  GROUP BY partner_id
  HAVING past_due_usd > 0
),
credits AS (
  SELECT partner_id, SUM(open_balance_usd) AS credit_memos_usd
  FROM mart.ar_open_items
  WHERE is_credit
  GROUP BY partner_id
),
unapplied AS (
  SELECT partner_id, SUM(unapplied_amount_usd) AS unapplied_cash_usd
  FROM mart.unapplied_cash
  GROUP BY partner_id
),
with_action AS (
  SELECT
    p.partner_id,
    p.partner_name,
    p.past_due_usd,
    p.past_due_1_30_usd,
    p.past_due_31_60_usd,
    p.past_due_61_90_usd,
    p.past_due_91_120_usd,
    p.past_due_over_120_usd,
    p.past_due_61_90_usd + p.past_due_91_120_usd + p.past_due_over_120_usd AS over_60_usd,
    p.past_due_invoices,
    p.oldest_days_past_due,
    p.short_paid_invoices,
    p.short_paid_open_usd,
    COALESCE(c.credit_memos_usd, 0) AS credit_memos_usd,
    -COALESCE(u.unapplied_cash_usd, 0) AS unapplied_cash_usd,
    CASE
      WHEN COALESCE(u.unapplied_cash_usd, 0) >= p.past_due_usd THEN 'Match cash first'
      WHEN p.short_paid_invoices > 0 THEN 'Dispute review'
      WHEN p.oldest_days_past_due > 60 THEN 'Escalate to partner manager'
      WHEN p.oldest_days_past_due > 30 THEN 'Call'
      WHEN p.oldest_days_past_due > 0 THEN 'Reminder email'
    END AS next_action
  FROM by_partner AS p
  LEFT JOIN credits AS c ON p.partner_id = c.partner_id
  LEFT JOIN unapplied AS u ON p.partner_id = u.partner_id
)
SELECT
  ROW_NUMBER() OVER (ORDER BY past_due_usd DESC, partner_id) AS priority_rank,
  partner_id,
  partner_name,
  past_due_usd,
  past_due_1_30_usd,
  past_due_31_60_usd,
  past_due_61_90_usd,
  past_due_91_120_usd,
  past_due_over_120_usd,
  over_60_usd,
  past_due_invoices,
  oldest_days_past_due,
  IF(short_paid_invoices > 0, 'Yes', 'No') AS has_short_paid_invoice,
  short_paid_open_usd,
  credit_memos_usd,
  unapplied_cash_usd,
  next_action,
  IF(next_action = 'Dispute review' AND over_60_usd > 0, 'Yes', 'No') AS dispute_has_over_60
FROM with_action
ORDER BY priority_rank;
