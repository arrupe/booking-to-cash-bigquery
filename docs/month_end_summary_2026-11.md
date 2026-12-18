# November 2026 close: commission receivables

**For:** Controller  |  **As of:** November 30, 2026  |  **Currency:** USD

**In short:** Net AR is $497,890,817.33 [outputs/aging_summary.csv] and DSO is 54.99 days [outputs/dso_november.csv]. Most invoices are not yet due, and all controls passed. Match unapplied cash before starting collections calls.

## AR since August 31

| | Amount | Source |
|---|---:|---|
| AR at August 31 | $322,776,267.95 | [outputs/rollforward.csv] |
| + Commission billed, September to November | $823,923,677.79 | [outputs/dso_november.csv] |
| - Cash applied | $630,356,909.87 | [outputs/check_results.csv] |
| **= AR at November 30** | **$516,343,035.87** | [outputs/rollforward.csv] |
| - Unapplied cash | $18,452,218.54 | [outputs/unapplied_cash.csv] |
| **= Net AR** | **$497,890,817.33** | [outputs/aging_summary.csv] |

AR grew by $193,566,767.92 [outputs/rollforward.csv] because billing was higher than cash applied in every month. Both balances are net of credit memos.

## Aging

| Open invoices | Amount | Share | Source |
|---|---:|---:|---|
| Current | $435,317,630.01 | 84.26% | [outputs/aging_summary.csv] |
| 1-30 days past due | $37,537,282.82 | 7.27% | [outputs/aging_summary.csv] |
| 31-60 days | $33,738,408.37 | 6.53% | [outputs/aging_summary.csv] |
| 61-90 days | $6,112,197.43 | 1.18% | [outputs/aging_summary.csv] |
| 91-120 days | $1,807,389.48 | 0.35% | [outputs/aging_summary.csv] |
| Over 120 days | $2,145,122.37 | 0.42% | [outputs/aging_summary.csv] |

Past-due invoices total $81,340,400.47 [outputs/collections_worklist.csv], or 15.74% [outputs/aging_summary.csv] of open invoices.

## DSO

DSO is 54.99 days [outputs/dso_november.csv] on September to November billing. Month by month, it rose from 52.00 in September [outputs/dso_trend.csv] to 53.66 in October [outputs/dso_trend.csv] and 54.99 in November [outputs/dso_trend.csv].

Treat the trend as a direction only: it covers three months, and each one compares all open AR, including older balances, with a single month of billing. Invoices are dated at month-end, so a full month of billing is always in AR.

## Unapplied cash

There are 36 receipts [outputs/unapplied_cash.csv] worth $18,452,218.54 [outputs/unapplied_cash.csv] that arrived without an invoice reference. Of these, 29 [outputs/unapplied_cash.csv] have a likely invoice match.

For 24 hotel groups [outputs/collections_worklist.csv], unapplied cash covers the full past-due balance, $11,429,198.55 in total [outputs/collections_worklist.csv]. **Match this cash before making collections calls.** H0435 needs a manual review: its $346,215.56 receipt [outputs/unapplied_cash.csv] has no likely match and is far larger than its $22,976.20 past due [outputs/collections_worklist.csv].

## Biggest collection risks, after cash matching

- **Concentration:** Not counting the 24 hotel groups whose unapplied cash already covers them, the ten largest past-due balances total $27,882,466.91 [outputs/collections_worklist.csv]. H0013 owes $3,797,519.61 [outputs/collections_worklist.csv], up to 46 days late [outputs/collections_worklist.csv]. H0043 owes $3,349,245.15 [outputs/collections_worklist.csv], 31 days late [outputs/collections_worklist.csv].
- **Partly covered:** H0027 owes $2,686,341.22 past due [outputs/collections_worklist.csv] but has $1,442,565.24 of unapplied cash [outputs/collections_worklist.csv]. Match that cash first, which leaves about $1.24 million at risk.
- **Oldest large balance:** H0407 owes $903,643.77 [outputs/collections_worklist.csv], 304 days late [outputs/collections_worklist.csv]. That's about 42% of everything over 120 days ($2,145,122.37 [outputs/aging_summary.csv]). It should be escalated.
- **Disputes:** 58 hotel groups [outputs/collections_worklist.csv] with short-paid or disputed invoices owe $6,676,108.67 [outputs/collections_worklist.csv]. Of that, $2,441,088.91 [outputs/collections_worklist.csv] is more than 60 days late.

## Controls

All 39 control results for the legacy load, billing, cash, AR and reports passed [outputs/check_results.csv].

- **Legacy load:** 708 open items [outputs/check_results.csv] and $322,776,267.95 [outputs/check_results.csv] match the legacy file's footer.
- **Billing:** 0 bookings missing, billed twice or billed in error [outputs/check_results.csv].
- **Rollforward:** $0.00 difference in every month [outputs/rollforward.csv]. Closing AR matches the aging.
- **Planted-error test:** Three offsetting errors were planted in a copy of the billing lines. Summary checks still showed a $0.00 difference [outputs/check_results.csv], but row-level checks caught all 4 affected bookings [outputs/check_results.csv].

---
*All data in this summary is synthetic.*