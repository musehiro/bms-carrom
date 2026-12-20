extends Node

## Gesture test — Dec 18 slider-only positioning (user screenshot
## 6475, supersedes the Nov 30 gesture reconciliation): the disc
## sits on the board and must NOT be dragged side to side on the
## board itself. Side-to-side positioning is ONLY the bottom
## slider; a press on the disc is an aim pull in any direction
## (side/back included), a press elsewhere on the board does
## nothing, and the slider drag is relative (no tap jump).
## Run headless: godot --headless --path . res://tests/gesture_reconcile_test.tscn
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
		print("[GestureReconcileTest] TIMEOUT")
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

func _approx(a: float, b: float, tol: float = 1.0) -> bool:
	return absf(a - b) <= tol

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

# Direct _unhandled_input calls; test positions are BOARD coords,
# converted through the match's own inverse (scaled, dropped board)
# so the handler sees exactly what a phone touch delivers.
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
## the press is AIM_ARM_MS old.
func _touch(pos: Vector2, pressed: bool) -> InputEventScreenTouch:
	var e := InputEventScreenTouch.new()
	e.position = pos
	e.pressed = pressed
	e.index = 0
	return e

func _drag_ev(pos: Vector2) -> InputEventScreenDrag:
	var e := InputEventScreenDrag.new()
	e.position = pos
	e.relative = Vector2.ZERO
	e.index = 0
	return e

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
	var slider = m.get("_striker_slider")
	_check("g0: slider exists on the match screen", slider != null)
	# ---- g1: sideways disc drag = aim pull, disc never slides ----
	_reset_shot(m)
	_press(m, Vector2(360, 799))
	_drag(m, Vector2(410, 799))
	_drag(m, Vector2(460, 799))
	_check("g1: immediate sideways disc drag aims (not slides)", m._drag_mode == "aim", m._drag_mode)
	_check("g1: disc stays put while aiming sideways", _approx(float(m._striker["pos"].x), 360.0, 1.0), str(m._striker["pos"]))
	_check("g1: aim guide visible on the side pull", m.board_view.aim_visible)
	_drag(m, Vector2(360, 799))
	_release(m, Vector2(360, 799))
	_check("g1: cancelled pull fires no shot", m.phase == "place" and (m._striker["vel"] as Vector2).length() < 1.0, "phase=%s" % m.phase)
	# ---- g2: same the other way ----
	_reset_shot(m)
	_press(m, Vector2(360, 799))
	_drag(m, Vector2(260, 799))
	_check("g2: sideways drag the other way aims too", m._drag_mode == "aim", m._drag_mode)
	_check("g2: disc stays put", _approx(float(m._striker["pos"].x), 360.0, 1.0), str(m._striker["pos"]))
	_drag(m, Vector2(360, 799))
	_release(m, Vector2(360, 799))
	_check("g2: cancelled pull fires no shot", m.phase == "place" and (m._striker["vel"] as Vector2).length() < 1.0, "phase=%s" % m.phase)
	# ---- g3: slider is the only positioning; board baseline press
	# does nothing; slider press never jumps the disc ----
	_reset_shot(m)
	if slider != null:
		var cy: float = slider.track_y_local
		slider._gui_input(_touch(Vector2(500, cy), true))
		_check("g3: slider press far from handle does not jump disc", _approx(float(m._striker["pos"].x), 360.0, 1.0), str(m._striker["pos"]))
		slider._input(_drag_ev(Vector2(360, cy)))
		_check("g3: relative slider drag moves disc left (~242)", _approx(float(m._striker["pos"].x), 242.0, 5.0), str(m._striker["pos"]))
		slider._input(_touch(Vector2(360, cy), false))
		_press(m, Vector2(500, 799))
		_drag(m, Vector2(300, 799))
		_check("g3: board baseline drag does nothing", m._dragging == false and _approx(float(m._striker["pos"].x), 242.0, 5.0), "dragging=%s pos=%s" % [m._dragging, str(m._striker["pos"])])
		_release(m, Vector2(300, 799))
	else:
		_check("g3: slider present", false)
	# ---- g4: hold, then pull sideways -> side aim (striker stays put, shot fires left) ----
	_reset_shot(m)
	_press(m, Vector2(360, 799))
	await _hold(m)
	_check("g4: holding the striker arms aim", m._drag_mode == "aim", m._drag_mode)
	_drag(m, Vector2(410, 799))
	_drag(m, Vector2(460, 799))
	_check("g4: held sideways pull stays in aim mode", m._drag_mode == "aim", m._drag_mode)
	_check("g4: held side aim points left", _approx_vec(m._aim_dir, Vector2(-1, 0)), str(m._aim_dir))
	_check("g4: striker does not move while aiming", (m._striker["pos"] as Vector2).distance_to(Vector2(360, 799)) < 1.0, str(m._striker["pos"]))
	_check("g4: aim guide visible on a held side aim", m.board_view.aim_visible)
	_release(m, Vector2(460, 799))
	await _frames(2) # pending impulse applies on the next physics step
	var v4: Vector2 = m._striker["vel"]
	_check("g4: release fires the shot to the left", m.phase == "shooting" and v4.x < -50.0 and absf(v4.y) < 50.0, "phase=%s vel=%s" % [m.phase, str(v4)])
	# ---- g5: hold, then pull up -> back aim (shot fires backward) ----
	_reset_shot(m)
	_press(m, Vector2(360, 799))
	await _hold(m)
	_drag(m, Vector2(360, 749))
	_drag(m, Vector2(360, 699))
	_check("g5: held backward pull aims back (down)", _approx_vec(m._aim_dir, Vector2(0, 1)), str(m._aim_dir))
	_release(m, Vector2(360, 699))
	await _frames(2) # pending impulse applies on the next physics step
	var v5: Vector2 = m._striker["vel"]
	_check("g5: release fires the shot backward", m.phase == "shooting" and v5.y > 50.0 and absf(v5.x) < 50.0, "phase=%s vel=%s" % [m.phase, str(v5)])
	# ---- g6: immediate pull DOWN (across the baseline) aims at once — no hold needed ----
	_reset_shot(m)
	_press(m, Vector2(360, 799))
	_drag(m, Vector2(360, 849))
	_check("g6: immediate cross-baseline pull aims at once", m._drag_mode == "aim", m._drag_mode)
	_check("g6: pull-down aims up", _approx_vec(m._aim_dir, Vector2(0, -1)), str(m._aim_dir))
	_drag(m, Vector2(360, 920))
	_release(m, Vector2(360, 920))
	await _frames(2) # pending impulse applies on the next physics step
	var v6: Vector2 = m._striker["vel"]
	_check("g6: release fires the shot up", m.phase == "shooting" and v6.y < -50.0, "phase=%s vel=%s" % [m.phase, str(v6)])
	# ---- g7: AIM toggle OFF — held side aim still fires, guide stays off ----
	m._on_aim_toggle(false)
	_check("g7: toggle OFF hides the guide", m.board_view.aim_mode == "off", m.board_view.aim_mode)
	_reset_shot(m)
	_press(m, Vector2(360, 799))
	await _hold(m)
	_drag(m, Vector2(460, 799))
	_check("g7: held side aim still enters aim mode with the line off", m._drag_mode == "aim", m._drag_mode)
	_check("g7: guide mode stays off while aiming", m.board_view.aim_mode == "off", m.board_view.aim_mode)
	_release(m, Vector2(460, 799))
	await _frames(2) # pending impulse applies on the next physics step
	var v7: Vector2 = m._striker["vel"]
	_check("g7: shot still fires sideways with the line off", m.phase == "shooting" and v7.x < -50.0, "phase=%s vel=%s" % [m.phase, str(v7)])
	m._on_aim_toggle(true)
	_check("g7: toggle ON restores the guide", m.board_view.aim_mode == "full", m.board_view.aim_mode)
	# ---- g8: positioning/aim disabled off-turn (board + slider) ----
	_reset_shot(m)
	m.rules_state["turn"] = 1
	m._refresh_slider_state()
	var x_before := float(m._striker["pos"].x)
	_press(m, Vector2(360, 799))
	_drag(m, Vector2(460, 799))
	_check("g8: off-turn striker drag does not start", m._dragging == false, str(m._dragging))
	_check("g8: off-turn striker does not move", _approx(float(m._striker["pos"].x), x_before), str(m._striker["pos"]))
	_release(m, Vector2(460, 799))
	if slider != null:
		_check("g8: off-turn slider disabled", slider.slider_disabled == true)
	m.rules_state["turn"] = 0
	m._refresh_slider_state()
	# ---- g9: left seat (4p) — vertical disc drag aims, never slides ----
	var m4 := MatchScreen.new()
	m4.setup_4p(_roster(), 3, 0, null)
	add_child(m4)
	await _frames(2)
	m4.rules_state["turn"] = 3
	m4.phase = "place"
	m4._place_striker_for_turn()
	var s2: Vector2 = m4._striker["pos"]
	_check("g9: seat-3 striker on the left baseline", s2.distance_to(Vector2(151, 590)) < 1.0, str(s2))
	_press(m4, s2)
	_drag(m4, s2 + Vector2(0, 100))
	_check("g9: seat-3 vertical disc drag aims (not slides)", m4._drag_mode == "aim", m4._drag_mode)
	_check("g9: seat-3 disc stays put", (m4._striker["pos"] as Vector2).distance_to(s2) < 1.0, str(m4._striker["pos"]))
	_drag(m4, s2)
	_release(m4, s2)
	_check("g9: cancelled pull fires no shot", m4.phase == "place" and (m4._striker["vel"] as Vector2).length() < 1.0, "phase=%s" % m4.phase)
	m4.rules_state["turn"] = 3
	m4.phase = "place"
	m4._place_striker_for_turn()
	_press(m4, m4._striker["pos"])
	await _hold(m4)
	_drag(m4, m4._striker["pos"] + Vector2(100, 0))
	_check("g9: seat-3 held horizontal pull aims", m4._drag_mode == "aim", m4._drag_mode)
	_check("g9: seat-3 held aim points back (left)", _approx_vec(m4._aim_dir, Vector2(-1, 0)), str(m4._aim_dir))
	_release(m4, m4._striker["pos"] + Vector2(100, 0))
	await _frames(2) # pending impulse applies on the next physics step
	var v9: Vector2 = m4._striker["vel"]
	_check("g9: seat-3 release fires the shot backward", m4.phase == "shooting" and v9.x < -50.0, "phase=%s vel=%s" % [m4.phase, str(v9)])
	m4.queue_free()
	# ---- g10: a plain tap on the striker does nothing ----
	_reset_shot(m)
	_press(m, Vector2(360, 799))
	_release(m, Vector2(360, 799))
	_check("g10: tap on the striker fires no shot", m.phase == "place" and (m._striker["vel"] as Vector2).length() < 1.0, "phase=%s" % m.phase)
	_check("g10: tap leaves the striker where it was", (m._striker["pos"] as Vector2).distance_to(Vector2(360, 799)) < 1.0, str(m._striker["pos"]))
	# ---- g11: tiny jitter inside the deadzone resolves nothing ----
	_reset_shot(m)
	_press(m, Vector2(360, 799))
	_drag(m, Vector2(365, 799))
	_check("g11: 5 px jitter stays pending (neither slide nor aim)", m._drag_mode == "pending", m._drag_mode)
	_check("g11: jitter does not move the striker", (m._striker["pos"] as Vector2).distance_to(Vector2(360, 799)) < 1.0, str(m._striker["pos"]))
	_release(m, Vector2(365, 799))
	_check("g11: release after jitter fires no shot", m.phase == "place" and (m._striker["vel"] as Vector2).length() < 1.0, "phase=%s" % m.phase)
	m.queue_free()
	_restore()
	_finish()

func _finish() -> void:
	if _done:
		return
	_done = true
	print("=== %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
