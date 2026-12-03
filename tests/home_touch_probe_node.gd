extends Node

## Home touch probe (v8.3, permanent suite test): drives the REAL Main
## scene through a fresh-install launch against the mock Supabase,
## then feeds REAL touch events (Input.parse_input_event, the same
## path a phone uses) onto the home screen's green Carrom tile and
## reports whether the tile's pressed signal fires and the online
## gate does the right thing. Two scenarios:
##   1: fresh install — tap Carrom -> anonymous sign-in against the
##      mock succeeds -> the name sheet opens (no "offline" toast).
##   2: name set + Google-linked — tap Carrom -> the VS pairing
##      screen opens, no name sheet.
## The footer SIGN IN pill and bottom-nav Home tab are NOT probed
## here: headless runs in a 64x64 window while the logical viewport
## is 720x1280, so their tap points map outside the window after the
## stretch transform (scale 11.25x) and the engine never delivers
## those touches — an inconclusive probe, not a product bug. Their
## navigation is covered by entry_flow_test (footer pill opens the
## auth screen; bottom nav reachable by scrolling).
## Run headless: godot --headless --path . res://tests/home_touch_probe.tscn
## Exit 0 = all pass, 1 = any fail.

const MOCK_PORT := 18085
const MOCK_URL := "http://127.0.0.1:18085"
const SAVE_PATH := "user://bms_carrom_save.cfg"

var _passed := 0
var _failed := 0
var _failures: Array = []
var _main = null
var _mock_pid := -1
var _wait := 0.0
var _scale := 1.0
var _done := false
var _had_save := false
var _saved_cfg := ""
var _carrom_pressed := 0
var _carrom_down := 0
# v8.3: scenario-2 counters are MEMBER vars — the probe used LOCAL
# vars here first, which GDScript lambdas capture by value, so the
# counters read 0 even though the VS screen opened.
var _s2_pressed := 0
var _s2_down := 0

func _ready() -> void:
	# Deferred: _run adds HTTPRequest children to the tree root and
	# mounts Main — doing that synchronously inside _ready fails
	# ("Parent node is busy setting up children") and the health
	# HTTPRequest never starts, hanging the probe on its first await.
	_run.call_deferred()

func _process(delta: float) -> void:
	if _done:
		return
	_wait += delta
	if _wait > 90.0:
		_fail("home touch probe timed out")
		_finish()

func _check(test_name: String, cond: bool, detail: String = "") -> void:
	if cond:
		_passed += 1
		print("PASS: ", test_name)
	else:
		_failed += 1
		_failures.append(test_name + (" — " + detail if detail != "" else ""))
		print("FAIL: ", test_name, (" — " + detail if detail != "" else ""))

func _fail(test_name: String) -> void:
	_failed += 1
	_failures.append(test_name)
	print("FAIL: ", test_name)

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame

func _wait_for_condition(cond: Callable, timeout_sec: float) -> bool:
	var deadline := Time.get_unix_time_from_system() + timeout_sec
	while Time.get_unix_time_from_system() < deadline:
		if cond.call():
			return true
		await get_tree().create_timer(0.1).timeout
	return cond.call()

func _tap(pos: Vector2) -> void:
	var p := InputEventScreenTouch.new()
	p.position = pos / _scale
	p.pressed = true
	p.index = 0
	Input.parse_input_event(p)
	await _frames(2)
	var r := InputEventScreenTouch.new()
	r.position = pos / _scale
	r.pressed = false
	r.index = 0
	Input.parse_input_event(r)
	await _frames(3)

func _find_button(root_node: Node, prefix: String) -> Button:
	for n in root_node.get_children():
		if n is Button and String((n as Button).text).begins_with(prefix):
			return n
		var found := _find_button(n, prefix)
		if found:
			return found
	return null

func _wait_for_home(timeout_sec: float) -> bool:
	var deadline := Time.get_unix_time_from_system() + timeout_sec
	while Time.get_unix_time_from_system() < deadline:
		if _main != null and _main._home != null:
			return true
		await get_tree().create_timer(0.1).timeout
	return _main != null and _main._home != null

