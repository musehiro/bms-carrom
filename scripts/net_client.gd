class_name NetClient
extends Node

## Online client for BMS Carrom (design doc 6.2, 6.5).
## Autoload "Net" — the node path (/root/Net) MUST match the server's relay
## node path, because Godot RPCs are addressed by node path. The server
## (server/ project) runs the same path with a server-side script.
##
## v11 P2P (plan §1.5): ONLINE now plays phone-to-phone over WebRTC
## (WebRTCMultiplayerPeer mesh + Supabase Realtime Broadcast signalling
## on the ONE existing socket — see scripts/p2p_signalling.gd and
## scripts/supabase.gd). The high-level RPC layer (_relay: shot / state /
## forfeit) is transport-agnostic and unchanged; only _send() addressing
## changed (2p: rpc_id(opponent); 4p: loop over the other peers).
## v7 RELAY FALLBACK (2026-12-01): the native WebRTC plugin never loads
## on the real phone (packaged correctly — the .so is in the APK — but
## the GDExtension fails to load at Android runtime, so
## webrtc_available() is false and the old code fail-fasted the search
## with "the WebRTC plugin did not load"). When the plugin is missing,
## the match channel itself carries the game: _send() wraps each
## gameplay message in a Broadcast "game" message and the peer
## unwraps it into the same _handle_remote_message() the mesh RPC
## uses — same signals, same match flow, no plugin needed. WebRTC
## stays the preferred transport whenever it loads (lower latency);
## the relay is automatic, silent, and needs no user choice.
## The transport switch below keeps the old ENet internet path behind
## TRANSPORT_LEGACY_ENET for one version (rollback); LAN hosting is
## untouched. Public interface UNCHANGED: same signals + methods.
##
## Connects to the BMS Carrom relay/matchmaking server (see
## docs/online-server.md) over ENet — LEGACY path only now; the server
## is frozen (docs/online-server.md). The server only matched players
## and relayed messages — both clients simulate the same physics from
## the same shot inputs, with a full state snapshot after every shot
## to resync.
##
## Protocol (JSON strings sent via the _relay RPC):
##   P2P (v11): matchmaking/signalling via Supabase (queue + matches
##     rows, Broadcast offer/answer/ICE); gameplay is the same _relay
##     messages below, addressed peer-to-peer instead of via peer 1.
##   C->S {"type":"queue","name":str,"level":int,"table":int,"stake":int}
##   S->C {"type":"matched","opponent":str,"opp_level":int,"you_break":bool,"opp_stake":int}
##   C->S {"type":"leave_queue"}           (cancel a search without disconnecting)
##   C->S {"type":"lobby_ready","seat":int} / S->C (relayed to the room)
##   C->S {"type":"lobby_leave"}           (leave the lobby; room dissolves)
##   C->S {"type":"shot","sx":float,"dx":float,"dy":float,"power":float}
##   S->C {"type":"shot", ...same...}            (relayed to the opponent)
##   C->S {"type":"aim","sx":float,"sy":float,"dx":float,"dy":float,"power":float,"aiming":bool}
##   S->C {"type":"aim", ...same...}             (live aim, v8.5 — best-effort)
##   C->S {"type":"chat","text":str}             (quick-chat line, v10-social — one of QuickChat.LINES/EMOJIS only, rate-limited by the sender; display-only, never game state)
##   S->C {"type":"chat", ...same...}            (relayed to the opponent)
##   C->S {"type":"state", ...}                  (snapshot after settling)
##   S->C {"type":"state", ...}                  (relayed)
##   C->S {"type":"forfeit"}  /  S->C {"type":"opponent_left"}
##   S->C {"type":"error","message":str}
## v8 BOTH-JOINED GATE (2026-12-01): the board opens ONLY when BOTH
##   phones confirmed they joined the match. A relay "hello" proves a
##   peer is on the channel; a game-level {"type":"join"} proves the
##   peer heard MY hello and is ready. `matched` fires only when every
##   expected peer is transport-present AND join-confirmed (see
##   _p2p_check_both_joined) — a one-sided board is impossible, and a
##   peer that never joins fails cleanly at the 20 s watchdog with
##   "Opponent didn't join — stake refunded". The hello/join exchange
##   is re-sent every 2 s until the gate completes on BOTH sides (the
##   v7 hello loop stopped the moment ONE side connected, stranding a
##   peer that subscribed a moment later — the Dec 1 one-sided match).
## F13 Phase 2 (v11): when signed in, queue / invite_join ALSO carry
##   "account_id" (Supabase user id) + "access_token" (Supabase JWT).
##   A verifying server checks the token against Supabase, uses the
##   VERIFIED level/stake for matchmaking, and the matched payload then
##   carries "your_stake" + "verified_stakes":true — the client must use
##   those stakes, not its claimed ones (see Settlement). The fields
##   are omitted entirely when not signed in (LAN / offline / guest),
##   and are NEVER logged. At match end the client sends
##   C->S {"type":"result","outcome":"win"|"loss"|"draw"} and the server
##   answers S->C {"type":"settlement","payout":int,"pot":int} once both
##   sides agree — the server, not each client, decides the payout.
##   With no live server (or an old one) there is no settlement and the
##   client falls back to the local Stakes math as before.
## "table" is only the matchmaking BAND (from Stakes.band_for_stake) — the
## pot uses each player's own "stake", which the server exchanges in the
## matched message. Missing stake fields default to 0 (friendly match).

signal matched(opponent: Dictionary)
## v10 Disc Pool mode guard: a peer whose game mode differs from mine
## (Classic vs Disc Pool) — the server queue cannot tell them apart,
## so the join-confirm exchange is where the mismatch is caught.
## Fires once per match with the peer's mode + the match id; Main
## refuses the match like an unequal stake (plain toast, search
## killed, never a board). A join with NO game_mode means an older
## build (v9 or earlier), which only ever plays Classic.
signal mode_mismatch(peer_mode: String, match_id: String)
## Match found (2026-11-28 match-start fix / VS pairing screen): fires
## the moment a validated match is joined and the P2P mesh begin
## starts (join_match -> _begin_p2p_match), with the same matched
## payload the lobby consumes (players, seats, stakes, match_id).
## The pairing screen shows both players + pooled stakes from this
## while the mesh connects; `matched` still fires only once the mesh
## is up (game start). Nothing listens yet — the VS-screen worker
## wires Main to this signal.
signal match_found(payload: Dictionary)
signal lobby_ready_received(data: Dictionary) # v11 lobby: a room-mate tapped READY
signal shot_received(data: Dictionary)
signal state_received(data: Dictionary)
signal opponent_left
signal queue_failed(message: String)
## v7 relay fix: the peer's end-of-match report {type:"result",
## outcome:"win"|"loss"|"draw"}. In P2P there is no server to settle
## the pot — each side still credits its local Stakes math from the
## synced final state — but the report must ARRIVE (before this fix
## _relay dropped "result" and "forfeit" alike, so a forfeit never
## reached the opponent and neither side ever saw the other's report).
## Main does not consume this yet; it exists so the report is no
## longer silently dropped, and so tests can prove it arrives.
signal result_received(data: Dictionary)
## v8.4 turn/result authority: the match authority (the breaker — see
## MatchScreen._is_turn_authority) is the ONLY phone that decides
## turn-passing, timeouts and forfeit results. Its decisions travel
## as authoritative messages the other phone applies, never computes:
## "turn" (turn + timer), "auth_result" (winner + reason + seq),
## "result_ack" (peer confirmed the result), "resync_request"
## (a queued shot needs the authority's fresh state). Main forwards
## auth_result to MatchScreen; result_ack/turn/resync are consumed
## there directly.
signal auth_result_received(data: Dictionary)
signal result_ack_received(data: Dictionary)
signal turn_received(data: Dictionary)
signal resync_requested(data: Dictionary)
## v8.5 opposite sides: the shooter's live aim {type:"aim", sx, sy,
## dx, dy, power, aiming} — striker slide + aim arrow/guide while
## they aim, so the peer renders the opponent aiming on the far side
## instead of only seeing the shot after it fires. Best-effort like
## shot/state (throttled by the sender; a stale one is harmless).
signal aim_received(data: Dictionary)
## v10-social: a quick-chat line from the opponent
## {type:"chat", text:str} — one of QuickChat.LINES / EMOJIS only
## (anything else is dropped in _handle_remote_message before this
## fires). Display-only: MatchScreen renders it as a speech bubble
## and nothing else reads it — it can never change game state, the
## turn, or the turn authority.
signal chat_received(data: Dictionary)
## Non-fatal matchmaking notice (2026-11-28): a join/validation problem
## worth showing the player WITHOUT killing the search — Main toasts it
## and the search keeps polling. queue_failed is fatal (it closes the
## search popup), so a transient failure must never use it.
signal match_notice(message: String)
## F13 Phase 2 (v11): the server's authoritative payout for a finished
## online match — {type:"settlement", payout:int, pot:int,
## verified:true}. Main forwards it to MatchScreen, which credits the
## server's payout instead of its local computation. Never fires with
## no live server (offline / LAN / bot / tour / solo).
signal settlement_received(data: Dictionary)
signal connection_lost # L4: the server connection dropped. Main handles
	# it ONLY while searching; mid-match drops stay with MatchScreen's
	# opponent_left path (queue_failed must not fire there — it would
	# toast "search failed" over a live match).
signal connected_to_server
signal lan_host_found(host: Dictionary) # {name, ip, port}
signal lan_discovery_failed(message: String)

const DEFAULT_HOST := "127.0.0.1" # localhost for testing; set a real host in Settings
const DEFAULT_PORT := 8910
const LAN_BEACON_PORT := 8911 # UDP broadcast port for same-Wi-Fi discovery
const LAN_BEACON_INTERVAL := 1.0 # seconds between host beacons

## v11 transport switch (plan §5). LAN_HOST = same-Wi-Fi hosting (the
## _hosting flag — untouched). P2P = WebRTC mesh over the internet
## (default for ONLINE). LEGACY_ENET = the old ENet relay server path
## (kept for one version so a rollback is a one-line change: set
## transport = TRANSPORT_LEGACY_ENET, or call use_legacy_enet()).
## The switch only affects the INTERNET paths (queue / invite join);
## LAN host/join never consult it.
const TRANSPORT_LAN_HOST := 0
const TRANSPORT_P2P := 1
const TRANSPORT_LEGACY_ENET := 2
var transport := TRANSPORT_P2P
## P2P connection timeout (plan §1.4): 20 s from offer to CONNECTED.
const P2P_CONNECT_TIMEOUT := 20.0
## Random-search timeout (V6 pairing, 2026-12-01): a random search
## that never matches must END. The Dec 1 retest sat on the VS
## "Searching" screen for ~24 min with no toast and no way out:
## nothing bounded the random search (the invite search has a 180 s
## timeout; the random search had none, on either side — Net only
## widened the level window at 30 s, Main's _process has no timeout
## for the internet/VS mode). Two phones searching at once normally
## pair in seconds; 120 s is a generous bound for a 4p search too.
const P2P_SEARCH_TIMEOUT := 120.0
## P2P offer retry interval (2026-11-28 match-start fix): the first
## offer goes out before the peer joins the match channel, so it is
## re-issued every 2 s until the peer answers (see _p2p_retry_offers).
const P2P_OFFER_RETRY_INTERVAL := 2.0
## P2P search poll interval (plan §1.3): find_match every 2 s.
const P2P_POLL_INTERVAL := 2.0
## P2P invite wait (same as the old server room hold): 180 s.
const P2P_INVITE_TIMEOUT := 180.0
## find_match's "not in the queue" error (SQL function text): the
## self-heal re-inserts the row when the RPC answers exactly this.
const NOT_IN_QUEUE_ERROR := "You are not in the queue."
## Dec 21 ghost/VS-hang fixes: a mesh that has not connected in
## 10 s downgrades to the Broadcast relay with a fresh +10 s
## budget (mixed 32-bit relay vs arm64 mesh used to deadlock to
## the 20 s watchdog, then home). Queue heartbeat every 4 s so
## find_match (v8 SQL) can refuse ghost queue rows; presence
## older than 90 s at match_found is a ghost, failed fast into
## Main's recovery instead of a 20 s VS hang.
const RELAY_DOWNGRADE_AFTER_S := 10.0
const RELAY_DOWNGRADE_BUDGET_S := 10.0
const QUEUE_HEARTBEAT_INTERVAL_S := 4.0
const REALTIME_RECONNECT_INTERVAL_S := 2.0
const GHOST_PRESENCE_STALE_S := 45

## True when the WebRTC classes loaded (webrtc-native plugin present).
## The startup guard: ONLINE degrades gracefully when false — Main
## falls back to the legacy path or shows "online is unavailable in
## this build", never a crash. Static + pure so tests can call it
## without an instance. Uses ClassDB (no direct class references) so
## this script still parses on a build where the classes are absent.
##
## ROUND 4 (2026-11-30): ClassDB.class_exists is NOT enough. On native
## platforms WITHOUT the webrtc-native GDExtension, instantiate()
## returns a WebRTCPeerConnectionExtension STUB whose methods return OK
## but do nothing — create_offer() never fires
## session_description_created, no ICE candidates are ever gathered,
## the connection state stays NEW forever (proven headless 2026-11-30:
## in an un-imported worktree the stub returns
## WebRTCPeerConnectionExtension and the offer SDP is empty; with the
## plugin it returns WebRTCLibPeerConnection and a real 445-byte offer
## SDP). The old check returned true for the stub, so a phone without
## the plugin sailed past every guard and stalled silently for 20 s on
## the VS screen instead of failing fast with the "plugin did not
## load" toast. Check the instantiated class, not just existence.
static func webrtc_impl_class_name() -> String:
	var probe = ClassDB.instantiate("WebRTCPeerConnection")
	if probe == null:
		return ""
	return String(probe.get_class())

## Pure helper for the check above (and its tests): the stub class name
## is the one implementation that cannot connect.
static func webrtc_impl_is_real(impl_class: String) -> bool:
	return impl_class != "" and impl_class != "WebRTCPeerConnectionExtension"

static func webrtc_available() -> bool:
	if not ClassDB.class_exists("WebRTCPeerConnection"):
		return false
	if not ClassDB.class_exists("WebRTCMultiplayerPeer"):
		return false
	return webrtc_impl_is_real(webrtc_impl_class_name())

## v7 relay fix: true when a match must play over the Broadcast
## relay instead of a WebRTC mesh — the plugin did not load (the
## real-phone case: the extension is packaged but fails to load at
## Android runtime), or the test/manual override forced the relay.
func _p2p_use_relay() -> bool:
	return _force_relay_transport or not webrtc_available()

## True while the CURRENT match is playing over the Broadcast relay
## (false on the mesh path and outside a match). Diagnostics +
## tests; the UI never branches on it — the match plays the same.
func using_relay_transport() -> bool:
	return _relay_mode

## Rollback helper: force the legacy ENet internet path for this run.
func use_legacy_enet() -> void:
	transport = TRANSPORT_LEGACY_ENET

## v11 breaker (plan §1.5, deterministic option): derived from the
## match id so both sides agree with no round-trip. Delegates to
## P2PSignalling (pure, unit-tested).
static func breaker_seat_for_match(match_id: String, player_count: int) -> int:
	return P2PSignalling.breaker_seat_for_match(match_id, player_count)

var _peer: ENetMultiplayerPeer = null
var _connected := false

## --- v11 P2P state ------------------------------------------------------
## WebRTC objects are held UNTYPED (Variant) on purpose: the classes
## only exist when the webrtc-native plugin loaded, and a typed var
## would fail to parse on a build without them. Every access is
## guarded by webrtc_available() / null checks.
var _mesh = null # WebRTCMultiplayerPeer (mesh) once a P2P match starts
var _p2p_conns := {} # peer_id (int) -> WebRTCPeerConnection
var _p2p_pending_ice := {} # peer_id -> Array of buffered ICE dicts
var _p2p_remote_desc_set := {} # peer_id -> bool (remote SDP applied)
var _p2p_connected_peers := {} # peer_id -> bool (mesh peer_connected)
var _p2p_all_connected := false
var _p2p_connect_elapsed := 0.0
var _p2p_offer_retry_accum := 0.0 # time since the last offer retry (see _p2p_retry_offers)
var _p2p_offer_sdp := {} # peer_id -> MY first-offer SDP (re-sent by the retry; see _p2p_retry_offers)
var _p2p_offer_peer_ids: Array = [] # peer ids I have offered to (retry targets)
## R3 (2026-11-30): MY ICE candidates, per peer, kept so the retry can
## re-send them. Trickle ICE is sent once via Broadcast, and Broadcast
## only delivers to clients subscribed at send time — the peer joins
## the match channel up to ~2 s after the offer, so early candidates
## are lost. The TURN relay candidate is allocated LATE (~1-3 s) and
## is the only candidate that can connect two phones on carrier NATs.
var _p2p_my_ice := {} # peer_id -> Array of {mid, index, sdp}
## R3: MY answer SDP, per peer, kept for the same reason — if the
## offerer missed the first answer, the retry re-sends it.
var _p2p_answer_sdp := {} # peer_id -> answer SDP
## R4 (2026-11-30): MY gathered ICE candidate types, per peer — the
## one fact the 2026-11-30 phone stalls never reported. A phone that
## gathers only host candidates on a carrier NAT can never connect
## (no relay); a phone that gathers a relay candidate but never
## connects has a different (ICE-pairing/firewall) problem. The
## watchdog toast carries the summary so the next phone test is
## decisive instead of "still stalls".
var _p2p_ice_types := {} # peer_id -> {host:int, srflx:int, relay:int, other:int}
var _p2p_remote_offer_sdp := {} # peer_id -> remote offer SDP I applied (fresh-offer detection)
var _p2p_match_watchdog_elapsed := 0.0 # total time in one match, across settle migrations (see _process)
var _p2p_migrating := false # true while a settle migration is joining the newer match
var _p2p_searching := false # random queue search in progress (P2P)
var _p2p_search_starting := false # insert in flight — the first tick
	# must not fire until the queue row is confirmed landed (2026-11-28:
	# the tick fired on the next frame, before the async insert landed,
	# and find_match answered "You are not in the queue.").
var _p2p_search := {} # {name, level, table, stake, mode, strict}
var _p2p_search_elapsed := 0.0
var _p2p_last_find_error := "" # last find_match error already toasted
	# (V6 pairing — dedup, like the validate-fail pair below: the
	# tick retries every 2 s, so the same error must not toast-spam).
var _p2p_widened := false # ±4 window after 30 s (plan §1.3)
var _p2p_poll_accum := 0.0
var _p2p_poll_busy := false # ONE flag for the whole tick (find_match +
	# the discovery polls): held from tick start to tick end on EVERY
	# path, so two find_match RPCs can never overlap and a slow call
	# can never start a second one behind it (the 2026-11-28 burst).
