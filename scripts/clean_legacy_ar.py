"""Clean the legacy open AR export into one row per open item.

Purpose: drop non-data rows, repeated lines and zero-balance lines, standardize IDs, names,
         dates and amounts, and prove the result ties to the footer in the file.
Input:   data/legacy_open_ar_2026-08-31.xlsx
Output:  data/clean/legacy_open_ar.csv (written only if every check passes)
Run:     .venv/bin/python scripts/clean_legacy_ar.py

Stops with exit code 1, and writes nothing, if:
- a row, ID, date or amount is in a format it does not recognize
- lines sharing an invoice number are not exact repeats
- a partner subtotal, the grand total or the open item count does not match the file
"""
import argparse
import csv
import re
import sys
from collections import defaultdict
from datetime import datetime
from decimal import Decimal
from pathlib import Path

import openpyxl

ROOT = Path(__file__).resolve().parent.parent
HEADER = ("Partner", "Partner Name", "Inv #", "Inv Date", "Due Date",
          "Original Amt", "Open Amt", "Days Past Due", "Notes")
FIELDS = ["invoice_id", "partner_id", "partner_name", "item_type", "invoice_date", "due_date",
          "original_amount_usd", "open_amount_usd", "notes", "source_row"]


class CleanError(Exception):
    """The file cannot be cleaned safely."""


def classify(row):
    first, second, third = row[0], row[1], row[2]
    if all(v is None for v in row):
        return "blank"
    if row == HEADER:
        return "column header"
    if third is not None:
        return "data"
    if isinstance(second, str):
        if second.startswith("Subtotal "):
            return "subtotal"
        if second == "GRAND TOTAL":
            return "grand total"
        if second.startswith("Open items:"):
            return "open item count"
    if isinstance(first, str):
        if first.startswith("***"):
            return "end of report"
        if first.startswith(("LEGACY BILLING SYSTEM", "Open Receivables Detail", "Run date:")):
            return "page title"
    raise CleanError(f"unrecognized row: {row}")


def clean_partner_id(value):
    match = re.fullmatch(r"H-?(\d{1,4})", str(value).strip().upper())
    if not match:
        raise CleanError(f"unrecognized partner ID: {value!r}")
    return "H" + match.group(1).zfill(4)


def clean_date(value):
    if isinstance(value, datetime):
        return value.date()
    for fmt in ("%m/%d/%Y", "%Y-%m-%d"):
        try:
            return datetime.strptime(str(value).strip(), fmt).date()
        except ValueError:
            continue
    raise CleanError(f"unrecognized date: {value!r}")


def clean_amount(value):
    """Return a Decimal. Parentheses, a leading minus or a trailing minus mean a credit."""
    if isinstance(value, (int, float)) and not isinstance(value, bool):
        amount = Decimal(str(value))
    else:
        text = re.sub(r"[$,\s]", "", str(value))
        match = re.fullmatch(r"\((\d+(?:\.\d+)?)\)|(\d+(?:\.\d+)?)-|(-?\d+(?:\.\d+)?)", text)
        if not match:
            raise CleanError(f"unrecognized amount: {value!r}")
        credit = match.group(1) or match.group(2)
        amount = -Decimal(credit) if credit else Decimal(match.group(3))
    cents = amount.quantize(Decimal("0.01"))
    if cents != amount:
        raise CleanError(f"amount has fractions of a cent: {value!r}")
    return cents


def only(kinds, name):
    if len(kinds[name]) != 1:
        raise CleanError(f"expected one '{name}' row, found {len(kinds[name])}")
    return kinds[name][0][1]


