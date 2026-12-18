-- Purpose: Choose the bookings for the planted-error test and record what is done to each.
-- Inputs:  mart.commission_invoice_lines, staging.bookings, raw.hotel_partners (read only)
-- Outputs: checks.planted_errors, four rows (A, B, C, D), all on invoice INV-H0025-202610
-- Notes:   A and B are billed lines with the same revenue and commission. A is removed and B
--          is duplicated. C is a billed line replaced by D, a cancelled agency booking with the
--          same revenue and commission. So the line count, revenue and commission of the
--          invoice, the month and the whole table stay the same.
--          Removing C means an eligible booking is unbilled, so the missing-bookings check
--          should find both A and C.
--          Choices are ordered by FARM_FINGERPRINT, so a rebuild picks the same bookings.

CREATE OR REPLACE TABLE checks.planted_errors
AS
WITH billed AS (
  SELECT booking_id, invoice_id, partner_id, invoice_month, room_revenue_usd, commission_usd
  FROM mart.commission_invoice_lines
  WHERE partner_id = 'H0025'
    AND invoice_month = DATE '2026-10-01'
),
cancelled AS (
  SELECT
    b.booking_id,
    b.room_revenue_usd,
    ROUND(b.room_revenue_usd * p.commission_rate, 2) AS commission_usd
  FROM staging.bookings AS b
  INNER JOIN raw.hotel_partners AS p
    ON b.partner_id = p.partner_id
  WHERE b.partner_id = 'H0025'
    AND b.check_out_date BETWEEN DATE '2026-10-01' AND DATE '2026-10-31'
    AND b.business_model = 'agency'
    AND b.status = 'cancelled'
),
pair_ab AS (
  SELECT
    room_revenue_usd,
    ARRAY_AGG(booking_id ORDER BY booking_id LIMIT 2) AS ids
  FROM billed
  GROUP BY room_revenue_usd
  HAVING COUNT(*) >= 2
  ORDER BY FARM_FINGERPRINT(CONCAT('pair_ab|', MIN(booking_id)))
  LIMIT 1
),
pair_cd AS (
  SELECT c.booking_id AS c_id, d.booking_id AS d_id, d.commission_usd AS d_commission_usd
  FROM billed AS c
  INNER JOIN cancelled AS d
    ON c.room_revenue_usd = d.room_revenue_usd
    AND c.commission_usd = d.commission_usd
  WHERE c.room_revenue_usd NOT IN (SELECT room_revenue_usd FROM pair_ab)
  ORDER BY FARM_FINGERPRINT(CONCAT('pair_cd|', c.booking_id, '|', d.booking_id))
  LIMIT 1
),
picks AS (
  SELECT 'A' AS label, ids[OFFSET(0)] AS booking_id, 'removed' AS action,
    'Valid line removed' AS what_was_done, 'missing' AS expected_check
  FROM pair_ab
  UNION ALL
  SELECT 'B', ids[OFFSET(1)], 'duplicated',
    'Valid line billed a second time', 'duplicate'
  FROM pair_ab
  UNION ALL
  SELECT 'C', c_id, 'removed',
    'Valid line removed and replaced by D', 'missing'
  FROM pair_cd
  UNION ALL
  SELECT 'D', d_id, 'added',
    'Cancelled booking billed in place of C', 'ineligible'
  FROM pair_cd
)
SELECT
  k.label,
  k.booking_id,
  k.action,
  k.what_was_done,
  k.expected_check,
  CONCAT('INV-', b.partner_id, '-', FORMAT_DATE('%Y%m', b.check_out_date)) AS invoice_id,
  b.partner_id,
  DATE_TRUNC(b.check_out_date, MONTH) AS invoice_month,
  b.business_model,
  b.status AS booking_status,
  b.room_revenue_usd,
  ROUND(b.room_revenue_usd * p.commission_rate, 2) AS commission_usd
FROM picks AS k
INNER JOIN staging.bookings AS b
  ON k.booking_id = b.booking_id
INNER JOIN raw.hotel_partners AS p
  ON b.partner_id = p.partner_id;
