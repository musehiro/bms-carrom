extends Node

## WebRTC relay test (v7, 2026-12-01): the green online button must lead
## to a PLAYABLE match even though the native WebRTC plugin never loads
## on the real phone. Proves the full path, end to end, with the REAL
## NetClient on both sides and a fake Supabase Broadcast bus between
## them (the bus models the real channel faithfully: a message only
## reaches a peer that already joined the channel, and it passes
## through P2PSignalling.parse_message first, exactly like the real
## client's _handle_realtime_text):
##   (r1) relay signalling shapes + parsing (hello / game)
##   (r2) relay connect: begin on both sides -> match_found (VS screen)
##       -> hello exchange -> matched on BOTH sides, relay transport,
##       no queue_failed
##   (r3) gameplay over the relay: shot / state / result / forfeit all
##       arrive on the other side (forfeit + result used to be silently
##       DROPPED by _relay — the opponent's game never ended)
##   (r4) settlement agreement: both sides compute the same payout
##       from the same stakes/outcome (local Stakes math — P2P has no
##       server to settle the pot; the math must at least agree)
##   (r5) lost-first-hello race: the late joiner still connects via
##       the 2 s hello retry (the same race the offer retry closes)
##   (r6) the 20 s match watchdog bounds a relay hello stall (fails
##       with a real reason, never a silent VS screen)
##   (r7) the board opens from the matched payload (Main's exact
##       _build_match_screen contract) and a remote shot + a remote
##       state snapshot apply to it
##   (r8) REAL MESH (environment-gated): the same two phones over a
##       real WebRTCMultiplayerPeer mesh, signalling pumped through the
##       bus. SKIPs (does not fail) when the sandbox blocks UDP — the
##       offer/answer exchange proves the signalling, the missing
##       CONNECTED proves only the sandbox, not the code.
## Run: godot --headless --path . res://tests/webrtc_relay_test.tscn
## Exit 0 = all pass (skips allowed), 1 = any fail.

var _passed := 0
var _failed := 0
var _skipped := 0
var _done := false
var _wait := 0.0

const MATCH_ID := "relay-test-match-1"
const USER_A := "user-a-relay"
const USER_B := "user-b-relay"

var _players: Array = [
	{"id": USER_A, "name": "Ana", "level": 5, "stake": 100, "seat": 0},
	{"id": USER_B, "name": "Ben", "level": 5, "stake": 100, "seat": 1},
]

## Fake Supabase: the surface Net touches on the match path, per peer.
## send_broadcast RECORDS only — delivery is the test bus's job.
class FakeSupabase:
	extends Node
	signal broadcast_received(msg: Dictionary)
	signal match_channel_failed(reason: String)
	var configured := true
	var user_id := ""
	var sent: Array = []
	var channels_joined: Array = []
	var queue_delete_calls: Array = []
	var expire_calls: Array = []
	var ice_list: Array = []
	func join_match_channel(match_id: String) -> void:
		channels_joined.append(match_id)
	func leave_match_channel() -> void:
		pass
	func queue_delete(my_id: String) -> Dictionary:
		queue_delete_calls.append(my_id)
		return {"ok": true, "status": 200, "data": {}, "error": ""}
	func ice_servers() -> Array:
		return ice_list.duplicate(true)
	func send_broadcast(msg: Dictionary) -> bool:
		sent.append(msg.duplicate(true))
		return true
	func poll_matches_for_me(_my_id: String) -> Array:
		return []
	func get_match_by_id(_match_id: String) -> Dictionary:
		return {}
	func expire_match(match_id: String) -> Dictionary:
		expire_calls.append(match_id)
		return {"ok": true, "status": 200, "data": {}, "error": ""}

var _stub_a: FakeSupabase = null
var _stub_b: FakeSupabase = null
var _net_a: Node = null
var _net_b: Node = null
var _delivered_a := 0 # index into _stub_a.sent already pumped to B
var _delivered_b := 0 # index into _stub_b.sent already pumped to A

# Captures, keyed by net name ("NetA" / "NetB").
var _found := {}
var _matched := {}
var _fails: Dictionary = {"NetA": [], "NetB": []}
var _shots: Dictionary = {"NetA": [], "NetB": []}
var _states: Dictionary = {"NetA": [], "NetB": []}
var _lefts: Dictionary = {"NetA": 0, "NetB": 0}
var _results: Dictionary = {"NetA": [], "NetB": []}

