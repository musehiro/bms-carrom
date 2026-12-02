#!/usr/bin/env python3
"""Verification driver for the scale-SQL round (worker 5, 2026-11-28).

Spawns tests/mock_supabase.py on port 18084 (NOT the default 18080),
proves the mock now mirrors the FIXED SQL semantics, and kills the
mock when done.

  (a) concurrent find_match: 600 simultaneous searchers (one
      find_match call each, barrier-released) must produce ZERO
      duplicate matches, ZERO double-booked players, and a drained
      queue (600 players -> 300 matches).
  (b) cleanup_stale_matchmaking: stale queue rows are deleted, stale
      'waiting' matches and stale 'pending' invites expire, with the
      exact counts; fresh rows, 'playing' matches and 'accepted'
      invites are untouched; a second call returns all zeros.
  (c) invite-after-expiry: create_match_from_invites returns a FRESH
      match after the old one expired (and stays idempotent).
  (+) invite burst: 20 groups x 4 concurrent calls -> exactly 1
      match per group, all calls returning the same match id.
  (e) v7 ghost queue row (2026-12-01): a queue row older than 10 min
      is NEVER paired (mirror of
      2026-12-01-find-match-level-range.sql) — the caller pairs with
      the next-oldest FRESH opponent, and the ghost row stays queued
      (deleting it is the cleanup's job). Uses the mock-only
      p_caller_id seam to name the caller (the mock has no auth; the
      real SQL uses auth.uid()).
  (f) v7 cleanup v2 (2026-12-01): stale presence rows are deleted, a
      'playing' match older than 2 h expires, 'finished'/'expired'
      matches older than 90 days are deleted — with the v1 counts
      still exact.
  (g) v7 bounded presence list (2026-12-01): the mock now honours the
      client's bounded-list query (updated_at freshness, level band,
      limit) — the server-side bound the Nov 28 round could only prove
      by the pure test, because the mock ignored the query.
  (h) v8.5 equal-stake pairing (2026-12-02, fault 5): find_match pairs
      ONLY players who staked the EXACT same amount — same-stake 2p
      pairs, 250 vs 300 (same band 1) never pairs, same-stake 4p forms
      a group, one different stake in a 4p pool is never in the group,
      and stake 0 pairs with stake 0. Uses the mock-only p_caller_id
      seam. Level 8 isolates the (h) players from the level-5 rows
      scenario (b) left behind (same trick as (e)'s table-2).

Stale rows are produced with client-supplied created_at (the mock's
POST setdefault honours it) and the /__test__/set_created_at seam
(matches are created by the RPCs with a fresh timestamp, so they must
be backdated through the seam).

Run: python3 tests/scale_sql_verify.py [--players 600]
Prints a JSON summary block at the end. Exits non-zero on any failure.
"""

import argparse
import http.client
import json
import subprocess
import sys
import threading
import time
import uuid
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timedelta, timezone

HERE = __file__.rsplit("/", 1)[0]
MOCK = HERE + "/mock_supabase.py"
PORT = 18084
BASE = ("127.0.0.1", PORT)
FAILURES = []


def check(name, cond, detail=""):
    print(("PASS " if cond else "FAIL ") + name + ((" — " + str(detail)) if detail else ""), flush=True)
    if not cond:
        FAILURES.append(name)


class Conn:
    """One fresh HTTP/1.1 connection per use (threads must not share)."""

    def call(self, method, path, body=None):
        c = http.client.HTTPConnection(BASE[0], BASE[1], timeout=30)
        try:
            c.request(method, path,
                      body=json.dumps(body) if body is not None else None,
                      headers={"Content-Type": "application/json"})
            r = c.getresponse()
            raw = r.read()
            try:
                data = json.loads(raw.decode("utf-8")) if raw else None
            except ValueError:
                data = None
            return r.status, data
        finally:
            c.close()


def iso_ago(**kw):
    return (datetime.now(timezone.utc) - timedelta(**kw)).isoformat()


