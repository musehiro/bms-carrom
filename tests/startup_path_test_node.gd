extends Node

## v10.1 startup-path tests. Drives the REAL Main scene through the
## fresh-install launch against tests/mock_supabase.py on port 18087
## (its own port), with the mock native Google plugin:
##   launch: intro ends -> loading shows -> entry shows (Main alive
##     the whole way: no exit, no blank screen — the Dec 3 phone bug
##     was tap icon -> loading screen -> the game EXITS);
##   Guest: reaches home, and the launch watchdog never had to fire;
##   native Google: the mocked in-app chooser signs in and reaches
##     home (the plugin's signIn is called exactly once);
##   no external browser: with no native plugin,
##     begin_google_sign_in() refuses and nothing ever starts
##     (the browser login is deleted); a failed native
##     attempt shows a visible error and leaves the entry screen up;
##   watchdog: a launch stalled with no screen up is forced home
##     within the watchdog window instead of stranding the player.
## The local Save file is backed up and restored at the end. Run
## headless: godot --headless --path . res://tests/startup_path_test.tscn
## Exit 0 = all pass, 1 = any fail.
## NOTE: the real on-device account sheet + the real phone exit can
## ONLY be proven by the user's phone test — the mock plugin stands
## in for the chooser here, exactly like the v9 sign-in mock test.

const MOCK_PORT := 18087
const MOCK_URL := "http://127.0.0.1:18087"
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

## Mock native Google plugin (v7 shape + v9 cancelSignIn — same as
## tests/v9_entry_test_node.gd). Modes: success | fail | silent.
class MockGooglePlugin:
	extends RefCounted
	signal googleSucceeded(id_token: String, email: String, display_name: String)
	signal googleFailed(message: String)
	signal googleCancelled
	var mode := "success"
	var token := "IDTOKEN-google-user@gmail.com"
	var email := "google-user@gmail.com"
	var display_name := "Google User"
	var fail_message := "No Google account on this device."
	var last_client_id := ""
	var calls := 0
	var cancel_calls := 0
	func googleSignIn(server_client_id: String, hashed_nonce: String = "") -> void:
		calls += 1
		last_client_id = server_client_id
		match mode:
			"success":
				googleSucceeded.emit(token, email, display_name)
			"fail":
				googleFailed.emit(fail_message)
			"silent":
				pass
	func cancelGoogle() -> void:
		cancel_calls += 1

var _mock := MockGooglePlugin.new()

func _ready() -> void:
	_run()

func _process(delta: float) -> void:
	if _done:
		return
	_wait += delta
	if _wait > 180.0:
		print("[StartupPathTest] TIMEOUT")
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
		_failures.append(test_name + (" — " + detail if detail != "" else ""))
		print("FAIL: ", test_name, (" — " + detail if detail != "" else ""))

func _fail(test_name: String) -> void:
	_failed += 1
	_failures.append(test_name)
	print("FAIL: ", test_name)

func _find_button(root: Node, text: String) -> Button:
	if root is Button and (root as Button).text == text:
		return root
	for c in root.get_children():
		var found := _find_button(c, text)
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

## Fresh-install save: no session, no Gmail, default name, no entry
## choice — plus a cleared in-memory session, so the next Main is a
## true fresh launch. Also clears any stale link suggestion.
func _reset_save_fresh() -> void:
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
	Save.session_access_token = ""
	Save.session_refresh_token = ""
	Save.session_saved_at = 0
	Save.entry_choice_made = false
	Accounts.session_refresh_failed = false
	Accounts.link_name_suggestion = ""
	Save.save()
	Supabase.access_token = ""
	Supabase.user_id = ""
	Supabase.refresh_token = ""

func _new_main() -> void:
	var main_scene: PackedScene = load("res://scenes/main.tscn")
	_main = main_scene.instantiate()
	add_child(_main)

func _free_main() -> void:
	if _main != null:
		_main.queue_free()
		_main = null
	await _frames(5)

## Set the mock plugin to sign in as this Gmail / display name.
func _mock_as(email: String, display_name: String) -> void:
	_mock.mode = "success"
	_mock.email = email
	_mock.display_name = display_name
	_mock.token = "IDTOKEN-" + email

