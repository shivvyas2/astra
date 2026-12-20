# Sign-up guard: no throwaway email addresses

Throwaway inboxes (Mailinator, YOPmail, Guerrilla Mail and the like) are
refused when someone creates an account. The check runs in two places:

- **The website** checks the address before it asks Supabase for anything
  (`isDisposableEmail` in `lib/auth/pendingCode.ts`, used by
  `app/(auth)/actions.ts`).
- **Supabase itself**, through a "Before User Created" hook: a Postgres
  function that Supabase Auth calls before it creates any account. This
  covers every client, including the iPhone app, which signs up with Supabase
  directly.

Both use one list. `DISPOSABLE_DOMAINS` in `lib/auth/pendingCode.ts` is the
source; migration `0027_blocked_email_domains.sql` seeds the same domains into
the table `public.blocked_email_domains`, and a test fails if the two drift
apart.

What the hook does:

- Refuses the sign-up when the email's domain, or any domain it sits under,
  is in the table. `mailinator.com` also refuses `x@inbox.mailinator.com`.
  The person sees "Please sign up with a permanent email address." The website
  shows its own wording for this, in English, Hindi or Gujarati.
- Allows everything else: ordinary domains, Apple's private relay addresses
  (`privaterelay.appleid.com`) and sign-ups with no email at all (phone).
- Never counts anything per address or per network.
- Fails open: if the function itself goes wrong, the sign-up goes ahead. A
  fault here can never stop everyone signing up.

Limits: the guard runs when an account is created, not when an existing
account changes its email address. Everyone who signs up by email still
confirms the address with a six-digit code, as before.

## Switch it on

Do these in order: apply the migration, try the function by hand, then turn
the hook on.

1. **Apply the migration.** Supabase dashboard, SQL Editor
   (<https://supabase.com/dashboard/project/ekmsslcqkezxkeqjmvpi/sql/new>): paste
   the whole of `supabase/migrations/0027_blocked_email_domains.sql` and run it.
   It is safe to run again; nothing is duplicated.
2. **Try the function by hand**, in the SQL Editor:

   ```sql
   select public.hook_block_throwaway_email('{"user": {"email": "someone@mailinator.com"}}'::jsonb);
   select public.hook_block_throwaway_email('{"user": {"email": "someone@gmail.com"}}'::jsonb);
   ```

   The first should return an `error` object with the message above; the
   second should return `{}`. If either call fails, stop here and do not turn
   the hook on.
3. **Turn on the hook.** Authentication › Hooks › *Add hook* › **Before User
   Created**. Choose **Postgres** as the type, schema `public`, function
   `hook_block_throwaway_email`. Save, and make sure the hook is enabled.

**Warning:** if the hook is enabled while the function is missing (the
migration was not applied, or the function was dropped) or Supabase is not
allowed to run it, Supabase cannot call the hook and **every sign-up fails**.
The function's own fail-open cannot help then, because it never runs. Apply the
migration and pass step 2 first; disable the hook before removing the function.

## Check it works

1. Sign up on the website or in the app with an address at a blocked domain,
   for example `anything@mailinator.com`. It should be refused with the message
   above, and no account should appear under Authentication › Users.
2. Sign up with an ordinary address you own. It should go ahead as usual and
   send the six-digit code.

## Add or remove a domain

To block another domain straight away, in the SQL Editor:

```sql
insert into public.blocked_email_domains (domain) values ('example-throwaway.com')
on conflict (domain) do nothing;
```

To unblock one:

```sql
delete from public.blocked_email_domains where domain = 'example-throwaway.com';
```

Use lower case and the bare domain (no `@`). The change takes effect at once.

To make it permanent, also add (or remove) it in `DISPOSABLE_DOMAINS` in
`lib/auth/pendingCode.ts` and in the seed of the migration, so the website and
any fresh database agree. The test suite checks that those two match.

## Switch it off

Authentication › Hooks › **Before User Created**: disable or delete the hook.
Sign-ups then go ahead without it at once; the table and function stay and do
nothing. The website's own check keeps working either way.

To remove everything as well, after disabling the hook:

```sql
drop function if exists public.hook_block_throwaway_email(jsonb);
drop table if exists public.blocked_email_domains;
```
