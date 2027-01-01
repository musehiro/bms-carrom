extends Node

## Both-joined gate + phantom-win test (v8, 2026-12-01): the Dec 1 v7
## phone test proved two defects with the same root — the board opened
## for ONE phone while the peer never arrived, and the timer then
## declared a WINNER (coins + XP + level-up) for a match that never
## happened. Proves, with the REAL NetClient on both sides and a fake
## Supabase Broadcast bus (same model as webrtc_relay_test: a message
## only reaches a peer that already joined the channel, validated
## through P2PSignalling.parse_message first):
##   (g1) join-confirm shapes (game-level "join" message)
##   (g2) ONE-SIDED hello does NOT open the board: A hears B's hello
##       but B never hears A's (dropped) — neither side emits matched
##   (g3) both-joined gate: hello + join exchange -> matched on BOTH
##       sides, a join-confirm sent by EACH side
##   (g4) late joiner still connects (the hello/join retry keeps
##       running until the gate completes on BOTH sides)
##   (g5) peer no-show cancels with refund: 20 s watchdog -> "Opponent
##       didn't join — stake refunded", no matched, pending stake back
##   (g6) settle migration notifies the peer left behind (bye), so it
##       fails clean instead of sitting on a one-sided board
##   (g7) timeout-before-first-shot yields NO win: no result screen,
##       no coins/XP/points, stake refunded, "Opponent didn't join"
##   (g8) timeout-after-real-play still forfeits correctly (the win
##       path is preserved for a match that really started)
##   (g9) _show_result itself refuses a no-shot online win (the gate,
##       driven directly)
##   (g10) a bye before connect reads "Opponent didn't join — stake
##       refunded" on the peer side
##   (g11) the shared gate, white-box: hello alone never completes it,
##       hello + join does
## Run: godot --headless --path . res://tests/v8_relay_gate_test.tscn
## Exit 0 = all pass, 1 = any fail.

var _passed := 0
var _failed := 0
var _done := false
var _wait := 0.0

const MATCH_ID := "v8-gate-match-1"
const MATCH_ID_2 := "v8-gate-match-2"
const USER_A := "user-a-gate"
const USER_B := "user-b-gate"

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
	var current_channel := "" # the ONE channel currently subscribed (leave clears it)
	var queue_delete_calls: Array = []
	var expire_calls: Array = []
	var ice_list: Array = []
	var poll_rows: Array = []
	func join_match_channel(match_id: String) -> void:
		channels_joined.append(match_id)
		current_channel = match_id
	func leave_match_channel() -> void:
		current_channel = ""
	func queue_delete(my_id: String) -> Dictionary:
		queue_delete_calls.append(my_id)
		return {"ok": true, "status": 200, "data": {}, "error": ""}
	func ice_servers() -> Array:
		return ice_list.duplicate(true)
	func send_broadcast(msg: Dictionary) -> bool:
		sent.append(msg.duplicate(true))
		return true
	func poll_matches_for_me(_my_id: String) -> Array:
		return poll_rows.duplicate(true)
	func get_match_by_id(_match_id: String) -> Dictionary:
		return {}
	func expire_match(match_id: String) -> Dictionary:
		expire_calls.append(match_id)
		return {"ok": true, "status": 200, "data": {}, "error": ""}

var _stub_a: FakeSupabase = null
var _stub_b: FakeSupabase = null
var _net_a: Node = null
var _net_b: Node = null
var _delivered_a := 0
var _delivered_b := 0

var _found := {}
var _matched := {}
var _fails: Dictionary = {"NetA": [], "NetB": []}

# Save snapshot (match tests mutate the real Save autoload).
var _sv := {}

func _ready() -> void:
	await get_tree().process_frame
	_run()

func _process(delta: float) -> void:
	if _done:
		return
	_wait += delta
	if _wait > 180.0:
		print("[GateTest] TIMEOUT")
		_failed += 1
		print("FAIL: gate: test timed out before finishing")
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

