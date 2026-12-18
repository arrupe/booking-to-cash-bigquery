"""Inspect the legacy open AR export. Read-only: loads nothing, changes nothing.

Purpose: classify every row, count data quality problems, test the footer totals.
Input:   data/legacy_open_ar_2026-08-31.xlsx
Output:  printed report
Run:     .venv/bin/python scripts/inspect_legacy_ar.py
"""
import re
from collections import Counter, defaultdict
from datetime import datetime
from decimal import Decimal
from pathlib import Path

import openpyxl

PATH = Path(__file__).resolve().parent.parent / "data" / "legacy_open_ar_2026-08-31.xlsx"
AS_OF = datetime(2026, 8, 31)


def classify(row):
    a, b, c = row[0], row[1], row[2]
    if all(v is None for v in row):
        return "blank"
    if c == "Inv #":
        return "column header"
    if c is not None:
        return "data"
    if isinstance(b, str) and b.startswith("Subtotal"):
        return "subtotal"
    if b == "GRAND TOTAL":
        return "grand total"
    if isinstance(b, str) and b.startswith("Open items:"):
        return "open item count"
    if isinstance(a, str) and a.startswith("***"):
        return "end of report"
    if isinstance(a, str) and a.startswith(("LEGACY BILLING", "Open Receivables", "Run date")):
        return "page title"
    return "UNKNOWN"


def amount(value):
    if not isinstance(value, str):
        return Decimal(str(value))
    text = value.strip()
    number = Decimal(re.sub(r"[^\d.]", "", text))
    return -number if text.startswith(("(", "-")) or text.endswith("-") else number


def amount_style(value):
    if not isinstance(value, str):
        return "number"
    if "(" in value:
        return "text, negative in parentheses"
    if value.strip().endswith("-"):
        return "text, trailing minus"
    return "text, dollar sign and commas" if "$" in value else "text, other"


def to_date(value):
    if isinstance(value, datetime):
        return value
    for fmt in ("%m/%d/%Y", "%Y-%m-%d"):
        try:
            return datetime.strptime(value.strip(), fmt)
        except ValueError:
            pass
    return None


def date_style(value):
    if isinstance(value, datetime):
        return "real date"
    return "text YYYY-MM-DD" if re.match(r"\d{4}-", value) else "text M/D/YYYY"


def id_style(value):
    if value != value.strip():
        return "extra spaces"
    if re.fullmatch(r"H\d{4}", value):
        return "standard"
    if re.fullmatch(r"h\d{4}", value):
        return "lowercase h"
    if re.fullmatch(r"H-\d{4}", value):
        return "hyphen"
    if re.fullmatch(r"H\d{1,3}", value):
        return "missing leading zeros"
    return "UNKNOWN"


ws = openpyxl.load_workbook(PATH)["Open AR Detail"]
rows = [(i, list(r)) for i, r in enumerate(ws.iter_rows(values_only=True), 1)]
kinds = defaultdict(list)
for number, row in rows:
    kinds[classify(row)].append((number, row))

print("ROWS BY TYPE", len(rows))
for kind, items in kinds.items():
    shown = [n for n, _ in items] if len(items) <= 20 else f"{items[0][0]}..{items[-1][0]}"
    print(f"  {kind}: {len(items)} {shown}")

lines = []
for number, row in kinds["data"]:
    digits = re.sub(r"\D", "", row[0]).zfill(4)
    lines.append(dict(row=number, raw=row, pid="H" + digits, inv=row[2].strip(),
                      inv_date=to_date(row[3]), due=to_date(row[4]),
                      orig=amount(row[5]), open=amount(row[6]), dpd=row[7], note=row[8]))

print("\nPARTNER IDS", Counter(id_style(x["raw"][0]) for x in lines))
print("  distinct partners:", len({x["pid"] for x in lines}),
      "| outside H0001-H0500:", sum(not 1 <= int(x["pid"][1:]) <= 500 for x in lines),
      "| ID disagrees with name:", sum(x["pid"][1:] != re.sub(r"\D", "", x["raw"][1]) for x in lines),
      "| names with extra spaces:", sum(x["raw"][1] != x["raw"][1].strip() for x in lines))

print("\nDATES")
print("  invoice date", Counter(date_style(x["raw"][3]) for x in lines))
print("  due date", Counter(date_style(x["raw"][4]) for x in lines))
print("  lines with any text date:", sum(isinstance(x["raw"][3], str) or isinstance(x["raw"][4], str) for x in lines))
print("  unparsed:", sum(x["inv_date"] is None or x["due"] is None for x in lines),
      "| after as-of date:", sum(x["inv_date"] > AS_OF for x in lines),
      "| terms:", Counter((x["due"] - x["inv_date"]).days for x in lines),
      "| days past due wrong:", sum(x["dpd"] != max(0, (AS_OF - x["due"]).days) for x in lines))

print("\nAMOUNTS")
print("  original", Counter(amount_style(x["raw"][5]) for x in lines))
print("  open", Counter(amount_style(x["raw"][6]) for x in lines))
print("  lines with any text amount:", sum(isinstance(x["raw"][5], str) or isinstance(x["raw"][6], str) for x in lines))
print("  negative lines:", sum(x["open"] < 0 for x in lines), "total", sum(x["open"] for x in lines if x["open"] < 0))
print("  zero open:", [(x["row"], x["inv"], x["note"], str(x["orig"])) for x in lines if x["open"] == 0])
print("  open larger than original:", sum(abs(x["open"]) > abs(x["orig"]) for x in lines))

print("\nDUPLICATES")
groups = defaultdict(list)
for x in lines:
    groups[x["inv"]].append(x)
for inv, g in groups.items():
    if len(g) > 1:
        same = len({(x["pid"], x["inv_date"], x["due"], x["orig"], x["open"]) for x in g}) == 1
        print(f"  {inv} {g[0]['pid']} rows {[x['row'] for x in g]} open {g[0]['open']} identical={same}")

unique = [g[0] for g in groups.values()]
openitems = [x for x in unique if x["open"] != 0]
print("\nTIE-OUT (lines, original, open)")
for label, s in (("all lines", lines), ("repeats removed", unique), ("repeats and zero-open removed", openitems)):
    print(f"  {label}: {len(s)}, {sum(x['orig'] for x in s)}, {sum(x['open'] for x in s)}")
footer = kinds["grand total"][0][1]
print("  footer:", kinds["open item count"][0][1][1], footer[5], footer[6])

calc = defaultdict(lambda: [Decimal(0), Decimal(0)])
for x in unique:
    calc[x["raw"][1].strip()][0] += x["orig"]
    calc[x["raw"][1].strip()][1] += x["open"]
bad = sum(calc[r[1].replace("Subtotal ", "").strip()] != [Decimal(str(r[5])), Decimal(str(r[6]))] for _, r in kinds["subtotal"])
print("  partner subtotals that do not match after removing repeats:", bad, "of", len(kinds["subtotal"]))

print("\nNOTES (unique invoices: lines, open)")
for note in sorted({x["note"] for x in unique if x["note"]}):
    s = [x for x in unique if x["note"] == note]
    print(f"  {note}: {len(s)}, {sum(x['open'] for x in s)}, partly paid {sum(0 < x['open'] < x['orig'] for x in s)}")
print("  partly paid, all unique invoices:", sum(0 < x["open"] < x["orig"] for x in unique))
