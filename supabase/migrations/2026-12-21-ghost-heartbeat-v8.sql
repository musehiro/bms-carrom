-- ==========================================================================
-- BMS Carrom — ghost heartbeat v8 (2026-12-21, Dec 21 faults:
-- VS shown then home, ghost opponent, mixed relay/mesh deadlock)
-- Live project ONLY: qigrifiqtarjgklfxmfg. Never hyhlhngybzwnungnshff
-- (dead). Apply AFTER 2026-12-18-same-stake-final-v7.sql; this file
-- carries v7 find_match forward unchanged in its pairing rules
-- (exact same stake, high-stake qualification, level windows) and
-- adds ONLY ghost/transport hygiene:
--   1. matchmaking_queue.last_seen_at + webrtc columns. The client
--      heartbeats last_seen_at every 4 s while searching and sends
--      webrtc (plugin loaded?) on insert/heartbeat. Old clients
--      send neither: last_seen_at defaults/backfills to created_at,
--      and their 10 s bot fallback means a live old-client row is
--      never more than ~10 s old anyway.
--   2. find_match opponents must have last_seen within 15 s
--      (ghost queue rows lived 10 min and paired dead phones).
--      The caller's own row is refreshed on every find_match call
--      (calling it proves the caller is alive). Dedupe is limited
--      to waiting/ready random (group_id null) matches younger
--      than 2 minutes; older waiting rows for the caller are
--      expired instead of returned forever. players_json carries
--      each seat's webrtc flag so a mesh phone relays when the
--      opponent cannot do WebRTC.
--   3. expire_match(p_match_id): security-definer, participant-only,
--      waiting-only (the direct PATCH was RLS-blocked, so dead
--      rows lingered and re-paired).
--   4. leave_queue_for_bot(): atomic bot-race guard — deletes my
--      queue row first (serializing against find_match's row
--      locks), then reports any live random match already formed
--      for me, so the client joins it instead of playing a bot
--      and stranding the opponent.
--   5. cleanup_stale_matchmaking v3: queue rows stale by
--      last_seen (>60 s) deleted, waiting matches expire at
--      2 minutes (was 10); v2 presence/playing/invite/history
--      steps unchanged, same return keys.
-- Client works BEFORE this is applied: heartbeat columns are
-- sent enriched-first with a plain-row retry, heartbeat PATCH /
-- RPC failures are ignored, relay downgrade + recovery are
-- client-side. VERIFY after applying: pg_get_functiondef for
-- find_match must contain "last_seen_at", "interval '15 seconds'"
-- and "q.stake = me.stake"; expire_match / leave_queue_for_bot
-- must exist with EXECUTE for authenticated.
-- Mock mirror: tests/mock_supabase.py.
-- ==========================================================================

alter table public.matchmaking_queue
  add column if not exists last_seen_at timestamptz,
  add column if not exists webrtc boolean;
update public.matchmaking_queue
   set last_seen_at = created_at
 where last_seen_at is null;
alter table public.matchmaking_queue
  alter column last_seen_at set default now();
create index if not exists matchmaking_queue_last_seen_idx
  on public.matchmaking_queue (last_seen_at);

-- Heartbeat PATCH needs an own-row UPDATE policy (id or user_id).
drop policy if exists "queue update own row" on public.matchmaking_queue;
create policy "queue update own row" on public.matchmaking_queue
  for update to authenticated
  using (id = auth.uid() or user_id = auth.uid())
  with check (id = auth.uid() or user_id = auth.uid());

create or replace function public.find_match(p_mode text, p_widen boolean default false, p_strict boolean default false)
returns jsonb
language plpgsql security definer as $$
declare
  me public.matchmaking_queue%rowtype;
  window_size int := case when p_strict then 0 when p_widen then 4 else 2 end;
  need int := case when p_mode = '4p' then 3 else 1 end;
  others public.matchmaking_queue[];
  all_players public.matchmaking_queue[];
  coins_ok boolean := true;
  bad_id uuid;
  prof public.profiles%rowtype;
  match_id uuid;
  players_json jsonb := '[]'::jsonb;
  i int;
  existing public.matches%rowtype;
