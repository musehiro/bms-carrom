-- =====================================================================
-- BMS Carrom — bot identity uniqueness (user, 2026-12-15 10:57)
-- RUN ON: live Supabase project qigrifiqtarjgklfxmfg ONLY, via the
-- SQL editor. NEVER on the old project hyhlhngybzwnungnshff.
--
-- RULE: each of the 40 supplied bot identities (20 Indian + 20
-- American faces) can be in only ONE match at a time. The same
-- identity must never be assigned to two players simultaneously;
-- a player may meet that identity again in a later match/day.
-- If all 40 are already in matches, a new player gets NO bot
-- until one frees up, or a real player instead.
--
-- HOW: public.bot_claims has bot_index as PRIMARY KEY, so a
-- second concurrent claim of the same identity cannot insert —
-- the claim is atomic in the database, not a local random pick.
-- claim_any_bot_identity(p_order) walks the client's shuffled
-- preference order and inserts the first free identity
-- (ON CONFLICT DO NOTHING), returning its index, or -1 when the
-- whole pool is busy. Claims expire after 45 minutes so a
-- crashed match never locks a bot forever; expired rows are
-- swept inside the claim function. release_bot_identity frees
-- the caller's own claim at match end.
--
-- Until this file is applied, the client RPC fails and NO bot
-- fallback starts (the player keeps waiting for a real player /
-- a free bot) — uniqueness is never faked locally.
-- =====================================================================

create table if not exists public.bot_claims (
  bot_index  int primary key check (bot_index >= 0 and bot_index < 40),
  holder     uuid not null,
  claimed_at timestamptz not null default now(),
  expires_at timestamptz not null default (now() + interval '45 minutes')
);

alter table public.bot_claims enable row level security;
-- No direct client access: only the security-definer RPCs below.

create or replace function public.claim_any_bot_identity(p_order int[])
returns int
language plpgsql
security definer
set search_path = public
as $$
declare
  idx int;
  got int;
begin
  if auth.uid() is null then
    return -2; -- not signed in: no claim, no bot
  end if;
  -- One claim per player: a re-claim returns the held identity.
  select bot_index into got from public.bot_claims
   where holder = auth.uid() and expires_at > now()
   limit 1;
  if got is not null then
    return got;
  end if;
  -- Stale-claim expiry: a crashed match must not lock a bot.
  delete from public.bot_claims where expires_at <= now();
  foreach idx in array p_order loop
    if idx < 0 or idx >= 40 then
      continue;
    end if;
    insert into public.bot_claims (bot_index, holder)
    values (idx, auth.uid())
    on conflict (bot_index) do nothing
    returning bot_index into got;
    if got is not null then
      return got;
    end if;
  end loop;
  return -1; -- all 40 busy: no bot for this player right now
end;
$$;

create or replace function public.release_bot_identity(p_bot_index int)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null then
    return false;
  end if;
  delete from public.bot_claims
   where bot_index = p_bot_index and holder = auth.uid();
  return found;
end;
$$;

revoke all on function public.claim_any_bot_identity(int[]) from public;
revoke all on function public.release_bot_identity(int) from public;
grant execute on function public.claim_any_bot_identity(int[]) to authenticated;
grant execute on function public.release_bot_identity(int) to authenticated;

-- VERIFICATION (after applying):
--   select claim_any_bot_identity(array[0,1,2]);  -- an index 0..2
--   -- in a SECOND session (different user): same call must NOT
--   -- return the same index while the first claim is live.
--   select release_bot_identity(<index>);         -- true
