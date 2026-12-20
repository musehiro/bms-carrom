-- ==========================================================================
-- BMS Carrom — find_match v6: HIGH-STAKE BIG-LEVEL + PAID-DISC pairing
-- (user CORRECTED rule, 2026-12-18 Colombo, superseding BOTH his
-- level±2 idea and the random-any-level rule from earlier that day:
-- a player staking a large amount is a BIG-LEVEL player who has
-- earned his money and plays with a disc he PAID for, and the
-- opponent is the same; the disguised bot after the 10 s wait is
-- the same way — that half is client-side, BotIdentity).
-- Live project ONLY: qigrifiqtarjgklfxmfg. Never run against
-- hyhlhngybzwnungnshff (dead project).
-- *** NEEDS LIVE APPLICATION in the Supabase dashboard SQL editor:
-- *** until this file is applied, the live server still pairs
-- *** high-stake searches inside the ±2/±4 level window (the v5
-- *** any-level file was never applied and must NOT be applied
-- *** now — this v6 supersedes it). The client needs NO change
-- *** for this (stake read off the caller's queue row, no new RPC
-- *** argument), so old and new builds both keep working before
-- *** and after application; the client also refuses a handed
-- *** small-level/free-disc high-stake opponent on its own.
--
-- RULE: in high-stake / big-amount matches (stake >= 1000, the
-- existing top matchmaking band — Stakes.HIGH_STAKE_MIN) a real
-- match pairs only players who BOTH qualify: level >= 20
-- (Stakes.BIG_LEVEL_MIN, Platinum rank) AND an OWNED paid disc
-- equipped (striker02..20 or a legacy paid disc; the free
-- classic/striker01 never qualifies). Qualification is judged
-- off the cloud PROFILES row (xp -> level, owned_strikers +
-- equipped_striker), never off the claimed queue level, so a
-- modified client cannot claim its way in. Among qualified
-- players there is no level window (Lv20 may meet Lv45); an
-- unqualified player is never paired for real at high stake
-- (their 10 s fallback bot is big-level with a big paid disc).
-- Below high stake the ±2 window (±4 widened) is unchanged and
-- discs are not judged. p_strict (SAME LEVEL) stays same-level
-- only, and at high stake ALSO needs both sides qualified.
-- players_json now also carries each seat's equipped striker
-- (from the profile) so the client guard + own-disc display can
-- see it; older clients ignore the extra key.
--
-- WHAT CHANGES vs 2026-12-02-find-match-equal-stake.sql (v4):
-- ONLY the opponents predicate (+ the striker key above). Equal
-- stake, dedupe pre-check, coin check, ghost-row filter, locks,
-- matches INSERT and return shape are identical. Signature
-- unchanged, so CREATE OR REPLACE suffices.
--
-- VERIFICATION (run after applying, in the same SQL editor session):
--   1. SELECT pg_get_functiondef(oid) FROM pg_proc
--      WHERE proname = 'find_match';
--      -- must contain "me.stake >= 1000", ">= 20" and
--      -- "q.stake = me.stake"; the BETWEEN must sit in the else
--      -- branch only.
--   2. High stake, both qualified pair: A (profile xp >= 9500 =
--      Lv20, owned+equipped striker10, queue stake 5000) + B
--      (Lv45, striker20, stake 5000) — matched:true.
--   3. High stake, one side small/free never pairs: A Lv3
--      striker01 stake 15000 + B Lv38 striker15 stake 15000 —
--      matched:false both ways, rows stay queued. Same when A
--      is Lv30 but equips the free striker01, or equips a paid
--      disc that is not in owned_strikers.
--   4. Below high stake unchanged: Lv5 vs Lv7 stake 500 pairs;
--      Lv1 vs Lv40 stake 999 refuses even widened.
--   5. Strict: Lv25+paid vs Lv25+paid stake 50000 p_strict pairs;
--      Lv5 vs Lv5 stake 50000 p_strict refuses (not big level).
--   6. 4p high stake: four qualified players stake 10000 form
--      one match; replacing any one with Lv10/free refuses.
--   The mock mirrors all of (2)-(6): tests/mock_supabase.py
--   find_match_impl + tests/dec18_highstake_mock_test.py.
-- ==========================================================================

create or replace function public.find_match(p_mode text, p_widen boolean default false, p_strict boolean default false)
returns jsonb
language plpgsql security definer as $$
declare
  me public.matchmaking_queue%rowtype;
  -- Dec 18 corrected high-stake rule: window_size is only
  -- consulted below the high-stake line (see the predicate).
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
             and (case
                    when me.stake >= 1000 then
                      -- BOTH sides qualified (big level + owned
                      -- paid disc equipped, judged off profiles);
                      -- strict also needs the same level.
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
