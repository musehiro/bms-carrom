extends Node

## First-launch register prompt test (v8, issue 3b) + fresh-install
## native chooser test (v8, issue 3a). Drives the REAL Main scene:
##   F1: fresh install (no account, never dismissed) -> the small
##       in-app register window shows RIGHT AWAY as the ONLY screen
##       (v8.1: the auth screen is NOT mounted underneath it).
##   F2: the prompt's Google button opens the NATIVE in-app chooser
##       with the exact shipped Web client id — no browser trip
##       (auth screen shows the native-pending state, paste row stays
##       hidden; the browser path would show the opposite).
##   F3: "Play as Guest" dismisses -> home opens (local play still
##       reachable, never trapped) and the dismissal is PERSISTED.
##       Top-games rule 1: the guest path is big and always offered —
##       a hard wall is never acceptable.
##   F4: relaunch after a dismissal -> no prompt ever again, and home
##       opens straight away (v8.1 durable guest: dismissed players
##       are NOT routed back to the auth screen on the next launch).
##   F5: an existing account -> no prompt at all.
##   F6: "Register with Gmail" hides the prompt, auth screen shows.
##   F7 (v8.1): "Sign in to your existing account" mounts the auth
##       screen on its SIGN IN tab — a returning player is never
##       steered into registering a second account.
## Run headless: godot --headless --path . res://tests/first_launch_prompt_test.tscn
## Exit 0 = all pass, 1 = any fail.

const SAVE_PATH := "user://bms_carrom_save.cfg"

var _passed := 0
var _failed := 0
var _main = null
var _done := false
var _wait := 0.0
var _saved_cfg := ""
var _had_save := false
var _signal_seen := false
var _signal_ok := false

## Mock native plugin (same signIn + signals as the real
## GodotGoogleSignIn plugin; same shape as the MockGooglePlugin in
## tests/google_signin_native_test.gd and tests/supabase_mock_test_node.gd).
class MockGooglePlugin:
	extends RefCounted
	signal signInSucceeded(id_token: String, email: String, display_name: String)
	signal signInFailed(message: String)
	signal signInCancelled
	var mode := "success" # success | cancel | fail
	var token := "IDTOKEN-prompt-user@gmail.com"
	var email := "prompt-user@gmail.com"
	var display_name := "Prompt User"
	var last_client_id := ""
	var calls := 0
	func signIn(server_client_id: String) -> void:
		calls += 1
		last_client_id = server_client_id
		match mode:
			"success":
				signInSucceeded.emit(token, email, display_name)
			"cancel":
				signInCancelled.emit()
			"fail":
				signInFailed.emit("No Google account on this device.")

func _ready() -> void:
	# Back up the on-disk save first: this test mutates the account +
	# the dismissal flag, and must leave no trace (same pattern as
	# the mock scene test).
	_had_save = FileAccess.file_exists(SAVE_PATH)
	if _had_save:
		_saved_cfg = FileAccess.get_file_as_string(SAVE_PATH)
	_reset_no_account(false)
	Accounts.cancel_pending_return()
	# Hermetic start: local-only, so no section depends on the shipped
	# backend_config.json (F2 sets its own config explicitly).
	Supabase.set_config("", "", "")
	_launch_main()
	_run()

func _process(delta: float) -> void:
	if _done:
		return
	_wait += delta
	if _wait > 90.0:
		print("[FirstLaunchPromptTest] TIMEOUT")
		_finish(1)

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

func _find_button(root: Node, text: String) -> Button:
	if root is Button and (root as Button).text == text:
		return root
	for c in root.get_children():
		var found := _find_button(c, text)
		if found:
			return found
	return null

func _find_label_containing(root: Node, text: String) -> Label:
	if root is Label and (root as Label).text.contains(text):
		return root
	for c in root.get_children():
		var found := _find_label_containing(c, text)
		if found:
			return found
	return null

## Fresh-install state: no account, no session, dismissal flag as given.
func _reset_no_account(dismissed: bool) -> void:
	Save.account_gmail = ""
	Save.account_id = ""
	Save.account_verified = false
	Save.account_created_at = ""
	Save.account_synced_at = 0
	Save.session_access_token = ""
	Save.session_refresh_token = ""
	Save.session_saved_at = 0
	Save.player_name = "Player"
	Save.register_prompt_dismissed = dismissed
	Save.save()

