extends Node

## v9 native Google sign-in — Accounts / UI level (mock Supabase).
## Drives the REAL Accounts autoload + the REAL EntryScreen and Main
## link sheet against tests/mock_supabase.py (local GoTrue mock):
##   S1: native success wires through (chooser token -> session ->
##       Gmail linked, no wipe).
##   S2: native failure with the SHA-1-style message ([28444]) ends
##       as a VISIBLE google_finished(false) with that message — the
##       account is untouched, the button comes back.
##   S3: entry screen (the ONLY login screen since the 2026-12-06
##       login rework — auth_screen.gd is deleted) — after that
##       failure the error is VISIBLE on the screen and the NEXT
##       Google tap goes to the BROWSER PKCE path (no second native
##       call), with the "browser instead" note.
##   S4: timeout — a silent plugin resolves as a "timed out" failure
##       (still_waiting fired first) and a retry works right after.
##   S5: cancel-then-retry — cancelling a showing chooser and tapping
##       again starts a FRESH native run (no "already in progress",
##       the cancelled run stays silent).
##   S6: Main "Save your progress" sheet — a native link failure
##       arms the browser fallback for the next tap, with the hint
##       in the error label.
##   S7: the same sheet — the Facebook button with the provider
##       not configured reports the failure visibly (no dead
##       button, no crash).
## Run headless: godot --headless --path . res://tests/v9_signin_mock_test.tscn
## Exit 0 = all pass, 1 = any fail.
## NOTE: the real on-device account sheet can ONLY be proven by the
## user's phone test, and the pending SHA-1 registration may still
## block native sign-in until the user does it.

const MOCK_PORT := 18081
const MOCK_URL := "http://127.0.0.1:18081"
const SAVE_PATH := "user://bms_carrom_save.cfg"

var _passed := 0
var _failed := 0
var _failures: Array = []
var _done := false
var _wait := 0.0
var _mock_pid := -1
var _saved_cfg := ""
var _had_save := false
var _signal_seen := false
var _finish_count := 0
var _last_finish_ok := false
var _last_finish_msg := ""
var _link_finish_count := 0
var _last_link_ok := false
var _last_link_msg := ""
var _fb_link_finish_count := 0
var _last_fb_link_msg := ""
var _still_waiting_count := 0

## Mock native Google plugin (v7 shape + v9 cancelSignIn). Modes:
## success | cancel | fail | silent | deferred.
class MockGooglePlugin:
	extends RefCounted
	signal signInSucceeded(id_token: String, email: String, display_name: String)
	signal signInFailed(message: String)
	signal signInCancelled
	var mode := "success"
	var token := "IDTOKEN-google-user@gmail.com"
	var email := "google-user@gmail.com"
	var display_name := "Google User"
	var fail_message := "No Google account on this device."
	var last_client_id := ""
	var calls := 0
	var cancel_calls := 0
	func signIn(server_client_id: String) -> void:
		calls += 1
		last_client_id = server_client_id
		match mode:
			"success":
				signInSucceeded.emit(token, email, display_name)
			"cancel":
				signInCancelled.emit()
			"fail":
				signInFailed.emit(fail_message)
			"deferred":
				call_deferred("_emit_success")
			"silent":
				pass
	func cancelSignIn() -> void:
		cancel_calls += 1
	func _emit_success() -> void:
		signInSucceeded.emit(token, email, display_name)

func _ready() -> void:
	_run()

func _process(delta: float) -> void:
	if _done:
		return
	_wait += delta
	if _wait > 120.0:
		_fail("v9 mock test timed out")
		_finish()

func _check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		_passed += 1
		print("PASS: ", name)
	else:
		_failed += 1
		_failures.append(name + (" — " + detail if detail != "" else ""))
		print("FAIL: ", name, (" — " + detail if detail != "" else ""))

func _fail(name: String) -> void:
	_failed += 1
	_failures.append(name)
	print("FAIL: ", name)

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
	Supabase.refresh_token = ""
	Supabase.user_id = ""
	Accounts.set_google_signin_test_plugin(null)
	if _mock_pid > 0:
		OS.kill(_mock_pid)
		_mock_pid = -1
	_done = true
	print("=== %d passed, %d failed ===" % [_passed, _failed])
	for f in _failures:
		print("FAIL: ", f)
	get_tree().quit(0 if _failed == 0 else 1)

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

func _wait_for_condition(cond: Callable, timeout_sec: float) -> bool:
	var deadline := Time.get_unix_time_from_system() + timeout_sec
	while Time.get_unix_time_from_system() < deadline:
		if cond.call():
			return true
		await get_tree().create_timer(0.1).timeout
	return cond.call()

