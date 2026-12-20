extends Node

## Relay motion test (v8, 2026-12-01): on the OTHER phone the pieces
## move jerkily — they stick and hitch, while the local phone is
## smooth. The relay transport itself delivers messages intact
## (webrtc_relay_test r3 proves shot/state arrive); the fault is in
## how the RECEIVER renders a remote shot. The receiver gets exactly
## two updates per stroke — one "shot" (striker pos + dir + power)
## and one end-of-shot "state" snapshot — and replays the shot
## through its own local physics. Four defects made that replay
## choppy (each check below fails on the unfixed code):
##   (m1) SPEED: the shot carries `power` only, and _shoot computes
##       the velocity from the RECEIVER's own equipped striker
##       (ShopData.max_speed(Save.equipped_striker), force 100-115).
##       With different strikers equipped the receiver replays every
##       remote shot up to 15% too fast/slow — wrong trajectory,
##       wrong pockets, different settle time, big end correction.
##   (m2) SNAP: _on_remote_state assigns piece positions directly,
##       so any residual divergence teleports pieces in one frame.
##   (m3) DROP: _on_remote_shot returns early unless phase ==
##       "place", so a shot arriving while the previous replay is
##       still settling is silently dropped — pieces freeze until the
##       end snapshot teleports them.
##   (m4) RELAY END TO END: the same faults through the real
##       Broadcast relay (two NetClients + fake bus, like
##       webrtc_relay_test r2/r7): the waiting striker sits on the
##       wrong baseline, the replay speed is wrong, and the end
##       snapshot snaps the board.
##   (m5) GLIDE: _on_remote_shot teleports the striker to the
##       shooter's slide position (sx) in one frame.
## The fix (scripts/match.gd only): the shot carries the shooter's
## true speed ("spd"); the online-2p waiting striker sits on the
## SHOOTER's baseline, which is where the absolute-space protocol
## shoots from once the received shot is mirrored to the opposite
## side (v8.5 — each phone renders itself at the bottom and the
## opponent at the top); a mid-settle remote shot is queued and
## played when the board is free; the state snapshot eases in over
## 0.2 s; the striker glides to the mirrored (sx, sy) before the shot
## starts. Every check below is mirror-aware: a receiver's board is
## the 180° mirror of the shooter's, and a receiver's replay runs the
## mirrored direction at the shooter's speed.
## Run: godot --headless --path . res://tests/relay_motion_test.tscn
## Exit 0 = all pass, 1 = any fail.

var _passed := 0
var _failed := 0
var _skipped := 0
var _done := false
var _wait := 0.0

const MATCH_ID := "relay-motion-match-1"
const USER_A := "user-a-motion"
const USER_B := "user-b-motion"

var _players: Array = [
	{"id": USER_A, "name": "Ana", "level": 5, "stake": 0, "seat": 0},
	{"id": USER_B, "name": "Ben", "level": 5, "stake": 0, "seat": 1},
]

## Fake Supabase: the surface Net touches on the match path, per peer.
## (Same minimal fake as webrtc_relay_test — send_broadcast records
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
	if _wait > 120.0:
		print("[MotionTest] TIMEOUT")
		_failed += 1
		print("FAIL: motion: test timed out before finishing")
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
	print("=== motion: %d passed, %d failed, %d skipped ===" % [_passed, _failed, _skipped])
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

## The Broadcast bus (same join-gated delivery as webrtc_relay_test):
## every newly sent message reaches the other peer only if that peer
## already joined the match channel, via the real parse_message.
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

## A match board, engine-driven stepping DISABLED so the test drives
## _physics_process/_process manually with exact deltas. setup() runs
## BEFORE add_child (Main's contract); stakes are 0 so no coins move.
func _make_board(net: Node, breaker: int) -> MatchScreen:
	var ms := MatchScreen.new()
	ms.setup("online", 0, Stakes.band_for_stake(0), "Ben", 5, net, breaker, 0, 0)
	add_child(ms)
	ms.set_process(false)
	ms.set_physics_process(false)
	await _frames(3)
	return ms