begin
  -- V8 DEDUPE, bounded: an existing live RANDOM match for this
  -- caller is the answer only while it is waiting/ready and
  -- younger than 2 minutes (connect watchdog is 20 s; anything
  -- older is a ghost row, not a match to rejoin). Stale waiting
  -- rows for the caller are expired here so they can never be
  -- returned again. Invite-group rows are not random dedupe.
  update public.matches
     set status = 'expired'
   where status = 'waiting'
     and group_id is null
     and created_at <= now() - interval '2 minutes'
     and auth.uid() = any (player_ids);
  select * into existing
    from public.matches
   where mode = p_mode
     and group_id is null
     and status in ('waiting', 'ready')
     and created_at > now() - interval '2 minutes'
     and auth.uid() = any (player_ids)
   order by created_at desc
   limit 1;
  if found then
    return jsonb_build_object('matched', true, 'match_id', existing.id,
      'players', existing.players);
  end if;
  select * into me from public.matchmaking_queue where id = auth.uid() for update;
  if not found then
    return jsonb_build_object('matched', false, 'error', 'You are not in the queue.');
  end if;
  -- Calling find_match proves I am alive: refresh my heartbeat so
  -- the opponent-side 15 s filter never calls me a ghost (old
  -- clients without a heartbeat PATCH stay pairable while they
  -- poll every 2 s). A row older than 10 minutes is dead anyway.
  if me.created_at <= now() - interval '10 minutes' then
    delete from public.matchmaking_queue where id = me.id;
    return jsonb_build_object('matched', false, 'error', 'You are not in the queue.');
  end if;
  update public.matchmaking_queue set last_seen_at = now() where id = me.id;
  me.last_seen_at := now();
  select array_agg(s.q order by (s.q).created_at)
    into others
    from (select q
            from public.matchmaking_queue q
           where q.mode = p_mode
             and q."table" = me."table"
             and q.stake = me.stake
             and q.id <> me.id
             and (case
                    when me.stake >= 1000 then
                      (not p_strict or q.level = me.level)
                      and exists (
                        select 1 from public.profiles mp
                         where mp.id = me.id
                           and (mp.xp / 500 + 1) >= 20
                           and (mp.equipped_striker in
                                  ('ivory','crimson','golden','shadow',
                                   'bms_gold','diamond')
                                or mp.equipped_striker ~ '^striker(0[2-9]|1[0-9]|20)$')
                           and mp.owned_strikers @>
                                 jsonb_build_array(mp.equipped_striker))
                      and exists (
                        select 1 from public.profiles qp
                         where qp.id = q.id
                           and (qp.xp / 500 + 1) >= 20
                           and (qp.equipped_striker in
                                  ('ivory','crimson','golden','shadow',
                                   'bms_gold','diamond')
                                or qp.equipped_striker ~ '^striker(0[2-9]|1[0-9]|20)$')
                           and qp.owned_strikers @>
                                 jsonb_build_array(qp.equipped_striker))
                    when p_strict then q.level = me.level
                    else q.level between me.level - window_size and me.level + window_size
                  end)
             -- V8 GHOST FILTER: opponent seen within 15 seconds.
             and coalesce(q.last_seen_at, q.created_at) > now() - interval '15 seconds'
             and q.created_at > now() - interval '10 minutes'
           order by q.created_at
           limit need
             for update skip locked) s;
  if others is null or array_length(others, 1) is null or array_length(others, 1) < need then
    return jsonb_build_object('matched', false);
  end if;
  all_players := array[me];
  for i in 1..need loop
    all_players := array_append(all_players, others[i]);
  end loop;
  for i in 1..array_length(all_players, 1) loop
    select * into prof from public.profiles where id = all_players[i].id;
    if not found or all_players[i].stake < 0 or all_players[i].stake > coalesce(prof.coins, 0) then
      coins_ok := false;
      bad_id := all_players[i].id;
      exit;
    end if;
  end loop;
  if not coins_ok then
    delete from public.matchmaking_queue where id = bad_id;
    return jsonb_build_object('matched', false, 'error', 'A player staked more coins than they own.');
  end if;
  for i in 1..array_length(all_players, 1) loop
    select * into prof from public.profiles where id = all_players[i].id;
    players_json := players_json || jsonb_build_object(
      'id', all_players[i].id,
      'name', all_players[i].display_name,
      'level', all_players[i].level,
      'stake', all_players[i].stake,
      'striker', coalesce(prof.equipped_striker, ''),
      'webrtc', coalesce(all_players[i].webrtc, true), -- unknown (old client) = assume mesh; explicit false relays
      'seat', i - 1);
  end loop;
  insert into public.matches (group_id, mode, "table", player_ids, players, status)
  values (null, p_mode, me."table",
          (select array_agg(p.id) from unnest(all_players) as p),
          players_json, 'waiting')
  returning id into match_id;
  delete from public.matchmaking_queue
    where id = any (select p.id from unnest(all_players) as p);
  return jsonb_build_object('matched', true, 'match_id', match_id, 'players', players_json);
