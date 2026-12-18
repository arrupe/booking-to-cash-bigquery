#!/bin/bash
# Purpose: clean the legacy AR export and load it to raw.legacy_open_ar.
# Input:   data/legacy_open_ar_2026-08-31.xlsx
# Output:  data/clean/legacy_open_ar.csv, raw.legacy_open_ar (replaced, all columns text)
# Run:     bash scripts/load_legacy_ar.sh
# The cleaner exits with an error if totals do not match the footer, which stops the load.
set -euo pipefail
cd "$(dirname "$0")/.."

.venv/bin/python scripts/clean_legacy_ar.py

bq --quiet load --replace --source_format=CSV --skip_leading_rows=1 \
  raw.legacy_open_ar data/clean/legacy_open_ar.csv \
  invoice_id:STRING,partner_id:STRING,partner_name:STRING,item_type:STRING,invoice_date:STRING,due_date:STRING,original_amount_usd:STRING,open_amount_usd:STRING,notes:STRING,source_row:STRING