func _wait_for_signal(sig: Signal, timeout_sec: float) -> bool:
	_signal_seen = false
	var set_flag := func(_a = null, _b = null, _c = null) -> void: _signal_seen = true
	sig.connect(set_flag)
	var deadline := Time.get_unix_time_from_system() + timeout_sec
	while Time.get_unix_time_from_system() < deadline:
		if _signal_seen:
			sig.disconnect(set_flag)
			return true
		await get_tree().create_timer(0.1).timeout
	sig.disconnect(set_flag)
	return _signal_seen

## Begin a native sign-in and wait for google_finished; captures
## the outcome in _last_finish_*. Returns true when the signal fired.
func _begin_native_and_wait(begin_callable: Callable, timeout_sec: float) -> bool:
	_finish_count = 0
	var recorder := func(ok: bool, msg: String) -> void:
		_finish_count += 1
		_last_finish_ok = ok
		_last_finish_msg = msg
	Accounts.google_finished.connect(recorder)
	var started: bool = begin_callable.call()
	var fired := false
	if started:
		fired = await _wait_for_condition(func() -> bool: return _finish_count > 0, timeout_sec)
	Accounts.google_finished.disconnect(recorder)
	return started and fired

func _find_button_containing(root: Node, text: String) -> Button:
	if root is Button and (root as Button).text.contains(text):
		return root
	for c in root.get_children():
		var found := _find_button_containing(c, text)
		if found:
			return found
	return null

