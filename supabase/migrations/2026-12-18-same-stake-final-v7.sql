-- ==========================================================================
-- BMS Carrom — FINAL same-stake rule v7 (user, 2026-12-18 14:20-14:21
-- Asia/Colombo): in EVERY coin-stake match the opponent must have put
-- in EXACTLY the same stake amount; never pair different stakes. A
-- real same-stake player is searched for 10 seconds first (client
-- MATCHMAKING_REAL_SEARCH_S); only then does a disguised bot drop in
-- carrying that same stake, level about 2-3 below to 2-or-more above
-- the player's, premium/paid items for that level+stake, playing
-- superbly (client BotIdentity + Stakes.bot_level_band/bot_item_tier;
-- bot-claim lock unchanged). This sits ON TOP of the earlier Dec 18
-- high-stake rule — both hold together.
-- Live project ONLY: qigrifiqtarjgklfxmfg. Never hyhlhngybzwnungnshff
-- (dead). This v7 SUPERSEDES/INCLUDES the unapplied v6
-- (2026-12-18-find-match-high-stake-big-level-paid-disc.sql): apply
-- THIS file only. The v5 any-level file stays DO NOT APPLY.
-- Schema, bot-claim lock and the Dec 18 registration reset (zero
-- profiles) are untouched; no registrations are recreated.
--
-- SERVER RULES in this file:
--  1. find_match: q.stake = me.stake at EVERY amount (never widens);
--     high stake (>=1000) both sides big-level Lv20+ with an OWNED
--     paid disc equipped (judged off profiles, no level window);
--     below that +-2 (+-4 widened); p_strict same level (+qualified
--     at high stake). Dedupe, coin check, ghost filter, locks and
--     return shape unchanged from v6/v4.
--  2. create_match_from_invites: every invite row must carry EXACTLY
--     the inviter's stake or the match is refused (client acceptor
--     mirrors the inviter's stake; this is the server backstop).
-- VERIFY after applying: pg_get_functiondef for both functions must
-- contain "q.stake = me.stake", "me.stake >= 1000", ">= 20" and
-- "inv.stake <> inviter_stake". Mock mirror:
-- tests/mock_supabase.py + tests/dec18_samestake_mock_test.py.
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

create or replace function public.create_match_from_invites(p_group_id uuid)
returns jsonb
language plpgsql security definer as $$
declare
  existing public.matches%rowtype;
  inv_rows public.invites[];
  inv public.invites%rowtype;
  inviter_id uuid;
  inviter_name text;
  inviter_level int;
  inviter_stake int;
  players_json jsonb := '[]'::jsonb;
  ids uuid[] := '{}';
  prof public.profiles%rowtype;
  match_id uuid;
  seat int := 0;
  i int;
begin
  -- ROUND 4: serialize concurrent calls for THIS group. Two calls
  -- for the same group run one after the other; the second re-checks
  -- `existing` below and returns the first call's match instead of
  -- inserting a duplicate. Lock key: fixed namespace 727271 (the
  -- Carrom project tag) + a hash of the group id, so different
  -- groups never block each other. The lock is released at
  -- transaction end (xact lock) — no manual unlock needed.
  PERFORM pg_advisory_xact_lock(727271, hashtext(p_group_id::text));

  -- SCALE FIX: only a LIVE match counts as existing. A match in
  -- 'expired' (or 'finished') must not be returned — the client
  -- cannot join it, and returning it would wedge the group forever.
  select * into existing from public.matches where group_id = p_group_id and status in ('waiting','ready','playing') limit 1;
  if found then
    return jsonb_build_object('ok', true, 'match_id', existing.id, 'players', existing.players);
  end if;
  select array_agg(r order by r.created_at)
    into inv_rows
    from public.invites r
    where r.group_id = p_group_id;
  if inv_rows is null or array_length(inv_rows, 1) is null then
    return jsonb_build_object('ok', false, 'error', 'No invites in this group.');
  end if;
  for i in 1..array_length(inv_rows, 1) loop
    if inv_rows[i].status <> 'accepted' then
      return jsonb_build_object('ok', false, 'error', 'Not everyone has accepted yet.');
    end if;
  end loop;
  inviter_id := inv_rows[1].from_id;
  inviter_name := inv_rows[1].from_name;
  inviter_stake := inv_rows[1].stake;
  select * into prof from public.profiles where id = inviter_id;
  inviter_level := case when found then (prof.xp / 500 + 1) else 1 end;
  if not found or inviter_stake < 0 or inviter_stake > coalesce(prof.coins, 0) then
    return jsonb_build_object('ok', false, 'error', 'The inviter staked more coins than they own.');
  end if;
  players_json := players_json || jsonb_build_object(
    'id', inviter_id, 'name', inviter_name,
    'level', inviter_level, 'stake', inviter_stake, 'seat', 0);
  ids := array_append(ids, inviter_id);
  seat := 1;
  for i in 1..array_length(inv_rows, 1) loop
    inv := inv_rows[i];
    -- Dec 18 FINAL same-stake rule: every seat stakes EXACTLY
    -- the inviter's amount; a different stake refuses the match.
    if inv.stake <> inviter_stake then
      return jsonb_build_object('ok', false, 'error', 'Different stake — every player must stake exactly the same amount.');
    end if;
    select * into prof from public.profiles where id = inv.to_id;
    if not found or inv.stake < 0 or inv.stake > coalesce(prof.coins, 0) then
      return jsonb_build_object('ok', false, 'error', 'A player staked more coins than they own.');
    end if;
    players_json := players_json || jsonb_build_object(
      'id', inv.to_id, 'name', inv.to_name,
      'level', (prof.xp / 500 + 1), 'stake', inv.stake, 'seat', seat);
    ids := array_append(ids, inv.to_id);
    seat := seat + 1;
  end loop;
  insert into public.matches (group_id, mode, "table", player_ids, players, status)
  values (p_group_id,
          inv_rows[1].mode,
          0,
          ids, players_json, 'waiting')
  returning id into match_id;
  return jsonb_build_object('ok', true, 'match_id', match_id, 'players', players_json);
end;
$$;

-- Backstop (unchanged): at most ONE live match per group.
CREATE UNIQUE INDEX IF NOT EXISTS matches_one_live_per_group
  ON public.matches (group_id)
  WHERE status IN ('waiting', 'ready', 'playing');

NOTIFY pgrst, 'reload schema';
