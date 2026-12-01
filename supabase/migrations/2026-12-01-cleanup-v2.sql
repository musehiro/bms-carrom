-- ==========================================================================
-- BMS Carrom — cleanup_stale_matchmaking() v2: presence + stuck games +
-- history retention
-- Date: 2026-12-01 (v7 scale-verification round).
-- Live project ONLY: qigrifiqtarjgklfxmfg. Never run against
-- hyhlhngybzwnungnshff (dead project).
-- Run AFTER supabase/migrations/2026-11-28-matchmaking-cleanup.sql
-- (v1 — which is itself UNRUN live at the time of writing; if v1 was
-- never applied, this file applies the whole function on its own: it
-- is a full CREATE OR REPLACE, not a delta).
--
-- WHAT v2 ADDS (v1's three steps are unchanged — same thresholds,
-- same semantics; the mock + tests assert the v1 counts still hold):
--   4. DELETEs presence rows with updated_at older than 10 minutes.
--      WHY: presence has NO cleanup anywhere. A crashed client never
--      runs delete_presence (friends.gd only deletes on a clean
--      stop_listening), so every crash leaves a row forever — the
--      table grows by one row per crashed session, unbounded, for
--      the life of the game. The list query filters to 90 s fresh
--      rows so reads stay correct, but the table itself never
--      shrinks. 10 minutes is safely dead: heartbeat is every 30 s
--      and the lobby treats >90 s as offline, so a row un-updated
--      for 10 minutes belongs to nobody online.
--   5. Expires 'playing' matches older than 2 hours.
--      WHY: nothing in the current client ever SETS 'playing'
--      (matches sit at 'waiting' until cleanup expires them; the
--      only matches PATCH in the client is the RLS-blocked
--      expire_match), so any 'playing' row is legacy or wedged —
--      and a wedged one pollutes poll_matches_for_me forever:
--      pick_match_row (scripts/match_state.gd) has no age check and
--      will join the newest joinable row, even a dead one. 2 hours
--      is far above any real Carrom game (minutes); a live game is
--      never touched.
--   6. DELETEs 'finished' / 'expired' matches older than 90 days.
--      WHY: matches history is otherwise unbounded — one row per
--      match played, forever, on the free tier's 500 MB database.
--      Nothing reads old finished/expired matches: every matches
--      read in the client is a live-status poll or a get-by-id for
--      the CURRENT session's match (grep: poll_matches_for_me,
--      poll_matches_by_group, get_match_by_id in net_client.gd);
--      stats live on profiles, not on the matches table. 90 days
--      keeps ample history for any debugging.
--
-- RETURN SHAPE: v1's keys are unchanged; three keys are ADDED
-- (expired_playing_matches, deleted_presence_rows,
-- deleted_old_matches). The client only logs the v1 keys
-- (supabase.gd call_cleanup_stale_matchmaking), so additive keys
-- are safe; the mock + tests assert the full v2 shape.
--
-- CALLER (unchanged): opportunistic client call at search start
-- (Net._maybe_cleanup_stale_matchmaking, 5-min per-client throttle).
-- That is still the ONLY trigger — there is no server schedule.
-- A pg_cron schedule would close the "no search, no cleanup" gap,
-- but third-party sources conflict on whether pg_cron is available
-- on the Supabase free tier, so it is NOT depended on here: the
-- optional schedule below is commented out — enable it from the
-- dashboard (Database -> Extensions -> pg_cron, then the SQL
-- Editor) ONLY after confirming the extension is available on this
-- project's plan, and verify with the check in §2 below.
--
--   -- OPTIONAL (dashboard only, after confirming pg_cron exists):
--   -- select cron.schedule('cleanup-stale-matchmaking', '*/10 * * * *',
--   --   $$select public.cleanup_stale_matchmaking()$$);
--
-- IDEMPOTENCY: re-running it immediately after a run returns all
-- counts as 0.
-- ==========================================================================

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
  -- 1. Ghost queue rows: abandoned searches (no age filter in find_match
  --    v2; v3 adds the filter, but the row still needs deleting).
  delete from public.matchmaking_queue
    where created_at < now() - interval '10 minutes';
  get diagnostics v_deleted_queue_rows = row_count;

  -- 2. Wedged 'waiting' matches: never started (force-close mid-match).
  -- 'expired' is outside the matches_one_live_per_group predicate, so
  -- this can never block a future match for the same group.
  update public.matches
     set status = 'expired'
   where status = 'waiting'
     and created_at < now() - interval '10 minutes';
  get diagnostics v_expired_matches = row_count;

  -- 3. Unanswered invites: 'pending' forever server-side until now.
  update public.invites
     set status = 'expired'
   where status = 'pending'
     and created_at < now() - interval '24 hours';
  get diagnostics v_expired_invites = row_count;

  -- 4. V2: dead presence rows (crashed clients never delete theirs).
  -- Heartbeat is 30 s, offline threshold 90 s — 10 min is safely dead.
  delete from public.presence
    where updated_at < now() - interval '10 minutes';
  get diagnostics v_deleted_presence_rows = row_count;

  -- 5. V2: wedged 'playing' matches. Nothing in the current client
  -- sets 'playing', so any such row is legacy/wedged; a real game
  -- lasts minutes, never 2 hours.
  update public.matches
     set status = 'expired'
   where status = 'playing'
     and created_at < now() - interval '2 hours';
  get diagnostics v_expired_playing_matches = row_count;

  -- 6. V2: history retention — terminal matches older than 90 days.
  -- Nothing reads finished/expired matches (all client reads are
  -- live-status polls or the current session's match by id).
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

-- The client is signed in when it calls this (periodic cleanup tick).
GRANT EXECUTE ON FUNCTION public.cleanup_stale_matchmaking() TO authenticated;

-- PostgREST caches function signatures: reload after any function change.
NOTIFY pgrst, 'reload schema';

-- ==========================================================================
-- VERIFICATION (run after applying, in the same SQL editor session):
--   1. Function + grant exist, and the return shape carries the v2 keys:
--      SELECT pg_get_functiondef(oid) FROM pg_proc
--      WHERE proname = 'cleanup_stale_matchmaking';
--      -- must contain "deleted_presence_rows", "expired_playing_matches",
--      -- "deleted_old_matches".
--      SELECT grantee FROM information_schema.routine_privileges
--      WHERE routine_name = 'cleanup_stale_matchmaking';
--      -- must list authenticated.
--   2. If the pg_cron schedule was enabled (optional, see header):
--      SELECT jobname, schedule, active FROM cron.job
--        WHERE jobname = 'cleanup-stale-matchmaking';
--      -- exactly one row, active = true.
--   3. Dry-run counts before calling (same literals as the function):
--      SELECT (SELECT count(*) FROM public.presence
--               WHERE updated_at < now() - interval '10 minutes')
--             AS presence_rows_to_delete,
--             (SELECT count(*) FROM public.matches
--               WHERE status = 'playing'
--               AND created_at < now() - interval '2 hours')
--             AS playing_to_expire,
--             (SELECT count(*) FROM public.matches
--               WHERE status IN ('finished', 'expired')
--               AND created_at < now() - interval '90 days')
--             AS old_matches_to_delete;
--   4. Call it and check the returned counts match the dry run, then
--      call it again immediately: all six counts must be 0.
--      SELECT public.cleanup_stale_matchmaking();
--   5. No live game harmed: no row with status 'playing' newer than
--      2 hours may change status, and no 'waiting' row newer than
--      10 minutes may change status:
--      SELECT count(*) FROM public.matches WHERE status = 'expired'
--        AND created_at >= now() - interval '10 minutes';
--      -- must be 0.
-- ==========================================================================