## Step one board's physics until its shot settles (or the cap).
## Returns ticks run.
func _step_until_settled(ms: MatchScreen, max_ticks: int = 900) -> int:
	var n := 0
	while ms.phase == "shooting" and n < max_ticks:
		ms._physics_process(1.0 / 60.0)
		n += 1
	return n

func _striker_pos(ms: MatchScreen) -> Vector2:
	return (ms.pieces[ms.pieces.size() - 1] as Dictionary)["pos"]

func _piece_positions(ms: MatchScreen) -> Array:
	var out: Array = []
	for p in ms.pieces:
		out.append((p as Dictionary)["pos"])
	return out

func _piece_active(ms: MatchScreen) -> Array:
	var out: Array = []
	for p in ms.pieces:
		out.append(bool((p as Dictionary)["active"]))
	return out

## Max distance between two boards' pieces (same setup order), plus a
## huge penalty when a piece's active flag disagrees.
func _max_piece_diff(a: MatchScreen, b: MatchScreen) -> float:
	var worst := 0.0
	for i in range(mini(a.pieces.size(), b.pieces.size())):
		var pa: Dictionary = a.pieces[i]
		var pb: Dictionary = b.pieces[i]
		if bool(pa["active"]) != bool(pb["active"]):
			worst = maxf(worst, 1000.0)
		else:
			worst = maxf(worst, (pa["pos"] as Vector2).distance_to(pb["pos"] as Vector2))
	return worst

## v8.5: the 180° board mirror (board centre 360, 590) — the
## receiver's board is the mirror of the shooter's, so a cross-phone
## comparison mirrors one side first.
func _mirror_pos(p: Vector2) -> Vector2:
	return Vector2(720.0 - p.x, 1180.0 - p.y)

## Max distance between board a's pieces and board b's pieces MIRRORED
## (v8.5 opposite sides: b renders the same game from the other side).
func _max_piece_diff_mirrored(a: MatchScreen, b: MatchScreen) -> float:
	var worst := 0.0
	for i in range(mini(a.pieces.size(), b.pieces.size())):
		var pa: Dictionary = a.pieces[i]
		var pb: Dictionary = b.pieces[i]
		if bool(pa["active"]) != bool(pb["active"]):
			worst = maxf(worst, 1000.0)
		else:
			worst = maxf(worst, (pa["pos"] as Vector2).distance_to(_mirror_pos(pb["pos"])))
	return worst

## Max distance between board a's COINS and board b's coins MIRRORED
## (v8.5: the striker is excluded — each phone re-places it on its
## OWN next-turn baseline after a resolve, so it never matches).
func _max_coin_diff_mirrored(a: MatchScreen, b: MatchScreen) -> float:
	var worst := 0.0
	for i in range(mini(a.pieces.size(), b.pieces.size())):
		var pa: Dictionary = a.pieces[i]
		var pb: Dictionary = b.pieces[i]
		if String(pa["kind"]) == "striker":
			continue
		if bool(pa["active"]) != bool(pb["active"]):
			worst = maxf(worst, 1000.0)
		else:
			worst = maxf(worst, (pa["pos"] as Vector2).distance_to(_mirror_pos(pb["pos"])))
	return worst

# -------------------------------------------------------------------- run

func _run() -> void:
	var saved_striker := Save.equipped_striker
	await _test_shot_speed_fidelity()
	await _test_state_snapshot_interpolates()
	await _test_state_keeps_striker_on_new_baseline()
	await _test_queued_remote_shot()
	await _test_remote_shot_glides_striker()
	await _test_state_restarts_striker_glide()
	await _test_relay_end_to_end_motion()
	Save.equipped_striker = saved_striker
	_finish()

# --------------------------------------------------------------------- m1

