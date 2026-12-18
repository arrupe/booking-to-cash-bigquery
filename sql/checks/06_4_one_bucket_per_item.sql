-- Purpose: Confirm every open item is in exactly one aging bucket, and the right one.
-- Inputs:  mart.ar_open_items
-- Outputs: check_name, status, details (one row)
-- Notes:   Works from due_date and a table of day ranges, not the CASE used in the build.

WITH ranges AS (
  SELECT bucket, low, high
  FROM UNNEST([
    STRUCT('Current' AS bucket, -100000 AS low, 0 AS high),
    ('1-30', 1, 30), ('31-60', 31, 60), ('61-90', 61, 90),
    ('91-120', 91, 120), ('Over 120', 121, 100000)
  ])
),
per_row AS (
  SELECT
    i.invoice_id,
    COUNT(r.bucket) AS ranges_matched,
    COUNTIF(r.bucket = i.aging_bucket) AS label_matched
  FROM mart.ar_open_items AS i
  LEFT JOIN ranges AS r
    ON DATE_DIFF(DATE '2026-11-30', i.due_date, DAY) BETWEEN r.low AND r.high
  GROUP BY i.invoice_id
),
result AS (
  SELECT
    COUNT(*) AS items,
    COUNTIF(ranges_matched != 1) AS not_one_bucket,
    COUNTIF(label_matched != 1) AS wrong_bucket,
    (SELECT COUNT(*) FROM mart.ar_open_items) AS total_rows
  FROM per_row
)
SELECT
  '4. Every open item in exactly one bucket' AS check_name,
  IF(items > 0 AND items = total_rows AND not_one_bucket + wrong_bucket = 0, 'PASS', 'FAIL') AS status,
  FORMAT("%'d items in %'d rows; %'d not in exactly one bucket, %'d in the wrong bucket",
    items, total_rows, not_one_bucket, wrong_bucket) AS details
FROM result;