func _launch_main() -> void:
	var main_scene: PackedScene = load("res://scenes/main.tscn")
	_main = main_scene.instantiate()
	add_child(_main)

func _relaunch_main() -> void:
	if _main != null:
		_main.queue_free()
		_main = null
		await _frames(3)
	_launch_main()
	await _frames(5)

func _prompt() -> Node:
	if _main == null:
		return null
	return _main.get("_first_launch_prompt") as Node

func _shipped_client_id() -> String:
	var cfg: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://backend_config.json"))
	if not (cfg is Dictionary):
		return ""
	return String((cfg as Dictionary).get("google_client_id", ""))

func _on_google_finished(ok: bool, _message: String) -> void:
	_signal_seen = true
	_signal_ok = ok

func _run() -> void:
	await _frames(5)
	# --- F1: prompt shows right away on a fresh install, ALONE ---
	# v8.1 single entry: the prompt is the ONLY screen — the auth
	# screen is not mounted underneath it (the v8 stacking).
	var prompt := _prompt()
	_check("prompt: auth screen NOT mounted under the prompt (single entry)", _main._auth == null)
	_check("prompt: register window shows right away on first launch", prompt != null)
	_check("prompt: window is visible", prompt != null and prompt.is_visible_in_tree())
	_check("prompt: Google option is prominent", prompt != null and _find_button(prompt, "Continue with Google") != null)
	_check("prompt: Gmail register option present", prompt != null and _find_button(prompt, "Register with Gmail") != null)
	_check("prompt: sign-in option present for an existing account", prompt != null and _find_button(prompt, "Sign in to your existing account") != null)
	_check("prompt: dismissible — Play as Guest present", prompt != null and _find_button(prompt, "Play as Guest") != null)
	_check("prompt: copy is honest — progress stays on this phone only without registering", prompt != null and _find_label_containing(prompt, "stays only on this phone") != null)
	# --- F3: Play as Guest -> home (local play), dismissal persisted ---
	var later := _find_button(prompt, "Play as Guest") if prompt != null else null
	_check("prompt: Play as Guest button found", later != null)
	# v8.1 (top-games rule 1): the guest path is BIG — a gold 3D
	# button at the same 24 px as the Google option, not a small
	# dismiss link.
	_check("prompt: Play as Guest is a prominent button", later != null and later.get_theme_font_size("font_size") == 24)
	if later != null:
		later.pressed.emit()
	await _frames(5)
	_check("prompt: Play as Guest opens home (local play, never trapped)", _main._home != null)
	_check("prompt: Play as Guest hides the window", _prompt() == null)
	_check("prompt: dismissal is persisted", Save.register_prompt_dismissed)
	var cfg := ConfigFile.new()
	cfg.load(SAVE_PATH)
	_check("prompt: dismissal is persisted on disk", bool(cfg.get_value("settings", "register_prompt_dismissed", false)))
	# --- F4: relaunch after dismissal -> no prompt ever again, and
	# the player still reaches HOME (v8.1 durable guest) ---
	await _relaunch_main()
	_check("prompt: no prompt on relaunch after dismissal", _prompt() == null)
	_check("prompt: no auth screen on relaunch after dismissal (guest stays a guest)", _main._auth == null)
	_check("prompt: home shown on relaunch after dismissal (guest play persists)", _main._home != null)
	# --- F5: an existing account -> no prompt at all ---
	Save.account_gmail = "test.player@gmail.com"
	Save.account_id = "uid-1"
	Save.account_verified = true
	Save.register_prompt_dismissed = false
	Save.save()
	await _relaunch_main()
	# The loading path restores the (empty) session, then shows home —
	# the bar alone needs ~1.5 s of real time, so wait on the clock,
	# not on a frame count (headless frames run faster than real time).
	var home_deadline := Time.get_unix_time_from_system() + 15.0
	while _main._home == null and Time.get_unix_time_from_system() < home_deadline:
		await _frames(5)
	_check("prompt: no prompt when an account exists", _prompt() == null)
	_check("prompt: home shown for an existing account", _main._home != null)
	# --- F2: prompt Google -> native chooser, exact shipped client id, no browser ---
	_reset_no_account(false)
	Accounts.cancel_pending_return()
	var shipped_id := _shipped_client_id()
	_check("prompt: shipped config carries a Web client id", shipped_id != "" and shipped_id.ends_with(".apps.googleusercontent.com"), shipped_id)
	# A dummy backend (configured, so the native gate passes) + the
	# mock plugin standing in for the real GodotGoogleSignIn plugin.
	# The token exchange then fails against the dummy URL — the point
	# here is the CHOOSER call (exact client id, no browser), not the
	# exchange (the mock scene test proves the exchange end to end).
	Supabase.set_config("https://127.0.0.1:9", "test-anon-key", shipped_id)
	var mock := MockGooglePlugin.new()
	Accounts.set_google_signin_test_plugin(mock)
	_signal_seen = false
	_signal_ok = false
	Accounts.google_finished.connect(_on_google_finished)
	await _relaunch_main()
	prompt = _prompt()
	_check("prompt: window shows again on a fresh install (flag reset)", prompt != null)
	var pgoogle := _find_button(prompt, "Continue with Google") if prompt != null else null
	_check("prompt: Google button found in the window", pgoogle != null)
	if pgoogle != null:
		pgoogle.pressed.emit()
		# The native-pending state is transient when the exchange fails
		# fast (dummy backend) — read it in the SAME frame as the tap,
		# before the await below lets the flow finish and clear it.
		_check("prompt: auth screen shows the NATIVE pending state", _main._auth != null and _main._auth._google_native_pending)
		_check("prompt: paste-code row stays hidden (no browser trip)", _main._auth != null and not _main._auth._paste_row.is_visible_in_tree())
	await _frames(5)
	_check("prompt: Google tap hides the window", _prompt() == null)
	_check("prompt: native chooser called once", mock.calls == 1, str(mock.calls))
	_check("prompt: chooser got the exact shipped client id", mock.last_client_id == shipped_id, mock.last_client_id)
	# The exchange against the dummy URL fails — wait for the finish
	# signal so the pending state is fully resolved, not left hanging.
	var deadline := Time.get_unix_time_from_system() + 15.0
	while not _signal_seen and Time.get_unix_time_from_system() < deadline:
		await get_tree().create_timer(0.1).timeout
	_check("prompt: native sign-in attempt finishes (exchange fails on dummy backend)", _signal_seen)
	_check("prompt: native attempt reports failure, not success", not _signal_ok)
	_check("prompt: failed attempt leaves no account behind", not Accounts.has_account())
	Accounts.google_finished.disconnect(_on_google_finished)
	Accounts.set_google_signin_test_plugin(null)
	Accounts.cancel_pending_return()
	Supabase.set_config("", "", "")
	# --- F6: Register with Gmail mounts the auth screen ---
	_reset_no_account(false)
	Accounts.cancel_pending_return()
	await _relaunch_main()
	prompt = _prompt()
	_check("prompt: window shows again for the Gmail path", prompt != null)
	var pgmail := _find_button(prompt, "Register with Gmail") if prompt != null else null
	_check("prompt: Gmail button found in the window", pgmail != null)
	if pgmail != null:
		pgmail.pressed.emit()
	await _frames(5)
	_check("prompt: Gmail choice hides the window", _prompt() == null)
	_check("prompt: auth screen mounts for Gmail registration", _main._auth != null)
	_check("prompt: Gmail choice lands on the REGISTER tab", _main._auth != null and _main._auth._mode == "register")
	# --- F7 (v8.1): Sign in mounts the auth screen on SIGN IN ---
	_reset_no_account(false)
	Accounts.cancel_pending_return()
	await _relaunch_main()
	prompt = _prompt()
	_check("prompt: window shows again for the sign-in path", prompt != null)
	var psignin := _find_button(prompt, "Sign in to your existing account") if prompt != null else null
	_check("prompt: sign-in button found in the window", psignin != null)
	if psignin != null:
		psignin.pressed.emit()
	await _frames(5)
	_check("prompt: sign-in choice hides the window", _prompt() == null)
	_check("prompt: auth screen mounts for sign-in", _main._auth != null)
	_check("prompt: sign-in choice lands on the SIGN IN tab", _main._auth != null and _main._auth._mode == "signin")
	_finish(0 if _failed == 0 else 1)

func _finish(exit_code: int) -> void:
	if _done:
		return
	_done = true
	# Restore the real save file (the test mutated the account + the
	# dismissal flag) and the shipped backend state.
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
	print("=== first launch prompt test: %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(exit_code)
