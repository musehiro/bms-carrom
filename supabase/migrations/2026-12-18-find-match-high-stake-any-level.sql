-- ==========================================================================
-- BMS Carrom — find_match v5: HIGH-STAKE ANY-LEVEL pairing
-- (user final rule, 2026-12-18 11:34-11:36 Colombo, superseding
-- his level±2 idea minutes earlier).
-- Live project ONLY: qigrifiqtarjgklfxmfg. Never run against
-- hyhlhngybzwnungnshff (dead project).
-- *** SUPERSEDED SAME DAY — DO NOT APPLY. The user's corrected
-- *** rule (big level + paid disc, both sides, bot the same)
-- *** replaced this any-level rule before it was ever applied.
-- *** Apply 2026-12-18-find-match-high-stake-big-level-paid-disc.sql
-- *** (v6) instead. Kept only as history.
-- *** (Was: NEEDS LIVE APPLICATION in the Supabase dashboard:)
-- *** until this file is applied, the live server still pairs
-- *** high-stake searches inside the ±2/±4 level window. The
-- *** client needs NO change for this (the stake is read off the
-- *** caller's queue row; no new RPC argument), so old and new
-- *** builds both keep working before and after application.
--
-- RULE: in high-stake / big-amount matches (stake >= 1000, the
-- existing top matchmaking band — Stakes.HIGH_STAKE_MIN in
-- scripts/stakes.gd, HIGH_STAKE_MIN in server/net_server.gd) the
-- opponent is RANDOM: any player who entered the exact same stake
-- can be matched, whatever their level. The level±2 restriction
-- is removed for high-stake matching, not kept as a fallback.
-- Below high stake the ±2 window (±4 widened) is unchanged.
-- p_strict (SAME LEVEL mode) stays same-level only at any stake:
-- that is the mode the player explicitly chose.
--
-- WHAT CHANGES vs 2026-12-02-find-match-equal-stake.sql (v4):
-- ONLY the level predicate in the opponents subquery. Equal
-- stake, dedupe pre-check, coin check, ghost-row filter, locks,
-- players jsonb, matches INSERT and return shape are identical.
-- Signature unchanged, so CREATE OR REPLACE suffices.
--
-- VERIFICATION (run after applying, in the same SQL editor session):
--   1. SELECT pg_get_functiondef(oid) FROM pg_proc
--      WHERE proname = 'find_match';
--      -- must contain "me.stake >= 1000" and "q.stake = me.stake";
--      -- the BETWEEN must sit inside the else branch only.
--   2. High stake, far levels pair: queue A (level 1, stake 5000)
--      + B (level 40, stake 5000), same mode/table — find_match
--      as A returns matched:true with both players.
--   3. Below high stake, far levels do NOT pair: A (level 1,
--      stake 500) + B (level 40, stake 500) — matched:false both
--      ways, rows stay queued (also with p_widen=true).
--   4. Strict stays strict: A (level 5, stake 5000) + B (level 9,
--      stake 5000), find_match(p_strict=true) as A — matched:false.
--   5. 4p high stake: four players at stake 10000, levels
--      1/15/30/45 — one match of four.
--   The mock mirrors all of (2)-(5): tests/mock_supabase.py
--   find_match_impl + tests/dec18_highstake_verify_node.gd.
-- ==========================================================================

create or replace function public.find_match(p_mode text, p_widen boolean default false, p_strict boolean default false)
returns jsonb
language plpgsql security definer as $$
declare
  me public.matchmaking_queue%rowtype;
  -- Dec 18 high-stake rule: window_size is only consulted below
  -- the high-stake line (see the opponents predicate).
  window_size int := case when p_strict then 0 when p_widen then 4 else 2 end;
  need int := case when p_mode = '4p' then 3 else 1 end;
  others public.matchmaking_queue[];
  opp public.matchmaking_queue%rowtype;
  all_players public.matchmaking_queue[];
  coins_ok boolean := true;
  bad_id uuid;
  prof public.profiles%rowtype;
  match_id uuid;
  players_json jsonb := '[]'::jsonb;
  i int;
  existing public.matches%rowtype;
begin
  -- V8 DEDUPE (from 2026-12-01-find-match-existing-match-guard.sql):
  -- an existing live match for this caller, in this mode, IS the
  -- answer — never pair a second one. Runs before the queue lookup:
  -- the pairing that formed the row already deleted the caller's
  -- queue row, so looking the queue up first would wrongly answer
  -- "You are not in the queue." and the client would re-queue into
  -- a duplicate (Dec 1: rows 53f344a1 + 64f3aa75, 30 s apart).
  select * into existing
    from public.matches
   where mode = p_mode
     and status in ('waiting', 'ready', 'playing')
     and auth.uid() = any (player_ids)
   order by created_at desc
   limit 1;
  if found then
    return jsonb_build_object('matched', true, 'match_id', existing.id,
      'players', existing.players);
  end if;
  -- SCALE FIX 1: lock the caller's own queue row (blocking). See
  -- 2026-11-28-find-match-lock.sql for the full reasoning.
  select * into me from public.matchmaking_queue where id = auth.uid() for update;
  if not found then
    return jsonb_build_object('matched', false, 'error', 'You are not in the queue.');
  end if;
  -- SCALE FIX 2: lock only the `need` oldest unlocked opponents.
  -- Same predicate and FIFO order as before, plus the v8.5 EQUAL
  -- STAKE rule: only opponents who staked the exact same amount.
  -- The stake filter never widens. Level rule (Dec 18): p_strict
  -- (SAME LEVEL) pairs only the same level at any stake; at high
  -- stake (>= 1000, Stakes.HIGH_STAKE_MIN) there is NO level
  -- window — any level who entered the same stake pairs, the
  -- ±2/±4 window is not kept as a fallback; below high stake the
  -- ±2 window relaxes to ±4 when p_widen, as before.
  select array_agg(s.q order by (s.q).created_at)
    into others
    from (select q
            from public.matchmaking_queue q
           where q.mode = p_mode
             and q."table" = me."table"
             and q.stake = me.stake
             and q.id <> me.id
             and (case when p_strict then q.level = me.level
                       when me.stake >= 1000 then true
                       else q.level between me.level - window_size and me.level + window_size
                  end)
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
    players_json := players_json || jsonb_build_object(
      'id', all_players[i].id,
      'name', all_players[i].display_name,
      'level', all_players[i].level,
      'stake', all_players[i].stake,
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

-- PostgREST caches function signatures: reload after any function change
-- (see the find-match-fix file — a stale cache 404s with 42883).

-- PostgREST caches function signatures: reload after any function
-- change (a stale cache 404s with 42883).
NOTIFY pgrst, 'reload schema';
