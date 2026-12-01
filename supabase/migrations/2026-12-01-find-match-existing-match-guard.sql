-- ==========================================================================
-- BMS Carrom — find_match: return an existing live match instead of
-- pairing a second one (double-fire dedupe, server side)
-- Date: 2026-12-01 (v8 merge).
-- Live project ONLY: qigrifiqtarjgklfxmfg. Never run against
-- hyhlhngybzwnungnshff (dead project).
-- DO NOT RUN until the parent reviews this file.
-- Run AFTER supabase/migrations/2026-11-28-find-match-lock.sql
-- (which is itself still UNRUN as of 2026-12-01 — the FOR UPDATE /
-- SKIP LOCKED concurrency guard is NOT live either; apply that file
-- first, then this one).
--
-- WHY: on 2026-12-01 the same 2p pair got TWO matches rows, 30 s
-- apart (53f344a1 11:46:39 + 64f3aa75 11:47:09, both vishan seat 0 /
-- Bm seat 1, stakes 100/100, both status "waiting"). Root cause, from
-- the client code: a matches row is NEVER expired when a match ends
-- (nothing ever sets status to 'playing' / 'finished'), and the
-- result-screen HOME / REMATCH paths never tear Net down, so the next
-- search queue-inserts again and find_match pairs the same two
-- players a second time. The v8 client now expires finished rows and
-- polls for a live row before queueing (scripts/net_client.gd,
-- scripts/match.gd, tests/v8_match_dedupe_test_node.gd) — but no
-- client fix can close the same-second race (two phones' find_match
-- calls in flight at once), and a client that crashes mid-match can
-- never expire its row. The server must be idempotent too.
--
-- FIX (one pre-check, at the top of the function, BEFORE the `me`
-- queue-row lookup): if a live matches row ('waiting' / 'ready' /
-- 'playing') of the requested mode already contains the caller,
-- return it as the match instead of pairing anew. The check runs
-- before the queue lookup on purpose: the loser's queue row was
-- already deleted by the pairing that formed the row, so a lookup
-- first would answer "You are not in the queue." and the client
-- would re-queue — the exact path that formed the duplicate.
--   * Mode-scoped: a 2p search never gets a 4p row (and vice versa).
--   * Newest live row wins when more than one exists (a pair that
--     somehow already has two rows converges on the same one).
--   * No other behaviour changes: the body below is VERBATIM the
--     find-match-lock version (FOR UPDATE on `me`, SKIP LOCKED
--     opponents, stake check, insert, delete both queue rows) with
--     ONLY the pre-check block added at the top.
--
-- INTERACTION with the client dedupe: the client expires a finished
-- match's row at the result (and at the never-started cancel), so a
-- returned row is genuinely un-finished — re-joining it is correct,
-- and the v8 both-joined gate refunds + cancels cleanly if the peer
-- is gone. A player who abandoned a match and re-queues within the
-- row's life (<10 min, then cleanup_stale_matchmaking expires it)
-- re-joins the abandoned row instead of finding a new opponent;
-- that is the intended dedupe semantics, not a bug.
-- ==========================================================================

-- Same signature as the find-match-lock version, so CREATE OR REPLACE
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
  existing public.matches%rowtype;
begin
  -- V8 DEDUPE: an existing live match for this caller, in this mode,
  -- IS the answer — never pair a second one. Runs before the queue
  -- lookup: the pairing that formed the row already deleted the
  -- caller's queue row, so looking the queue up first would wrongly
  -- answer "You are not in the queue." and the client would re-queue
  -- into a duplicate (Dec 1: rows 53f344a1 + 64f3aa75, 30 s apart).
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
  select array_agg(s.q order by (s.q).created_at)
    into others
    from (select q
            from public.matchmaking_queue q
           where q.mode = p_mode
             and q."table" = me."table"
             and q.id <> me.id
             and abs(q.level - me.level) <= window_size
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

-- ==========================================================================
-- VERIFICATION (run after applying, in the same SQL editor session):
--   1. Function carries the dedupe pre-check:
--      SELECT pg_get_functiondef(oid) FROM pg_proc
--      WHERE proname = 'find_match';
--      -- the output must contain "existing live match" (the comment)
--      -- and "auth.uid() = any (player_ids)".
--   2. No duplicate random matches under concurrency: with two phones
--      queued, fire find_match from both at the same instant; exactly
--      ONE matches row may exist for the pair.
--   3. Re-pair guard: with a live 'waiting' row for the pair, call
--      find_match again from either phone — it must return the
--      EXISTING match_id (matched:true), not insert a second row.
--      (After the row is expired / the match finishes, a fresh search
--      pairs normally again.)
--   4. Mode scope: with a live 2p row for the pair, a find_match('4p')
--      call must NOT return it (matched:false / a 4p pairing).
-- ==========================================================================
