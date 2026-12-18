-- TEST COPY of sql/checks/04_5_headers_equal_lines.sql. Only the lines table name is changed.
-- Purpose: Confirm every invoice header equals the sum of its lines.
-- Inputs:  mart.commission_invoices, test.commission_invoice_lines_planted
-- Outputs: check_name, status, details (one row)
-- Notes:   Compares in both directions, by booking count and amount, and fails repeated headers.

WITH line_totals AS (
  SELECT invoice_id, COUNT(*) AS line_count, SUM(commission_usd) AS commission
  FROM test.commission_invoice_lines_planted
  GROUP BY invoice_id
),
header_totals AS (
  SELECT
    invoice_id,
    COUNT(*) AS header_rows,
    SUM(booking_count) AS booking_count,
    SUM(invoice_amount_usd) AS invoice_amount
  FROM mart.commission_invoices
  GROUP BY invoice_id
),
result AS (
  SELECT
    COALESCE(SUM(h.header_rows), 0) AS headers,
    COUNTIF(h.header_rows > 1) AS repeated_headers,
    COUNTIF(h.invoice_id IS NULL) AS lines_without_header,
    COUNTIF(l.invoice_id IS NULL) AS headers_without_lines,
    COUNTIF(h.invoice_amount IS DISTINCT FROM l.commission
      OR h.booking_count IS DISTINCT FROM l.line_count) AS mismatched,
    COALESCE(SUM(h.invoice_amount), 0) AS header_total,
    COALESCE(SUM(l.commission), 0) AS line_total
  FROM header_totals AS h
  FULL OUTER JOIN line_totals AS l
    ON h.invoice_id = l.invoice_id
)
SELECT
  '5. Invoice headers equal the sum of their lines' AS check_name,
  IF(headers > 0 AND repeated_headers + lines_without_header + headers_without_lines + mismatched = 0,
    'PASS', 'FAIL') AS status,
  FORMAT("%'d headers, %'d mismatched, %'d repeated; headers $%'.2f, lines $%'.2f",
    headers, mismatched, repeated_headers, header_total, line_total) AS details
FROM result;
