# Architecture

```mermaid
flowchart LR
    subgraph Sources
        A["Booking system<br/>200K bookings a day<br/>(generated in BigQuery)"]
        B["Partner master<br/>500 hotel partners"]
        C["Legacy AR export<br/>Excel, as of Aug 31"]
        D["Bank receipts<br/>(simulated)"]
    end

    subgraph BigQuery
        R[("raw")] --> S[("staging")] --> M[("mart")]
        M --> K[("checks")]
    end

    A --> R
    B --> R
    D --> R
    C -- "Python clean,<br/>tie to file total,<br/>bq load" --> R

    M --> O["Reports<br/>aging, DSO, unapplied cash,<br/>collections worklist"]
    K --> O
    O --> P["Month-end summary<br/>drafted by Claude,<br/>reviewed by me"]
    M --> Q["Claude reporting layer<br/>plain-English questions,<br/>answered from mart tables<br/>with the query shown"]
```

## Layers

| Layer | What happens | Where Claude helps | How I check it |
|---|---|---|---|
| Sources | Bookings, partners and receipts generated in BigQuery; legacy AR arrives as a messy Excel export | Writes the generator SQL from my spec; inspects the Excel layout before anything is loaded | Row counts by day, mix of statuses and models, Excel total ties to the file's grand total |
| raw | Data as received | Writes the load commands | Counts match the source |
| staging | Clean types, standard partner IDs, no sensitive columns | Writes the cleaning SQL and Python | Every partner ID matches the partner master |
| mart | Commission invoices, cash application, AR open items | Writes the business logic from the rules in CLAUDE.md | Control checks below |
| checks | One row per control with PASS or FAIL | Writes the checks | I review every FAIL before anything is changed |
| Reports | Aging, DSO, unapplied cash, worklist | Writes the queries and drafts the commentary | Every number in the summary traced to a query result |
| Reporting layer | Business questions in plain English | Writes and runs the query against mart tables only, answers with the numbers and shows the query | I recompute answers in the console |

## Controls

- Completeness: commissionable bookings vs invoice lines, by count and amount, both directions
- Accuracy: commission recomputed independently from bookings and partner rates
- Duplicates: no booking billed twice
- Eligibility: no cancelled, no-show, merchant or not-yet-completed booking billed
- Integrity: invoice headers equal the sum of their lines
- Cash: receipts equal applied cash plus unapplied cash; no invoice over-applied
- Rollforward: opening AR + billed - cash applied - credits = closing AR = aging total
- Legacy load: loaded total and count equal the Excel footer

## What Claude does not do

- Read or show customer data (guest emails are excluded from every query)
- Run large queries without a dry run and my OK
- Delete datasets or push code (blocked in `.claude/settings.json`)
