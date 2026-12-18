# Project rules for Claude Code

## What this project is

A booking-to-cash pipeline for hotel partner commissions, built in BigQuery. A travel marketplace takes about 200,000 hotel bookings a day. For agency-model bookings the hotel collects payment from the guest, so the marketplace bills each hotel partner a monthly commission and then collects it. This project builds that billing, the cash application, the AR aging and the controls that prove the numbers are complete and correct.

All data is synthetic. Nothing here comes from a real company.

## Environment

- BigQuery project: `adroit-petal-473200-g7` (BigQuery sandbox, US location)
- Datasets: `raw` (source data), `staging` (cleaned), `mart` (billing, cash, AR), `checks` (control results), `test` (planted-error copies)
- Run SQL with the `bq` command line tool. Standard SQL is the default (set in `~/.bigqueryrc`).
- Save every query in a file under `sql/` and run it from the file, for example `bq query < sql/build/02_bookings.sql`.
- Python lives in `scripts/` and runs in the `.venv` virtual environment.

## Sandbox limits (important)

- No INSERT, UPDATE, DELETE or MERGE. Build every table with `CREATE OR REPLACE TABLE ... AS SELECT`.
- Do not use time partitioning. The sandbox expires partitions 60 days after their date, so older dates would be deleted right away. Use `CLUSTER BY` instead and note in a comment that production would partition by date.
- Every table expires 60 days after it is created, so every table must be rebuildable from the SQL in this repo.
- Free limits are 10 GB of storage and 1 TB of queries a month. Drop `test` tables when you are done with them.

## Data handling rules

- `raw.bookings.guest_email` is treated as sensitive customer data. Never select it, never print it, never include it in a sample. Leave it out of every staging and mart table.
- Never run `SELECT *` on `raw.bookings` or any table over 1 million rows. Name the columns.
- When looking at data, aggregate first. Samples are 20 rows or fewer.
- Do not delete datasets (`bq rm` is blocked) and do not push to GitHub. I push myself.

## Cost control

- Dry run every new query first (`bq query --dry_run < file.sql`) and tell me the bytes it will process.
- If a query will process more than 5 GB, stop and ask me before running it.

## Business rules

- As-of date for month-end reporting: 2026-11-30.
- Commission is earned on a booking when all of these are true: `business_model = 'agency'`, `status = 'confirmed'`, and `check_out_date` is on or before the end of the invoice month.
- Commission per booking = `room_revenue_usd * commission_rate` from `raw.hotel_partners`, rounded to cents per booking line. Money is NUMERIC, never FLOAT64.
- One invoice per partner per check-out month. `invoice_id` = `INV-` + partner_id + `-` + YYYYMM. `invoice_date` = last day of the month. `due_date` = invoice_date + the partner's `payment_terms_days`.
- Legacy open AR as of 2026-08-31 comes from `data/legacy_open_ar_2026-08-31.xlsx`. Its grand total and open item count are the control totals for that load.
- Aging uses days past due as of the as-of date. Buckets: Current, 1-30, 31-60, 61-90, 91-120, Over 120.
- Credit memos and unapplied cash reduce AR but are shown on their own lines in reports.

## Reporting layer

When I ask a business question in plain English:
- Query only the `mart` and `checks` datasets, never `raw` or `staging`.
- Dry run, run, then answer in two or three plain sentences using only numbers from the result.
- Show the query and save it in `sql/reports/ask/` with a file name that matches the question.
- If the mart tables can't answer it, say so. Never estimate or fill gaps.

## How to work

1. Before building anything, tell me your plan in a few lines and wait for my OK.
2. Write SQL in files with a short header comment: purpose, inputs, outputs. Use CTEs and explicit column lists.
3. After each build step, run the checks in `sql/checks/` and show me a PASS or FAIL table.
4. Never change a check just to make it pass. If a check fails, explain why before fixing anything.
5. When you report numbers, say which query or file they came from.
6. At the end of each step, give me a 3-line summary of what you did so I can write my build log.
