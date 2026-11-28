-- Pay settings, annual leave and shift swap notes (근무 정산). Run once in the
-- Supabase SQL Editor after 202611070001_user_planning_data.sql.
-- The app keeps working before this runs; these three just stay on the device.
alter table public.user_planning_preferences
  add column if not exists pay_settings jsonb
    check (pay_settings is null or jsonb_typeof(pay_settings) = 'object'),
  add column if not exists leave_settings jsonb
    check (leave_settings is null or jsonb_typeof(leave_settings) = 'object'),
  add column if not exists shift_swaps jsonb
    check (shift_swaps is null or jsonb_typeof(shift_swaps) = 'array');
