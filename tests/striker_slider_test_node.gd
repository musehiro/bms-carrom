extends Node

## Striker slider test (2026-11-30, user request): a long horizontal
## wooden track + circular handle directly under the board — drag the
## handle or tap the track to slide the striker left/right along the
## baseline. The slider drives the SAME positioning path as the board
## drag, stays in sync both ways, clamps to the baseline ends, and is
## live only on the local player's turn.
## Run headless: godot --headless --path . res://tests/striker_slider_test.tscn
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
	if _wait > 30.0:
		print("[StrikerSliderTest] TIMEOUT")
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

func _approx(a: float, b: float, tol: float = 0.6) -> bool:
	return absf(a - b) <= tol

func _roster() -> Array:
	return [
		{"name": "Alice", "level": 5, "stake": 100, "seat": 0},
		{"name": "Bob", "level": 6, "stake": 100, "seat": 1},
		{"name": "Carol", "level": 5, "stake": 100, "seat": 2},
		{"name": "Dave", "level": 7, "stake": 100, "seat": 3},
	]

## Force the local player's turn on a match screen (the breaker roll
## is random, so the test must not depend on whose turn it starts).
func _force_local_turn(m) -> void:
	m.rules_state["turn"] = m.local_seat
	m.phase = "place"
	m._place_striker_for_turn()
	m._refresh_slider_state()