func _test_shot_speed_fidelity() -> void:
	# The shooter has the diamond striker (force 115); the receiver
	# has the classic (force 100). Same shot, same power — the
	# receiver must replay at the SHOOTER's speed.
	var dir := Vector2(0.0, -1.0)
	var power := 0.6
	var spd_shooter := power * ShopData.max_speed("diamond") # 1035 px/s
	Save.equipped_striker = "diamond"
	var a := await _make_board(null, 0)
	a._shoot(dir, power, true)
	# Dec 17 physics: impulse queued for the physics tick.
	var vel_a: Vector2 = a._pending_impulse
	_check("motion m1: shooter velocity uses the shooter's striker", absf(vel_a.y - (-spd_shooter)) < 1.0, str(vel_a))
	Save.equipped_striker = "classic"
	var b := await _make_board(null, 1)
	var shot := {"sx": 360.0, "sy": 799.0, "seat": 0, "dx": dir.x, "dy": dir.y, "power": power, "spd": spd_shooter}
	b._on_remote_shot(shot)
	# The striker glides to (sx, sy) first when far away (m5) — wait
	# for the shot to actually start before reading its velocity.
	for i in range(30):
		if b.phase == "shooting":
			break
		b._process(1.0 / 60.0)
	var vel_b: Vector2 = b._pending_impulse # Dec 17: queued for physics tick
	# v8.5: the shot arrives in the shooter's frame (bottom, dir up)
	# and replays MIRRORED here (top, dir down) at the shooter's
	# speed — same speed, opposite side.
	_check("motion m1: receiver replays at the SHOOTER's speed, not its own striker's", absf(vel_b.y - spd_shooter) < 1.0, "vel=%s want y=%s (classic alone would give %s)" % [str(vel_b), str(spd_shooter), str(power * ShopData.max_speed("classic"))])
	var ticks_a := _step_until_settled(a)
	var ticks_b := _step_until_settled(b)
	_check("motion m1: both replays settle", a.phase != "shooting" and b.phase != "shooting", "a=%s b=%s" % [a.phase, b.phase])
	# v8.5: the raw mirrored replays do NOT agree to 1 px — the
	# fixed-step solver resolves collisions in index order, so a
	# mirrored break scatters ~200 px apart (probe-verified, same
	# pocketed sets). The design's guarantee is the SNAPSHOT: the
	# shooter's end-of-shot state is the one truth, and the receiver
	# eases to it. Feed A's snapshot to B and prove convergence.
	var snap := a._serialize_state()
	b._on_remote_state(snap)
	for i in range(30): # 0.5 s — the 0.2 s ease has finished
		b._process(1.0 / 60.0)
	var max_diff := _max_coin_diff_mirrored(a, b)
	_check("motion m1: receiver converges to the shooter's snapshot (mirror, <=0.5px)", max_diff <= 0.5, "max_diff=%s ticks a=%d b=%d" % [str(max_diff), ticks_a, ticks_b])
	_check("motion m1: receiver's striker sits on its OWN next-turn baseline (bottom)", _striker_pos(b).distance_to(Vector2(360.0, 799.0)) <= 1.0, "pos=%s" % str(_striker_pos(b)))
	a.queue_free()
	b.queue_free()
	await _frames(2)

# --------------------------------------------------------------------- m2

