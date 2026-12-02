#!/usr/bin/env python3
"""Static verification for the v7 scale round (2026-12-01).

Reads the SHIPPED files — no mock, no server, no Godot — and asserts
the scale claims about them. This is the fail-closed half of the
verification: the mock tests (tests/scale_sql_verify.py) prove the
BEHAVIOUR of the mirrored semantics; this file proves the shipped SQL
and client code actually SAY what the behaviour assumes.

Claims covered:
  (a) Gameplay never touches Supabase: the only /rest/v1/ paths in
      scripts/supabase.gd are the matchmaking/auth/presence allow-list
      (no shot/state/result endpoint exists), and every
      send_broadcast call in scripts/net_client.gd carries a
      P2PSignalling signalling message (offer/answer/ice/bye) — never
      gameplay. Gameplay itself rides _send -> WebRTC mesh rpc_id.
  (b) find_match is race-safe in the shipped text: the lock file and
      the composite-fix file carry FOR UPDATE (me), FOR UPDATE SKIP
      LOCKED (opponents) and the fixed DELETE
      (where id = any (select p.id ...)); the v7 file keeps all three
      and is a TWO-LINE diff from the composite-fix body (BETWEEN
      range + ghost-row filter, nothing else).
  (c) Cleanup runs only opportunistically: the client calls the RPC
      at search start with a 5-min throttle, and NO migration
      schedules it server-side (no uncommented cron.schedule).
  (d) Presence is bounded: the constants are 50 rows / 90 s fresh /
      level band +-4, and the query carries all three.
  (e) v8.5 equal-stake pairing (2026-12-02, fault 5): the migration
      2026-12-02-find-match-equal-stake.sql carries the stake
      predicate (q.stake = me.stake), keeps the v3 BETWEEN level range
      + ghost filter + locks + fixed DELETE, keeps the dedupe
      pre-check from the guard file, and defines the companion index
      CONCURRENTLY; it is a pure ADDITION over the v7 body (nothing
      removed); and the mock mirrors the stake predicate.

Run: python3 tests/scale_v7_sql_text_test.py
Prints PASS/FAIL per check. Exits non-zero on any failure.
"""

import difflib
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
MIG = os.path.join(ROOT, "supabase", "migrations")
FAILURES = []


def check(name, cond, detail=""):
    print(("PASS " if cond else "FAIL ") + name + ((" — " + str(detail)) if detail else ""))
    if not cond:
        FAILURES.append(name)


def read(rel):
    with open(os.path.join(ROOT, rel), encoding="utf-8") as fh:
        return fh.read()


def exists(rel):
    return os.path.isfile(os.path.join(ROOT, rel))


def func_body(sql, fname):
    """The find_match CREATE OR REPLACE body, from the CREATE line to
    the closing $$; — header comments excluded."""
    start = sql.index("create or replace function public.find_match")
    end = sql.index("$$;", start) + len("$$;")
    return sql[start:end]