func _finish() -> void:
	_done = true
	print("=== v8 gate: %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)

# ---------------------------------------------------------------- harness

func _make_pair(force_relay: bool = true) -> void:
	_stub_a = FakeSupabase.new()
	_stub_a.name = "StubA"
	_stub_a.user_id = USER_A
	_stub_b = FakeSupabase.new()
	_stub_b.name = "StubB"
	_stub_b.user_id = USER_B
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
	await _frames(2)

## The Broadcast bus: deliver every newly sent message to the OTHER
## peer — but ONLY if that peer already joined the match channel, and
## ONLY after the real client's parse_message validation. A dropped
## direction is CONSUMED (lost forever, like a Broadcast sent before
## the peer subscribed). match_id defaults to MATCH_ID.
func _pump(match_id: String = MATCH_ID, drop_a_to_b: bool = false, drop_b_to_a: bool = false) -> void:
	while _delivered_a < _stub_a.sent.size():
		var msg: Dictionary = _stub_a.sent[_delivered_a]
		_delivered_a += 1
		if drop_a_to_b:
			continue
		if _stub_b.current_channel == match_id:
			var parsed := P2PSignalling.parse_message(msg, USER_B)
			if not parsed.is_empty():
				_stub_b.broadcast_received.emit(parsed)
	while _delivered_b < _stub_b.sent.size():
		var msg2: Dictionary = _stub_b.sent[_delivered_b]
		_delivered_b += 1
		if drop_b_to_a:
			continue
		if _stub_a.current_channel == match_id:
			var parsed2 := P2PSignalling.parse_message(msg2, USER_A)
			if not parsed2.is_empty():
				_stub_a.broadcast_received.emit(parsed2)

func _count_game(stub: FakeSupabase, inner_type: String, from_id: String) -> int:
	var n := 0
	for m in stub.sent:
		if m is Dictionary and String(m.get("type", "")) == "game":
			var data: Dictionary = m.get("data", {})
			if String(data.get("type", "")) == inner_type and String(m.get("from", "")) == from_id:
				n += 1
	return n

func _count_sent(stub: FakeSupabase, msg_type: String, from_id: String) -> int:
	var n := 0
	for m in stub.sent:
		if m is Dictionary and String(m.get("type", "")) == msg_type and String(m.get("from", "")) == from_id:
			n += 1
	return n

func _snap_save() -> void:
	_sv = {
		"coins": Save.coins, "xp": Save.xp, "played": Save.matches_played,
		"won": Save.matches_won, "online_wins": Save.online_wins,
		"points": Save.match_points, "streak": Save.win_streak,
		"pending_stake": Save.pending_stake, "pending_pot": Save.pending_pot,
		"interstitial": Save.interstitial_counter,
	}

func _restore_save() -> void:
	Save.coins = int(_sv["coins"])
	Save.xp = int(_sv["xp"])
	Save.matches_played = int(_sv["played"])
	Save.matches_won = int(_sv["won"])
	Save.online_wins = int(_sv["online_wins"])
	Save.match_points = int(_sv["points"])
	Save.win_streak = int(_sv["streak"])
	Save.pending_stake = int(_sv["pending_stake"])
	Save.pending_pot = int(_sv["pending_pot"])
	Save.interstitial_counter = int(_sv["interstitial"])
	Save.save()

func _find_label_containing(root: Node, text: String) -> Label:
	for n in root.get_children():
		if n is Label and (n as Label).text.contains(text):
			return n
		var found := _find_label_containing(n, text)
		if found != null:
			return found
	return null

## A bare NetClient for a MatchScreen's `net` (send_shot/send_state
## are no-ops: no mesh, no relay mode, no peer) — the screen's timer
## and result paths run without any network.
func _bare_net() -> Node:
	var stub := FakeSupabase.new()
	stub.user_id = USER_A
	add_child(stub)
	var net := NetClient.new()
	net._sb_override = stub
	net._p2p_my_id = USER_A
	add_child(net)
	return net

## Fresh online MatchScreen, local seat 0, opponent breaks (seat 1),
## stakes 100/100, Save.coins forced to 800 first so the lock takes
## 800 -> 700 exactly like the Dec 1 phone test. both_joined is set
## through the v8 setup flag when it exists (unfixed code has no such
## flag — the set is skipped there, which is exactly the fail-before
## state).
func _make_online_screen(both_joined: bool) -> MatchScreen:
	_snap_save()
	Save.coins = 800
	Save.pending_stake = 0
	Save.pending_pot = 0
	Save.interstitial_counter = 1 # after +1: 2 % 3 != 0, no interstitial here
	var net := _bare_net()
	var ms := MatchScreen.new()
	ms.setup("online", 0, Stakes.band_for_stake(100), "Ben", 1, net, 1, 100, 100, false)
	if "_both_joined" in ms:
		ms.set("_both_joined", both_joined)
	add_child(ms)
	await _frames(3)
	return ms

func _free_screen(ms: MatchScreen) -> void:
	if ms != null and is_instance_valid(ms):
		if ms.net != null and is_instance_valid(ms.net):
			var stub = ms.net.get("_sb_override")
			ms.net.queue_free()
			if stub != null and is_instance_valid(stub):
				stub.queue_free()
		ms.queue_free()
	await _frames(2)
	_restore_save()

# -------------------------------------------------------------------- run

func _run() -> void:
	_test_join_shape()
	await _test_one_sided_hello()
	await _test_both_joined_gate()
	await _test_late_joiner()
	await _test_asymmetric_gate_heals()
	await _test_peer_no_show_refund()
	await _test_migration_notifies_peer()
	await _test_timeout_before_first_shot()
	await _test_timeout_after_real_play()
	await _test_show_result_gate()
	await _test_bye_message()
	await _test_gate_white_box()
	_finish()

# --------------------------------------------------------------------- g1

func _test_join_shape() -> void:
	# The join-confirm rides the game channel (same _send /
	# _handle_remote_message as shot/state/forfeit, on EITHER
	# transport) — so no new signalling type is needed.
	var net := NetClient.new()
	add_child(net)
	var has_gate: bool = net.has_method("_p2p_check_both_joined")
	_check("gate g1: Net has the shared both-joined gate", has_gate)
	net.queue_free()
	await _frames(1)

# --------------------------------------------------------------------- g2

func _test_one_sided_hello() -> void:
	_make_pair()
	_net_a._begin_p2p_match(MATCH_ID, _players)
	_net_b._begin_p2p_match(MATCH_ID, _players)
	# B's hellos reach A; A's hellos never reach B (dropped). The
	# Dec 1 phone test: exactly this asymmetry opened the board on
	# ONE phone. The gate must hold BOTH sides back.
	for i in range(6):
		await get_tree().create_timer(0.5).timeout
		_pump(MATCH_ID, true, false)
		await _frames(1)
	_check("gate g2: A got B's hello", _count_sent(_stub_b, "hello", USER_B) >= 1 and bool((_net_a.get("_relay_helloed") as Dictionary).has(2)), "helloed=%s" % str(_net_a.get("_relay_helloed")))
	_check("gate g2: one-sided hello does NOT emit matched on A", not _matched.has("NetA"), str(_matched))
	_check("gate g2: one-sided hello does NOT emit matched on B", not _matched.has("NetB"), str(_matched))
	_check("gate g2: neither side reports connected", not bool(_net_a.is_p2p_connected()) and not bool(_net_b.is_p2p_connected()))
	await _teardown_pair()

# --------------------------------------------------------------------- g3

func _test_both_joined_gate() -> void:
	_make_pair()
	_net_a._begin_p2p_match(MATCH_ID, _players)
	_net_b._begin_p2p_match(MATCH_ID, _players)
	for i in range(6):
		await get_tree().create_timer(0.5).timeout
		_pump()
		await _frames(1)
	_check("gate g3: matched fires on A after the join exchange", _matched.has("NetA"), str(_matched))
	_check("gate g3: matched fires on B after the join exchange", _matched.has("NetB"), str(_matched))
	_check("gate g3: A sent a join-confirm", _count_game(_stub_a, "join", USER_A) >= 1, "joins=%d" % _count_game(_stub_a, "join", USER_A))
	_check("gate g3: B sent a join-confirm", _count_game(_stub_b, "join", USER_B) >= 1, "joins=%d" % _count_game(_stub_b, "join", USER_B))
	_check("gate g3: both sides report connected", bool(_net_a.is_p2p_connected()) and bool(_net_b.is_p2p_connected()))
	_check("gate g3: no queue_failed anywhere", (_fails["NetA"] as Array).is_empty() and (_fails["NetB"] as Array).is_empty(), str(_fails))
	await _teardown_pair()

# --------------------------------------------------------------------- g4

func _test_late_joiner() -> void:
	_make_pair()
	# A begins first and hellos into the void; B begins a second
	# later. A's hello/join retry must keep running until the gate
	# completes on BOTH sides — the old code stopped retrying the
	# moment ONE side connected, stranding a late joiner.
	_net_a._begin_p2p_match(MATCH_ID, _players)
	await get_tree().create_timer(1.0).timeout
	_pump()
	_check("gate g4: B got nothing before joining", not _matched.has("NetB"))
	_net_b._begin_p2p_match(MATCH_ID, _players)
	for i in range(8):
		await get_tree().create_timer(0.5).timeout
		_pump()
		await _frames(1)
	_check("gate g4: late joiner still connects (matched on both)", _matched.has("NetA") and _matched.has("NetB"), str(_matched))
	_check("gate g4: no queue_failed on the late-join path", (_fails["NetA"] as Array).is_empty() and (_fails["NetB"] as Array).is_empty(), str(_fails))
	await _teardown_pair()

# -------------------------------------------------------------------- g12

func _test_asymmetric_gate_heals() -> void:
	# Jan 1 two-phone test: A's join was lost, B's reached A — A
	# entered the board, B sat on VS until its watchdog resigned
	# it on A's board after the break. The entered phone must keep
	# answering hello/join (grace re-send + join reply) so B's gate
	# completes too.
	_make_pair()
	_net_a._begin_p2p_match(MATCH_ID, _players)
	_net_b._begin_p2p_match(MATCH_ID, _players)
	# White-box the asymmetric state: hellos crossed, B's join
	# reached A, A's join was lost. A enters alone; B is on VS.
	_net_a._on_p2p_signal({"type": "hello", "from": USER_B})
	_net_b._on_p2p_signal({"type": "hello", "from": USER_A})
	_stub_a.sent.clear()
	_stub_b.sent.clear()
	_delivered_a = 0
	_delivered_b = 0
	_net_a._handle_remote_message({"type": "join", "game_mode": "classic", "transport": "relay"}, 1)
	await _frames(1)
	_check("gate g12: A entered alone (asymmetric gate)", _matched.has("NetA") and not _matched.has("NetB"), str(_matched))
	for i in range(10):
		await get_tree().create_timer(0.5).timeout
		_pump() # channel healthy again
		await _frames(1)
		if _matched.has("NetB"):
			break
	_check("gate g12: B heals and enters too (no VS stuck)", _matched.has("NetB"), str(_matched))
	_check("gate g12: no queue_failed on the heal path", (_fails["NetA"] as Array).is_empty() and (_fails["NetB"] as Array).is_empty(), str(_fails))
	await _teardown_pair()

# --------------------------------------------------------------------- g5

func _test_peer_no_show_refund() -> void:
	_make_pair()
	_snap_save()
	Save.coins = 700
	Save.pending_stake = 100 # as if a stake were locked for this match
	_net_a._begin_p2p_match(MATCH_ID, _players)
	# B never begins: no hello ever arrives. Fast-forward the
	# watchdog to 19 s (the 20 s bound itself is unchanged).
	_net_a._p2p_match_watchdog_elapsed = 19.0
	await get_tree().create_timer(1.5).timeout
	_check("gate g5: no-show fails (no silent VS)", (_fails["NetA"] as Array).size() == 1, str(_fails["NetA"]))
	if (_fails["NetA"] as Array).size() == 1:
		var msg := String((_fails["NetA"] as Array)[0])
		_check("gate g5: failure says the opponent didn't join", msg.contains("Opponent didn't join"), msg)
		_check("gate g5: failure says the stake is refunded", msg.contains("stake refunded"), msg)
	_check("gate g5: no matched on a no-show", not _matched.has("NetA"), str(_matched))
	_check("gate g5: pending stake refunded to the balance", Save.coins == 800 and Save.pending_stake == 0, "coins=%d pending=%d" % [Save.coins, Save.pending_stake])
	_restore_save()
	await _teardown_pair()

# --------------------------------------------------------------------- g6

func _test_migration_notifies_peer() -> void:
	_make_pair()
	_net_a._begin_p2p_match(MATCH_ID, _players)
	_net_b._begin_p2p_match(MATCH_ID, _players)
	# _begin_p2p_match alone never populates MatchState (join_match
	# does that on the live path) — the settle picker compares
	# player sets + created_at, so seed it with this match's row.
	MatchState.match_id = MATCH_ID
	MatchState.created_at = "2026-12-01T11:00:00+00:00"
	MatchState.player_ids = [USER_A, USER_B]
	MatchState.players = _players.duplicate(true)
	# Asymmetric delivery again: B's hellos reach A, A's never reach
	# B — so B is still settling while A has peer presence. A newer
	# match row with the same players appears (the split-brain case).
	var newer := {
		"id": MATCH_ID_2, "status": "waiting",
		"player_ids": [USER_A, USER_B], "players": _players,
		"created_at": "2026-12-01T12:00:00+00:00", "mode": "2p",
	}
	_stub_b.poll_rows = [newer]
	for i in range(10):
		await get_tree().create_timer(0.5).timeout
		_pump(MATCH_ID, true, false)
		await _frames(1)
		if String(_net_b._p2p_match_id) == MATCH_ID_2:
			break
	# B migrated to the newer row (the settle convergence itself is
	# unchanged) — but A must have been told, not left waiting on a
	# board that can never form. Pump once more so the bye lands.
	_pump()
	await _frames(2)
	_check("gate g6: B migrated to the newer match row", String(_net_b._p2p_match_id) == MATCH_ID_2, "b_match=%s" % String(_net_b._p2p_match_id))
	_check("gate g6: A was told the peer left (bye before migrate)", (_fails["NetA"] as Array).size() >= 1, str(_fails["NetA"]))
	if (_fails["NetA"] as Array).size() >= 1:
		_check("gate g6: A's failure says the opponent didn't join", String((_fails["NetA"] as Array)[0]).contains("Opponent didn't join"), str((_fails["NetA"] as Array)[0]))
	_check("gate g6: A never opened the one-sided board", not _matched.has("NetA"), str(_matched))
	await _teardown_pair()

# --------------------------------------------------------------------- g7

func _test_timeout_before_first_shot() -> void:
	# The Dec 1 phantom win, replayed: opponent breaks, never moves,
	# timer runs out twice — the old code showed a WINNER screen with
	# +200 coins, +200 XP, +50 points and a level-up for a match in
	# which nobody ever played a shot.
	var ms := await _make_online_screen(true)
	_check("gate g7: stake locked at board open (800 -> 700)", Save.coins == 700 and Save.pending_stake == 100, "coins=%d pending=%d" % [Save.coins, Save.pending_stake])
	_check("gate g7: opponent breaks first", int(ms.rules_state.get("turn", -1)) == 1, "turn=%s" % str(ms.rules_state.get("turn", -1)))
	var played0 := Save.matches_played
	var xp0 := Save.xp
	var points0 := Save.match_points
	# Remote timeout #1 (turn passes to me), my timeout #1 (turn
	# passes back), remote timeout #2 — the phantom-win trigger.
	ms.turn_time_left = 0.0
	ms._tick_timer(0.01)
	await _frames(2)
	ms.turn_time_left = 0.0
	ms._tick_timer(0.01)
	await _frames(2)
	ms.turn_time_left = 0.0
	ms._tick_timer(0.01)
	await _frames(3)
	_check("gate g7: no-shot timeout cancels the match (no result screen)", ms.get("_no_start_cancelled") == true, "cancelled=%s result_shown=%s" % [str(ms.get("_no_start_cancelled")), str(ms.result_shown)])
	_check("gate g7: stake refunded (700 -> 800)", Save.coins == 800 and Save.pending_stake == 0, "coins=%d pending=%d" % [Save.coins, Save.pending_stake])
	_check("gate g7: no match counted", Save.matches_played == played0, "played=%d was %d" % [Save.matches_played, played0])
	_check("gate g7: no XP awarded", Save.xp == xp0, "xp=%d was %d" % [Save.xp, xp0])
	_check("gate g7: no match points awarded", Save.match_points == points0, "points=%d was %d" % [Save.match_points, points0])
	_check("gate g7: no pot held", Save.pending_pot == 0 and ms.get("_pot_pending") == 0, "pending_pot=%d" % Save.pending_pot)
	_check("gate g7: screen says the opponent didn't join", _find_label_containing(ms, "Opponent didn't join") != null)
	_check("gate g7: no COLLECT label (no phantom pot)", _find_label_containing(ms, "TAP TO COLLECT") == null)
	await _free_screen(ms)

# --------------------------------------------------------------------- g8

func _test_timeout_after_real_play() -> void:
	# The preserved path: once a real shot has been played, two
	# consecutive remote timeouts still forfeit the opponent — the
	# gate must not swallow legitimate forfeits.
	var ms := await _make_online_screen(true)
	# v8.4: the forfeit is the AUTHORITY's decision — this phone
	# breaks the tie only as the authority (the breaker). The
	# harness has no peer, so the forfeit logic is driven as the
	# authority; the non-authority side (never decides a started
	# match) is covered by tests/v8_4_match_authority_test_node.gd.
	ms.rules_state["breaker"] = 0
	var won0 := Save.online_wins
	# The opponent's real break shot, replayed onto this board.
	ms._on_remote_shot({"sx": 360.0, "sy": 300.0, "seat": 1, "dx": 0.0, "dy": 1.0, "power": 0.6})
	# v8 merge: motion glides the striker to (sx, sy) first (0.12 s),
	# so the replay starts a few frames later, not synchronously —
	# wait for the shot to start (bounded), then assert the same
	# intent. The loop exits the frame the glide completes, while
	# the shot is still in flight, so the manual resolve below is
	# still the only resolve.
	var _waited := 0
	while ms.phase != "shooting" and _waited < 120:
		await _frames(1)
		_waited += 1
	_check("gate g8: remote shot replays (a real shot was played)", ms.phase == "shooting" and ms.get("_any_real_shot") == true, "phase=%s any_shot=%s" % [ms.phase, str(ms.get("_any_real_shot"))])
	ms.phase = "place"
	ms._resolve_shot()
	await _frames(2)
	# My real shot back, so the turn is the opponent's again.
	ms._shoot(Vector2(0, -1), 0.6, true)
	ms.phase = "place"
	ms._resolve_shot()
	await _frames(2)
	_check("gate g8: turn is the opponent's after my shot", int(ms.rules_state.get("turn", -1)) == 1, "turn=%s" % str(ms.rules_state.get("turn", -1)))
	# Remote timeout #1, my timeout #1, remote timeout #2 -> forfeit.
	ms.turn_time_left = 0.0
	ms._tick_timer(0.01)
	await _frames(2)
	ms.turn_time_left = 0.0
	ms._tick_timer(0.01)
	await _frames(2)
	ms.turn_time_left = 0.0
	ms._tick_timer(0.01)
	await _frames(3)
	_check("gate g8: forfeit still fires after real play", ms.result_shown and int(ms.rules_state.get("winner", -1)) == 0, "result_shown=%s winner=%s" % [str(ms.result_shown), str(ms.rules_state.get("winner", -1))])
	_check("gate g8: the win counts (online win +1)", Save.online_wins == won0 + 1, "online_wins=%d was %d" % [Save.online_wins, won0])
	_check("gate g8: the pot is held for COLLECT (200)", Save.pending_pot == 200, "pending_pot=%d" % Save.pending_pot)
	await _free_screen(ms)

# --------------------------------------------------------------------- g9

func _test_show_result_gate() -> void:
	# The gate, driven directly: an online result with no shot ever
	# played (e.g. opponent_left before the first stroke) must not
	# produce a win screen, coins, XP or points.
	var ms := await _make_online_screen(true)
	var played0 := Save.matches_played
	var xp0 := Save.xp
	ms.rules_state["over"] = true
	ms.rules_state["winner"] = 0 # local seat wins
	ms._show_result()
	await _frames(3)
	_check("gate g9: no-shot _show_result cancels instead of winning", ms.get("_no_start_cancelled") == true, "cancelled=%s result_shown=%s" % [str(ms.get("_no_start_cancelled")), str(ms.result_shown)])
	_check("gate g9: stake refunded", Save.coins == 800 and Save.pending_stake == 0, "coins=%d pending=%d" % [Save.coins, Save.pending_stake])
	_check("gate g9: no match counted", Save.matches_played == played0, "played=%d was %d" % [Save.matches_played, played0])
	_check("gate g9: no XP awarded", Save.xp == xp0, "xp=%d was %d" % [Save.xp, xp0])
	_check("gate g9: no pot held", Save.pending_pot == 0, "pending_pot=%d" % Save.pending_pot)
	await _free_screen(ms)

# -------------------------------------------------------------------- g10

func _test_bye_message() -> void:
	_make_pair()
	_net_a._begin_p2p_match(MATCH_ID, _players)
	_net_b._begin_p2p_match(MATCH_ID, _players)
	# A gives up before EITHER side connected (A's hellos never
	# reach B, so B is still waiting): the bye must tell B the match
	# never started — with the refund wording, not the old
	# "left before connecting" line.
	for i in range(2):
		await get_tree().create_timer(0.5).timeout
		_pump(MATCH_ID, true, false)
		await _frames(1)
	_check("gate g10: B is still waiting (never connected)", not _matched.has("NetB"), str(_matched))
	_net_a._fail_p2p("test abort")
	_pump()
	await _frames(2)
	_check("gate g10: B hears A's bye as a failure", (_fails["NetB"] as Array).size() == 1, str(_fails["NetB"]))
	if (_fails["NetB"] as Array).size() == 1:
		var msg := String((_fails["NetB"] as Array)[0])
		_check("gate g10: B's failure says the opponent didn't join", msg.contains("Opponent didn't join"), msg)
		_check("gate g10: B's failure says the stake is refunded", msg.contains("stake refunded"), msg)
	_check("gate g10: B never opened the board", not _matched.has("NetB"), str(_matched))
	await _teardown_pair()

# -------------------------------------------------------------------- g11

func _test_gate_white_box() -> void:
	# The shared gate, transport-agnostic: hello alone never
	# completes it; hello + join does. Guards the mesh path too (the
	# mesh proves transport, the join proves the peer is in the game).
	var net := NetClient.new()
	add_child(net)
	if not net.has_method("_p2p_check_both_joined"):
		_check("gate g11: gate exists (hello alone never completes it)", false, "no _p2p_check_both_joined on this build")
		_check("gate g11: gate exists (hello + join completes it)", false, "no _p2p_check_both_joined on this build")
		net.queue_free()
		await _frames(1)
		return
	net._sb_override = FakeSupabase.new()
	add_child(net._sb_override)
	net._force_relay_transport = true
	net._p2p_my_id = USER_A
	net._p2p_match_id = MATCH_ID
	net._p2p_match_epoch = net._p2p_epoch
	net._p2p_players = _players.duplicate(true)
	net._p2p_my_seat = 0
	net._relay_mode = true
	var fired := [false] # Array: lambdas capture primitives by value, containers by reference
	net.matched.connect(func(_p: Dictionary) -> void: fired[0] = true)
	# Hello alone: transport present, no join-confirm -> no matched.
	(net.get("_relay_helloed") as Dictionary)[2] = true
	net._p2p_check_both_joined()
	_check("gate g11: hello alone never completes the gate", not fired[0] and not bool(net.is_p2p_connected()))
	# Hello + join: the peer confirmed it joined -> matched.
	(net.get("_p2p_peer_joined") as Dictionary)[2] = true
	net._p2p_check_both_joined()
	_check("gate g11: hello + join completes the gate", fired[0] and bool(net.is_p2p_connected()))
	net.queue_free()
	await _frames(1)