func _test_state_snapshot_interpolates() -> void:
	var ms := await _make_board(null, 1)
	var snap_pieces: Array = []
	for piece in ms.pieces:
		var d: Dictionary = (piece as Dictionary).duplicate()
		# v8.5: a snapshot travels in the PEER's frame — build it
		# from the peer's (mirrored) positions, then shift piece 0
		# 120 px in the peer's +x. The local target is the mirror
		# of that: the local piece ends 120 px the OTHER way.
		var mp := _mirror_pos(d["pos"])
		snap_pieces.append({"kind": d["kind"], "x": float(mp.x), "y": float(mp.y), "active": bool(d["active"])})
	snap_pieces[0]["x"] = float(snap_pieces[0]["x"]) + 120.0
	var snap_rules: Dictionary = (ms.rules_state as Dictionary).duplicate(true)
	snap_rules["turn"] = 0
	ms.phase = "place"
	var before: Vector2 = (ms.pieces[0] as Dictionary)["pos"]
	ms._on_remote_state({"pieces": snap_pieces, "rules": snap_rules, "is_break": false})
	var after: Vector2 = (ms.pieces[0] as Dictionary)["pos"]
	_check("motion m2: state snapshot does NOT teleport pieces (first frame <=15px)", after.distance_to(before) <= 15.0, "jump=%s" % str(after.distance_to(before)))
	var max_step := 0.0
	var prev := after
	for i in range(30): # 0.5 s of render clock
		ms._process(1.0 / 60.0)
		var cur: Vector2 = (ms.pieces[0] as Dictionary)["pos"]
		max_step = maxf(max_step, cur.distance_to(prev))
		prev = cur
	var final_pos: Vector2 = (ms.pieces[0] as Dictionary)["pos"]
	_check("motion m2: snapshot glides in small steps (<=15px/frame)", max_step <= 15.0, "max_step=%s" % str(max_step))
	_check("motion m2: snapshot converges to the mirrored target (<=0.5px)", final_pos.distance_to(Vector2(before.x - 120.0, before.y)) <= 0.5, "final=%s want=%s" % [str(final_pos), str(Vector2(before.x - 120.0, before.y))])
	ms.queue_free()
	await _frames(2)

# --------------------------------------------------------------------- m6

## Regression guard for the sync-target ordering in _on_remote_state:
## the snapshot's targets must be built AFTER _place_striker_for_turn
## moves the striker — otherwise the ease drags the striker back to
## where it rested before the resync. In 4p the baselines differ per
## seat, so a turn change (seat 0 -> seat 1) is the case that proves
## it: the striker must END on the new (top) baseline, not slide back
## to the bottom one. (The original snap code passed this trivially;
## the first ease implementation failed it — the targets were captured
## before placement.)
func _test_state_keeps_striker_on_new_baseline() -> void:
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
	_check("motion m6: 4p board starts with the striker on the bottom baseline", _striker_pos(ms).distance_to(Vector2(360.0, 799.0)) <= 1.0, "pos=%s" % str(_striker_pos(ms)))
	var snap_pieces: Array = []
	for piece in ms.pieces:
		var d: Dictionary = (piece as Dictionary).duplicate()
		snap_pieces.append({"kind": d["kind"], "x": float((d["pos"] as Vector2).x), "y": float((d["pos"] as Vector2).y), "active": bool(d["active"])})
	var snap_rules: Dictionary = (ms.rules_state as Dictionary).duplicate(true)
	snap_rules["turn"] = 1
	ms.phase = "place"
	ms._on_remote_state({"pieces": snap_pieces, "rules": snap_rules, "is_break": false})
	for i in range(30): # 0.5 s — any ease has finished
		ms._process(1.0 / 60.0)
	_check("motion m6: state resync leaves the striker on the NEW baseline (top)", _striker_pos(ms).distance_to(Vector2(360.0, 381.0)) <= 1.0, "pos=%s" % str(_striker_pos(ms)))
	ms.queue_free()
	await _frames(2)

# --------------------------------------------------------------------- m3

