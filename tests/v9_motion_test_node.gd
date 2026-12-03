extends Node

## v9-motion test (2026-12-03): the user's main point — "super
## smooth, no sticking; the opponent's moves show super smoothly;
## the disc travelling is super smooth". Every received motion must
## render as a CONTINUOUS GLIDE — positions advance in small steps
## with no jump above a small threshold per frame, never a teleport:
##   (m1) REMOTE SHOT GLIDE: a received shot's striker glides to the
##       shooter's slide position over several frames (smoothstep),
##       then the shot plays — no teleport to (sx, sy).
##   (m2) SETTLE GLIDE: the end-of-shot striker return to the next
##       baseline glides over ~0.25 s instead of snapping.
##   (m3) STATE EASE: an end-of-shot state snapshot eases in over
##       0.2 s (smoothstep) instead of teleporting pieces.
##   (m4) REMOTE AIM EASE: the opponent's live-aim striker follows
##       its target smoothly instead of snapping every message.
##   (m5) PUCK TRAVEL: a replayed remote shot's pieces move in small
##       fixed-step increments with no hitch/teleport.
## Run: godot --headless --path . res://tests/v9_motion_test.tscn
## Exit 0 = all pass, 1 = any fail.

var _passed := 0
var _failed := 0
var _done := false
var _wait := 0.0
var _coins0 := 0
var _name0 := ""

func _ready() -> void:
	_coins0 = Save.coins
	_name0 = Save.player_name
	Save.player_name = "Test Player"
	_run()