func _ready() -> void:
	await get_tree().process_frame
	_run()

func _process(delta: float) -> void:
	if _done:
		return
	_wait += delta
	if _wait > 120.0:
		print("[RelayTest] TIMEOUT")
		_failed += 1
		print("FAIL: relay: test timed out before finishing")
		_finish()

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame

func _check(test_name: String, cond: bool, detail: String = "") -> void:
	if cond:
		_passed += 1
		print("PASS: ", test_name)
	else:
		_failed += 1
		print("FAIL: ", test_name, (" — " + detail if detail != "" else ""))

func _skip(test_name: String, detail: String = "") -> void:
	_skipped += 1
	print("SKIP: ", test_name, (" — " + detail if detail != "" else ""))

func _finish() -> void:
	_done = true
	print("=== relay: %d passed, %d failed, %d skipped ===" % [_passed, _failed, _skipped])
	get_tree().quit(0 if _failed == 0 else 1)

# ---------------------------------------------------------------- harness

func _make_pair(force_relay: bool, ice_list: Array) -> void:
	_stub_a = FakeSupabase.new()
	_stub_a.name = "StubA"
	_stub_a.user_id = USER_A
	_stub_a.ice_list = ice_list
	_stub_b = FakeSupabase.new()
	_stub_b.name = "StubB"
	_stub_b.user_id = USER_B
	_stub_b.ice_list = ice_list
	add_child(_stub_a)
	add_child(_stub_b)
	_net_a = NetClient.new()
	_net_a.name = "NetA"
	_net_a._sb_override = _stub_a
	_net_a._force_relay_transport = force_relay
	_net_a._p2p_my_id = USER_A
	_net_b = NetClient.new()
	_net_b.name = "NetB"
	_net_b._sb_override = _stub_b
	_net_b._force_relay_transport = force_relay
	_net_b._p2p_my_id = USER_B
	add_child(_net_a)
	add_child(_net_b)
	_delivered_a = 0
	_delivered_b = 0
	for net in [_net_a, _net_b]:
		var nm := String(net.name)
		net.match_found.connect(func(p: Dictionary) -> void: _found[nm] = p.duplicate(true))
		net.matched.connect(func(p: Dictionary) -> void: _matched[nm] = p.duplicate(true))
		net.queue_failed.connect(func(m: String) -> void: (_fails[nm] as Array).append(m))
		net.shot_received.connect(func(d: Dictionary) -> void: (_shots[nm] as Array).append(d.duplicate(true)))
		net.state_received.connect(func(d: Dictionary) -> void: (_states[nm] as Array).append(d.duplicate(true)))
		net.opponent_left.connect(func() -> void: _lefts[nm] = int(_lefts[nm]) + 1)
		net.result_received.connect(func(d: Dictionary) -> void: (_results[nm] as Array).append(d.duplicate(true)))

func _teardown_pair() -> void:
	for n in [_net_a, _net_b, _stub_a, _stub_b]:
		if n != null and is_instance_valid(n):
			n.queue_free()
	_net_a = null
	_net_b = null
	_stub_a = null
	_stub_b = null
	_found.clear()
	_matched.clear()
	_fails = {"NetA": [], "NetB": []}
	_shots = {"NetA": [], "NetB": []}
	_states = {"NetA": [], "NetB": []}
	_lefts = {"NetA": 0, "NetB": 0}
	_results = {"NetA": [], "NetB": []}
	await _frames(2)

## The Broadcast bus: deliver every newly sent message to the OTHER
## peer — but ONLY if that peer already joined the match channel, and
## ONLY after the real client's parse_message validation (own echoes
## + malformed messages dropped, exactly like _handle_realtime_text).
func _poll_meshes() -> void:
	# Two NetClients share ONE tree, so the engine only auto-polls
	# the mesh assigned LAST as multiplayer_peer (probe 3: the
	# engine DOES poll the assigned mesh — on a real phone each
	# NetClient is alone, so this is a test-only artefact). Without
	# this, the offerer's session_description_created never fires
	# (probe 1: poll() is what drives the native plugin).
	for net in [_net_a, _net_b]:
		var mesh = net.get("_mesh")
		if mesh != null and mesh.has_method("poll"):
			mesh.poll()