def clean(path):
    workbook = openpyxl.load_workbook(path, data_only=True)
    kinds = defaultdict(list)
    for number, row in enumerate(workbook["Open AR Detail"].iter_rows(max_col=9, values_only=True), 1):
        try:
            kinds[classify(row)].append((number, row))
        except CleanError as error:
            raise CleanError(f"row {number}: {error}") from None

    # Standardize every line
    lines = []
    for number, row in kinds["data"]:
        try:
            line = {
                "invoice_id": row[2].strip(),
                "partner_id": clean_partner_id(row[0]),
                "partner_name": row[1].strip(),
                "invoice_date": clean_date(row[3]),
                "due_date": clean_date(row[4]),
                "original_amount_usd": clean_amount(row[5]),
                "open_amount_usd": clean_amount(row[6]),
                "notes": (row[8] or "").strip(),
            }
        except CleanError as error:
            raise CleanError(f"row {number}: {error}") from None
        line["item_type"] = "credit_memo" if line["open_amount_usd"] < 0 else "invoice"
        lines.append((number, line))

    # Drop repeats, but only when every cleaned field is identical
    seen, repeats = {}, []
    for number, line in lines:
        first = seen.setdefault(line["invoice_id"], (number, line))
        if first[0] == number:
            continue
        if first[1] != line:
            raise CleanError(f"rows {first[0]} and {number} share {line['invoice_id']} but differ")
        repeats.append((number, line["invoice_id"]))
    unique = list(seen.values())

    # Partner subtotals include the zero-balance lines, so compare before dropping them
    calculated = defaultdict(lambda: (Decimal(0), Decimal(0)))
    for _, line in unique:
        original, open_amount = calculated[line["partner_name"]]
        calculated[line["partner_name"]] = (original + line["original_amount_usd"],
                                            open_amount + line["open_amount_usd"])
    subtotals = {row[1].replace("Subtotal ", "", 1).strip(): (clean_amount(row[5]), clean_amount(row[6]))
                 for _, row in kinds["subtotal"]}
    if subtotals != dict(calculated):
        names = sorted(n for n in set(subtotals) | set(calculated)
                       if subtotals.get(n) != calculated.get(n))
        raise CleanError(f"partner subtotals do not match for {names[:5]}")

    zero = [(number, line["invoice_id"]) for number, line in unique if line["open_amount_usd"] == 0]
    items = [dict(line, source_row=number) for number, line in unique if line["open_amount_usd"] != 0]

    # Control totals come from the footer in the file, never from this script
    grand_total = only(kinds, "grand total")
    count_match = re.fullmatch(r"Open items:\s*([\d,]+)", only(kinds, "open item count")[1].strip())
    if not count_match:
        raise CleanError("cannot read the open item count in the footer")
    controls = [
        ("Open item count", len(items), int(count_match.group(1).replace(",", ""))),
        ("Original amount", sum(i["original_amount_usd"] for i in items), clean_amount(grand_total[5])),
        ("Open amount", sum(i["open_amount_usd"] for i in items), clean_amount(grand_total[6])),
    ]
    print(f"Rows read: {sum(len(v) for v in kinds.values())}, invoice lines: {len(lines)}")
    print(f"Repeated lines dropped: {len(repeats)} {repeats}")
    print(f"Zero-balance lines dropped: {len(zero)} {zero}")
    print(f"Partner subtotals matched: {len(subtotals)} of {len(subtotals)}")
    for name, cleaned, footer in controls:
        print(f"{name}: cleaned {cleaned:,} | footer {footer:,} | {'PASS' if cleaned == footer else 'FAIL'}")
    failed = [name for name, cleaned, footer in controls if cleaned != footer]
    if failed:
        raise CleanError(f"does not match the footer: {', '.join(failed)}")
    return items


def main():
    parser = argparse.ArgumentParser(description="Clean the legacy open AR export.")
    parser.add_argument("--input", type=Path, default=ROOT / "data" / "legacy_open_ar_2026-08-31.xlsx")
    parser.add_argument("--output", type=Path, default=ROOT / "data" / "clean" / "legacy_open_ar.csv")
    args = parser.parse_args()
    try:
        items = clean(args.input)
    except CleanError as error:
        sys.exit(f"STOPPED, no file written: {error}")
    args.output.parent.mkdir(parents=True, exist_ok=True)
    with args.output.open("w", newline="", encoding="utf-8") as handle:
        writer = csv.DictWriter(handle, fieldnames=FIELDS, lineterminator="\n")
        writer.writeheader()
        writer.writerows(items)
    print(f"Wrote {len(items)} rows to {args.output}")


if __name__ == "__main__":
    main()
