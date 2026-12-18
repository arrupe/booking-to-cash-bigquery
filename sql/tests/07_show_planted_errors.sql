-- Purpose: Show what was planted.
-- Inputs:  checks.planted_errors
-- Outputs: one row per planted booking

SELECT label, booking_id, invoice_id, booking_status, room_revenue_usd, commission_usd,
  what_was_done, expected_check
FROM checks.planted_errors
ORDER BY label;
