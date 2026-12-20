extends Node

## Input-path test: drives the REAL Main scene and feeds synthetic touch
## events through Input.parse_input_event (the same path a phone uses).
## Verifies:
##   A: real touch-drag on the board baseline does NOT move the disc
##      (Dec 18 slider-only positioning)
##   B: direct _unhandled_input same rule + slider drag moves disc
##   C: real pull-back aim + release fires a shot
##   D: home Carrom opens the stake picker first (v8.5 fault 5),
##      then FIND OPPONENT starts 2P matchmaking; the Play menu
##      still opens via _open_mode_choice (VS-back fallback)
##   E: online search shows the VS pairing screen, no BOT fallback
## v8.2: sections D/E stub an identity + a claimed name (Supabase.user_id
## + Save.player_name) — the online name gate would otherwise open the
## name sheet / toast offline, and this test is about input handling,
## not the gate (the gate itself is covered by name_sheet_test and
## entry_flow_test).
## Run headless: godot --headless --path . res://tests/input_test.tscn
## Exit 0 = all pass, 1 = any fail.

var _passed := 0
var _failed := 0
var _main = null
var _match = null
var _wait := 0.0
var _done := false
var _input_scale := 1.0

func _ready() -> void:
	# Headless runs with a 64x64 dummy window while the logical viewport is
	# 1280 wide: the engine scales parsed input positions by visible/window
	# (20x here). Real phones have scale 1. Divide event positions by the
	# factor so synthetic touches land on the intended logical point.
	_input_scale = get_viewport().get_visible_rect().size.x / maxf(1.0, float(get_viewport().size.x))
	print("INFO: input scale factor=", _input_scale)
	var main_scene: PackedScene = load("res://scenes/main.tscn")
	_main = main_scene.instantiate()
	add_child(_main)
	_run()

func _process(delta: float) -> void:
	if _done:
		return
	_wait += delta
	if _wait > 60.0:
		print("[InputTest] TIMEOUT")
		_done = true
		get_tree().quit(1)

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

func _touch_press(pos: Vector2) -> InputEventScreenTouch:
	var e := InputEventScreenTouch.new()
	e.position = pos
	e.pressed = true
	e.index = 0
	return e

func _touch_release(pos: Vector2) -> InputEventScreenTouch:
	var e := InputEventScreenTouch.new()
	e.position = pos
	e.pressed = false
	e.index = 0
	return e

func _touch_drag(pos: Vector2) -> InputEventScreenDrag:
	var e := InputEventScreenDrag.new()
	e.position = pos
	e.relative = Vector2.ZERO
	e.index = 0
	return e

# Event positions go through the engine's stretch transform: send the
# logical point divided by the input scale so it lands on the right spot.
func _ev(pos: Vector2) -> Vector2:
	return pos / _input_scale

func _find_button(root: Node, prefix: String) -> Button:
	for n in root.get_children():
		if n is Button and String((n as Button).text).begins_with(prefix):
			return n
		var found := _find_button(n, prefix)
		if found:
			return found
	return null

func _find_line_edit(root: Node, edit_name: String) -> LineEdit:
	for n in root.get_children():
		if n is LineEdit and n.name == edit_name:
			return n
		var found := _find_line_edit(n, edit_name)
		if found:
			return found
	return null

func _popup_has_buttons(root: Node, wanted: Array) -> bool:
	var found := {}
	for n in root.get_children():
		if n is Button:
			for w in wanted:
				if String((n as Button).text).begins_with(w):
					found[w] = true
		for w in wanted:
			if _popup_has_buttons(n, [w]):
				found[w] = true
	for w in wanted:
		if not found.has(w):
			return false
	return true