var _p2p_rpc_in_flight: Dictionary = {} # group_id -> true while a
	# create_match_from_invites call for that group is in flight.
	# Single-flight guard: two concurrent ticks must never issue the
	# RPC twice for one group — the server check-then-insert races
	# and both calls insert a match (incident 2026-11-28 05:18:47:
	# two calls in the same second made two duplicate matches).
	# Set before the await, erased right after it returns.
var _p2p_last_validate_fail_id := "" # last match_id whose validation
var _p2p_last_validate_fail_reason := "" # failure was toasted — the
	# tick retries every 2 s, so the same failure must not toast-spam.
## Scale hardening (2026-11-28): opportunistic stale-matchmaking
## cleanup — at most one cleanup_stale_matchmaking() RPC call per 5
## min per phone (unix time of the last call; 0 = never). The call is
## best-effort and never blocks a search (see
## _maybe_cleanup_stale_matchmaking).
const CLEANUP_MIN_INTERVAL_SECONDS := 300
var _cleanup_last_call_unix := 0
var _p2p_settle_accum := 0.0 # settle poll cadence while waiting for
	# the peer (split-brain convergence, 2026-11-28)
var _p2p_settle_busy := false # one settle poll at a time
var _p2p_invite_searching := false # invite match resolution in progress
var _p2p_invite := {} # {group_id, name, level, stake, mode, table, is_inviter}
var _p2p_invite_elapsed := 0.0
var _p2p_joining := false # a join_match call is in flight (re-entry guard)
var _discovery_active := false # invite-match discovery poll (B3)
var _discovery_group_id := "" # the invite group being waited on ("" = any)
var _discovery_mode := "2p" # the mode the discovery prefers
var _p2p_match_id := ""
## v10 Disc Pool mode guard: the game mode this phone searched for
## ("classic" | "discpool"). Main sets it when a random search
## starts; every other flow leaves the default "classic" (invite /
## LAN matches never carry a Disc Pool intent today). The game-level
## "join" carries each phone's mode, and a join whose mode differs
## from mine is refused, never counted — see _join_message() and the
## "join" arm of _handle_remote_message.
var expected_game_mode := "classic"
var _mode_mismatch_emitted := false
## v8 dedupe (2026-12-01 duplicate-match incident): match ids *I*
## expired, as a set, for the whole session. A matches row is never
## expired by the server when a match ends, so the client must — and
## the server poll can still return an expired row until the PATCH
## lands, so the row must ALSO be remembered locally as dead: every
## later poll (search start, tick) skips it. A dead row stays dead
## forever (expired on the server), so the set is append-only.
var _p2p_dead_match_ids := {}
var _p2p_players: Array = [] # seat-ordered [{id, name, level, stake, seat}]
var _p2p_my_seat := 0
var _p2p_my_id := ""
var _p2p_failed := false
## v7 RELAY TRANSPORT (2026-12-01): when the native WebRTC plugin did
## not load, the match plays over the Supabase Broadcast channel
## instead of a mesh. _relay_mode is set in _begin_p2p_match only
## (never during search — the search is transport-agnostic); _send()
## routes through it, _on_p2p_signal unwraps "hello"/"game", and the
## 20 s match watchdog in _process bounds the hello exchange exactly
## like it bounds the mesh connect. _force_relay_transport is the
## test/manual override: it forces the relay even where the plugin
## DOES load, so the relay path is provable headless (the sandbox
## plugin loads, so without the override the relay could never be
## exercised in tests). It is false in the shipped game.
var _relay_mode := false
var _force_relay_transport := false
var _relay_downgraded := false # mesh -> relay mid-match (Dec 21)
var _p2p_watchdog_deadline := P2P_CONNECT_TIMEOUT
var _queue_heartbeat_accum := 0.0
var _queue_heartbeat_busy := false
var _realtime_assert_accum := 0.0
var _relay_helloed := {} # peer_id (int) -> true once that peer's hello arrived
var _relay_hello_accum := 0.0 # time since the last hello (re-)send
## v8 both-joined gate (2026-12-01): the board opens ONLY when BOTH
## phones confirmed they joined the match. _p2p_peer_joined is
## peer_id -> true once that peer's join-confirm arrived (either
## transport — the mesh RPC and the relay "game" wrap both land in
## _handle_remote_message). _p2p_join_sent is peer_id -> true once I
## sent my join-confirm to that peer (mesh: once, the RPC is
## reliable; relay: re-sent every 2 s with the hellos, because
## Broadcast drops to non-subscribers). _relay_join_accum is the
## time since the last join (re-)send.
var _p2p_peer_joined := {}
var _p2p_join_sent := {}
var _relay_join_accum := 0.0
## Jan 1 two-phone VS-stuck fix: gate completion is ASYMMETRIC when
## Broadcast drops a hello/join — one phone entered the board (its
## gate completed) and stopped re-sending, the other never received
## that phone's join, sat on VS until the watchdog, then its bye
## resigned it on the entered phone after the break. So hello/join
## keep re-sending for a grace window AFTER all_connected, until a
## real game message from the peer proves its board is up too.
var _p2p_connected_elapsed := 0.0
var _p2p_peer_game_seen := false
const P2P_JOIN_GRACE_S := 25.0

## Test seam (2026-12-01): a second NetClient in one tree needs its
## OWN Supabase client (the real _sb() resolves the single
## /root/Supabase node). Tests set this to their per-instance fake;
## null in the shipped game, where _sb() resolves the autoload.
var _sb_override: Node = null
## Cancel guards (2026-12-01, VS BACK button): a cancel must win
## cleanly over a match found at the same moment, and a fresh search
## after a cancel must work immediately.
## _p2p_epoch is bumped on every cancel AND every new search start:
## an operation that captured an older epoch aborts instead of
## joining a stale match. The epoch — not a sticky bool — is the
## guard, on purpose: a bool stays set until a new search starts, and
## it wrongly blocked an EXPLICIT later join (supabase_mock_test:
## cancel -> direct join_match of a formed invite match must still
## work). An explicit new join uses the current epoch and proceeds;
## only continuations captured before the cancel/new-search abort.
## _p2p_match_epoch is the epoch the CURRENT match began under
## (set in _begin_p2p_match, cleared in _clear_p2p): a mesh connect
## for a superseded match is ignored in _p2p_maybe_connected.
var _p2p_epoch := 0
var _p2p_match_epoch := -1 # epoch the current match began under (-1 = none)

## v8.4: the last message handed to _send (see send_* above).
## Tests read this — a headless NetClient has no transport, so the
## send itself is the observable fact.
var last_sent: Dictionary = {}

## Current P2P match id ("" = none). Main reads this when cancelling
## the VS screen so a late `matched` for THAT match can be ignored
## while later matches still open normally.
func p2p_match_id() -> String:
	return _p2p_match_id

## v8 dedupe (2026-12-01 duplicate-match incident): expire the
## CURRENT match row on the server (status -> 'expired') and remember
## its id as dead for this session (see _p2p_dead_match_ids). A
## matches row is NEVER expired by the server when a match ends —
## nothing ever sets status to 'playing' / 'finished' — so without
## this call the row sits at 'waiting' until the 10-min cleanup, and
## the next search's find_match pairs the same two players AGAIN
## (Dec 1: rows 53f344a1 + 64f3aa75, 30 s apart). Best-effort and
## fire-and-forget (the _fail_p2p pattern): the caller never waits on
## it, and an expiry that never lands is still safe — the dead set
## keeps every later poll from re-joining the row. Does NOT clear
## _p2p_match_id: the caller decides the local state (cancel /
## _clear_p2p clear it; the result paths leave the id for the
## search-start cleanup to expire-then-clear).
func mark_dead_match_id(mid: String) -> void:
	if mid != "":
		_p2p_dead_match_ids[mid] = true

func expire_current_match_row() -> void:
	if _p2p_match_id == "":
		return
	var mid := _p2p_match_id
	# Dead set FIRST (Dec 21): even with no Supabase client the row
	# must never be re-picked by a later poll.
	mark_dead_match_id(mid)
	var sb := _sb()
	if sb == null:
		return
	print("[MATCH] expiring match row %s (ended / never started — must never be re-paired)" % mid)
	_expire_match_async(sb, mid)

## Expire via the v8 expire_match RPC when reachable (the direct
## PATCH is RLS-blocked); fall back to the PATCH when the RPC is
## not deployed yet. Best-effort, never awaited by callers.
func _expire_match_async(sb: Node, mid: String) -> void:
	if sb.has_method("call_expire_match"):
		await sb.call_expire_match(mid)
		return
	if sb.has_method("_http"):
		var res: Dictionary = await sb._http(HTTPClient.METHOD_POST,
			"/rest/v1/rpc/expire_match", {"p_match_id": mid}, true)
		if bool(res.get("ok", false)):
			return
		# RPC not deployed yet (404) — try the old PATCH; the dead
		# set above is the real guard either way.
	if sb.has_method("expire_match"):
		sb.expire_match(mid)

## v8 dedupe: is this polled row joinable for the current RANDOM
## search? Rejects rows I already expired (dead set — the server poll
## can still return one until the PATCH lands) and rows of another
## mode (pick_match_row's "newest row at all" fallback must never
## pull a 4p row into a 2p search, or vice versa). Pure apart from
## the dead set — unit-tested via the scene test.
func _random_row_joinable(row: Dictionary, mode: String, stake: int = -1) -> bool:
	if row.is_empty():
		return false
	if _p2p_dead_match_ids.has(String(row.get("id", ""))):
		return false
	if String(row.get("mode", "2p")) != mode:
		return false
	# Dec 21: a RANDOM poll must never pull in an invite-group row
	# or a different-stake row (the old check was mode-only, so a
	# stale invite/unequal row could be joined from a random
	# search and then refused on the VS screen / hang).
	var gid = row.get("group_id", null)
	if gid != null and String(gid) != "":
		return false
	var status := String(row.get("status", "waiting"))
	if status != "waiting" and status != "ready" and status != "playing":
		return false
	var created := String(row.get("created_at", ""))
	if created != "" and iso_age_seconds(created) > 600:
		return false
	var want_stake := stake
	if want_stake < 0 and _p2p_search.has("stake"):
		want_stake = int(_p2p_search.get("stake", -1))
	if want_stake >= 0:
		if row.has("stake") and int(row.get("stake", want_stake)) != want_stake:
			return false
		var players: Array = row.get("players", [])
		for pl in players:
			if pl is Dictionary and pl.has("stake") \
					and int(pl.get("stake", want_stake)) != want_stake:
				return false
	return true

## Seconds since an ISO timestamp, -1 when unparseable. Pure.
static func iso_age_seconds(iso: String, now_unix: int = -1) -> int:
	if iso == "":
		return -1
	var core := iso.split("+", false, 1)[0].split("Z", false, 1)[0]
	core = core.replace("T", " ").split(".", false, 1)[0]
	var stamp := Time.get_unix_time_from_datetime_string(core)
	if stamp <= 0:
		return -1
	var now := now_unix if now_unix >= 0 else int(Time.get_unix_time_from_system())
	return now - int(stamp)

## Dec 21 ghost guard, pure: a presence row for an opponent whose
## updated_at is older than the stale bound. Missing/unparseable
## rows are NOT ghosts (presence may simply not be running).
static func presence_rows_have_ghost(rows: Array, opponent_ids: Array,
		now_unix: int = -1, stale_s: int = GHOST_PRESENCE_STALE_S) -> bool:
	for row in rows:
		if not (row is Dictionary):
			continue
		if not opponent_ids.has(String(row.get("id", ""))):
			continue
		var age := iso_age_seconds(String(row.get("updated_at", "")), now_unix)
		if age > stale_s:
			return true
	return false

## Dec 21, pure: does the Realtime socket need a reconnect?
## ws_state: -1 unknown/no socket, 0 connecting, 1 open,
## 2 closing, 3 closed (WebSocketPeer states). A connecting
## socket is left alone — restarting it every 2 s would never
## let the handshake finish.
static func realtime_needs_reconnect(is_open: bool, ws_state: int) -> bool:
	if is_open or ws_state == 0 or ws_state == 1:
		return false
	return true

## Assert the ONE Realtime socket is connected (Dec 21: it was
## never re-asserted at search start, so a socket dropped while
## idle silently ate every hello/offer). No-op when open or
## already connecting, or when the client has no such surface
## (test fakes).
func _assert_realtime_connected() -> void:
	var sb := _sb()
	if sb == null or not sb.has_method("connect_realtime"):
		return
	var is_open := false
	if sb.has_method("realtime_is_open"):
		is_open = bool(sb.realtime_is_open())
	var ws_state := -1
	if "_ws" in sb:
		var ws = sb.get("_ws")
		if ws != null and ws.has_method("get_ready_state"):
			ws_state = int(ws.get_ready_state())
	if not realtime_needs_reconnect(is_open, ws_state):
		return
	var uid := _p2p_my_id
	if uid == "" and "user_id" in sb:
		uid = String(sb.get("user_id"))
	if uid == "":
		return
	print("[MATCH] Realtime socket down (state=%d) — reconnecting" % ws_state)
	sb.connect_realtime(uid)

## Peer ids of the other players in this P2P match (seat+1, plan §1.5).
func _p2p_opponent_peer_ids() -> Array:
	var ids: Array = []
	for p in _p2p_players:
		var seat := int(p.get("seat", 0))
		if seat != _p2p_my_seat:
			ids.append(seat + 1)
	return ids

## Seat of the player with this Supabase user id, or -1.
static func _seat_of(players: Array, user_id: String) -> int:
	for p in players:
		if String(p.get("id", "")) == user_id:
			return int(p.get("seat", -1))
	return -1


## The Supabase autoload, resolved dynamically (NOT by identifier):
## -s headless tests load this script without autoloads registered,
## so naming `Supabase` directly would fail compilation there (the
## same reason MatchScreen cannot load in -s mode). At runtime Net is
## an autoload, so /root/Supabase always exists; null only in tests.
func _sb() -> Node:
	if _sb_override != null:
		return _sb_override
	if not is_inside_tree():
		return null
	var root := get_tree().root
	if root == null:
		return null
	return root.get_node_or_null("Supabase")

func is_p2p_connected() -> bool:
	return _p2p_all_connected

func is_p2p_searching() -> bool:
	return _p2p_searching or _p2p_invite_searching or _discovery_active

## Seat of the player who last left a 4p match (-1 = unknown / 2p match).
## MatchScreen reads this on opponent_left to work out which team
## forfeited. Set from the server's opponent_left message (4p rooms
## include the leaver's seat); cleared on every new match.
var last_opponent_left_seat := -1

# --- LAN (same-Wi-Fi) hosting + discovery (v6) -------------------------
# No internet server exists yet (hosting needs an Oracle account + a
# card for verification — see docs/online-server.md), so two phones on
# the same Wi-Fi match directly: one phone HOSTS (runs the matchmaking
# server inside the game), the other JOINS by discovery or by IP.
# Same protocol as the internet server (queue/matched/shot/state/
# forfeit/opponent_left), so MatchScreen needs no changes.
# LAN matches are a direct challenge between two people, not random
# matchmaking — so there is no ±2 level gate and no stake band gate.
var _hosting := false
var _host_entry: Dictionary = {} # {name, level, table, stake}
var _host_partner := -1 # peer id of the joined opponent, -1 = none yet
var _beacon: PacketPeerUDP = null
var _beacon_timer := 0.0
var _discovery: PacketPeerUDP = null
var _discovering := false
var _found_hosts: Dictionary = {} # ip -> {name, ip, port}

func _process(delta: float) -> void:
	if _hosting and _beacon != null:
		_beacon_timer += delta
		if _beacon_timer >= LAN_BEACON_INTERVAL:
			_beacon_timer = 0.0
			_send_beacon()
	if _discovering and _discovery != null:
		_poll_discovery()
	# Dec 21: while searching/connecting, keep the Realtime socket
	# asserted (fast 2 s reconnect) and heartbeat the queue row
	# (4 s) so find_match can tell a live searcher from a ghost.
	if _p2p_searching or _p2p_invite_searching or _discovery_active \
			or (_p2p_match_id != "" and not _p2p_all_connected and not _p2p_failed):
		_realtime_assert_accum += delta
		if _realtime_assert_accum >= REALTIME_RECONNECT_INTERVAL_S:
			_realtime_assert_accum = 0.0
			_assert_realtime_connected()
	if _p2p_searching:
		_queue_heartbeat_accum += delta
		if _queue_heartbeat_accum >= QUEUE_HEARTBEAT_INTERVAL_S:
			_queue_heartbeat_accum = 0.0
			_queue_heartbeat_async()
		_p2p_search_elapsed += delta
		if _p2p_search_elapsed >= 5.0 and not _p2p_widened: # Dec30: widen BEFORE 10s bot
			_p2p_widened = true
		# V6 pairing (2026-12-01): bound the search — see
		# P2P_SEARCH_TIMEOUT. _fail_p2p deletes the queue row and
		# emits queue_failed, so Main closes the VS screen and
		# toasts the reason instead of searching forever.
		if search_timed_out(_p2p_search_elapsed):
			_fail_p2p("No opponent found in 2 minutes — try searching again, or play NEARBY on the same Wi-Fi.")
			return
	# ONE unified tick serves the random search, the invite resolution
	# AND the invite discovery (B2/B3): a single 2 s cadence, a single
	# busy flag held for the whole tick, so polls can never overlap and
	# never burst. The tick runs on Net's own _process — it is NOT tied
	# to the WAITING popup node, so closing the popup (or any screen
	# change) can never silently kill the search; only an explicit
	# cancel (cancel_p2p_search), a match (join_match), or a failure
	# (_fail_p2p) stops it.
	if _p2p_searching or _p2p_invite_searching or _discovery_active:
		_p2p_poll_accum += delta
		if _p2p_poll_accum >= P2P_POLL_INTERVAL and not _p2p_poll_busy:
			_p2p_poll_accum = 0.0
			_p2p_tick()
	if _p2p_invite_searching:
		_p2p_invite_elapsed += delta
		if _p2p_invite_elapsed >= P2P_INVITE_TIMEOUT:
			_p2p_invite_searching = false
			_fail_p2p("Not everyone joined in time — ask your friend to send the invite again.")
			return
	# Settle poll (2026-11-28 split-brain): joined a match but the peer
	# has not connected yet — keep polling for a NEWER match with the
	# same players and migrate to it, so two cross-invites converge on
	# one match instead of waiting forever in different channels.
	if _p2p_match_id != "" and not _p2p_all_connected and not _p2p_failed and not _p2p_joining:
		_p2p_settle_accum += delta
		if _p2p_settle_accum >= P2P_POLL_INTERVAL and not _p2p_settle_busy:
			_p2p_settle_accum = 0.0
			_p2p_settle_tick()
	if _mesh != null and not _relay_mode and not _p2p_all_connected and not _p2p_failed:
		_p2p_poll_connections(delta)
	# v7 relay: no mesh exists, so the hello exchange is polled here
	# instead (same 2 s cadence as the offer retry — Broadcast only
	# delivers to clients subscribed at send time, so the hello must
	# be re-sent until the peer answers). The 20 s match watchdog
	# below bounds it: a peer that never hellos fails the match
	# exactly like a mesh that never connects.
	# v8 gate: the join-confirm is re-sent on the same cadence, and
	# ONLY until the gate completes — a join sent before the peer
	# subscribed is lost the same way a hello is, and the peer needs
	# one to complete ITS gate (the v7 loop stopped the moment ONE
	# side connected, stranding a peer that subscribed a moment
	# later). A hello that arrives after my gate completed still
	# gets an immediate join reply (see the "hello" branch), so a
	# late peer always converges within one retry.
	if _p2p_all_connected and not _p2p_failed:
		_p2p_connected_elapsed += delta
	# Jan 1: re-send hello/join until BOTH boards are proven up —
	# not-all-connected, or connected-but-peer-board-unproven within
	# the grace window (see _p2p_connected_elapsed). Mesh mode gets
	# the same join re-send (it was sent exactly once; a join RPC
	# lost in channel setup stranded the peer on VS the same way),
	# gated on transport-ready so rpc_id never targets a dead peer.
	var join_heal := _p2p_match_id != "" and not _p2p_failed \
			and (not _p2p_all_connected \
			or (_p2p_connected_elapsed < P2P_JOIN_GRACE_S \
			and not _p2p_peer_game_seen))
	if _relay_mode and join_heal:
		_relay_hello_accum += delta
		if _relay_hello_accum >= P2P_OFFER_RETRY_INTERVAL:
			_relay_hello_accum = 0.0
			_send_relay_hello()
		if not _relay_helloed.is_empty() or _p2p_all_connected:
			_relay_join_accum += delta
			if _relay_join_accum >= P2P_OFFER_RETRY_INTERVAL:
				_relay_join_accum = 0.0
				_send(_join_message())
		_p2p_check_both_joined()
	elif join_heal and _mesh != null:
		_relay_join_accum += delta
		if _relay_join_accum >= P2P_OFFER_RETRY_INTERVAL:
			_relay_join_accum = 0.0
			for pid in _p2p_opponent_peer_ids():
				if _p2p_transport_ready_for(pid):
					_send(_join_message())
					break
	# Match-level watchdog (2026-11-30): the per-connection timer in
	# _p2p_poll_connections only runs while the mesh exists, and the
	# settle tick can migrate the match to a newer row. This timer
	# bounds the TOTAL time in one match (across migrations) so the
	# VS screen can never stall silently past 20 s — the exact
	# 2026-11-30 failure (coin pile shown, board never opened, no
	# toast) was a mesh that could never connect but never failed.
	if _p2p_match_id != "" and not _p2p_all_connected and not _p2p_failed:
		_p2p_match_watchdog_elapsed += delta
		# Dec 21: mesh silent for 10 s (mixed relay/mesh phones, or
		# ICE that will never pair) — downgrade to relay with a
		# fresh +10 s budget instead of failing at 20 s.
		if _mesh != null and not _relay_mode \
				and _p2p_match_watchdog_elapsed >= RELAY_DOWNGRADE_AFTER_S:
			_downgrade_to_relay("mesh silent 10s")
		if _p2p_match_watchdog_elapsed >= _p2p_watchdog_deadline:
			# v8: the peer never joined — say so plainly, with the
			# refund (a stake is only ever locked at board open, so
			# a match that never opened the board took nothing; see
			# _fail_p2p's defensive refund). Keeps "20 seconds" for
			# the relay watchdog test (deadline 20 there).
			_fail_p2p("Opponent didn't join in %d seconds — stake refunded. (%s)" % [int(round(_p2p_watchdog_deadline)), p2p_ice_summary()])