func _run() -> void:
	print("=== BMS Carrom v9 Google sign-in mock tests ===")
	_had_save = FileAccess.file_exists(SAVE_PATH)
	if _had_save:
		_saved_cfg = FileAccess.get_file_as_string(SAVE_PATH)
	Save.coins = 1000
	Save.xp = 0
	Save.matches_played = 0
	Save.matches_won = 0
	Save.online_wins = 0
	Save.queens_covered = 0
	Save.account_gmail = ""
	Save.account_id = ""
	Save.account_verified = false
	Save.account_created_at = ""
	Save.account_synced_at = 0
	Save.player_name = "Player"
	Save.session_access_token = ""
	Save.session_refresh_token = ""
	Save.session_saved_at = 0
	Accounts.session_refresh_failed = false
	Save.save()
	Accounts.cancel_pending_return()
	var script_path := ProjectSettings.globalize_path("res://tests/mock_supabase.py")
	_mock_pid = OS.create_process("python3", [script_path, "--port", str(MOCK_PORT)])
	if _mock_pid <= 0:
		_fail("could not start the mock Supabase server")
		_finish()
		return
	if not await _wait_for_health():
		_fail("mock Supabase server did not answer /health")
		_finish()
		return
	Supabase.set_config(MOCK_URL, "test-anon-key", "test-web-client-id.apps.googleusercontent.com")
	var mock := MockGooglePlugin.new()
	Accounts.set_google_signin_test_plugin(mock)
	Accounts.google_still_waiting.connect(func() -> void: _still_waiting_count += 1)
	# --- S1: native success wires through ---
	var ok1 := await _begin_native_and_wait(Accounts.begin_native_google_sign_in, 5.0)
	_check("v9 S1: native success finishes", ok1)
	_check("v9 S1: native success signs in", _last_finish_ok, _last_finish_msg)
	_check("v9 S1: native Gmail linked", Save.account_gmail == "google-user@gmail.com" and Accounts.is_verified())
	_check("v9 S1: plugin got the Web client id", mock.last_client_id == "test-web-client-id.apps.googleusercontent.com" and mock.calls == 1)
	# --- S2: native failure (SHA-1 style) is a VISIBLE failure ---
	mock.mode = "fail"
	mock.fail_message = "[28444] Developer console is not set up correctly."
	var ok2 := await _begin_native_and_wait(Accounts.begin_native_google_sign_in, 5.0)
	_check("v9 S2: native failure finishes the signal", ok2)
	_check("v9 S2: native failure reports failure, not success", not _last_finish_ok)
	_check("v9 S2: native failure keeps the real message", _last_finish_msg.contains("[28444]"), _last_finish_msg)
	_check("v9 S2: native failure leaves the account alone", Save.account_gmail == "google-user@gmail.com" and Accounts.is_verified())
	# --- S3: entry screen shows the error and the NEXT tap goes browser ---
	# (Login rework 2026-12-06: the entry screen IS the login screen
	# now — auth_screen.gd is deleted, and the entry screen carries
	# the same native-failure behaviour: visible error, one-shot
	# browser fallback, single-run double-tap guard.)
	Accounts.cancel_pending_return()
	var entry = load("res://scripts/entry_screen.gd").new()
	add_child(entry)
	await get_tree().create_timer(0.3).timeout
	_finish_count = 0
	var recorder3 := func(ok: bool, msg: String) -> void:
		_finish_count += 1
		_last_finish_ok = ok
		_last_finish_msg = msg
	Accounts.google_finished.connect(recorder3)
	var calls_before := mock.calls
	entry._on_google_pressed()
	var fired3 := await _wait_for_condition(func() -> bool: return _finish_count > 0, 5.0)
	_check("v9 S3: entry-screen tap finishes after a native failure", fired3)
	_check("v9 S3: entry-screen tap reports the failure", not _last_finish_ok and _last_finish_msg.contains("[28444]"), _last_finish_msg)
	_check("v9 S3: entry screen shows the error visibly", entry._error_label.visible and entry._error_label.text.contains("[28444]"), entry._error_label.text)
	_check("v9 S3: entry screen arms the browser fallback", entry._native_failed_once)
	_check("v9 S3: Google button is back enabled after the failure", not entry._google_button.disabled)
	# The NEXT tap must go to the browser PKCE path: no second native
	# call, a browser return pending, and the "browser instead" note.
	_finish_count = 0
	entry._on_google_pressed()
	await get_tree().create_timer(0.5).timeout
	_check("v9 S3: next tap does NOT call the native plugin again", mock.calls == calls_before + 1, "calls=%d expected=%d" % [mock.calls, calls_before + 1])
	_check("v9 S3: next tap starts a browser return", Accounts.is_return_pending() and Accounts._return_kind == "google", Accounts._return_kind)
	_check("v9 S3: next tap says it is using the browser instead", entry._info_label.text.contains("browser"), entry._info_label.text)
	_check("v9 S3: no native finish fired for the browser tap", _finish_count == 0)
	Accounts.google_finished.disconnect(recorder3)
	Accounts.cancel_pending_return()
	entry._set_google_pending(false)
	# Double-tap guard on the screen: two presses while the chooser
	# is showing start exactly one native run. The recorder is
	# connected BEFORE the presses: the deferred mock answers fast
	# and a wait started afterwards would miss the finish.
	mock.mode = "deferred"
	mock.calls = 0
	_finish_count = 0
	var recorder_dd := func(ok: bool, msg: String) -> void:
		_finish_count += 1
		_last_finish_ok = ok
		_last_finish_msg = msg
	Accounts.google_finished.connect(recorder_dd)
	entry._on_google_pressed()
	entry._on_google_pressed()
	await get_tree().create_timer(0.5).timeout
	_check("v9 S3: double-tap starts exactly one native run", mock.calls == 1, str(mock.calls))
	var ddok := await _wait_for_condition(func() -> bool: return _finish_count > 0, 5.0)
	_check("v9 S3: double-tapped run still finishes", ddok)
	_check("v9 S3: double-tapped run succeeds", _last_finish_ok, _last_finish_msg)
	Accounts.google_finished.disconnect(recorder_dd)
	entry.queue_free()
	# --- S4: timeout resolves as a watchdog error, retry works ---
	mock.mode = "silent"
	Accounts._google_signin.result_timeout_sec = 0.6
	Accounts._google_signin.still_waiting_sec = 0.2
	_still_waiting_count = 0
	var ok4 := await _begin_native_and_wait(Accounts.begin_native_google_sign_in, 5.0)
	_check("v9 S4: silent plugin finishes as a timeout", ok4)
	_check("v9 S4: timeout reports failure with a timeout message", not _last_finish_ok and _last_finish_msg.contains("timed out"), _last_finish_msg)
	_check("v9 S4: still_waiting fired before the timeout", _still_waiting_count >= 1, str(_still_waiting_count))
	mock.mode = "success"
	var ok4b := await _begin_native_and_wait(Accounts.begin_native_google_sign_in, 5.0)
	_check("v9 S4: retry works right after a timeout", ok4b and _last_finish_ok, _last_finish_msg)
	Accounts._google_signin.result_timeout_sec = 120.0
	Accounts._google_signin.still_waiting_sec = 20.0
	# --- S5: cancel-then-retry starts a fresh run, no wedge ---
	mock.mode = "deferred"
	mock.calls = 0
	mock.cancel_calls = 0
	_finish_count = 0
	var recorder5 := func(ok: bool, msg: String) -> void:
		_finish_count += 1
		_last_finish_ok = ok
		_last_finish_msg = msg
	Accounts.google_finished.connect(recorder5)
	var started5 := Accounts.begin_native_google_sign_in()
	_check("v9 S5: first run starts", started5)
	Accounts.cancel_pending_return()
	_check("v9 S5: cancel asked the plugin to dismiss its chooser", mock.cancel_calls == 1, str(mock.cancel_calls))
	_check("v9 S5: wrapper is idle right after the cancel", not Accounts._google_signin.is_busy())
	_finish_count = 0
	mock.mode = "success"
	var started5b := Accounts.begin_native_google_sign_in()
	_check("v9 S5: retry starts after a cancel", started5b)
	_check("v9 S5: retry called the plugin again (no already-in-progress)", mock.calls == 2, str(mock.calls))
	var fired5 := await _wait_for_condition(func() -> bool: return _finish_count > 0, 5.0)
	_check("v9 S5: retry finishes", fired5)
	_check("v9 S5: retry succeeds", _last_finish_ok, _last_finish_msg)
	_check("v9 S5: cancelled run stayed silent (one finish only)", _finish_count == 1, str(_finish_count))
	Accounts.google_finished.disconnect(recorder5)
	# --- S6: Main link sheet — native failure arms browser fallback ---
	var main_scene: PackedScene = load("res://scenes/main.tscn")
	var main = main_scene.instantiate()
	add_child(main)
	var home_seen := await _wait_for_condition(func() -> bool: return main._home != null, 20.0)
	_check("v9 S6: Main reaches home", home_seen)
	if home_seen:
		main._show_link_sheet()
		await get_tree().create_timer(0.3).timeout
		var sheet_btn := _find_button_containing(main._link_sheet, "Continue with Google")
		_check("v9 S6: link sheet has its Google button", sheet_btn != null)
		if sheet_btn != null:
			mock.mode = "fail"
			mock.fail_message = "[28444] Developer console is not set up correctly."
			mock.calls = 0
			_link_finish_count = 0
			var recorder6 := func(ok: bool, msg: String) -> void:
				_link_finish_count += 1
				_last_link_ok = ok
				_last_link_msg = msg
			Accounts.google_link_finished.connect(recorder6)
			sheet_btn.pressed.emit()
			var fired6 := await _wait_for_condition(func() -> bool: return _link_finish_count > 0, 5.0)
			_check("v9 S6: native link failure finishes", fired6)
			_check("v9 S6: native link failure reports failure", not _last_link_ok)
			var err_label: Label = main._link_sheet_state["error"]
			_check("v9 S6: link sheet shows the error visibly", err_label.visible and err_label.text.contains("[28444]"), err_label.text)
			_check("v9 S6: link sheet says the next tap tries the browser", err_label.text.contains("browser instead"), err_label.text)
			_check("v9 S6: link sheet arms the browser fallback", main._link_native_failed_once)
			_check("v9 S6: link button is back enabled after the failure", not sheet_btn.disabled)
			# Next tap: browser link path, no second native call.
			_link_finish_count = 0
			sheet_btn.pressed.emit()
			var browser_pending := await _wait_for_condition(func() -> bool: return Accounts.is_return_pending() and Accounts._return_kind == "google_link", 5.0)
			_check("v9 S6: next tap starts a browser link return", browser_pending, Accounts._return_kind)
			_check("v9 S6: next tap does NOT call the native plugin again", mock.calls == 1, str(mock.calls))
			_check("v9 S6: no link finish fired for the browser tap", _link_finish_count == 0)
			Accounts.google_link_finished.disconnect(recorder6)
			Accounts.cancel_pending_return()
	# --- S7: link sheet — Facebook button, not-configured error ---
	main._close_link_sheet()
	await get_tree().create_timer(0.3).timeout
	main._show_link_sheet()
	await get_tree().create_timer(0.3).timeout
	var fb_sheet_btn := _find_button_containing(main._link_sheet, "Continue with Facebook")
	_check("v9 S7: link sheet has its Facebook button", fb_sheet_btn != null)
	if fb_sheet_btn != null:
		# Member vars, not locals: a GDScript lambda captures a
		# local int/String by value, so a local counter here would
		# never move (the S6 recorder uses members for this reason).
		_fb_link_finish_count = 0
		_last_fb_link_msg = ""
		var recorder7 := func(ok: bool, msg: String) -> void:
			_fb_link_finish_count += 1
			_last_fb_link_msg = msg
		Accounts.facebook_link_finished.connect(recorder7)
		fb_sheet_btn.pressed.emit()
		var fired7 := await _wait_for_condition(func() -> bool: return _fb_link_finish_count > 0, 5.0)
		_check("v9 S7: Facebook link finishes", fired7)
		_check("v9 S7: Facebook link reports not configured", _last_fb_link_msg.contains("not configured"), _last_fb_link_msg)
		var fb_err_label: Label = main._link_sheet_state["error"]
		_check("v9 S7: link sheet shows the error visibly", fb_err_label.visible and fb_err_label.text.contains("not configured"), fb_err_label.text)
		_check("v9 S7: Facebook button is back enabled after the failure", not fb_sheet_btn.disabled)
		Accounts.facebook_link_finished.disconnect(recorder7)
	_finish()
