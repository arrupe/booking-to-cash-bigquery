#!/bin/bash
# Purpose: run the Step 8 reports, save each result as a CSV, then check the CSVs.
# Inputs:  sql/reports/08_*.sql
# Outputs: outputs/*.csv
# Run:     bash scripts/run_reports.sh
# bq returns only 100 rows by default, so --max_rows is set well above the 500 partners.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p outputs
for name in dso_november dso_trend unapplied_cash collections_worklist; do
  temp="$(mktemp)"
  bq --quiet query --format=csv --max_rows=10000 < "sql/reports/08_${name}.sql" > "$temp"
  grep -v '^$' "$temp" > "outputs/${name}.csv"
  rm -f "$temp"
  echo "outputs/${name}.csv: $(($(wc -l < "outputs/${name}.csv") - 1)) rows"
done
.venv/bin/python scripts/check_reports.py
