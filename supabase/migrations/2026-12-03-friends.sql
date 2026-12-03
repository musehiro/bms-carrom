-- ======================================================================
-- BMS Carrom — friends (v10-social)
-- Date: 2026-12-03
-- RUN ON: live Supabase project qigrifiqtarjgklfxmfg ONLY, via the
-- SQL editor. NEVER on the old project hyhlhngybzwnungnshff.
-- DO NOT RUN until the parent reviews this file.
--
-- WHY A NEW TABLE (checked 2026-12-03, not guessed): a friend request
-- CANNOT ride the existing `invites` table safely.
--   1. invites.mode is CHECK-constrained to ('2p', '4p') — there is
--      no 'friend' mode, and adding one would need this same kind of
--      migration anyway.
--   2. create_match_from_invites(p_group_id) reads EVERY invites row
--      of the group (no mode filter, no status filter beyond
--      "all must be accepted") and inserts a `matches` row once they
--      are all 'accepted' (see 2026-11-28-create-match-atomic-guard
--      and 2026-11-28-invite-match-status-filter). A friend request
--      stored as an invite row would therefore become a MATCH the
--      moment the other player accepted it — and the client-side
--      group poll (Friends._poll_group / _check_group) would fire
--      group_ready for it too. Any "clever" reuse (stake -1, a
--      special group_id) is a landmine for the match flow.
-- So friend requests live in their own `friends` table, which no
-- matchmaking code ever reads. Until this file is applied, the client
-- detects the missing table/RPCs (404 / PGRST205 / "does not exist")
-- and says plainly "Friends are not switched on yet" — no crash, no
-- fake success (see SupabaseClient.is_friends_server_missing).
--
-- WHAT IT ADDS:
--   public.friends — one row per friend request / friendship.
--     status: pending -> accepted | declined.
--     Unique partial indexes: at most ONE pending request and at most
--     ONE accepted friendship per unordered player pair, in either
--     direction — a second request between the same two players can
--     never land, and accepting twice can never double-create.
--   send_friend_request(p_to_id) — security definer. Rejects: not
--     signed in, self-request, unknown player, already friends,
--     pending request already open in either direction (the reverse
--     case tells the sender to accept the incoming one instead).
--   respond_friend_request(p_request_id, p_accept) — security
--     definer. Only the addressee can answer, only while pending.
--   RLS: both parties can read a row; the requester inserts; either
--     party updates the status; the requester can delete (cancel) a
--     pending request they sent. Lists go through plain PostgREST
--     SELECTs under these policies.
--   Realtime: the table is added to the publication so a new request
--     can arrive live; the client also refreshes the Friends tab
--     whenever it opens, so a missed event still shows up.
--
-- VERIFICATION (run after applying, in the same SQL editor session):
--   1. Table + indexes exist:
--      SELECT indexname FROM pg_indexes WHERE tablename = 'friends';
--      -- must list friends_one_pending_per_pair,
--      -- friends_one_accepted_per_pair, friends_party_idx,
--      -- friends_addressee_idx.
--   2. RPCs exist:
--      SELECT proname FROM pg_proc WHERE proname IN
--      ('send_friend_request', 'respond_friend_request');
--   3. Two-phone flow: A calls send_friend_request(B) -> ok true;
--      A calls it again -> ok false ("already sent"); B calls
--      respond_friend_request(id, true) -> ok true, status accepted;
--      A calls send_friend_request(B) again -> ok false ("already
--      friends"); B's friends list shows A and A's shows B.
--   4. No matchmaking impact: create_match_from_invites is untouched
--      by this file, and no `friends` row is ever read by it (it
--      reads only public.invites).
-- ======================================================================

-- ---------------------------------------------------------------- friends
-- One row per friend request. A request is pending until the addressee
-- accepts (friends) or declines (gone from the tab, row kept as
-- 'declined' so a re-request after a decline is a fresh row, not a
-- silent revive of the old one).
create table if not exists public.friends (
  id uuid primary key default gen_random_uuid(),
  requester_id uuid not null references public.profiles (id) on delete cascade,
  addressee_id uuid not null references public.profiles (id) on delete cascade,
  requester_name text not null,
  addressee_name text not null default '',
  status text not null default 'pending'
    check (status in ('pending', 'accepted', 'declined')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
-- At most one PENDING request per unordered pair, either direction.
create unique index if not exists friends_one_pending_per_pair
  on public.friends (least(requester_id, addressee_id), greatest(requester_id, addressee_id))
  where status = 'pending';
-- At most one ACCEPTED friendship per unordered pair, either direction.
create unique index if not exists friends_one_accepted_per_pair
  on public.friends (least(requester_id, addressee_id), greatest(requester_id, addressee_id))
  where status = 'accepted';
create index if not exists friends_party_idx
  on public.friends (requester_id, status, created_at desc);
create index if not exists friends_addressee_idx
  on public.friends (addressee_id, status, created_at desc);
drop trigger if exists friends_touch on public.friends;
create trigger friends_touch before update on public.friends
  for each row execute function public.touch_updated_at();

-- ------------------------------------------------------- friend RPC: send
-- Send a friend request to one player. Returns jsonb {ok, request_id,
-- to_name} or {ok:false, error}. Security definer so the duplicate /
-- already-friends checks see both directions regardless of RLS.
create or replace function public.send_friend_request(p_to_id uuid)
returns jsonb
language plpgsql security definer as $$
declare
  me uuid := auth.uid();
  my_name text;
  target public.profiles%rowtype;
  existing public.friends%rowtype;
  req_id uuid;
begin
  if me is null then
    return jsonb_build_object('ok', false, 'error', 'Not signed in.');
  end if;
  if p_to_id = me then
    return jsonb_build_object('ok', false, 'error', 'You cannot add yourself as a friend.');
  end if;
  select * into target from public.profiles where id = p_to_id;
  if not found then
    return jsonb_build_object('ok', false, 'error', 'That player could not be found.');
  end if;
  select display_name into my_name from public.profiles where id = me;
  -- Already friends (accepted row, either direction)?
  select * into existing from public.friends
    where ((requester_id = me and addressee_id = p_to_id)
        or (requester_id = p_to_id and addressee_id = me))
      and status = 'accepted' limit 1;
  if found then
    return jsonb_build_object('ok', false, 'error', 'You are already friends with ' || target.display_name || '.');
  end if;
  -- A pending request already open between us? Tell the sender which
  -- side it is on instead of silently duplicating it.
  select * into existing from public.friends
    where requester_id = me and addressee_id = p_to_id
      and status = 'pending' limit 1;
  if found then
    return jsonb_build_object('ok', false, 'error', 'You already sent ' || target.display_name || ' a friend request.');
  end if;
  select * into existing from public.friends
    where requester_id = p_to_id and addressee_id = me
      and status = 'pending' limit 1;
  if found then
    return jsonb_build_object('ok', false, 'error', target.display_name || ' already sent you a friend request — accept it from your Friends tab.');
  end if;
  insert into public.friends (requester_id, addressee_id, requester_name, addressee_name)
  values (me, p_to_id, coalesce(my_name, 'Player'), target.display_name)
  returning id into req_id;
  return jsonb_build_object('ok', true, 'request_id', req_id, 'to_name', target.display_name);
end;
$$;

-- ---------------------------------------------------- friend RPC: respond
-- Answer a friend request. Only the addressee can answer, only while
-- it is pending. Returns jsonb {ok, status, friend_id, friend_name}
-- or {ok:false, error}.
create or replace function public.respond_friend_request(p_request_id uuid, p_accept boolean)
returns jsonb
language plpgsql security definer as $$
declare
  me uuid := auth.uid();
  req public.friends%rowtype;
  friend_id uuid;
  friend_name text;
begin
  if me is null then
    return jsonb_build_object('ok', false, 'error', 'Not signed in.');
  end if;
  select * into req from public.friends where id = p_request_id;
  if not found then
    return jsonb_build_object('ok', false, 'error', 'That friend request is gone.');
  end if;
  if req.addressee_id <> me then
    return jsonb_build_object('ok', false, 'error', 'Only the player who received the request can answer it.');
  end if;
  if req.status <> 'pending' then
    return jsonb_build_object('ok', false, 'error', 'That request was already answered.');
  end if;
  if p_accept then
    -- Race guard: a friendship formed another way since the request
    -- was sent (the unique index would reject the second accepted
    -- row, so answer plainly instead of erroring on the index).
    if exists (select 1 from public.friends
      where ((requester_id = req.requester_id and addressee_id = req.addressee_id)
          or (requester_id = req.addressee_id and addressee_id = req.requester_id))
        and status = 'accepted' and id <> req.id) then
      update public.friends set status = 'declined' where id = req.id;
      return jsonb_build_object('ok', false, 'error', 'You are already friends with ' || req.requester_name || '.');
    end if;
    update public.friends set status = 'accepted' where id = req.id;
    friend_id := req.requester_id;
    friend_name := req.requester_name;
    return jsonb_build_object('ok', true, 'status', 'accepted', 'friend_id', friend_id, 'friend_name', friend_name);
  else
    update public.friends set status = 'declined' where id = req.id;
    return jsonb_build_object('ok', true, 'status', 'declined', 'friend_id', req.requester_id, 'friend_name', req.requester_name);
  end if;
end;
$$;

-- ---------------------------------------------------------------------- RLS
alter table public.friends enable row level security;

-- Both parties can read a row (needed for the Friends tab lists).
drop policy if exists "friends read for parties" on public.friends;
create policy "friends read for parties" on public.friends
  for select to authenticated using (auth.uid() = requester_id or auth.uid() = addressee_id);
-- The requester inserts (the RPC is the normal path; the policy keeps
-- a direct insert honest too).
drop policy if exists "friends insert by requester" on public.friends;
create policy "friends insert by requester" on public.friends
  for insert to authenticated with check (auth.uid() = requester_id);
-- Either party updates the status (the RPC is the normal path).
drop policy if exists "friends update by parties" on public.friends;
create policy "friends update by parties" on public.friends
  for update to authenticated using (auth.uid() = requester_id or auth.uid() = addressee_id);
-- The requester can delete (cancel) a request they sent.
drop policy if exists "friends delete by requester" on public.friends;
create policy "friends delete by requester" on public.friends
  for delete to authenticated using (auth.uid() = requester_id);

-- ----------------------------------------------------------------- Realtime
-- A new friend request can arrive live on the invites channel's
-- socket (the client re-subscribes the friends table alongside
-- invites); the Friends tab also refreshes on open, so a missed
-- event still shows up.
alter publication supabase_realtime add table public.friends;

-- PostgREST caches function signatures: reload after any function change.
NOTIFY pgrst, 'reload schema';
