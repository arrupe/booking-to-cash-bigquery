-- Purpose: Generate the synthetic partner master, 500 hotel partners.
-- Inputs:  none (values come from FARM_FINGERPRINT on partner_id, so rebuilds are identical)
-- Outputs: raw.hotel_partners, one row per partner
-- Notes:   Terms and pay profile are assigned by ranking partners on a hash, so the
--          mix is exact: terms 100/300/100, profiles 250/125/75/50.

CREATE OR REPLACE TABLE raw.hotel_partners
CLUSTER BY partner_id
AS
WITH partners AS (
  SELECT
    n,
    CONCAT('H', FORMAT('%04d', n)) AS partner_id
  FROM UNNEST(GENERATE_ARRAY(1, 500)) AS n
),
hashed AS (
  SELECT
    n,
    partner_id,
    ABS(MOD(FARM_FINGERPRINT(CONCAT('commission_rate|', partner_id)), 17)) AS rate_step,
    ROW_NUMBER() OVER (
      ORDER BY FARM_FINGERPRINT(CONCAT('payment_terms|', partner_id)), partner_id
    ) AS terms_rank,
    ROW_NUMBER() OVER (
      ORDER BY FARM_FINGERPRINT(CONCAT('pay_profile|', partner_id)), partner_id
    ) AS profile_rank
  FROM partners
)
SELECT
  partner_id,
  CONCAT('Hotel Partner ', FORMAT('%04d', n)) AS partner_name,
  -- 10.0% to 18.0% in steps of 0.5%
  NUMERIC '0.10' + rate_step * NUMERIC '0.005' AS commission_rate,
  CASE
    WHEN terms_rank <= 100 THEN 15
    WHEN terms_rank <= 400 THEN 30
    ELSE 45
  END AS payment_terms_days,
  CASE
    WHEN profile_rank <= 250 THEN 'prompt'
    WHEN profile_rank <= 375 THEN 'slow'
    WHEN profile_rank <= 450 THEN 'late'
    ELSE 'dispute'
  END AS pay_profile
FROM hashed;
