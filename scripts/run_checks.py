"""Run every control check and save the results to outputs/check_results.csv.

Purpose: one file with the PASS or FAIL of each control, for the month-end summary.
Inputs:  sql/checks/02 to 06, sql/tests/07_1 to 07_7, scripts/check_reports.py
Output:  outputs/check_results.csv (area, check_name, status, details, source_file)
Run:     .venv/bin/python scripts/run_checks.py
Notes:   The planted-error rows run on the test copy, where row-level checks are meant to FAIL.
         Exit code 1 if a real control fails or the planted-error test does not behave.
"""
import csv
import io
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
REAL = [("Source data", ["sql/checks/02_sources.sql"]),
        ("Legacy AR load", ["sql/checks/03_legacy_ar.sql"]),
        ("Billing", sorted(str(p.relative_to(ROOT)) for p in (ROOT / "sql/checks").glob("04_[1-6]_*.sql"))),
        ("Cash application", sorted(str(p.relative_to(ROOT)) for p in (ROOT / "sql/checks").glob("05_[1-4]_*.sql"))),
        ("AR and aging", sorted(str(p.relative_to(ROOT)) for p in (ROOT / "sql/checks").glob("06_[1-5]_*.sql")))]
PLANTED = sorted(str(p.relative_to(ROOT)) for p in (ROOT / "sql/tests").glob("07_[1-7]_*.sql"))


def run(job):
    area, path = job
    result = subprocess.run(["bq", "--quiet", "query", "--nouse_cache", "--format=csv", "--max_rows=1000"],
                            input=(ROOT / path).read_text(), capture_output=True, text=True)
    if result.returncode:
        raise RuntimeError(f"{path}: {result.stdout}{result.stderr}")
    rows = []
    for row in csv.DictReader(io.StringIO(result.stdout.strip())):
        if "what_was_done" in row:
            name = f"Planted booking {row['label'] or '(none)'}: {row['what_was_done'] or 'not planted'}"
            rows.append([area, name, row["result"], f"{row['booking_id']} caught by {row['caught_by']} check", path])
        else:
            details = row.get("details") or row.get("actual")
            rows.append([area, row["check_name"], row.get("status") or row["result"], details, path])
    if not rows:
        raise RuntimeError(f"{path}: returned no rows")
    return rows


jobs = [(area, path) for area, paths in REAL for path in paths]
jobs += [("Planted-error test", path) for path in PLANTED]
with ThreadPoolExecutor(max_workers=8) as pool:
    rows = [row for result in pool.map(run, jobs) for row in result]

reports = subprocess.run([sys.executable, str(ROOT / "scripts/check_reports.py")], capture_output=True, text=True)
for line in reports.stdout.splitlines():
    status, name, details = line.split(" | ", 2)
    rows.append(["Reports", name, status, details, "scripts/check_reports.py"])

with (ROOT / "outputs" / "check_results.csv").open("w", newline="", encoding="utf-8") as handle:
    writer = csv.writer(handle, lineterminator="\n")
    writer.writerow(["area", "check_name", "status", "details", "source_file"])
    writer.writerows(rows)

failed = [r for r in rows if r[0] != "Planted-error test" and r[2] != "PASS"]
planted = [r for r in rows if r[0] == "Planted-error test"]
expected = {"2": "FAIL", "3": "FAIL", "4": "FAIL"}
surprises = [r for r in planted if (r[2] != "CAUGHT" if r[4].endswith("07_7_caught_vs_planted.sql")
                                   else r[2] != expected.get(r[1][0], "PASS"))]
areas = {}
for r in rows:
    areas.setdefault(r[0], {}).setdefault(r[2], 0)
    areas[r[0]][r[2]] += 1
for area, counts in areas.items():
    print(area, counts)
print(f"Real controls failed: {len(failed)}. Planted-error surprises: {len(surprises)}")
sys.exit(1 if failed or surprises or reports.returncode else 0)
