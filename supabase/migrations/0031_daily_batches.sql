-- Daily readings written ahead of time at the Message Batches price.
--
-- The hourly job queues the readings that fall due in the next couple of
-- hours as one batch (half the price of a live call). When a slot falls due
-- the job uses the batch's answer if it is back, and otherwise writes the
-- reading live, exactly as before, so nobody's reading is ever late. A row is
-- deleted as soon as its reading is written or given up on, and each batch is
-- deleted from Anthropic once read.
--
-- Service role only: RLS on with no policies.
--
-- Safe on its own and safe to run twice. With the table absent the job writes
-- every reading live, as it always has.

create table if not exists public.daily_batch_items (
  -- user id without dashes, date and slot (dailyBatch.ts customIdFor): the batch request's custom_id.
  custom_id text primary key check (custom_id ~ '^[a-zA-Z0-9_-]{1,64}$'),
  batch_id text not null,
  user_id uuid not null references auth.users(id) on delete cascade,
  for_date date not null,
  slot text not null check (slot in ('morning', 'night')),
  -- The task and the checks writeCopy needs to finish or retry the reading.
  finish jsonb not null,
  -- The batch's answer once it has ended: { ok, text } or { ok: false, reason }.
  result jsonb,
  created_at timestamptz not null default now(),
  unique (user_id, for_date, slot)
);

create index if not exists daily_batch_items_batch on public.daily_batch_items (batch_id);

alter table public.daily_batch_items enable row level security;
revoke all on table public.daily_batch_items from anon, authenticated, public;
