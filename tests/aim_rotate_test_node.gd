extends Node

## Aim-rotation test (2026-11-30, user report): the aim could not be
## rotated to play side shots or back/rebound shots — a piece slightly
## to the side, or behind the striker's line, was unplayable. Two
## constraints caused it: (1) the aim gate in match.gd rejected any
## aim more than ~87 deg from straight into the board; (2) the drag
## classifier turned a sideways pull into a slide, so aim mode was
## never even entered for side shots. The fix: the striker IS the aim
## handle (press on it = aim in ANY direction) and the baseline IS
## the slide track (press on it away from the striker = slide).
##
## Dec 18 slider-only positioning (supersedes v4 gesture
## reconciliation): the disc cannot be dragged side to side on the
## board — positioning is the bottom slider alone. A press on the
## disc is an aim pull in ANY direction at once (side/back included,
## no hold needed); a press elsewhere on the board does nothing.
## Run headless: godot --headless --path . res://tests/aim_rotate_test.tscn
## Exit 0 = all pass, 1 = any fail.

var _passed := 0
var _failed := 0
var _done := false
var _wait := 0.0

var _orig_guide: String = "full"
var _orig_line_on := true
var _orig_assist_until := 0

func _ready() -> void:
	Save.player_name = "Test Player"
	Save.coins = 10000
	_run()

func _process(delta: float) -> void:
	if _done:
		return
	_wait += delta
	if _wait > 30.0:
		print("[AimRotateTest] TIMEOUT")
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

func _approx_vec(a: Vector2, b: Vector2, tol: float = 0.05) -> bool:
	return (a - b).length() <= tol

func _roster() -> Array:
	return [
		{"name": "Alice", "level": 5, "stake": 100, "seat": 0},
		{"name": "Bob", "level": 6, "stake": 100, "seat": 1},
		{"name": "Carol", "level": 5, "stake": 100, "seat": 2},
		{"name": "Dave", "level": 7, "stake": 100, "seat": 3},
	]

func _restore() -> void:
	Save.aim_guide = _orig_guide
	if Save.get("aim_line_on") != null:
		Save.aim_line_on = _orig_line_on
	Save.aim_assist_until = _orig_assist_until
	Save.save()

# Direct _unhandled_input calls; positions are BOARD coords,
# converted through the match inverse like a real phone touch.
func _press(m, pos: Vector2) -> void:
	var e := InputEventScreenTouch.new()
	e.position = m._to_screen_pos(pos)
	e.pressed = true
	e.index = 0
	m._unhandled_input(e)

