-- ==========================================================================
-- BMS Carrom — find_match v4: EQUAL-STAKE pairing (user rule, 2026-12-02)
-- Date: 2026-12-02 (v8.5 fault 5).
-- Live project ONLY: qigrifiqtarjgklfxmfg. Never run against
-- hyhlhngybzwnungnshff (dead project).
-- DO NOT RUN from an agent task — a human applies this in the
-- Supabase dashboard SQL editor and confirms each statement.
-- *** NEEDS LIVE APPLICATION: until this file is applied, the live
-- *** server still pairs by stake BAND, so a 250-staker can meet a
-- *** 300-staker. The client-side guard (scripts/main.gd,
-- *** _random_match_stakes_agree) refuses such a match on the phone,
-- *** but the server-side pairing is only fixed once this runs.
--
-- WHY: the 2 PLAYERS / 4 PLAYERS buttons ask for the player's stake
-- first — and the player on the other side must have put the EXACT
-- SAME amount. "You put an amount you like, and if the other person
-- put less or more, they do NOT get matched. It is according to the
-- amount you put that the other side's person gets matched — only
-- someone who put the SAME amount must get matched." (user,
-- 2026-12-02). Before this change find_match paired on stake BAND
-- (Stakes.band_for_stake: <250 / <1000 / >=1000), so a 250-staker
-- and a 300-staker shared band 1 and could be paired.
--
-- WHAT CHANGES (one predicate + a union of the two Dec-1 bodies):
--   1. EQUAL STAKE (new): the opponents subquery gains
--        and q.stake = me.stake
--      The stake filter NEVER widens: the level window still widens
--      to ±4 after 30 s (and p_strict still means same level only),
--      but a 250-staker meets only 250-stakers for as long as they
--      search. No schema change was needed: matchmaking_queue.stake
--      already exists (schema-p2p.sql) and already rides with the
--      queue row (scripts/net_client.gd queue_row) — the stake was
--      carried but never matched on.
--   2. UNION BASE: this body is the v3 body from
--      2026-12-01-find-match-level-range.sql (sargable level BETWEEN
--      + 10-minute ghost-row filter + FOR UPDATE on `me` + FOR UPDATE
--      SKIP LOCKED opponents + coin check + fixed DELETE) PLUS the
--      dedupe pre-check from
--      2026-12-01-find-match-existing-match-guard.sql (return an
--      existing live match for the caller instead of pairing a
--      second one). Those two Dec-1 files diverged — each has one
--      half of the latest behaviour — so THIS file supersedes BOTH:
--      apply this ONE file instead of those two. CREATE OR REPLACE
--      suffices whichever body is live (there is exactly one
--      overload), and the signature is unchanged.
--   3. COMPANION INDEX (new): matchmaking_queue_stake_pairing_idx
--      (mode, "table", stake, level, created_at) — the equal-stake
--      predicate keeps the pairing lookup a true range seek instead
--      of a filter over the (mode, table) partition. CREATE INDEX
--      CONCURRENTLY + IF NOT EXISTS, following
--      2026-11-28-scale-indexes.sql (the SQL editor runs each
--      statement in its own transaction, so CONCURRENTLY is safe;
--      do NOT wrap this file in BEGIN ... COMMIT).
--
-- UNCHANGED: the coin check (a stake above the owner's balance is
-- deleted + unmatched), the players jsonb shape (each player's own
-- stake rides into the match), the matches INSERT column list, the
-- queue DELETE, the return shape, and the mode/level-window rules.
-- Invite matches are NOT affected: create_match_from_invites lets
-- each player stake their own amount by design — the equal-stake
-- rule is random matchmaking only.
--
-- LEGACY COLUMNS (fix 5a, separate item): the live matches table
-- also carries legacy player1_id / player2_id / stake columns,
-- populated by a separate pending item. This file does NOT touch
-- them — the INSERT column list below is unchanged — and no second
-- stake path is invented: the stake lives in matchmaking_queue.stake
-- and matches.players[].stake, as before.
--
-- VERIFICATION (run after applying, in the same SQL editor session):
--   1. Function carries the stake predicate AND both Dec-1 halves:
--      SELECT pg_get_functiondef(oid) FROM pg_proc
--      WHERE proname = 'find_match';
--      -- must contain "q.stake = me.stake",
--      -- "q.level between me.level", "for update skip locked",
--      -- "q.created_at > now() - interval '10 minutes'" and
--      -- "auth.uid() = any (player_ids)" (dedupe pre-check).
--      -- must NOT contain "abs(q.level".
--   2. Equal stakes pair: queue A (stake 250) + B (stake 250), same
--      mode/table/level — find_match as A returns matched:true with
--      both players at stake 250.
--   3. Unequal stakes NEVER pair: queue C (stake 250) + D (stake
--      300), same mode/table/level — find_match as C AND as D both
--      return matched:false, and both rows stay queued. Same-band
--      stakes (250 vs 300 share band 1) must NOT pair — that is the
--      whole point.
--   4. 4p: four players at stake 200 pair; three at 200 + one at
--      150 do NOT form a group (the 150 is never in it).
--   5. Friendly 0 pairs with 0: two players at stake 0 pair.
--   6. Planner uses the new index as a range seek:
--      EXPLAIN SELECT * FROM public.matchmaking_queue
--        WHERE mode = '2p' AND "table" = 1 AND stake = 250
--          AND level BETWEEN 3 AND 7
--          AND created_at > now() - interval '10 minutes'
--        ORDER BY created_at LIMIT 1 FOR UPDATE SKIP LOCKED;
--      -- Expect: Index Scan using matchmaking_queue_stake_pairing_idx
--      -- (NOT a Seq Scan, NOT a scan of the whole partition).
--   7. Index is valid:
--      SELECT indexrelid::regclass, indisvalid FROM pg_index
--        WHERE indexrelid::regclass::text =
--          'matchmaking_queue_stake_pairing_idx';
--      -- indisvalid must be true (if false, DROP INDEX it and
--      -- re-run that one line).
--   The mock mirrors all of (2)-(5): tests/mock_supabase.py
--   find_match_impl + tests/scale_sql_verify.py scenario (h).
-- ==========================================================================

-- Same signature as the v3 / guard versions, so CREATE OR REPLACE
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
  -- The stake filter never widens — the level window (BETWEEN, v3)
  -- is the only thing that relaxes, and only to ±4.
  select array_agg(s.q order by (s.q).created_at)
    into others
    from (select q
            from public.matchmaking_queue q
           where q.mode = p_mode
             and q."table" = me."table"
             and q.stake = me.stake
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

-- Companion index for the equal-stake predicate: the pairing lookup
-- stays a range seek on (mode, "table", stake, level, created_at).
-- CONCURRENTLY + IF NOT EXISTS, per 2026-11-28-scale-indexes.sql —
-- do NOT wrap this file in BEGIN ... COMMIT.
CREATE INDEX CONCURRENTLY IF NOT EXISTS matchmaking_queue_stake_pairing_idx
  ON public.matchmaking_queue (mode, "table", stake, level, created_at);
