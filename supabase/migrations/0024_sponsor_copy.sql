-- Wording an admin has changed for the daily sponsor card in /admin/sponsor.
-- One row per line and language. A line with no row uses the wording built
-- into the app. Only the server reads or writes it.
create table if not exists public.sponsor_copy (
  locale text not null check (locale in ('en', 'hi', 'gu')),
  key text not null check (
    key in (
      'shop', 'colourTitle', 'product', 'offer', 'offerAbroad', 'credit',
      'day.Moon', 'day.Mars', 'day.Mercury', 'day.Jupiter', 'day.Venus', 'day.Saturn', 'day.Sun'
    )
  ),
  value text not null check (char_length(value) between 1 and 240),
  updated_by uuid references auth.users(id) on delete set null,
  updated_at timestamptz not null default now(),
  primary key (locale, key)
);
alter table public.sponsor_copy enable row level security;