func _drag(m, pos: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.position = m._to_screen_pos(pos)
	e.relative = Vector2.ZERO
	e.index = 0
	m._unhandled_input(e)

func _release(m, pos: Vector2) -> void:
	var e := InputEventScreenTouch.new()
	e.position = m._to_screen_pos(pos)
	e.pressed = false
	e.index = 0
	m._unhandled_input(e)

## Simulate the user HOLDING the striker: wait ~450 ms of wall-clock
## time (frames run faster than real time headless, so frame counts
## cannot time it) while the match screen's _process arms aim once
## the press is AIM_ARM_MS old. On unfixed code the wait is a harmless
## no-op — the press already aimed there.
func _hold(m) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 450:
		await get_tree().process_frame

func _reset_shot(m) -> void:
	m.phase = "place"
	m.rules_state["turn"] = m.local_seat
	m._place_striker_for_turn()
	m._dragging = false
	m._drag_mode = ""
	m._aim_power = 0.0
	m._aim_dir = Vector2.UP
	m.board_view.aim_visible = false

func _run() -> void:
	_orig_guide = String(Save.get("aim_guide"))
	_orig_line_on = bool(Save.get("aim_line_on")) if Save.get("aim_line_on") != null else true
	_orig_assist_until = int(Save.get("aim_assist_until"))
	Save.aim_guide = "full"
	Save.aim_line_on = true
	Save.aim_assist_until = 0
	var m := MatchScreen.new()
	m.setup("solo", 0, 0, "Bot", 1, null)
	add_child(m)
	await _frames(2)
	# ---- r1: side aim LEFT (finger pulls right) + guide follows ----
	_reset_shot(m)
	var s0: Vector2 = m._striker["pos"]
	_check("r1: striker starts on the bottom baseline", s0.distance_to(Vector2(360, 799)) < 1.0, str(s0))
	var coin = null
	var coin_orig := Vector2.ZERO
	for p in m.pieces:
		if p["kind"] == "white" and bool(p["active"]):
			coin = p
			coin_orig = p["pos"]
			break
	if coin != null:
		coin["pos"] = Vector2(150, 799)
	_press(m, Vector2(360, 799))
	await _hold(m) # sideways pull is ambiguous: hold to arm aim first
	_drag(m, Vector2(410, 799))
	_drag(m, Vector2(460, 799))
	_check("r1: sideways pull enters aim mode (not slide)", m._drag_mode == "aim", m._drag_mode)
	_check("r1: aim guide visible on a side aim", m.board_view.aim_visible)
	_check("r1: aim points left", _approx_vec(m._aim_dir, Vector2(-1, 0)), str(m._aim_dir))
	_check("r1: board guide follows the side aim", _approx_vec(m.board_view.aim_dir, Vector2(-1, 0)), str(m.board_view.aim_dir))
	_check("r1: striker does not move while aiming", (m._striker["pos"] as Vector2).distance_to(Vector2(360, 799)) < 1.0, str(m._striker["pos"]))
	if coin != null:
		var pred := BoardView.predict_hit(m._striker["pos"], m._aim_dir, m.pieces, 900.0)
		var hit = pred["hit_coin"]
		_check("r1: side aim predicts the side coin", hit != null and (hit["pos"] as Vector2).distance_to(Vector2(150, 799)) < 1.0, str(hit))
		_check("r1: side coin goes left", _approx_vec(pred["coin_dir"], Vector2(-1, 0)), str(pred["coin_dir"]))
	_release(m, Vector2(460, 799))
	await _frames(2) # pending impulse applies on the next physics step
	var v1: Vector2 = m._striker["vel"]
	_check("r1: release fires the shot to the left", m.phase == "shooting" and v1.x < -50.0 and absf(v1.y) < 50.0, "phase=%s vel=%s" % [m.phase, str(v1)])
	if coin != null:
		coin["pos"] = coin_orig
	# ---- r2: side aim RIGHT (finger pulls left) ----
	_reset_shot(m)
	_press(m, Vector2(360, 799))
	await _hold(m) # hold to arm aim — a bare sideways pull slides now
	_drag(m, Vector2(310, 799))
	_drag(m, Vector2(260, 799))
	_check("r2: sideways pull (other way) enters aim mode", m._drag_mode == "aim", m._drag_mode)
	_check("r2: aim points right", _approx_vec(m._aim_dir, Vector2(1, 0)), str(m._aim_dir))
	_release(m, Vector2(260, 799))
	await _frames(2) # pending impulse applies on the next physics step
	var v2: Vector2 = m._striker["vel"]
	_check("r2: release fires the shot to the right", m.phase == "shooting" and v2.x > 50.0 and absf(v2.y) < 50.0, "phase=%s vel=%s" % [m.phase, str(v2)])
	# ---- r3: back aim DOWN (finger pulls up — rebound off your own cushion) ----
	# No hold needed: pulling up runs ACROSS the baseline, so it aims at once.
	_reset_shot(m)
	_press(m, Vector2(360, 799))
	_drag(m, Vector2(360, 749))
	_drag(m, Vector2(360, 699))
	_check("r3: backward pull enters aim mode", m._drag_mode == "aim", m._drag_mode)
	_check("r3: aim points back (down, at your own cushion)", _approx_vec(m._aim_dir, Vector2(0, 1)), str(m._aim_dir))
	_check("r3: guide visible on a back aim", m.board_view.aim_visible)
	_release(m, Vector2(360, 699))
	await _frames(2) # pending impulse applies on the next physics step
	var v3: Vector2 = m._striker["vel"]
	_check("r3: release fires the shot backward", m.phase == "shooting" and v3.y > 50.0 and absf(v3.x) < 50.0, "phase=%s vel=%s" % [m.phase, str(v3)])
	# ---- r4: Dec 18 slider-only — baseline press does nothing ----
	_reset_shot(m)
	_press(m, Vector2(250, 799))
	_drag(m, Vector2(300, 799))
	_check("r4: baseline press starts no board drag", m._dragging == false, str(m._dragging))
	_check("r4: disc does not move on board drag", absf((m._striker["pos"] as Vector2).x - 360.0) < 1.0, str(m._striker["pos"]))
	_check("r4: no aim guide from a baseline press", not m.board_view.aim_visible)
	_release(m, Vector2(300, 799))
	_check("r4: release after board drag fires no shot", m.phase == "place" and (m._striker["vel"] as Vector2).length() < 1.0, "phase=%s" % m.phase)
	# ---- r5: up aim still works (regression — the shot everyone plays) ----
	# No hold needed: pulling down runs ACROSS the baseline, so it aims at once.
	_reset_shot(m)
	_press(m, Vector2(360, 799))
	_drag(m, Vector2(360, 849))
	_drag(m, Vector2(360, 920))
	_check("r5: pull-down still aims up", _approx_vec(m._aim_dir, Vector2(0, -1)), str(m._aim_dir))
	_release(m, Vector2(360, 920))
	await _frames(2) # pending impulse applies on the next physics step
	var v5: Vector2 = m._striker["vel"]
	_check("r5: release fires the shot up", m.phase == "shooting" and v5.y < -50.0, "phase=%s vel=%s" % [m.phase, str(v5)])
	# ---- r6: the AIM toggle still hides the guide on a side aim ----
	m._on_aim_toggle(false)
	_check("r6: toggle OFF hides the guide", m.board_view.aim_mode == "off", m.board_view.aim_mode)
	_reset_shot(m)
	_press(m, Vector2(360, 799))
	await _hold(m) # hold to arm aim — the toggle hides the guide, not the shot
	_drag(m, Vector2(460, 799))
	_check("r6: side aim still enters aim mode with the line off", m._drag_mode == "aim", m._drag_mode)
	_release(m, Vector2(460, 799))
	await _frames(2) # pending impulse applies on the next physics step
	var v6: Vector2 = m._striker["vel"]
	_check("r6: shot still fires with the line off", m.phase == "shooting" and v6.x < -50.0, "phase=%s vel=%s" % [m.phase, str(v6)])
	m._on_aim_toggle(true)
	_check("r6: toggle ON restores the guide", m.board_view.aim_mode == "full", m.board_view.aim_mode)
	# ---- r7: left seat (4p) — a backward shot off its own cushion ----
	var m4 := MatchScreen.new()
	m4.setup_4p(_roster(), 3, 0, null)
	add_child(m4)
	await _frames(2)
	m4.rules_state["turn"] = 3
	m4.phase = "place"
	m4._place_striker_for_turn()
	var s2: Vector2 = m4._striker["pos"]
	_check("r7: seat-3 striker on the left baseline", s2.distance_to(Vector2(151, 590)) < 1.0, str(s2))
	_press(m4, s2)
	await _hold(m4) # armed aim, as on the bottom seat
	_drag(m4, s2 + Vector2(50, 0))
	_drag(m4, s2 + Vector2(100, 0))
	_check("r7: seat-3 backward pull enters aim mode", m4._drag_mode == "aim", m4._drag_mode)
	_check("r7: seat-3 aim points back (left)", _approx_vec(m4._aim_dir, Vector2(-1, 0)), str(m4._aim_dir))
	_release(m4, s2 + Vector2(100, 0))
	await _frames(2) # pending impulse applies on the next physics step
	var v7: Vector2 = m4._striker["vel"]
	_check("r7: seat-3 release fires the shot backward", m4.phase == "shooting" and v7.x < -50.0, "phase=%s vel=%s" % [m4.phase, str(v7)])
	m4.queue_free()
	m.queue_free()
	_restore()
	# ---- h0: the press -> mode rule, pure (no screen needed) ----
	# Dispatched through the loaded script resource so this file still
	# parses on unfixed code (the helper does not exist there yet):
	# fail-before shows FAIL lines instead of a parse error.
	var match_scr: GDScript = load("res://scripts/match.gd")
	var has_helper := false
	for mm in match_scr.get_script_method_list():
		if String(mm.get("name", "")) == "drag_mode_for_press":
			has_helper = true
	_check("h0: drag_mode_for_press helper exists", has_helper)
	if has_helper:
		_check("h0: press on the striker aims", match_scr.call("drag_mode_for_press", Vector2(360, 799), Vector2(360, 799), 0) == "aim")
		_check("h0: press near the striker aims", match_scr.call("drag_mode_for_press", Vector2(360, 799), Vector2(400, 799), 0) == "aim")
		_check("h0: press on the baseline off the striker does nothing (slider-only)", match_scr.call("drag_mode_for_press", Vector2(360, 799), Vector2(200, 799), 0) == "")
		_check("h0: press off the baseline is neither", match_scr.call("drag_mode_for_press", Vector2(360, 799), Vector2(360, 400), 0) == "")
		_check("h0: left seat — press on the striker aims", match_scr.call("drag_mode_for_press", Vector2(151, 590), Vector2(151, 590), 2) == "aim")
		_check("h0: left seat — press on its baseline does nothing", match_scr.call("drag_mode_for_press", Vector2(151, 590), Vector2(151, 400), 2) == "")
	_finish()

func _finish() -> void:
	if _done:
		return
	_done = true
	print("=== %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
