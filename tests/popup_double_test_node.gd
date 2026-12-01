extends Node

## Double-event test: reproduces the ANDROID input path, where every touch
## also generates an emulated mouse event (emulate_mouse_from_touch=true,
## the default). The tap sequence Android produces is:
##   touch press -> mouse press -> touch release -> mouse release
## If the home buttons only fail under this sequence, the emulated
## mouse event is interfering with the Button press state.
## v12 flow (2026-11-30 home redesign): the PLAY button step is gone —
## the home's Freestyle button goes straight into the solo flow
## (loading screen -> match, no difficulty popup). The three-button
## Play menu still exists via Main._open_mode_choice (fallback path).
## (The v2 popup is gone; the mode screen is a plain full-screen layout
## like the home screen.)
## Run: xvfb-run -a -s "-screen 0 720x1640x24" godot --resolution 720x1640
##      --path . res://tests/popup_double_test.tscn
## Exit 0 = all pass, 1 = any fail.

var _passed := 0
var _failed := 0
var _main = null
var _done := false
var _wait := 0.0
var _input_scale := 1.0

func _ready() -> void:
	_input_scale = get_viewport().get_visible_rect().size.x / maxf(1.0, float(get_viewport().size.x))
	print("INFO: input scale factor=", _input_scale)
	# v8.2: seed a test account so Main reaches the home screen
	# instead of the auth screen — and clear any session tokens an
	# earlier suite left in the save file, or the v8.2 launch takes
	# the restore path (auth screen) instead of home. The stubbed
	# user_id makes the anon step a no-op (this test is about the
	# Android double-tap, not the entry flow).
	Save.account_gmail = "test.player@gmail.com"
	Save.account_id = "test-account-id"
	Save.account_verified = true
	Save.player_name = "Test Player"
	Save.coins = 10000
	Save.session_access_token = ""
	Save.session_refresh_token = ""
	Save.session_saved_at = 0
	Supabase.user_id = "popup-double-test-uid"
	Save.save()
	var main_scene: PackedScene = load("res://scenes/main.tscn")
	_main = main_scene.instantiate()
	add_child(_main)
	_run()

func _process(delta: float) -> void:
	if _done:
		return
	_wait += delta
	if _wait > 60.0:
		print("[PopupDoubleTest] TIMEOUT")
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

func _ev(pos: Vector2) -> Vector2:
	return pos / _input_scale

# Android tap: touch press, emulated mouse press, touch release, emulated
# mouse release — in that exact order, like Main::process_input does.
func _tap_android(pos: Vector2) -> void:
	var p := _ev(pos)
	var t1 := InputEventScreenTouch.new()
	t1.position = p
	t1.pressed = true
	t1.index = 0
	Input.parse_input_event(t1)
	await _frames(1)
	var m1 := InputEventMouseButton.new()
	m1.position = p
	m1.pressed = true
	m1.button_index = MOUSE_BUTTON_LEFT
	Input.parse_input_event(m1)
	await _frames(1)
	var t2 := InputEventScreenTouch.new()
	t2.position = p
	t2.pressed = false
	t2.index = 0
	Input.parse_input_event(t2)
	await _frames(1)
	var m2 := InputEventMouseButton.new()
	m2.position = p
	m2.pressed = false
	m2.button_index = MOUSE_BUTTON_LEFT
	Input.parse_input_event(m2)
	await _frames(3)

func _find_button(root: Node, prefix: String) -> Button:
	for n in root.get_children():
		if n is Button and String((n as Button).text).begins_with(prefix):
			return n
		var found := _find_button(n, prefix)
		if found:
			return found
	return null

func _center(b: Button) -> Vector2:
	return (b as Control).get_global_rect().get_center()

## Main's loading screen fills over a 1.5 s minimum pace + 0.15 s hold
## before _show_home() — a fixed frame count is NOT enough in headless
## (frames run far faster than wall time), so poll on the wall clock.
## Baseline note: with only `await _frames(5)` this test died at the
## "home shown" check (0 passed, 1 failed) on pristine d362806.
func _wait_for_home() -> Control:
	var deadline := Time.get_ticks_msec() + 6000
	while _main._home == null and Time.get_ticks_msec() < deadline:
		await _frames(5)
	return _main._home

func _run() -> void:
	var home = await _wait_for_home()
	_check("home shown", home != null)
	if home == null:
		_finish()
		return
	# v12: no PLAY button any more — the home Freestyle button goes
	# straight into the solo flow. Android-style tap on it.
	var free_btn := _find_button(home, "Freestyle")
	_check("Freestyle button exists", free_btn != null)
	if free_btn == null:
		_finish()
		return
	await _tap_android(_center(free_btn))
	var easy_btn := _find_button(_main, "EASY")
	print("INFO: after Freestyle android-tap: loading=", _main._loading, " easy=", easy_btn)
	_check("Freestyle shows the loading screen (android tap)", _main._loading != null and is_instance_valid(_main._loading))
	_check("Freestyle has no difficulty popup (android tap)", easy_btn == null)
	if _main._loading == null:
		_finish()
		return
	# The loading screen hands over to the board after the 1.5 s bar
	# pace — a fixed frame count is NOT enough in headless (frames run
	# far faster than wall time), so poll on the wall clock.
	var deadline := Time.get_ticks_msec() + 5000
	while _main._match == null and Time.get_ticks_msec() < deadline:
		await _frames(3)
	print("INFO: after loading (android tap): match=", _main._match)
	_check("loading starts a match (android tap)", _main._match != null)
	_finish()

func _finish() -> void:
	_done = true
	print("=== popup double-event test: %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
