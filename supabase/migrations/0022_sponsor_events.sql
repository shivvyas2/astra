-- The sponsor that keeps Astrya free: how often its card is seen and tapped,
-- and what people think of it. Not what anyone buys; the shop never tells us.
--
-- One row per event. A view is kept once per person, place and day. A person
-- who is not signed in (a free tool page) is counted without an id. Service
-- role only. Until this is applied the card still shows, uncounted.

create table if not exists public.sponsor_events (
  id uuid primary key default gen_random_uuid(),
  day date not null default (now() at time zone 'utc')::date,
  kind text not null check (kind in ('view', 'click', 'hide', 'feedback')),
  placement text not null check (char_length(placement) between 1 and 40),
  product text check (char_length(product) <= 40),
  user_id uuid references auth.users(id) on delete cascade,
  country text check (char_length(country) <= 2),
  rating text check (rating in ('useful', 'fine', 'annoying')),
  created_at timestamptz not null default now()
);
create unique index if not exists sponsor_views_once_a_day
  on public.sponsor_events (user_id, day, placement) where kind = 'view' and user_id is not null;
create index if not exists sponsor_events_user_idx on public.sponsor_events (user_id, created_at desc);
create index if not exists sponsor_events_day_idx on public.sponsor_events (day);
alter table public.sponsor_events enable row level security;
