-- Purpose: Control checks on the legacy AR load (Step 3).
-- Inputs:  raw.legacy_open_ar, staging.legacy_open_ar, raw.hotel_partners
-- Outputs: query result only, one row per check with PASS or FAIL
-- Notes:   Control totals are typed in from the Excel footer (rows 1749 and 1750),
--          so they do not depend on the cleaning script.

WITH footer AS (
  SELECT
    708 AS item_count,
    NUMERIC '374481926.15' AS original_total,
    NUMERIC '322776267.95' AS open_total
),
raw_stats AS (
  SELECT
    COUNT(*) AS item_count,
    SUM(CAST(original_amount_usd AS NUMERIC)) AS original_total,
    SUM(CAST(open_amount_usd AS NUMERIC)) AS open_total
  FROM raw.legacy_open_ar
),
staging_stats AS (
  SELECT
    COUNT(*) AS item_count,
    COUNT(DISTINCT s.invoice_id) AS distinct_items,
    SUM(s.original_amount_usd) AS original_total,
    SUM(s.open_amount_usd) AS open_total,
    COUNT(DISTINCT s.partner_id) AS partners,
    COUNTIF(p.partner_id IS NULL) AS unmatched_partners,
    COUNTIF(p.partner_name IS DISTINCT FROM s.partner_name) AS name_mismatches,
    COUNTIF(NOT REGEXP_CONTAINS(s.partner_id, r'^H\d{4}$')) AS bad_id_format,
    COUNTIF(s.invoice_date IS NULL OR s.due_date IS NULL
      OR s.original_amount_usd IS NULL OR s.open_amount_usd IS NULL) AS null_values,
    COUNTIF(s.open_amount_usd = 0) AS zero_items,
    COUNTIF(s.invoice_date > DATE '2026-08-31' OR s.due_date < s.invoice_date) AS bad_dates,
    COUNTIF((s.item_type = 'credit_memo') != (s.open_amount_usd < 0)
      OR (s.item_type = 'credit_memo') != STARTS_WITH(s.invoice_id, 'CM-')) AS bad_signs,
    COUNTIF(s.item_type = 'credit_memo') AS credit_memos,
    SUM(IF(s.item_type = 'credit_memo', s.open_amount_usd, 0)) AS credit_total
  FROM staging.legacy_open_ar AS s
  LEFT JOIN raw.hotel_partners AS p
    ON s.partner_id = p.partner_id
),
results AS (
  SELECT 1 AS check_no, 'raw: item count = footer' AS check_name,
    CAST(f.item_count AS STRING) AS expected, CAST(r.item_count AS STRING) AS actual,
    r.item_count = f.item_count AS passed
  FROM raw_stats AS r CROSS JOIN footer AS f
  UNION ALL
  SELECT 2, 'raw: open total = footer',
    CAST(f.open_total AS STRING), CAST(r.open_total AS STRING), r.open_total = f.open_total
  FROM raw_stats AS r CROSS JOIN footer AS f
  UNION ALL
  SELECT 3, 'raw: original total = footer',
    CAST(f.original_total AS STRING), CAST(r.original_total AS STRING), r.original_total = f.original_total
  FROM raw_stats AS r CROSS JOIN footer AS f
  UNION ALL
  SELECT 4, 'staging: item count = footer',
    CAST(f.item_count AS STRING), CAST(s.item_count AS STRING), s.item_count = f.item_count
  FROM staging_stats AS s CROSS JOIN footer AS f
  UNION ALL
  SELECT 5, 'staging: open total = footer',
    CAST(f.open_total AS STRING), CAST(s.open_total AS STRING), s.open_total = f.open_total
  FROM staging_stats AS s CROSS JOIN footer AS f
  UNION ALL
  SELECT 6, 'staging: original total = footer',
    CAST(f.original_total AS STRING), CAST(s.original_total AS STRING), s.original_total = f.original_total
  FROM staging_stats AS s CROSS JOIN footer AS f
  UNION ALL
  SELECT 7, 'staging: no duplicate items', '708 unique', FORMAT('%d unique', distinct_items),
    distinct_items = item_count AND distinct_items = 708
  FROM staging_stats
  UNION ALL
  SELECT 8, 'staging: partner IDs not in the master', '0',
    FORMAT('%d (%d partners checked)', unmatched_partners, partners), unmatched_partners = 0
  FROM staging_stats
  UNION ALL
  SELECT 9, 'staging: partner names differ from the master', '0',
    CAST(name_mismatches AS STRING), name_mismatches = 0
  FROM staging_stats
  UNION ALL
  SELECT 10, 'staging: partner IDs not in H0000 format', '0',
    CAST(bad_id_format AS STRING), bad_id_format = 0
  FROM staging_stats
  UNION ALL
  SELECT 11, 'staging: missing dates or amounts', '0', CAST(null_values AS STRING), null_values = 0
  FROM staging_stats
  UNION ALL
  SELECT 12, 'staging: zero-balance items', '0', CAST(zero_items AS STRING), zero_items = 0
  FROM staging_stats
  UNION ALL
  SELECT 13, 'staging: invoice after Aug 31, or due before invoice', '0',
    CAST(bad_dates AS STRING), bad_dates = 0
  FROM staging_stats
  UNION ALL
  SELECT 14, 'staging: sign, item type or CM- prefix disagree', '0',
    CAST(bad_signs AS STRING), bad_signs = 0
  FROM staging_stats
  UNION ALL
  SELECT 15, 'staging: credit memos', '12 totaling -314994.61',
    FORMAT('%d totaling %t', credit_memos, credit_total),
    credit_memos = 12 AND credit_total = NUMERIC '-314994.61'
  FROM staging_stats
)
SELECT
  check_no,
  check_name,
  expected,
  actual,
  IF(passed, 'PASS', 'FAIL') AS result
FROM results
ORDER BY check_no;
