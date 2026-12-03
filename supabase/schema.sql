-- BMS Carrom — Supabase schema (v7, accounts + friends + invites)
-- Run this in the Supabase dashboard SQL editor (see docs/supabase-setup.md).
-- Free tier, no card needed. Uses Supabase Auth (anonymous sign-in +
-- email OTP) — the game client never uses the service_role key.

-- ---------------------------------------------------------------- profiles
-- One row per player. id = the Supabase Auth user id (anonymous sign-in
-- first, Gmail linked later by OTP verification). Coins/level/XP/stats
-- and shop ownership live here so a reinstall + login restores them.
create table if not exists public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  gmail text unique not null,
  display_name text not null,
  coins integer not null default 1000,
  xp integer not null default 0,
  matches_played integer not null default 0,
  matches_won integer not null default 0,
  online_wins integer not null default 0,
  queens_covered integer not null default 0,
  owned_boards jsonb not null default '["classic"]'::jsonb,
  owned_strikers jsonb not null default '["classic"]'::jsonb,
  equipped_board text not null default 'classic',
  equipped_striker text not null default 'classic',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- Keep updated_at honest on every write.
create or replace function public.touch_updated_at()
returns trigger language plpgsql as $$
begin
  new.updated_at = now();
  return new;
end;
$$;
drop trigger if exists profiles_touch on public.profiles;
create trigger profiles_touch before update on public.profiles
  for each row execute function public.touch_updated_at();

-- ----------------------------------------------------------------- invites
-- One row per invitee. A 4-player invite is 3 rows sharing one group_id.
-- status: pending -> accepted | declined | expired | cancelled.
-- The match room code IS the group_id (the game server starts the match
-- when every player in the group has joined it).
create table if not exists public.invites (
  id uuid primary key default gen_random_uuid(),
  group_id uuid not null,
  from_id uuid not null references public.profiles (id) on delete cascade,
  to_id uuid not null references public.profiles (id) on delete cascade,
  from_name text not null,
  to_name text not null default '',
  mode text not null check (mode in ('2p', '4p')),
  stake integer not null default 0,
  status text not null default 'pending'
    check (status in ('pending', 'accepted', 'declined', 'expired', 'cancelled')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists invites_to_idx on public.invites (to_id, status, created_at desc);
create index if not exists invites_group_idx on public.invites (group_id, status);
drop trigger if exists invites_touch on public.invites;
create trigger invites_touch before update on public.invites
  for each row execute function public.touch_updated_at();

-- ------------------------------------------------------- friend search RPC
-- Search by display name only (never by Gmail — Gmail is login-only).
-- Returns only id + display name + level (xp/500+1), never coins or Gmail.
-- Security definer so the search works with RLS on; the caller is
-- excluded from their own results.
create or replace function public.search_players(q text, exclude_id uuid)
returns table (id uuid, display_name text, level integer)
language sql security definer stable as $$
  select p.id, p.display_name, (p.xp / 500 + 1)::integer as level
  from public.profiles p
  where p.id <> exclude_id
    and p.display_name ilike '%' || q || '%'
  order by p.display_name
  limit 20;
$$;

-- ---------------------------------------------------------------------- RLS
alter table public.profiles enable row level security;
alter table public.invites enable row level security;

-- Profiles: anyone signed in can read a profile (needed for the invite
-- box to show a sender's name/level); only the owner can insert/update
-- their own row.
drop policy if exists "profiles read for signed-in users" on public.profiles;
create policy "profiles read for signed-in users" on public.profiles
  for select to authenticated using (true);
drop policy if exists "profiles insert own row" on public.profiles;
create policy "profiles insert own row" on public.profiles
  for insert to authenticated with check (auth.uid() = id);
drop policy if exists "profiles update own row" on public.profiles;
create policy "profiles update own row" on public.profiles
  for update to authenticated using (auth.uid() = id) with check (auth.uid() = id);

-- Invites: sender and recipient can read a row; the sender inserts;
-- the recipient (or sender, to cancel) updates the status.
drop policy if exists "invites read for parties" on public.invites;
create policy "invites read for parties" on public.invites
  for select to authenticated using (auth.uid() = from_id or auth.uid() = to_id);
drop policy if exists "invites insert by sender" on public.invites;
create policy "invites insert by sender" on public.invites
  for insert to authenticated with check (auth.uid() = from_id);
drop policy if exists "invites update by parties" on public.invites;
create policy "invites update by parties" on public.invites
  for update to authenticated using (auth.uid() = from_id or auth.uid() = to_id);

-- ----------------------------------------------------------------- Realtime
-- Invite delivery: clients subscribe to postgres_changes on invites.
alter publication supabase_realtime add table public.invites;

-- ---------------------------------------------------------------- friends
-- v10-social: friend requests live in their own table — they must NOT
-- ride `invites` (create_match_from_invites reads every row of a
-- group and makes a match once all are 'accepted', with no mode
-- filter, so a friend request stored as an invite would become a
-- match). Full delta + verification: supabase/migrations/
-- 2026-12-03-friends.sql (apply that file to the live project; this
-- section keeps a fresh database consistent with it).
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
create unique index if not exists friends_one_pending_per_pair
  on public.friends (least(requester_id, addressee_id), greatest(requester_id, addressee_id))
  where status = 'pending';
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
  select * into existing from public.friends
    where ((requester_id = me and addressee_id = p_to_id)
        or (requester_id = p_to_id and addressee_id = me))
      and status = 'accepted' limit 1;
  if found then
    return jsonb_build_object('ok', false, 'error', 'You are already friends with ' || target.display_name || '.');
  end if;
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

alter table public.friends enable row level security;
drop policy if exists "friends read for parties" on public.friends;
create policy "friends read for parties" on public.friends
  for select to authenticated using (auth.uid() = requester_id or auth.uid() = addressee_id);
drop policy if exists "friends insert by requester" on public.friends;
create policy "friends insert by requester" on public.friends
  for insert to authenticated with check (auth.uid() = requester_id);
drop policy if exists "friends update by parties" on public.friends;
create policy "friends update by parties" on public.friends
  for update to authenticated using (auth.uid() = requester_id or auth.uid() = addressee_id);
drop policy if exists "friends delete by requester" on public.friends;
create policy "friends delete by requester" on public.friends
  for delete to authenticated using (auth.uid() = requester_id);
alter publication supabase_realtime add table public.friends;
