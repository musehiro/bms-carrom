#!/usr/bin/env python3
"""Local mock of the Supabase endpoints BMS Carrom v7 uses, for tests only.

Stdlib only. Implements just enough of GoTrue + PostgREST + Realtime for
the Godot client (scripts/supabase.gd) to run its full flow against it:

  Auth:    POST /auth/v1/signup {}            -> anonymous session
           POST /auth/v1/otp {email}          -> "sends" code 123456
           POST /auth/v1/verify {email, token}-> session (token must be 123456)
           POST /auth/v1/token?grant_type=pkce (auth_code TESTCODE)
                                              -> session for google-user@gmail.com
           POST /auth/v1/token?grant_type=refresh_token
             {refresh_token: "ref-<uid>"}     -> ROTATED session, same user
             (unknown token -> 400)
  REST:    GET/POST /rest/v1/profiles (upsert by id, filter by id/gmail)
           POST /rest/v1/rpc/search_players {q, exclude_id}
           GET/POST/PATCH /rest/v1/invites (filters: to_id/group_id/status)
  v11 P2P: GET/POST/DELETE /rest/v1/matchmaking_queue (upsert by id)
           GET/PATCH /rest/v1/matches (filters: player_ids cs.{id}, group_id, status)
           POST /rest/v1/rpc/find_match {p_mode, p_widen, p_strict?} (atomic
             pairing; Dec 18 corrected rule: high stake >= 1000
             pairs only BOTH-qualified players (profile level
             >= 20 + owned paid disc equipped), below it ±2 / ±4
             window, p_strict same level (qualified too at high
             stake);
             stake validated against profiles.coins, and
             v8.5 (2026-12-02): only opponents who staked the EXACT same
             amount are paired, mirroring
             supabase/migrations/2026-12-02-find-match-equal-stake.sql;
             the whole read+insert holds the state lock, mirroring the
             SQL FOR UPDATE + FOR UPDATE SKIP LOCKED in
             supabase/migrations/2026-11-28-find-match-lock.sql, as
             corrected by ...-find-match-composite-fix.sql; v7
             (2026-12-01): the level window is a BETWEEN range and
             opponents older than 10 min are never paired, mirroring
             supabase/migrations/2026-12-01-find-match-level-range.sql.
             The mock has no auth: the caller is the oldest queue row,
             unless the body carries p_caller_id (MOCK-ONLY seam, never
             sent by the client) naming a queued row — that row is `me`.)
           POST /rest/v1/rpc/create_match_from_invites {p_group_id}
             (idempotent under concurrency — the whole check+insert
             holds the state lock, mirroring the live advisory lock +
             unique index applied 2026-11-28 06:03; an existing match
             counts only when its status is live
             (waiting/ready/playing), mirroring
             supabase/migrations/2026-11-28-invite-match-status-filter.sql)
           POST /rest/v1/rpc/cleanup_stale_matchmaking {} (no args;
             v2 mirror of supabase/migrations/2026-12-01-cleanup-v2.sql:
             v1 (queue rows > 10 min deleted, 'waiting' matches > 10 min
             expired, 'pending' invites > 24 h expired) PLUS presence
             rows > 10 min deleted, 'playing' matches > 2 h expired,
             'finished'/'expired' matches > 90 days deleted; returns
             {ok, expired_matches, expired_playing_matches,
             deleted_queue_rows, expired_invites, deleted_presence_rows,
             deleted_old_matches})
           POST /rest/v1/rpc/claim_display_name {p_name} (v8.2: unique
             display-name claim — free -> the caller's profile row is
             created/updated and {ok:true, name} is returned; taken ->
             {ok:false, error:"taken", suggested:"<name> 2"}; the
             caller's uid comes from the Authorization Bearer token;
             the profiles upsert enforces the live unique indexes
             (gmail + lower(display_name)) with 409s, and merges
             columns (PostgREST resolution=merge-duplicates) instead
             of replacing the row)
           GET  /auth/v1/user/identities -> the bearer's linked
             identities (array; GoTrue shape)
           GET  /auth/v1/user/identities/authorize?...&skip_http_redirect=true
             -> {"url": ...} (v8.2 Google-link browser path)
           GET/POST/DELETE /rest/v1/presence (upsert by id; GET honours
             the client's bounded-list query: updated_at=gt.<iso>,
             level=gte./lte., limit=N — mirror of PostgREST)
           Fake Broadcast: a "broadcast" event on a realtime:carrom-match-*
             topic is stored + re-emitted to every WS client as a
             broadcast signal; GET /broadcast/<channel> lists stored
             messages (test-only seam — the real Realtime does this).
  Realtime: wss handshake on /realtime/v1/websocket; phx_join on
           realtime:public:invites is answered with phx_reply ok, and
           every invite INSERT/UPDATE is broadcast as postgres_changes.

v8.3: POST with an empty or invalid JSON body is rejected with
HTTP 400 {"code":400,"error_code":"bad_json","msg":"Could not parse
request body as JSON: unexpected end of JSON input"} — exactly like
GoTrue. Every POST must carry a JSON object body (use "{}" for
no-arg calls). GET /__test__/last_post reports the last POST's
parsed "body" AND its exact "raw_body" bytes.

Run: python3 tests/mock_supabase.py --port 18080
Health: GET /health -> {"ok": true}
Test seams: POST /__test__/otp_redirect_fail {"enabled": bool} — reject
OTP requests that carry redirect_to (fresh-project behaviour).
POST /__test__/set_created_at {"table": "matches" | "matchmaking_queue"
| "invites" | "presence", "id": <row id>, "created_at": <ISO timestamp>}
— backdate one row so the cleanup RPC can be exercised without waiting
10 min / 24 h (scale round, 2026-11-28). For "presence" the timestamp
is written to updated_at (presence has no created_at) — v7, 2026-12-01.
POST /__test__/fail_profiles {"enabled": bool} — make GET
/rest/v1/profiles fail with a 500 (v8.1: the _complete_sign_in
fail-safe must return an error instead of upserting the local profile
over the cloud row when the lookup fails).
POST /__test__/link_already_linked {"enabled": bool} — make the
Google-link id_token grant answer 422 identity_already_exists (v8.2:
the Google account is already linked to a different user — the client
must surface the plain already-linked error, never silently sign in).
POST /__test__/claim_conflict_once {"enabled": bool} — make the NEXT
claim_display_name call answer 409 duplicate key (v8.2 race: the
client must retry the RPC once and get the suggested variant).
"""

import argparse
import base64
import hashlib
import json
import re
import struct
import threading
import uuid
from datetime import datetime, timedelta, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

WS_GUID = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"
OTP_CODE = "123456"
# Second accepted code, with a leading zero: proves the client sends the
# 6-digit code as a STRING end to end (an int parse would drop the zero
# and send "12345"). Accepted only for an email that was actually sent
# a code, same gate as the normal code.
OTP_CODE_LEADING_ZERO = "012345"
PKCE_TEST_CODE = "TESTCODE"
GOOGLE_TEST_EMAIL = "google-user@gmail.com"