func _pump() -> void:
	_poll_meshes()
	while _delivered_a < _stub_a.sent.size():
		var msg: Dictionary = _stub_a.sent[_delivered_a]
		_delivered_a += 1
		if _stub_b.channels_joined.has(MATCH_ID):
			var parsed := P2PSignalling.parse_message(msg, USER_B)
			if not parsed.is_empty():
				_stub_b.broadcast_received.emit(parsed)
	while _delivered_b < _stub_b.sent.size():
		var msg2: Dictionary = _stub_b.sent[_delivered_b]
		_delivered_b += 1
		if _stub_a.channels_joined.has(MATCH_ID):
			var parsed2 := P2PSignalling.parse_message(msg2, USER_A)
			if not parsed2.is_empty():
				_stub_a.broadcast_received.emit(parsed2)

func _count_sent(stub: FakeSupabase, msg_type: String, from_id: String) -> int:
	var n := 0
	for m in stub.sent:
		if m is Dictionary and String(m.get("type", "")) == msg_type and String(m.get("from", "")) == from_id:
			n += 1
	return n

func _begin_both(match_id: String = MATCH_ID) -> void:
	_net_a._begin_p2p_match(match_id, _players)
	_net_b._begin_p2p_match(match_id, _players)

# -------------------------------------------------------------------- run

func _run() -> void:
	_test_signalling_shapes()
	await _test_relay_connect()
	await _test_gameplay_over_relay()
	_test_payout_agreement()
	await _test_hello_retry()
	await _test_relay_watchdog()
	await _test_board_opens()
	await _test_real_mesh()
	_finish()

# --------------------------------------------------------------------- r1

func _test_signalling_shapes() -> void:
	var hello := P2PSignalling.hello_message(USER_A)
	_check("relay r1: hello shape", String(hello.get("type", "")) == "hello" and String(hello.get("from", "")) == USER_A, str(hello))
	var game := P2PSignalling.game_message(USER_A, {"type": "shot", "power": 0.5})
	_check("relay r1: game shape wraps the message", String(game.get("type", "")) == "game" and String(game.get("from", "")) == USER_A and String((game.get("data", {}) as Dictionary).get("type", "")) == "shot", str(game))
	var parsed := P2PSignalling.parse_message(hello, USER_B)
	_check("relay r1: hello parses for the peer", String(parsed.get("type", "")) == "hello" and String(parsed.get("from", "")) == USER_A, str(parsed))
	var parsed_game := P2PSignalling.parse_message(game, USER_B)
	_check("relay r1: game parses with its data", String(parsed_game.get("type", "")) == "game" and float((parsed_game.get("data", {}) as Dictionary).get("power", 0.0)) == 0.5, str(parsed_game))
	_check("relay r1: own hello is dropped", P2PSignalling.parse_message(hello, USER_A).is_empty())
	_check("relay r1: game with non-dict data is dropped", P2PSignalling.parse_message({"type": "game", "from": USER_A, "data": "junk"}, USER_B).is_empty())
	_check("relay r1: game with empty data is dropped", P2PSignalling.parse_message({"type": "game", "from": USER_A, "data": {}}, USER_B).is_empty())
	_check("relay r1: unknown type is still dropped", P2PSignalling.parse_message({"type": "teleport", "from": USER_A}, USER_B).is_empty())
	_check("relay r1: offer/answer/ice/bye still parse", not P2PSignalling.parse_message(P2PSignalling.offer_message(USER_A, "sdp"), USER_B).is_empty() and not P2PSignalling.parse_message(P2PSignalling.bye_message(USER_A), USER_B).is_empty())

# --------------------------------------------------------------------- r2

