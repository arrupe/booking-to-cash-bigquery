-- Purpose: Compare the booking mix and partner concentration to the Step 2 spec.
-- Inputs:  raw.bookings (guest_email is never read)
-- Outputs: query result only, one row per measure
-- Notes:   PASS means within 1 percentage point of the spec.

WITH by_partner AS (
  SELECT
    partner_id,
    COUNT(*) AS bookings,
    COUNTIF(business_model = 'agency') AS agency,
    COUNTIF(business_model = 'merchant') AS merchant,
    COUNTIF(status = 'confirmed') AS confirmed,
    COUNTIF(status = 'cancelled') AS cancelled,
    COUNTIF(status = 'no_show') AS no_show
  FROM raw.bookings
  GROUP BY partner_id
),
ranked AS (
  SELECT
    bookings, agency, merchant, confirmed, cancelled, no_show,
    ROW_NUMBER() OVER (ORDER BY bookings DESC, partner_id) AS volume_rank
  FROM by_partner
),
totals AS (
  SELECT
    SUM(bookings) AS bookings,
    SUM(agency) AS agency,
    SUM(merchant) AS merchant,
    SUM(confirmed) AS confirmed,
    SUM(cancelled) AS cancelled,
    SUM(no_show) AS no_show,
    SUM(IF(volume_rank <= 50, bookings, 0)) AS top_50
  FROM ranked
),
measures AS (
  SELECT
    m.sort_no, m.measure, m.bookings, m.spec_pct,
    100 * m.bookings / t.bookings AS actual_pct
  FROM totals AS t
  CROSS JOIN UNNEST([
    STRUCT(1 AS sort_no, 'business_model: agency' AS measure, t.agency AS bookings, 62 AS spec_pct),
    STRUCT(2, 'business_model: merchant', t.merchant, 38),
    STRUCT(3, 'status: confirmed', t.confirmed, 86),
    STRUCT(4, 'status: cancelled', t.cancelled, 12),
    STRUCT(5, 'status: no_show', t.no_show, 2),
    STRUCT(6, 'top 50 partners by volume', t.top_50, 50)
  ]) AS m
)
SELECT
  measure,
  bookings,
  spec_pct,
  ROUND(actual_pct, 3) AS actual_pct,
  ROUND(actual_pct - spec_pct, 3) AS diff_pts,
  IF(ABS(actual_pct - spec_pct) <= 1, 'PASS', 'FAIL') AS result
FROM measures
ORDER BY sort_no;