func _test_queued_remote_shot() -> void:
	var shot2 := {"sx": 360.0, "sy": 798.85, "seat": 0, "dx": 0.0, "dy": -1.0, "power": 0.5, "spd": 750.0}
	var ms := await _make_board(null, 1)
	ms.phase = "shooting" # a replay is still in flight
	ms._on_remote_shot(shot2)
	# The in-flight shot pocketed an own coin (white: seat 1 breaks),
	# so the turn stays with the remote player and the queued shot is
	# still valid when the board settles.
	ms._shot_pocketed = [{"kind": "white"}]
	ms._shot_striker_pocketed = false
	ms._resolve_shot()
	var vel: Vector2 = ms._pending_impulse # Dec 17: queued for physics tick
	_check("motion m3: queued remote shot plays after the board settles", ms.phase == "shooting", "phase=%s" % ms.phase)
	# v8.5: the queued shot replays MIRRORED (top, dir down).
	_check("motion m3: queued shot uses its own speed", absf(vel.y - 750.0) < 1.0 and absf(vel.x) < 1.0, "vel=%s" % str(vel))
	# Negative case: the turn passed to us while it waited — the
	# queued shot must be dropped, never played late.
	var ms2 := await _make_board(null, 1)
	ms2.phase = "shooting"
	ms2._on_remote_shot(shot2)
	ms2._shot_pocketed = []
	ms2._shot_striker_pocketed = false
	ms2._resolve_shot()
	_check("motion m3: queued shot is dropped when the turn moved on", ms2.phase == "place", "phase=%s" % ms2.phase)
	ms.queue_free()
	ms2.queue_free()
	await _frames(2)

# --------------------------------------------------------------------- m5

func _test_remote_shot_glides_striker() -> void:
	# The receiver owns the diamond striker here, so the shot's own
	# speed (750) differs from what the local striker would give
	# (0.5 x 1725 = 862.5) — the speed check must fail pre-fix too.
	Save.equipped_striker = "diamond"
	var ms := await _make_board(null, 1)
	# v8.5: the striker waits at TOP-centre (the remote player's
	# side); the remote shot starts 160 px to the right of it —
	# the mirror of the sender's bottom-left (200, 798.85).
	var shot := {"sx": 200.0, "sy": 798.85, "seat": 0, "dx": 0.0, "dy": -1.0, "power": 0.5, "spd": 750.0}
	var before := _striker_pos(ms)
	ms._on_remote_shot(shot)
	var at_call := _striker_pos(ms)
	_check("motion m5: remote shot does NOT teleport the striker to its start", at_call.distance_to(before) <= 15.0, "moved=%s (before=%s at_call=%s)" % [str(at_call.distance_to(before)), str(before), str(at_call)])
	_check("motion m5: shot waits for the glide (not shooting yet)", ms.phase == "place", "phase=%s" % ms.phase)
	var max_step := 0.0
	var prev := at_call
	var started := false
	for i in range(30):
		ms._process(1.0 / 60.0)
		var cur := _striker_pos(ms)
		max_step = maxf(max_step, cur.distance_to(prev))
		prev = cur
		if ms.phase == "shooting":
			started = true
			break
	var vel: Vector2 = ms._pending_impulse # Dec 17: queued for physics tick
	_check("motion m5: glide moves in small steps (<=30px/frame)", max_step <= 30.0, "max_step=%s" % str(max_step))
	_check("motion m5: shot starts after the glide, from the shot's own mirrored spot", started and _striker_pos(ms).distance_to(Vector2(520.0, 381.15)) <= 1.0, "started=%s pos=%s" % [str(started), str(_striker_pos(ms))])
	_check("motion m5: glided shot uses its own speed", absf(vel.y - 750.0) < 1.0, "vel=%s" % str(vel))
	Save.equipped_striker = "classic"
	ms.queue_free()
	await _frames(2)

# --------------------------------------------------------------------- m7