func is_hosting() -> bool:
	return _hosting

func is_discovering() -> bool:
	return _discovering

## Start hosting a LAN match: this phone becomes the server (ENet,
## port 8910) and beacons on the Wi-Fi so the other phone can find it.
func start_host(player_name: String, level: int, table: int, stake: int) -> void:
	stop_all_net()
	_peer = ENetMultiplayerPeer.new()
	var err := _peer.create_server(DEFAULT_PORT, 2)
	if err != OK:
		_peer = null
		queue_failed.emit("Could not start Wi-Fi hosting on port %d (%s). Another app may be using it." % [DEFAULT_PORT, error_string(err)])
		return
	multiplayer.multiplayer_peer = _peer
	if not multiplayer.peer_connected.is_connected(_on_host_peer_connected):
		multiplayer.peer_connected.connect(_on_host_peer_connected)
	if not multiplayer.peer_disconnected.is_connected(_on_host_peer_disconnected):
		multiplayer.peer_disconnected.connect(_on_host_peer_disconnected)
	_hosting = true
	_host_partner = -1
	_host_entry = {"name": player_name, "level": level, "table": table, "stake": maxi(0, stake),
		"board": Save.equipped_board, "puck": Save.equipped_puck,
		"striker": Save.equipped_striker,
		"avatar_id": Save.shared_avatar_id()}
	_beacon = PacketPeerUDP.new()
	_beacon.set_broadcast_enabled(true)
	_beacon.set_dest_address("255.255.255.255", LAN_BEACON_PORT)
	_beacon_timer = 0.0
	print("[Net] Hosting LAN match on port %d as %s (Lv %d, stake %d)" % [DEFAULT_PORT, player_name, level, stake])

func stop_host() -> void:
	if not _hosting:
		return
	_beacon = null
	_hosting = false
	_host_partner = -1
	_host_entry = {}
	if _peer:
		_peer.close()
		_peer = null
	multiplayer.multiplayer_peer = null

## Listen for LAN host beacons on the Wi-Fi. Found hosts arrive via
## lan_host_found (once per host; re-beacons refresh the entry).
func start_discovery() -> void:
	stop_discovery()
	_discovery = PacketPeerUDP.new()
	var err := _discovery.bind(LAN_BEACON_PORT)
	if err != OK:
		_discovery = null
		lan_discovery_failed.emit("Could not listen for nearby players (%s)." % error_string(err))
		return
	_discovering = true
	_found_hosts.clear()
	print("[Net] Listening for LAN hosts on port %d…" % LAN_BEACON_PORT)

func stop_discovery() -> void:
	if _discovery != null:
		_discovery.close()
		_discovery = null
	_discovering = false

func _send_beacon() -> void:
	if _beacon == null:
		return
	# put_packet returns an error code; UDP send can be blocked in
	# sandboxes — the beacon is best-effort, never fatal.
	_beacon.put_packet(lan_beacon_payload(String(_host_entry.get("name", "Player"))).to_utf8_buffer())

func _poll_discovery() -> void:
	while _discovery.get_available_packet_count() > 0:
		var pkt := _discovery.get_packet()
		var ip := _discovery.get_packet_ip()
		var host := lan_parse_beacon(pkt, ip)
		if host.is_empty():
			continue
		if _is_own_ip(ip):
			continue
		var known: Dictionary = _found_hosts.get(ip, {})
		_found_hosts[ip] = host
		if String(known.get("name", "")) != String(host["name"]):
			lan_host_found.emit(host)

func _is_own_ip(ip: String) -> bool:
	return ip in IP.get_local_addresses()

## Private LAN addresses of this device (for the host screen + manual
## IP entry). Loopback and public addresses are never listed.
static func lan_local_ips() -> Array:
	var out: Array = []
	for a in IP.get_local_addresses():
		if a == "127.0.0.1" or "::" in a:
			continue
		var parts := String(a).split(".")
		if parts.size() != 4:
			continue
		var o1 := int(parts[0])
		var o2 := int(parts[1])
		if String(a).begins_with("192.168.") or String(a).begins_with("10."):
			out.append(a)
		elif o1 == 172 and o2 >= 16 and o2 <= 31:
			out.append(a)
	return out

## Beacon payload (pure, unit-tested): the host advertises its name.
static func lan_beacon_payload(host_name: String) -> String:
	return JSON.stringify({"type": "carrom-host", "name": host_name, "port": DEFAULT_PORT})

## Parse one discovery packet. Returns {} for anything that is not a
## well-formed carrom-host beacon (wrong type, bad JSON, no name/ip).
static func lan_parse_beacon(pkt: PackedByteArray, sender_ip: String) -> Dictionary:
	if sender_ip == "":
		return {}
	var data: Dictionary = JSON.parse_string(pkt.get_string_from_utf8())
	if data.is_empty() or String(data.get("type", "")) != "carrom-host":
		return {}
	var host_name := String(data.get("name", "")).strip_edges()
	if host_name == "":
		return {}
	return {"name": host_name, "ip": sender_ip, "port": int(data.get("port", DEFAULT_PORT))}

func _on_host_peer_connected(id: int) -> void:
	print("[Net] LAN peer connected: %d (match starts on their queue message)" % id)

func _on_host_peer_disconnected(id: int) -> void:
	print("[Net] LAN peer disconnected: %d" % id)
	if id == _host_partner:
		_host_partner = -1
		opponent_left.emit()

## Host-side relay: this phone IS the server. Only the matched partner's
## shot/state/forfeit messages reach the local game; a queue message
## from anyone starts a match (LAN is a direct challenge — no level or
## band gate). Split into two pure-ish handlers so tests can drive them
## without real sockets.
func _relay_as_host(data: Dictionary) -> void:
	var sender := multiplayer.get_remote_sender_id()
	var mtype := String(data.get("type", ""))
	if _host_partner > 0:
		if sender == _host_partner:
			_handle_host_message(sender, data)
		return
	if mtype == "queue":
		_handle_host_queue(sender, data)

func _handle_host_queue(sender: int, data: Dictionary) -> void:
	if _host_partner > 0:
		return # already matched — one opponent per host
	var opp := {"name": String(data.get("name", "Player")), "level": int(data.get("level", 1)),
		"stake": maxi(0, int(data.get("stake", 0))),
		"board": String(data.get("board", "")), "puck": String(data.get("puck", "")),
		"striker": String(data.get("striker", "")),
		"avatar_id": String(data.get("avatar_id", ""))}
	_host_partner = sender
	_beacon = null # stop advertising: this host is busy now
	var you_break := randi() % 2 == 0
	var to_joiner := {"type": "matched", "opponent": String(_host_entry.get("name", "Player")),
		"opp_level": int(_host_entry.get("level", 1)), "you_break": not you_break,
		"opp_stake": int(_host_entry.get("stake", 0)),
		"opp_board": String(_host_entry.get("board", "")), "opp_puck": String(_host_entry.get("puck", "")),
		"opp_striker": String(_host_entry.get("striker", "")),
		"opp_avatar_id": String(_host_entry.get("avatar_id", ""))}
	rpc_id(sender, "_relay", JSON.stringify(to_joiner))
	var to_host := {"type": "matched", "opponent": String(opp["name"]),
		"opp_level": int(opp["level"]), "you_break": you_break,
		"opp_stake": int(opp["stake"]),
		"opp_board": String(opp.get("board", "")), "opp_puck": String(opp.get("puck", "")),
		"opp_striker": String(opp.get("striker", "")),
		"opp_avatar_id": String(opp.get("avatar_id", ""))}
	matched.emit(to_host)
	print("[Net] LAN match: %s vs %s — %s breaks" % [_host_entry.get("name"), opp["name"],
		_host_entry.get("name") if you_break else opp["name"]])

func _handle_host_message(sender: int, data: Dictionary) -> void:
	if sender != _host_partner:
		return
	match String(data.get("type", "")):
		"shot":
			shot_received.emit(data)
		"state":
			state_received.emit(data)
		"aim":
			aim_received.emit(data)
		"chat":
			# v10-social: display-only, same as the P2P path below.
			if QuickChat.is_allowed_chat(String(data.get("text", ""))):
				chat_received.emit(data)
		"lobby_ready":
			lobby_ready_received.emit(data)
		"lobby_leave":
			_host_partner = -1
			opponent_left.emit()
		"forfeit":
			_host_partner = -1
			opponent_left.emit()

func is_connected_to_server() -> bool:
	return _connected

func connect_to_server(host: String, port: int) -> void:
	if _peer:
		disconnect_client()
	_peer = ENetMultiplayerPeer.new()
	var err := _peer.create_client(host, port)
	if err != OK:
		queue_failed.emit("Could not start network client (%s)" % error_string(err))
		return
	multiplayer.multiplayer_peer = _peer
	if not multiplayer.connected_to_server.is_connected(_on_connected):
		multiplayer.connected_to_server.connect(_on_connected)
	if not multiplayer.connection_failed.is_connected(_on_connection_failed):
		multiplayer.connection_failed.connect(_on_connection_failed)
	if not multiplayer.server_disconnected.is_connected(_on_server_disconnected):
		multiplayer.server_disconnected.connect(_on_server_disconnected)

func _on_connected() -> void:
	_connected = true
	print("[Net] Connected to server.")
	connected_to_server.emit()

func _on_connection_failed() -> void:
	queue_failed.emit("Could not reach the matchmaking server. Check your connection and the server address in Settings.")

func _on_server_disconnected() -> void:
	_connected = false
	opponent_left.emit()
	# L4: also tell Main — during a search nobody handles
	# opponent_left (no match exists yet), so without this the
	# FINDING OPPONENT popup would spin forever.
	connection_lost.emit()

# ------------------------------------------------------------ v11 P2P (plan §1)
# Random matchmaking + invites over Supabase (queue/matches rows +
# find_match / create_match_from_invites RPCs), signalling over the
# Realtime Broadcast channel on the ONE existing socket, gameplay
# over a WebRTCMultiplayerPeer mesh. The sandbox cannot prove the
# data channel (UDP blocked) — this is implemented + unit-tested
# headless; live proof is T1/T2 on two real phones (docs/p2p-online.md).
#
# Flow: start_p2p_search / start_p2p_invite / start_match_discovery ->
# _p2p_tick every 2 s (ONE tick, ONE busy flag — no overlapping RPCs)
# -> join_match(match_id) validates the row, stores it in MatchState,
# then _begin_p2p_match(match_id, players) -> mesh + offers -> all peers
# CONNECTED -> matched.emit(payload) -> Main opens the lobby as usual.
# Any failure before the match starts -> queue_failed (Main closes the
# search popup); a disconnect mid-match -> opponent_left (MatchScreen).
# A 404 / 5xx / network error from find_match or
# create_match_from_invites is TRANSIENT: the tick logs it and retries
# 2 s later, never stops polling (2026-11-28: the one call that should
# have matched died on a PostgREST 42883; the retry would have matched).
#
# API note (Phase 0 spike — the ONLY correct 4.3 flow):
# WebRTCPeerConnection has only 3 signals (session_description_created,
# ice_candidate_created, data_channel_received); there is NO
# create_answer() — the answer is auto-created inside
# set_remote_description("offer", ...); poll get_connection_state()
# in _process. WebRTCDataChannel has no data_received signal — the
# mesh peer drives polling internally once it is the multiplayer peer.

## The MatchState autoload, resolved dynamically (NOT by identifier):
## -s headless tests load this script without autoloads registered,
## so naming `MatchState` directly would fail compilation there (the
## same reason as _sb() above). At runtime Net is an autoload, so
## /root/MatchState always exists; null only in tests.
func _match_state() -> Node:
	if not is_inside_tree():
		return null
	var root := get_tree().root
	if root == null:
		return null
	return root.get_node_or_null("MatchState")

## Random P2P search: queue + find_match polling. Requires a signed-in
## Supabase session (the queue row id IS the Auth user id). Main calls
## this from _start_matchmaking when transport == P2P and WebRTC loaded.
## `widen` is the initial level window (±4 when true, ±2 otherwise —
## the window still widens to ±4 on its own after 30 s; smaller
## stakes only — at high stake there is no level window among
## big-level paid-disc players, Dec 18 corrected rule); `strict`
## is the SAME-2-PLAYER search (same level only
## — p_strict, default false).
## The first find_match call goes out on the next frame (an immediate
## tick), then every 2 s until matched or cancelled — the tick lives on
## Net's _process, NOT on the WAITING popup, so closing the popup can
## never kill the search; only cancel_p2p_search / join_match / a
## failure stops it.
func start_p2p_search(player_name: String, level: int, table: int, stake: int = 0, mode: String = "2p", widen: bool = false, strict: bool = false, elapsed_start: float = 0.0) -> void:
	if _hosting:
		return
	# v7 relay fix: NO WebRTC gate here any more. The old fail-fast
	# ("the WebRTC plugin did not load") killed the search on the
	# real phone, where the extension is packaged but never loads at
	# Android runtime — the green button did nothing. The search is
	# transport-agnostic (queue + find_match need no plugin); the
	# transport is chosen in _begin_p2p_match, which plays the match
	# over the Broadcast relay when the plugin is missing, so the
	# button always leads to a game. A search can still fail later
	# (no sign-in, no opponent in 120 s, match channel rejected,
	# relay hello never answered in 20 s) — those fail with their
	# own real reasons, never with a plugin toast.
	var sb := _sb()
	if sb == null or not sb.configured or sb.user_id == "":
		queue_failed.emit("Sign in to play online — random matches need your account.")
		return
	# A fresh search starts a fresh epoch (see the cancel-guard
	# comment): any join/tick captured under the cancelled search
	# aborts, and this search can match normally.
	_p2p_epoch += 1
	_p2p_my_id = sb.user_id
	# Dec 21: re-assert Realtime at search start (a socket dropped
	# while idle ate every hello/offer) and preserve the caller's
	# elapsed on a recovery requeue, so the 10 s bot rule and the
	# widen window keep counting from the ORIGINAL search start.
	_assert_realtime_connected()
	_realtime_assert_accum = 0.0
	_queue_heartbeat_accum = QUEUE_HEARTBEAT_INTERVAL_S
	_p2p_search = {"name": player_name, "level": level, "table": table, "stake": stake, "mode": mode, "strict": strict}
	_p2p_search_elapsed = maxf(0.0, elapsed_start)
	# V6 pairing: a fresh search starts from a clean failure state —
	# a previous search that timed out / failed left _p2p_failed set
	# (only _begin_p2p_match and stop_all_net cleared it), and the
	# last find_match error must be announceable again on the new
	# search.
	_p2p_failed = false
	_p2p_last_find_error = ""
	_p2p_widened = widen or _p2p_search_elapsed >= 5.0
	_p2p_poll_accum = P2P_POLL_INTERVAL
	# DO NOT reset _p2p_poll_busy here (round 4): a tick may be in
	# flight awaiting HTTP when this runs. Clearing the flag lets the
	# next _process frame start a SECOND concurrent _p2p_tick, and
	# two concurrent ticks both reach the invite RPC and call
	# create_match_from_invites for the same group in the same second
	# (incident 2026-11-28 05:18:47 — two duplicate matches). The
	# in-flight tick clears busy itself when it finishes; the accum
	# (already >= interval) fires the next tick on the first frame
	# after that, so nothing is lost.
	_p2p_search_starting = true
	# v8 dedupe (2026-12-01 duplicate-match incident, rows 53f344a1
	# + 64f3aa75 30 s apart): two guards, in order.
	# (A) A previous match may still be held locally: the
	# result-screen HOME / REMATCH paths never tear Net down, so
	# _p2p_match_id survives a finished match, and its row still
	# sits at 'waiting' on the server (nothing ever expires it).
	# Queueing again would let find_match pair the same two players
	# a second time. Expire it first, then clear the local state —
	# a search only ever starts from a menu, never from a live
	# board, so nothing live is torn down here. The expiry is
	# fire-and-forget; the dead set (not the PATCH landing) is what
	# keeps the row out of the poll below.
	if _p2p_match_id != "":
		print("[MATCH] search starting with a previous match %s still held — expiring it first (its result already settled)" % _p2p_match_id)
		expire_current_match_row()
		_clear_p2p()
		# R3: a match definitively ended — same fresh-budget reset
		# as _fail_p2p / cancel / stop_all_net (see _clear_p2p: it
		# must NOT reset these, or a settle migration would get a
		# fresh budget too — but this is a new search, not a
		# migration).
		_p2p_migrating = false
		_p2p_match_watchdog_elapsed = 0.0
	# (B) A live match row containing me may ALREADY exist — the
	# peer's find_match formed it while I was between searches, or
	# a previous session died without expiring it. Join it instead
	# of queueing: queueing again is exactly how the duplicate row
	# was created. Same-mode only, never a dead row (see
	# _random_row_joinable). One extra GET per search start.
	var prows: Array = await sb.poll_matches_for_me(_p2p_my_id)
	if not _p2p_search_starting:
		return # cancelled while polling
	var MatchStateScriptD: GDScript = load("res://scripts/match_state.gd")
	var existing: Dictionary = MatchStateScriptD.pick_match_row(prows, _p2p_my_id, "", mode)
	if _random_row_joinable(existing, mode):
		print("[MATCH] search starting but a live match %s already exists — joining it instead of queueing (dedupe)" % String(existing.get("id", "")))
		_p2p_search_starting = false
		await join_match(String(existing.get("id", "")), existing, _p2p_epoch)
		return
	print("[MATCH] search starting player=%s mode=%s table=%s stake=%s widen=%s strict=%s — waiting for the queue insert before the first tick" % [
		_p2p_my_id, mode, str(table), str(stake), str(widen), str(strict)])
	# The first find_match tick fires ONLY once the queue insert is
	# CONFIRMED landed (2026-11-28: the tick fired on the next frame,
	# before the async insert landed, and find_match answered "You are
	# not in the queue." — a wasted tick on every search). A failed
	# insert fails fast inside _queue_insert_async, as before.
	var ok := await _queue_insert_async(player_name, level, table, stake, mode)
	if not _p2p_search_starting:
		return # cancelled while the insert was in flight
	_p2p_search_starting = false
	if not ok:
		return # _queue_insert_async already surfaced the failure
	_p2p_searching = true
	_p2p_poll_accum = P2P_POLL_INTERVAL # first find_match on the next frame
	print("[MATCH] search started player=%s mode=%s table=%s stake=%s widen=%s strict=%s (queue confirmed)" % [
		_p2p_my_id, mode, str(table), str(stake), str(widen), str(strict)])
	# Scale hardening (2026-11-28): opportunistic cleanup — a search
	# starting is a good moment to sweep stale queue/match/invite rows.
	# Fire-and-forget (never awaited): the search must never wait on it.
	_maybe_cleanup_stale_matchmaking()