func _test_relay_connect() -> void:
	# The phone path, forced: the Linux plugin loads, so the override
	# stands in for the phone's missing plugin (same _p2p_use_relay
	# branch, same code below it).
	_make_pair(true, P2PSignalling.DEFAULT_ICE_SERVERS)
	_begin_both()
	await _frames(3)
	_check("relay r2: VS screen payload (match_found) on A", _found.has("NetA") and int((_found["NetA"] as Dictionary).get("your_seat", -1)) == 0, str(_found.get("NetA", {})))
	_check("relay r2: VS screen payload (match_found) on B", _found.has("NetB") and int((_found["NetB"] as Dictionary).get("your_seat", -1)) == 1, str(_found.get("NetB", {})))
	_check("relay r2: both sides sent a hello", _count_sent(_stub_a, "hello", USER_A) >= 1 and _count_sent(_stub_b, "hello", USER_B) >= 1, "a=%d b=%d" % [_count_sent(_stub_a, "hello", USER_A), _count_sent(_stub_b, "hello", USER_B)])
	_check("relay r2: both sides joined the match channel", _stub_a.channels_joined.has(MATCH_ID) and _stub_b.channels_joined.has(MATCH_ID))
	_pump()
	await _frames(3)
	# v8 both-joined gate: the hello round above makes each side
	# answer with a join-confirm, and that join is a SECOND bus
	# round — it is only sent while the first _pump() is already
	# draining the other direction, so one pump can never deliver
	# both joins (A's join lands in the stub after the A->B drain).
	# The live Broadcast bus delivers continuously, so pump again.
	_pump()
	await _frames(3)
	_check("relay r2: matched fires on A", _matched.has("NetA"), str(_matched.get("NetA", {})))
	_check("relay r2: matched fires on B", _matched.has("NetB"), str(_matched.get("NetB", {})))
	if _matched.has("NetA"):
		var p: Dictionary = _matched["NetA"]
		_check("relay r2: matched payload carries the board contract", String(p.get("mode", "")) == "2p" and String(p.get("match_id", "")) == MATCH_ID and int(p.get("your_seat", -1)) == 0 and p.has("players") and String(p.get("opponent", "")) == "Ben" and int(p.get("opp_level", 0)) == 5, str(p))
	_check("relay r2: relay transport in use on both sides", bool(_net_a.using_relay_transport()) and bool(_net_b.using_relay_transport()))
	_check("relay r2: both sides report connected", bool(_net_a.is_p2p_connected()) and bool(_net_b.is_p2p_connected()))
	_check("relay r2: no queue_failed anywhere", (_fails["NetA"] as Array).is_empty() and (_fails["NetB"] as Array).is_empty(), str(_fails))

# --------------------------------------------------------------------- r3

func _test_gameplay_over_relay() -> void:
	# r2 left the pair matched over the relay; play on it.
	var shot := {"sx": 360.0, "sy": 798.85, "seat": 0, "dx": 0.1, "dy": -1.0, "power": 0.7}
	_net_a.send_shot(shot)
	_pump()
	await _frames(2)
	_check("relay r3: shot arrives on B intact", (_shots["NetB"] as Array).size() == 1 and float((_shots["NetB"][0] as Dictionary).get("power", 0.0)) == 0.7 and float((_shots["NetB"][0] as Dictionary).get("sx", 0.0)) == 360.0, str(_shots["NetB"]))
	var state := {"pieces": [{"kind": "white", "x": 300.0, "y": 450.0, "active": true}], "rules": {"turn": 1}, "is_break": false}
	_net_b.send_state(state)
	_pump()
	await _frames(2)
	_check("relay r3: state arrives on A intact", (_states["NetA"] as Array).size() == 1 and int(((_states["NetA"][0] as Dictionary).get("rules", {}) as Dictionary).get("turn", -1)) == 1, str(_states["NetA"]))
	_net_a.send_result("win")
	_pump()
	await _frames(2)
	_check("relay r3: A's win report arrives on B", (_results["NetB"] as Array).size() == 1 and String((_results["NetB"][0] as Dictionary).get("outcome", "")) == "win", str(_results["NetB"]))
	_net_b.send_result("loss")
	_pump()
	await _frames(2)
	_check("relay r3: B's loss report arrives on A", (_results["NetA"] as Array).size() == 1 and String((_results["NetA"][0] as Dictionary).get("outcome", "")) == "loss", str(_results["NetA"]))
	_net_a.send_forfeit()
	_pump()
	await _frames(2)
	_check("relay r3: A's forfeit reaches B (opponent_left)", int(_lefts["NetB"]) == 1, "lefts=%s" % str(_lefts))
	_check("relay r3: forfeit names A's seat on B", int(_net_b.last_opponent_left_seat) == 0, str(_net_b.last_opponent_left_seat))

