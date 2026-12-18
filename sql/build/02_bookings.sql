-- Purpose: Generate synthetic hotel bookings, exactly 200,000 per check-out date
--          from 2026-09-01 through 2026-11-30 (91 days, 18.2 million rows).
-- Inputs:  none (values come from FARM_FINGERPRINT on booking_id, so rebuilds are identical)
-- Outputs: raw.bookings, one row per booking
-- Notes:   guest_email is fake but treated as sensitive. Never select it downstream.
--          Partners H0001 to H0050 are the 50 biggest and get about half the bookings.
--          room_revenue_usd is the booked value, so cancelled and no-show rows have one too.
--          Production would partition by check_out_date. The sandbox expires partitions
--          after 60 days, so this table is clustered only.

CREATE OR REPLACE TABLE raw.bookings
CLUSTER BY partner_id, check_out_date
AS
WITH booking_keys AS (
  SELECT
    check_out_date,
    CONCAT('B', FORMAT_DATE('%Y%m%d', check_out_date), '-', FORMAT('%06d', n)) AS booking_id
  FROM UNNEST(GENERATE_DATE_ARRAY(DATE '2026-09-01', DATE '2026-11-30')) AS check_out_date
  CROSS JOIN UNNEST(GENERATE_ARRAY(1, 200000)) AS n
),
-- One independent hash draw per attribute. MOD runs before ABS to avoid INT64 overflow.
draws AS (
  SELECT
    booking_id,
    check_out_date,
    ABS(MOD(FARM_FINGERPRINT(CONCAT('nights|', booking_id)), 100)) AS nights_draw,
    ABS(MOD(FARM_FINGERPRINT(CONCAT('lead_days|', booking_id)), 91)) AS lead_days,
    ABS(MOD(FARM_FINGERPRINT(CONCAT('partner_tier|', booking_id)), 100)) AS tier_draw,
    FARM_FINGERPRINT(CONCAT('partner|', booking_id)) AS partner_hash,
    ABS(MOD(FARM_FINGERPRINT(CONCAT('model|', booking_id)), 100)) AS model_draw,
    ABS(MOD(FARM_FINGERPRINT(CONCAT('status|', booking_id)), 100)) AS status_draw,
    -- Nightly rate in cents, 70.00 to 400.00
    7000 + ABS(MOD(FARM_FINGERPRINT(CONCAT('nightly_rate|', booking_id)), 33001)) AS nightly_rate_cents,
    ABS(MOD(FARM_FINGERPRINT(CONCAT('guest|', booking_id)), 1000000)) AS guest_number
  FROM booking_keys
),
attributes AS (
  SELECT
    booking_id,
    check_out_date,
    lead_days,
    CASE
      WHEN nights_draw < 30 THEN 1
      WHEN nights_draw < 58 THEN 2
      WHEN nights_draw < 77 THEN 3
      WHEN nights_draw < 87 THEN 4
      WHEN nights_draw < 93 THEN 5
      WHEN nights_draw < 97 THEN 6
      ELSE 7
    END AS nights,
    CASE
      WHEN tier_draw < 50 THEN 1 + ABS(MOD(partner_hash, 50))
      ELSE 51 + ABS(MOD(partner_hash, 450))
    END AS partner_number,
    IF(model_draw < 62, 'agency', 'merchant') AS business_model,
    CASE
      WHEN status_draw < 86 THEN 'confirmed'
      WHEN status_draw < 98 THEN 'cancelled'
      ELSE 'no_show'
    END AS status,
    nightly_rate_cents,
    guest_number
  FROM draws
)
SELECT
  booking_id,
  DATE_SUB(check_out_date, INTERVAL nights + lead_days DAY) AS booking_date,
  DATE_SUB(check_out_date, INTERVAL nights DAY) AS check_in_date,
  check_out_date,
  nights,
  CONCAT('H', FORMAT('%04d', partner_number)) AS partner_id,
  business_model,
  status,
  CAST(nightly_rate_cents * nights AS NUMERIC) / 100 AS room_revenue_usd,
  CONCAT('guest', FORMAT('%06d', guest_number), '@example.com') AS guest_email
FROM attributes;
