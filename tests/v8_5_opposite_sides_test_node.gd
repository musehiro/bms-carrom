extends Node

## v8.5 opposite-sides test (faults 1+2, 2026-12-02): the two players
## shoot from OPPOSITE sides — I shoot from the bottom, the opponent
## from the top (vice versa on their phone) — and the striker SWITCHES
## SIDES per turn, with the opponent's live aim (striker + orange aim
## arrow + dotted trajectory guide) visible on the far side while
## they aim, so I watch exactly how they shoot. Same for the bot:
## its striker + aim arrow show on the top side while it aims.
## (Reference: the reference game's photos — behaviour/feel only, never their
## art, assets, colours or layout; our game stays 720x1280 portrait,
## so their left/right sides map to our bottom/top.)
## Fault 2 is covered here too: the striker slider below the board
## keeps dragging when the finger drifts vertically off the track.
## Run: godot --headless --path . res://tests/v8_5_opposite_sides_test.tscn
## Exit 0 = all pass, 1 = any fail.

var _passed := 0
var _failed := 0
var _done := false
var _wait := 0.0

const USER_A := "user-a-v85"
const USER_B := "user-b-v85"
const BOTTOM := Vector2(360.0, 799.0)
const TOP := Vector2(360.0, 381.0)

var _players: Array = [
	{"id": USER_A, "name": "Ana", "level": 5, "stake": 0, "seat": 0},
	{"id": USER_B, "name": "Ben", "level": 5, "stake": 0, "seat": 1},
]

## Fake Supabase: the surface Net touches on the match path, per peer.
## (Same minimal fake as relay_motion_test — send_broadcast records
## only; delivery is this test's bus.)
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
var _delivered_a := 0
var _delivered_b := 0
var _matched := {}
var _fails: Dictionary = {"NetA": [], "NetB": []}

func _ready() -> void:
	await get_tree().process_frame
	_run()

