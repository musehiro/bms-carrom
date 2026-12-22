extends Node

## Striker slider test (2026-11-30, user request): a long horizontal
## wooden track + circular handle directly under the board — drag the
## handle to slide the striker left/right along the baseline.
## Dec 18: the slider is the ONLY side-to-side positioning (no
## board drag, no tap jump — relative drag), clamps to the
## baseline ends, live only on the local player's turn.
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

## Real input events, as the OS/engine delivers them. Positions fed to
## the slider's _gui_input are LOCAL to the strip (the engine
## transforms viewport coords into the control's local space before
## calling _gui_input): local x == screen x (the strip is full-width
## at x 0), local y = screen y - 994. Positions fed to the match
## screen's _unhandled_input are VIEWPORT (global) coords — the Node2D
## handler receives them untransformed, exactly as a real touch does.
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
	# power bar top = 1280-154 = 1126; ad bar top = 1280-74 = 1206.
	# v10.1: the strip is the whole free band (968..1118) — a 150 px
	# forgiving touch target around the 44 px track (was 110 px
	# around 26 px), and _input keeps a started drag alive even off
	# the strip (drift proof lives in the v8.5 suite, S7). The old
	# bottom panel is gone — the ad bar sits where it was.
	# Dec 17 fix 4 strip fits the free band: board bottom 1010,
	# power top 1126 -> strip 1016..1120 at design height.
	_check("t1: slider strip sits at y 1016..1120", slider.offset_top == 1016.0 and slider.offset_bottom == 1120.0, "top=%s bottom=%s" % [str(slider.offset_top), str(slider.offset_bottom)])
	_check("t1: slider top clears the board bottom (1010)", slider.offset_top > 1010.0, str(slider.offset_top))
	_check("t1: slider bottom clears the power bar top (1126)", slider.offset_bottom < 1126.0, str(slider.offset_bottom))
	_check("t1: slider strip fills the free band (>=100 px)", slider.offset_bottom - slider.offset_top >= 100.0, str(slider.offset_bottom - slider.offset_top))
	_check("t1: no bottom player panel exists any more (v10.1)", m.get("_my_panel") == null)
	_check("t1: small ad bar sits where the panel was", m.get("_ad_bar") != null)
	# ---- T2: slider moves the striker (local turn) ----
	_force_local_turn(m)
	var base_y := CarromPhysics.baseline_y(0)
	m._on_slider_value(0.0)
	_check("t2: value 0 -> striker at the left end (166)", _approx(float(m._striker["pos"].x), 166.0) and _approx(float(m._striker["pos"].y), base_y), str(m._striker["pos"]))
	m._on_slider_value(1.0)
	_check("t2: value 1 -> striker at the right end (554)", _approx(float(m._striker["pos"].x), 554.0) and _approx(float(m._striker["pos"].y), base_y), str(m._striker["pos"]))
	m._on_slider_value(0.25)
	_check("t2: value 0.25 -> striker at x 263", _approx(float(m._striker["pos"].x), 263.0), str(m._striker["pos"]))
	# _set_from_x unit mapping (real input is relative drag, t9):
	slider._set_from_x(StrikerSlider.TRACK_LEFT)
	_check("t2: set-from-x left end -> value 0 + striker at 166", slider.value == 0.0 and _approx(float(m._striker["pos"].x), 166.0), "v=%s x=%s" % [str(slider.value), str(m._striker["pos"].x)])
	slider._set_from_x(StrikerSlider.TRACK_RIGHT)
	_check("t2: set-from-x right end -> value 1 + striker at 554", slider.value == 1.0 and _approx(float(m._striker["pos"].x), 554.0), "v=%s x=%s" % [str(slider.value), str(m._striker["pos"].x)])
	slider._set_from_x(360.0)
	_check("t2: set-from-x middle -> value 0.5 + striker at 360", _approx(slider.value, 0.5) and _approx(float(m._striker["pos"].x), 360.0), "v=%s x=%s" % [str(slider.value), str(m._striker["pos"].x)])
	# ---- T3: two-way sync (striker moved another way moves the handle) ----
	m._slide_striker_to(0.75)
	m._sync_slider_to_striker()
	_check("t3: slide helper to 0.75 -> handle follows (0.75)", _approx(slider.value, 0.75), str(slider.value))
	# Dec 18 slider-only: a board drag NEVER positions the disc.
	var x_t3 := float(m._striker["pos"].x)
	m._unhandled_input(_touch(m._to_screen_pos(Vector2(500, base_y)), true))
	m._unhandled_input(_sdrag(m._to_screen_pos(Vector2(300, base_y))))
	m._unhandled_input(_touch(m._to_screen_pos(Vector2(300, base_y)), false))
	_check("t3: board drag does not move the striker", _approx(float(m._striker["pos"].x), x_t3), str(m._striker["pos"]))
	_check("t3: handle stays synced (0.75)", _approx(slider.value, 0.75, 0.01), str(slider.value))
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
	m4.setup_4p(_roster(), 3, 0, null)
	add_child(m4)
	await _frames(2)
	var slider4 = m4.get("_striker_slider")
	_check("t7: slider exists on the 4p screen too", slider4 != null)
	if slider4 != null:
		m4.rules_state["turn"] = 3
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
	# ---- T8: slider stays live across REAL shot resolves (v6 root
	# cause, user 2026-12-01: the track showed but never responded).
	# _resolve_shot refreshes the slider (via _update_hud) while the
	# phase is still "settling" — _is_local_turn() is false then, so
	# the refresh DISABLES the slider — and nothing refreshed it
	# again once the phase came back to "place". In a solo/bot match
	# nothing ever re-enabled it: after the first shot resolved the
	# slider was dead for the rest of the match (and dead from the
	# start when the bot broke). The natural flow below must leave
	# it enabled on the local player's fresh turn.
	var m8 := MatchScreen.new()
	m8.setup("solo", 0, 0, "Bot", 1, null)
	add_child(m8)
	await _frames(2)
	var slider8 = m8.get("_striker_slider")
	_check("t8: slider exists on the fresh match screen", slider8 != null)
	if slider8 != null:
		_force_local_turn(m8)
		_check("t8: local turn at match start -> slider enabled", slider8.slider_disabled == false)
		# Local shot resolves with nothing pocketed (the path
		# _physics_process takes when the pieces stop: phase
		# "settling", then _resolve_shot). Turn passes to the bot.
		m8.is_break = false # mid-game resolve (break retry law is separate)
		m8.phase = "settling"
		m8._resolve_shot()
		_check("t8: after local shot resolves, turn passed to opponent", int(m8.rules_state["turn"]) == 1, str(m8.rules_state["turn"]))
		_check("t8: phase back to place after resolve", m8.phase == "place")
		_check("t8: opponent turn -> slider disabled", slider8.slider_disabled == true)
		# Bot shot resolves with nothing pocketed: turn comes back.
		m8.phase = "settling"
		m8._resolve_shot()
		_check("t8: after bot shot resolves, turn back to local", int(m8.rules_state["turn"]) == m8.local_seat, str(m8.rules_state["turn"]))
		_check("t8: phase back to place after resolve", m8.phase == "place")
		_check("t8: LOCAL TURN AGAIN -> slider enabled (v5: stuck disabled)", slider8.slider_disabled == false, "disabled=%s" % str(slider8.slider_disabled))
		# And it really moves the striker now (the user's complaint).
		slider8._gui_input(_touch(Vector2(500, 26), true))
		slider8._input(_sdrag(Vector2(640, 26)))
		slider8._input(_touch(Vector2(640, 26), false))
		_check("t8: drag the slider on the fresh turn moves the striker (~478)", _approx(float(m8._striker["pos"].x), 478.0), str(m8._striker["pos"]))
	m8.queue_free()
	# ---- T9: REAL input handlers on the live nodes (no internal
	# setters). Real InputEventScreenTouch / InputEventScreenDrag /
	# mouse events are fed into the slider's actual _gui_input and
	# the match screen's actual _unhandled_input, and BOTH sync
	# directions are asserted end to end.
	_force_local_turn(m)
	m._slide_striker_to(0.5)
	m._sync_slider_to_striker()
	var cy := StrikerSlider.TRACK_Y_LOCAL # local y of the track centre inside the strip (v8.5: 50)
	# Dec 18: press on the track never jumps; relative drag from
	# the press point moves the disc by the finger travel.
	slider._gui_input(_touch(Vector2(500, cy), true))
	_check("t9: touch press on track does not jump", _approx(float(m._striker["pos"].x), 360.0), str(m._striker["pos"]))
	slider._input(_sdrag(Vector2(640, cy)))
	slider._input(_touch(Vector2(640, cy), false))
	_check("t9: relative touch drag -> striker to x ~478", _approx(float(m._striker["pos"].x), 478.0) and _approx(slider.value, 0.804, 0.01), "x=%s v=%s" % [str(m._striker["pos"].x), str(slider.value)])
	# Touch drag on the handle: press on it, drag to screen x 200.
	var hx: float = StrikerSlider.TRACK_LEFT + float(slider.value) * (StrikerSlider.TRACK_RIGHT - StrikerSlider.TRACK_LEFT)
	slider._gui_input(_touch(Vector2(hx, cy), true))
	slider._gui_input(_sdrag(Vector2(200, cy)))
	slider._gui_input(_touch(Vector2(200, cy), false))
	_check("t9: touch drag on handle -> striker to x ~225", _approx(float(m._striker["pos"].x), 225.0) and _approx(slider.value, 0.152, 0.01), "x=%s v=%s" % [str(m._striker["pos"].x), str(slider.value)])
	# Mouse equivalents: press at 550, motion to 250, release.
	slider._gui_input(_mbtn(Vector2(550, cy), true))
	slider._gui_input(_mmotion(Vector2(250, cy)))
	slider._gui_input(_mbtn(Vector2(250, cy), false))
	_check("t9: mouse relative drag -> striker clamped at left end", _approx(float(m._striker["pos"].x), 166.0) and _approx(slider.value, 0.0, 0.01), "x=%s v=%s" % [str(m._striker["pos"].x), str(slider.value)])
	# Disabled slider ignores a real touch press outright.
	m.rules_state["turn"] = 1
	m._refresh_slider_state()
	var x_before_t9 := float(m._striker["pos"].x)
	slider._gui_input(_touch(Vector2(500, cy), true))
	slider._gui_input(_touch(Vector2(500, cy), false))
	_check("t9: disabled slider ignores the touch (striker unmoved)", _approx(float(m._striker["pos"].x), x_before_t9), str(m._striker["pos"]))
	# Dec 18 slider-only through the REAL _unhandled_input handler:
	# press on the disc, drag sideways = aim, disc/handle unmoved.
	_force_local_turn(m)
	m._slide_striker_to(0.5)
	m._sync_slider_to_striker()
	var spos: Vector2 = m._striker["pos"]
	m._unhandled_input(_touch(m._to_screen_pos(spos), true))
	m._unhandled_input(_sdrag(m._to_screen_pos(Vector2(300, spos.y))))
	_check("t9: board drag via _unhandled_input aims, disc unmoved", m._drag_mode == "aim" and _approx(float(m._striker["pos"].x), spos.x), "%s %s" % [m._drag_mode, str(m._striker["pos"])])
	_check("t9: handle stays synced (0.5)", _approx(slider.value, 0.5, 0.01), str(slider.value))
	m._unhandled_input(_sdrag(m._to_screen_pos(spos)))
	m._unhandled_input(_touch(m._to_screen_pos(spos), false))
	# 4p side seat through the real handler as well.
	if slider4 != null:
		m4.rules_state["turn"] = 3
		m4.phase = "place"
		m4._place_striker_for_turn()
		m4._refresh_slider_state()
		slider4._gui_input(_touch(Vector2(360, cy), true))
		slider4._input(_sdrag(Vector2(500, cy)))
		slider4._input(_touch(Vector2(500, cy), false))
		_check("t9: 4p side seat slider drag -> striker at y ~708, x 151", _approx(float(m4._striker["pos"].y), 708.0) and _approx(float(m4._striker["pos"].x), 151.0), str(m4._striker["pos"]))
	m.queue_free()
	m4.queue_free()
	_finish()

func _finish() -> void:
	if _done:
		return
	_done = true
	print("=== %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
