-- Purpose: Type the legacy open AR items, one row per open item as of 2026-08-31.
-- Inputs:  raw.legacy_open_ar (loaded by scripts/load_legacy_ar.sh, all columns text)
-- Outputs: staging.legacy_open_ar
-- Notes:   CAST is used on purpose instead of SAFE_CAST, so a bad value stops the build.
--          Due dates come from the file (30-day terms), not from the partner master.
--          Credit memos have negative amounts.

CREATE OR REPLACE TABLE staging.legacy_open_ar
CLUSTER BY partner_id
AS
SELECT
  invoice_id,
  partner_id,
  partner_name,
  item_type,
  CAST(invoice_date AS DATE) AS invoice_date,
  CAST(due_date AS DATE) AS due_date,
  CAST(original_amount_usd AS NUMERIC) AS original_amount_usd,
  CAST(open_amount_usd AS NUMERIC) AS open_amount_usd,
  NULLIF(notes, '') AS notes,
  CAST(source_row AS INT64) AS source_row
FROM raw.legacy_open_ar;
