extends Node

## Gesture reconciliation test (2026-11-30, user report 17:17-17:19):
## "drag the striker itself on the board to slide it side to side,
## exactly like before" AND "the separate track underneath" AND side /
## back aim shots must ALL work at once. The conflict: a side-aim
## slingshot pull is purely horizontal, the same as a slide drag —
## geometry alone cannot separate them. The v4 scheme separates them
## by TIME + DIRECTION:
##   * press the striker + drag right away ALONG the baseline -> slide
##     (the old striker drag, restored);
##   * press the striker + drag right away ACROSS the baseline -> aim
##     at once (the classic pull-back shot needs no hold);
##   * press the striker + HOLD it a moment -> aim is armed, then pull
##     ANY way (sideways / back / rebound) to aim;
##   * press the baseline away from the striker, or use the track
##     slider under the board -> slide immediately, as before.
## The track and the board striker stay two-way synced, and sliding is
## dead off-turn. Fail-before: on v3 code g1/g2/g3 fail — a sideways
## striker drag aimed instead of sliding.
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

# Direct _unhandled_input calls (logical coords, no input-scale
# transform — the same control the input test uses for handler logic).
func _press(m, pos: Vector2) -> void:
	var e := InputEventScreenTouch.new()
	e.position = pos
	e.pressed = true
	e.index = 0
	m._unhandled_input(e)

func _drag(m, pos: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.position = pos
	e.relative = Vector2.ZERO
	e.index = 0
	m._unhandled_input(e)

func _release(m, pos: Vector2) -> void:
	var e := InputEventScreenTouch.new()
	e.position = pos
	e.pressed = false
	e.index = 0
	m._unhandled_input(e)

## Simulate the user HOLDING the striker: wait ~450 ms of wall-clock
## time (frames run faster than real time headless, so frame counts
## cannot time it) while the match screen's _process arms aim once
## the press is AIM_ARM_MS old.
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
	# ---- g1: the old striker drag — press the striker, drag sideways right away -> SLIDE ----
	_reset_shot(m)
	_press(m, Vector2(360, 799))
	_drag(m, Vector2(410, 799))
	_drag(m, Vector2(460, 799))
	_check("g1: immediate sideways striker drag slides (not aims)", m._drag_mode == "slide", m._drag_mode)
	_check("g1: striker follows the slide to x 460", _approx(float(m._striker["pos"].x), 460.0, 5.0), str(m._striker["pos"]))
	_check("g1: no aim guide while sliding", not m.board_view.aim_visible)
	if slider != null:
		_check("g1: track handle follows the board slide (~0.758)", absf(float(slider.value) - 0.758) < 0.02, str(slider.value))
	_release(m, Vector2(460, 799))
	_check("g1: release after a slide fires no shot", m.phase == "place" and (m._striker["vel"] as Vector2).length() < 1.0, "phase=%s" % m.phase)
	# ---- g2: same the other way ----
	_reset_shot(m)
	_press(m, Vector2(360, 799))
	_drag(m, Vector2(260, 799))
	_check("g2: immediate sideways drag the other way slides too", m._drag_mode == "slide", m._drag_mode)
	_check("g2: striker follows the slide to x 260", _approx(float(m._striker["pos"].x), 260.0, 5.0), str(m._striker["pos"]))
	_release(m, Vector2(260, 799))
	_check("g2: release after a slide fires no shot", m.phase == "place" and (m._striker["vel"] as Vector2).length() < 1.0, "phase=%s" % m.phase)
	# ---- g3: round trip — track moves the striker, striker drag moves the handle back ----
	_reset_shot(m)
	if slider != null:
		slider._set_from_x(StrikerSlider.TRACK_LEFT + 0.25 * (StrikerSlider.TRACK_RIGHT - StrikerSlider.TRACK_LEFT))
		_check("g3: track tap to 0.25 moves the striker to x 263", _approx(float(m._striker["pos"].x), 263.0, 5.0), str(m._striker["pos"]))
		_press(m, Vector2(263, 799))
		_drag(m, Vector2(400, 799))
		_check("g3: striker drag from the track position slides", m._drag_mode == "slide" and _approx(float(m._striker["pos"].x), 400.0, 5.0), "%s %s" % [m._drag_mode, str(m._striker["pos"])])
		_check("g3: handle follows back (~0.603)", absf(float(slider.value) - 0.603) < 0.02, str(slider.value))
		_release(m, Vector2(400, 799))
	else:
		_check("g3: slider present for the round trip", false)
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
	var v7: Vector2 = m._striker["vel"]
	_check("g7: shot still fires sideways with the line off", m.phase == "shooting" and v7.x < -50.0, "phase=%s vel=%s" % [m.phase, str(v7)])
	m._on_aim_toggle(true)
	_check("g7: toggle ON restores the guide", m.board_view.aim_mode == "full", m.board_view.aim_mode)
	# ---- g8: slide disabled off-turn (striker drag + slider both) ----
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
	# ---- g9: left seat (4p) — vertical drag slides, held horizontal pull aims ----
	var m4 := MatchScreen.new()
	m4.setup_4p(_roster(), 2, 0, null)
	add_child(m4)
	await _frames(2)
	m4.rules_state["turn"] = 2
	m4.phase = "place"
	m4._place_striker_for_turn()
	var s2: Vector2 = m4._striker["pos"]
	_check("g9: seat-2 striker on the left baseline", s2.distance_to(Vector2(151, 590)) < 1.0, str(s2))
	_press(m4, s2)
	_drag(m4, s2 + Vector2(0, 50))
	_drag(m4, s2 + Vector2(0, 100))
	_check("g9: seat-2 immediate vertical drag slides along its baseline", m4._drag_mode == "slide", m4._drag_mode)
	_check("g9: seat-2 striker slides down its baseline", _approx(float(m4._striker["pos"].y), 690.0, 5.0) and _approx(float(m4._striker["pos"].x), 151.0), str(m4._striker["pos"]))
	_release(m4, s2 + Vector2(0, 100))
	_check("g9: seat-2 slide release fires no shot", m4.phase == "place" and (m4._striker["vel"] as Vector2).length() < 1.0, "phase=%s" % m4.phase)
	m4.rules_state["turn"] = 2
	m4.phase = "place"
	m4._place_striker_for_turn()
	_press(m4, m4._striker["pos"])
	await _hold(m4)
	_drag(m4, m4._striker["pos"] + Vector2(100, 0))
	_check("g9: seat-2 held horizontal pull aims", m4._drag_mode == "aim", m4._drag_mode)
	_check("g9: seat-2 held aim points back (left)", _approx_vec(m4._aim_dir, Vector2(-1, 0)), str(m4._aim_dir))
	_release(m4, m4._striker["pos"] + Vector2(100, 0))
	var v9: Vector2 = m4._striker["vel"]
	_check("g9: seat-2 release fires the shot backward", m4.phase == "shooting" and v9.x < -50.0, "phase=%s vel=%s" % [m4.phase, str(v9)])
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