func _process(delta: float) -> void:
	if _done:
		return
	_wait += delta
	if _wait > 120.0:
		print("[V9MotionTest] TIMEOUT")
		_failed += 1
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
	Save.coins = _coins0
	Save.player_name = _name0
	Save.save()
	_done = true
	print("=== v9_motion: %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)

# ---------------------------------------------------------------- harness

func _make_board(p_mode: String, breaker: int) -> MatchScreen:
	var ms := MatchScreen.new()
	ms.setup(p_mode, 1, Stakes.band_for_stake(0), "Ben", 5, null, breaker, 0, 0)
	add_child(ms)
	ms.set_process(false)
	ms.set_physics_process(false)
	await _frames(3)
	return ms

func _striker_pos(ms: MatchScreen) -> Vector2:
	return (ms.pieces[ms.pieces.size() - 1] as Dictionary)["pos"]

func _step_until_settled(ms: MatchScreen, max_ticks: int = 900) -> int:
	var n := 0
	while ms.phase == "shooting" and n < max_ticks:
		ms._physics_process(1.0 / 60.0)
		n += 1
	return n

## Glide quality of a recorded position track: at least 3 distinct
## positions (it really moved over frames), no single-frame jump
## above `max_step`, and it ends at `target` (within 1.5 px).
func _glide_ok(track: Array, target: Vector2, max_step: float) -> Array:
	var distinct := 0
	var prev := Vector2.INF
	var worst := 0.0
	var monotonic := true
	var prev_d := INF
	for p in track:
		var pv: Vector2 = p
		if prev != Vector2.INF:
			var step := pv.distance_to(prev)
			worst = maxf(worst, step)
			if step > 1.0:
				distinct += 1
			var d := pv.distance_to(target)
			if d > prev_d + 1.0:
				monotonic = false
			prev_d = d
		prev = pv
	var end_ok := (track[track.size() - 1] as Vector2).distance_to(target) <= 1.5
	return [distinct >= 3 and worst <= max_step and end_ok and monotonic,
		"distinct=%d worst=%.1f end=%.1f mono=%s" % [distinct, worst,
			(track[track.size() - 1] as Vector2).distance_to(target), str(monotonic)]]

# ---------------------------------------------------------------- run

func _run() -> void:
	await _test_remote_shot_glide_and_travel()
	await _test_settle_glide()
	await _test_state_ease()
	await _test_remote_aim_ease()
	_finish()

func _test_remote_shot_glide_and_travel() -> void:
	# Opponent breaks (turn 1 = remote). Striker waits at the top
	# baseline centre (360, 381); the shot's slide position is the
	# far right end of that baseline (600, 381) — 240 px away.
	var ms := await _make_board("online", 1)
	_check("v9 motion: receiver starts on the remote turn",
		int(ms.rules_state["turn"]) == 1 and ms.phase == "place")
	var target := Vector2(600, 381)
	var sender := ms._mirror_remote_pos(target)
	ms._on_remote_shot({"sx": sender.x, "sy": sender.y, "dx": 0.0, "dy": -1.0,
		"power": 0.5, "spd": 500.0, "seq": 1, "from_seat": 1, "seat": 1}, false)
	var track: Array = []
	for i in range(30):
		ms._process(1.0 / 60.0)
		track.append(_striker_pos(ms))
		if ms.phase == "shooting":
			break
	var res: Array = _glide_ok(track, target, 120.0)
	_check("v9 motion: remote shot striker GLIDES (no teleport)", bool(res[0]), String(res[1]))
	_check("v9 motion: shot starts once the glide lands", ms.phase == "shooting",
		"phase=%s" % ms.phase)
	# Puck travel: replay the shot through the physics sim — every
	# piece moves in small fixed-step increments, never a teleport,
	# and the striker really travels.
	var worst := 0.0
	var prev: Array = []
	for p in ms.pieces:
		prev.append((p as Dictionary)["pos"])
	var striker_travel := 0.0
	var prev_striker := _striker_pos(ms)
	var n := 0
	while ms.phase == "shooting" and n < 900:
		ms._physics_process(1.0 / 60.0)
		n += 1
		for i in range(ms.pieces.size()):
			var cur: Vector2 = (ms.pieces[i] as Dictionary)["pos"]
			worst = maxf(worst, cur.distance_to(prev[i]))
			prev[i] = cur
		var sp := _striker_pos(ms)
		striker_travel += sp.distance_to(prev_striker)
		prev_striker = sp
	_check("v9 motion: puck travel has no hitch/teleport",
		worst < 60.0, "worst step=%.1f px" % worst)
	_check("v9 motion: the disc really travels",
		striker_travel > 100.0, "travel=%.1f px" % striker_travel)
	_check("v9 motion: replayed shot settles back to place",
		ms.phase == "place", "phase=%s" % ms.phase)
	ms.queue_free()
	await _frames(2)

func _test_settle_glide() -> void:
	var ms := await _make_board("solo", 0)
	# Park the striker mid-board, then resolve the settle placement.
	(ms.pieces[ms.pieces.size() - 1] as Dictionary)["pos"] = Vector2(200, 600)
	ms._place_striker_for_turn(true)
	var target := CarromPhysics.baseline_pos(0)
	var track: Array = []
	for i in range(25):
		ms._process(1.0 / 60.0)
		track.append(_striker_pos(ms))
	var res: Array = _glide_ok(track, target, 120.0)
	_check("v9 motion: end-of-shot settle GLIDES (no snap)", bool(res[0]), String(res[1]))
	ms.queue_free()
	await _frames(2)

func _test_state_ease() -> void:
	var ms := await _make_board("online", 1)
	# Fabricate the peer's snapshot in the SENDER's frame: every
	# piece mirrored (so it lands where it already is) except coin 0,
	# which is 80 px further along in the sender's frame — so on
	# receipt it must ease 80 px in -x, and nothing else may move.
	var st := ms._serialize_state()
	var snap_pieces: Array = []
	var coin0_expected := Vector2.ZERO
	for i in range(st["pieces"].size()):
		var sp: Dictionary = st["pieces"][i]
		var mp: Vector2 = ms._mirror_remote_pos(Vector2(float(sp["x"]), float(sp["y"])))
		if i == 0:
			mp.x += 80.0
			coin0_expected = ms._mirror_remote_pos(mp)
		snap_pieces.append({"kind": sp["kind"], "x": mp.x, "y": mp.y, "active": bool(sp["active"])})
	var rules := ms.rules_state.duplicate(true)
	rules["turn"] = 0 # sender frame: sender's turn 0 = my turn 1
	rules["breaker"] = 0
	var before: Array = []
	for p in ms.pieces:
		before.append((p as Dictionary)["pos"])
	ms._on_remote_state({"pieces": snap_pieces, "rules": rules, "is_break": false,
		"seq": 1, "from_seat": 1, "turn_time_max": 20.0})
	var track: Array = []
	for i in range(20):
		ms._process(1.0 / 60.0)
		track.append(((ms.pieces[0] as Dictionary)["pos"]))
	var res: Array = _glide_ok(track, coin0_expected, 60.0)
	_check("v9 motion: state snapshot EASES in (no teleport)", bool(res[0]), String(res[1]))
	var others_moved := 0.0
	for i in range(1, ms.pieces.size()):
		others_moved = maxf(others_moved, ((ms.pieces[i] as Dictionary)["pos"] as Vector2).distance_to(before[i]))
	_check("v9 motion: state ease moves only the changed piece",
		others_moved < 1.0, "moved=%.1f px" % others_moved)
	ms.queue_free()
	await _frames(2)

func _test_remote_aim_ease() -> void:
	var ms := await _make_board("online", 1)
	# The peer slides from the baseline centre to (220, 381) in my
	# frame: sender (500, 799) mirrors to (220, 381), 140 px away.
	# (The top baseline is y 381 — BASELINE_OFFSET 97 — not 308.)
	var target := Vector2(220, 381)
	var sender := ms._mirror_remote_pos(target)
	ms._on_remote_aim({"sx": sender.x, "sy": sender.y, "dx": 0.0, "dy": -1.0,
		"power": 0.5, "aiming": false})
	var track: Array = []
	for i in range(40):
		ms._process(1.0 / 60.0)
		track.append(_striker_pos(ms))
	var res: Array = _glide_ok(track, target, 60.0)
	_check("v9 motion: remote aim striker EASES (no snap)", bool(res[0]), String(res[1]))
	# The first step off the baseline must already be small — a snap
	# would put the whole 140 px in one frame.
	var first_step := (track[0] as Vector2).distance_to(Vector2(360, 381))
	_check("v9 motion: remote aim first frame is a small step",
		first_step < 60.0, "first step=%.1f px" % first_step)
	ms.queue_free()
	await _frames(2)