def now_iso() -> str:
    return datetime.now(timezone.utc).isoformat().replace("+00:00", "+00:00")


class State:
    def __init__(self):
        self.lock = threading.Lock()
        self.users = {}      # id -> {"id", "email"}
        self.email_to_id = {}  # email -> id
        self.otps = {}       # email -> code
        self.profiles = {}   # id -> row dict
        self.invites = []    # list of row dicts
        self.queue = {}      # v11: id -> matchmaking_queue row
        self.matches = []    # v11: list of matches rows
        self.presence = {}   # v11: id -> presence row
        self.broadcast_log = []  # v11: [{channel, msg}] fake Broadcast store
        self.ws_clients = set()  # sockets
        self.otp_redirect_fail = False  # test seam: reject OTP requests
        # that carry redirect_to (a fresh Supabase project with no
        # Redirect URLs allow-listed) — the client must retry code-only.
        self.fail_profiles = False  # v8.1 test seam: GET /rest/v1/profiles
        # fails with a 500 while set — the client must return an error
        # instead of upserting the local profile over the cloud row.
        self.link_already_linked = False  # v8.2 test seam: the Google
        # link id_token grant answers 422 identity_already_exists.
        self.claim_conflict_once = False  # v8.2 test seam: the NEXT
        # claim_display_name call answers 409 duplicate key once.
        self.fail_signup = False  # v8.3 test seam: POST /auth/v1/signup
        # answers 400 bad_json while set — the server-refusal path
        # (the v8.2 empty-body failure) must NOT be reported as
        # "offline" by the online gate.
        self.identities = {}  # v8.2: uid -> [{"provider", "email"}]
        self.last_post = None  # test seam: the last POST seen
        # {"method", "path", "headers", "body"} — read back via
        # GET /__test__/last_post so tests can assert the exact
        # request the client sent (URL, body, Prefer header).
        self.rpc_counts = {}  # round 4: RPC path -> call count
        # (single-flight test reads it via GET /__test__/rpc_counts).

    def new_user(self, email=None):
        uid = str(uuid.uuid4())
        self.users[uid] = {"id": uid, "email": email}
        if email:
            self.email_to_id[email] = uid
        return uid

    def session(self, uid):
        user = self.users[uid]
        return {
            "access_token": "tok-" + uid,
            "token_type": "bearer",
            "expires_in": 3600,
            "refresh_token": "ref-" + uid,
            "user": {"id": uid, "email": user["email"],
                     "user_metadata": {"full_name": user.get("name", "")}},
        }


STATE = State()


# ------------------------------------------------------------------ WS out

def ws_send_text(sock, text: str) -> None:
    payload = text.encode("utf-8")
    header = bytearray([0x81])
    n = len(payload)
    if n < 126:
        header.append(n)
    elif n < 65536:
        header.append(126)
        header += struct.pack(">H", n)
    else:
        header.append(127)
        header += struct.pack(">Q", n)
    try:
        sock.sendall(bytes(header) + payload)
    except OSError:
        pass


def broadcast_invite(row, event_type: str) -> None:
    msg = json.dumps({
        "topic": "realtime:public:invites",
        "event": "postgres_changes",
        "payload": {"data": {"record": row, "old_record": {}}, "type": event_type},
        "ref": None,
    })
    with STATE.lock:
        clients = list(STATE.ws_clients)
    for sock in clients:
        ws_send_text(sock, msg)


def broadcast_signal(channel, msg):
    """Fake Broadcast: store + re-emit a signal to every WS client."""
    with STATE.lock:
        STATE.broadcast_log.append({"channel": channel, "msg": msg})
        clients = list(STATE.ws_clients)
    wire = json.dumps({
        "topic": "realtime:%s" % channel,
        "event": "broadcast",
        "payload": {"event": "signal", "payload": msg},
        "ref": None,
    })
    for sock in clients:
        ws_send_text(sock, wire)


# Live match statuses, shared by the invite RPC and the cleanup RPC:
# the same triple the partial unique index matches_one_live_per_group
# and the client polls use (waiting/ready/playing).
LIVE_MATCH_STATUSES = ("waiting", "ready", "playing")


def _parse_ts(value):
    """Parse a mock created_at ISO string; None when missing/unparseable
    (such rows are never treated as stale)."""
    if not value:
        return None
    try:
        return datetime.fromisoformat(str(value).replace("Z", "+00:00"))
    except (ValueError, TypeError):
        return None


def _fresh_queue_row(row, now):
    """True when a queue row may be paired. Dec 21 v8 mirror of
    2026-12-21-ghost-heartbeat-v8.sql: opponent last_seen_at (or
    created_at for old clients) within 15 seconds, created within
    10 minutes. A row with an unparseable timestamp is never
    treated as stale (same rule as the cleanup)."""
    created = _parse_ts(row.get("created_at"))
    if created is not None and now - created > timedelta(minutes=10):
        return False
    seen = _parse_ts(row.get("last_seen_at")) or created
    return seen is None or now - seen <= timedelta(seconds=15)


def _live_random_match_for(caller_id, mode=None, now=None):
    """Dec 21 v8 dedupe bound: waiting/ready, group_id null,
    younger than 2 minutes, containing the caller. Newest first.
    Caller must hold STATE.lock."""
    now = now or datetime.now(timezone.utc)
    cands = []
    for m in STATE.matches:
        if m.get("group_id") is not None:
            continue
        if m.get("status") not in ("waiting", "ready"):
            continue
        if mode is not None and m.get("mode") != mode:
            continue
        if caller_id not in m.get("player_ids", []):
            continue
        ts = _parse_ts(m.get("created_at"))
        if ts is not None and now - ts > timedelta(minutes=2):
            continue
        cands.append(m)
    cands.sort(key=lambda m: m.get("created_at", ""), reverse=True)
    return cands[0] if cands else None


def expire_match_impl(match_id, caller_id):
    """Mirror of v8 expire_match RPC: participant-only,
    waiting-only. Returns {ok, expired}."""
    if not caller_id:
        return {"ok": False, "error": "no_session"}
    with STATE.lock:
        for m in STATE.matches:
            if (m.get("id") == match_id and m.get("status") == "waiting"
                    and caller_id in m.get("player_ids", [])):
                m["status"] = "expired"
                return {"ok": True, "expired": True}
    return {"ok": True, "expired": False}


def leave_queue_for_bot_impl(caller_id):
    """Mirror of v8 leave_queue_for_bot RPC: delete my queue row
    first, then report any live random match already formed."""
    if not caller_id:
        return {"ok": False, "error": "no_session"}
    with STATE.lock:
        left = STATE.queue.pop(caller_id, None) is not None
        existing = _live_random_match_for(caller_id)
        if existing is not None:
            return {"ok": True, "matched": True, "match_id": existing["id"],
                    "players": existing["players"], "left": left}
    return {"ok": True, "matched": False, "left": left}


