-- Who has been sent a "finish setting up" email after signing up and never
-- entering their code, so nobody gets it twice (lib/auth/reminders.ts).
--
-- One row per person: when it went, nothing else. The address is not copied
-- here; it stays in auth.users. Service role only: no policies, so the anon
-- and authenticated roles can read and write nothing. Until this is applied,
-- the hourly job sends no reminders at all.

create table if not exists public.signup_reminders (
  user_id uuid primary key references auth.users(id) on delete cascade,
  sent_at timestamptz not null default now()
);
alter table public.signup_reminders enable row level security;
revoke all on public.signup_reminders from anon, authenticated;