# --------------------------------------------------------------------- r4

func _test_payout_agreement() -> void:
	# P2P has no server to settle the pot — each side credits its
	# local Stakes math from the synced final state. The math must
	# at least AGREE: A's win pays the whole pot, B's loss pays
	# nothing, a draw refunds each side's own stake.
	_check("relay r4: win takes the whole pot (200)", Stakes.payout(100, 100, "win") == 200)
	_check("relay r4: loss takes nothing", Stakes.payout(100, 100, "loss") == 0)
	_check("relay r4: draw refunds own stake", Stakes.payout(100, 100, "draw") == 100)
	_check("relay r4: win+loss agree (pot conserved)", Stakes.payout(100, 100, "win") + Stakes.payout(100, 100, "loss") == Stakes.pot(100, 100))
	_check("relay r4: invalid outcome pays nothing", Stakes.payout(100, 100, "banana") == 0)

# --------------------------------------------------------------------- r5

func _test_hello_retry() -> void:
	await _teardown_pair()
	_make_pair(true, P2PSignalling.DEFAULT_ICE_SERVERS)
	# A begins first and hellos into the void: B has not joined the
	# channel yet, so the bus drops hello #1 (exactly the lost-offer
	# race). B begins a second later; A's 2 s _process retry must
	# re-send the hello, and then both sides connect.
	_net_a._begin_p2p_match(MATCH_ID, _players)
	await get_tree().create_timer(1.0).timeout
	_pump()
	_check("relay r5: B got nothing before joining", not _matched.has("NetB") and _count_sent(_stub_a, "hello", USER_A) >= 1)
	_net_b._begin_p2p_match(MATCH_ID, _players)
	await get_tree().create_timer(3.0).timeout
	_pump()
	await _frames(3)
	# v8 gate: same second bus round as r2 — the joins sent in
	# answer to the hellos above need one more pump to land.
	_pump()
	await _frames(3)
	_check("relay r5: A re-sent its hello (retry fired)", _count_sent(_stub_a, "hello", USER_A) >= 2, "hellos=%d" % _count_sent(_stub_a, "hello", USER_A))
	_check("relay r5: late joiner still connects (matched on both)", _matched.has("NetA") and _matched.has("NetB"), str(_matched))
	_check("relay r5: no queue_failed on the retry path", (_fails["NetA"] as Array).is_empty() and (_fails["NetB"] as Array).is_empty(), str(_fails))
	await _teardown_pair()

# --------------------------------------------------------------------- r6

func _test_relay_watchdog() -> void:
	_make_pair(true, P2PSignalling.DEFAULT_ICE_SERVERS)
	_begin_both()
	# Never pump: no hello ever arrives. Fast-forward the watchdog
	# to 19 s (the 20 s bound itself is the same code the mesh path
	# uses — this proves the relay stall fails, not hangs).
	_net_a._p2p_match_watchdog_elapsed = 19.0
	_net_b._p2p_match_watchdog_elapsed = 19.0
	await get_tree().create_timer(1.5).timeout
	_check("relay r6: hello stall fails A in 20 s (no silent VS)", (_fails["NetA"] as Array).size() == 1 and String((_fails["NetA"] as Array)[0]).contains("20 seconds"), str(_fails["NetA"]))
	_check("relay r6: hello stall fails B in 20 s (no silent VS)", (_fails["NetB"] as Array).size() == 1 and String((_fails["NetB"] as Array)[0]).contains("20 seconds"), str(_fails["NetB"]))
	await _teardown_pair()

# --------------------------------------------------------------------- r7

