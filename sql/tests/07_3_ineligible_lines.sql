-- TEST COPY of sql/checks/04_3_ineligible_lines.sql. Only the lines table name is changed.
-- Purpose: Find invoice lines for bookings that should not be billed.
-- Inputs:  raw.bookings, test.commission_invoice_lines_planted
-- Outputs: check_name, status, details (one row)
-- Notes:   Also fails lines with no matching booking, and lines billed in a month other
--          than the check-out month. One line can be counted under more than one reason.

WITH result AS (
  SELECT
    COUNT(*) AS line_count,
    COUNTIF(b.booking_id IS NULL) AS no_booking,
    COUNTIF(b.status = 'cancelled') AS cancelled,
    COUNTIF(b.status = 'no_show') AS no_show,
    COUNTIF(b.status != 'confirmed') AS not_confirmed,
    COUNTIF(b.business_model != 'agency') AS not_agency,
    COUNTIF(b.check_out_date > LAST_DAY(l.invoice_month, MONTH)) AS after_month,
    COUNTIF(b.check_out_date < l.invoice_month) AS before_month
  FROM test.commission_invoice_lines_planted AS l
  LEFT JOIN raw.bookings AS b
    ON l.booking_id = b.booking_id
)
SELECT
  '3. Invoice lines for ineligible bookings' AS check_name,
  IF(line_count > 0 AND no_booking + not_confirmed + not_agency + after_month + before_month = 0,
    'PASS', 'FAIL') AS status,
  FORMAT("%'d lines: cancelled %'d, no_show %'d, merchant %'d, checked out after month %'d, before month %'d, no such booking %'d",
    line_count, cancelled, no_show, not_agency, after_month, before_month, no_booking) AS details
FROM result;