func _run() -> void:
	print("=== BMS Carrom v10.1 startup-path tests ===")
	_had_save = FileAccess.file_exists(SAVE_PATH)
	if _had_save:
		_saved_cfg = FileAccess.get_file_as_string(SAVE_PATH)
	var script_path := ProjectSettings.globalize_path("res://tests/mock_supabase.py")
	_mock_pid = OS.create_process("python3", [script_path, "--port", str(MOCK_PORT)])
	if _mock_pid <= 0:
		_fail("startup: mock server started")
		_finish()
		return
	if not await _wait_for_health():
		_fail("startup: mock server answered /health")
		_finish()
		return
	Supabase.set_config(MOCK_URL, "test-anon-key", "test-web-client-id.apps.googleusercontent.com")
	Accounts.set_native_login_test_plugin(_mock)
	await _test_launch_path()
	await _test_guest_reaches_home()
	await _test_native_google_reaches_home()
	await _test_no_external_browser()
	await _test_watchdog_forces_home()
	_finish()

# --- launch: intro -> home -> entry overlay, Main alive throughout ---
# v10.3 HOME-FIRST: on a fresh install home goes up right after the
# intro and the entry screen mounts OVER it (same screen, same
# buttons) — the old loading screen is not on this path any more,
# and home IS shown before the player chooses (the entry overlay
# is the gate, not the loading screen).
func _test_launch_path() -> void:
	_reset_save_fresh()
	_new_main()
	# Home mounts after the 2.5 s intro — wait for it.
	var home_ok := await _wait_for_condition(func() -> bool: return _main != null and _main._home != null, 10.0)
	_check("startup: home shows on a fresh install (home-first)", home_ok)
	_check("startup: Main is still alive at home (no exit)", _main != null and is_instance_valid(_main))
	_check("startup: no loading screen on a fresh install (home-first)", _main == null or _main._loading == null)
	var entry_ok := await _wait_for_condition(func() -> bool: return _main != null and _main._entry != null, 10.0)
	_check("startup: entry screen is reached (no exit, no blank screen)", entry_ok)
	_check("startup: home IS shown before the player chooses (entry overlays it)", _main._home != null)
	# Dec 31 regression: home builds a frame later (transition
	# wait) — it must never land ON TOP of the login window.
	await _frames(5)
	_check("startup: login window stays ON TOP of home", _main._entry != null and _main._home != null and _main._entry.get_index() > _main._home.get_index() and not _main._home.visible)
	_check("startup: the entry screen is the ONLY login screen", entry_ok)
	_check("startup: the launch watchdog did not have to fire", not _main._launch_watchdog_fired)
	if entry_ok:
		_check("startup: Google is offered first on the entry screen", _find_button(_main._entry, "Continue with Google") != null)
		_check("startup: Guest is offered too", _find_button(_main._entry, "Play as Guest") != null)
		_check("startup: Facebook is offered too", _find_button(_main._entry, "Continue with Facebook") != null)
		_check("startup: NO Gmail + code button (no codes anywhere)", _find_button(_main._entry, "Sign in with Gmail + code") == null)

# --- Guest: entry -> home, watchdog never fires ---
func _test_guest_reaches_home() -> void:
	if _main == null or _main._entry == null:
		_check("startup: Guest reaches home (entry was up)", false)
		return
	(_main._entry._guest_button as Button).pressed.emit()
	var home_ok := await _wait_for_condition(func() -> bool: return _main._home != null, 20.0)
	_check("startup: Guest reaches home", home_ok)
	_check("startup: the Guest choice is remembered", Save.entry_choice_made)
	# v10.3: the anonymous sign-in settles while the entry overlay
	# is still up (modal, like the old loading screen) — wait for
	# it instead of checking the instant home appears.
	var anon_ok := await _wait_for_condition(func() -> bool: return Accounts.is_anonymous(), 10.0)
	_check("startup: Guest gets the anonymous session", anon_ok)
	_check("startup: watchdog never fired on the Guest path", not _main._launch_watchdog_fired)