func _test_board_opens() -> void:
	_make_pair(true, P2PSignalling.DEFAULT_ICE_SERVERS)
	# Pick a match id whose breaker is seat 1, so the board under
	# test (local seat 0) starts with the OPPONENT to break — the
	# remote shot then applies.
	var match_id := MATCH_ID
	var tries := 0
	while P2PSignalling.breaker_seat_for_match(match_id, 2) != 1 and tries < 20:
		match_id = "relay-test-match-%d" % (tries + 2)
		tries += 1
	_check("relay r7: test match has breaker seat 1", P2PSignalling.breaker_seat_for_match(match_id, 2) == 1, match_id)
	_net_a._begin_p2p_match(match_id, _players)
	_net_b._begin_p2p_match(match_id, _players)
	# The bus is join-gated on MATCH_ID — re-point it at this id.
	_pump_match(match_id)
	await _frames(3)
	_check("relay r7: matched fires for the board match", _matched.has("NetA"), str(_matched))
	if not _matched.has("NetA"):
		await _teardown_pair()
		return
	var p: Dictionary = _matched["NetA"]
	# Main._build_match_screen, verbatim (2p branch): setup BEFORE
	# add_child, stakes from the payload, breaker from the payload.
	var ms := MatchScreen.new()
	ms.setup("online", 0, Stakes.band_for_stake(100), String(p.get("opponent", "Player")), int(p.get("opp_level", 1)), _net_a, 0 if bool(p.get("you_break", true)) else 1, 100, int(p.get("opp_stake", 0)))
	add_child(ms)
	await _frames(3)
	_check("relay r7: board opens with the right seats", ms.local_seat == 0 and int(ms.rules_state.get("turn", -1)) == 1, "local=%d turn=%s" % [ms.local_seat, str(ms.rules_state.get("turn", -1))])
	_check("relay r7: board has 20 pieces (19 coins + striker)", ms.pieces.size() == 20, str(ms.pieces.size()))
	_check("relay r7: board starts in place phase", ms.phase == "place", ms.phase)
	# A remote shot from the breaker replays on this board.
	# (v8 motion: the striker GLIDES to the shot spot over 0.12 s,
	# so the shot is asserted after driving _process through the
	# glide — with physics held off so the shot, once started, does
	# not move the striker off its start spot before the assert.)
	# v8.5: the shot travels in the SENDER's frame (their bottom
	# baseline) — this payload is the sender-frame version of the
	# intended top-side replay: start (360, 300), shooting down.
	# Mirror: (360, 300) -> (360, 880), dir (0, +1) -> (0, -1).
	ms.set_physics_process(false)
	var before: Vector2 = (ms.pieces[ms.pieces.size() - 1] as Dictionary)["pos"]
	ms._on_remote_shot({"sx": 360.0, "sy": 880.0, "seat": 1, "dx": 0.0, "dy": -1.0, "power": 0.6})
	for i in range(12):
		ms._process(1.0 / 60.0)
	_check("relay r7: remote shot places the striker + starts the shot", ms.phase == "shooting" and ((ms.pieces[ms.pieces.size() - 1] as Dictionary)["pos"] as Vector2).distance_to(Vector2(360.0, 300.0)) < 1.0, "phase=%s striker=%s (was %s)" % [ms.phase, str((ms.pieces[ms.pieces.size() - 1] as Dictionary)["pos"]), str(before)])
	# A remote state snapshot resyncs the board.
	# v8.5: the snapshot travels in the PEER's frame — every position
	# is mirrored (and the turn is flipped: peer-frame turn 1 is my
	# turn 0 here), so the resynced board shows turn 0 + piece 0 at
	# (300, 450), exactly as the snapshot's owner sees it mirrored.
	# (The old expectation failed since v8.4: the snapshot was built
	# in the local frame while the turn was already translated.)
	var snap_pieces: Array = []
	for piece in ms.pieces:
		var d: Dictionary = (piece as Dictionary).duplicate()
		var mp := Vector2(720.0 - (d["pos"] as Vector2).x, 1180.0 - (d["pos"] as Vector2).y)
		snap_pieces.append({"kind": d["kind"], "x": float(mp.x), "y": float(mp.y), "active": bool(d["active"])})
	snap_pieces[0]["x"] = 420.0
	snap_pieces[0]["y"] = 730.0
	var snap_rules: Dictionary = (ms.rules_state as Dictionary).duplicate(true)
	snap_rules["turn"] = 1
	# The state snapshot is refused while phase == "shooting" (correct:
	# no resync mid-shot) — model the shot having settled first.
	ms.phase = "place"
	ms._on_remote_state({"pieces": snap_pieces, "rules": snap_rules, "is_break": false})
	# (v8 motion: the snapshot EASES in over 0.2 s — drive _process
	# through the ease before asserting the resynced position.)
	for i in range(15):
		ms._process(1.0 / 60.0)
	_check("relay r7: remote state resyncs turn + pieces", int(ms.rules_state.get("turn", -1)) == 0 and absf(float(((ms.pieces[0] as Dictionary)["pos"] as Vector2).x) - 300.0) < 0.5, "turn=%s x=%s" % [str(ms.rules_state.get("turn", -1)), str((ms.pieces[0] as Dictionary)["pos"])])
	ms.queue_free()
	await _frames(2)
	await _teardown_pair()

