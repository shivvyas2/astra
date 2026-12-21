-- Throwaway email addresses refused at sign-up, for every client.
--
-- The website already refuses them before it asks Supabase for anything, but
-- the iPhone app signs up with Supabase directly. Supabase Auth calls a
-- "Before User Created" hook before it creates any account, whoever asks;
-- this is that hook and the table it reads. It does nothing until it is
-- switched on in the dashboard (docs/SIGNUP_GUARD.md).
--
-- Safe on its own and safe to run twice.

-- One row per domain. A domain also covers every address under it, so
-- 'mailinator.com' refuses 'x@inbox.mailinator.com' too.
create table if not exists public.blocked_email_domains (
  domain text primary key check (domain = lower(domain)),
  added_at timestamptz not null default now()
);

-- Nobody signed in or out can read or change it; only the hook reads it.
alter table public.blocked_email_domains enable row level security;
revoke all on table public.blocked_email_domains from anon, authenticated, public;

-- Supabase Auth runs the hook as supabase_auth_admin: it may read this table
-- and nothing more.
grant usage on schema public to supabase_auth_admin;
grant select on table public.blocked_email_domains to supabase_auth_admin;
drop policy if exists "Sign-up hook reads blocked domains" on public.blocked_email_domains;
create policy "Sign-up hook reads blocked domains" on public.blocked_email_domains
  as permissive for select
  to supabase_auth_admin
  using (true);

-- The same list as DISPOSABLE_DOMAINS in lib/auth/pendingCode.ts, which is the
-- source; a test there fails if this seed misses one.
insert into public.blocked_email_domains (domain) values
  ('mailinator.com'),
  ('guerrillamail.com'),
  ('guerrillamail.info'),
  ('sharklasers.com'),
  ('10minutemail.com'),
  ('10minutemail.net'),
  ('temp-mail.org'),
  ('tempmail.com'),
  ('tempmail.dev'),
  ('tempmailo.com'),
  ('throwawaymail.com'),
  ('yopmail.com'),
  ('yopmail.fr'),
  ('getnada.com'),
  ('trashmail.com'),
  ('maildrop.cc'),
  ('dispostable.com'),
  ('fakeinbox.com'),
  ('mintemail.com'),
  ('moakt.com'),
  ('emailondeck.com'),
  ('mohmal.com'),
  ('mytemp.email'),
  ('spamgourmet.com'),
  ('discard.email'),
  ('guerrillamail.net'),
  ('guerrillamail.org'),
  ('guerrillamail.biz'),
  ('guerrillamail.de'),
  ('guerrillamailblock.com'),
  ('grr.la'),
  ('pokemail.net'),
  ('spam4.me'),
  ('yopmail.net'),
  ('trashmail.net'),
  ('trashmail.de'),
  ('mytrashmail.com'),
  ('mailnesia.com'),
  ('mailcatch.com'),
  ('jetable.org'),
  ('getairmail.com'),
  ('dropmail.me'),
  ('tempr.email'),
  ('harakirimail.com'),
  ('anonbox.net'),
  ('1secmail.com'),
  ('1secmail.net'),
  ('1secmail.org'),
  ('mailsac.com'),
  ('minuteinbox.com'),
  ('temp-mail.io'),
  ('tempail.com'),
  ('wegwerfmail.de'),
  ('mailexpire.com'),
  ('discardmail.com'),
  ('inboxkitten.com')
on conflict (domain) do nothing;

-- Refuses a sign-up whose email domain, or a domain it sits under, is in the
-- table. Allows everything else: no email (a phone sign-up), Apple's relay
-- addresses, and every other domain. Never counts anything per address or
-- per IP: many people in India share one mobile carrier's address.
--
-- Fails open: if anything in here goes wrong, the sign-up goes ahead. A bug
-- here must never stop every sign-up.
create or replace function public.hook_block_throwaway_email(event jsonb)
returns jsonb
language plpgsql
set search_path = ''
as $$
declare
  v_email text;
  v_domain text;
begin
  v_email := lower(btrim(coalesce(event->'user'->>'email', '')));
  if v_email = '' or strpos(v_email, '@') = 0 then
    return '{}'::jsonb;
  end if;

  v_domain := rtrim(substring(v_email from '@([^@]+)$'), '.');
  if v_domain is null or v_domain = '' or v_domain = 'privaterelay.appleid.com' then
    return '{}'::jsonb;
  end if;

  if exists (
    select 1
    from public.blocked_email_domains b
    where b.domain = v_domain
       or right(v_domain, length(b.domain) + 1) = '.' || b.domain
  ) then
    return jsonb_build_object(
      'error', jsonb_build_object(
        'http_code', 400,
        'message', 'Please sign up with a permanent email address.'
      )
    );
  end if;

  return '{}'::jsonb;
exception
  when others then
    return '{}'::jsonb;
end;
$$;

grant execute on function public.hook_block_throwaway_email(jsonb) to supabase_auth_admin;
revoke execute on function public.hook_block_throwaway_email(jsonb) from authenticated, anon, public;