def find_match_impl(mode, widen, caller_id=None, strict=False):
    """Mirror of the FIXED find_match
    (supabase/migrations/2026-11-28-find-match-lock.sql as corrected
    by ...-find-match-composite-fix.sql, plus the v7 changes in
    supabase/migrations/2026-12-01-find-match-level-range.sql, plus
    the v8.5 equal-stake rule in
    supabase/migrations/2026-12-02-find-match-equal-stake.sql): the
    whole read+insert runs under one lock, mirroring the SQL FOR UPDATE
    on the caller's row + FOR UPDATE SKIP LOCKED on the opponents — two
    concurrent calls can never pair the same players. The level window
    is written as a BETWEEN range (identical to abs() for integer
    levels) and opponents older than 10 minutes are never paired
    (ghost rows — the caller's own row is never age-filtered). Only
    opponents who staked the EXACT same amount are paired (the stake
    filter never widens — a 250-staker meets only 250-stakers).
    Dec 18 CORRECTED high-stake rule
    (2026-12-18-find-match-high-stake-big-level-paid-disc.sql v6,
    superseding the same-day any-level v5): at stake >= 1000 BOTH
    sides must qualify — profile level >= 20 (xp/500+1) AND an
    owned paid disc equipped (striker02..20 / legacy paid; free
    classic/striker01 never) — with no level window between
    qualified players; strict (SAME LEVEL) is window 0 and at
    high stake also needs both qualified. The
    mock has no auth, so the caller is the oldest queue row unless
    caller_id names a queued row (MOCK-ONLY seam p_caller_id, never
    sent by the client); the tests call it per-player via the queue
    rows directly. Returns the RPC dict."""
    with STATE.lock:
        # Dec 21 v8 dedupe, bounded (see _live_random_match_for);
        # stale waiting rows for the caller expire instead.
        if caller_id:
            now0 = datetime.now(timezone.utc)
            for m in STATE.matches:
                ts = _parse_ts(m.get("created_at"))
                if (m.get("status") == "waiting" and m.get("group_id") is None
                        and caller_id in m.get("player_ids", [])
                        and ts is not None and now0 - ts > timedelta(minutes=2)):
                    m["status"] = "expired"
            existing = _live_random_match_for(caller_id, mode, now0)
            if existing is not None:
                return {"matched": True, "match_id": existing["id"],
                        "players": existing["players"]}
        rows = sorted(STATE.queue.values(), key=lambda r: r["created_at"])
        if not rows:
            return {"matched": False, "error": "You are not in the queue."}
        if caller_id and caller_id in STATE.queue:
            me = STATE.queue[caller_id]
        elif caller_id:
            return {"matched": False, "error": "You are not in the queue."}
        else:
            me = rows[0]
        created_me = _parse_ts(me.get("created_at"))
        if (created_me is not None and datetime.now(timezone.utc) - created_me
                > timedelta(minutes=10)):
            STATE.queue.pop(me["id"], None)
            return {"matched": False, "error": "You are not in the queue."}
        # Calling find_match proves the caller is alive (v8).
        me["last_seen_at"] = now_iso()
        def qualified(row):
            prof = STATE.profiles.get(row["id"], {})
            disc = prof.get("equipped_striker", "")
            paid = disc in ("ivory", "crimson", "golden", "shadow",
                            "bms_gold", "diamond") or bool(
                re.fullmatch(r"striker(0[2-9]|1[0-9]|20)", str(disc)))
            return (int(prof.get("xp", 0)) // 500 + 1 >= 20 and paid
                    and disc in prof.get("owned_strikers", []))

        def level_ok(r):
            if me["stake"] >= 1000:  # HIGH_STAKE_MIN: both qualified
                return (not strict or r["level"] == me["level"]) \
                    and qualified(me) and qualified(r)
            if strict:
                return r["level"] == me["level"]
            if widen:  # Dec 30: widened = any level, same stake
                return True
            return me["level"] - 2 <= r["level"] <= me["level"] + 2

        need = 3 if mode == "4p" else 1
        now = datetime.now(timezone.utc)
        others = [r for r in rows
                  if r["id"] != me["id"]
                  and r["mode"] == mode and r["table"] == me["table"]
                  and r["stake"] == me["stake"]
                  and level_ok(r)
                  and _fresh_queue_row(r, now)]
        others.sort(key=lambda r: r["created_at"])
        if len(others) < need:
            return {"matched": False}
        group = [me] + others[:need]
        for r in group:
            prof = STATE.profiles.get(r["id"], {})
            if r["stake"] < 0 or r["stake"] > prof.get("coins", 0):
                STATE.queue.pop(r["id"], None)
                return {"matched": False, "error": "A player staked more coins than they own."}
        players = [{"id": r["id"], "name": r["display_name"], "level": r["level"],
                    "stake": r["stake"],
                    "striker": STATE.profiles.get(r["id"], {}).get(
                        "equipped_striker", ""),
                    "webrtc": r.get("webrtc", True),
                    "seat": i} for i, r in enumerate(group)]
        match_id = str(uuid.uuid4())
        STATE.matches.append({
            "id": match_id, "group_id": None, "mode": mode,
            "table": me["table"],
            "player_ids": [r["id"] for r in group],
            "players": players, "status": "waiting",
            "created_at": now_iso()})
        for r in group:
            STATE.queue.pop(r["id"], None)
        return {"matched": True, "match_id": match_id, "players": players}


def cleanup_stale_matchmaking_impl():
    """Mirror of supabase/migrations/2026-12-01-cleanup-v2.sql (v2):
    delete queue rows older than 10 min; expire 'waiting' matches
    older than 10 min (never delete match rows — history); expire
    'pending' invites older than 24 h; PLUS v2: delete presence rows
    older than 10 min (updated_at), expire 'playing' matches older
    than 2 h, delete 'finished'/'expired' matches older than 90 days.
    Returns the RPC dict."""
    now = datetime.now(timezone.utc)
    with STATE.lock:
        # Dec 21 v3: heartbeat stale > 60 s, or created > 10 min.
        stale_queue = []
        for pid, r in STATE.queue.items():
            created = _parse_ts(r.get("created_at"))
            seen = _parse_ts(r.get("last_seen_at")) or created
            if ((seen is not None and now - seen > timedelta(seconds=60))
                    or (created is not None
                        and now - created > timedelta(minutes=10))):
                stale_queue.append(pid)
        for pid in stale_queue:
            STATE.queue.pop(pid, None)
        expired_matches = 0
        for m in STATE.matches:
            ts = _parse_ts(m.get("created_at"))
            if (m.get("status") == "waiting" and ts is not None
                    and now - ts > timedelta(minutes=2)):
                m["status"] = "expired"
                expired_matches += 1
        expired_invites = 0
        for inv in STATE.invites:
            ts = _parse_ts(inv.get("created_at"))
            if (inv.get("status") == "pending" and ts is not None
                    and now - ts > timedelta(hours=24)):
                inv["status"] = "expired"
                expired_invites += 1
        # v2: dead presence rows (crashed clients never delete theirs).
        stale_presence = [pid for pid, r in STATE.presence.items()
                          if (ts := _parse_ts(r.get("updated_at"))) is not None
                          and now - ts > timedelta(minutes=10)]
        for pid in stale_presence:
            STATE.presence.pop(pid, None)
        # v2: wedged 'playing' matches (nothing sets 'playing' today).
        expired_playing = 0
        for m in STATE.matches:
            ts = _parse_ts(m.get("created_at"))
            if (m.get("status") == "playing" and ts is not None
                    and now - ts > timedelta(hours=2)):
                m["status"] = "expired"
                expired_playing += 1
        # v2: history retention — terminal matches older than 90 days.
        deleted_old = 0
        kept = []
        for m in STATE.matches:
            ts = _parse_ts(m.get("created_at"))
            if (m.get("status") in ("finished", "expired")
                    and ts is not None
                    and now - ts > timedelta(days=90)):
                deleted_old += 1
            else:
                kept.append(m)
        STATE.matches[:] = kept
    return {"ok": True, "expired_matches": expired_matches,
            "expired_playing_matches": expired_playing,
            "deleted_queue_rows": len(stale_queue),
            "expired_invites": expired_invites,
            "deleted_presence_rows": len(stale_presence),
            "deleted_old_matches": deleted_old}


