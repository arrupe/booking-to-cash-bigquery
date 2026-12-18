# Booking-to-Cash in BigQuery, Built with Claude Code

A month-end AR pipeline for hotel commissions, built in BigQuery with Claude Code at a scale of 200,000 bookings a day. It bills 500 hotel groups, applies their cash, ages what's still owed, and runs controls that prove the numbers are complete and correct.

All data is synthetic. Nothing here comes from a real company.

## What it does

- Generates about 18 million synthetic hotel bookings (200,000 a day for September through November 2026) directly in BigQuery
- Cleans and loads a messy legacy AR export from Excel and ties it to the file's grand total
- Bills monthly commission to 500 hotel groups from completed agency bookings
- Applies cash from simulated bank receipts, including short pays and payments with no remittance
- Produces AR aging, DSO, unapplied cash and a collections worklist as of November 30, 2026
- Runs control checks, including a test with planted errors that net to zero variance
- Uses Claude as the reporting layer: business questions in plain English, answered from the reporting tables with the query behind every number

## Architecture

See [docs/architecture.md](docs/architecture.md).

## How I used Claude

TODO: a short paragraph in your own words. Cover: you planned the project with Claude, built it with Claude Code, Claude drafted the SQL and Python from your specs, you ran every step, checked the results against control totals and fixed what was wrong. Link to the build log.

Guardrails, set in [CLAUDE.md](CLAUDE.md) and `.claude/settings.json`:

- Customer data (guest emails) is never selected or shown
- Every new query is dry run first, and anything over 5 GB needs my OK
- Claude cannot delete datasets or push code

My prompts and what I changed are in [docs/build_log.md](docs/build_log.md).

## Proving a zero-variance reconciliation is real

A reconciliation can show zero variance and still be wrong, if the errors offset each other. To test for that, three errors were planted in a copy of the billing lines, all on one invoice (`INV-H0025-202610`):

| | Booking | What was done | Commission |
|---|---|---|---|
| A | B20261009-196721 | Valid line removed | $58.24 |
| B | B20261031-174533 | Valid line billed a second time | $58.24 |
| C | B20261019-070741 | Valid line removed, replaced by D | $31.81 |
| D | B20261025-030259 | Cancelled booking billed in place of C | $31.81 |

The same checks then ran on the real table and the planted copy:

| Check | Real table | Planted copy | Planted copy details |
|---|---|---|---|
| Count and amount, by month | PASS | PASS | difference 0 / $0.00 in all three months |
| Invoice headers equal lines | PASS | PASS | 0 of 1,500 mismatched |
| Commission recomputed | PASS | PASS | 0 wrong amounts |
| Missing bookings | PASS | **FAIL** | 2 missing (A and C) |
| Ineligible lines | PASS | **FAIL** | 1 cancelled (D) |
| Billed more than once | PASS | **FAIL** | 1 duplicated (B) |

Both tables had 9,704,383 lines and $823,923,677.79 of commission, so the summary checks saw zero variance in count and amount. The row-level checks caught all three errors, which touch four bookings, and flagged nothing else.

## Claude as the reporting layer

Claude answers business questions from the reporting tables only, shows the query, and says so when the data can't answer. Two examples:

**Which ten hotel groups have the most past-due AR, and which of them also have unapplied cash we haven't matched?**

> H0013 leads at $3,797,519.61, followed by H0043 and H0047. Two of the ten have unapplied cash. H0047's single receipt of $3,191,424.85 equals its full past-due balance and has a suggested match. H0027 has $1,442,565.24 against $2,686,341.22 past due with no suggested invoice, so someone needs to find out what it was for.

Query: [top_ten_past_due_with_unapplied_cash.sql](sql/reports/ask/top_ten_past_due_with_unapplied_cash.sql)

**If we matched the unapplied cash for the 24 "Match cash first" hotel groups today, what would past-due AR, net AR and DSO be?**

> Past-due AR would fall from $81,340,400.47 to $69,911,201.92. Net AR would stay at $497,890,817.33 and DSO at 54.99 days, because both already take unapplied cash off. A safer past-due figure is $70,099,697.90, which uses only exact matches. The lower one assumes receipts with no suggested match, from H0435 and H0293, belong to those groups' past-due invoices, and the data doesn't show that.

Query: [effect_of_matching_cash_for_match_first_groups.sql](sql/reports/ask/effect_of_matching_cash_for_match_first_groups.sql)

