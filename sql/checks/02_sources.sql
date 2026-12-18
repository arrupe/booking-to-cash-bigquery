-- Purpose: Control checks on the generated source data (Step 2).
-- Inputs:  raw.hotel_partners, raw.bookings (guest_email is never read)
-- Outputs: query result only, one row per check with PASS or FAIL
-- Notes:   Mix checks allow +/- 1 percentage point around the spec.

WITH partner_stats AS (
  SELECT
    COUNT(*) AS row_count,
    COUNT(DISTINCT partner_id) AS distinct_ids,
    MIN(partner_id) AS min_id,
    MAX(partner_id) AS max_id,
    MIN(commission_rate) AS min_rate,
    MAX(commission_rate) AS max_rate,
    COUNTIF(payment_terms_days = 15) AS terms_15,
    COUNTIF(payment_terms_days = 30) AS terms_30,
    COUNTIF(payment_terms_days = 45) AS terms_45,
    COUNTIF(pay_profile = 'prompt') AS prompt_count,
    COUNTIF(pay_profile = 'slow') AS slow_count,
    COUNTIF(pay_profile = 'late') AS late_count,
    COUNTIF(pay_profile = 'dispute') AS dispute_count
  FROM raw.hotel_partners
),
daily AS (
  SELECT check_out_date, COUNT(*) AS bookings
  FROM raw.bookings
  GROUP BY check_out_date
),
daily_stats AS (
  SELECT
    COUNT(*) AS days,
    MIN(check_out_date) AS first_day,
    MAX(check_out_date) AS last_day,
    MIN(bookings) AS min_per_day,
    MAX(bookings) AS max_per_day
  FROM daily
),
booking_stats AS (
  SELECT
    COUNT(*) AS row_count,
    COUNT(DISTINCT b.booking_id) AS distinct_ids,
    COUNTIF(p.partner_id IS NULL) AS unmatched_partners,
    COUNT(DISTINCT b.partner_id) AS partners_used,
    ROUND(100 * COUNTIF(b.business_model = 'agency') / COUNT(*), 2) AS agency_pct,
    ROUND(100 * COUNTIF(b.status = 'confirmed') / COUNT(*), 2) AS confirmed_pct,
    ROUND(100 * COUNTIF(b.status = 'cancelled') / COUNT(*), 2) AS cancelled_pct,
    ROUND(100 * COUNTIF(b.status = 'no_show') / COUNT(*), 2) AS no_show_pct,
    ROUND(100 * COUNTIF(b.nights <= 3) / COUNT(*), 2) AS short_stay_pct,
    MIN(b.nights) AS min_nights,
    MAX(b.nights) AS max_nights,
    MIN(b.room_revenue_usd / b.nights) AS min_nightly,
    MAX(b.room_revenue_usd / b.nights) AS max_nightly,
    COUNTIF(
      b.booking_date IS NULL OR b.check_in_date IS NULL OR b.room_revenue_usd IS NULL
      OR DATE_DIFF(b.check_out_date, b.check_in_date, DAY) != b.nights
      OR DATE_DIFF(b.check_in_date, b.booking_date, DAY) NOT BETWEEN 0 AND 90
    ) AS bad_dates_or_nulls
  FROM raw.bookings AS b
  LEFT JOIN raw.hotel_partners AS p
    ON b.partner_id = p.partner_id
),
partner_volume AS (
  SELECT partner_id, COUNT(*) AS bookings
  FROM raw.bookings
  GROUP BY partner_id
),
ranked_volume AS (
  SELECT bookings, ROW_NUMBER() OVER (ORDER BY bookings DESC, partner_id) AS volume_rank
  FROM partner_volume
),
skew AS (
  SELECT ROUND(100 * SUM(IF(volume_rank <= 50, bookings, 0)) / SUM(bookings), 2) AS top_50_pct
  FROM ranked_volume
),
results AS (
  SELECT 1 AS check_no, 'Partners: 500 unique, H0001 to H0500' AS check_name,
    FORMAT('%d rows, %d unique, %s to %s', row_count, distinct_ids, min_id, max_id) AS actual,
    row_count = 500 AND distinct_ids = 500 AND min_id = 'H0001' AND max_id = 'H0500' AS passed
  FROM partner_stats
  UNION ALL
  SELECT 2, 'Partners: commission rate 10% to 18%',
    FORMAT('%t to %t', min_rate, max_rate),
    min_rate >= NUMERIC '0.10' AND max_rate <= NUMERIC '0.18'
  FROM partner_stats
  UNION ALL
  SELECT 3, 'Partners: terms 15/30/45 = 100/300/100',
    FORMAT('%d/%d/%d', terms_15, terms_30, terms_45),
    terms_15 = 100 AND terms_30 = 300 AND terms_45 = 100
  FROM partner_stats
  UNION ALL
  SELECT 4, 'Partners: prompt/slow/late/dispute = 250/125/75/50',
    FORMAT('%d/%d/%d/%d', prompt_count, slow_count, late_count, dispute_count),
    prompt_count = 250 AND slow_count = 125 AND late_count = 75 AND dispute_count = 50
  FROM partner_stats
  UNION ALL
  SELECT 5, 'Bookings: 200,000 on each of 91 check-out days',
    FORMAT('%d days, %t to %t, min %d, max %d', days, first_day, last_day, min_per_day, max_per_day),
    days = 91 AND first_day = DATE '2026-09-01' AND last_day = DATE '2026-11-30'
      AND min_per_day = 200000 AND max_per_day = 200000
  FROM daily_stats
  UNION ALL
  SELECT 6, 'Bookings: 18,200,000 rows, booking_id unique',
    FORMAT('%d rows, %d unique', row_count, distinct_ids),
    row_count = 18200000 AND distinct_ids = row_count
  FROM booking_stats
  UNION ALL
  SELECT 7, 'Bookings: every partner in the master, all 500 used',
    FORMAT('%d unmatched, %d used', unmatched_partners, partners_used),
    unmatched_partners = 0 AND partners_used = 500
  FROM booking_stats
  UNION ALL
  SELECT 8, 'Bookings: top 50 partners have about 50%',
    FORMAT('%t%%', top_50_pct),
    top_50_pct BETWEEN 49 AND 51
  FROM skew
  UNION ALL
  SELECT 9, 'Bookings: agency about 62%',
    FORMAT('%t%%', agency_pct),
    agency_pct BETWEEN 61 AND 63
  FROM booking_stats
  UNION ALL
  SELECT 10, 'Bookings: confirmed/cancelled/no_show about 86/12/2',
    FORMAT('%t/%t/%t', confirmed_pct, cancelled_pct, no_show_pct),
    confirmed_pct BETWEEN 85 AND 87 AND cancelled_pct BETWEEN 11 AND 13
      AND no_show_pct BETWEEN 1 AND 3
  FROM booking_stats
  UNION ALL
  SELECT 11, 'Bookings: nights 1 to 7, most stays 3 or fewer',
    FORMAT('%d to %d, %t%% are 1-3 nights', min_nights, max_nights, short_stay_pct),
    min_nights = 1 AND max_nights = 7 AND short_stay_pct > 50
  FROM booking_stats
  UNION ALL
  SELECT 12, 'Bookings: nightly rate 70 to 400',
    FORMAT('%t to %t', min_nightly, max_nightly),
    min_nightly >= 70 AND max_nightly <= 400
  FROM booking_stats
  UNION ALL
  SELECT 13, 'Bookings: dates consistent, lead time 0 to 90 days',
    FORMAT('%d bad rows', bad_dates_or_nulls),
    bad_dates_or_nulls = 0
  FROM booking_stats
)
SELECT
  check_no,
  check_name,
  actual,
  IF(passed, 'PASS', 'FAIL') AS result
FROM results
ORDER BY check_no;