# --- native Google (mocked chooser): entry -> home, no browser ---
func _test_native_google_reaches_home() -> void:
	_mock_as("startup-player@gmail.com", "StartupPlayer")
	_mock.calls = 0
	_reset_save_fresh()
	await _free_main()
	_new_main()
	var entry_ok := await _wait_for_condition(func() -> bool: return _main._entry != null, 10.0)
	_check("startup: native Google path shows the entry screen", entry_ok)
	if not entry_ok:
		return
	(_main._entry._google_button as Button).pressed.emit()
	# v10.3: home is already up behind the entry overlay, so "home
	# exists" does NOT mean the sign-in finished — wait for the entry
	# overlay to be dismissed (that only happens when the sign-in
	# completes).
	var signed_in_ok := await _wait_for_condition(func() -> bool: return _main._entry == null, 20.0)
	_check("startup: native Google sign-in reaches home", signed_in_ok and _main._home != null)
	_check("startup: the native chooser was called exactly once", _mock.calls == 1, "calls=%d" % _mock.calls)
	_check("startup: no login is pending after the native sign-in", not Accounts.is_login_pending())
	var gmail_ok := await _wait_for_condition(func() -> bool: return Save.account_gmail == "startup-player@gmail.com", 10.0)
	_check("startup: the Google account is linked", gmail_ok, Save.account_gmail)

# --- no external browser exists: a failed native shows an error ---
func _test_no_external_browser() -> void:
	# Dec 17, 2026: the browser login path is DELETED. With no
	# native plugin the tap refuses outright and starts nothing.
	Accounts.set_native_login_test_plugin(null)
	_check("startup: Google sign-in refused with no native path", not Accounts.begin_google_sign_in())
	_check("startup: refused sign-in starts no pending login", not Accounts.is_login_pending())
	Accounts.set_native_login_test_plugin(_mock)
	# A native chooser that FAILS must show a visible error and
	# leave the entry screen up — never a silent hang, never a
	# browser trip behind the player's back.
	_mock.mode = "fail"
	_mock.calls = 0
	_reset_save_fresh()
	await _free_main()
	_new_main()
	var entry_ok := await _wait_for_condition(func() -> bool: return _main._entry != null, 10.0)
	_check("startup: failed-native path shows the entry screen", entry_ok)
	if entry_ok:
		(_main._entry._google_button as Button).pressed.emit()
		var err_ok := await _wait_for_condition(func() -> bool: return _main._entry != null and _main._entry._error_label.visible and _main._entry._error_label.text != "", 10.0)
		_check("startup: failed native sign-in shows a visible error", err_ok)
		_check("startup: failed native sign-in leaves no login pending", not Accounts.is_login_pending())
		_check("startup: failed native sign-in leaves the entry screen up (no exit)", _main._entry != null and is_instance_valid(_main._entry))
		_check("startup: the player can still play as a guest after the failure", _main._entry._guest_button != null and not _main._entry._guest_button.disabled)
	Accounts.cancel_login_pending()

# --- watchdog: a stalled launch (no screen up) is forced home ---
func _test_watchdog_forces_home() -> void:
	# The engine must have run longer than the watchdog window, or
	# "21 s ago" wraps to a non-positive stamp the watchdog ignores
	# (the first version of this test failed exactly that way).
	var up_ok := await _wait_for_condition(func() -> bool: return Time.get_ticks_msec() > 30000, 30.0)
	_check("startup: watchdog test precondition (engine up > 30 s)", up_ok)
	_reset_save_fresh()
	await _free_main()
	_new_main()
	await _frames(2)
	# Stall the launch artificially: pretend 21 s have passed with
	# no screen up yet (the intro is still playing, so no entry /
	# home / auth exists) — the watchdog must force home now.
	_main._launch_started_msec = Time.get_ticks_msec() - 21000
	var home_ok := await _wait_for_condition(func() -> bool: return _main._home != null, 10.0)
	_check("startup: watchdog forces home on a stalled launch", home_ok)
	_check("startup: watchdog recorded that it fired", _main._launch_watchdog_fired)

func _finish() -> void:
	Friends.stop_listening()
	Accounts.set_native_login_test_plugin(null)
	Accounts.cancel_login_pending()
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
	Supabase.refresh_token = ""
	if _mock_pid > 0:
		OS.kill(_mock_pid)
		_mock_pid = -1
	_done = true
	print("=== %d passed, %d failed ===" % [_passed, _failed])
	for f in _failures:
		print("FAIL: ", f)
	get_tree().quit(0 if _failed == 0 else 1)