## True when a cleanup call is due: never called before, or the last
## call was at least min_interval seconds ago. Pure — unit-tested.
static func cleanup_due(last_call_unix: int, now_unix: int, min_interval: int = CLEANUP_MIN_INTERVAL_SECONDS) -> bool:
	if last_call_unix <= 0:
		return true
	return now_unix - last_call_unix >= min_interval

## Opportunistic stale-matchmaking cleanup (scale hardening,
## 2026-11-28): call cleanup_stale_matchmaking() when a search starts,
## throttled to at most once per 5 min per phone. BEST-EFFORT — it must
## NEVER block or fail a search: it runs fire-and-forget (the caller
## never awaits it), a not-yet-deployed RPC (404 / "function does not
## exist") is a silent no-op, and any other error is logged once and
## dropped. The throttle timestamp is set BEFORE the call so a slow or
## hanging RPC cannot cause a second call in the same window.
func _maybe_cleanup_stale_matchmaking() -> void:
	var sb := _sb()
	if sb == null or not sb.configured:
		return
	var now := int(Time.get_unix_time_from_system())
	if not cleanup_due(_cleanup_last_call_unix, now):
		return
	_cleanup_last_call_unix = now
	var res: Dictionary = await sb.call_cleanup_stale_matchmaking()
	if SupabaseClient.is_cleanup_rpc_missing(res):
		# The SQL worker has not deployed the function yet — silent.
		return
	if not bool(res.get("ok", false)):
		print("[MATCH] cleanup_stale_matchmaking failed (%s) — continuing the search anyway" % String(res.get("error", "unknown error")))

## The matchmaking_queue row for PostgREST. user_id rides alongside id
## (both = the Auth uid): the live queue UPDATE policy was keyed on
## user_id while rows carry id, so an upsert of an existing row 403'd
## (2026-11-28). Sending both satisfies either policy convention.
## Pure — unit-tested.
static func queue_row(my_id: String, player_name: String, level: int, table: int, stake: int, mode: String) -> Dictionary:
	return {"id": my_id, "user_id": my_id, "display_name": player_name,
		"level": level, "table": table, "stake": maxi(0, stake), "mode": mode}

## Dec 21: queue row + ghost-heartbeat columns (v8 SQL). Sent
## first; if the columns are not deployed yet PostgREST rejects
## the whole insert and the caller retries the plain row, so the
## search works before AND after the migration. Pure apart from
## the clock/webrtc probe.
static func queue_row_heartbeat(row: Dictionary, webrtc: bool, now_iso: String = "") -> Dictionary:
	var out := row.duplicate()
	out["last_seen_at"] = now_iso if now_iso != "" else Time.get_datetime_string_from_system(true, true).replace(" ", "T") + "+00:00"
	out["webrtc"] = webrtc
	return out

## Insert a queue row, enriched first, plain on any failure
## (missing v8 columns pre-migration). Returns the plain result.
func _queue_insert_with_fallback(sb: Node, row: Dictionary) -> Dictionary:
	var res: Dictionary = await sb.queue_insert(queue_row_heartbeat(row, webrtc_available()))
	if bool(res.get("ok", false)):
		return res
	print("[MATCH] queue insert with heartbeat columns failed (%s) — retrying plain row" % String(res.get("error", "")))
	return await sb.queue_insert(row)

## Dec 21 queue heartbeat: PATCH last_seen_at (+webrtc) every 4 s
## while searching. Best-effort and silent on any error — the
## columns may not exist yet, and a failed heartbeat must never
## disturb the search. Uses the client's generic REST helper
## when present (supabase.gd is not edited for this).
func _queue_heartbeat_async() -> void:
	if _queue_heartbeat_busy or not _p2p_searching or _p2p_my_id == "":
		return
	var sb := _sb()
	if sb == null or not sb.has_method("_http"):
		return
	_queue_heartbeat_busy = true
	var body := {"last_seen_at": Time.get_datetime_string_from_system(true, true).replace(" ", "T") + "+00:00",
		"webrtc": webrtc_available()}
	await sb._http(HTTPClient.METHOD_PATCH,
		"/rest/v1/matchmaking_queue?id=eq.%s" % _p2p_my_id.uri_encode(), body, true)
	_queue_heartbeat_busy = false

## Insert my queue row. Returns true once the row is confirmed on the
## server, false when the insert failed (the failure is already
## surfaced) or the search was cancelled while it was in flight.
func _queue_insert_async(player_name: String, level: int, table: int, stake: int, mode: String) -> bool:
	var row := queue_row(_p2p_my_id, player_name, level, table, stake, mode)
	var sb2 := _sb()
	if sb2 == null:
		# V6 pairing: no Supabase client at all — fail LOUD, never
		# silent. The old bare `return false` left _p2p_search_starting
		# set and the VS screen on "Searching" forever with no toast.
		_p2p_searching = false
		_p2p_search_starting = false
		queue_failed.emit("Could not join the matchmaking queue (no connection to the game services). Try again.")
		return false
	var res = await _queue_insert_with_fallback(sb2, row)
	if not _p2p_search_starting:
		# Cancelled while the insert was in flight: the row may
		# already have landed — delete it (best-effort, no-op if it
		# never landed) so it can never be matched as a ghost while
		# this phone is not searching.
		sb2.queue_delete(_p2p_my_id)
		return false # cancelled while the insert was in flight
	if not bool(res.get("ok", false)):
		# A failed insert is SHOWN, not searched past: without a queue
		# row find_match can never pair us, so polling on would only
		# pretend to search. (The live cause was the missing id-based
		# UPDATE policy + the missing user_id in this body — both now
		# fixed; a failure today is real, not a stale-row artefact.)
		# Never surface the bare "connection failed" default as if it
		# were the cause (2026-11-28: the user saw exactly that while
		# the real fault was a String(int) throw inside queue_insert
		# that aborted the POST — the default hid it). queue_insert /
		# _http always return a real "error" string; an empty one means
		# the response carried no detail, and the message says so.
		_p2p_searching = false
		_p2p_search_starting = false
		var why := String(res.get("error", ""))
		if why == "":
			why = "no error detail returned by the queue request (unexpected empty response)"
		print("[MATCH] queue insert failed — stopping search: %s" % why)
		queue_failed.emit("Could not join the matchmaking queue (%s). If it keeps failing, sign out and back in, then try again." % why)
		return false
	print("[MATCH] queue insert confirmed player=%s mode=%s stake=%s" % [_p2p_my_id, mode, str(stake)])
	return true

## Pure self-heal check (2026-11-28): find_match answered "You are not
## in the queue." — my row is gone (cancelled elsewhere / expired), so
## the tick re-inserts it and keeps going instead of polling forever
## against a row that does not exist. Pure — unit-tested.
static func is_not_in_queue_error(data: Dictionary) -> bool:
	return String(data.get("error", "")) == NOT_IN_QUEUE_ERROR

## Pure helper for the random-search timeout (V6 pairing, 2026-12-01).
## Pure — unit-tested.
static func search_timed_out(elapsed: float, timeout: float = P2P_SEARCH_TIMEOUT) -> bool:
	return elapsed >= timeout

## Pure helper (V6 pairing, 2026-12-01): the find_match error worth
## surfacing, if any. find_match answers {matched:false} with NO error
## while no opponent is queued yet (normal — keep polling silently),
## and with error "You are not in the queue." when my row is gone
## (the self-heal branch handles that). Any OTHER error is a real
## reason pairing cannot happen — e.g. "A player staked more coins
## than they own." (the RPC deletes the bad row, so the next tick says
## "not in queue", the self-heal re-inserts, and the cycle repeats
## forever with no toast — the Dec 1 stall). Returns "" when there is
## nothing to surface. Pure — unit-tested.
static func find_match_error(data: Dictionary) -> String:
	if bool(data.get("matched", false)):
		return ""
	var raw = data.get("error", "")
	if raw == null:
		return ""
	var err := String(raw)
	if err == "" or err == NOT_IN_QUEUE_ERROR:
		return ""
	return err

## ONE shared entry into a formed Supabase match (B1): fetch the row
## (unless the caller already has it from a poll), verify I am in it
## and its status is joinable (waiting/ready/playing — NEVER 'started',
## nothing ever sets it), store it in MatchState, then start the P2P
## mesh. Returns true once the mesh start began. Returns false when
## the row is missing / not mine / not joinable yet — the caller keeps
## polling; the next tick retries. A failed join NEVER stops the search.
## `expected_epoch` (tick/settle callers): the epoch the caller
## captured when ITS poll started. A join whose fetch returns after a
## cancel — or after a newer search bumped the epoch — aborts instead
## of opening the board for a match the player already escaped from.
## Callers without an epoch pass -1 (the current epoch at entry).
func join_match(match_id: String, known_row: Dictionary = {}, expected_epoch: int = -1) -> bool:
	if match_id == "":
		return false
	# No sticky cancelled check here on purpose: an explicit new join
	# (e.g. an invite match formed after a random search was cancelled)
	# uses the current epoch and proceeds. Only continuations that
	# captured an OLD epoch abort (see the two checks below).
	var epoch_want := expected_epoch if expected_epoch >= 0 else _p2p_epoch
	if _p2p_joining:
		print("[MATCH] join_match %s skipped: a join is already in progress" % match_id)
		return false
	if _p2p_match_id == match_id:
		print("[MATCH] join_match %s skipped: already joining/joined" % match_id)
		return true
	_p2p_joining = true
	var sb := _sb()
	var row := known_row
	if row.is_empty():
		if sb == null:
			print("[MATCH] join_match %s failed: no Supabase client" % match_id)
			_p2p_joining = false
			# R3: a dead migration must not leak its flag into a later
			# fresh match (which would wrongly keep a stale budget).
			_p2p_migrating = false
			return false
		row = await sb.get_match_by_id(match_id)
		# Superseded (cancel, or a newer search) while the fetch was
		# in flight: the board must NOT open for this match.
		if _p2p_epoch != epoch_want:
			print("[MATCH] join_match %s aborted: superseded while fetching the row" % match_id)
			_p2p_joining = false
			_p2p_migrating = false
			return false
	# Validate with the pure static (same check the autoload runs).
	# load() here is the -s-safe way to reach it: no autoload
	# identifier, no class_name on the MatchState script.
	var MatchStateScript: GDScript = load("res://scripts/match_state.gd")
	var v: Dictionary = MatchStateScript.validate_match_row(row, _p2p_my_id)
	if not bool(v.get("ok", false)):
		# NEVER silent: a validation failure means the server handed
		# us a match we cannot join — log the whole row (it says why)
		# and toast it once per match+reason, so the player is not
		# left staring at WAITING forever. The search keeps polling:
		# this is a notice, not a failure (queue_failed would close
		# the popup and kill the search).
		var reason := String(v.get("reason", ""))
		print("[MATCH] VALIDATE_FAIL match=%s reason=%s row=%s" % [match_id, reason, JSON.stringify(row)])
		if match_id != _p2p_last_validate_fail_id or reason != _p2p_last_validate_fail_reason:
			_p2p_last_validate_fail_id = match_id
			_p2p_last_validate_fail_reason = reason
			match_notice.emit("Couldn't join that match (%s). Still searching…" % reason)
		_p2p_joining = false
		# R3: a dead migration must not leak its flag (see above).
		_p2p_migrating = false
		return false
	# Last check before the row is stored / the mesh starts: a cancel
	# that landed after the fetch (or after a newer search bumped the
	# epoch) must still win — and it must win BEFORE MatchState is
	# polluted with a stale match. No await runs between here and
	# _begin_p2p_match, so this is the final gate.
	if _p2p_epoch != epoch_want:
		print("[MATCH] join_match %s aborted: superseded before the mesh started" % match_id)
		_p2p_joining = false
		_p2p_migrating = false
		return false
	var players: Array = []
	var ms := _match_state()
	if ms != null:
		ms.set_from_row(row, _p2p_my_id)
		players = ms.players
	else:
		players = row.get("players", [])
	print("[MATCH] VALIDATE_OK match=%s seat=%d players=%d" % [match_id, int(v.get("my_seat", -1)), players.size()])
	_p2p_joining = false
	_begin_p2p_match(match_id, players)
	return _p2p_match_id == match_id

## Invite match discovery (B3): poll matches for a match I am in,
## preferring the invite group. Started right after SENDING an invite
## (Main), so the sender discovers the match the acceptor formed even
## before the group poll / RPC round-trip. Discovery alone never calls
## find_match or create_match_from_invites — it only polls matches.
## Stops on join (join_match) or cancel (cancel_p2p_search).
func start_match_discovery(group_id: String, mode: String = "2p") -> void:
	if _p2p_my_id == "":
		var sb := _sb()
		if sb == null or sb.user_id == "":
			return
		_p2p_my_id = sb.user_id
	_assert_realtime_connected()
	# Fresh search, fresh epoch (see start_p2p_search).
	_p2p_epoch += 1
	_discovery_group_id = group_id
	_discovery_mode = mode
	_discovery_active = true
	_p2p_poll_accum = P2P_POLL_INTERVAL # tick on the next frame, not in 2 s
	print("[MATCH] discovery started player=%s group=%s mode=%s" % [_p2p_my_id, group_id, mode])

func stop_match_discovery() -> void:
	if _discovery_active:
		print("[MATCH] discovery stopped group=%s" % _discovery_group_id)
	_discovery_active = false
	_discovery_group_id = ""
	_discovery_mode = ""