## A state snapshot arriving mid-glide must NOT kill the gliding shot:
## the glide restarts from the new placement and the shot still plays
## (unless the resync moved the turn to us). The current shot's own
## state only comes at settle, seconds later, so this needs a stale
## state to trigger — the guard is that the shot survives one.
func _test_state_restarts_striker_glide() -> void:
	Save.equipped_striker = "classic"
	var ms := await _make_board(null, 1)
	var shot := {"sx": 200.0, "sy": 798.85, "seat": 0, "dx": 0.0, "dy": -1.0, "power": 0.5, "spd": 750.0}
	ms._on_remote_shot(shot)
	for i in range(3): # glide partway (striker leaves the centre)
		ms._process(1.0 / 60.0)
	# v8.5: the glide runs from top-centre toward the mirrored shot
	# spot (520, 381.15) — rightwards, not leftwards.
	_check("motion m7: glide is running before the state", ms.phase == "place" and _striker_pos(ms).x > 370.0, "phase=%s pos=%s" % [ms.phase, str(_striker_pos(ms))])
	var snap_pieces: Array = []
	for piece in ms.pieces:
		var d: Dictionary = (piece as Dictionary).duplicate()
		# v8.5: the snapshot travels in the PEER's frame — mirror
		# each position, so the ease targets the current board and
		# the test proves the glide survives, not a coin jump.
		var mp := _mirror_pos(d["pos"])
		snap_pieces.append({"kind": d["kind"], "x": float(mp.x), "y": float(mp.y), "active": bool(d["active"])})
	var snap_rules: Dictionary = (ms.rules_state as Dictionary).duplicate(true)
	# Still the remote player's turn — written in the PEER's frame
	# (v8.4: snapshots travel in the sender's frame; turn 0 there
	# is the peer's own turn, which is seat 1 here).
	snap_rules["turn"] = 0
	ms._on_remote_state({"pieces": snap_pieces, "rules": snap_rules, "is_break": false})
	var started := false
	for i in range(30):
		ms._process(1.0 / 60.0)
		if ms.phase == "shooting":
			started = true
			break
	var vel: Vector2 = ms._pending_impulse # Dec 17: queued for physics tick
	_check("motion m7: shot survives a mid-glide state and still starts", started, "phase=%s" % ms.phase)
	_check("motion m7: restarted shot starts from the shot's own mirrored spot", _striker_pos(ms).distance_to(Vector2(520.0, 381.15)) <= 1.0, "pos=%s" % str(_striker_pos(ms)))
	_check("motion m7: restarted shot uses its own speed", absf(vel.y - 750.0) < 1.0, "vel=%s" % str(vel))
	ms.queue_free()
	await _frames(2)

# --------------------------------------------------------------------- m4