def _bearer_uid(headers):
    """The uid inside an Authorization: Bearer tok-<uid> header
    (v8.2 — the claim RPC and the link grant need the CALLER's uid,
    mirroring GoTrue's auth.uid()). "" when absent/unparseable."""
    auth = headers.get("Authorization", "") or ""
    if not auth.startswith("Bearer tok-"):
        return ""
    token = auth[len("Bearer "):]
    for prefix in ("tok-refreshed-", "tok-"):
        if token.startswith(prefix):
            return token[len(prefix):]
    return ""


def _add_identity(uid, provider, email):
    """Record a linked identity for a uid (v8.2 — mirrors GoTrue's
    identities list; no duplicates)."""
    lst = STATE.identities.setdefault(uid, [])
    for ident in lst:
        if ident.get("provider") == provider:
            ident["email"] = email
            return
    lst.append({"provider": provider, "email": email})


def adopt_anon_profile_impl(caller_uid, prior_id):
    """Mirror of supabase/migrations/2026-12-01-name-claim.sql
    adopt_anon_profile (v8.2): move the caller's own prior anonymous
    profile row (gmail IS NULL) onto the caller id, re-pointing its
    invites. Returns {ok:true, adopted:true} on success; not_found
    when there is no unlinked row under the prior id (the normal case
    when the guest never claimed a name — the caller then just
    upserts a fresh row)."""
    if not caller_uid:
        return {"ok": False, "error": "no_session"}
    if not prior_id or prior_id == caller_uid:
        return {"ok": False, "error": "invalid"}
    with STATE.lock:
        row = STATE.profiles.get(prior_id)
        if row is None or row.get("gmail") is not None:
            return {"ok": False, "error": "not_found"}
        if caller_uid in STATE.profiles:
            return {"ok": False, "error": "already_exists"}
        for inv in STATE.invites:
            if inv.get("from_id") == prior_id:
                inv["from_id"] = caller_uid
            if inv.get("to_id") == prior_id:
                inv["to_id"] = caller_uid
        new_row = dict(row)
        new_row["id"] = caller_uid
        STATE.profiles[caller_uid] = new_row
        del STATE.profiles[prior_id]
        return {"ok": True, "adopted": True}


def claim_display_name_impl(name, caller_uid):
    """Mirror of supabase/migrations/2026-12-01-name-claim.sql
    (v8.2): validate (2-20 chars after trim); free -> UPDATE the
    caller's profile row (or INSERT a minimal one) and return
    {ok:true, name}; taken -> {ok:false, error:"taken",
    suggested:"<name> 2"} (first free i=2..99). The caller is the
    Authorization bearer (auth.uid() on live). The whole
    check+write holds the state lock, mirroring the SQL unique index
    as the final arbiter."""
    v_name = str(name or "").strip()
    if len(v_name) < 2 or len(v_name) > 20:
        return {"ok": False, "error": "invalid", "suggested": ""}
    if not caller_uid:
        return {"ok": False, "error": "no_session", "suggested": ""}
    with STATE.lock:
        taken = any(
            r["id"] != caller_uid
            and str(r.get("display_name", "")).lower() == v_name.lower()
            for r in STATE.profiles.values())
        if not taken:
            row = STATE.profiles.get(caller_uid)
            if row is None:
                row = {"id": caller_uid, "gmail": None, "display_name": v_name,
                       "coins": 1000, "xp": 0, "matches_played": 0,
                       "matches_won": 0, "online_wins": 0, "queens_covered": 0,
                       "owned_boards": ["classic"], "owned_strikers": ["classic"],
                       "equipped_board": "classic", "equipped_striker": "classic",
                       "created_at": now_iso()}
                STATE.profiles[caller_uid] = row
            else:
                row["display_name"] = v_name
            row["updated_at"] = now_iso()
            return {"ok": True, "name": v_name}
        for i in range(2, 1000):
            candidate = "%s %d" % (v_name, i)
            if not any(str(r.get("display_name", "")).lower() == candidate.lower()
                       for r in STATE.profiles.values()):
                return {"ok": False, "error": "taken", "suggested": candidate}
        return {"ok": False, "error": "taken", "suggested": v_name + " 999"}


def create_match_from_invites_impl(group_id):
    """Mirror of the GUARDED create_match_from_invites (live guard
    applied 2026-11-28 06:03 + status filter in
    2026-11-28-invite-match-status-filter.sql): the whole
    existing-match check + validation + insert runs under one lock,
    mirroring the SQL advisory lock + partial unique index, so
    concurrent calls for a group return the same match instead of
    inserting duplicates. An existing match counts only when its
    status is live (waiting/ready/playing); an expired/finished one
    is invisible, so a fresh match is created after expiry."""
    with STATE.lock:
        existing = [m for m in STATE.matches
                    if m.get("group_id") == group_id
                    and m.get("status") in LIVE_MATCH_STATUSES]
        if existing:
            m = existing[0]
            return {"ok": True, "match_id": m["id"], "players": m["players"]}
        inv_rows = sorted([r for r in STATE.invites if r["group_id"] == group_id],
                          key=lambda r: r["created_at"])
        if not inv_rows:
            return {"ok": False, "error": "No invites in this group."}
        if any(r["status"] != "accepted" for r in inv_rows):
            return {"ok": False, "error": "Not everyone has accepted yet."}
        inviter_id = inv_rows[0]["from_id"]
        inviter_name = inv_rows[0]["from_name"]
        inviter_stake = inv_rows[0]["stake"]
        prof = STATE.profiles.get(inviter_id, {})
        inviter_level = int(prof.get("xp", 0)) // 500 + 1
        if inviter_stake < 0 or inviter_stake > prof.get("coins", 0):
            return {"ok": False, "error": "The inviter staked more coins than they own."}
        players = [{"id": inviter_id, "name": inviter_name, "level": inviter_level,
                    "stake": inviter_stake, "seat": 0}]
        ids = [inviter_id]
        for i, inv in enumerate(inv_rows):
            # Dec 18 FINAL same-stake rule (v7): exact inviter stake.
            if inv["stake"] != inviter_stake:
                return {"ok": False, "error": "Different stake — every player must stake exactly the same amount."}
            p = STATE.profiles.get(inv["to_id"], {})
            if inv["stake"] < 0 or inv["stake"] > p.get("coins", 0):
                return {"ok": False, "error": "A player staked more coins than they own."}
            players.append({"id": inv["to_id"], "name": inv["to_name"],
                            "level": int(p.get("xp", 0)) // 500 + 1,
                            "stake": inv["stake"], "seat": i + 1})
            ids.append(inv["to_id"])
        match_id = str(uuid.uuid4())
        STATE.matches.append({
            "id": match_id, "group_id": group_id, "mode": inv_rows[0]["mode"],
            "table": 0, "player_ids": ids, "players": players,
            "status": "waiting", "created_at": now_iso()})
        return {"ok": True, "match_id": match_id, "players": players}


