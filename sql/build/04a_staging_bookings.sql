-- Purpose: Booking data for billing, without the sensitive guest_email column.
-- Inputs:  raw.bookings
-- Outputs: staging.bookings, one row per booking, all statuses and business models
-- Notes:   Production would partition by check_out_date. The sandbox expires partitions
--          after 60 days, so this table is clustered only.

CREATE OR REPLACE TABLE staging.bookings
CLUSTER BY partner_id, check_out_date
AS
SELECT
  booking_id,
  booking_date,
  check_in_date,
  check_out_date,
  nights,
  partner_id,
  business_model,
  status,
  room_revenue_usd
FROM raw.bookings;