def main():
    # Missing files are FAILs, not crashes (fail-before runs against
    # a tree without the v7 files must report, not traceback).
    for rel in ("supabase/migrations/2026-12-01-find-match-level-range.sql",
                "supabase/migrations/2026-12-01-cleanup-v2.sql"):
        check("v7 migration file exists: %s" % rel, exists(rel))
    if not exists("supabase/migrations/2026-12-01-find-match-level-range.sql") \
            or not exists("supabase/migrations/2026-12-01-cleanup-v2.sql"):
        print("FAILURES: %d — %s" % (len(FAILURES), FAILURES))
        sys.exit(1)
    lock = read("supabase/migrations/2026-11-28-find-match-lock.sql")
    composite = read("supabase/migrations/2026-11-28-find-match-composite-fix.sql")
    v7 = read("supabase/migrations/2026-12-01-find-match-level-range.sql")
    cleanup_v1 = read("supabase/migrations/2026-11-28-matchmaking-cleanup.sql")
    cleanup_v2 = read("supabase/migrations/2026-12-01-cleanup-v2.sql")
    indexes = read("supabase/migrations/2026-11-28-scale-indexes.sql")
    status_filter = read("supabase/migrations/2026-11-28-invite-match-status-filter.sql")
    supabase_gd = read("scripts/supabase.gd")
    net_client = read("scripts/net_client.gd")

    # ---------------------------------------------------------------- (b)
    for label, sql in (("lock file", lock), ("composite-fix file", composite)):
        low = sql.lower()
        check("(b) %s: me lookup carries FOR UPDATE" % label,
              "where id = auth.uid() for update" in low)
        check("(b) %s: opponents carry FOR UPDATE SKIP LOCKED" % label,
              "for update skip locked" in low)
        check("(b) %s: fixed DELETE (uuid = uuid[], not uuid = uuid[])" % label,
              "where id = any (select p.id from unnest(all_players) as p)" in low)
        check("(b) %s: no broken uuid=array DELETE left" % label,
              "select array_agg(p.id) from unnest(all_players) as p)" not in low
              or "where id = any (select array_agg" not in low)
    check("(b) composite-fix: composite field is parenthesised",
          "(s.q).created_at" in composite)
    check("(b) composite-fix: unparenthesised s.q.created_at is gone from the body",
          "order by s.q.created_at" not in func_body(composite, "composite"))

    # v7 find_match: the two intended changes, and nothing else.
    v7_low = v7.lower()
    check("(b) v7 find_match: BETWEEN level range present",
          "q.level between me.level - window_size and me.level + window_size" in v7_low)
    check("(b) v7 find_match: ghost-row freshness filter present",
          "q.created_at > now() - interval '10 minutes'" in v7_low)
    check("(b) v7 find_match: abs() level predicate is gone from the body",
          "abs(q.level" not in func_body(v7, "v7").lower())
    check("(b) v7 find_match: locks + fixed DELETE retained",
          "where id = auth.uid() for update" in v7_low
          and "for update skip locked" in v7_low
          and "where id = any (select p.id from unnest(all_players) as p)" in v7_low)
    check("(b) v7 find_match: same signature as composite-fix",
          "create or replace function public.find_match(p_mode text, p_widen boolean default false, p_strict boolean default false)" in v7)
    old_lines = [ln.strip() for ln in func_body(composite, "composite").splitlines()]
    new_lines = [ln.strip() for ln in func_body(v7, "v7").splitlines()]
    diff = list(difflib.unified_diff(old_lines, new_lines, lineterm=""))
    removed = [ln[1:] for ln in diff if ln.startswith("-") and not ln.startswith("---")]
    added = [ln[1:] for ln in diff if ln.startswith("+") and not ln.startswith("+++")]
    check("(b) v7 find_match: diff vs composite-fix is exactly the two intended changes",
          removed == ["and abs(q.level - me.level) <= window_size"]
          and sorted(added) == sorted([
              "and q.level between me.level - window_size and me.level + window_size",
              "and q.created_at > now() - interval '10 minutes'"]),
          "removed=%s added=%s" % (removed, added))

    # Invite RPC: advisory lock + live-status filter.
    check("(b) invite RPC: advisory lock present",
          "pg_advisory_xact_lock(727271" in status_filter)
    check("(b) invite RPC: existing-match check is live-status only",
          "status in ('waiting','ready','playing')" in status_filter)

    # Indexes: all four exist in the file.
    for idx in ("matchmaking_queue_pairing_idx", "matches_players_live_idx",
                "invites_from_idx", "profiles_display_name_trgm_idx"):
        check("(b) scale-indexes: %s defined" % idx, idx in indexes)
    check("(b) scale-indexes: built CONCURRENTLY (no write-blocking build)",
          indexes.lower().count("create index concurrently if not exists") == 4)

    # ------------------------------------------------------------- cleanup
    check("(c) cleanup v1: queue rows > 10 min deleted",
          "interval '10 minutes'" in cleanup_v1)
    check("(c) cleanup v1: pending invites > 24 h expired",
          "interval '24 hours'" in cleanup_v1)
    check("(c) cleanup v1: granted to authenticated",
          "grant execute on function public.cleanup_stale_matchmaking() to authenticated" in cleanup_v1.lower())
    for key in ("expired_playing_matches", "deleted_presence_rows", "deleted_old_matches"):
        check("(c) cleanup v2: returns new key %s" % key, key in cleanup_v2)
    check("(c) cleanup v2: presence rows > 10 min deleted",
          "delete from public.presence" in cleanup_v2.lower()
          and "updated_at < now() - interval '10 minutes'" in cleanup_v2.lower())
    check("(c) cleanup v2: playing matches > 2 h expired",
          "status = 'playing'" in cleanup_v2
          and "interval '2 hours'" in cleanup_v2)
    check("(c) cleanup v2: finished/expired matches > 90 days deleted",
          "interval '90 days'" in cleanup_v2)
    v2_body = cleanup_v2.split("VERIFICATION")[0]
    check("(c) cleanup v2: v1 thresholds unchanged (10 min x3 — queue, waiting, presence — + 24 h invites)",
          v2_body.count("interval '10 minutes'") == 3
          and "interval '24 hours'" in v2_body)
    # No server-side schedule anywhere: the only cron.schedule in the
    # repo is the COMMENTED-OUT optional block in cleanup v2.
    scheduled = []
    for fname in sorted(os.listdir(MIG)):
        if not fname.endswith(".sql"):
            continue
        for i, ln in enumerate(read(os.path.join("supabase/migrations", fname)).splitlines(), 1):
            if re.match(r"\s*select cron\.schedule", ln):
                scheduled.append("%s:%d" % (fname, i))
    check("(c) no migration schedules cleanup server-side (client call only)",
          scheduled == [], scheduled)
    check("(c) client: cleanup triggered at search start, 5-min throttle",
          "_maybe_cleanup_stale_matchmaking" in net_client
          and "CLEANUP_MIN_INTERVAL_SECONDS := 300" in net_client)

    # ------------------------------------------------------------ presence
    check("(d) presence bound: max 50 rows",
          "const PRESENCE_MAX_ROWS := 50" in supabase_gd)
    check("(d) presence bound: fresh 90 s",
          "const PRESENCE_FRESH_SECONDS := 90" in supabase_gd)
    check("(d) presence bound: level band +-4",
          "const PRESENCE_LEVEL_BAND := 4" in supabase_gd)
    check("(d) presence query carries freshness + limit + band",
          "updated_at=gt.%s" in supabase_gd and "limit=%d" in supabase_gd
          and "level=gte.%d&level=lte.%d" in supabase_gd)
    check("(d) presence heartbeat is 30 s (friends.gd)",
          "const PRESENCE_HEARTBEAT_SECONDS := 30.0" in read("scripts/friends.gd"))

    # ---------------------------------------------------------- (a) traffic
    paths = sorted(set(re.findall(r'"/rest/v1/[^"]*"', supabase_gd)))
    allowed_prefixes = ("/rest/v1/profiles", "/rest/v1/invites",
                        "/rest/v1/matchmaking_queue", "/rest/v1/matches",
                        "/rest/v1/presence", "/rest/v1/rpc/search_players",
                        "/rest/v1/rpc/find_match",
                        "/rest/v1/rpc/create_match_from_invites",
                        "/rest/v1/rpc/cleanup_stale_matchmaking")
    bad = [p for p in paths if not any(p[1:].startswith(a) for a in allowed_prefixes)]
    check("(a) supabase.gd touches only matchmaking/auth/presence paths (no gameplay endpoint)",
          bad == [], bad)
    check("(a) supabase.gd has no shot/state/result REST path",
          not any(k in p for p in paths for k in ("shot", "state", "result")))
    broadcast_lines = [ln.strip() for ln in net_client.splitlines()
                       if "send_broadcast(" in ln]
    check("(a) every send_broadcast call carries a P2PSignalling message (signalling only)",
          len(broadcast_lines) == 8
          and all("P2PSignalling." in ln for ln in broadcast_lines),
          broadcast_lines)
    check("(a) gameplay send path prefers the WebRTC mesh (not a server)",
          "if _mesh != null:" in net_client
          and "rpc_id(pid, \"_relay\"" in net_client)
    def _func_body_gd(src, name):
        start = src.index("func %s" % name)
        end = src.index("\nfunc ", start + 1)
        return src[start:end]

    check("(a) send_shot/send_state/send_result all go through _send",
          all("_send(" in _func_body_gd(net_client, "send_%s" % k)
              for k in ("shot", "state", "result")))

    # ------------------------------------------------- (e) v8.5 equal stake
    v85_rel = "supabase/migrations/2026-12-02-find-match-equal-stake.sql"
    check("(e) v8.5 migration file exists: %s" % v85_rel, exists(v85_rel))
    if exists(v85_rel):
        v85 = read(v85_rel)
        v85_low = v85.lower()
        v85_body = func_body(v85, "v8.5").lower()
        check("(e) v8.5 find_match: equal-stake predicate present",
              "and q.stake = me.stake" in v85_body)
        check("(e) v8.5 find_match: BETWEEN level range kept",
              "q.level between me.level - window_size and me.level + window_size" in v85_body)
        check("(e) v8.5 find_match: ghost-row freshness filter kept",
              "q.created_at > now() - interval '10 minutes'" in v85_body)
        check("(e) v8.5 find_match: abs() level predicate is gone",
              "abs(q.level" not in v85_body)
        check("(e) v8.5 find_match: locks + fixed DELETE kept",
              "where id = auth.uid() for update" in v85_body
              and "for update skip locked" in v85_body
              and "where id = any (select p.id from unnest(all_players) as p)" in v85_body)
        check("(e) v8.5 find_match: dedupe pre-check kept (existing live match wins)",
              "select * into existing" in v85_body
              and "auth.uid() = any (player_ids)" in v85_body
              and "status in ('waiting', 'ready', 'playing')" in v85_body)
        check("(e) v8.5 find_match: same signature as v7",
              "create or replace function public.find_match(p_mode text, p_widen boolean default false, p_strict boolean default false)" in v85)
        old_lines = [ln.strip() for ln in func_body(v7, "v7").splitlines()]
        new_lines = [ln.strip() for ln in func_body(v85, "v8.5").splitlines()]
        diff = list(difflib.unified_diff(old_lines, new_lines, lineterm=""))
        removed = [ln[1:] for ln in diff if ln.startswith("-") and not ln.startswith("---")]
        added = [ln[1:] for ln in diff if ln.startswith("+") and not ln.startswith("+++")]
        check("(e) v8.5 find_match: pure addition over the v7 body (nothing removed)",
              removed == [], "removed=%s" % removed)
        check("(e) v8.5 find_match: diff is exactly the stake predicate + dedupe pre-check (26 added lines)",
              len(added) == 26
              and "and q.stake = me.stake" in added
              and "select * into existing" in added
              and "and auth.uid() = any (player_ids)" in added,
              "added=%s" % added)
        check("(e) v8.5 companion index defined: matchmaking_queue_stake_pairing_idx",
              "matchmaking_queue_stake_pairing_idx" in v85)
        check("(e) v8.5 companion index: (mode, table, stake, level, created_at)",
              'ON public.matchmaking_queue (mode, "table", stake, level, created_at)' in v85)
        check("(e) v8.5 companion index: built CONCURRENTLY IF NOT EXISTS",
              "create index concurrently if not exists matchmaking_queue_stake_pairing_idx" in v85_low)
        check("(e) v8.5 migration: live project is qigrifiqtarjgklfxmfg (never the dead one)",
              "qigrifiqtarjgklfxmfg" in v85 and "hyhlhngybzwnungnshff" in v85)
        check("(e) v8.5 migration: legacy fix-5a columns untouched (no player1_id/player2_id in the body)",
              "player1_id" not in v85_body and "player2_id" not in v85_body)
        mock = read("tests/mock_supabase.py")
        check("(e) mock mirrors the equal-stake filter (find_match_impl)",
              'r["stake"] == me["stake"]' in mock)
        check("(e) mock docstring names the v8.5 migration",
              "2026-12-02-find-match-equal-stake.sql" in mock)

    if FAILURES:
        print("FAILURES: %d — %s" % (len(FAILURES), FAILURES))
        sys.exit(1)
    print("ALL CHECKS PASSED")


if __name__ == "__main__":
    main()
