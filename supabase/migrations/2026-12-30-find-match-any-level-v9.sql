-- BMS Carrom v9 (Dec 30 two-phone fault): find_match widened =
-- ANY level (same stake/table/mode, ghost filter kept; strict and
-- high-stake qualification unchanged). Client widens at 5 s, before
-- the 10 s bot. Includes v8 ghost columns/policy so applying THIS
-- file alone is enough. search_players also matches ID number.
-- Live ONLY qigrifiqtarjgklfxmfg. Verify pg_get_functiondef contains
-- 'when p_widen then true' and 'q.stake = me.stake'.
alter table public.matchmaking_queue
  add column if not exists last_seen_at timestamptz,
  add column if not exists webrtc boolean;
update public.matchmaking_queue set last_seen_at = created_at where last_seen_at is null;
alter table public.matchmaking_queue alter column last_seen_at set default now();
create index if not exists matchmaking_queue_last_seen_idx on public.matchmaking_queue (last_seen_at);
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
  window_size int := 2; -- Dec30 widen=any level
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
                    when p_widen then true -- any level, same stake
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

create or replace function public.search_players(q text, exclude_id uuid)
returns table (id uuid, display_name text, level integer)
language sql security definer stable as $$
  select p.id, p.display_name, (p.xp / 500 + 1)::integer as level
  from public.profiles p
  where p.id <> exclude_id
    and (p.display_name ilike '%' || split_part(q, '_', 1) || '%'
         or substring(regexp_replace(p.id::text, '[^0-9]', '', 'g') from 1 for 5)
            = substring(regexp_replace(q, '[^0-9]', '', 'g') from 1 for 5)
            and length(regexp_replace(q, '[^0-9]', '', 'g')) >= 4)
  order by p.display_name
  limit 20;
$$;
NOTIFY pgrst, 'reload schema';