The answers are shortened from the [build log](docs/build_log.md), which has all four questions.

## Results as of November 30, 2026

**Aging**

| | Items | Amount | % of invoices |
|---|---:|---:|---:|
| Current | 815 | $435,317,630.01 | 84.26% |
| 1-30 days past due | 101 | $37,537,282.82 | 7.27% |
| 31-60 | 114 | $33,738,408.37 | 6.53% |
| 61-90 | 61 | $6,112,197.43 | 1.18% |
| 91-120 | 11 | $1,807,389.48 | 0.35% |
| Over 120 | 26 | $2,145,122.37 | 0.42% |
| **Total open invoices** | **1,128** | **$516,658,030.48** | |
| Credit memos | 12 | -$314,994.61 | |
| Unapplied cash | 36 | -$18,452,218.54 | |
| **Net AR** | | **$497,890,817.33** | |

**Rollforward**

| Month | Opening AR | Billed | Cash applied | Closing AR | Difference |
|---|---:|---:|---:|---:|---:|
| Sep 2026 | $322,776,267.95 | $271,480,237.90 | $121,432,421.63 | $472,824,084.22 | $0.00 |
| Oct 2026 | $472,824,084.22 | $280,833,879.26 | $256,268,490.96 | $497,389,472.52 | $0.00 |
| Nov 2026 | $497,389,472.52 | $271,609,560.63 | $252,655,997.28 | $516,343,035.87 | $0.00 |

November's closing AR equals open invoices less credit memos. September's opening AR ties to the legacy Excel file's footer.

- **DSO:** 54.99 days (net AR ÷ September to November billing × 91 days)
- **Unapplied cash:** $18,452,218.54 in 36 receipts, 29 with a suggested invoice
- **Collections:** 215 hotel groups owe $81,340,400.47 past due. For 24 of them, unapplied cash already covers the full balance, so the worklist says to match that cash before anyone calls.
- **Controls:** all 39 results for the legacy load, billing, cash, AR and reports passed

The full write-up is in the [November close summary](docs/month_end_summary_2026-11.md), and the CSVs are in [outputs/](outputs/).

## How to run it

You need the `bq` command line tool, signed in to a BigQuery project, with standard SQL set as the default in `~/.bigqueryrc`. Run everything from the repo folder, in this order.

```bash
# 1. Setup
python3 -m venv .venv
.venv/bin/pip install openpyxl
for d in raw staging mart checks test; do bq mk --dataset "$d"; done

# 2. Hotel groups and bookings
bq query < sql/build/01_hotel_partners.sql
bq query < sql/build/02_bookings.sql

# 3. Legacy AR: clean the Excel file, tie it to the footer, load it
bash scripts/load_legacy_ar.sh
bq query < sql/build/03_legacy_open_ar.sql

# 4. Billing, cash application and AR
for f in sql/build/04*.sql sql/build/05*.sql sql/build/06*.sql; do bq query < "$f"; done

# 5. Planted-error test tables
bq query < sql/tests/07a_planted_errors.sql
bq query < sql/tests/07b_commission_invoice_lines_planted.sql

# 6. Reports (saves CSVs to outputs/ and checks them)
bash scripts/run_reports.sh
bq query --format=csv < sql/reports/06_aging_summary.sql > outputs/aging_summary.csv
bq query --format=csv < sql/reports/06_rollforward.sql > outputs/rollforward.csv

# 7. All checks, including the planted-error test (saves outputs/check_results.csv)
.venv/bin/python scripts/run_checks.py
```

The reports run before the checks because the last step also tests the saved CSVs. In the planted-error test, three checks are meant to show FAIL. To see how much data a query will read before running it, use `bq query --dry_run < file.sql`.

## Folder layout

```
sql/build     tables, in run order
sql/checks    control checks (PASS or FAIL)
sql/reports   aging, DSO, unapplied cash, worklist
sql/tests     planted-error test
scripts       Excel load, reports and checks
data          legacy AR export (Excel)
outputs       report and check results (CSV)
docs          architecture, build log, month-end summary
```

## Limits

- BigQuery sandbox: no INSERT/UPDATE/DELETE, tables expire after 60 days, no time partitioning (see CLAUDE.md)
- Single currency (USD), no taxes, no FX
- Payment behavior is simulated
- Each step was run and checked as it was built. The full sequence hasn't been rerun from an empty project.

## Author

Matthew Burke · [LinkedIn](https://www.linkedin.com/in/matt-j-burke)