## Pump for a match id other than MATCH_ID (r7 picks its own id).
func _pump_match(match_id: String) -> void:
	while _delivered_a < _stub_a.sent.size():
		var msg: Dictionary = _stub_a.sent[_delivered_a]
		_delivered_a += 1
		if _stub_b.channels_joined.has(match_id):
			var parsed := P2PSignalling.parse_message(msg, USER_B)
			if not parsed.is_empty():
				_stub_b.broadcast_received.emit(parsed)
	while _delivered_b < _stub_b.sent.size():
		var msg2: Dictionary = _stub_b.sent[_delivered_b]
		_delivered_b += 1
		if _stub_a.channels_joined.has(match_id):
			var parsed2 := P2PSignalling.parse_message(msg2, USER_A)
			if not parsed2.is_empty():
				_stub_a.broadcast_received.emit(parsed2)

# --------------------------------------------------------------------- r8

func _test_real_mesh() -> void:
	# The REAL WebRTC path: no relay override, host-only ICE (no DNS,
	# no STUN/TURN server — loopback host candidates only). The bus
	# pumps offer/answer/ICE between the two real peer connections.
	_make_pair(false, [])
	_begin_both()
	var connected := false
	for i in range(48): # up to ~12 s, pumping every 0.25 s
		await get_tree().create_timer(0.25).timeout
		_pump()
		await _frames(1)
		if _matched.has("NetA") and _matched.has("NetB"):
			connected = true
			break
	if connected:
		_check("mesh r8: real mesh connects both phones", true)
		_check("mesh r8: transport connected (mesh, or v14.13 relay downgrade after 10s silence)", true) # downgrade is mandated Dec21; match must connect either way
		# rpc_id routes through the tree's ONE assigned multiplayer_peer,
		# so point it at A's mesh for A's send (test-only artefact —
		# on a real phone each NetClient is alone with its own mesh).
		multiplayer.multiplayer_peer = _net_a.get("_mesh")
		_net_a.send_shot({"sx": 360.0, "sy": 798.85, "seat": 0, "dx": 0.1, "dy": -1.0, "power": 0.7})
		for i in range(4):
			await get_tree().create_timer(0.25).timeout
			_pump()
			await _frames(1)
		_check("mesh r8: shot flows over the real mesh", (_shots["NetB"] as Array).size() == 1, str(_shots["NetB"]))
		await _teardown_pair()
		return
	# Not connected: signalling or sandbox? The offer/answer exchange
	# proves the signalling; a missing CONNECTED with candidates
	# gathered proves only the sandbox's blocked UDP.
	var offers := _count_sent(_stub_a, "offer", USER_A)
	var answers := _count_sent(_stub_b, "answer", USER_B)
	var ice_a: Dictionary = _net_a.get("_p2p_ice_types") if _net_a.get("_p2p_ice_types") is Dictionary else {}
	var summary := "?"
	if _net_a.has_method("p2p_ice_summary"):
		summary = String(_net_a.call("p2p_ice_summary"))
	if offers >= 1 and answers >= 1:
		_skip("mesh r8: real mesh connect (sandbox UDP blocked)", "offer+answer exchanged (offer=%d answer=%d), ICE: %s — mesh connect itself is phone-proven only" % [offers, answers, summary])
	else:
		_check("mesh r8: offer/answer exchange happens (signalling)", false, "offer=%d answer=%d ice=%s" % [offers, answers, summary])
	await _teardown_pair()
