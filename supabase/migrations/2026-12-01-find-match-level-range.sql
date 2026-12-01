-- ==========================================================================
-- BMS Carrom — find_match v3: sargable level range + ghost-row filter
-- Date: 2026-12-01 (v7 scale-verification round).
-- Live project ONLY: qigrifiqtarjgklfxmfg. Never run against
-- hyhlhngybzwnungnshff (dead project).
-- Run AFTER supabase/migrations/2026-11-28-find-match-composite-fix.sql
-- (the live find_match body as of 2026-11-28 17:22).
--
-- TWO CHANGES ONLY vs the composite-fix body — everything else
-- (FOR UPDATE on `me`, FOR UPDATE SKIP LOCKED opponents, coin check,
-- match INSERT, fixed DELETE, return shape) is byte-identical in logic.
-- A mechanical diff check lives in tests/scale_v7_sql_text_test.py:
-- the ONLY diff hunks must be the two below.
--
-- CHANGE 1 — sargable level range (the §1 note in
-- 2026-11-28-scale-indexes.sql, applied now that the pairing index
-- exists):
--   was:  and abs(q.level - me.level) <= window_size
--   now:  and q.level between me.level - window_size
--                      and me.level + window_size
-- WHY: abs(...) is NOT sargable — the planner cannot turn it into a
-- range seek on matchmaking_queue_pairing_idx (mode, "table", level,
-- created_at), so every find_match call scans the WHOLE (mode, table)
-- partition and heap-fetches losers to evaluate the level filter.
-- With BETWEEN the same index becomes a true range seek: cost is
-- O(rows in the level window) instead of O(rows in the band). At 10k
-- queued players in one band that is the difference between a fast
-- call and a slow one — and find_match runs every 2 s per searcher.
-- EQUIVALENCE: level is integer NOT NULL (schema-p2p.sql), so
-- abs(a - b) <= w  <=>  b - w <= a <= b + w exactly, for every
-- window (0 strict / 2 normal / 4 widened). No pairing changes.
--
-- CHANGE 2 — ghost-row filter on opponents:
--   and q.created_at > now() - interval '10 minutes'
-- WHY: a crashed/force-closed client leaves its queue row behind
-- (the client deletes its row on a clean cancel/timeout, but a crash
-- cannot). Until cleanup_stale_matchmaking() runs — opportunistic
-- only, at search start, and UNRUN live at the time of writing —
-- find_match could pair a live player with that ghost: the match
-- forms, the opponent never joins, and the live player waits out
-- the VS screen. The 10-minute bound is safe: the client search
-- timeout is 120 s (P2P_SEARCH_TIMEOUT, scripts/net_client.gd), so
-- no live searcher ever has a queue row older than ~2 minutes; a
-- row older than 10 minutes is definitionally abandoned. The
-- caller's OWN row (`me`) is NOT filtered — the caller is live by
-- definition, having just made this call.
-- NOTE: this does NOT replace cleanup_stale_matchmaking() — the
-- ghost row still needs deleting (it stays queued and is re-checked
-- on every call). It only guarantees a ghost can never be PAIRED.
--
-- VERIFICATION (run after applying, in the same SQL editor session):
--   1. Function carries both lock clauses AND both v3 changes:
--      SELECT pg_get_functiondef(oid) FROM pg_proc
--      WHERE proname = 'find_match';
--      -- must contain "for update" (me lookup),
--      -- "for update skip locked" (opponents subquery),
--      -- "q.level between me.level" and
--      -- "q.created_at > now() - interval '10 minutes'".
--      -- must NOT contain "abs(q.level".
--   2. Planner uses the pairing index as a range seek:
--      EXPLAIN SELECT * FROM public.matchmaking_queue
--        WHERE mode = '2p' AND "table" = 0
--          AND level BETWEEN 3 AND 7
--          AND created_at > now() - interval '10 minutes'
--        ORDER BY created_at LIMIT 1 FOR UPDATE SKIP LOCKED;
--      -- Expect: Index Scan using matchmaking_queue_pairing_idx
--      -- (NOT a Seq Scan, NOT a scan of the whole partition).
--   3. Ghost never pairs: queue a fresh player A and a second fresh
--      player B plus a third row backdated 11 minutes (UPDATE
--      matchmaking_queue SET created_at = now() - interval '11 minutes'
--      WHERE id = <ghost>); call find_match as A — the match must
--      contain A + B, never the ghost.
-- ==========================================================================

-- Same signature as the composite-fix version, so CREATE OR REPLACE
-- suffices (no DROP needed — there is exactly one overload).
create or replace function public.find_match(p_mode text, p_widen boolean default false, p_strict boolean default false)
returns jsonb
language plpgsql security definer as $$
declare
  me public.matchmaking_queue%rowtype;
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
begin
  -- SCALE FIX 1: lock the caller's own queue row (blocking). See header.
  select * into me from public.matchmaking_queue where id = auth.uid() for update;
  if not found then
    return jsonb_build_object('matched', false, 'error', 'You are not in the queue.');
  end if;
  -- SCALE FIX 2: lock only the `need` oldest unlocked opponents.
  -- Same predicate and FIFO order as before; the full-partition
  -- array_agg is replaced by a LIMITed locked subquery, so a
  -- concurrent call skips these rows instead of pairing them twice.
  select array_agg(s.q order by (s.q).created_at)
    into others
    from (select q
            from public.matchmaking_queue q
           where q.mode = p_mode
             and q."table" = me."table"
             and q.id <> me.id
             and q.level between me.level - window_size and me.level + window_size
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
NOTIFY pgrst, 'reload schema';