func _test_relay_end_to_end_motion() -> void:
	# Breaker seat 0, so A (seat 0) breaks and B replays over the relay.
	var match_id := MATCH_ID
	var tries := 0
	while P2PSignalling.breaker_seat_for_match(match_id, 2) != 0 and tries < 20:
		match_id = "relay-motion-match-%d" % (tries + 2)
		tries += 1
	_check("motion m4: test match has breaker seat 0", P2PSignalling.breaker_seat_for_match(match_id, 2) == 0, match_id)
	_make_pair()
	_net_a._begin_p2p_match(match_id, _players)
	_net_b._begin_p2p_match(match_id, _players)
	_pump_match(match_id)
	await _frames(3)
	for i in range(20): # hello retry (same race r5 covers), up to ~10 s
		if _matched.has("NetA") and _matched.has("NetB"):
			break
		await get_tree().create_timer(0.5).timeout
		_pump_match(match_id)
		await _frames(1)
	_check("motion m4: matched on both sides over the relay", _matched.has("NetA") and _matched.has("NetB"), str(_matched))
	if not _matched.has("NetA") or not _matched.has("NetB"):
		await _teardown_pair()
		return
	var pa: Dictionary = _matched["NetA"]
	var pb: Dictionary = _matched["NetB"]
	# A shoots with the classic striker (100); B owns the diamond
	# (115), so without the fix B replays 15% too fast and the
	# shooter's end snapshot has to teleport B's board to catch up.
	var saved := Save.equipped_striker
	Save.equipped_striker = "classic"
	var ms_a := await _make_board(_net_a, 0 if bool(pa.get("you_break", true)) else 1)
	Save.equipped_striker = "diamond"
	var ms_b := await _make_board(_net_b, 0 if bool(pb.get("you_break", true)) else 1)
	# v8.5 Fix 2: B's waiting striker must already sit on the TOP
	# baseline — the shot starts there, mirrored from A's bottom
	# (pre-v8.5 it waited on the bottom baseline; the striker only
	# switched sides when the shot arrived).
	_check("motion m4: receiver's waiting striker sits on the shooter's (top) baseline", _striker_pos(ms_b).distance_to(Vector2(360.0, 381.0)) <= 1.0, "waiting=%s" % str(_striker_pos(ms_b)))
	Save.equipped_striker = "classic"
	ms_a._shoot(Vector2(0.0, -1.0), 0.6, true) # A breaks; send_shot -> relay
	Save.equipped_striker = "diamond"
	_pump_match(match_id) # shot arrives on B; its board replays it
	await _frames(1)
	var vel_b: Vector2 = ms_b._pending_impulse # Dec 17: queued for physics tick
	# v8.5: the replay runs mirrored (top, dir down) at the shooter's
	# speed (900).
	_check("motion m4: relayed replay runs at the shooter's speed (900)", absf(vel_b.y - 900.0) < 1.0, "vel=%s" % str(vel_b))
	# Step both replays together, pumping the relay every tick: the
	# end-of-shot state snapshots flow here too. Sample B's COINS
	# every tick — a snap shows up as one huge step. (The striker is
	# excluded on purpose: _place_striker_for_turn re-places it on
	# the next turn's baseline after every shot, on the local phone
	# too — that jump is the game design, not a rendering defect.
	# Reactivated coins are excluded the same way: a foul return
	# legitimately reappears at the centre on both phones.)
	var max_step_b := 0.0
	var prev_b := _piece_positions(ms_b)
	var prev_active_b := _piece_active(ms_b)
	var ticks := 0
	while ticks < 900:
		if ms_a.phase == "shooting":
			ms_a._physics_process(1.0 / 60.0)
		if ms_b.phase == "shooting":
			ms_b._physics_process(1.0 / 60.0)
		ms_a._process(1.0 / 60.0)
		ms_b._process(1.0 / 60.0)
		_pump_match(match_id)
		var cur_b := _piece_positions(ms_b)
		var cur_active_b := _piece_active(ms_b)
		for i in range(mini(cur_b.size(), prev_b.size())):
			if String((ms_b.pieces[i] as Dictionary)["kind"]) == "striker":
				continue
			if not bool(prev_active_b[i]) or not bool(cur_active_b[i]):
				continue
			max_step_b = maxf(max_step_b, (cur_b[i] as Vector2).distance_to(prev_b[i] as Vector2))
		prev_b = cur_b
		prev_active_b = cur_active_b
		ticks += 1
		if ms_a.phase != "shooting" and ms_b.phase != "shooting":
			break
	# Drain: last snapshots + the 0.2 s ease must finish.
	for i in range(20):
		_pump_match(match_id)
		ms_a._process(1.0 / 60.0)
		ms_b._process(1.0 / 60.0)
	_check("motion m4: both replays settle", ms_a.phase != "shooting" and ms_b.phase != "shooting", "a=%s b=%s ticks=%d" % [ms_a.phase, ms_b.phase, ticks])
	_check("motion m4: receiver pieces never jump mid-replay (<=40px/tick)", max_step_b <= 40.0, "max_step_b=%s" % str(max_step_b))
	var max_diff := _max_piece_diff_mirrored(ms_a, ms_b)
	_check("motion m4: end boards agree after the relay resync (mirror, <=1px)", max_diff <= 1.0, "max_diff=%s" % str(max_diff))
	Save.equipped_striker = saved
	ms_a.queue_free()
	ms_b.queue_free()
	await _teardown_pair()
