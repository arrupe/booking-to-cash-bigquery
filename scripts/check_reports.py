"""Check that the report CSVs in outputs/ tie to the Step 6 tables.

Purpose: read the saved CSVs themselves, so a cut-off or stale file fails.
Inputs:  outputs/*.csv, and sql/checks/08_report_control_totals.sql run in BigQuery
Output:  check_name, status, details. Exit code 1 if any check fails.
Run:     .venv/bin/python scripts/check_reports.py
"""
import csv
import io
import subprocess
import sys
from decimal import ROUND_HALF_UP, Decimal
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MONTHS = {"2026-09": 30, "2026-10": 31, "2026-11": 30}
BUCKETS = {"1-30": "past_due_1_30_usd", "31-60": "past_due_31_60_usd", "61-90": "past_due_61_90_usd",
           "91-120": "past_due_91_120_usd", "Over 120": "past_due_over_120_usd"}


def read(name):
    with (ROOT / "outputs" / name).open(newline="", encoding="utf-8") as handle:
        return list(csv.DictReader(handle))


def total(rows, column):
    return sum((Decimal(row[column]) for row in rows), Decimal(0))


def days(net_ar, billed, period):
    return (net_ar / billed * period).quantize(Decimal("0.01"), ROUND_HALF_UP)


query = (ROOT / "sql" / "checks" / "08_report_control_totals.sql").read_text()
output = subprocess.run(["bq", "--quiet", "query", "--nouse_cache", "--format=csv", "--max_rows=1000"],
                        input=query, capture_output=True, text=True)
if output.returncode:
    sys.exit(f"Control totals query failed: {output.stdout}{output.stderr}")
control = {row["control"]: Decimal(row["amount"])
           for row in csv.DictReader(io.StringIO(output.stdout.strip()))}

unapplied, worklist = read("unapplied_cash.csv"), read("collections_worklist.csv")
november, trend = read("dso_november.csv"), read("dso_trend.csv")
checks = []

amount = total(unapplied, "unapplied_amount_usd")
suggested = sum(1 for row in unapplied if row["suggested_invoice_id"])
checks.append(("1. Unapplied cash report = mart.unapplied_cash",
               amount == control["unapplied|amount"] == -control["aging|Unapplied cash"]
               and len(unapplied) == len({r["receipt_id"] for r in unapplied}) == control["unapplied|receipts"]
               and suggested == control["unapplied|suggested"],
               f"report {len(unapplied)} receipts ${amount:,}, table {control['unapplied|receipts']} "
               f"receipts ${control['unapplied|amount']:,}; {suggested} with a suggestion"))

past_due = total(worklist, "past_due_usd")
aging_past_due = sum(control[f"aging|{bucket}"] for bucket in BUCKETS)
buckets_off = [b for b, column in BUCKETS.items() if total(worklist, column) != control[f"aging|{b}"]]
checks.append(("2. Worklist past due = aging past due",
               past_due == aging_past_due and not buckets_off
               and len(worklist) == len({r["partner_id"] for r in worklist}) == control["past_due|partners"]
               and all(r["next_action"] for r in worklist),
               f"worklist {len(worklist)} partners ${past_due:,}, aging ${aging_past_due:,}; "
               f"{len(buckets_off)} of 5 buckets off"))

row = november[0]
net_ar, billed = Decimal(row["net_ar_usd"]), Decimal(row["sep_to_nov_billed_usd"])
billed_total = sum(control[f"billed|{m}"] for m in MONTHS)
checks.append(("3. November DSO inputs = aging and rollforward",
               len(november) == 1
               and net_ar == control["aging|Net AR"] == control["closing|2026-11"] - control["unapplied|amount"]
               and billed == billed_total and int(row["days_in_period"]) == 91
               and Decimal(row["dso_days"]) == days(net_ar, billed_total, 91),
               f"net AR ${net_ar:,}, billed ${billed:,}, {row['days_in_period']} days, DSO {row['dso_days']}"))

months_off = 0
for month, length in MONTHS.items():
    match = [r for r in trend if r["month_end"].startswith(month)]
    expected = control[f"closing|{month}"] - control[f"unapplied_to_date|{month}"]
    if not (len(match) == 1 and Decimal(match[0]["net_ar_usd"]) == expected
            and Decimal(match[0]["billed_usd"]) == control[f"billed|{month}"]
            and int(match[0]["days_in_month"]) == length
            and Decimal(match[0]["dso_days"]) == days(expected, control[f"billed|{month}"], length)):
        months_off += 1
checks.append(("4. DSO trend inputs = rollforward and unapplied cash",
               len(trend) == 3 and months_off == 0,
               f"{len(trend)} months, {months_off} off; DSO {', '.join(r['dso_days'] for r in trend)}"))



def expected_action(row):
    if -Decimal(row["unapplied_cash_usd"]) >= Decimal(row["past_due_usd"]):
        return "Match cash first"
    if row["has_short_paid_invoice"] == "Yes":
        return "Dispute review"
    oldest = int(row["oldest_days_past_due"])
    return ("Escalate to partner manager" if oldest > 60 else "Call" if oldest > 30 else "Reminder email")


wrong_action = sum(row["next_action"] != expected_action(row) for row in worklist)
wrong_flag = sum((row["dispute_has_over_60"] == "Yes")
                 != (row["next_action"] == "Dispute review" and int(row["oldest_days_past_due"]) > 60)
                 for row in worklist)
checks.append(("5. Worklist actions and over-60 flag follow the rules",
               len(worklist) > 0 and wrong_action == 0 and wrong_flag == 0,
               f"{len(worklist)} partners, {wrong_action} wrong actions, {wrong_flag} wrong flags"))

for name, passed, details in checks:
    print(f"{'PASS' if passed else 'FAIL'} | {name} | {details}")
sys.exit(0 if all(passed for _, passed, _ in checks) else 1)
