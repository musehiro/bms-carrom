extends Node

## v10.1 striker-drag smoothness test (user 2026-12-03: the drag
## BREAKS / stutters mid-drag, and the aim flies around when the
## pull direction flips side to side). Root causes fixed here:
##   (a) the end-of-shot settle glide rewrote _striker["pos"] every
##       _process frame for 0.25 s and the slide path never
##       cancelled it — a drag started in that window fought the
##       glide (per-frame state reset vs live input);
##   (b) the pending slide-vs-aim resolver committed on the FIRST
##       drag event past the deadzone, comparing |dx| vs |dy| of
##       one noisy 14 px sample — a pull-down starting a few px
##       sideways locked to "slide", a slide starting slightly
##       diagonal locked to "aim";
##   (c) the 300 ms hold armed aim even when the finger had crept
##       along the baseline, so a slow slide armed aim mid-gesture;
##   (d) the aim direction was the pull normalised — near the
##       striker a few px of jitter swing it tens of degrees, and
##       pulling through the striker flips it 180° in one frame.
##       Below a 20 px pull the last good direction now holds.
##   (e) a remote state snapshot easing in mid-drag moved the
##       striker too (online) — the local drag owns it now.
## Run headless:
##   godot --headless --path . res://tests/striker_drag_smooth_test.tscn
## Exit 0 = all pass, 1 = any fail.

var _passed := 0
var _failed := 0
var _done := false
var _wait := 0.0

func _ready() -> void:
	Save.player_name = "Test Player"
	Save.coins = 10000
	_run()

func _process(delta: float) -> void:
	if _done:
		return
	_wait += delta
	if _wait > 60.0:
		print("[StrikerDragSmoothTest] TIMEOUT")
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

func _hold(m) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 450:
		await get_tree().process_frame