func _run() -> void:
	# Wait for the entry flow to land on home first — starting a
	# match during startup gets cleared when home shows.
	var deadline := Time.get_ticks_msec() + 8000
	while _main._home == null and Time.get_ticks_msec() < deadline:
		await _frames(5)
	# --- start a solo match, force the local turn ---
	_main._start_solo(1)
	await _frames(5)
	_match = _main._match
	_check("match started", _match != null)
	if _match == null:
		_finish()
		return
	_match.rules_state["turn"] = 0
	_match.phase = "place"
	_match._place_striker_for_turn()
	await _frames(2)
	var start: Vector2 = _match._striker["pos"]
	print("INFO: striker start ", start)
	# --- A: REAL pipeline, board baseline drag does NOTHING (Dec 18
	# slider-only positioning; the disc must not slide on the board).
	_match.rules_state["turn"] = 0
	_match.phase = "place"
	_match._place_striker_for_turn()
	Input.parse_input_event(_touch_press(_ev(_match._to_screen_pos(Vector2(250, 799)))))
	await _frames(2)
	Input.parse_input_event(_touch_drag(_ev(_match._to_screen_pos(Vector2(300, 799)))))
	await _frames(2)
	Input.parse_input_event(_touch_release(_ev(_match._to_screen_pos(Vector2(300, 799)))))
	await _frames(2)
	_check("A: real board baseline drag does not move the disc", absf(float(_match._striker["pos"].x) - 360.0) < 1.0, str(_match._striker["pos"]))
	_check("A: real board drag fires no shot", _match.phase == "place", _match.phase)
	# --- B: direct handler, same rule; slider is the positioning ---
	_match.rules_state["turn"] = 0
	_match.phase = "place"
	_match._place_striker_for_turn()
	_match._unhandled_input(_touch_press(_match._to_screen_pos(Vector2(250, 799))))
	_match._unhandled_input(_touch_drag(_match._to_screen_pos(Vector2(300, 799))))
	_match._unhandled_input(_touch_release(_match._to_screen_pos(Vector2(300, 799))))
	_check("B: direct board drag does not move the disc", absf(float(_match._striker["pos"].x) - 360.0) < 1.0, str(_match._striker["pos"]))
	var slider = _match.get("_striker_slider")
	_match._sync_slider_to_striker()
	slider._gui_input(_touch_press(Vector2(360, slider.track_y_local)))
	slider._input(_touch_drag(Vector2(460, slider.track_y_local)))
	slider._input(_touch_release(Vector2(460, slider.track_y_local)))
	_check("B: slider drag moves the disc (~444)", absf(float(_match._striker["pos"].x) - 444.0) < 3.0, str(_match._striker["pos"]))
	# --- C: real-pipeline pull-back aim + release shoots ---
	_match._striker["pos"] = Vector2(360.0, 795.0)
	_match._dragging = false
	_match.phase = "place"
	_match.rules_state["turn"] = 0
	Input.parse_input_event(_touch_press(_ev(_match._to_screen_pos(Vector2(360.0, 795.0)))))
	await _frames(2)
	for y in [830.0, 870.0, 920.0]:
		Input.parse_input_event(_touch_drag(_ev(_match._to_screen_pos(Vector2(360.0, y)))))
		await _frames(2)
	Input.parse_input_event(_touch_release(_ev(_match._to_screen_pos(Vector2(360.0, 920.0)))))
	await _frames(3)
	var shot_fired: bool = _match.phase == "shooting" or (_match._striker["vel"] as Vector2).length() > 1.0
	print("INFO: phase after aim+release ", _match.phase, " vel ", (_match._striker["vel"] as Vector2))
	_check("C: real pull-back aim + release fires a shot", shot_fired, "phase=" + str(_match.phase))
	# --- D: home Carrom opens the stake picker first (v8.5 fault 5)
	# — tap, choose a stake, FIND OPPONENT, and 2P matchmaking
	# starts. The three-button Play menu still opens via
	# _open_mode_choice (the VS-back fallback). ---
	Save.coins = 10000
	# v8.2: stub the online identity + claimed name so the name gate
	# lets sections D/E through to matchmaking (see the header note).
	Supabase.user_id = "input-test-uid"
	Save.player_name = "Input Tester"
	Save.save()
	_main._show_home()
	await _frames(5)
	var home = _main._home
	var carrom_btn := _find_button(home, "Carrom")
	_check("D: Carrom button exists", carrom_btn != null)
	if carrom_btn != null:
		# The headless P2P search has no Supabase session, so
		# queue_failed fires SYNCHRONOUSLY and tears the VS screen
		# down again (probe: stake was set to 100, VS created, then
		# torn down). Disconnect it for this tap, like section E and
		# popup_flow F4 — reconnect after the cancel.
		Net.queue_failed.disconnect(_main._on_queue_failed)
		carrom_btn.pressed.emit()
		await _frames(5)
		# v8.5: the tap opens the stake picker FIRST — matchmaking
		# only starts once a stake is chosen and confirmed.
		var edit := _find_line_edit(_main, "StakeEdit")
		_check("D: Carrom opens the stake picker first", edit != null)
		if edit != null:
			edit.text = "100"
			var find_btn := _find_button(_main, "FIND OPPONENT")
			if find_btn != null:
				find_btn.pressed.emit()
			await _frames(5)
		# Synchronous check: matchmaking HAS started (2P auto-connect).
		var mm: bool = _main._searching_active and _main._vs != null
		_check("D: Carrom starts 2P matchmaking", mm)
		# Cancel so section E starts clean; home survives the cancel.
		_main._cancel_vs_search()
		Net.queue_failed.connect(_main._on_queue_failed)
		await _frames(3)
		_main._open_mode_choice()
		await _frames(3)
		# NOTE: home is freed by _open_mode_choice, so do NOT touch it
		# after this call (accessing it segfaults the test runner).
		var mode_ok := _main._mode != null and _main._mode.bot_button != null and _main._mode.two_players_button != null and _main._mode.four_players_button != null
		print("INFO: after _open_mode_choice: searching_active=", _main._searching_active, " mode screen=", mode_ok)
		_check("D: Play menu still opens (BOT + 2P + 4P)", mode_ok)
	# --- E: online search shows the VS pairing screen — NO labelled-BOT
	# fallback (2026-11-28: the FINDING OPPONENT popup + its 15 s bot
	# offer are gone for random matches; the VS screen is the search
	# UI, with only the back arrow to cancel). ---
	# Isolate the timer from the Net failure path: disconnect the queue-failed
	# handler so the search stays up (on a real phone the connection
	# attempt hangs; in headless it fails fast and would tear it down).
	Net.queue_failed.disconnect(_main._on_queue_failed)
	_main._start_matchmaking(0)
	await _frames(5)
	_check("E: VS pairing screen stays up", _main._vs != null and _main._vs_active)
	if _main._vs != null:
		_main._search_elapsed = 11.9
		await _frames(30)
		var bot_visible: bool = _main._search_bot_button != null and is_instance_valid(_main._search_bot_button) and _main._search_bot_button.visible
		print("INFO: bot fallback visible after 12 s: ", bot_visible)
		_check("E: NO labelled-BOT fallback after 12 s", not bot_visible)
		_check("E: VS screen still searching after 12 s", _main._vs.state_name() == "searching")
		_check("E: VS back arrow is the only control", _main._vs._back_button != null and _main._vs._back_button.visible)
	_finish()

func _finish() -> void:
	_done = true
	print("=== input test: %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