## One tick of ALL P2P matchmaking polling (B2/B3): the random search,
## the invite resolution, and the invite discovery share this single
## 2 s tick and this single busy flag. The flag is set at the top and
## cleared at the ONE exit at the bottom (every early return clears it
## first) — a slow or failed call can never start a second find_match
## behind it, and a failure can never leave the flag stuck (a stuck
## flag would silently stop all polling). matched:false, a 404, a 5xx
## and a network error are all "retry next tick", never fatal.
func _p2p_tick() -> void:
	if _p2p_poll_busy:
		return
	if not _p2p_searching and not _p2p_invite_searching and not _discovery_active:
		return
	_p2p_poll_busy = true
	# The epoch this tick runs under: a join it triggers carries this
	# epoch, so a cancel (or a newer search) mid-tick aborts the join
	# inside join_match instead of opening a stale board.
	var tick_epoch := _p2p_epoch
	var sb3 := _sb()
	if sb3 == null:
		_p2p_poll_busy = false
		return
	# 1. Random search: find_match, then (as the other side of a
	# pairing) poll for a matches row containing me.
	if _p2p_searching:
		var res = await sb3.call_find_match(String(_p2p_search.get("mode", "2p")), _p2p_widened, bool(_p2p_search.get("strict", false)))
		if not _p2p_searching:
			_p2p_poll_busy = false
			return # cancelled while the call was in flight
		if bool(res.get("ok", false)):
			var data: Dictionary = res.get("data", {})
			if bool(data.get("matched", false)):
				print("[MATCH] find_match matched! match_id=%s" % String(data.get("match_id", "")))
				await join_match(String(data.get("match_id", "")), {}, tick_epoch)
				_p2p_poll_busy = false
				return
			elif is_not_in_queue_error(data):
				# NOT-IN-QUEUE (2026-11-28 match-start fix): my queue
				# row is gone — the other side's find_match may
				# already have paired us (the winner's call deletes
				# BOTH queue rows). Poll for a match containing me
				# FIRST and join it; only re-insert the queue row
				# when no such match exists. Re-inserting blindly
				# leaves me queued while already matched, and a
				# third player can then pair me away from the formed
				# match. The shared poll below still runs when the
				# row is re-inserted (it finds nothing new that
				# tick) — the extra GET only happens on this branch.
				var prow: Array = await sb3.poll_matches_for_me(_p2p_my_id)
				if not _p2p_searching:
					_p2p_poll_busy = false
					return # cancelled while polling
				var MatchStateScript0: GDScript = load("res://scripts/match_state.gd")
				var prowl: Dictionary = MatchStateScript0.pick_match_row(prow, _p2p_my_id, "", String(_p2p_search.get("mode", "2p")))
				if _random_row_joinable(prowl, String(_p2p_search.get("mode", "2p"))):
					print("[MATCH] not-in-queue but a match already exists %s — joining it, no re-queue" % String(prowl.get("id", "")))
					await join_match(String(prowl.get("id", "")), prowl, tick_epoch)
					_p2p_poll_busy = false
					return
				# Self-heal (2026-11-28): my queue row is gone and no
				# match exists — put it back and keep polling. No
				# fail-fast: the re-insert either lands (the next
				# tick pairs us) or the next tick says "not in the
				# queue" again and we retry.
				print("[MATCH] find_match says not in queue — re-inserting row (self-heal)")
				var s := _p2p_search
				var healed = await _queue_insert_with_fallback(sb3, queue_row(_p2p_my_id, String(s.get("name", "Player")), int(s.get("level", 1)), int(s.get("table", 0)), int(s.get("stake", 0)), String(s.get("mode", "2p"))))
				print("[MATCH] self-heal re-insert ok=%s" % str(bool(healed.get("ok", false))))
			else:
				# V6 pairing: a matched:false answer WITH an error is
				# not "no opponent yet" — it is the reason pairing
				# cannot happen (e.g. the stake check deleted a row).
				# Toast it once per distinct error (match_notice —
				# the search keeps polling: the bad row may be the
				# opponent's, and the search timeout bounds the wait
				# when it is mine). Without this the search spins on
				# the VS screen forever with no reason shown.
				var ferr := find_match_error(data)
				if ferr != "":
					print("[MATCH] find_match error (still searching): %s" % ferr)
					if ferr != _p2p_last_find_error:
						_p2p_last_find_error = ferr
						match_notice.emit(ferr)
		else:
			# 404 / 5xx / network error: TRANSIENT — log it and keep
			# polling. The next tick retries (2026-11-28: the one
			# call that should have matched died on a PostgREST
			# 42883; the retry seconds later would have matched).
			print("[MATCH] find_match failed (transient, retrying next tick): ok=%s status=%s error=%s" % [
				str(res.get("ok", false)), str(res.get("status", 0)), String(res.get("error", ""))])
		var rows: Array = await sb3.poll_matches_for_me(_p2p_my_id)
		if not _p2p_searching:
			_p2p_poll_busy = false
			return
		var MatchStateScript: GDScript = load("res://scripts/match_state.gd")
		var row: Dictionary = MatchStateScript.pick_match_row(rows, _p2p_my_id, "", String(_p2p_search.get("mode", "2p")))
		if _random_row_joinable(row, String(_p2p_search.get("mode", "2p"))):
			await join_match(String(row.get("id", "")), row, tick_epoch)
			_p2p_poll_busy = false
			return
	# 2. Invite resolution: create_match_from_invites (idempotent —
	# whoever gets the row first wins), then the matches polls.
	if _p2p_invite_searching:
		var gid := String(_p2p_invite.get("group_id", ""))
		var gmode := String(_p2p_invite.get("mode", "2p"))
		var MatchStateScript2: GDScript = load("res://scripts/match_state.gd")
		# Pre-RPC check (2026-11-28 split-brain): a match for this
		# player pair may ALREADY exist — the other side's accept
		# formed it (two cross-invites = two groups for the same two
		# players). Join the newest such match instead of calling the
		# RPC and forming a SECOND match in a different channel.
		var pre_grows: Array = await sb3.poll_matches_by_group(gid)
		if not _p2p_invite_searching:
			_p2p_poll_busy = false
			return
		var pre_row: Dictionary = MatchStateScript2.pick_match_row(pre_grows, _p2p_my_id, gid, gmode)
		if pre_row.is_empty():
			var pre_mrows: Array = await sb3.poll_matches_for_me(_p2p_my_id)
			if not _p2p_invite_searching:
				_p2p_poll_busy = false
				return
			pre_row = MatchStateScript2.pick_match_row(pre_mrows, _p2p_my_id, gid, gmode)
		if not pre_row.is_empty():
			print("[MATCH] invite pre-RPC poll found match %s — joining it, no RPC call" % String(pre_row.get("id", "")))
			await join_match(String(pre_row.get("id", "")), pre_row, tick_epoch)
			_p2p_poll_busy = false
			return
		# Single-flight (round 4): if an RPC for this group is already
		# in flight — from a second concurrent tick, or from a
		# re-entered search — this tick must NOT call it again. The
		# server check-then-insert races and two calls in the same
		# second create TWO matches (incident 2026-11-28 05:18:47).
		# This tick skips the RPC and goes straight to the polls
		# below, which will find the in-flight call's match.
		if _p2p_rpc_in_flight.has(gid):
			print("[MATCH] invite RPC already in flight for group=%s — this tick polls only" % gid)
		else:
			_p2p_rpc_in_flight[gid] = true
			var res2 = await sb3.call_create_match_from_invites(gid)
			_p2p_rpc_in_flight.erase(gid)
			if not _p2p_invite_searching:
				_p2p_poll_busy = false
				return
			# INVITE_RPC_RESPONSE (2026-11-28): log EVERY RPC answer with
			# its data — an {"ok": false} answer used to be silently
			# ignored, which hid the invite stall completely.
			print("[MATCH] INVITE_RPC_RESPONSE group=%s ok=%s status=%s data=%s" % [
				gid, str(res2.get("ok", false)), str(res2.get("status", 0)), JSON.stringify(res2.get("data", {}))])
			if bool(res2.get("ok", false)):
				var data2: Dictionary = res2.get("data", {})
				if bool(data2.get("ok", false)):
					print("[MATCH] create_match_from_invites ok! match_id=%s" % String(data2.get("match_id", "")))
					await join_match(String(data2.get("match_id", "")), {}, tick_epoch)
					_p2p_poll_busy = false
					return
				print("[MATCH] INVITE_RPC answered ok=false: %s" % JSON.stringify(data2))
			else:
				print("[MATCH] create_match_from_invites failed (transient, retrying next tick): ok=%s status=%s error=%s" % [
					str(res2.get("ok", false)), str(res2.get("status", 0)), String(res2.get("error", ""))])
		var grows: Array = await sb3.poll_matches_by_group(gid)
		if not _p2p_invite_searching:
			_p2p_poll_busy = false
			return
		var grow: Dictionary = MatchStateScript2.pick_match_row(grows, _p2p_my_id, gid, gmode)
		if not grow.is_empty():
			await join_match(String(grow.get("id", "")), grow, tick_epoch)
			_p2p_poll_busy = false
			return
		# The OTHER side may have formed the match (its RPC returned
		# the row while mine was still waiting) — poll for any match
		# I am in, preferring this group.
		var mrows: Array = await sb3.poll_matches_for_me(_p2p_my_id)
		if not _p2p_invite_searching:
			_p2p_poll_busy = false
			return
		var mrow: Dictionary = MatchStateScript2.pick_match_row(mrows, _p2p_my_id, gid, gmode)
		if not mrow.is_empty():
			await join_match(String(mrow.get("id", "")), mrow, tick_epoch)
			_p2p_poll_busy = false
			return
	# 3. Invite discovery (sender side): a match I am in, preferring
	# the group I sent the invite for.
	if _discovery_active:
		var drows: Array = await sb3.poll_matches_for_me(_p2p_my_id)
		if not _discovery_active:
			_p2p_poll_busy = false
			return
		var MatchStateScript3: GDScript = load("res://scripts/match_state.gd")
		var drow: Dictionary = MatchStateScript3.pick_match_row(drows, _p2p_my_id, _discovery_group_id, _discovery_mode)
		if not drow.is_empty():
			await join_match(String(drow.get("id", "")), drow, tick_epoch)
			_p2p_poll_busy = false
			return
	_p2p_poll_busy = false

## Dec 21 bot-race guard: Main is about to cancel this search and
## play a bot (10 s with no real player). A real match may have
## been formed server-side in the same moment (the peer paired
## while I claimed the bot) — cancelling then stranded the peer
## on VS -> home. Re-check for a live match containing me FIRST:
## the v8 leave_queue_for_bot RPC when reachable (it deletes my
## queue row atomically, so no new pairing can form after it, and
## reports any match already formed), else a matches poll. True
## = a real match was joined (match_found fired); the bot must
## NOT start. False = no live match; the bot may proceed.
func check_live_match_before_bot() -> bool:
	if _p2p_match_id != "" and not _p2p_failed:
		return true
	var sb := _sb()
	if sb == null or _p2p_my_id == "":
		return false
	var epoch_want := _p2p_epoch
	var mode := String(_p2p_search.get("mode", "2p"))
	# Preferred: leave_queue_for_bot RPC (v8 SQL).
	var rpc_data: Dictionary = {}
	var rpc_answered := false
	if sb.has_method("call_leave_queue_for_bot"):
		var r1: Dictionary = await sb.call_leave_queue_for_bot()
		if bool(r1.get("ok", false)):
			rpc_answered = true
			rpc_data = r1.get("data", {}) if r1.get("data", {}) is Dictionary else r1
	elif sb.has_method("_http"):
		var r2: Dictionary = await sb._http(HTTPClient.METHOD_POST,
			"/rest/v1/rpc/leave_queue_for_bot", {}, true)
		if bool(r2.get("ok", false)) and r2.get("data", {}) is Dictionary:
			rpc_answered = true
			rpc_data = r2.get("data", {})
	if rpc_answered:
		if bool(rpc_data.get("matched", false)) and String(rpc_data.get("match_id", "")) != "":
			print("[MATCH] bot-race: leave_queue_for_bot found live match %s — joining it, no bot" % String(rpc_data.get("match_id", "")))
			return await join_match(String(rpc_data.get("match_id", "")), {}, epoch_want)
		# Queue row deleted atomically, no match formed: bot is safe.
		return false
	# Fallback (RPC not deployed): poll for a live random match.
	if not sb.has_method("poll_matches_for_me"):
		return false
	var rows: Array = await sb.poll_matches_for_me(_p2p_my_id)
	if _p2p_epoch != epoch_want:
		return false # cancelled meanwhile; Main's generation guard decides
	var MatchStateScript: GDScript = load("res://scripts/match_state.gd")
	var row: Dictionary = MatchStateScript.pick_match_row(rows, _p2p_my_id, "", mode)
	if _random_row_joinable(row, mode):
		print("[MATCH] bot-race: live match %s exists — joining it, no bot" % String(row.get("id", "")))
		return await join_match(String(row.get("id", "")), row, epoch_want)
	return false

## Cancel a P2P search (Main CANCEL): delete the queue row (best-effort)
## so a cancelled search is never matched, then tear the P2P state down.
## CANCEL PATH (2026-11-28): this DELETES the queue row — it never sets
## a status on it (matchmaking_queue has no status column at all). A
## status='waiting' filter in find_match is therefore harmless.
## CANCEL AFTER MATCH FOUND (2026-12-01, VS BACK button): cancelling
## once a match exists must ALSO tell the peer (bye). Expiring the
## matches row is VS-only (expire_match_row=true, passed by Main's
## _cancel_vs_search): a random search's next poll must not re-pick a
## match the player escaped from. A plain cancel leaves the row alone
## — invite/discovery flows re-join that row afterwards, and expiring
## it there broke supabase_mock_test (the formed invite match vanished
## from every later poll). The epoch bump (see the cancel-guard
## comment) makes a late async completion — a join_match fetch, a
## tick, a mesh connect — abort instead of opening the board for the
## cancelled match.
func cancel_p2p_search(expire_match_row: bool = false) -> void:
	_p2p_epoch += 1
	_p2p_searching = false
	_p2p_search_starting = false
	_p2p_invite_searching = false
	# V6 pairing: a cancelled search is definitively over — its
	# failure state and last find_match error must not leak into the
	# next search (same fresh-state rule as start_p2p_search).
	_p2p_failed = false
	_p2p_last_find_error = ""
	_p2p_rpc_in_flight.clear() # a cancelled search never leaves a
		# stale single-flight entry behind (defensive; the in-flight
		# tick erases its own entry when its await returns).
	stop_match_discovery()
	if _p2p_my_id != "":
		var sb4 := _sb()
		if sb4 != null:
			sb4.queue_delete(_p2p_my_id)
			if _p2p_match_id != "":
				sb4.send_broadcast(P2PSignalling.bye_message(_p2p_my_id))
				if expire_match_row:
					# v8 dedupe: one expiry path — records the id
					# in the dead set too.
					expire_current_match_row()
	_clear_p2p()
	# R3: search/match cancelled — same fresh-budget reset as _fail_p2p.
	_p2p_migrating = false
	_p2p_match_watchdog_elapsed = 0.0

## P2P invite resolution: both sides call create_match_from_invites
## (idempotent — whoever gets the row first wins) and the invitee also
## polls matches by group_id. Main calls this from _join_invite_room
## when transport == P2P and WebRTC loaded.
func start_p2p_invite(group_id: String, player_name: String, level: int, stake: int = 0, mode: String = "2p", table: int = 0, is_inviter: bool = false) -> void:
	if _hosting:
		queue_failed.emit("Invite matches need the internet — use NEARBY to play together on the same Wi-Fi.")
		return
	# v7 relay fix: same as start_p2p_search — no WebRTC gate. The
	# invite resolves transport-agnostically; _begin_p2p_match
	# relays the match when the plugin is missing.
	var sb5 := _sb()
	if sb5 == null or not sb5.configured or sb5.user_id == "":
		queue_failed.emit("Sign in to play online — invites need your account.")
		return
	# Fresh search, fresh epoch (see start_p2p_search).
	_p2p_epoch += 1
	_p2p_my_id = sb5.user_id
	_assert_realtime_connected()
	# Round 4: the invite supersedes any running random search.
	# The incident (2026-11-28 05:18) was exactly this overlap: a
	# random search was running when the old group's _on_group_ready
	# fired, and the random loop kept polling find_match alongside
	# the invite loop while its popup was orphaned underneath the
	# invite popup. Stop the random search (flags + queue row) so
	# only ONE resolution loop runs. The in-flight insert's
	# continuation sees _p2p_search_starting == false and returns
	# without setting _p2p_searching (and deletes the row if it
	# landed — see _queue_insert_async).
	_p2p_searching = false
	_p2p_search_starting = false
	if _p2p_my_id != "":
		sb5.queue_delete(_p2p_my_id)
	_p2p_invite = {"group_id": group_id, "name": player_name, "level": level,
		"stake": stake, "mode": mode, "table": table, "is_inviter": is_inviter}
	_p2p_invite_elapsed = 0.0
	_p2p_poll_accum = P2P_POLL_INTERVAL # first RPC call on the next frame
	# DO NOT reset _p2p_poll_busy here (round 4) — same reason as in
	# start_p2p_search: a tick may be in flight awaiting HTTP, and
	# clearing the flag lets the next frame start a SECOND concurrent
	# _p2p_tick. Two concurrent ticks both reach the invite RPC and
	# create duplicate matches for the same group (incident
	# 2026-11-28 05:18:47). The in-flight tick clears busy itself.
	_p2p_invite_searching = true
	print("[MATCH] INVITE_SEARCH_START player=%s group=%s mode=%s is_inviter=%s" % [
		_p2p_my_id, group_id, mode, str(is_inviter)])
	# Scale hardening (2026-11-28): same opportunistic cleanup as a
	# random search starting (throttled to one call per 5 min, shared
	# with the random-search hook — whichever search starts first in
	# the window does the sweep).
	_maybe_cleanup_stale_matchmaking()

## Build the `matched` payload Main (and the lobby) consume, from the
## matches row's players array. 2p: opponent fields + you_break from
## the deterministic breaker; 4p: the full roster + seats. Pure —
## unit-tested (same shape the ENet server used to send).
static func p2p_matched_payload(players: Array, my_seat: int, match_id: String) -> Dictionary:
	var player_count := players.size()
	var breaker := P2PSignalling.breaker_seat_for_match(match_id, maxi(2, player_count))
	# v8 gate: `matched` only fires after the both-joined exchange,
	# so the payload carries the proof — MatchScreen gates its
	# timeout counters on it.
	if player_count >= 4:
		return {"mode": "4p", "players": players, "your_seat": my_seat,
			"breaker_seat": breaker, "match_id": match_id, "both_joined": true}
	var opp := {}
	for p in players:
		if int(p.get("seat", 0)) != my_seat:
			opp = p
	# FIX (2026-11-30 two-phone test): the 2p return used to omit
	# "your_seat" (only the 4p branch had it), so the VS screen kept
	# my_seat = 0 from setup_search and showed the local player on
	# BOTH cards whenever the local player was seat 1 — exactly the
	# 10:33 screenshot (Bm saw "Bm Sirimanna" twice; Damith, seat 0,
	# saw it right by luck).
	return {"mode": "2p",
		"opponent": String(opp.get("name", "Player")),
		"opp_level": int(opp.get("level", 1)),
		"you_break": breaker == my_seat,
		"opp_stake": int(opp.get("stake", 0)),
		"opp_board": String(opp.get("board", "")), "opp_puck": String(opp.get("puck", "")),
		"opp_striker": String(opp.get("striker", "")),
		"opp_avatar_id": String(opp.get("avatar_id", "")),
		"your_seat": my_seat,
		"match_id": match_id, "players": players, "both_joined": true}

