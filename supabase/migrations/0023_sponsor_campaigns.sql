-- Cards an admin writes in /admin/sponsor and sends to everyone, in place of
-- the daily BeanSocks card. One is live at a time. Only the server reads it.
create table if not exists public.sponsor_campaigns (
  id uuid primary key default gen_random_uuid(),
  brand text not null check (char_length(brand) between 1 and 40),
  headline text not null check (char_length(headline) between 1 and 120),
  body text check (char_length(body) <= 240),
  button text not null check (char_length(button) between 1 and 40),
  link text not null check (link ~ '^https://' and char_length(link) <= 500),
  image text check (image is null or (image ~ '^https://' and char_length(image) <= 500)),
  audience text not null default 'everyone' check (audience in ('everyone', 'us')),
  live boolean not null default false,
  ends_at timestamptz,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now()
);
create index if not exists sponsor_campaigns_live_idx on public.sponsor_campaigns (live) where live;
alter table public.sponsor_campaigns enable row level security;