## The home layout settles over the first frames after _home appears:
## a rect read too early is the pre-layout position (in the full
## runner the Carrom tile read (20,14) 150x144 instead of (20,858)
## 610x144), so the tap lands on empty space and pressed reads 0.
## Wait until the rect stops changing before tapping.
func _stable_rect(btn: Button) -> Rect2:
	var prev := btn.get_global_rect()
	for i in 8:
		await _frames(2)
		var cur := btn.get_global_rect()
		if cur == prev:
			return cur
		prev = cur
	return prev

func _toast_text() -> String:
	if _main == null or _main._toast_label == null:
		return "<none>"
	if not is_instance_valid(_main._toast_label):
		return "<none>"
	return str(_main._toast_label.text)

func _run() -> void:
	print("=== BMS Carrom home touch probe tests ===")
	_had_save = FileAccess.file_exists(SAVE_PATH)
	if _had_save:
		_saved_cfg = FileAccess.get_file_as_string(SAVE_PATH)
	# Fresh-install state.
	Save.account_gmail = ""
	Save.account_id = ""
	Save.account_verified = false
	Save.account_created_at = ""
	Save.account_synced_at = 0
	Save.player_name = "Player"
	Save.coins = 1000
	Save.xp = 0
	Save.matches_played = 0
	Save.matches_won = 0
	# v9 entry: the probe drives Main to home — the first-screen
	# choice is already made, so the entry screen must not intercept
	# the launch (it is covered by the v9 entry suite instead).
	Save.entry_choice_made = true
	Save.session_access_token = ""
	Save.session_refresh_token = ""
	Save.session_saved_at = 0
	Accounts.session_refresh_failed = false
	Save.save()
	Supabase.access_token = ""
	Supabase.user_id = ""
	Supabase.refresh_token = ""
	var script_path := ProjectSettings.globalize_path("res://tests/mock_supabase.py")
	_mock_pid = OS.create_process("python3", [script_path, "--port", str(MOCK_PORT)])
	if _mock_pid <= 0:
		_fail("mock server could not start")
		_finish()
		return
	Supabase.set_config(MOCK_URL, "test-anon-key", "")
	_scale = get_viewport().get_visible_rect().size.x / maxf(1.0, float(get_viewport().size.x))
	print("[Probe] input scale=", _scale, " visible=", get_viewport().get_visible_rect().size, " window=", get_viewport().size)
	# Wait for the mock /health, then mount Main.
	var ok := false
	for i in 30:
		var http := HTTPRequest.new()
		get_tree().root.add_child(http)
		http.request(MOCK_URL + "/health")
		var res: Array = await http.request_completed
		http.queue_free()
		if int(res[1]) == 200:
			ok = true
			break
		await get_tree().create_timer(0.3).timeout
	if not ok:
		_fail("mock server never answered /health")
		_finish()
		return
	var sc: PackedScene = load("res://scenes/main.tscn")
	_main = sc.instantiate()
	add_child(_main)
	if not await _wait_for_home(20.0):
		_fail("home never appeared")
		_finish()
		return
	print("[Probe] home appeared; anon=", Accounts.is_anonymous(), " identity=", Accounts.has_identity())
	# --- Scenario 1: fresh install, real touch on the green Carrom tile.
	var btn := _find_button(_main._home, "Carrom")
	_check("probe s1: Carrom button found", btn != null)
	if btn == null:
		_finish()
		return
	var r: Rect2 = await _stable_rect(btn)
	print("[Probe] Carrom rect=", r, " visible=", btn.visible, " disabled=", btn.disabled, " mouse_filter=", btn.mouse_filter)
	btn.pressed.connect(func() -> void: _carrom_pressed += 1)
	btn.button_down.connect(func() -> void: _carrom_down += 1)
	await _tap(r.get_center())
	# The gate signs in anonymously (mock) then opens the name sheet;
	# wait for it instead of asserting on the first frame after the tap.
	var sheet_open := await _wait_for_condition(func() -> bool: return _main != null and _main._name_sheet != null, 5.0)
	_check("probe s1: real touch fires Carrom pressed", _carrom_pressed >= 1, "pressed=%d" % _carrom_pressed)
	_check("probe s1: real touch fires Carrom button_down", _carrom_down >= 1, "button_down=%d" % _carrom_down)
	_check("probe s1: fresh-install tap opens the name sheet (anon sign-in worked)", sheet_open, "toast=%s" % _toast_text())
	_check("probe s1: no misleading offline toast", not _toast_text().contains("offline"), "toast=%s" % _toast_text())
	# Close the name sheet, back to a clean home.
	if _main._name_sheet != null:
		_main._close_name_sheet()
	if _main._home == null:
		_main._show_home()
	await _frames(5)
	# --- Scenario 2: HIS state — Google-linked, display name already set.
	if _main != null:
		_main.queue_free()
		_main = null
	await _frames(5)
	Save.player_name = "Bm Sirimanna"
	Save.account_gmail = "bmsirimanna@gmail.com"
	Save.coins = 900
	Save.session_access_token = ""
	Save.session_refresh_token = ""
	Save.session_saved_at = 0
	Save.save()
	Supabase.user_id = "test-uid"
	Supabase.access_token = "mock-token"
	print("[Probe] scenario2 state: name=", Save.player_name, " gmail=", Save.account_gmail, " coins=", Save.coins)
	var sc2: PackedScene = load("res://scenes/main.tscn")
	_main = sc2.instantiate()
	add_child(_main)
	if not await _wait_for_home(20.0):
		_fail("scenario2: home never appeared")
		_finish()
		return
	print("[Probe] scenario2 home appeared; anon=", Accounts.is_anonymous(), " identity=", Accounts.has_identity(), " name=", Save.player_name)
	var btn2 := _find_button(_main._home, "Carrom")
	_check("probe s2: Carrom button found", btn2 != null)
	if btn2 == null:
		_finish()
		return
	var r4: Rect2 = await _stable_rect(btn2)
	print("[Probe] scenario2 Carrom rect=", r4, " visible=", btn2.visible, " disabled=", btn2.disabled)
	_s2_pressed = 0
	_s2_down = 0
	btn2.pressed.connect(func() -> void: _s2_pressed += 1)
	btn2.button_down.connect(func() -> void: _s2_down += 1)
	await _tap(r4.get_center())
	# v8.5 fault 5: the tap opens the stake picker FIRST — the VS
	# screen only opens once a stake is chosen and confirmed. Pick
	# the 100 quick amount, then FIND OPPONENT, with real touches.
	var picker_open := await _wait_for_condition(func() -> bool: return _main != null and _find_button(_main, "FIND OPPONENT") != null, 5.0)
	_check("probe s2: named + linked tap opens the stake picker", picker_open, "toast=%s" % _toast_text())
	if picker_open:
		var quick100 := _find_button(_main, "100")
		if quick100 != null:
			await _tap((await _stable_rect(quick100)).get_center())
		var find_btn := _find_button(_main, "FIND OPPONENT")
		if find_btn != null:
			await _tap((await _stable_rect(find_btn)).get_center())
	var vs_open := await _wait_for_condition(func() -> bool: return _main != null and _main._vs != null, 5.0)
	_check("probe s2: real touch fires Carrom pressed", _s2_pressed >= 1, "pressed=%d" % _s2_pressed)
	_check("probe s2: real touch fires Carrom button_down", _s2_down >= 1, "button_down=%d" % _s2_down)
	_check("probe s2: named + linked tap opens the VS screen", vs_open, "vs=%s toast=%s" % [str(_main._vs != null), _toast_text()])
	_check("probe s2: named + linked tap opens NO name sheet", _main._name_sheet == null, "toast=%s" % _toast_text())
	_finish()

func _finish() -> void:
	if _had_save:
		var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		if f:
			f.store_string(_saved_cfg)
			f.close()
		Save.load_save()
	elif FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(SAVE_PATH)
		Save.load_save()
	Supabase.load_config()
	Supabase.access_token = ""
	Supabase.user_id = ""
	Friends.stop_listening()
	if _mock_pid > 0:
		OS.kill(_mock_pid)
		_mock_pid = -1
	_done = true
	print("=== home touch probe: %d passed, %d failed ===" % [_passed, _failed])
	for f in _failures:
		print("FAIL: ", f)
	get_tree().quit(0 if _failed == 0 else 1)