func _process(delta: float) -> void:
	if _done:
		return
	_wait += delta
	if _wait > 60.0:
		print("[V85Test] TIMEOUT")
		_failed += 1
		print("FAIL: v8.5: test timed out before finishing")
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
	print("=== v8.5 opposite sides: %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)

# ---------------------------------------------------------------- harness

func _make_pair() -> void:
	_stub_a = FakeSupabase.new()
	_stub_a.name = "StubA"
	_stub_a.user_id = USER_A
	_stub_a.ice_list = P2PSignalling.DEFAULT_ICE_SERVERS
	_stub_b = FakeSupabase.new()
	_stub_b.name = "StubB"
	_stub_b.user_id = USER_B
	_stub_b.ice_list = P2PSignalling.DEFAULT_ICE_SERVERS
	add_child(_stub_a)
	add_child(_stub_b)
	_net_a = NetClient.new()
	_net_a.name = "NetA"
	_net_a._sb_override = _stub_a
	_net_a._force_relay_transport = true
	_net_a._p2p_my_id = USER_A
	_net_b = NetClient.new()
	_net_b.name = "NetB"
	_net_b._sb_override = _stub_b
	_net_b._force_relay_transport = true
	_net_b._p2p_my_id = USER_B
	add_child(_net_a)
	add_child(_net_b)
	_delivered_a = 0
	_delivered_b = 0
	_matched.clear()
	_fails = {"NetA": [], "NetB": []}
	for net in [_net_a, _net_b]:
		var nm := String(net.name)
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
	await _frames(2)

## The Broadcast bus (same join-gated delivery as relay_motion_test).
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

func _make_board(net: Node, breaker: int) -> MatchScreen:
	var ms := MatchScreen.new()
	ms.setup("online", 0, Stakes.band_for_stake(0), "Ben", 5, net, breaker, 0, 0)
	add_child(ms)
	ms.set_process(false)
	ms.set_physics_process(false)
	await _frames(3)
	return ms

func _make_solo_board() -> MatchScreen:
	var ms := MatchScreen.new()
	ms.setup("solo", 0, 0, "Bot", 1, null)
	add_child(ms)
	await _frames(2)
	return ms

func _striker_pos(ms: MatchScreen) -> Vector2:
	return (ms.pieces[ms.pieces.size() - 1] as Dictionary)["pos"]

func _force_turn(m: MatchScreen, seat: int) -> void:
	m.rules_state["turn"] = seat
	m.phase = "place"
	m._place_striker_for_turn()
	m._refresh_slider_state()

func _touch(pos: Vector2, pressed: bool) -> InputEventScreenTouch:
	var e := InputEventScreenTouch.new()
	e.index = 0
	e.position = pos
	e.pressed = pressed
	return e

func _sdrag(pos: Vector2) -> InputEventScreenDrag:
	var e := InputEventScreenDrag.new()
	e.index = 0
	e.position = pos
	e.relative = Vector2.ZERO
	return e

func _mbtn(pos: Vector2, pressed: bool) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.position = pos
	e.pressed = pressed
	return e

func _mmotion(pos: Vector2) -> InputEventMouseMotion:
	var e := InputEventMouseMotion.new()
	e.position = pos
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	return e

# -------------------------------------------------------------------- run

func _run() -> void:
	var saved_striker := Save.equipped_striker
	Save.equipped_striker = "classic"
	await _test_bot_sides_switch_per_turn()
	await _test_bot_aim_visible_on_top()
	await _test_online_waiting_striker_top()
	await _test_remote_aim_renders_on_top()
	await _test_relay_live_aim_end_to_end()
	await _test_4p_no_mirror()
	await _test_slider_drag_survives_drift()
	Save.equipped_striker = saved_striker
	_finish()

# ------------------------------------------------------- S1: bot sides

func _test_bot_sides_switch_per_turn() -> void:
	var m := await _make_solo_board()
	_force_turn(m, m.local_seat)
	_check("v8.5 S1: my turn (bot match) — striker on the BOTTOM", _striker_pos(m).distance_to(BOTTOM) <= 1.0, "pos=%s" % str(_striker_pos(m)))
	_force_turn(m, 1 - m.local_seat)
	_check("v8.5 S1: bot turn — striker on the TOP", _striker_pos(m).distance_to(TOP) <= 1.0, "pos=%s" % str(_striker_pos(m)))
	# Through REAL resolves: the striker switches sides every turn.
	_force_turn(m, m.local_seat)
	m.phase = "settling"
	m._resolve_shot()
	_check("v8.5 S1: after my shot resolves, turn passed to the bot", int(m.rules_state["turn"]) == 1 - m.local_seat, str(m.rules_state["turn"]))
	_check("v8.5 S1: after my shot resolves, striker is on the TOP", _striker_pos(m).distance_to(TOP) <= 1.0, "pos=%s" % str(_striker_pos(m)))
	m.phase = "settling"
	m._resolve_shot()
	_check("v8.5 S1: after the bot shot resolves, turn back to me", int(m.rules_state["turn"]) == m.local_seat, str(m.rules_state["turn"]))
	_check("v8.5 S1: after the bot shot resolves, striker back on the BOTTOM", _striker_pos(m).distance_to(BOTTOM) <= 1.0, "pos=%s" % str(_striker_pos(m)))
	m.queue_free()
	await _frames(2)

# -------------------------------------------------------- S2: bot aim

func _test_bot_aim_visible_on_top() -> void:
	var m := await _make_solo_board()
	_force_turn(m, 1 - m.local_seat)
	# Natural drive: stage 0 thinks (0.9 s), stage 1 slides + shoots.
	# The shot must fire from the top with the guide cleared.
	for i in range(480):
		if m.phase == "shooting":
			break
		m._run_ai(1.0 / 60.0)
	_check("v8.5 S2: the bot shot fires", m.phase == "shooting", "phase=%s" % m.phase)
	_check("v8.5 S2: the guide clears when the bot shoots", m.board_view.aim_visible == false)
	_check("v8.5 S2: the bot stroke starts from the TOP baseline", absf(_striker_pos(m).y - 381.0) <= 1.0, "pos=%s" % str(_striker_pos(m)))
	# Seeded drive (observe the aim itself): a far slide target, so
	# stage 1 spends several frames lining up — the aim must be
	# visible on the top side the whole time. (The natural drive
	# above can pick a target next to the striker and fire in the
	# same call that shows the aim, so it cannot prove visibility.)
	_force_turn(m, 1 - m.local_seat)
	m._ai_stage = 1
	m._ai_shot = {"striker_x": 200.0, "dir": Vector2(0.2, 0.98).normalized(), "power": 0.5}
	var aimed := false
	var aim_from := Vector2.ZERO
	var aim_dir := Vector2.ZERO
	var aim_power := 0.0
	for i in range(30):
		m._run_ai(1.0 / 60.0)
		if m.board_view.aim_visible:
			aimed = true
			aim_from = m.board_view.aim_from
			aim_dir = m.board_view.aim_dir
			aim_power = m.board_view.aim_power
			break
	_check("v8.5 S2: the bot SHOWS its aim while lining up (guide on)", aimed, "phase=%s" % m.phase)
	_check("v8.5 S2: the bot's aim starts on the TOP side", aim_from.distance_to(Vector2(aim_from.x, 381.0)) <= 2.0, "aim_from=%s" % str(aim_from))
	_check("v8.5 S2: the bot's aim has a real direction + power", aim_dir.length() > 0.9 and aim_dir.y > 0.9 and absf(aim_power - 0.5) < 0.01, "dir=%s power=%s" % [str(aim_dir), str(aim_power)])
	for i in range(60):
		if m.phase == "shooting":
			break
		m._run_ai(1.0 / 60.0)
	_check("v8.5 S2: the seeded bot shot fires from the TOP", m.phase == "shooting" and absf(_striker_pos(m).y - 381.0) <= 1.0, "phase=%s pos=%s" % [m.phase, str(_striker_pos(m))])
	m.queue_free()
	await _frames(2)

# ------------------------------------------- S3: online waiting striker

func _test_online_waiting_striker_top() -> void:
	# B is the receiver: breaker 1, so it is the remote player's turn
	# and the waiting striker must already sit on the TOP baseline.
	var b := await _make_board(null, 1)
	_check("v8.5 S3: receiver waiting on the opponent's turn — striker on the TOP", _striker_pos(b).distance_to(TOP) <= 1.0, "pos=%s" % str(_striker_pos(b)))
	# A breaks: my turn — striker on the BOTTOM.
	var a := await _make_board(null, 0)
	_check("v8.5 S3: my turn — striker on the BOTTOM", _striker_pos(a).distance_to(BOTTOM) <= 1.0, "pos=%s" % str(_striker_pos(a)))
	# A remote shot (sent from the sender's bottom) replays on the TOP.
	var shot := {"sx": 200.0, "sy": 798.85, "seat": 0, "dx": 0.0, "dy": -1.0, "power": 0.5, "spd": 750.0}
	b._on_remote_shot(shot)
	for i in range(30):
		if b.phase == "shooting":
			break
		b._process(1.0 / 60.0)
	_check("v8.5 S3: remote shot fires", b.phase == "shooting", "phase=%s" % b.phase)
	_check("v8.5 S3: remote shot starts on the TOP (mirrored from the sender's bottom)", _striker_pos(b).distance_to(Vector2(520.0, 381.15)) <= 1.0, "pos=%s" % str(_striker_pos(b)))
	var vel: Vector2 = (b.pieces[b.pieces.size() - 1] as Dictionary)["vel"]
	_check("v8.5 S3: remote shot runs DOWN from the top (mirrored dir)", absf(vel.y - 750.0) < 1.0 and absf(vel.x) < 1.0, "vel=%s" % str(vel))
	a.queue_free()
	b.queue_free()
	await _frames(2)

# ------------------------------------------------- S4: remote aim (unit)

func _test_remote_aim_renders_on_top() -> void:
	var b := await _make_board(null, 1)
	# Opponent aims from their bottom-left, pulling up toward the
	# centre: on my phone that is top-right, aiming down.
	b._on_remote_aim({"sx": 200.0, "sy": 798.85, "dx": 0.0, "dy": -1.0, "power": 0.6, "aiming": true})
	_check("v8.5 S4: remote aim moves their striker to the TOP", _striker_pos(b).distance_to(Vector2(520.0, 381.15)) <= 1.0, "pos=%s" % str(_striker_pos(b)))
	_check("v8.5 S4: remote aim shows the guide (arrow + dots)", b.board_view.aim_visible == true)
	_check("v8.5 S4: remote aim starts on the TOP", b.board_view.aim_from.distance_to(Vector2(520.0, 381.15)) <= 1.0, "aim_from=%s" % str(b.board_view.aim_from))
	_check("v8.5 S4: remote aim points DOWN from the top (mirrored)", b.board_view.aim_dir.distance_to(Vector2(0.0, 1.0)) <= 0.01, "aim_dir=%s" % str(b.board_view.aim_dir))
	_check("v8.5 S4: remote aim carries the power", absf(b.board_view.aim_power - 0.6) < 0.01, "power=%s" % str(b.board_view.aim_power))
	# Slide only (no aim): the striker follows, the guide hides.
	b._on_remote_aim({"sx": 300.0, "sy": 798.85, "dx": 0.0, "dy": -1.0, "power": 0.0, "aiming": false})
	_check("v8.5 S4: remote slide moves their striker (top)", _striker_pos(b).distance_to(Vector2(420.0, 381.15)) <= 1.0, "pos=%s" % str(_striker_pos(b)))
	_check("v8.5 S4: remote slide shows no guide", b.board_view.aim_visible == false)
	# Aim released: the guide clears, the striker stays put.
	b._on_remote_aim({"sx": 300.0, "sy": 798.85, "dx": 0.0, "dy": -1.0, "power": 0.6, "aiming": true})
	_check("v8.5 S4: aim back on", b.board_view.aim_visible == true)
	b._on_remote_aim({"sx": 300.0, "sy": 798.85, "dx": 0.0, "dy": -1.0, "power": 0.0, "aiming": false})
	_check("v8.5 S4: aim released — guide clears, striker stays", b.board_view.aim_visible == false and _striker_pos(b).distance_to(Vector2(420.0, 381.15)) <= 1.0, "pos=%s visible=%s" % [str(_striker_pos(b)), str(b.board_view.aim_visible)])
	# Not their turn: a stray aim is ignored, never moves my striker.
	_force_turn(b, b.local_seat)
	var before := _striker_pos(b)
	b._on_remote_aim({"sx": 200.0, "sy": 798.85, "dx": 0.0, "dy": -1.0, "power": 0.9, "aiming": true})
	_check("v8.5 S4: aim on MY turn is ignored", _striker_pos(b).distance_to(before) <= 0.01 and b.board_view.aim_visible == false, "pos=%s" % str(_striker_pos(b)))
	b.queue_free()
	await _frames(2)

# --------------------------------------- S5: relay live aim end to end

func _test_relay_live_aim_end_to_end() -> void:
	var match_id := "v85-aim-match-1"
	var tries := 0
	while P2PSignalling.breaker_seat_for_match(match_id, 2) != 0 and tries < 20:
		match_id = "v85-aim-match-%d" % (tries + 2)
		tries += 1
	_check("v8.5 S5: test match has breaker seat 0", P2PSignalling.breaker_seat_for_match(match_id, 2) == 0, match_id)
	_make_pair()
	_net_a._begin_p2p_match(match_id, _players)
	_net_b._begin_p2p_match(match_id, _players)
	_pump_match(match_id)
	await _frames(3)
	for i in range(20):
		if _matched.has("NetA") and _matched.has("NetB"):
			break
		await get_tree().create_timer(0.5).timeout
		_pump_match(match_id)
		await _frames(1)
	_check("v8.5 S5: matched on both sides over the relay", _matched.has("NetA") and _matched.has("NetB"), str(_matched))
	if not _matched.has("NetA") or not _matched.has("NetB"):
		await _teardown_pair()
		return
	var pa: Dictionary = _matched["NetA"]
	var pb: Dictionary = _matched["NetB"]
	var ms_a := await _make_board(_net_a, 0 if bool(pa.get("you_break", true)) else 1)
	var ms_b := await _make_board(_net_b, 0 if bool(pb.get("you_break", true)) else 1)
	_check("v8.5 S5: A breaks (my turn, bottom)", int(ms_a.rules_state["turn"]) == ms_a.local_seat and _striker_pos(ms_a).distance_to(BOTTOM) <= 1.0, "turn=%s pos=%s" % [str(ms_a.rules_state["turn"]), str(_striker_pos(ms_a))])
	_check("v8.5 S5: B waits (opponent's turn, top)", int(ms_b.rules_state["turn"]) != ms_b.local_seat and _striker_pos(ms_b).distance_to(TOP) <= 1.0, "turn=%s pos=%s" % [str(ms_b.rules_state["turn"]), str(_striker_pos(ms_b))])
	# A aims: striker slid left, pulling up toward the centre.
	ms_a._striker["pos"] = Vector2(300.0, 799.0)
	ms_a._aim_dir = Vector2(0.0, -1.0)
	ms_a._aim_power = 0.6
	ms_a.board_view.aim_visible = true
	for i in range(12): # > 0.1 s of render clock — the throttled send fires
		ms_a._process(1.0 / 60.0)
	_pump_match(match_id)
	await _frames(1)
	_check("v8.5 S5: B sees A's striker slide live on the TOP", _striker_pos(ms_b).distance_to(Vector2(420.0, 381.0)) <= 1.0, "pos=%s" % str(_striker_pos(ms_b)))
	_check("v8.5 S5: B sees A's aim guide on the TOP", ms_b.board_view.aim_visible == true, "visible=%s" % str(ms_b.board_view.aim_visible))
	_check("v8.5 S5: B's guide starts at A's mirrored striker", ms_b.board_view.aim_from.distance_to(Vector2(420.0, 381.0)) <= 1.0, "aim_from=%s" % str(ms_b.board_view.aim_from))
	_check("v8.5 S5: B's guide points DOWN from the top", ms_b.board_view.aim_dir.distance_to(Vector2(0.0, 1.0)) <= 0.01, "aim_dir=%s" % str(ms_b.board_view.aim_dir))
	_check("v8.5 S5: B's guide carries A's power", absf(ms_b.board_view.aim_power - 0.6) < 0.01, "power=%s" % str(ms_b.board_view.aim_power))
	ms_a.queue_free()
	ms_b.queue_free()
	await _teardown_pair()

# ------------------------------------------------------- S6: 4p no mirror

func _test_4p_no_mirror() -> void:
	var roster: Array = [
		{"name": "Ana", "level": 5, "stake": 0, "seat": 0},
		{"name": "Ben", "level": 5, "stake": 0, "seat": 1},
		{"name": "Cid", "level": 5, "stake": 0, "seat": 2},
		{"name": "Dee", "level": 5, "stake": 0, "seat": 3},
	]
	var ms := MatchScreen.new()
	ms.setup_4p(roster, 0, 0, null)
	add_child(ms)
	ms.set_process(false)
	ms.set_physics_process(false)
	await _frames(3)
	# Seat 1 (top) shoots: their coords are real board positions,
	# never mirrored — the shot starts exactly where it was sent.
	ms.rules_state["turn"] = 1
	ms.phase = "place"
	ms._place_striker_for_turn()
	_check("v8.5 S6: 4p waiting striker on the shooter's real TOP baseline", _striker_pos(ms).distance_to(TOP) <= 1.0, "pos=%s" % str(_striker_pos(ms)))
	var shot := {"sx": 200.0, "sy": 381.0, "seat": 1, "dx": 0.0, "dy": 1.0, "power": 0.5, "spd": 750.0}
	ms._on_remote_shot(shot)
	for i in range(30):
		if ms.phase == "shooting":
			break
		ms._process(1.0 / 60.0)
	_check("v8.5 S6: 4p remote shot fires", ms.phase == "shooting", "phase=%s" % ms.phase)
	_check("v8.5 S6: 4p shot starts exactly where sent (no mirror)", _striker_pos(ms).distance_to(Vector2(200.0, 381.0)) <= 1.0, "pos=%s" % str(_striker_pos(ms)))
	var vel: Vector2 = (ms.pieces[ms.pieces.size() - 1] as Dictionary)["vel"]
	_check("v8.5 S6: 4p shot keeps its sent direction", absf(vel.y - 750.0) < 1.0 and absf(vel.x) < 1.0, "vel=%s" % str(vel))
	# Same for the live aim: rendered as received in 4p.
	ms.rules_state["turn"] = 1
	ms.phase = "place"
	ms._place_striker_for_turn()
	ms._on_remote_aim({"sx": 200.0, "sy": 381.0, "dx": 0.0, "dy": 1.0, "power": 0.5, "aiming": true})
	_check("v8.5 S6: 4p remote aim renders as received (top)", _striker_pos(ms).distance_to(Vector2(200.0, 381.0)) <= 1.0 and ms.board_view.aim_visible == true and ms.board_view.aim_dir.distance_to(Vector2(0.0, 1.0)) <= 0.01, "pos=%s dir=%s" % [str(_striker_pos(ms)), str(ms.board_view.aim_dir)])
	ms.queue_free()
	await _frames(2)

# ------------------------------------------- S7: slider drift (fault 2)

func _test_slider_drag_survives_drift() -> void:
	var m := await _make_solo_board()
	_force_turn(m, m.local_seat)
	var slider = m.get("_striker_slider")
	_check("v8.5 S7: slider exists", slider != null)
	if slider == null:
		m.queue_free()
		_finish()
		return
	_check("v8.5 S7: strip is the wide 968..1118 band (v10.1: thicker)", slider.offset_top == 968.0 and slider.offset_bottom == 1118.0, "top=%s bottom=%s" % [str(slider.offset_top), str(slider.offset_bottom)])
	var cy := StrikerSlider.TRACK_Y_LOCAL
	m._slide_striker_to(0.5)
	m._sync_slider_to_striker()
	# Press on the track, drag along it: the handle follows.
	slider._gui_input(_touch(Vector2(500, cy), true))
	slider._gui_input(_sdrag(Vector2(400, cy)))
	_check("v8.5 S7: on-track drag follows (x ~394)", absf(float(m._striker["pos"].x) - 394.0) <= 1.5, "x=%s v=%s" % [str(m._striker["pos"].x), str(slider.value)])
	# THE FAULT: the finger drifts far BELOW the strip (viewport
	# y 1190 is 72 px under the strip's bottom edge) and keeps
	# dragging left — the drag must NOT stick; the striker follows
	# the finger's x through _input.
	slider._input(_sdrag(Vector2(250, 1190)))
	_check("v8.5 S7: drag drifting BELOW the strip still follows (x ~267)", absf(float(m._striker["pos"].x) - 267.0) <= 1.5, "x=%s v=%s" % [str(m._striker["pos"].x), str(slider.value)])
	# Then far ABOVE the strip (viewport y 898 is 70 px over its
	# top edge) and back right — still following.
	slider._input(_sdrag(Vector2(450, 898)))
	_check("v8.5 S7: drag drifting ABOVE the strip still follows (x ~436)", absf(float(m._striker["pos"].x) - 436.0) <= 1.5, "x=%s v=%s" % [str(m._striker["pos"].x), str(slider.value)])
	# Release off-strip ends the drag; a later stray drag moves nothing.
	slider._input(_touch(Vector2(450, 898), false))
	slider._input(_sdrag(Vector2(200, 1190)))
	_check("v8.5 S7: after release the drag is over (striker stays)", absf(float(m._striker["pos"].x) - 436.0) <= 1.5, "x=%s" % str(m._striker["pos"].x))
	# Mouse equivalent: press, then motion far off the strip.
	slider._gui_input(_mbtn(Vector2(550, cy), true))
	slider._input(_mmotion(Vector2(300, 1190)))
	_check("v8.5 S7: mouse drag drifting off the strip still follows (x ~309)", absf(float(m._striker["pos"].x) - 309.0) <= 1.5, "x=%s v=%s" % [str(m._striker["pos"].x), str(slider.value)])
	slider._input(_mbtn(Vector2(300, 1190), false))
	# Disabled slider: _input never moves it (no drag was started).
	m.rules_state["turn"] = 1
	m._refresh_slider_state()
	var x_before := float(m._striker["pos"].x)
	slider._input(_sdrag(Vector2(500, 1150)))
	_check("v8.5 S7: disabled slider ignores off-strip drags", absf(float(m._striker["pos"].x) - x_before) <= 0.01, "x=%s" % str(m._striker["pos"].x))
	m.queue_free()
	await _frames(2)
