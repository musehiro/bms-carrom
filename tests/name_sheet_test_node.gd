extends Node

## v8.2 name-sheet test. Drives the REAL Main scene against
## tests/mock_supabase.py on port 18082 (its own port — the mock
## scene suite uses 18080). The player is an anonymous guest with no
## display name ("Player"); the first tap on an ONLINE play button
## must open the choose-your-name sheet, and only a claimed name
## starts the mode:
##   sheet opens at 720x1280 with the panel clamped to the viewport
##   and every button fully inside the panel (the v8.1 prompt bug);
##   a 1-char name shows the validation error, nothing starts;
##   a taken name shows the plain message + the suggested variant
##   pre-filled; saving the suggestion claims it and the pending
##   mode starts (VS screen shows); Cancel closes with no
##   matchmaking; a second online tap while the sheet is open does
##   nothing (still one sheet).
## The local Save file is backed up and restored at the end. Run
## headless: godot --headless --path . res://tests/name_sheet_test.tscn
## Exit 0 = all pass, 1 = any fail.

const MOCK_PORT := 18082
const MOCK_URL := "http://127.0.0.1:18082"
const SAVE_PATH := "user://bms_carrom_save.cfg"

var _passed := 0
var _failed := 0
var _failures: Array = []
var _done := false
var _wait := 0.0
var _mock_pid := -1
var _saved_cfg := ""
var _had_save := false
var _main = null

func _ready() -> void:
	_run()

func _process(delta: float) -> void:
	if _done:
		return
	_wait += delta
	if _wait > 90.0:
		print("[NameSheetTest] TIMEOUT")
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
		_failures.append(test_name + (" — " + detail if detail != "" else ""))
		print("FAIL: ", test_name, (" — " + detail if detail != "" else ""))

func _find_button(root: Node, text: String) -> Button:
	if root is Button and (root as Button).text == text:
		return root
	for c in root.get_children():
		var found := _find_button(c, text)
		if found:
			return found
	return null

func _find_panel(root: Node) -> PanelContainer:
	if root is PanelContainer:
		return root
	for c in root.get_children():
		var found := _find_panel(c)
		if found:
			return found
	return null

func _find_field(root: Node) -> LineEdit:
	if root is LineEdit:
		return root
	for c in root.get_children():
		var found := _find_field(c)
		if found:
			return found
	return null

func _wait_for_condition(cond: Callable, timeout_sec: float) -> bool:
	var deadline := Time.get_unix_time_from_system() + timeout_sec
	while Time.get_unix_time_from_system() < deadline:
		if bool(cond.call()):
			return true
		await get_tree().create_timer(0.1).timeout
	return bool(cond.call())

func _wait_for_health() -> bool:
	var deadline := Time.get_unix_time_from_system() + 10.0
	while Time.get_unix_time_from_system() < deadline:
		var http := HTTPRequest.new()
		add_child(http)
		http.request(MOCK_URL + "/health")
		var res: Array = await http.request_completed
		http.queue_free()
		if int(res[1]) == 200:
			return true
		await get_tree().create_timer(0.3).timeout
	return false

