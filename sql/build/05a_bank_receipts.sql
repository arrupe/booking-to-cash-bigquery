-- Purpose: Simulate bank receipts from 2026-09-01 to 2026-11-30.
-- Inputs:  mart.commission_invoices, staging.legacy_open_ar, raw.hotel_partners (pay_profile)
-- Outputs: raw.bank_receipts, one row per receipt
-- Notes:   A simulated payment needs an invoice to pay, so this raw table is built from mart.
--          Real receipts would come from the bank. Nothing in this table says which invoice
--          a receipt without a reference was meant for.
--          All draws use FARM_FINGERPRINT on invoice_id, so rebuilds are identical.
-- Payment rules (days are relative to the due date):
--          prompt   full amount, 5 days before to 5 days after
--          slow     full amount, 10 to 40 days after
--          late     45% to 55% in the 5 days up to the due date, the rest 30 to 60 days after
--          dispute  short-pays 3% to 8%, 5 days before to 5 days after
-- Legacy:  Items noted "Paid 9/2 - not posted" are paid in full on 2026-09-02.
--          One third of items over 120 days past due at 2026-08-31 are never paid.
--          If the rule gives a date before 2026-09-01, the item was still open on Aug 31, so
--          payment moves to 0 to 60 days after Sep 1 (late: the rest 30 to 60 days after that).
--          Credit memos are never paid.

CREATE OR REPLACE TABLE raw.bank_receipts
CLUSTER BY partner_id
AS
WITH payable_items AS (
  SELECT
    invoice_id,
    partner_id,
    due_date,
    invoice_amount_usd AS amount,
    FALSE AS paid_sep_2,
    FALSE AS over_120
  FROM mart.commission_invoices
  UNION ALL
  SELECT
    invoice_id,
    partner_id,
    due_date,
    open_amount_usd AS amount,
    COALESCE(notes = 'Paid 9/2 - not posted', FALSE) AS paid_sep_2,
    DATE_DIFF(DATE '2026-08-31', due_date, DAY) > 120 AS over_120
  FROM staging.legacy_open_ar
  WHERE item_type = 'invoice'
),
never_paid AS (
  SELECT invoice_id
  FROM payable_items
  WHERE over_120 AND NOT paid_sep_2
  QUALIFY ROW_NUMBER() OVER (
    ORDER BY FARM_FINGERPRINT(CONCAT('never_paid|', invoice_id)), invoice_id
  ) <= ROUND(COUNT(*) OVER () / 3)
),
draws AS (
  SELECT
    i.invoice_id,
    i.partner_id,
    i.due_date,
    i.amount,
    i.paid_sep_2,
    p.pay_profile,
    CASE p.pay_profile
      WHEN 'slow' THEN 10 + ABS(MOD(FARM_FINGERPRINT(CONCAT('slow_days|', i.invoice_id)), 31))
      WHEN 'late' THEN -ABS(MOD(FARM_FINGERPRINT(CONCAT('late_first_days|', i.invoice_id)), 6))
      ELSE ABS(MOD(FARM_FINGERPRINT(CONCAT('on_time_days|', i.invoice_id)), 11)) - 5
    END AS first_lag,
    30 + ABS(MOD(FARM_FINGERPRINT(CONCAT('late_second_days|', i.invoice_id)), 31)) AS second_lag,
    ABS(MOD(FARM_FINGERPRINT(CONCAT('catch_up_days|', i.invoice_id)), 61)) AS catch_up_days,
    CAST(450 + ABS(MOD(FARM_FINGERPRINT(CONCAT('late_share|', i.invoice_id)), 101)) AS NUMERIC)
      / 1000 AS late_first_share,
    CAST(30 + ABS(MOD(FARM_FINGERPRINT(CONCAT('short_pay|', i.invoice_id)), 51)) AS NUMERIC)
      / 1000 AS short_pay_share
  FROM payable_items AS i
  INNER JOIN raw.hotel_partners AS p
    ON i.partner_id = p.partner_id
  LEFT JOIN never_paid AS n
    ON i.invoice_id = n.invoice_id
  WHERE n.invoice_id IS NULL
),
first_dates AS (
  SELECT
    invoice_id, partner_id, due_date, amount, paid_sep_2, pay_profile,
    second_lag, late_first_share, short_pay_share,
    DATE_ADD(due_date, INTERVAL first_lag DAY) < DATE '2026-09-01' AS is_catch_up,
    CASE
      WHEN paid_sep_2 THEN DATE '2026-09-02'
      WHEN DATE_ADD(due_date, INTERVAL first_lag DAY) < DATE '2026-09-01'
        THEN DATE_ADD(DATE '2026-09-01', INTERVAL catch_up_days DAY)
      ELSE DATE_ADD(due_date, INTERVAL first_lag DAY)
    END AS first_date,
    CASE
      WHEN paid_sep_2 THEN amount
      WHEN pay_profile = 'late' THEN ROUND(amount * late_first_share, 2)
      WHEN pay_profile = 'dispute' THEN amount - ROUND(amount * short_pay_share, 2)
      ELSE amount
    END AS first_amount
  FROM draws
),
payments AS (
  SELECT invoice_id, partner_id, 1 AS installment, first_date AS receipt_date, first_amount AS amount
  FROM first_dates
  UNION ALL
  SELECT
    invoice_id,
    partner_id,
    2 AS installment,
    DATE_ADD(IF(is_catch_up, first_date, due_date), INTERVAL second_lag DAY) AS receipt_date,
    amount - first_amount AS amount
  FROM first_dates
  WHERE pay_profile = 'late' AND NOT paid_sep_2
),
received AS (
  SELECT
    partner_id,
    receipt_date,
    amount,
    invoice_id,
    FARM_FINGERPRINT(CONCAT('receipt|', invoice_id, '|', CAST(installment AS STRING))) AS receipt_hash,
    ABS(MOD(FARM_FINGERPRINT(
      CONCAT('no_reference|', invoice_id, '|', CAST(installment AS STRING))), 1000)) < 30 AS no_reference
  FROM payments
  WHERE amount > 0
    AND receipt_date BETWEEN DATE '2026-09-01' AND DATE '2026-11-30'
)
SELECT
  CONCAT('RCT-', FORMAT('%06d', ROW_NUMBER() OVER (ORDER BY receipt_date, receipt_hash))) AS receipt_id,
  partner_id,
  receipt_date,
  amount,
  IF(no_reference, NULL, invoice_id) AS invoice_reference
FROM received;