end;
$$;

-- Expire one waiting match I am in (RLS blocked the direct PATCH).
create or replace function public.expire_match(p_match_id uuid)
returns jsonb
language plpgsql security definer as $$
declare
  n int;
begin
  if auth.uid() is null then
    return jsonb_build_object('ok', false, 'error', 'no_session');
  end if;
  update public.matches
     set status = 'expired'
   where id = p_match_id
     and status = 'waiting'
     and auth.uid() = any (player_ids);
  get diagnostics n = row_count;
  return jsonb_build_object('ok', true, 'expired', n > 0);
end;
$$;
grant execute on function public.expire_match(uuid) to authenticated;

-- Atomic leave-queue-for-bot: delete my queue row FIRST (locks
-- against find_match pairing me), then report a live random
-- match already formed for me. matched=true -> client joins it,
-- no bot. matched=false -> no pairing can form after this, bot
-- is safe.
create or replace function public.leave_queue_for_bot()
returns jsonb
language plpgsql security definer as $$
declare
  existing public.matches%rowtype;
  n int;
begin
  if auth.uid() is null then
    return jsonb_build_object('ok', false, 'error', 'no_session');
  end if;
  delete from public.matchmaking_queue where id = auth.uid();
  get diagnostics n = row_count;
  select * into existing
    from public.matches
   where group_id is null
     and status in ('waiting', 'ready')
     and created_at > now() - interval '2 minutes'
     and auth.uid() = any (player_ids)
   order by created_at desc
   limit 1;
  if found then
    return jsonb_build_object('ok', true, 'matched', true,
      'match_id', existing.id, 'players', existing.players, 'left', n > 0);
  end if;
  return jsonb_build_object('ok', true, 'matched', false, 'left', n > 0);
end;
$$;
grant execute on function public.leave_queue_for_bot() to authenticated;

-- Cleanup v3 (v2 steps + heartbeat-aware queue/waiting bounds).
create or replace function public.cleanup_stale_matchmaking()
returns jsonb
language plpgsql security definer as $$
declare
  v_expired_matches int;
  v_expired_playing_matches int;
  v_deleted_queue_rows int;
  v_expired_invites int;
  v_deleted_presence_rows int;
  v_deleted_old_matches int;
begin
  -- 1. Ghost queue rows: heartbeat stale > 60 s (find_match
  --    already refuses > 15 s; 60 s is safely dead and an old
  --    client still searching self-heals by re-inserting), or
  --    created > 10 minutes regardless.
  delete from public.matchmaking_queue
    where coalesce(last_seen_at, created_at) < now() - interval '60 seconds'
       or created_at < now() - interval '10 minutes';
  get diagnostics v_deleted_queue_rows = row_count;

  -- 2. Wedged 'waiting' matches: connect watchdog is 20 s, so
  --    2 minutes is safely dead (was 10 minutes).
  update public.matches
     set status = 'expired'
   where status = 'waiting'
     and created_at < now() - interval '2 minutes';
  get diagnostics v_expired_matches = row_count;

  -- 3. Unanswered invites.
  update public.invites
     set status = 'expired'
   where status = 'pending'
     and created_at < now() - interval '24 hours';
  get diagnostics v_expired_invites = row_count;

  -- 4. Dead presence rows.
  delete from public.presence
    where updated_at < now() - interval '10 minutes';
  get diagnostics v_deleted_presence_rows = row_count;

  -- 5. Wedged 'playing' matches.
  update public.matches
     set status = 'expired'
   where status = 'playing'
     and created_at < now() - interval '2 hours';
  get diagnostics v_expired_playing_matches = row_count;

  -- 6. History retention.
  delete from public.matches
    where status in ('finished', 'expired')
      and created_at < now() - interval '90 days';
  get diagnostics v_deleted_old_matches = row_count;

  return jsonb_build_object(
    'ok', true,
    'expired_matches', v_expired_matches,
    'expired_playing_matches', v_expired_playing_matches,
    'deleted_queue_rows', v_deleted_queue_rows,
    'expired_invites', v_expired_invites,
    'deleted_presence_rows', v_deleted_presence_rows,
    'deleted_old_matches', v_deleted_old_matches);
end;
$$;
grant execute on function public.cleanup_stale_matchmaking() to authenticated;

notify pgrst, 'reload schema';
