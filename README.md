# Booking-to-Cash in BigQuery, Built with Claude Code

TODO: one or two sentences in your own words. Example: A month-end AR pipeline for hotel partner commissions at a scale of 200,000 bookings a day, built in BigQuery with Claude Code, with controls that prove the numbers are complete.

All data is synthetic. Nothing here comes from a real company.

## What it does

- Generates about 18 million synthetic hotel bookings (200,000 a day for September through November 2026) directly in BigQuery
- Cleans and loads a messy legacy AR export from Excel and ties it to the file's grand total
- Bills monthly commission to 500 hotel partners from completed agency bookings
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

TODO after Step 7: describe the planted-error test and paste the results table. The point: the summary reconciliation showed zero variance in both count and amount, and the row-level checks still caught all three errors.

## Claude as the reporting layer

TODO after Step 10: paste two or three of the questions you asked, Claude's answers, and links to the saved queries in `sql/reports/ask/`.

## Results as of November 30, 2026

TODO after Step 8: paste the aging summary, DSO, unapplied cash total and the rollforward check.

## How to run it

TODO: list the commands in order (setup, build, checks, reports).

## Folder layout

```
sql/build     tables, in run order
sql/checks    control checks (PASS or FAIL)
sql/reports   aging, DSO, unapplied cash, worklist
sql/tests     planted-error test
scripts       Python for the Excel load
data          legacy AR export (Excel)
docs          architecture, build log, month-end summary
```

## Limits

- BigQuery sandbox: no INSERT/UPDATE/DELETE, tables expire after 60 days, no time partitioning (see CLAUDE.md)
- Single currency (USD), no taxes, no FX
- Payment behavior is simulated

## Author

Matthew Burke · [LinkedIn](https://www.linkedin.com/in/matt-j-burke)