func _run() -> void:
	print("=== BMS Carrom v8.2 name-sheet tests ===")
	_had_save = FileAccess.file_exists(SAVE_PATH)
	if _had_save:
		_saved_cfg = FileAccess.get_file_as_string(SAVE_PATH)
	# Fresh-install state: no account, no session, default name.
	Save.account_gmail = ""
	Save.account_id = ""
	Save.account_verified = false
	Save.account_created_at = ""
	Save.account_synced_at = 0
	Save.player_name = "Player"
	Save.coins = 1000
	Save.xp = 0
	# v9 entry: this test drives Main to home for the name sheet —
	# the first-screen choice is already made, so the entry screen
	# must not intercept the launch (it is covered by the v9 entry
	# suite instead).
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
		_check("name sheet: mock server started", false)
		_finish()
		return
	if not await _wait_for_health():
		_check("name sheet: mock server answered /health", false)
		_finish()
		return
	Supabase.set_config(MOCK_URL, "test-anon-key", "")
	# Seed the taken name BEFORE the sheet opens (another player's row).
	var taken_row := SupabaseClient.profile_row("user-taken-sheet", "taken-sheet@gmail.com", "Taken Sheet", 1000, 0, 0, 0, 0, 0, ["classic"], ["classic"], "classic", "classic")
	var seeded := await Supabase.upsert_profile(taken_row)
	_check("name sheet: taken-name profile seeded", bool(seeded.get("ok", false)))
	var main_scene: PackedScene = load("res://scenes/main.tscn")
	_main = main_scene.instantiate()
	add_child(_main)
	# Main._ready runs the loading screen (anon sign-in against the
	# mock) and goes home — poll for home, not frames.
	var home_ok := await _wait_for_condition(func() -> bool: return _main._home != null, 20.0)
	_check("name sheet: home shown after the loading screen", home_ok)
	_check("name sheet: player is an anonymous guest", Accounts.is_anonymous())
	_check("name sheet: guest has no claimed name yet", Save.player_name == "Player")
	if not home_ok:
		_finish()
		return
	# --- The sheet opens on the first ONLINE tap ---
	_main._home.carrom_chosen.emit()
	var sheet_ok := await _wait_for_condition(func() -> bool: return _main._name_sheet != null, 5.0)
	_check("name sheet: sheet opens on the first online tap", sheet_ok)
	if not sheet_ok:
		_finish()
		return
	await _frames(3)
	# --- Viewport fit (the v8.1 prompt bug: panel wider than the
	# 720 px viewport, buttons cut off) ---
	var vp: Vector2 = _main.get_viewport_rect().size
	var panel := _find_panel(_main._name_sheet)
	_check("name sheet: panel exists", panel != null)
	if panel != null:
		var pr := panel.get_global_rect()
		_check("name sheet: panel clamped inside the 720x1280 viewport", pr.position.x >= 0.0 and pr.position.y >= 0.0 and pr.end.x <= vp.x + 1.0 and pr.end.y <= vp.y + 1.0, str(pr))
		var save_btn := _find_button(_main._name_sheet, "Save")
		var cancel_btn := _find_button(_main._name_sheet, "Cancel")
		_check("name sheet: Save button present", save_btn != null)
		_check("name sheet: Cancel button present", cancel_btn != null)
		if save_btn != null:
			var sr := save_btn.get_global_rect()
			_check("name sheet: Save button fully inside the panel", pr.encloses(sr), str(sr))
		if cancel_btn != null:
			var cr := cancel_btn.get_global_rect()
			_check("name sheet: Cancel button fully inside the panel", pr.encloses(cr), str(cr))
		var field := _find_field(_main._name_sheet)
		_check("name sheet: name field present", field != null)
		if field != null:
			var fr := field.get_global_rect()
			_check("name sheet: name field fully inside the panel", pr.encloses(fr), str(fr))
	# --- Validation: a 1-char name shows the error, nothing starts ---
	var field2 := _find_field(_main._name_sheet)
	field2.text = "A"
	_find_button(_main._name_sheet, "Save").pressed.emit()
	var err_shown := await _wait_for_condition(func() -> bool: return _main._name_sheet != null and _main._name_sheet._error_label.visible, 5.0)
	_check("name sheet: 1-char name shows the validation error", err_shown and _main._name_sheet._error_label.text.contains("at least 2"))
	_check("name sheet: validation error starts no matchmaking", _main._vs == null and _main._name_sheet != null)
	# --- Taken: plain message + the suggested variant pre-filled ---
	field2.text = "Taken Sheet"
	_find_button(_main._name_sheet, "Save").pressed.emit()
	var taken_shown := await _wait_for_condition(func() -> bool: return _main._name_sheet != null and _main._name_sheet._error_label.visible and _main._name_sheet._error_label.text.contains("taken"), 5.0)
	_check("name sheet: taken name shows the plain message", taken_shown)
	_check("name sheet: taken name pre-fills the suggested variant", _main._name_sheet != null and field2.text == "Taken Sheet 2", field2.text if field2 else "")
	# --- Saving the suggestion claims it and the pending mode starts ---
	# v8.5 fault 5: the pending mode is the stake picker FIRST — the
	# VS screen opens once a stake is chosen and confirmed.
	_find_button(_main._name_sheet, "Save").pressed.emit()
	var picker_ok := await _wait_for_condition(func() -> bool: return _find_button(_main, "FIND OPPONENT") != null, 8.0)
	_check("name sheet: saving the suggested name opens the stake picker", picker_ok)
	if picker_ok:
		var quick100 := _find_button(_main, "100")
		if quick100 != null:
			quick100.pressed.emit()
		var find_btn := _find_button(_main, "FIND OPPONENT")
		if find_btn != null:
			find_btn.pressed.emit()
	var vs_ok := await _wait_for_condition(func() -> bool: return _main._vs != null, 8.0)
	_check("name sheet: saving the suggested name starts the pending mode (VS screen)", vs_ok)
	_check("name sheet: the suggested name was claimed", Save.player_name == "Taken Sheet 2", Save.player_name)
	_check("name sheet: sheet closed once the mode starts", _main._name_sheet == null)
	if _main._vs != null:
		_main._cancel_vs_search()
		await _frames(3)
	# --- Cancel: closes with no matchmaking ---
	Save.player_name = "Player"
	Save.save()
	_main._home.carrom_chosen.emit()
	var sheet2_ok := await _wait_for_condition(func() -> bool: return _main._name_sheet != null, 5.0)
	_check("name sheet: sheet opens again after resetting the name", sheet2_ok)
	if sheet2_ok:
		_find_button(_main._name_sheet, "Cancel").pressed.emit()
		await _frames(3)
		_check("name sheet: Cancel closes the sheet", _main._name_sheet == null)
		_check("name sheet: Cancel starts no matchmaking", _main._vs == null)
	# --- Re-entrancy: a second online tap while the sheet is open
	# does nothing (still exactly one sheet) ---
	_main._home.carrom_chosen.emit()
	var sheet3_ok := await _wait_for_condition(func() -> bool: return _main._name_sheet != null, 5.0)
	_check("name sheet: sheet opens for the re-entrancy check", sheet3_ok)
	if sheet3_ok:
		var first_sheet: NameSheet = _main._name_sheet
		_main._home.carrom_chosen.emit()
		await _frames(5)
		var sheets := 0
		for n in _main.get_children():
			if n is NameSheet:
				sheets += 1
		_check("name sheet: second online tap opens no second sheet", sheets == 1 and _main._name_sheet == first_sheet, str(sheets))
		_find_button(_main._name_sheet, "Cancel").pressed.emit()
		await _frames(3)
	_finish()

func _finish() -> void:
	Friends.stop_listening()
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
	if _mock_pid > 0:
		OS.kill(_mock_pid)
		_mock_pid = -1
	_done = true
	print("=== %d passed, %d failed ===" % [_passed, _failed])
	for f in _failures:
		print("FAIL: ", f)
	get_tree().quit(0 if _failed == 0 else 1)
