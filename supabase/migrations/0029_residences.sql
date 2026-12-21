-- Where someone lives, and where they lived before.
--
-- The birth chart is cast for the birthplace and never moves. Everything
-- about "today" — the local date, sunrise, Rahu Kaal, muhurat, the sky over
-- them — belongs to where they live now. Until this table the app used the
-- birthplace for both, so someone born in Ahmedabad and living in New York
-- was given Ahmedabad's Rahu Kaal on India's date.
--
-- One row per place. The current home is the newest row; older rows are the
-- history the readings may mention ("since you moved in 2022"). City level
-- only, from the same place search as the birthplace: no street addresses.
--
-- Safe on its own and safe to run twice. Nothing reads it until the code that
-- needs it is deployed, and with no rows every reader falls back to the
-- birthplace, exactly as before.

create table if not exists public.residences (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  place_name text not null check (char_length(place_name) between 1 and 160),
  lat double precision not null check (lat between -90 and 90),
  lng double precision not null check (lng between -180 and 180),
  timezone text not null check (char_length(timezone) between 1 and 64),
  -- The year they moved there, when they said. Null: not given.
  since_year smallint check (since_year between 1900 and 2100),
  created_at timestamptz not null default now()
);

create index if not exists residences_user_newest on public.residences (user_id, created_at desc);

alter table public.residences enable row level security;

drop policy if exists "residence self" on public.residences;
create policy "residence self" on public.residences
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());