## Start the mesh for a formed match: join the Broadcast channel,
## create the mesh (own id = seat+1), offer to every higher seat.
## Reached ONLY via join_match (which validated the row and stored it
## in MatchState first). The search is over once a match begins, so
## the searching / discovery flags clear here — on success AND on
## failure (a failed mesh start surfaces via _fail_p2p; the player
## re-searches from the toast, the old search never resumes behind
## their back).
func _begin_p2p_match(match_id: String, players: Array) -> void:
	print("[MATCH] P2P_BEGIN match=%s players=%d" % [match_id, players.size()])
	# No cancelled guard here: join_match already gated this call on
	# the epoch, and an explicit new join must be able to begin.
	# Double-mesh guard (round 4): two concurrent join_match calls
	# can both reach here. Tear any existing mesh/match down FIRST —
	# _clear_p2p is idempotent, so a second begin always starts from
	# a clean slate instead of creating two meshes/channels.
	if _mesh != null or _p2p_match_id != "":
		print("[MATCH] P2P_BEGIN replacing an existing mesh/match=%s" % _p2p_match_id)
		_clear_p2p()
	if match_id == "" or players.is_empty():
		print("[MATCH] P2P_BEGIN_ABORT match=%s reason=empty match or no players" % match_id)
		_fail_p2p("The match could not start — no match was formed. Try searching again.")
		return
	# v7 relay fix: the old gate fail-fasted here when the plugin was
	# missing ("Online play is unavailable — the WebRTC plugin did not
	# load"), so a formed match died on the VS screen. The transport
	# is chosen below, AFTER the match state is stored and the channel
	# is joined: mesh when the plugin loaded, Broadcast relay when it
	# did not. A missing plugin is no longer a failure at all.
	_p2p_my_seat = _seat_of(players, _p2p_my_id)
	if _p2p_my_seat < 0:
		print("[MATCH] P2P_BEGIN_ABORT match=%s reason=no seat for me in the roster" % match_id)
		_fail_p2p("The match could not start — you are not in it. Try searching again.")
		return
	# Dec 21 ghost guard applies to RANDOM matches (match_found /
	# VS): an invite opponent is a named friend who may be slow.
	var was_random_search := _p2p_searching
	# The search is over: a match was found (join_match validated it).
	_p2p_searching = false
	_p2p_invite_searching = false
	_discovery_active = false
	_p2p_match_id = match_id
	_mode_mismatch_emitted = false
	# The match begins under the current epoch: a mesh connect that
	# arrives after a cancel / newer search bumped the epoch is stale
	# and must not open the board (_p2p_maybe_connected checks this).
	_p2p_match_epoch = _p2p_epoch
	_p2p_players = players.duplicate(true)
	_p2p_connect_elapsed = 0.0
	_p2p_offer_retry_accum = 0.0
	_p2p_failed = false
	_p2p_all_connected = false
	_p2p_connected_elapsed = 0.0
	_p2p_peer_game_seen = false
	# Match-level watchdog (2026-11-30): a fresh match starts a fresh
	# 20 s budget; a settle migration keeps the running total (see
	# _process) so the VS screen can never stall silently past 20 s.
	if not _p2p_migrating:
		_p2p_match_watchdog_elapsed = 0.0
		_p2p_watchdog_deadline = P2P_CONNECT_TIMEOUT
		_relay_downgraded = false
	_p2p_migrating = false
	_assert_realtime_connected()
	# Pairing-screen hook (2026-11-28 match-start fix / VS screen):
	# the match is validated + stored — hand it to the UI now, so the
	# pairing screen can show both players + pooled stakes while the
	# mesh connects. `matched` still fires only once the mesh is up.
	match_found.emit(p2p_matched_payload(_p2p_players, _p2p_my_seat, match_id))
	# Signalling: listen for offers/answers/ICE on the match channel.
	var sb7 := _sb()
	if sb7 != null:
		if not sb7.broadcast_received.is_connected(_on_p2p_signal):
			sb7.broadcast_received.connect(_on_p2p_signal)
		# Match-channel join rejection (2026-11-30): a rejected join
		# drops ALL signalling silently, so fail fast with a clear
		# message instead of sitting on the VS screen for 20 s.
		if not sb7.match_channel_failed.is_connected(_on_match_channel_failed):
			sb7.match_channel_failed.connect(_on_match_channel_failed)
		sb7.join_match_channel(match_id)
	# The queue row is gone in the normal path (find_match deletes it
	# on pairing) — delete it anyway, best-effort: a search abandoned
	# for an invite match would otherwise leave a stale row behind,
	# and the next search's upsert would 403 on it (pre-policy-fix).
	if sb7 != null and _p2p_my_id != "":
		sb7.queue_delete(_p2p_my_id)
	if was_random_search:
		_check_opponent_presence_ghost(match_id, _p2p_epoch)
	# A synchronous match_found refusal / fast ghost fail may have
	# already torn this match down — never resurrect it below.
	if _p2p_match_id != match_id or _p2p_failed:
		return
	# v7 relay transport: the native plugin did not load (or the
	# test override forced the relay) — the match plays over the
	# Broadcast channel this function already joined. No mesh, no
	# offers, no ICE: a hello exchange proves the peer is on the
	# channel, then `matched` fires exactly as on the mesh path.
	# The 20 s match watchdog bounds the exchange (see _process).
	# Dec 21 transport negotiation: if the roster says any
	# opponent has no WebRTC (v8 queue column, carried into
	# players), this phone relays too — transport was previously
	# chosen locally per phone, so a relay phone and a mesh phone
	# deadlocked. Unknown (old server, no key) keeps local choice;
	# a relay hello/game later still downgrades a mesh phone.
	var opponent_no_webrtc := false
	for op in _p2p_players:
		if int(op.get("seat", 0)) != _p2p_my_seat and op.get("webrtc", true) == false:
			opponent_no_webrtc = true
	if _p2p_use_relay() or opponent_no_webrtc:
		_relay_mode = true
		_relay_helloed.clear()
		_relay_hello_accum = P2P_OFFER_RETRY_INTERVAL # hello on the first _process tick
		print("[MATCH] P2P_BEGIN relay match=%s seat=%d impl=%s" % [match_id, _p2p_my_seat, webrtc_impl_class_name()])
		_send_relay_hello()
		return
	_mesh = ClassDB.instantiate("WebRTCMultiplayerPeer")
	if _mesh == null:
		print("[MATCH] mesh class unavailable match=%s — relay downgrade" % match_id)
		_downgrade_to_relay("mesh class unavailable")
		return
	var err: int = _mesh.create_mesh(_p2p_my_seat + 1)
	if err != OK:
		print("[MATCH] create_mesh failed match=%s %s — relay downgrade" % [match_id, error_string(err)])
		_mesh = null
		_downgrade_to_relay("create_mesh failed")
		return
	_mesh.peer_connected.connect(_on_p2p_peer_connected)
	_mesh.peer_disconnected.connect(_on_p2p_peer_disconnected)
	multiplayer.multiplayer_peer = _mesh
	for p in _p2p_players:
		var seat := int(p.get("seat", 0))
		if seat == _p2p_my_seat:
			continue
		if P2PSignalling.should_offer(_p2p_my_seat, seat):
			var conn = _p2p_create_conn(seat + 1)
			if conn == null:
				print("[MATCH] connection to seat %d unavailable match=%s — relay downgrade" % [seat, match_id])
				_downgrade_to_relay("connection unavailable")
				return
			# The offer goes out via session_description_created;
			# _p2p_create_conn already registered the connection
			# with the mesh (add-before-close order).
			var oerr: int = conn.create_offer()
			if oerr != OK:
				print("[MATCH] create_offer failed seat %d match=%s %s — relay downgrade" % [seat, match_id, error_string(oerr)])
				_downgrade_to_relay("create_offer failed")
				return
	print("[Net] P2P match %s — seat %d of %d, offering to higher seats" % [match_id, _p2p_my_seat, _p2p_players.size()])

## Settle poll (2026-11-28 split-brain): joined a match but the peer
## has not connected yet — look for a NEWER match with the same
## players and migrate to it, so two cross-invites converge on one
## match. Runs every 2 s from _process while waiting for the peer.
## Migration tears the old mesh down and joins the newer match; the
## old match row is left alone (the 20 s connect timeout would have
## expired it, and stale rows are cleaned before the next test).
func _p2p_settle_tick() -> void:
	if _p2p_settle_busy:
		return
	if _p2p_match_id == "" or _p2p_all_connected or _p2p_failed or _p2p_joining:
		return
	# v8 gate: the peer has proven it is on THIS match channel (its
	# hello arrived, its join-confirm arrived, or the mesh peer
	# connected) — migrating away now would strand a half-connected
	# peer on a board that can never form. Stay on this match; the
	# both-joined gate converges here instead.
	if not _relay_helloed.is_empty() or not _p2p_peer_joined.is_empty() or not _p2p_connected_peers.is_empty():
		return
	_p2p_settle_busy = true
	var settle_epoch := _p2p_epoch
	var sb := _sb()
	var ms := _match_state()
	if sb == null or ms == null:
		_p2p_settle_busy = false
		return
	var rows: Array = await sb.poll_matches_for_me(_p2p_my_id)
	if _p2p_match_id == "" or _p2p_all_connected or _p2p_failed:
		_p2p_settle_busy = false
		return # peer connected / failed while polling — nothing to do
	var MatchStateScript: GDScript = load("res://scripts/match_state.gd")
	var newer: Dictionary = MatchStateScript.pick_newer_match(rows, _p2p_my_id, _p2p_match_id, String(ms.created_at), ms.player_ids)
	_p2p_settle_busy = false
	if newer.is_empty():
		return
	if _p2p_epoch != settle_epoch:
		return # cancelled while polling — never migrate to a new match
	var from_id := _p2p_match_id
	var to_id := String(newer.get("id", ""))
	print("[MATCH] SETTLE_MIGRATE from=%s to=%s — newer match with the same players" % [from_id, to_id])
	# v8 gate: tell the peer on the old channel that I am leaving it
	# (best-effort, before _clear_p2p leaves the channel) — a
	# half-connected peer gets a clean "opponent didn't join" failure
	# instead of sitting on a one-sided board until its watchdog fires.
	var sb_mig := _sb()
	if sb_mig != null and _p2p_my_id != "":
		sb_mig.send_broadcast(P2PSignalling.bye_message(_p2p_my_id))
	# Match-level watchdog (2026-11-30): a migration keeps the running
	# 20 s budget — _begin_p2p_match only resets it for a fresh match.
	_p2p_migrating = true
	var keep_deadline := _p2p_watchdog_deadline
	var keep_downgraded := _relay_downgraded
	_clear_p2p()
	_p2p_watchdog_deadline = keep_deadline
	_relay_downgraded = keep_downgraded
	await join_match(to_id, newer, settle_epoch)

## Create one WebRTCPeerConnection for a remote peer (untyped — see
## the state comment above) and wire its 3 signals. Returns null when
## the class is unavailable. Replacing an existing connection (the
## fresh-offer rebuild in _on_p2p_signal): the new connection is added
## to the mesh BEFORE the old one is closed — the other order trips
## the mesh peer_disconnected signal and fails the match (probed
## headless 2026-11-28). Also registers the connection with the mesh
## here, so every caller gets the same order.
func _p2p_create_conn(peer_id: int):
	var old_conn = _p2p_conns.get(peer_id)
	var conn = ClassDB.instantiate("WebRTCPeerConnection")
	if conn == null:
		return null
	var sb8 := _sb()
	var servers: Array = sb8.ice_servers() if sb8 != null else P2PSignalling.DEFAULT_ICE_SERVERS
	# R4: the return value was unchecked — a failed initialize left a
	# dead connection in the mesh and the match stalled to the 20 s
	# watchdog instead of failing fast. (The stub returns OK here, so
	# this does not catch the missing-plugin case — webrtc_available
	# does that — but it catches a bad ICE config on a real impl.)
	var ierr: int = conn.initialize(P2PSignalling.ice_config(servers))
	if ierr != OK:
		print("[MATCH] WebRTC initialize failed peer=%d %s" % [peer_id, error_string(ierr)])
		return null
	conn.session_description_created.connect(_on_p2p_session_created.bind(peer_id))
	conn.ice_candidate_created.connect(_on_p2p_ice_created.bind(peer_id))
	if _mesh != null:
		_mesh.add_peer(conn, peer_id)
	if old_conn != null:
		old_conn.close()
	_p2p_conns[peer_id] = conn
	_p2p_pending_ice[peer_id] = []
	_p2p_remote_desc_set[peer_id] = false
	_p2p_remote_offer_sdp.erase(peer_id)
	# R3: a rebuilt connection gathers NEW candidates under a new
	# ufrag — the stored candidates/answer belong to the old one.
	_p2p_my_ice.erase(peer_id)
	_p2p_answer_sdp.erase(peer_id)
	return conn

func _p2p_get_or_create_conn(peer_id: int):
	if _p2p_conns.has(peer_id):
		return _p2p_conns[peer_id]
	return _p2p_create_conn(peer_id)

## session_description_created(type, sdp) — bound peer_id last.
## Offer (we offered) or answer (auto-created when we set a remote
## offer — there is NO create_answer() in 4.3). Send it to the peer.
func _on_p2p_session_created(type: String, sdp: String, peer_id: int) -> void:
	if _p2p_failed:
		return
	var from_id := _p2p_my_id
	var sb9 := _sb()
	if sb9 == null:
		return
	if type == "offer":
		# FIX (2026-11-30): keep the first offer SDP. The retry
		# re-sends THIS SDP (see _p2p_retry_offers) — it must never
		# build a fresh connection, whose new ufrag the peer's
		# existing connection rejects ("Invalid ICE settings").
		_p2p_offer_sdp[peer_id] = sdp
		if not _p2p_offer_peer_ids.has(peer_id):
			_p2p_offer_peer_ids.append(peer_id)
		if not sb9.send_broadcast(P2PSignalling.offer_message(from_id, sdp)):
			print("[MATCH] Offer broadcast FAILED peer=%d (match channel not joined?)" % peer_id)
	elif type == "answer":
		# R3: keep the answer so the retry can re-send it if the
		# offerer never received the first one.
		_p2p_answer_sdp[peer_id] = sdp
		if not sb9.send_broadcast(P2PSignalling.answer_message(from_id, sdp)):
			print("[MATCH] Answer broadcast FAILED peer=%d (match channel not joined?)" % peer_id)

## Classify one ICE candidate SDP by its type ("typ host" / "typ srflx"
## / "typ relay" / anything else). Pure — unit-tested (t12c).
static func ice_candidate_type(sdp: String) -> String:
	if sdp.contains("typ relay"):
		return "relay"
	if sdp.contains("typ srflx"):
		return "srflx"
	if sdp.contains("typ host"):
		return "host"
	return "other"

## One-line summary of MY gathered ICE candidates across all peers,
## e.g. "host 2, srflx 0, relay 0" — or "no candidates yet" when
## nothing was gathered (the plugin never produced any, or the
## connection was never created). Shown in the connect-failure toast.
func p2p_ice_summary() -> String:
	var host := 0
	var srflx := 0
	var relay := 0
	var other := 0
	for pid in _p2p_ice_types.keys():
		var counts: Dictionary = _p2p_ice_types[pid]
		host += int(counts.get("host", 0))
		srflx += int(counts.get("srflx", 0))
		relay += int(counts.get("relay", 0))
		other += int(counts.get("other", 0))
	if host + srflx + relay + other == 0:
		return "no candidates yet"
	return "host %d, srflx %d, relay %d" % [host, srflx, relay]

## ice_candidate_created(mid, index, sdp) — bound peer_id last.
func _on_p2p_ice_created(mid: String, index: int, sdp: String, peer_id: int) -> void:
	if _p2p_failed:
		return
	# R3: keep the candidate so the retry can re-send it to a peer
	# that joins the channel after this candidate was first broadcast.
	if not _p2p_my_ice.has(peer_id):
		_p2p_my_ice[peer_id] = []
	(_p2p_my_ice[peer_id] as Array).append({"mid": mid, "index": index, "sdp": sdp})
	# R4: record the candidate type for the failure diagnostics.
	if not _p2p_ice_types.has(peer_id):
		_p2p_ice_types[peer_id] = {"host": 0, "srflx": 0, "relay": 0, "other": 0}
	var counts: Dictionary = _p2p_ice_types[peer_id]
	var ctype := ice_candidate_type(sdp)
	counts[ctype] = int(counts.get(ctype, 0)) + 1
	var sb10 := _sb()
	if sb10 != null:
		if not sb10.send_broadcast(P2PSignalling.ice_message(_p2p_my_id, mid, index, sdp)):
			print("[MATCH] ICE broadcast FAILED peer=%d (match channel not joined?)" % peer_id)

## One signalling message from a peer (already validated by Supabase).
func _on_p2p_signal(msg: Dictionary) -> void:
	if _p2p_match_id == "" or _p2p_failed:
		return
	var from_id := String(msg.get("from", ""))
	var seat := _seat_of(_p2p_players, from_id)
	if seat < 0 or seat == _p2p_my_seat:
		return
	var peer_id := seat + 1
	match String(msg.get("type", "")):
		"offer":
			# Lower seat offers; we are the higher seat. The answer
			# is auto-created inside set_remote_description.
			var offer_sdp := String(msg.get("sdp", ""))
			if offer_sdp == "":
				return
			var prev_offer := String(_p2p_remote_offer_sdp.get(peer_id, ""))
			if prev_offer != "" and prev_offer != offer_sdp:
				# FIX (2026-11-30): a FRESH offer (new ICE ufrag) on
				# a connection that already has a remote offer is
				# REJECTED by Godot 4.3 ("Invalid ICE settings from
				# remote SDP", probed) — the old offerer's retry sent
				# exactly this, and the mesh could never connect
				# after one lost answer. Rebuild the connection for
				# this peer (fresh conn, added to the mesh first —
				# same order as the old retry, so no disconnect
				# fires), then apply the new offer to the new conn.
				# Peers on the fixed build re-send the SAME offer
				# SDP instead, so this path only fires against old
				# builds or a genuine renegotiation.
				_p2p_create_conn(peer_id)
			var conn = _p2p_get_or_create_conn(peer_id)
			if conn == null:
				return
			var orr: int = conn.set_remote_description("offer", offer_sdp)
			if orr == OK:
				_p2p_remote_offer_sdp[peer_id] = offer_sdp
				_p2p_remote_desc_set[peer_id] = true
				_p2p_flush_ice(peer_id)
			else:
				print("[MATCH] Remote offer rejected peer=%d %s" % [peer_id, error_string(orr)])
		"answer":
			var answer_sdp := String(msg.get("sdp", ""))
			if answer_sdp == "":
				return
			if bool(_p2p_remote_desc_set.get(peer_id, false)):
				# FIX (2026-11-30): we already applied an answer for
				# this peer. A second answer (e.g. the peer re-answered
				# a re-sent offer) adds nothing and Godot 4.3 rejects
				# it ("Unexpected remote answer description in
				# signaling state stable", probed) — skip it.
				print("[MATCH] Duplicate answer ignored peer=%d" % peer_id)
				return
			var conn2 = _p2p_conns.get(peer_id)
			if conn2 == null:
				return
			var arr: int = conn2.set_remote_description("answer", answer_sdp)
			if arr == OK:
				_p2p_remote_desc_set[peer_id] = true
				_p2p_flush_ice(peer_id)
			else:
				print("[MATCH] Remote answer rejected peer=%d %s" % [peer_id, error_string(arr)])
		"ice":
			var ice := {"mid": String(msg.get("mid", "")), "index": int(msg.get("index", 0)), "sdp": String(msg.get("sdp", ""))}
			if bool(_p2p_remote_desc_set.get(peer_id, false)):
				var conn3 = _p2p_conns.get(peer_id)
				if conn3 != null:
					conn3.add_ice_candidate(String(ice["mid"]), int(ice["index"]), String(ice["sdp"]))
			else:
				# ICE can arrive before the remote description — buffer
				# it (plan §1.4) and apply after set_remote_description.
				# R4: _p2p_pending_ice.get(peer_id, []) returns a FRESH
				# temporary array when the key is missing, so appending
				# to it silently DROPPED the candidate — the key is
				# normally created by _p2p_create_conn, but an ICE
				# message can arrive for a peer whose connection does
				# not exist yet (the answerer side, before the offer
				# arrives). Create the key first.
				if not _p2p_pending_ice.has(peer_id):
					_p2p_pending_ice[peer_id] = []
				(_p2p_pending_ice[peer_id] as Array).append(ice)
		"bye":
			if _p2p_all_connected:
				opponent_left.emit()
			else:
				# v8: the match never started — the peer left (or
				# migrated away) before both sides joined. Say so
				# plainly, with the refund.
				_fail_p2p("Opponent didn't join — stake refunded.")
		"hello":
			# v7 relay: the peer joined the match channel. A hello is
			# NOT a connect by itself any more (v8 gate): answer it
			# with my join-confirm at once — the peer needs one to
			# complete ITS gate — then let the shared gate decide.
			# (The reply also heals a late join: a hello that arrives
			# after my gate completed still gets a fresh join, so a
			# peer that subscribed late converges within one retry.)
			# Dec 21: a relay hello is accepted in ANY mode — it is
			# the downgrade signal from a phone without WebRTC (or
			# one whose ICE failed). Mesh mode switches to relay
			# and completes the same join gate.
			if not _relay_mode:
				_downgrade_to_relay("peer relay hello")
			_relay_helloed[peer_id] = true
			_send(_join_message())
			_p2p_check_both_joined()
		"game":
			# v7 relay: one gameplay message wrapped for Broadcast.
			# Unwrap into the same handler the mesh RPC uses, with
			# the sender's seat (a 4p forfeit needs to know WHO left).
			# Dec 21: accepted in mesh mode too, as a downgrade
			# signal — the sender is plainly on the relay.
			var gdata = msg.get("data", {})
			if gdata is Dictionary and not (gdata as Dictionary).is_empty():
				if not _relay_mode:
					_downgrade_to_relay("peer relay game")
				_relay_helloed[peer_id] = true
				_handle_remote_message(gdata, seat)

