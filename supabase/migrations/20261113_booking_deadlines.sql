alter table public.bookings
  add column if not exists hold_until timestamptz,
  add column if not exists payment_due_at timestamptz;