func _run() -> void:
	# ---- T0: pure mapping (no screen needed) ----
	_check("t0: fraction 0 -> coord -194", StrikerSlider.fraction_to_coord(0.0) == -194.0, str(StrikerSlider.fraction_to_coord(0.0)))
	_check("t0: fraction 0.5 -> coord 0", StrikerSlider.fraction_to_coord(0.5) == 0.0, str(StrikerSlider.fraction_to_coord(0.5)))
	_check("t0: fraction 1 -> coord +194", StrikerSlider.fraction_to_coord(1.0) == 194.0, str(StrikerSlider.fraction_to_coord(1.0)))
	_check("t0: fraction clamps below 0", StrikerSlider.fraction_to_coord(-0.5) == -194.0, str(StrikerSlider.fraction_to_coord(-0.5)))
	_check("t0: fraction clamps above 1", StrikerSlider.fraction_to_coord(1.5) == 194.0, str(StrikerSlider.fraction_to_coord(1.5)))
	_check("t0: coord -194 -> fraction 0", StrikerSlider.coord_to_fraction(-194.0) == 0.0, str(StrikerSlider.coord_to_fraction(-194.0)))
	_check("t0: coord 0 -> fraction 0.5", StrikerSlider.coord_to_fraction(0.0) == 0.5, str(StrikerSlider.coord_to_fraction(0.0)))
	_check("t0: coord +194 -> fraction 1", StrikerSlider.coord_to_fraction(194.0) == 1.0, str(StrikerSlider.coord_to_fraction(194.0)))
	_check("t0: coord clamps outside the baseline", StrikerSlider.coord_to_fraction(-500.0) == 0.0 and StrikerSlider.coord_to_fraction(500.0) == 1.0)
	var s0 := StrikerSlider.new()
	_check("t0: fresh slider starts centred (0.5)", s0.value == 0.5, str(s0.value))
	_check("t0: track left edge -> 0", s0._value_at_x(StrikerSlider.TRACK_LEFT) == 0.0, str(s0._value_at_x(StrikerSlider.TRACK_LEFT)))
	_check("t0: track right edge -> 1", s0._value_at_x(StrikerSlider.TRACK_RIGHT) == 1.0, str(s0._value_at_x(StrikerSlider.TRACK_RIGHT)))
	_check("t0: track middle -> 0.5", _approx(s0._value_at_x(360.0), 0.5), str(s0._value_at_x(360.0)))
	_check("t0: x off the track clamps", s0._value_at_x(-100.0) == 0.0 and s0._value_at_x(1000.0) == 1.0)
	s0.free()
	# ---- Real match screen, solo ----
	var m := MatchScreen.new()
	m.setup("solo", 0, 0, "Bot", 1, null)
	add_child(m)
	await _frames(2)
	var slider = m.get("_striker_slider")
	_check("t1: slider exists on the match screen", slider != null)
	if slider == null:
		m.queue_free()
		_finish()
		return
	_check("t1: slider is a StrikerSlider control", slider is StrikerSlider)
	_check("t1: slider is named StrikerSlider", String(slider.name) == "StrikerSlider")
	# ---- Layout: directly under the board, clear of everything ----
	# Design height 1280: board frame bottom = 590+306+34 = 930;
	# power bar top = 1280-196 = 1084; bottom panel top = 1280-176 = 1104.
	_check("t1: slider strip sits at y 994..1046", slider.offset_top == 994.0 and slider.offset_bottom == 1046.0, "top=%s bottom=%s" % [str(slider.offset_top), str(slider.offset_bottom)])
	_check("t1: slider top clears the board frame bottom (930)", slider.offset_top > 930.0, str(slider.offset_top))
	_check("t1: slider bottom clears the power bar top (1084)", slider.offset_bottom < 1084.0, str(slider.offset_bottom))
	_check("t1: slider bottom clears the bottom panel top (1104)", slider.offset_bottom < 1104.0, str(slider.offset_bottom))
	_check("t1: slider is NOT inside the bottom panel", not m._my_panel.is_ancestor_of(slider))
	_check("t1: slider eats its own input (STOP filter)", slider.mouse_filter == Control.MOUSE_FILTER_STOP)
	# ---- T2: slider moves the striker (local turn) ----
	_force_local_turn(m)
	var base_y := CarromPhysics.baseline_y(0)
	m._on_slider_value(0.0)
	_check("t2: value 0 -> striker at the left end (166)", _approx(float(m._striker["pos"].x), 166.0) and _approx(float(m._striker["pos"].y), base_y), str(m._striker["pos"]))
	m._on_slider_value(1.0)
	_check("t2: value 1 -> striker at the right end (554)", _approx(float(m._striker["pos"].x), 554.0) and _approx(float(m._striker["pos"].y), base_y), str(m._striker["pos"]))
	m._on_slider_value(0.25)
	_check("t2: value 0.25 -> striker at x 263", _approx(float(m._striker["pos"].x), 263.0), str(m._striker["pos"]))
	# Through the control itself (tap the track / drag the handle):
	slider._set_from_x(StrikerSlider.TRACK_LEFT)
	_check("t2: tap track left end -> value 0 + striker at 166", slider.value == 0.0 and _approx(float(m._striker["pos"].x), 166.0), "v=%s x=%s" % [str(slider.value), str(m._striker["pos"].x)])
	slider._set_from_x(StrikerSlider.TRACK_RIGHT)
	_check("t2: tap track right end -> value 1 + striker at 554", slider.value == 1.0 and _approx(float(m._striker["pos"].x), 554.0), "v=%s x=%s" % [str(slider.value), str(m._striker["pos"].x)])
	slider._set_from_x(360.0)
	_check("t2: tap track middle -> value 0.5 + striker at 360", _approx(slider.value, 0.5) and _approx(float(m._striker["pos"].x), 360.0), "v=%s x=%s" % [str(slider.value), str(m._striker["pos"].x)])
	# ---- T3: two-way sync (striker moved another way moves the handle) ----
	m._slide_striker_to(0.75)
	m._sync_slider_to_striker()
	_check("t3: slide helper to 0.75 -> handle follows (0.75)", _approx(slider.value, 0.75), str(slider.value))
	# Board-drag path: a slide drag moves the striker AND the handle.
	m._dragging = true
	m._drag_mode = "slide"
	m._press_pos = Vector2(360, base_y)
	m._handle_drag(Vector2(300, base_y))
	m._dragging = false
	_check("t3: board slide drag moves the striker to x 300", _approx(float(m._striker["pos"].x), 300.0), str(m._striker["pos"]))
	_check("t3: board slide drag moves the handle too (~0.345)", _approx(slider.value, (300.0 - 166.0) / 388.0, 0.01), str(slider.value))
	# ---- T4: ends clamp, never past the baseline ----
	m._slide_striker_to(-0.5)
	_check("t4: slide below 0 clamps to the left end (166)", _approx(float(m._striker["pos"].x), 166.0), str(m._striker["pos"]))
	m._slide_striker_to(1.5)
	_check("t4: slide above 1 clamps to the right end (554)", _approx(float(m._striker["pos"].x), 554.0), str(m._striker["pos"]))
	slider._set_from_x(-100.0)
	_check("t4: track tap far left clamps value to 0", slider.value == 0.0, str(slider.value))
	slider._set_from_x(1000.0)
	_check("t4: track tap far right clamps value to 1", slider.value == 1.0, str(slider.value))
	# ---- T5: disabled when it is not your turn ----
	_force_local_turn(m)
	m._slide_striker_to(0.5)
	var x_before := float(m._striker["pos"].x)
	m.rules_state["turn"] = 1
	m._refresh_slider_state()
	_check("t5: opponent turn -> slider disabled", slider.slider_disabled == true)
	m._on_slider_value(0.9)
	_check("t5: disabled slider does not move the striker", _approx(float(m._striker["pos"].x), x_before), str(m._striker["pos"]))
	m.rules_state["turn"] = 0
	m.phase = "shooting"
	m._refresh_slider_state()
	_check("t5: shooting phase -> slider disabled", slider.slider_disabled == true)
	m.phase = "place"
	m._refresh_slider_state()
	_check("t5: back on your turn -> slider enabled again", slider.slider_disabled == false)
	m._on_slider_value(0.9)
	_check("t5: enabled slider moves the striker again (x ~515)", _approx(float(m._striker["pos"].x), 166.0 + 0.9 * 388.0), str(m._striker["pos"]))
	# ---- T6: no-signal sync never echoes back ----
	var x_now := float(m._striker["pos"].x)
	slider.set_value_no_signal(0.3)
	_check("t6: set_value_no_signal moves the handle only", _approx(slider.value, 0.3) and _approx(float(m._striker["pos"].x), x_now), "v=%s x=%s (was %s)" % [str(slider.value), str(m._striker["pos"].x), str(x_now)])
	# ---- T7: 4p side seat (vertical baseline) ----
	var m4 := MatchScreen.new()
	m4.setup_4p(_roster(), 2, 0, null)
	add_child(m4)
	await _frames(2)
	var slider4 = m4.get("_striker_slider")
	_check("t7: slider exists on the 4p screen too", slider4 != null)
	if slider4 != null:
		m4.rules_state["turn"] = 2
		m4.phase = "place"
		m4._place_striker_for_turn()
		m4._refresh_slider_state()
		_check("t7: side seat slider enabled on the local turn", slider4.slider_disabled == false)
		m4._slide_striker_to(0.0)
		_check("t7: side seat value 0 -> striker at the top end (y 396)", _approx(float(m4._striker["pos"].y), 396.0) and _approx(float(m4._striker["pos"].x), 151.0), str(m4._striker["pos"]))
		m4._slide_striker_to(1.0)
		_check("t7: side seat value 1 -> striker at the bottom end (y 784)", _approx(float(m4._striker["pos"].y), 784.0) and _approx(float(m4._striker["pos"].x), 151.0), str(m4._striker["pos"]))
		m4._sync_slider_to_striker()
		_check("t7: side seat handle follows the striker (1.0)", _approx(slider4.value, 1.0), str(slider4.value))
	m.queue_free()
	m4.queue_free()
	_finish()

func _finish() -> void:
	if _done:
		return
	_done = true
	print("=== %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