func _force_local_turn(m) -> void:
	m.rules_state["turn"] = m.local_seat
	m.phase = "place"
	m._place_striker_for_turn()
	m._refresh_slider_state()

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
	print("=== BMS Carrom v10.1 striker-drag smoothness tests ===")
	Save.aim_guide = "full"
	Save.aim_line_on = true
	Save.aim_assist_until = 0
	var m := MatchScreen.new()
	# Opponent breaks (p_breaker = 1) so the first-match tutorial
	# never arms — a random breaker would make the shot checks a
	# coin flip (the tutorial blocks local shots while it is up).
	m.setup("solo", 0, 0, "Bot", 1, null, 1)
	add_child(m)
	await _frames(2)
	_force_local_turn(m)
	# ---- s0: the basics still work (guard the resolver change) ----
	_reset_shot(m)
	_press(m, Vector2(360, 799))
	_drag(m, Vector2(410, 799))
	_check("s0: immediate sideways drag still slides", m._drag_mode == "slide", m._drag_mode)
	_check("s0: striker follows the slide to x 410", _approx(float(m._striker["pos"].x), 410.0, 5.0), str(m._striker["pos"]))
	_release(m, Vector2(410, 799))
	_reset_shot(m)
	_press(m, Vector2(360, 799))
	_drag(m, Vector2(360, 849))
	_check("s0: immediate pull-down still aims at once", m._drag_mode == "aim", m._drag_mode)
	_check("s0: pull-down aims up", _approx_vec(m._aim_dir, Vector2(0, -1)), str(m._aim_dir))
	_release(m, Vector2(360, 849))
	# The first 14 px of travel is the deadzone, so the resolving
	# drag legitimately catches the striker up 20 px in one step
	# (360 -> 380); the smoothness claim starts once the drag has
	# resolved, so step from there.
	_reset_shot(m)
	_press(m, Vector2(360, 799))
	_drag(m, Vector2(380, 799))
	_check("s1: the drag resolves to a slide at x 380", m._drag_mode == "slide" and _approx(float(m._striker["pos"].x), 380.0, 2.0), "%s %s" % [m._drag_mode, str(m._striker["pos"])])
	var xs: Array = [float(m._striker["pos"].x)]
	for step in range(1, 13):
		_drag(m, Vector2(380 + step * 10, 799))
		xs.append(float(m._striker["pos"].x))
	var monotonic := true
	var max_step := 0.0
	for i in range(1, xs.size()):
		var d: float = float(xs[i]) - float(xs[i - 1])
		if d < -0.5:
			monotonic = false
		max_step = maxf(max_step, absf(d))
	_check("s1: continuous slide never moves backward", monotonic, str(xs))
	_check("s1: no jump over 15 px per 10 px finger move", max_step <= 15.0, "max_step=%s" % str(max_step))
	_check("s1: continuous slide ends at x 500", _approx(float(m._striker["pos"].x), 500.0, 2.0), str(m._striker["pos"]))
	_release(m, Vector2(500, 799))
	# ---- s2: a near-diagonal drag stays pending, then resolves ----
	_reset_shot(m)
	_press(m, Vector2(360, 799))
	_drag(m, Vector2(380, 815))
	_check("s2: diagonal (20,16) stays pending (no coin flip)", m._drag_mode == "pending", m._drag_mode)
	_check("s2: pending diagonal does not move the striker", (m._striker["pos"] as Vector2).distance_to(Vector2(360, 799)) < 1.0, str(m._striker["pos"]))
	_drag(m, Vector2(420, 819))
	_check("s2: continuing along the baseline resolves to slide", m._drag_mode == "slide", m._drag_mode)
	_check("s2: resolved slide follows to x 420", _approx(float(m._striker["pos"].x), 420.0, 2.0), str(m._striker["pos"]))
	_release(m, Vector2(420, 819))
	_reset_shot(m)
	_press(m, Vector2(360, 799))
	_drag(m, Vector2(376, 819))
	_check("s2: diagonal (16,20) stays pending the other way", m._drag_mode == "pending", m._drag_mode)
	_drag(m, Vector2(380, 859))
	_check("s2: continuing across the baseline resolves to aim", m._drag_mode == "aim", m._drag_mode)
	_check("s2: resolved aim points up-left", _approx_vec(m._aim_dir, Vector2(-20, -60).normalized(), 0.05), str(m._aim_dir))
	_release(m, Vector2(380, 859))
	# ---- s3: a slow creep does NOT arm aim (hold needs stillness) ----
	_reset_shot(m)
	_press(m, Vector2(360, 799))
	_drag(m, Vector2(370, 799))
	_check("s3: 10 px creep stays pending (inside the deadzone)", m._drag_mode == "pending", m._drag_mode)
	await _hold(m)
	_check("s3: creeping finger does NOT arm aim after 450 ms", m._drag_mode == "pending", m._drag_mode)
	_drag(m, Vector2(410, 799))
	_check("s3: the creep resolves to a slide, not an aim", m._drag_mode == "slide", m._drag_mode)
	_check("s3: striker follows the slide to x 410", _approx(float(m._striker["pos"].x), 410.0, 5.0), str(m._striker["pos"]))
	_release(m, Vector2(410, 799))
	# ---- s3b: a truly still hold DOES arm aim (the old behaviour) ----
	_reset_shot(m)
	_press(m, Vector2(360, 799))
	await _hold(m)
	_check("s3b: still hold still arms aim", m._drag_mode == "aim", m._drag_mode)
	_drag(m, Vector2(410, 799))
	_check("s3b: held sideways pull aims left", _approx_vec(m._aim_dir, Vector2(-1, 0)), str(m._aim_dir))
	_release(m, Vector2(410, 799))
	# ---- s4: aim holds steady at short pulls, no 180 flip ----
	_reset_shot(m)
	_press(m, Vector2(360, 799))
	await _hold(m)
	_drag(m, Vector2(360, 819))
	_check("s4: 20 px pull-down aims straight up", _approx_vec(m._aim_dir, Vector2(0, -1)), str(m._aim_dir))
	_drag(m, Vector2(372, 812))
	_check("s4: short side-sweep (pull ~18) keeps the aim up", _approx_vec(m._aim_dir, Vector2(0, -1)), str(m._aim_dir))
	_check("s4: guide stays visible through the short sweep", m.board_view.aim_visible)
	_drag(m, Vector2(360, 784))
	_check("s4: pulling through the striker does NOT flip the aim 180", _approx_vec(m._aim_dir, Vector2(0, -1)), str(m._aim_dir))
	_drag(m, Vector2(380, 815))
	_check("s4: a long pull follows the finger again", _approx_vec(m._aim_dir, Vector2(-20, -16).normalized(), 0.05), str(m._aim_dir))
	_release(m, Vector2(380, 815))
	# ---- s5: a board drag during the settle glide is not fought ----
	_reset_shot(m)
	var st5: Dictionary = m._striker
	st5["pos"] = Vector2(500, 799)
	m._place_striker_for_turn(true)
	_check("s5: settle glide is running (striker still at 500)", _approx(float(m._striker["pos"].x), 500.0, 1.0), str(m._striker["pos"]))
	_press(m, Vector2(500, 799))
	_drag(m, Vector2(550, 799))
	_check("s5: drag during the glide resolves to slide", m._drag_mode == "slide", m._drag_mode)
	_check("s5: striker follows the drag to x 550", _approx(float(m._striker["pos"].x), 550.0, 2.0), str(m._striker["pos"]))
	for i in range(5):
		m._tick_striker_glide(0.05)
	_check("s5: glide ticks do NOT drag the striker back (stays 550)", _approx(float(m._striker["pos"].x), 550.0, 1.0), str(m._striker["pos"]))
	_release(m, Vector2(550, 799))
	# ---- s6: a slider drag during the settle glide is not fought ----
	_reset_shot(m)
	var st6: Dictionary = m._striker
	st6["pos"] = Vector2(500, 799)
	m._place_striker_for_turn(true)
	m._on_slider_value(0.9)
	_check("s6: slider moves the striker to x ~515 during the glide", _approx(float(m._striker["pos"].x), 515.2, 2.0), str(m._striker["pos"]))
	for i in range(5):
		m._tick_striker_glide(0.05)
	_check("s6: glide ticks do NOT drag the striker back (stays ~515)", _approx(float(m._striker["pos"].x), 515.2, 1.0), str(m._striker["pos"]))
	# ---- s7: a remote snapshot easing in does not move a dragged striker ----
	_reset_shot(m)
	var si := -1
	var ci := -1
	for i in range(m.pieces.size()):
		var k := String((m.pieces[i] as Dictionary).get("kind", ""))
		if k == "striker":
			si = i
		elif ci == -1 and k == "white":
			ci = i
	_check("s7: striker + a white coin found in the pieces", si >= 0 and ci >= 0, "si=%d ci=%d" % [si, ci])
	if si >= 0 and ci >= 0:
		var spos: Vector2 = (m.pieces[si] as Dictionary)["pos"]
		var cpos: Vector2 = (m.pieces[ci] as Dictionary)["pos"]
		m._remote_sync_from.clear()
		m._remote_sync_targets.clear()
		for i in range(m.pieces.size()):
			m._remote_sync_from.append((m.pieces[i] as Dictionary)["pos"])
			var tgt: Vector2 = (m.pieces[i] as Dictionary)["pos"]
			if i == si:
				tgt = spos + Vector2(200, 0)
			elif i == ci:
				tgt = cpos + Vector2(10, 0)
			m._remote_sync_targets.append(tgt)
		m._remote_sync_t = 0.0
		m._dragging = true
		m._tick_remote_sync(0.1)
		_check("s7: easing snapshot leaves the dragged striker put", ((m.pieces[si] as Dictionary)["pos"] as Vector2).distance_to(spos) < 0.5, str((m.pieces[si] as Dictionary)["pos"]))
		_check("s7: easing snapshot still moves the coin", float(((m.pieces[ci] as Dictionary)["pos"] as Vector2).x) > cpos.x, str((m.pieces[ci] as Dictionary)["pos"]))
		m._finish_remote_sync()
		_check("s7: snapshot snap leaves the dragged striker put", ((m.pieces[si] as Dictionary)["pos"] as Vector2).distance_to(spos) < 0.5, str((m.pieces[si] as Dictionary)["pos"]))
		_check("s7: snapshot snap lands the coin on its target", ((m.pieces[ci] as Dictionary)["pos"] as Vector2).distance_to(cpos + Vector2(10, 0)) < 0.5, str((m.pieces[ci] as Dictionary)["pos"]))
		m._dragging = false
	# ---- s8: slider drag-capture holds off the strip ----
	_reset_shot(m)
	var slider = m.get("_striker_slider")
	_check("s8: slider exists", slider != null)
	if slider != null:
		var cy := StrikerSlider.TRACK_Y_LOCAL
		m._slide_striker_to(0.5)
		m._sync_slider_to_striker()
		slider._gui_input(_touch(Vector2(500, cy), true))
		slider._input(_sdrag(Vector2(250, 1190)))
		_check("s8: drag drifting far below the strip still follows", _approx(float(m._striker["pos"].x), 267.0, 2.0), str(m._striker["pos"]))
		slider._input(_sdrag(Vector2(450, 898)))
		_check("s8: drag drifting far above the strip still follows", _approx(float(m._striker["pos"].x), 436.0, 2.0), str(m._striker["pos"]))
		slider._input(_touch(Vector2(450, 898), false))
	m.queue_free()
	_finish()

func _finish() -> void:
	if _done:
		return
	_done = true
	print("=== %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