## Apply buffered ICE candidates for a peer (after its remote
## description is set).
func _p2p_flush_ice(peer_id: int) -> void:
	var conn = _p2p_conns.get(peer_id)
	if conn == null:
		return
	for ice in _p2p_pending_ice.get(peer_id, []):
		conn.add_ice_candidate(String(ice.get("mid", "")), int(ice.get("index", 0)), String(ice.get("sdp", "")))
	_p2p_pending_ice[peer_id] = []

func _on_p2p_peer_connected(peer_id: int) -> void:
	print("[Net] P2P peer connected: %d" % peer_id)
	_p2p_connected_peers[peer_id] = true
	_p2p_maybe_connected()

func _on_p2p_peer_disconnected(peer_id: int) -> void:
	print("[Net] P2P peer disconnected: %d" % peer_id)
	_p2p_connected_peers.erase(peer_id)
	if _relay_mode:
		return # relay match: bye/forfeit on Broadcast decides, not mesh
	if _p2p_all_connected:
		# Mid-match: the other side left — MatchScreen forfeits them.
		opponent_left.emit()
	elif _mesh != null and not _p2p_failed:
		# Dec 21: a mesh drop before the board is a downgrade, not
		# a failure — the relay gate may still complete.
		_downgrade_to_relay("mesh peer disconnected")

## All expected peers connected? Either the mesh says so, or every
## raw connection reports CONNECTED (backup — the sandbox never gets
## here, UDP blocked, so this is phone-proven only: T1/T2).
func _p2p_maybe_connected() -> void:
	# The match's epoch was superseded (cancel, or a newer search
	# began) while connecting: the board must not open for it.
	if _p2p_match_epoch >= 0 and _p2p_epoch != _p2p_match_epoch:
		return
	if _p2p_all_connected or _p2p_failed or _mesh == null:
		return
	var expected := _p2p_opponent_peer_ids()
	var via_mesh := true
	for pid in expected:
		if not bool(_p2p_connected_peers.get(pid, false)):
			via_mesh = false
	var via_states := true
	for pid in expected:
		var conn = _p2p_conns.get(pid)
		# Only the connections WE created have a state to poll; a
		# peer that only answered has its connection too (created on
		# offer receipt), so this covers both directions.
		if conn == null or int(conn.get_connection_state()) != 2: # 2 = CONNECTED
			via_states = false
	if via_mesh or via_states:
		# v8 gate: the TRANSPORT is up, but the board opens only
		# after the peer confirms it joined too. Send my
		# join-confirm (once — the mesh RPC is reliable) and let
		# the shared gate decide.
		if _p2p_join_sent.is_empty():
			_send(_join_message())
			for pid in expected:
				_p2p_join_sent[pid] = true
		_p2p_check_both_joined()

## v7 relay: send one hello on the match Broadcast channel ("I am
## here"). Returns false when there is no channel yet — the _process
## retry re-sends it, so a single failed send is never fatal.
func _send_relay_hello() -> bool:
	var sb := _sb()
	if sb == null or _p2p_my_id == "":
		return false
	# Transport tag on the wire (Dec 21): a mesh phone that sees
	# this hello downgrades. (Today's parser strips unknown keys;
	# the hello type itself is the downgrade signal.)
	var msg := P2PSignalling.hello_message(_p2p_my_id)
	msg["transport"] = "relay"
	msg["webrtc"] = webrtc_available()
	return sb.send_broadcast(msg)

## Dec 21 transport downgrade: switch THIS match to the Broadcast
## relay (hello/join gate) with a fresh +10 s watchdog budget.
## Called on ICE FAILED/CLOSED, mesh disconnect/error, 10 s of
## mesh silence, or a peer relay hello/game arriving while in
## mesh mode. Only a relay failure after this fails the match
## (queue_failed -> Main recovery/bot). Idempotent.
func _downgrade_to_relay(reason: String) -> void:
	if _p2p_match_id == "" or _p2p_failed:
		return
	if _relay_mode and _relay_downgraded:
		return
	var was_relay := _relay_mode
	_relay_mode = true
	_relay_downgraded = true
	if not _p2p_all_connected:
		# v14.13 coordinator cap: total VS wait stays 20 s. Mesh
		# silence downgrades at 10 s, so relay gets the remaining
		# 10 s; a late ICE failure gets what is left, then the
		# search recovery (bot/requeue) takes over — never a
		# 30 s VS hang, and migrations cannot extend the budget.
		_p2p_watchdog_deadline = maxf(_p2p_watchdog_deadline,
			minf(_p2p_match_watchdog_elapsed + RELAY_DOWNGRADE_BUDGET_S,
				P2P_CONNECT_TIMEOUT))
	_relay_hello_accum = P2P_OFFER_RETRY_INTERVAL
	_relay_join_accum = P2P_OFFER_RETRY_INTERVAL
	print("[MATCH] relay downgrade match=%s reason=%s was_relay=%s deadline=%.1fs" % [
		_p2p_match_id, reason, str(was_relay), _p2p_watchdog_deadline])
	# Tear the mesh down so its disconnect/ICE-fail cannot kill
	# the relay match; _relay_mode is already set, and the peer
	# handlers ignore mesh events in relay mode.
	var old_mesh = _mesh
	if old_mesh != null:
		if old_mesh.peer_connected.is_connected(_on_p2p_peer_connected):
			old_mesh.peer_connected.disconnect(_on_p2p_peer_connected)
		if old_mesh.peer_disconnected.is_connected(_on_p2p_peer_disconnected):
			old_mesh.peer_disconnected.disconnect(_on_p2p_peer_disconnected)
		old_mesh.close()
		_mesh = null
		if multiplayer.multiplayer_peer == old_mesh:
			multiplayer.multiplayer_peer = null
	for pid in _p2p_conns.keys():
		var conn = _p2p_conns[pid]
		if conn != null:
			conn.close()
	_p2p_conns.clear()
	_assert_realtime_connected()
	_send_relay_hello()
	if not _relay_helloed.is_empty():
		_send(_join_message())
	_p2p_check_both_joined()

## Dec 21 ghost guard: at random match_found, read the opponents'
## presence rows directly (list_presence filters to fresh rows,
## so a stale row would never show there). A row older than 90 s
## is a ghost queue entry — fail fast into Main's recovery/bot
## instead of hanging on VS for the 20 s watchdog. No row /
## unparseable / any transport proof already arrived = not a
## ghost, match proceeds. Best-effort: no REST helper, no check.
func _check_opponent_presence_ghost(match_id: String, epoch_want: int) -> void:
	var sb := _sb()
	if sb == null or not sb.has_method("_http"):
		return
	var opp_ids: Array = []
	for pl in _p2p_players:
		var pid := String(pl.get("id", ""))
		if pid != "" and pid != _p2p_my_id:
			opp_ids.append(pid)
	if opp_ids.is_empty():
		return
	var path := "/rest/v1/presence?select=id,updated_at,status&id=in.(%s)" % ",".join(opp_ids)
	var res: Dictionary = await sb._http(HTTPClient.METHOD_GET, path, {}, true)
	if _p2p_match_id != match_id or _p2p_epoch != epoch_want \
			or _p2p_all_connected or _p2p_failed:
		return
	# The peer proved it is here while we checked — never a ghost.
	if not _relay_helloed.is_empty() or not _p2p_peer_joined.is_empty() \
			or not _p2p_connected_peers.is_empty():
		return
	if not bool(res.get("ok", false)):
		return
	var rows: Array = res.get("data", []) if res.get("data", []) is Array else []
	if presence_rows_have_ghost(rows, opp_ids):
		print("[MATCH] ghost opponent match=%s presence stale >%ds — failing fast to recovery" % [match_id, GHOST_PRESENCE_STALE_S])
		_fail_p2p("Opponent didn't join — stake refunded.")

## v8 both-joined gate: the board opens ONLY when every expected peer
## has BOTH proven transport presence (relay hello / mesh CONNECTED)
## v10 Disc Pool mode guard: the game-level "join" carries the
## sender's game mode, so a Classic searcher paired with a Disc Pool
## searcher (same stake, same 2p/4p queue — the server cannot tell
## them apart) never opens a board where the two sides disagree
## (queen vs no queen). A join with a different mode is refused in
## _handle_remote_message, never counted toward the both-joined
## gate. Missing game_mode = an older build (v9 or earlier), which
## only ever plays Classic, so it defaults to "classic".
func _join_message() -> Dictionary:
	# Dec 16 night: my bought board + puck set ride the join, so the
	# lower-level player can be shown the higher-level player's set
	# for this match only (MatchDisplaySet). Dec 18: my OWN disc
	# rides too — shown only on MY turns, never lent to the opponent.
	# Cosmetic ids only.
	return {"type": "join", "game_mode": expected_game_mode,
		"transport": "relay" if _relay_mode else "mesh",
		"webrtc": webrtc_available(),
		"board": Save.equipped_board, "puck": Save.equipped_puck,
		"striker": Save.equipped_striker,
		"avatar_id": Save.shared_avatar_id()}

## AND confirmed it joined (game-level "join" — a peer sends it only
## after hearing MY hello, so receiving it proves the peer heard me
## too). One-sided `matched` is impossible: a peer that never hears
## my hello never joins, and I never open the board without its join.
## Called from the hello/join handlers and from the _process resend
## poll, so a hello/join that arrived before the last check still
## connects. Emits `matched` exactly once, with the both_joined proof
## in the payload for MatchScreen.
func _p2p_check_both_joined() -> void:
	if _p2p_match_epoch >= 0 and _p2p_epoch != _p2p_match_epoch:
		return
	if _p2p_all_connected or _p2p_failed or _p2p_match_id == "":
		return
	var expected := _p2p_opponent_peer_ids()
	if expected.is_empty():
		return
	for pid in expected:
		if not _p2p_transport_ready_for(pid):
			return
		if not bool(_p2p_peer_joined.get(pid, false)):
			return
	_p2p_all_connected = true
	print("[Net] P2P both joined — all %d peers" % expected.size())
	matched.emit(p2p_matched_payload(_p2p_players, _p2p_my_seat, _p2p_match_id))

## Transport presence for one peer: a relay hello, or a mesh peer
## connected / connection CONNECTED. Presence alone never opens the
## board — the join-confirm in _p2p_check_both_joined is the second
## half of the gate.
func _p2p_transport_ready_for(peer_id: int) -> bool:
	if _relay_mode:
		return bool(_relay_helloed.get(peer_id, false))
	if bool(_p2p_connected_peers.get(peer_id, false)):
		return true
	var conn = _p2p_conns.get(peer_id)
	return conn != null and int(conn.get_connection_state()) == 2

## Per-frame P2P connection watch: timeout + failure states. Polls
## get_connection_state() (there is no connection_state_changed
## signal in 4.3 — spike §12).
func _p2p_poll_connections(delta: float) -> void:
	_p2p_connect_elapsed += delta
	for pid in _p2p_conns.keys():
		var conn = _p2p_conns[pid]
		if conn == null:
			continue
		var st := int(conn.get_connection_state())
		if st == 4 or st == 5: # FAILED / CLOSED
			# Dec 21: ICE failure is a relay downgrade, not a
			# terminal failure (candidates logged for diagnosis).
			print("[MATCH] ICE failed/closed peer=%d state=%d candidates=%s — relay downgrade" % [pid, st, p2p_ice_summary()])
			_downgrade_to_relay("ICE failed/closed")
			return
	# Offer retry (2026-11-28 match-start fix): re-issue an
	# unanswered offer every P2P_OFFER_RETRY_INTERVAL (see
	# _p2p_retry_offers). Runs until the mesh connects or fails.
	_p2p_offer_retry_accum += delta
	if _p2p_offer_retry_accum >= P2P_OFFER_RETRY_INTERVAL:
		_p2p_offer_retry_accum = 0.0
		_p2p_retry_offers()
	_p2p_maybe_connected()
	if not _p2p_all_connected and _p2p_connect_elapsed >= RELAY_DOWNGRADE_AFTER_S:
		_downgrade_to_relay("mesh connect timeout 10s")

## Re-issue my offer to every peer that has not answered yet
## (2026-11-28 match-start fix — the root cause of the 18:36 retest
## failure). The first offer is broadcast the moment the match
## begins — but the peer only joins the match Broadcast channel once
## it discovers the match (up to ~2 s later via polling), so
## Broadcast drops the first offer and the mesh can never connect:
## the phone sits at FINDING OPPONENT until the 20 s timeout. The
## retry closes that window: every 2 s, any peer I should offer to
## whose answer has not arrived gets the offer again.
## FIX (2026-11-30, two-phone test): the retry re-sends the FIRST
## offer SDP, stored in _p2p_offer_sdp. It must NOT build a fresh
## connection: a fresh offer carries a new ICE ufrag, and Godot 4.3
## REJECTS it on a connection that already has a remote offer
## ("Invalid ICE settings from remote SDP", probed headless
## 2026-11-30) — so the old fresh-connection retry DEADLOCKED the
## mesh the moment one answer was lost: the offerer kept offering
## new ufrags, the answerer kept rejecting them, no answer ever
## arrived, and the VS screen sat on the coin pile until the 20 s
## timeout with no game. Re-applying the SAME offer SDP is harmless
## and makes the peer generate a fresh answer each time (probed),
## which also heals a lost answer. A second create_offer() on the
## SAME connection is rejected by Godot 4.3 (state leaves NEW after
## the first offer), so the stored SDP is re-sent — no new offer is
## ever created. Only the offering side retries (the lower seat —
## should_offer); the answerer never offers, and a peer whose answer
## arrived (remote desc set) is never re-offered. Buffered ICE for a
## connection is dropped with it (it belongs to that ufrag) — the
## answerer rebuilds its connection for a genuinely fresh offer (see
## _on_p2p_signal), which clears its own buffer.
func _p2p_retry_offers() -> void:
	if _mesh == null or _p2p_failed or _p2p_all_connected or _p2p_match_id == "":
		return
	for pid in _p2p_offer_peer_ids:
		var peer_id := int(pid)
		if bool(_p2p_remote_desc_set.get(peer_id, false)):
			continue # answered already — nothing to retry
		var seat := peer_id - 1
		if not P2PSignalling.should_offer(_p2p_my_seat, seat):
			continue # I answer this peer; I never offer to it
		var sdp := String(_p2p_offer_sdp.get(peer_id, ""))
		if sdp == "":
			continue # first offer not generated yet — next retry
		var sb13 := _sb()
		if sb13 == null:
			continue
		var sent: bool = sb13.send_broadcast(P2PSignalling.offer_message(_p2p_my_id, sdp))
		print("[MATCH] P2P_OFFER_RETRY match=%s seat=%d sent=%s" % [_p2p_match_id, seat, str(sent)])
	# R3: re-send MY answer(s) and MY ICE candidates too. The offer
	# retry alone does not close the window: the answer and the early
	# ICE candidates are Broadcast the same way and are lost the same
	# way when the peer has not joined the channel yet. The TURN relay
	# candidate is allocated late and is the only one that can connect
	# two phones on carrier NATs — without this resend the mesh can
	# never form even though the offer/answer exchange succeeded.
	# Re-sending is harmless: the peer ignores a duplicate answer
	# (see _on_p2p_signal) and re-applies a duplicate candidate.
	var sb14 := _sb()
	if sb14 != null:
		for apid in _p2p_answer_sdp.keys():
			var asdp := String(_p2p_answer_sdp.get(apid, ""))
			if asdp != "":
				sb14.send_broadcast(P2PSignalling.answer_message(_p2p_my_id, asdp))
		for ipid in _p2p_my_ice.keys():
			for c in _p2p_my_ice.get(ipid, []):
				sb14.send_broadcast(P2PSignalling.ice_message(_p2p_my_id, String(c.get("mid", "")), int(c.get("index", 0)), String(c.get("sdp", ""))))

## The match Broadcast channel join was rejected (Supabase
## match_channel_failed, 2026-11-30): no signalling can ever arrive
## on a rejected channel, so fail fast with a clear message instead
## of sitting on the VS screen until the 20 s watchdog. Ignored when
## no match is in progress (stale reply from an earlier match).
func _on_match_channel_failed(reason: String) -> void:
	if _p2p_match_id == "" or _p2p_failed:
		return
	print("[MATCH] Match channel join rejected: %s" % reason)
	_fail_p2p("Could not join the match channel (%s) — please try again." % reason)

## Fail a P2P connection/search: tell the peer (best-effort bye),
## tear down, and surface ONE clear error through queue_failed
## (Main closes the search popup / lobby and toasts it). Never fires
## twice for one match.
func _fail_p2p(message: String) -> void:
	if _p2p_failed:
		return
	_p2p_failed = true
	_p2p_searching = false
	_p2p_invite_searching = false
	_discovery_active = false
	# v8 gate: a match that never opened the board never locked a
	# stake — but refund defensively anyway (a stale pending stake
	# from an earlier crashed match must not survive a failed
	# pairing). Save is an autoload; resolve it through the tree so
	# headless -s runs without autoloads never touch it.
	var save_node := get_node_or_null("/root/Save")
	if save_node != null and save_node.has_method("recover_pending_stake"):
		save_node.recover_pending_stake()
	# A failed search must not leave a stale queue row behind: the
	# next search upserts it (on_conflict=id -> UPDATE) and a stale
	# row is what 403'd the upsert before the policy fix. Best-effort
	# (fire-and-forget — the error is already being surfaced).
	if _p2p_my_id != "":
		var sb0 := _sb()
		if sb0 != null:
			sb0.queue_delete(_p2p_my_id)
	if _p2p_match_id != "" and _p2p_my_id != "":
		var sb11 := _sb()
		if sb11 != null:
			sb11.send_broadcast(P2PSignalling.bye_message(_p2p_my_id))
		# v8 dedupe: one expiry path — records the id in the dead
		# set too, so no later poll re-joins this row.
		expire_current_match_row()
	_clear_p2p()
	# R3: the match is over — a fresh match starts a fresh 20 s
	# budget (see _clear_p2p: it must NOT reset these, or a settle
	# migration would get a fresh budget too).
	_p2p_migrating = false
	_p2p_match_watchdog_elapsed = 0.0
	queue_failed.emit(message)