def start_mock():
    proc = subprocess.Popen(
        [sys.executable, MOCK, "--port", str(PORT)],
        stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    deadline = time.time() + 15
    while time.time() < deadline:
        try:
            st, _ = Conn().call("GET", "/health")
            if st == 200:
                return proc
        except Exception:  # noqa: BLE001 - not up yet
            time.sleep(0.2)
    proc.kill()
    raise RuntimeError("mock did not come up on port %d" % PORT)


def stop_mock(proc):
    proc.terminate()
    try:
        proc.wait(timeout=5)
    except subprocess.TimeoutExpired:
        proc.kill()
        proc.wait(timeout=5)


def fetch_matches():
    _, data = Conn().call("GET", "/rest/v1/matches?select=*")
    return data or []


def fetch_queue():
    _, data = Conn().call("GET", "/rest/v1/matchmaking_queue?select=*")
    return data or []


def fetch_invites():
    _, data = Conn().call("GET", "/rest/v1/invites?select=*")
    return data or []


def seed_player(pid, level=5, created_at=None):
    conn = Conn()
    conn.call("POST", "/rest/v1/profiles",
              {"id": pid, "display_name": "V-%s" % pid[:8],
               "coins": 100000, "xp": 2000})
    row = {"id": pid, "user_id": pid, "display_name": "V-%s" % pid[:8],
           "level": level, "table": 0, "stake": 100, "mode": "2p"}
    if created_at:
        row["created_at"] = created_at
    conn.call("POST", "/rest/v1/matchmaking_queue", row)


def make_group(accepted=True):
    """One 2p invite group with both sides accepted (or pending)."""
    inviter, invitee = str(uuid.uuid4()), str(uuid.uuid4())
    gid = str(uuid.uuid4())
    conn = Conn()
    for pid in (inviter, invitee):
        conn.call("POST", "/rest/v1/profiles",
                  {"id": pid, "display_name": "G-%s" % pid[:8],
                   "coins": 100000, "xp": 2000})
    st, data = conn.call("POST", "/rest/v1/invites",
                         {"group_id": gid, "from_id": inviter, "to_id": invitee,
                          "from_name": "Inviter", "to_name": "Invitee",
                          "mode": "2p", "stake": 0,
                          "status": "accepted" if accepted else "pending"})
    return gid, (data[0]["id"] if isinstance(data, list) and data else None)


# ------------------------------------------------------------------ (a)

def scenario_concurrent_find_match(n_players):
    print("== (a) concurrent find_match: %d simultaneous searchers ==" % n_players, flush=True)
    ids = [str(uuid.uuid4()) for _ in range(n_players)]
    with ThreadPoolExecutor(max_workers=64) as pool:
        list(pool.map(seed_player, ids))
    check("seed queue size == players", len(fetch_queue()) == n_players,
          len(fetch_queue()))

    barrier = threading.Barrier(n_players)
    answers = []
    lock = threading.Lock()

    def one(_i):
        barrier.wait(timeout=60)
        st, data = Conn().call("POST", "/rest/v1/rpc/find_match",
                               {"p_mode": "2p", "p_widen": False})
        with lock:
            answers.append((st, data if isinstance(data, dict) else {}))

    with ThreadPoolExecutor(max_workers=n_players) as pool:
        list(pool.map(one, range(n_players)))

    matched_true = sum(1 for _, d in answers if d.get("matched") is True)
    http_ok = sum(1 for st, _ in answers if st == 200)
    matches = fetch_matches()
    by_players = {}
    for row in matches:
        by_players.setdefault(tuple(sorted(row.get("player_ids", []))), []).append(row["id"])
    dup_groups = {k: v for k, v in by_players.items() if len(v) > 1}
    seen = {}
    for row in matches:
        for pid in row.get("player_ids", []):
            seen.setdefault(pid, []).append(row["id"])
    double_booked = {p: m for p, m in seen.items() if len(m) > 1}
    wrong_size = [r for r in matches if len(r.get("player_ids", [])) != 2]
    return {
        "searchers": n_players,
        "http_200_answers": http_ok,
        "matched_true_answers": matched_true,
        "matches_created": len(matches),
        "expected_matches": n_players // 2,
        "duplicate_player_sets": len(dup_groups),
        "duplicate_match_rows": sum(len(v) - 1 for v in dup_groups.values()),
        "players_double_booked": len(double_booked),
        "matches_wrong_size": len(wrong_size),
        "final_queue_size": len(fetch_queue()),
    }


# ------------------------------------------------------- (+) invite burst

def scenario_invite_burst(n_groups=20, calls_per_group=4):
    print("== (+) invite burst: %d groups x %d concurrent calls ==" % (n_groups, calls_per_group), flush=True)
    with ThreadPoolExecutor(max_workers=32) as pool:
        groups = list(pool.map(lambda _i: make_group()[0], range(n_groups)))
    barrier = threading.Barrier(n_groups * calls_per_group)
    results = []
    lock = threading.Lock()

    def one(args):
        gid, _i = args
        barrier.wait(timeout=60)
        st, data = Conn().call("POST", "/rest/v1/rpc/create_match_from_invites",
                               {"p_group_id": gid})
        with lock:
            results.append((gid, st, data if isinstance(data, dict) else {}))

    tasks = [(g, i) for g in groups for i in range(calls_per_group)]
    with ThreadPoolExecutor(max_workers=len(tasks)) as pool:
        list(pool.map(one, tasks))
    per_group = {}
    for gid, st, data in results:
        per_group.setdefault(gid, []).append((st, data))
    dup = sum(1 for gid in groups
              if len({d.get("match_id") for _, d in per_group[gid] if d.get("ok")}) > 1)
    no_match = sum(1 for gid in groups
                   if not any(d.get("ok") and d.get("match_id") for _, d in per_group[gid]))
    all_matches = fetch_matches()
    rows_per_group = {g: sum(1 for r in all_matches if r.get("group_id") == g)
                      for g in groups}
    return {
        "groups": n_groups,
        "calls_per_group": calls_per_group,
        "groups_with_more_than_one_match_id": dup,
        "groups_with_no_match": no_match,
        "max_rows_for_one_group": max(rows_per_group.values()),
        "total_rows_for_burst_groups": sum(rows_per_group.values()),
    }


# ------------------------------------------------------------------ (b)

def scenario_cleanup():
    print("== (b) cleanup_stale_matchmaking ==", flush=True)
    conn = Conn()
    # Stale queue rows (11 min old) + fresh ones.
    stale_q = [str(uuid.uuid4()) for _ in range(3)]
    fresh_q = [str(uuid.uuid4()) for _ in range(2)]
    with ThreadPoolExecutor(max_workers=8) as pool:
        list(pool.map(lambda pid: seed_player(pid, created_at=iso_ago(minutes=11)), stale_q))
        list(pool.map(seed_player, fresh_q))
    # Matches: 2 fresh waiting via the invite RPC; backdate 1 to 11 min.
    g1, _ = make_group()
    _, d1 = conn.call("POST", "/rest/v1/rpc/create_match_from_invites", {"p_group_id": g1})
    m_wait_stale = d1["match_id"]
    g2, _ = make_group()
    _, d2 = conn.call("POST", "/rest/v1/rpc/create_match_from_invites", {"p_group_id": g2})
    m_wait_fresh = d2["match_id"]
    # A 'playing' match, also 11 min old — must NOT expire.
    g3, _ = make_group()
    _, d3 = conn.call("POST", "/rest/v1/rpc/create_match_from_invites", {"p_group_id": g3})
    m_playing = d3["match_id"]
    conn.call("PATCH", "/rest/v1/matches?id=eq.%s" % m_playing, {"status": "playing"})
    conn.call("POST", "/__test__/set_created_at",
              {"table": "matches", "id": m_wait_stale, "created_at": iso_ago(minutes=11)})
    conn.call("POST", "/__test__/set_created_at",
              {"table": "matches", "id": m_playing, "created_at": iso_ago(minutes=11)})
    # Invites: 2 pending stale (25 h), 1 pending fresh, 1 accepted stale.
    stale_inv_ids = []
    for _ in range(2):
        _, inv_id = make_group(accepted=False)
        conn.call("POST", "/__test__/set_created_at",
                  {"table": "invites", "id": inv_id, "created_at": iso_ago(hours=25)})
        stale_inv_ids.append(inv_id)
    _, fresh_inv_id = make_group(accepted=False)
    _, accepted_inv_id = make_group(accepted=True)
    conn.call("POST", "/__test__/set_created_at",
              {"table": "invites", "id": accepted_inv_id, "created_at": iso_ago(hours=25)})

    st, res = conn.call("POST", "/rest/v1/rpc/cleanup_stale_matchmaking", {})
    by_id = {m["id"]: m for m in fetch_matches()}
    queue_ids = {r["id"] for r in fetch_queue()}
    inv_by_id = {r["id"]: r for r in fetch_invites()}
    # Second call must be a no-op (idempotent).
    _, res2 = conn.call("POST", "/rest/v1/rpc/cleanup_stale_matchmaking", {})
    return {
        "cleanup_http_status": st,
        "cleanup_result": res,
        "cleanup_second_call": res2,
        "stale_queue_rows_deleted": all(pid not in queue_ids for pid in stale_q),
        "fresh_queue_rows_kept": all(pid in queue_ids for pid in fresh_q),
        "stale_waiting_match_expired": by_id.get(m_wait_stale, {}).get("status") == "expired",
        "fresh_waiting_match_kept": by_id.get(m_wait_fresh, {}).get("status") == "waiting",
        "old_playing_match_kept": by_id.get(m_playing, {}).get("status") == "playing",
        "stale_pending_invites_expired": all(
            inv_by_id.get(i, {}).get("status") == "expired" for i in stale_inv_ids),
        "fresh_pending_invite_kept": inv_by_id.get(fresh_inv_id, {}).get("status") == "pending",
        "old_accepted_invite_kept": inv_by_id.get(accepted_inv_id, {}).get("status") == "accepted",
        "stale_match_row_still_exists": m_wait_stale in by_id,
    }


# ------------------------------------------------------------------ (c)

def scenario_invite_after_expiry():
    print("== (c) invite RPC after the old match expired ==", flush=True)
    conn = Conn()
    gid, _ = make_group()
    _, d1 = conn.call("POST", "/rest/v1/rpc/create_match_from_invites", {"p_group_id": gid})
    m1 = d1.get("match_id")
    conn.call("POST", "/__test__/set_created_at",
              {"table": "matches", "id": m1, "created_at": iso_ago(minutes=11)})
    _, clean = conn.call("POST", "/rest/v1/rpc/cleanup_stale_matchmaking", {})
    _, d2 = conn.call("POST", "/rest/v1/rpc/create_match_from_invites", {"p_group_id": gid})
    m2 = d2.get("match_id")
    _, d3 = conn.call("POST", "/rest/v1/rpc/create_match_from_invites", {"p_group_id": gid})
    rows = [r for r in fetch_matches() if r.get("group_id") == gid]
    by_id = {r["id"]: r for r in rows}
    return {
        "first_match_id": m1,
        "cleanup_expired_matches": (clean or {}).get("expired_matches"),
        "second_match_id": m2,
        "second_call_ok": bool(d2.get("ok")),
        "fresh_match_differs_from_expired": bool(m1 and m2 and m1 != m2),
        "third_call_same_match_id": d3.get("match_id") == m2,
        "rows_for_group": len(rows),
        "old_match_status": by_id.get(m1, {}).get("status"),
        "new_match_status": by_id.get(m2, {}).get("status"),
    }


def fetch_presence(query=""):
    path = "/rest/v1/presence" + ("?%s" % query if query else "")
    _, data = Conn().call("GET", path)
    return data or []


def seed_presence(pid, level=5, updated_at=None):
    conn = Conn()
    conn.call("POST", "/rest/v1/presence",
              {"id": pid, "display_name": "P-%s" % pid[:8],
               "level": level, "status": "online"})
    if updated_at:
        conn.call("POST", "/__test__/set_created_at",
                  {"table": "presence", "id": pid, "created_at": updated_at})


def make_match_with_status(status, **age):
    """One invite-group match, PATCHed to `status` and backdated by
    `age` (e.g. hours=3, days=100). Returns the match id."""
    conn = Conn()
    gid, _ = make_group()
    _, d = conn.call("POST", "/rest/v1/rpc/create_match_from_invites",
                     {"p_group_id": gid})
    mid = d["match_id"]
    conn.call("PATCH", "/rest/v1/matches?id=eq.%s" % mid, {"status": status})
    conn.call("POST", "/__test__/set_created_at",
              {"table": "matches", "id": mid, "created_at": iso_ago(**age)})
    return mid


# ------------------------------------------------------------------ (e)

def scenario_ghost_queue_row():
    print("== (e) v7 ghost queue row: never paired ==", flush=True)
    conn = Conn()
    # Table 2 isolates this trio from the table-0 rows scenario (b)
    # left behind (its 2 fresh rows would otherwise be opponents).
    ghost = str(uuid.uuid4())
    a = str(uuid.uuid4())
    b = str(uuid.uuid4())
    # Seed the trio directly on table 2 (seed_player hardcodes table
    # 0, and (b) left fresh table-0 rows behind that would otherwise
    # be opponents here).
    for pid, created in ((ghost, iso_ago(minutes=11)), (a, None), (b, None)):
        row = {"id": pid, "user_id": pid, "display_name": "V-%s" % pid[:8],
               "level": 5, "table": 2, "stake": 100, "mode": "2p"}
        if created:
            row["created_at"] = created
        conn.call("POST", "/rest/v1/matchmaking_queue", row)
        conn.call("POST", "/rest/v1/profiles",
                  {"id": pid, "display_name": "V-%s" % pid[:8],
                   "coins": 100000, "xp": 2000})
    st, data = conn.call("POST", "/rest/v1/rpc/find_match",
                         {"p_mode": "2p", "p_widen": False, "p_caller_id": a})
    matched_ids = {p.get("id") for p in (data or {}).get("players", [])}
    queue_ids = {r["id"] for r in fetch_queue()}
    # The ghost as caller: its own row is `me` (never age-filtered)
    # but no fresh opponent remains on table 2 — matched:false.
    _, data_ghost = conn.call("POST", "/rest/v1/rpc/find_match",
                              {"p_mode": "2p", "p_widen": False,
                               "p_caller_id": ghost})
    return {
        "find_match_http_status": st,
        "caller_a_matched": bool((data or {}).get("matched")),
        "matched_player_ids": sorted(matched_ids),
        "expected_player_ids": sorted([a, b]),
        "ghost_paired": ghost in matched_ids,
        "ghost_still_queued": ghost in queue_ids,
        "ghost_as_caller_matched": bool((data_ghost or {}).get("matched")),
    }


# ------------------------------------------------------------------ (f)

def scenario_cleanup_v2():
    print("== (f) v7 cleanup v2: presence + playing + retention ==", flush=True)
    conn = Conn()
    # Presence: 2 stale (11 min), 1 fresh.
    stale_p = [str(uuid.uuid4()) for _ in range(2)]
    fresh_p = str(uuid.uuid4())
    for pid in stale_p:
        seed_presence(pid, updated_at=iso_ago(minutes=11))
    seed_presence(fresh_p)
    # Matches: playing 3 h old (expires), finished 100 d old
    # (deleted), expired 100 d old (deleted), finished 10 d old (kept).
    m_playing_old = make_match_with_status("playing", hours=3)
    m_finished_old = make_match_with_status("finished", days=100)
    m_expired_old = make_match_with_status("expired", days=100)
    m_finished_recent = make_match_with_status("finished", days=10)
    st, res = conn.call("POST", "/rest/v1/rpc/cleanup_stale_matchmaking", {})
    by_id = {m["id"]: m for m in fetch_matches()}
    presence_ids = {r["id"] for r in fetch_presence()}
    _, res2 = conn.call("POST", "/rest/v1/rpc/cleanup_stale_matchmaking", {})
    return {
        "cleanup_http_status": st,
        "cleanup_result": res,
        "cleanup_second_call": res2,
        # Expected exact counts. The shared mock still holds the
        # earlier scenarios' rows, all fresh: (a)/(+)/ (b)/(c)/(e)
        # left only fresh 'waiting' matches, fresh queue rows and
        # fresh invites — so expired_matches / expired_invites are 0,
        # and the only stale queue row is (e)'s ghost.
        "expected_result": {"ok": True, "expired_matches": 0,
                            "expired_playing_matches": 1,
                            "deleted_queue_rows": 1, "expired_invites": 0,
                            "deleted_presence_rows": 2,
                            "deleted_old_matches": 2},
        "stale_presence_rows_deleted": all(pid not in presence_ids for pid in stale_p),
        "fresh_presence_row_kept": fresh_p in presence_ids,
        "old_playing_match_expired": by_id.get(m_playing_old, {}).get("status") == "expired",
        "old_finished_match_deleted": m_finished_old not in by_id,
        "old_expired_match_deleted": m_expired_old not in by_id,
        "recent_finished_match_kept": by_id.get(m_finished_recent, {}).get("status") == "finished",
    }


# ------------------------------------------------------------------ (g)

def presence_query(viewer_level):
    """The exact bounded-list query SupabaseClient.presence_list_path
    builds (GDScript): freshness cutoff now-90s, limit 50, level band
    viewer +-4. Returns the URL-encoded query string."""
    import urllib.parse
    since = (datetime.now(timezone.utc) - timedelta(seconds=90)).isoformat()
    q = ("select=id,display_name,level,status,updated_at"
         "&updated_at=gt.%s&order=updated_at.desc&limit=50"
         % urllib.parse.quote(since, safe=""))
    if viewer_level > 0:
        q += "&level=gte.%d&level=lte.%d" % (max(1, viewer_level - 4), viewer_level + 4)
    return q


def scenario_bounded_presence():
    print("== (g) v7 bounded presence list (server-side) ==", flush=True)
    conn = Conn()
    # 60 fresh rows, all level 10. (f)'s one leftover fresh row is
    # level 5 — outside the level-10 viewer's band, so it never
    # affects these counts.
    seeded = [str(uuid.uuid4()) for _ in range(60)]
    with ThreadPoolExecutor(max_workers=16) as pool:
        list(pool.map(lambda pid: seed_presence(pid, level=10), seeded))
    rows_band = fetch_presence(presence_query(10))
    rows_other_band = fetch_presence(presence_query(20))
    # Backdate 15 of the level-10 rows past the 90 s freshness cutoff
    # (60 - 15 = 45 fresh rows left, under the limit of 50, so the
    # count proves the freshness filter rather than the limit).
    for pid in seeded[:15]:
        conn.call("POST", "/__test__/set_created_at",
                  {"table": "presence", "id": pid, "created_at": iso_ago(seconds=100)})
    rows_after_stale = fetch_presence(presence_query(10))
    return {
        "seeded_rows": len(seeded),
        "viewer_10_rows": len(rows_band),
        "viewer_10_all_level_10": all(r.get("level") == 10 for r in rows_band),
        "viewer_20_rows": len(rows_other_band),
        "viewer_10_after_backdate": len(rows_after_stale),
        "viewer_10_all_fresh": all(
            (datetime.now(timezone.utc) - datetime.fromisoformat(
                str(r.get("updated_at", "")).replace("Z", "+00:00"))).total_seconds() < 90
            for r in rows_after_stale),
    }


# ------------------------------------------------------------------ (h)

def scenario_equal_stake_pairing():
    print("== (h) v8.5 equal-stake pairing: only the SAME stake pairs ==", flush=True)
    conn = Conn()

    def seed(pid, stake, mode="2p"):
        # The real band for the stake (Stakes.band_for_stake), so the
        # 250-vs-300 case shares band 1 — exactly what the old band
        # rule got wrong. Level 8 isolates these players from the
        # level-5 rows scenario (b) left behind.
        table = 0 if stake < 250 else (1 if stake < 1000 else 2)
        conn.call("POST", "/rest/v1/profiles",
                  {"id": pid, "display_name": "H-%s" % pid[:8],
                   "coins": 100000, "xp": 3500})
        conn.call("POST", "/rest/v1/matchmaking_queue",
                  {"id": pid, "user_id": pid, "display_name": "H-%s" % pid[:8],
                   "level": 8, "table": table, "stake": stake, "mode": mode})

    def find(mode, caller):
        _, data = conn.call("POST", "/rest/v1/rpc/find_match",
                            {"p_mode": mode, "p_widen": False,
                             "p_caller_id": caller})
        return data or {}

    def queued(pid):
        return pid in {r["id"] for r in fetch_queue()}

    def all_staked(players, stake):
        return (len(players) > 0
                and all(p.get("stake") == stake for p in players))

    # h1: equal stakes pair (2p, 250 + 250).
    a, b = str(uuid.uuid4()), str(uuid.uuid4())
    seed(a, 250)
    seed(b, 250)
    d1 = find("2p", a)
    # h2: UNEQUAL stakes never pair — 250 vs 300 share band 1.
    c, d = str(uuid.uuid4()), str(uuid.uuid4())
    seed(c, 250)
    seed(d, 300)
    d2a = find("2p", c)
    d2b = find("2p", d)
    # h3: equal stakes form a 4p group (4 x 200).
    four = [str(uuid.uuid4()) for _ in range(4)]
    for pid in four:
        seed(pid, 200, "4p")
    d3 = find("4p", four[0])
    # h4: one different stake in a 4p pool is never in the group.
    three = [str(uuid.uuid4()) for _ in range(3)]
    for pid in three:
        seed(pid, 200, "4p")
    odd = str(uuid.uuid4())
    seed(odd, 150, "4p")
    d4a = find("4p", three[0])
    d4d = find("4p", odd)
    # h5: friendly 0 pairs with 0.
    z1, z2 = str(uuid.uuid4()), str(uuid.uuid4())
    seed(z1, 0)
    seed(z2, 0)
    d5 = find("2p", z1)
    return {
        "h1_matched": bool(d1.get("matched")),
        "h1_players": sorted(p.get("id") for p in d1.get("players", [])),
        "h1_expected": sorted([a, b]),
        "h1_all_staked_250": all_staked(d1.get("players", []), 250),
        "h1_rows_left_queue": not queued(a) and not queued(b),
        "h2_caller_250_matched": bool(d2a.get("matched")),
        "h2_caller_300_matched": bool(d2b.get("matched")),
        "h2_both_still_queued": queued(c) and queued(d),
        "h3_matched": bool(d3.get("matched")),
        "h3_four_players": len(d3.get("players", [])) == 4,
        "h3_all_staked_200": all_staked(d3.get("players", []), 200),
        "h3_rows_left_queue": all(not queued(pid) for pid in four),
        "h4_three_200s_matched": bool(d4a.get("matched")),
        "h4_odd_150_matched": bool(d4d.get("matched")),
        "h4_all_still_queued": all(queued(pid) for pid in three) and queued(odd),
        "h5_matched": bool(d5.get("matched")),
        "h5_all_staked_0": all_staked(d5.get("players", []), 0),
    }


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--players", type=int, default=600)
    args = ap.parse_args()
    proc = start_mock()
    results = {}
    try:
        results["concurrent_find_match"] = scenario_concurrent_find_match(args.players)
        r = results["concurrent_find_match"]
        check("(a) all answers HTTP 200", r["http_200_answers"] == args.players, r["http_200_answers"])
        check("(a) matches created == players/2", r["matches_created"] == args.players // 2, r["matches_created"])
        check("(a) ZERO duplicate matches", r["duplicate_match_rows"] == 0, r["duplicate_match_rows"])
        check("(a) ZERO double-booked players", r["players_double_booked"] == 0, r["players_double_booked"])
        check("(a) all matches size 2", r["matches_wrong_size"] == 0, r["matches_wrong_size"])
        check("(a) queue drained", r["final_queue_size"] == 0, r["final_queue_size"])

        results["invite_burst"] = scenario_invite_burst()
        r = results["invite_burst"]
        check("(+) exactly 1 match row per group", r["max_rows_for_one_group"] == 1 and r["total_rows_for_burst_groups"] == 20, r)
        check("(+) no group with >1 match id", r["groups_with_more_than_one_match_id"] == 0, r)
        check("(+) no group without a match", r["groups_with_no_match"] == 0, r)

        results["cleanup"] = scenario_cleanup()
        r = results["cleanup"]
        check("(b) cleanup HTTP 200 + ok", r["cleanup_http_status"] == 200 and (r["cleanup_result"] or {}).get("ok") is True, r["cleanup_result"])
        check("(b) counts exact {expired_matches 1, deleted_queue 3, expired_invites 2} + v2 zeros",
              (r["cleanup_result"] or {}) == {"ok": True, "expired_matches": 1,
                                              "expired_playing_matches": 0,
                                              "deleted_queue_rows": 3, "expired_invites": 2,
                                              "deleted_presence_rows": 0,
                                              "deleted_old_matches": 0},
              r["cleanup_result"])
        check("(b) stale queue rows deleted", r["stale_queue_rows_deleted"])
        check("(b) fresh queue rows kept", r["fresh_queue_rows_kept"])
        check("(b) stale waiting match expired", r["stale_waiting_match_expired"])
        check("(b) fresh waiting match kept", r["fresh_waiting_match_kept"])
        check("(b) old playing match kept", r["old_playing_match_kept"])
        check("(b) stale pending invites expired", r["stale_pending_invites_expired"])
        check("(b) fresh pending invite kept", r["fresh_pending_invite_kept"])
        check("(b) old accepted invite kept", r["old_accepted_invite_kept"])
        check("(b) expired match row NOT deleted", r["stale_match_row_still_exists"])
        check("(b) second cleanup call all zeros",
              r["cleanup_second_call"] == {"ok": True, "expired_matches": 0,
                                           "expired_playing_matches": 0,
                                           "deleted_queue_rows": 0, "expired_invites": 0,
                                           "deleted_presence_rows": 0,
                                           "deleted_old_matches": 0},
              r["cleanup_second_call"])

        results["invite_after_expiry"] = scenario_invite_after_expiry()
        r = results["invite_after_expiry"]
        check("(c) first call ok", bool(r["first_match_id"]), r["first_match_id"])
        check("(c) cleanup expired exactly that match", r["cleanup_expired_matches"] == 1, r["cleanup_expired_matches"])
        check("(c) second call ok with a FRESH match", r["second_call_ok"] and r["fresh_match_differs_from_expired"], r)
        check("(c) third call idempotent (same fresh id)", r["third_call_same_match_id"])
        check("(c) group has exactly 2 rows (expired + fresh)", r["rows_for_group"] == 2, r["rows_for_group"])
        check("(c) old match stays expired", r["old_match_status"] == "expired", r["old_match_status"])
        check("(c) new match waiting", r["new_match_status"] == "waiting", r["new_match_status"])

        results["ghost_queue_row"] = scenario_ghost_queue_row()
        r = results["ghost_queue_row"]
        check("(e) caller A matched (HTTP 200)", r["find_match_http_status"] == 200 and r["caller_a_matched"], r)
        check("(e) A paired with fresh B, never the ghost",
              r["matched_player_ids"] == r["expected_player_ids"] and not r["ghost_paired"], r)
        check("(e) ghost row stays queued (cleanup's job, not pairing's)", r["ghost_still_queued"])
        check("(e) ghost as caller finds no fresh opponent", not r["ghost_as_caller_matched"], r)

        results["cleanup_v2"] = scenario_cleanup_v2()
        r = results["cleanup_v2"]
        check("(f) cleanup v2 HTTP 200 + ok", r["cleanup_http_status"] == 200 and (r["cleanup_result"] or {}).get("ok") is True, r["cleanup_result"])
        check("(f) cleanup v2 counts exact", (r["cleanup_result"] or {}) == r["expected_result"], r["cleanup_result"])
        check("(f) stale presence rows deleted", r["stale_presence_rows_deleted"])
        check("(f) fresh presence row kept", r["fresh_presence_row_kept"])
        check("(f) old playing match expired", r["old_playing_match_expired"])
        check("(f) 100-day finished match deleted", r["old_finished_match_deleted"])
        check("(f) 100-day expired match deleted", r["old_expired_match_deleted"])
        check("(f) 10-day finished match kept", r["recent_finished_match_kept"])
        check("(f) second cleanup v2 call all zeros",
              r["cleanup_second_call"] == {"ok": True, "expired_matches": 0,
                                           "expired_playing_matches": 0,
                                           "deleted_queue_rows": 0, "expired_invites": 0,
                                           "deleted_presence_rows": 0,
                                           "deleted_old_matches": 0},
              r["cleanup_second_call"])

        results["bounded_presence"] = scenario_bounded_presence()
        r = results["bounded_presence"]
        check("(g) 60 fresh rows in band -> server limit 50", r["viewer_10_rows"] == 50, r["viewer_10_rows"])
        check("(g) all returned rows are level 10 (in band)", r["viewer_10_all_level_10"])
        check("(g) other band (viewer 20) -> 0 rows", r["viewer_20_rows"] == 0, r["viewer_20_rows"])
        check("(g) 15 rows past 90 s -> 45 fresh rows left", r["viewer_10_after_backdate"] == 45, r["viewer_10_after_backdate"])
        check("(g) all returned rows are fresh (<90 s)", r["viewer_10_all_fresh"])

        results["equal_stake_pairing"] = scenario_equal_stake_pairing()
        r = results["equal_stake_pairing"]
        check("(h) equal stakes pair (2p, 250+250)", r["h1_matched"] and r["h1_players"] == r["h1_expected"], r)
        check("(h) paired players both staked 250", r["h1_all_staked_250"], r)
        check("(h) paired rows leave the queue", r["h1_rows_left_queue"], r)
        check("(h) 250-staker is NOT matched with a 300-staker", not r["h2_caller_250_matched"], r)
        check("(h) 300-staker is NOT matched with a 250-staker", not r["h2_caller_300_matched"], r)
        check("(h) both unequal rows stay queued", r["h2_both_still_queued"], r)
        check("(h) equal stakes form a 4p group (4x200)", r["h3_matched"] and r["h3_four_players"] and r["h3_all_staked_200"], r)
        check("(h) 4p group rows leave the queue", r["h3_rows_left_queue"], r)
        check("(h) three 200s + one 150 do NOT form a 4p group", not r["h4_three_200s_matched"], r)
        check("(h) the 150-staker is not matched into a 200 group", not r["h4_odd_150_matched"], r)
        check("(h) all four 4p rows stay queued", r["h4_all_still_queued"], r)
        check("(h) stake 0 pairs with stake 0 (friendly)", r["h5_matched"] and r["h5_all_staked_0"], r)
    finally:
        stop_mock(proc)
    print(json.dumps(results, indent=2), flush=True)
    if FAILURES:
        print("FAILURES: %d — %s" % (len(FAILURES), FAILURES), flush=True)
        sys.exit(1)
    print("ALL CHECKS PASSED", flush=True)


if __name__ == "__main__":
    main()