def ws_recv_frame(rfile):
    """Read one client frame. Returns (opcode, payload bytes) or (None, b'')."""
    head = rfile.read(2)
    if len(head) < 2:
        return None, b""
    b0, b1 = head[0], head[1]
    opcode = b0 & 0x0F
    masked = bool(b1 & 0x80)
    length = b1 & 0x7F
    if length == 126:
        length = struct.unpack(">H", rfile.read(2))[0]
    elif length == 127:
        length = struct.unpack(">Q", rfile.read(8))[0]
    mask = rfile.read(4) if masked else b"\x00\x00\x00\x00"
    payload = rfile.read(length) if length > 0 else b""
    if masked:
        payload = bytes(c ^ mask[i % 4] for i, c in enumerate(payload))
    return opcode, payload


# ------------------------------------------------------------------ handler

class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, fmt, *args):
        pass

    # -- helpers ------------------------------------------------------
    def _json(self, status, obj):
        body = json.dumps(obj).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def _read_body(self):
        n = int(self.headers.get("Content-Length", "0") or 0)
        raw = self.rfile.read(n) if n > 0 else b""
        # v8.3: GoTrue rejects an empty / unparsable POST body with
        # HTTP 400 bad_json — the mock does the same (see do_POST).
        # _body_raw keeps the exact bytes so tests can assert what
        # the client actually put on the wire; _body_valid is False
        # for an empty body, invalid JSON, or a JSON non-object.
        self._body_raw = raw.decode("utf-8", "replace")
        self._body_valid = False
        if not raw:
            return {}
        try:
            parsed = json.loads(raw.decode("utf-8"))
        except (ValueError, UnicodeDecodeError):
            return {}
        if not isinstance(parsed, dict):
            return {}
        self._body_valid = True
        return parsed

    def _eq(self, query, key):
        vals = query.get(key, [])
        if not vals:
            return None
        v = vals[0]
        return v[3:] if v.startswith("eq.") else v

    # -- routing ------------------------------------------------------
    def do_GET(self):
        parsed = urlparse(self.path)
        path = parsed.path
        if path == "/health":
            self._json(200, {"ok": True})
            return
        if path == "/__test__/last_post":
            with STATE.lock:
                last = STATE.last_post
            self._json(200, last if last is not None else {})
            return
        if path == "/__test__/rpc_counts":
            # Round 4: how many times each RPC path was called —
            # the single-flight test asserts create_match_from_invites
            # ran exactly once for a group despite a double tick.
            with STATE.lock:
                counts = dict(STATE.rpc_counts)
            self._json(200, counts)
            return
        if path == "/auth/v1/user/identities":
            # v8.2: the bearer's linked identities (GoTrue returns the
            # array). 401 without a bearer.
            uid = _bearer_uid(self.headers)
            if not uid or uid not in STATE.users:
                self._json(401, {"msg": "Missing session."})
                return
            self._json(200, list(STATE.identities.get(uid, [])))
            return
        if path == "/realtime/v1/websocket":
            self._ws_upgrade()
            return
        if path == "/rest/v1/profiles":
            # v8.1 test seam: a failing lookup must surface as an error.
            if STATE.fail_profiles:
                self._json(500, {"error": "profiles lookup failed (test seam)"})
                return
            query = parse_qs(parsed.query)
            rows = list(STATE.profiles.values())
            pid = self._eq(query, "id")
            gmail = self._eq(query, "gmail")
            if pid is not None:
                rows = [r for r in rows if r["id"] == pid]
            if gmail is not None:
                rows = [r for r in rows if r.get("gmail") == gmail]
            self._json(200, rows)
            return
        if path == "/rest/v1/matchmaking_queue":
            query = parse_qs(parsed.query)
            rows = list(STATE.queue.values())
            qid = self._eq(query, "id")
            if qid is not None:
                rows = [r for r in rows if r["id"] == qid]
            self._json(200, rows)
            return
        if path == "/rest/v1/matches":
            query = parse_qs(parsed.query)
            rows = list(STATE.matches)
            # player_ids=cs.{uuid} — array-contains (the v11 poll).
            raw_q = parsed.query
            if "player_ids=cs.{" in raw_q:
                want = raw_q.split("player_ids=cs.{", 1)[1].split("}", 1)[0]
                rows = [r for r in rows if want in r.get("player_ids", [])]
            match_id = self._eq(query, "id")
            group_id = self._eq(query, "group_id")
            status = self._eq(query, "status")
            if match_id is not None:
                rows = [r for r in rows if r.get("id") == match_id]
            if group_id is not None:
                rows = [r for r in rows if r.get("group_id") == group_id]
            if status is not None:
                # v11 match-fix: polls use status=in.(waiting,ready,playing)
                if status.startswith("in.(") and status.endswith(")"):
                    wanted = set(s.strip() for s in status[4:-1].split(","))
                    rows = [r for r in rows if r.get("status") in wanted]
                else:
                    rows = [r for r in rows if r.get("status") == status]
            self._json(200, rows)
            return
        if path == "/rest/v1/presence":
            # v7 (2026-12-01): honour the bounded-list query the client
            # sends (mirror of PostgREST): updated_at=gt.<iso>,
            # level=gte./lte., limit=N. No params -> all rows, newest
            # first (old behaviour, kept for callers without a query).
            query = parse_qs(parsed.query)
            rows = sorted(STATE.presence.values(),
                          key=lambda r: r.get("updated_at", ""), reverse=True)
            since = query.get("updated_at", [""])[0]
            if since.startswith("gt."):
                cutoff = _parse_ts(since[3:])
                if cutoff is not None:
                    rows = [r for r in rows
                            if (ts := _parse_ts(r.get("updated_at"))) is not None
                            and ts > cutoff]
            lo_vals = query.get("level", [])
            # level carries gte. and lte. as two values of one key.
            for val in lo_vals:
                if val.startswith("gte."):
                    try:
                        bound = int(val[4:])
                    except ValueError:
                        continue
                    rows = [r for r in rows if int(r.get("level", 0)) >= bound]
                elif val.startswith("lte."):
                    try:
                        bound = int(val[4:])
                    except ValueError:
                        continue
                    rows = [r for r in rows if int(r.get("level", 0)) <= bound]
            limit = query.get("limit", [""])[0]
            if limit.isdigit():
                rows = rows[:int(limit)]
            self._json(200, rows)
            return
        if path.startswith("/broadcast/"):
            channel = path[len("/broadcast/"):]
            with STATE.lock:
                msgs = [b["msg"] for b in STATE.broadcast_log if b["channel"] == channel]
            self._json(200, msgs)
            return
        if path == "/rest/v1/invites":
            query = parse_qs(parsed.query)
            rows = list(STATE.invites)
            to_id = self._eq(query, "to_id")
            group_id = self._eq(query, "group_id")
            status = self._eq(query, "status")
            if to_id is not None:
                rows = [r for r in rows if r["to_id"] == to_id]
            if group_id is not None:
                rows = [r for r in rows if r["group_id"] == group_id]
            if status is not None:
                # v11: list_outgoing_invites uses status=in.(pending,accepted)
                if status.startswith("in.(") and status.endswith(")"):
                    wanted = set(s.strip() for s in status[4:-1].split(","))
                    rows = [r for r in rows if r.get("status") in wanted]
                else:
                    rows = [r for r in rows if r.get("status") == status]
            rows.sort(key=lambda r: r["created_at"], reverse="desc")
            self._json(200, rows)
            return
        self._json(404, {"msg": "not found"})

    def do_POST(self):
        parsed = urlparse(self.path)
        path = parsed.path
        body = self._read_body()
        with STATE.lock:
            STATE.last_post = {"method": "POST", "path": self.path,
                               "headers": dict(self.headers), "body": body,
                               "raw_body": self._body_raw}
        # v8.3: GoTrue rejects an empty or invalid JSON body on POST
        # with HTTP 400 bad_json ("Could not parse request body as
        # JSON: unexpected end of JSON input") — the v8.2 client sent
        # an EMPTY body for POST {} and the gate 400'd on a live
        # server. The mock enforces the same rule so a client that
        # regresses to an empty body fails here first. A valid "{}"
        # body still succeeds.
        if not self._body_valid:
            self._json(400, {"code": 400, "error_code": "bad_json",
                             "msg": "Could not parse request body as JSON: unexpected end of JSON input"})
            return
        if path == "/auth/v1/signup":
            if STATE.fail_signup:
                self._json(400, {"code": 400, "error_code": "bad_json",
                                 "msg": "Could not parse request body as JSON: unexpected end of JSON input"})
                return
            uid = STATE.new_user()
            self._json(200, STATE.session(uid))
            return
        if path == "/__test__/otp_redirect_fail":
            # Test seam (auth fix, 2026-11-27): toggle the fresh-project
            # behaviour — OTP requests WITH a redirect_to are rejected.
            STATE.otp_redirect_fail = bool(body.get("enabled", False))
            self._json(200, {"ok": True, "enabled": STATE.otp_redirect_fail})
            return
        if path == "/__test__/fail_profiles":
            # Test seam (v8.1): toggle the failing-profiles behaviour.
            STATE.fail_profiles = bool(body.get("enabled", False))
            self._json(200, {"ok": True, "enabled": STATE.fail_profiles})
            return
        if path == "/__test__/link_already_linked":
            # Test seam (v8.2): toggle the already-linked behaviour.
            STATE.link_already_linked = bool(body.get("enabled", False))
            self._json(200, {"ok": True, "enabled": STATE.link_already_linked})
            return
        if path == "/__test__/claim_conflict_once":
            # Test seam (v8.2): the NEXT claim answers 409 once.
            STATE.claim_conflict_once = bool(body.get("enabled", False))
            self._json(200, {"ok": True, "enabled": STATE.claim_conflict_once})
            return
        if path == "/__test__/fail_signup":
            # Test seam (v8.3): POST /auth/v1/signup answers 400
            # bad_json while set (the server-refusal path).
            STATE.fail_signup = bool(body.get("enabled", False))
            self._json(200, {"ok": True, "enabled": STATE.fail_signup})
            return
        if path == "/__test__/set_created_at":
            # Test seam (scale round, 2026-11-28): backdate one row's
            # created_at so cleanup_stale_matchmaking can be exercised
            # without waiting 10 min / 24 h. Body: {"table":
            # "matches" | "matchmaking_queue" | "invites", "id": row id,
            # "created_at": ISO timestamp}.
            table = str(body.get("table", ""))
            row_id = str(body.get("id", ""))
            ts = str(body.get("created_at", ""))
            updated = False
            with STATE.lock:
                if table == "matches":
                    for row in STATE.matches:
                        if row["id"] == row_id:
                            row["created_at"] = ts
                            updated = True
                elif table == "matchmaking_queue":
                    if row_id in STATE.queue:
                        field = str(body.get("field", "created_at"))
                        if field not in ("created_at", "last_seen_at"):
                            field = "created_at"
                        STATE.queue[row_id][field] = ts
                        updated = True
                elif table == "invites":
                    for row in STATE.invites:
                        if row["id"] == row_id:
                            row["created_at"] = ts
                            updated = True
                elif table == "presence":
                    # v7: presence has updated_at, not created_at.
                    if row_id in STATE.presence:
                        STATE.presence[row_id]["updated_at"] = ts
                        updated = True
            if not updated:
                self._json(404, {"msg": "row not found"})
                return
            self._json(200, {"ok": True})
            return
        if path == "/auth/v1/otp":
            email = str(body.get("email", "")).strip().lower()
            if STATE.otp_redirect_fail and "redirect_to" in parsed.query:
                # Fresh project: the Redirect URL is not allow-listed,
                # so GoTrue rejects the redirect variant with 400.
                self._json(400, {"msg": "redirect_to is not allowed"})
                return
            STATE.otps[email] = OTP_CODE
            self._json(200, {})
            return
        if path == "/auth/v1/verify":
            email = str(body.get("email", "")).strip().lower()
            token = str(body.get("token", ""))
            # The leading-zero code is accepted only for an email that
            # was actually sent one (same gate as the normal code).
            sent = STATE.otps.get(email)
            if token != sent and not (sent is not None and token == OTP_CODE_LEADING_ZERO):
                self._json(400, {"msg": "Invalid code — check your Gmail and try again."})
                return
            uid = STATE.email_to_id.get(email)
            if uid is None:
                uid = STATE.new_user(email)
            _add_identity(uid, "email", email)
            self._json(200, STATE.session(uid))
            return
        if path == "/auth/v1/token":
            qs = parse_qs(parsed.query)
            grant = qs.get("grant_type", [""])[0]
            if grant == "id_token":
                # Native login (Dec 17, 2026): Google ID token is
                # "IDTOKEN-<email>", Facebook access token is
                # "FBTOKEN-<display name>" (test stand-ins for the
                # real Credential Manager / Facebook SDK tokens).
                # Anything else is rejected like GoTrue rejects a
                # token that is not for this project.
                provider = body.get("provider", "")
                token = str(body.get("id_token", ""))
                if provider == "google" and token.startswith("IDTOKEN-"):
                    email = token[len("IDTOKEN-"):]
                    if body.get("link_identity"):
                        if STATE.link_already_linked:
                            self._json(422, {"error_code": "identity_already_exists",
                                             "msg": "Identity is already linked to a user"})
                            return
                        uid = _bearer_uid(self.headers)
                        if uid and uid in STATE.users:
                            STATE.users[uid]["email"] = email
                            STATE.email_to_id[email] = uid
                            _add_identity(uid, "google", email)
                            self._json(200, STATE.session(uid))
                            return
                    uid = STATE.email_to_id.get(email)
                    if uid is None:
                        uid = STATE.new_user(email)
                    _add_identity(uid, "google", email)
                    self._json(200, STATE.session(uid))
                    return
                if provider == "facebook" and token.startswith("FBTOKEN-"):
                    name = token[len("FBTOKEN-"):]
                    if body.get("link_identity"):
                        if STATE.link_already_linked:
                            self._json(422, {"error_code": "identity_already_exists",
                                             "msg": "Identity is already linked to a user"})
                            return
                        uid = _bearer_uid(self.headers)
                        if uid and uid in STATE.users:
                            STATE.users[uid]["name"] = name
                            _add_identity(uid, "facebook", "")
                            self._json(200, STATE.session(uid))
                            return
                    uid = None
                    for cand, u in STATE.users.items():
                        if u.get("fb_name") == name:
                            uid = cand
                            break
                    if uid is None:
                        uid = STATE.new_user(None)
                        STATE.users[uid]["fb_name"] = name
                    STATE.users[uid]["name"] = name
                    _add_identity(uid, "facebook", "")
                    self._json(200, STATE.session(uid))
                    return
                self._json(400, {"error_description": "Invalid ID token."})
                return
            if grant == "refresh_token":
                # v11 session restore: "ref-<uid>" (or the rotated
                # "ref-refreshed-<uid>") -> a ROTATED session for the
                # same user (new tokens, same id). Unknown tokens fail.
                token = str(body.get("refresh_token", ""))
                uid = None
                for prefix in ("ref-refreshed-", "ref-"):
                    if token.startswith(prefix):
                        uid = token[len(prefix):]
                        break
                if uid is None or uid not in STATE.users:
                    self._json(400, {"error_description": "Invalid refresh token."})
                    return
                sess = STATE.session(uid)
                sess["access_token"] = "tok-refreshed-" + uid
                sess["refresh_token"] = "ref-refreshed-" + uid
                self._json(200, sess)
                return
            self._json(400, {"error_description": "Invalid grant."})
            return
        if path == "/rest/v1/profiles":
            row = dict(body)
            row.setdefault("id", str(uuid.uuid4()))
            # v8.2: mirror the live unique indexes — a gmail value
            # (including "") colliding with another row's gmail 409s,
            # and a display_name colliding case-insensitively with
            # another row's 409s. An OMITTED gmail key never collides
            # (NULLs never conflict) — that is the v8.2 anon fix: the
            # client omits gmail for anonymous rows instead of
            # sending "". Merge semantics (PostgREST
            # resolution=merge-duplicates): omitted keys keep the
            # row's old values instead of blanking them.
            with STATE.lock:
                if "gmail" in row and row.get("gmail") is not None:
                    for oid, other in STATE.profiles.items():
                        if oid != row["id"] and other.get("gmail") == row.get("gmail"):
                            self._json(409, {"msg": "duplicate key value violates unique constraint \"profiles_gmail_unique_idx\""})
                            return
                if "display_name" in row and str(row.get("display_name", "")) != "":
                    for oid, other in STATE.profiles.items():
                        if oid != row["id"] and str(other.get("display_name", "")).lower() == str(row.get("display_name", "")).lower():
                            self._json(409, {"msg": "duplicate key value violates unique constraint \"profiles_display_name_lower_unique_idx\""})
                            return
                existing = STATE.profiles.get(row["id"])
                if existing is None:
                    row["updated_at"] = now_iso()
                    row.setdefault("created_at", now_iso())
                    STATE.profiles[row["id"]] = row
                else:
                    existing.update(row)
                    existing["updated_at"] = now_iso()
                    row = existing
            self._json(201, [row])
            return
        if path == "/rest/v1/rpc/adopt_anon_profile":
            # v8.2: move the caller's own prior anon row onto the new id.
            caller = _bearer_uid(self.headers)
            self._json(200, adopt_anon_profile_impl(caller, body.get("p_prior_id", "")))
            return
        if path == "/rest/v1/rpc/claim_display_name":
            # v8.2: the unique name claim (see claim_display_name_impl).
            # The one-shot race seam answers 409 once, like the live
            # unique index would when a second writer commits first.
            if STATE.claim_conflict_once:
                STATE.claim_conflict_once = False
                self._json(409, {"msg": "duplicate key value violates unique constraint \"profiles_display_name_lower_unique_idx\""})
                return
            caller = _bearer_uid(self.headers)
            self._json(200, claim_display_name_impl(body.get("p_name", ""), caller))
            return
        if path == "/rest/v1/rpc/search_players":
            q = str(body.get("q", "")).lower()
            exclude = str(body.get("exclude_id", ""))
            out = []
            for row in STATE.profiles.values():
                if row["id"] == exclude:
                    continue
                if q and q not in str(row.get("display_name", "")).lower():
                    continue
                out.append({"id": row["id"], "display_name": row.get("display_name", ""),
                            "level": int(row.get("xp", 0)) // 500 + 1})
            out.sort(key=lambda r: r["display_name"])
            self._json(200, out[:20])
            return
        if path == "/rest/v1/matchmaking_queue":
            row = dict(body)
            row.setdefault("created_at", now_iso())
            row.setdefault("last_seen_at", row["created_at"])
            with STATE.lock:
                STATE.queue[row["id"]] = row
            self._json(201, [row])
            return
        if path == "/rest/v1/presence":
            row = dict(body)
            row["updated_at"] = now_iso()
            with STATE.lock:
                STATE.presence[row["id"]] = row
            self._json(201, [row])
            return
        if path == "/rest/v1/rpc/find_match":
            # The mock has no auth: the caller is the oldest queue row,
            # unless the body carries p_caller_id (MOCK-ONLY seam —
            # the real client never sends it; the SQL uses auth.uid()).
            # Tests queue one player, then the other, then call.
            with STATE.lock:
                STATE.rpc_counts["find_match"] = STATE.rpc_counts.get("find_match", 0) + 1
            caller = body.get("p_caller_id") or None
            self._json(200, find_match_impl(str(body.get("p_mode", "2p")),
                                            bool(body.get("p_widen", False)),
                                            str(caller) if caller else None,
                                            bool(body.get("p_strict", False))))
            return
        if path == "/rest/v1/rpc/create_match_from_invites":
            with STATE.lock:
                STATE.rpc_counts["create_match_from_invites"] = STATE.rpc_counts.get("create_match_from_invites", 0) + 1
            self._json(200, create_match_from_invites_impl(str(body.get("p_group_id", ""))))
            return
        if path == "/rest/v1/rpc/expire_match":
            with STATE.lock:
                STATE.rpc_counts["expire_match"] = STATE.rpc_counts.get("expire_match", 0) + 1
            caller = _bearer_uid(self.headers) or str(body.get("p_caller_id", ""))
            self._json(200, expire_match_impl(str(body.get("p_match_id", "")), caller))
            return
        if path == "/rest/v1/rpc/leave_queue_for_bot":
            with STATE.lock:
                STATE.rpc_counts["leave_queue_for_bot"] = STATE.rpc_counts.get("leave_queue_for_bot", 0) + 1
            caller = _bearer_uid(self.headers) or str(body.get("p_caller_id", ""))
            self._json(200, leave_queue_for_bot_impl(caller))
            return
        if path == "/rest/v1/rpc/cleanup_stale_matchmaking":
            # No args; returns the v2 dict (mirror of
            # 2026-12-01-cleanup-v2.sql).
            with STATE.lock:
                STATE.rpc_counts["cleanup_stale_matchmaking"] = STATE.rpc_counts.get("cleanup_stale_matchmaking", 0) + 1
            self._json(200, cleanup_stale_matchmaking_impl())
            return
        if path == "/rest/v1/invites":
            row = dict(body)
            row["id"] = str(uuid.uuid4())
            row.setdefault("status", "pending")
            row["created_at"] = now_iso()
            row["updated_at"] = now_iso()
            with STATE.lock:
                STATE.invites.append(row)
            broadcast_invite(row, "INSERT")
            self._json(201, [row])
            return
        self._json(404, {"msg": "not found"})

    def do_DELETE(self):
        parsed = urlparse(self.path)
        query = parse_qs(parsed.query)
        if parsed.path == "/rest/v1/matchmaking_queue":
            qid = self._eq(query, "id")
            with STATE.lock:
                STATE.queue.pop(qid, None)
            self._json(200, [])
            return
        if parsed.path == "/rest/v1/presence":
            qid = self._eq(query, "id")
            with STATE.lock:
                STATE.presence.pop(qid, None)
            self._json(200, [])
            return
        self._json(404, {"msg": "not found"})

    def do_PATCH(self):
        parsed = urlparse(self.path)
        if parsed.path == "/rest/v1/matchmaking_queue":
            # Dec 21 queue heartbeat PATCH (last_seen_at/webrtc).
            query = parse_qs(parsed.query)
            qid = self._eq(query, "id")
            body = self._read_body()
            with STATE.lock:
                row = STATE.queue.get(qid)
                if row is None:
                    self._json(200, [])
                    return
                row.update(body)
                updated = dict(row)
            self._json(200, [updated])
            return
        if parsed.path == "/rest/v1/matches":
            query = parse_qs(parsed.query)
            match_id = self._eq(query, "id")
            body = self._read_body()
            with STATE.lock:
                for row in STATE.matches:
                    if row["id"] == match_id:
                        row.update(body)
                        updated = dict(row)
                        break
                else:
                    self._json(404, {"msg": "match not found"})
                    return
            self._json(200, [updated])
            return
        if parsed.path == "/rest/v1/invites":
            query = parse_qs(parsed.query)
            invite_id = self._eq(query, "id")
            body = self._read_body()
            with STATE.lock:
                for row in STATE.invites:
                    if row["id"] == invite_id:
                        row.update(body)
                        row["updated_at"] = now_iso()
                        updated = dict(row)
                        break
                else:
                    self._json(404, {"msg": "invite not found"})
                    return
            broadcast_invite(updated, "UPDATE")
            self._json(200, [updated])
            return
        self._json(404, {"msg": "not found"})

    # -- realtime websocket -------------------------------------------
    def _ws_upgrade(self):
        key = self.headers.get("Sec-WebSocket-Key", "")
        accept = base64.b64encode(
            hashlib.sha1((key + WS_GUID).encode("ascii")).digest()).decode("ascii")
        self.send_response(101, "Switching Protocols")
        self.send_header("Upgrade", "websocket")
        self.send_header("Connection", "Upgrade")
        self.send_header("Sec-WebSocket-Accept", accept)
        self.end_headers()
        sock = self.connection
        with STATE.lock:
            STATE.ws_clients.add(sock)
        try:
            while True:
                opcode, payload = ws_recv_frame(self.rfile)
                if opcode is None:
                    break
                if opcode == 0x8:  # close
                    break
                if opcode == 0x9:  # ping -> pong
                    try:
                        sock.sendall(bytes([0x8A, len(payload)]) + payload)
                    except OSError:
                        break
                    continue
                if opcode != 0x1:  # text only
                    continue
                try:
                    msg = json.loads(payload.decode("utf-8"))
                except (ValueError, UnicodeDecodeError):
                    continue
                event = msg.get("event", "")
                ref = msg.get("ref")
                if event == "broadcast":
                    topic = str(msg.get("topic", ""))
                    if topic.startswith("realtime:carrom-match-"):
                        channel = topic[len("realtime:"):]
                        payload = msg.get("payload", {})
                        if str(payload.get("event", "")) == "signal":
                            broadcast_signal(channel, payload.get("payload", {}))
                    continue
                if event == "phx_join":
                    ws_send_text(sock, json.dumps({
                        "topic": msg.get("topic", ""), "event": "phx_reply",
                        "payload": {"status": "ok", "response": {}}, "ref": ref}))
                elif event == "heartbeat":
                    ws_send_text(sock, json.dumps({
                        "topic": "phoenix", "event": "phx_reply",
                        "payload": {"status": "ok", "response": {}}, "ref": ref}))
        finally:
            with STATE.lock:
                STATE.ws_clients.discard(sock)
            try:
                sock.close()
            except OSError:
                pass


class Server(ThreadingHTTPServer):
    # Scale round (worker 3's probe): the default listen backlog
    # (ThreadingHTTPServer.request_queue_size = 5) drops connections
    # at ~250 simultaneous clients. 1024 lets the scale drivers'
    # 600-way bursts through (600 simultaneous SYNs still reset a
    # few connections at 128 — the accept loop cannot drain that
    # fast); the mock is test-only, so a generous backlog costs
    # nothing. Kernel somaxconn on this VM is 4096, so 1024 is
    # honoured.
    request_queue_size = 1024


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--port", type=int, default=18080)
    args = ap.parse_args()
    server = Server(("127.0.0.1", args.port), Handler)
    print("MOCK_SUPABASE_READY %d" % args.port, flush=True)
    server.serve_forever()


if __name__ == "__main__":
    main()