## Tear down every P2P object (mesh, connections, channel, flags).
## Does NOT emit anything — the caller decides the user-facing error.
func _clear_p2p() -> void:
	var old_mesh = _mesh
	if old_mesh != null:
		if old_mesh.peer_connected.is_connected(_on_p2p_peer_connected):
			old_mesh.peer_connected.disconnect(_on_p2p_peer_connected)
		if old_mesh.peer_disconnected.is_connected(_on_p2p_peer_disconnected):
			old_mesh.peer_disconnected.disconnect(_on_p2p_peer_disconnected)
		old_mesh.close()
		_mesh = null
		if multiplayer.multiplayer_peer == old_mesh:
			multiplayer.multiplayer_peer = null
	for pid in _p2p_conns.keys():
		var conn = _p2p_conns[pid]
		if conn != null:
			conn.close()
	_p2p_conns.clear()
	_p2p_pending_ice.clear()
	_p2p_remote_desc_set.clear()
	_p2p_offer_sdp.clear()
	_p2p_offer_peer_ids.clear()
	_p2p_my_ice.clear()
	_p2p_ice_types.clear() # R4: fresh candidate counts for the next match
	_p2p_answer_sdp.clear()
	_p2p_remote_offer_sdp.clear()
	_p2p_connected_peers.clear()
	_p2p_rpc_in_flight.clear() # round 4: no stale single-flight entry
	_p2p_all_connected = false
	_p2p_connect_elapsed = 0.0
	_p2p_offer_retry_accum = 0.0
	# v7 relay: a torn-down match is not a relay match any more —
	# the next match re-decides its transport in _begin_p2p_match.
	# (_force_relay_transport is a setting, not per-match state,
	# so it is deliberately NOT cleared here.)
	_relay_mode = false
	_relay_downgraded = false
	_p2p_watchdog_deadline = P2P_CONNECT_TIMEOUT
	_relay_helloed.clear()
	_relay_hello_accum = 0.0
	# v8 gate: the join-confirm state belongs to the torn-down match.
	_p2p_peer_joined.clear()
	_p2p_join_sent.clear()
	_relay_join_accum = 0.0
	_p2p_connected_elapsed = 0.0
	_p2p_peer_game_seen = false
	# R3: do NOT reset _p2p_match_watchdog_elapsed here, and do NOT
	# clear _p2p_migrating either. _clear_p2p runs on settle migration
	# too, and the watchdog is a MATCH-level 20 s budget (see
	# _begin_p2p_match, which resets it for a fresh match only and
	# consumes the flag). Resetting here gave every migration a fresh
	# 20 s — and clearing the flag made _begin_p2p_match reset the
	# budget even without this line — so a match that kept migrating
	# could stall on the VS screen forever with no toast. The flag
	# and the budget are reset where a match definitively ENDS:
	# _fail_p2p, cancel_p2p_search, stop_all_net (and join_match
	# clears a dead migration's flag on its failure returns).
	_p2p_match_id = ""
	_mode_mismatch_emitted = false
	_p2p_match_epoch = -1
	_p2p_players = []
	var sb12 := _sb()
	if sb12 != null:
		sb12.leave_match_channel()

func queue_up(player_name: String, level: int, table: int, stake: int = 0, mode: String = "2p", account_id: String = "", access_token: String = "") -> void:
	if _hosting:
		return # the host never queues — its entry is set by start_host
	if not _connected:
		queue_failed.emit("Not connected to the server yet.")
		return
	_send(queue_message(player_name, level, table, stake, mode, account_id, access_token))

## The queue message (pure, unit-tested). F13 Phase 2: the Supabase
## account_id + access token ride along ONLY when the player is signed
## in (both non-empty); otherwise they are omitted entirely — a
## verifying server then refuses the queue, an old / unverifying
## server plays exactly as before. The token is never logged.
static func queue_message(player_name: String, level: int, table: int, stake: int = 0, mode: String = "2p", account_id: String = "", access_token: String = "") -> Dictionary:
	var msg := {"type": "queue", "name": player_name, "level": level, "table": table, "stake": stake, "mode": mode,
		"board": Save.equipped_board, "puck": Save.equipped_puck,
		"striker": Save.equipped_striker,
		"avatar_id": Save.shared_avatar_id()}
	if account_id != "" and access_token != "":
		msg["account_id"] = account_id
		msg["access_token"] = access_token
	return msg

## v11 random matchmaking — the ONE clear entry point for the Play
## screen's "random" button (the UI worker calls Main.start_random_match,
## which ends up here): join the server queue to be paired with a
## random online player at the exact same stake (big-level
## paid-disc players both sides at high stake, ±2 / ±4 after
## 30 s below it — Dec 18 corrected rule) on the
## same stake band. Same as queue_up — the alias exists so the
## random-match intent reads as such at the call site.
func queue_random(player_name: String, level: int, table: int, stake: int = 0, mode: String = "2p", account_id: String = "", access_token: String = "") -> void:
	queue_up(player_name, level, table, stake, mode, account_id, access_token)

## Leave the matchmaking queue without dropping the connection, so
## the player can re-queue immediately (the server removes the entry;
## cancelling via disconnect_client also works and is what Main's
## search CANCEL does today).
func leave_queue() -> void:
	if _hosting or not _connected:
		return
	_send({"type": "leave_queue"})

## v11 lobby: tell the room this player is READY to start the match.
## Relayed by the server to every other player in the room.
func send_lobby_ready(seat: int) -> void:
	_send(OnlineLobby.ready_message(seat))

## v11 lobby: leave before the match starts. The server dissolves
## the room and the rest get `opponent_left`.
func send_lobby_leave() -> void:
	_send({"type": "lobby_leave"})

## Join an invite room (v7): after accepting a friend invite (or when
## the group is ready, for the inviter), both sides send this to the
## game server with the same group_id. The server starts the match when
## every expected player has joined. The inviter is seat 0; invitees
## take seats 1.. in join order. Requires a connection to the internet
## game server (not LAN hosting) — invite matches do not run over
## NEARBY; NEARBY is the direct challenge instead.
func join_invite_room(group_id: String, player_name: String, level: int, stake: int = 0, mode: String = "2p", table: int = 0, is_inviter: bool = false, account_id: String = "", access_token: String = "") -> void:
	if _hosting:
		queue_failed.emit("Invite matches need the game server — use NEARBY to play together on the same Wi-Fi.")
		return
	if not _connected:
		queue_failed.emit("Not connected to the game server yet — the server is not online. Play NEARBY together for now.")
		return
	_send(invite_join_message(group_id, player_name, level, stake, mode, table, is_inviter, account_id, access_token))

## The invite_join message (pure, unit-tested). F13 Phase 2: same
## account_id + access_token rule as queue_message — sent only when
## the player is signed in, never logged.
static func invite_join_message(group_id: String, player_name: String, level: int, stake: int, mode: String, table: int, is_inviter: bool, account_id: String = "", access_token: String = "") -> Dictionary:
	var msg := {"type": "invite_join", "group_id": group_id, "name": player_name,
		"level": level, "stake": maxi(0, stake), "mode": mode, "table": table,
		"is_inviter": is_inviter,
		"board": Save.equipped_board, "puck": Save.equipped_puck,
		"striker": Save.equipped_striker,
		"avatar_id": Save.shared_avatar_id()}
	if account_id != "" and access_token != "":
		msg["account_id"] = account_id
		msg["access_token"] = access_token
	return msg

func send_shot(data: Dictionary) -> void:
	data["type"] = "shot"
	_send(data)

func send_state(data: Dictionary) -> void:
	data["type"] = "state"
	_send(data)

## v8.5: broadcast the local player's live aim (striker position +
## aim direction/power) while aiming/sliding on their turn. The peer
## renders it on the far side; best-effort, never sequenced.
func send_aim(data: Dictionary) -> void:
	data["type"] = "aim"
	_send(data)

## v10-social: send one quick-chat line to the opponent(s).
## Display-only — the receiver renders a speech bubble and nothing
## else. Only an allowed line/symbol is ever transmitted (anything
## else sends nothing); the caller (MatchScreen) rate-limits sends
## to one per QuickChat.CHAT_SEND_INTERVAL_MS.
func send_chat(text: String) -> void:
	if not QuickChat.is_allowed_chat(text):
		return
	_send({"type": "chat", "text": text})

## v10-social: the opponent's Supabase account id in a 2-player P2P
## match (the other seat in _p2p_players), or "" when there is none
## (no match, 4-player doubles, LAN, bot — the Winner screen's
## add-friend badge needs a single identifiable online opponent).
func opponent_account_id() -> String:
	if _p2p_players.size() != 2 or _p2p_my_id == "":
		return ""
	for p in _p2p_players:
		var pid := String(p.get("id", ""))
		if pid != "" and pid != _p2p_my_id:
			return pid
	return ""

func send_forfeit() -> void:
	_send({"type": "forfeit"})

## F13 Phase 2 (v11): report this match's outcome to the server at
## match end ("win" / "loss" / "draw"). The server settles only when
## both sides' reports agree; an invalid outcome sends nothing.
## No-op offline / in LAN host mode the host never sees it (LAN has
## no settlement — local Stakes math applies, as before).
func send_result(outcome: String) -> void:
	var msg := Settlement.result_message(outcome)
	if msg.is_empty():
		return
	_send(msg)

## v8.4: the authority's ONE result decision for a forfeit/timeout
## (and, for rules wins, the authoritative copy of the shared win).
## {type:"auth_result", winner:int, reason:String, seq:int,
## board_score:int}. The peer renders from this, never from its own
## timeout counters — the Dec 2 mirrored win was two phones each
## computing winner = local_seat from their own unsynced counters.
func send_authoritative_result(winner: int, reason: String, seq: int, board_score: int = -1) -> void:
	_send({"type": "auth_result", "winner": winner, "reason": reason,
		"seq": seq, "board_score": board_score})

## v8.4: the peer's ack of an authoritative result (seq-matched).
## The authority re-sends the result until this arrives.
func send_result_ack(seq: int) -> void:
	_send({"type": "result_ack", "seq": seq})

## v8.4: the authority's turn broadcast {type:"turn", turn:int,
## time_left:float, time_max:float, seq:int, reason:String}.
## The non-authority applies the turn ONLY from this (and from a
## newer sequenced state snapshot) — it never advances the turn
## on its own timer.
func send_turn(data: Dictionary) -> void:
	data["type"] = "turn"
	_send(data)

## v8.4: ask the peer (authority/shooter) for a fresh state snapshot
## — sent when a shot arrived on a turn mismatch and was QUEUED
## instead of dropped. The peer answers with send_state().
func send_resync_request() -> void:
	_send({"type": "resync_request"})

func _send(data: Dictionary) -> void:
	# v8.4 diagnostics/test seam: the last message handed to the
	# transport, whatever the transport did with it (mesh, relay,
	# or nowhere — headless tests have no transport, so the send
	# still lands here and is observable).
	last_sent = data.duplicate()
	# v7 relay: no mesh and no ENet peer — the match plays over the
	# Broadcast channel _begin_p2p_match already joined. Each message
	# is wrapped as a "game" message on that channel and unwrapped by
	# the peer into _handle_remote_message — the same signals fire as
	# on the mesh path. Best-effort (send_broadcast is false with no
	# channel/socket); a message is all-or-nothing, never half-sent.
	if _relay_mode:
		var sbr := _sb()
		if sbr != null and _p2p_match_id != "":
			sbr.send_broadcast(P2PSignalling.game_message(_p2p_my_id, data))
		return
	if _peer == null and _mesh == null:
		return
	if _hosting:
		# Host mode: this phone IS the server — send straight to the
		# matched partner (never rpc_id(1), which would target itself).
		if _host_partner > 0:
			rpc_id(_host_partner, "_relay", JSON.stringify(data))
		return
	if _mesh != null:
		# v11 P2P: no server — address the peer(s) directly. 2p: the
		# one opponent (seat+1). 4p: every other peer in the mesh.
		# The _relay RPC is transport-agnostic, so nothing else changes.
		for pid in _p2p_opponent_peer_ids():
			rpc_id(pid, "_relay", JSON.stringify(data))
		return
	if _peer.get_connection_status() != ENetMultiplayerPeer.CONNECTION_CONNECTED:
		return
	# Server is peer id 1. The server relays to the opponent by calling
	# _relay on the opponent's /root/Net node.
	rpc_id(1, "_relay", JSON.stringify(data))

@rpc("any_peer", "reliable")
func _relay(payload: String) -> void:
	# Runs on the receiving client when the server relays a message.
	var data: Dictionary = JSON.parse_string(payload)
	if data.is_empty():
		return
	if _hosting:
		_relay_as_host(data)
		return
	# Mesh peer ids are seat+1, so the sender's seat is id-1.
	_handle_remote_message(data, multiplayer.get_remote_sender_id() - 1)

## One gameplay message from a peer, on EITHER transport: the mesh
## RPC (_relay above, sender seat from the mesh peer id) or the
## Broadcast relay (_on_p2p_signal "game", sender seat from the
## message's "from" user id). v7 fix: "forfeit", "result" and
## "lobby_leave" used to be silently DROPPED here (no case matched)
## — an opponent's forfeit never reached the other side, so their
## game never ended, and neither side ever saw the other's
## end-of-match report. "forfeit" now raises opponent_left exactly
## like the LAN host path does; "result" emits result_received
## (P2P settlement itself stays local — there is no server to settle
## the pot — but the report must arrive, and tests prove it does).
func _handle_remote_message(data: Dictionary, sender_seat: int = -1) -> void:
	# v8.4: stamp the sender's seat so MatchScreen's per-sender
	# sequence dedupe can tell one peer's seq 3 from another's.
	if sender_seat >= 0:
		data["from_seat"] = sender_seat
	# Jan 1: any real gameplay message proves the peer's board is
	# up — the join-heal grace re-sends can stop.
	if String(data.get("type", "")) in ["shot", "state", "turn", "chat", "aim"]:
		_p2p_peer_game_seen = true
	match String(data.get("type", "")):
		"matched":
			matched.emit(data)
		"join":
			# v10 Disc Pool mode guard: a peer whose game mode
			# differs from mine never counts as joined — no board,
			# no matched. The mismatch fires once (join is re-sent
			# every 2 s); Main refuses the match like an unequal
			# stake. Missing game_mode = an older build, Classic.
			var peer_mode := String(data.get("game_mode", "classic"))
			if peer_mode != expected_game_mode:
				if not _mode_mismatch_emitted:
					_mode_mismatch_emitted = true
					mode_mismatch.emit(peer_mode, _p2p_match_id)
				return
			# v8 both-joined gate: the peer heard my hello and
			# confirms it joined this match (mesh RPC or relay
			# "game" wrap — both land here). The board opens only
			# when every expected peer has joined (see
			# _p2p_check_both_joined).
			if sender_seat >= 0:
				# Dec 21: a join tagged relay downgrades a mesh
				# phone (the sender is on the Broadcast relay).
				if String(data.get("transport", "")) == "relay" and not _relay_mode:
					_downgrade_to_relay("peer join transport=relay")
					_relay_helloed[sender_seat + 1] = true
				_p2p_peer_joined[sender_seat + 1] = true
				# Dec 16 night: remember the sender's bought set on
				# the roster before `matched` is built from it.
				for i in range(_p2p_players.size()):
					if int(_p2p_players[i].get("seat", -1)) == sender_seat:
						_p2p_players[i]["board"] = String(data.get("board", ""))
						_p2p_players[i]["puck"] = String(data.get("puck", ""))
						_p2p_players[i]["striker"] = String(data.get("striker", ""))
						_p2p_players[i]["avatar_id"] = String(data.get("avatar_id", ""))
				_p2p_check_both_joined()
			# Jan 1 heal: a join arriving after MY board opened means
			# the peer may still be on VS (my earlier join was lost).
			# Answer with a fresh join (+hello on relay) at once
			# instead of waiting for the grace re-send tick.
			if _p2p_all_connected and not _p2p_peer_game_seen:
				if _relay_mode:
					_send_relay_hello()
				_send(_join_message())
		"lobby_ready":
			lobby_ready_received.emit(data)
		"lobby_leave":
			opponent_left.emit()
		"shot":
			shot_received.emit(data)
		"state":
			state_received.emit(data)
		"aim":
			aim_received.emit(data)
		"chat":
			# v10-social: display-only. Only an allowed line/symbol
			# is ever rendered — free text from a peer is dropped
			# here, before any signal fires, so it can never reach
			# the board or any game-state code.
			if QuickChat.is_allowed_chat(String(data.get("text", ""))):
				chat_received.emit(data)
		"forfeit":
			last_opponent_left_seat = sender_seat
			opponent_left.emit()
		"result":
			result_received.emit(data)
		"auth_result":
			# v8.4: the authority's result decision — MatchScreen
			# applies it (Main forwards it there).
			auth_result_received.emit(data)
		"result_ack":
			result_ack_received.emit(data)
		"turn":
			turn_received.emit(data)
		"resync_request":
			resync_requested.emit(data)
		"opponent_left":
			last_opponent_left_seat = int(data.get("seat", -1))
			opponent_left.emit()
		"settlement":
			# F13 Phase 2: the server's authoritative payout. Main
			# forwards it to the match screen; a settlement for a
			# match that already ended is ignored there.
			settlement_received.emit(data)
		"invite_failed":
			queue_failed.emit(String(data.get("error", "The invite match could not start.")))
		"error":
			queue_failed.emit(String(data.get("message", "Server error")))

## Tears down EVERYTHING: client peer, host server, beacon, discovery.
## Called by disconnect_client() and by start_host()/connect_to_server()
## before they take over the peer.
func stop_all_net() -> void:
	stop_discovery()
	_beacon = null
	_hosting = false
	_host_partner = -1
	_host_entry = {}
	# v11 P2P: a disconnect also ends any P2P search/match (mesh,
	# connections, Broadcast channel) and any invite discovery. The
	# queue row is deleted by cancel_p2p_search() (Main CANCEL);
	# stop_all_net only clears the local objects so
	# start_host/connect_to_server can take over.
	_p2p_searching = false
	_p2p_invite_searching = false
	_discovery_active = false
	_discovery_group_id = ""
	_discovery_mode = ""
	_p2p_failed = false
	_clear_p2p()
	# R3: torn down — same fresh-budget reset as _fail_p2p.
	_p2p_migrating = false
	_p2p_match_watchdog_elapsed = 0.0
	if _peer:
		_peer.close()
		_peer = null
	multiplayer.multiplayer_peer = null
	_connected = false

func disconnect_client() -> void:
	stop_all_net()
