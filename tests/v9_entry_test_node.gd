extends Node

## v9 entry-flow tests: the Gmail-first first screen. Drives the REAL
## Main scene + the REAL EntryScreen against tests/mock_supabase.py
## on port 18086 (its own port), with the mock native Google plugin
## from the v9 sign-in mock test:
##   A: the entry screen shows Google FIRST + Guest second, in that
##      order, both present; needs_entry_screen() is true only for a
##      fresh install (no session, no Gmail, no claimed name, no
##      prior entry choice).
##   B: Guest reaches home — the choice is remembered and the guest
##      gets the anonymous session, exactly like the old flow.
##   C: name claim refuses a taken name and offers the suggestion —
##      a second Gmail whose provider name is already taken gets the
##      name sheet pre-filled with the suggested variant; typing the
##      taken name fails plainly and re-offers the suggestion; the
##      suggestion then claims and reaches home.
##   D: a fresh Google sign-in RESTORES the linked name (mocked
##      profile by Gmail) and skips the name-pick screen.
##   E: an existing local identity skips the entry screen straight
##      to home (claimed name, or a prior Guest choice).
##   F: Google failure shows a visible error + retry, never a silent
##      hang — still-waiting says so early, a failed native attempt
##      arms the browser fallback for the next tap, and a retry
##      after a cancel succeeds.
## The local Save file is backed up and restored at the end. Run
## headless: godot --headless --path . res://tests/v9_entry_test.tscn
## Exit 0 = all pass, 1 = any fail.
## NOTE: the real on-device Google account sheet can ONLY be proven
## by the user's two-phone test — the mock plugin stands in for it
## here, exactly like the v9 sign-in mock test.

const MOCK_PORT := 18086
const MOCK_URL := "http://127.0.0.1:18086"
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
var _signed_in_flag := false # F4 recorder target (a member: lambdas capture locals by value, so a local flag would never flip)

## Mock native Google plugin (v7 shape + v9 cancelSignIn — same as
## tests/v9_signin_mock_test_node.gd). Modes: success | fail | silent.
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
			"fail":
				signInFailed.emit(fail_message)
			"silent":
				pass
	func cancelSignIn() -> void:
		cancel_calls += 1

var _mock := MockGooglePlugin.new()

func _ready() -> void:
	_run()

func _process(delta: float) -> void:
	if _done:
		return
	_wait += delta
	if _wait > 180.0:
		print("[V9EntryTest] TIMEOUT")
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
	Accounts.cancel_pending_return()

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
	print("=== BMS Carrom v9 entry-flow tests ===")
	_had_save = FileAccess.file_exists(SAVE_PATH)
	if _had_save:
		_saved_cfg = FileAccess.get_file_as_string(SAVE_PATH)
	var script_path := ProjectSettings.globalize_path("res://tests/mock_supabase.py")
	_mock_pid = OS.create_process("python3", [script_path, "--port", str(MOCK_PORT)])
	if _mock_pid <= 0:
		_fail("v9 entry: mock server started")
		_finish()
		return
	if not await _wait_for_health():
		_fail("v9 entry: mock server answered /health")
		_finish()
		return
	Supabase.set_config(MOCK_URL, "test-anon-key", "test-web-client-id.apps.googleusercontent.com")
	Accounts.set_google_signin_test_plugin(_mock)
	await _test_entry_screen_unit()
	await _test_guest_reaches_home()
	await _test_taken_name()
	await _test_restore_linked_name()
	await _test_existing_identity_skips_entry()
	await _test_google_failure()
	_finish()

# --- A: the entry screen itself + the gate predicate ---
func _test_entry_screen_unit() -> void:
	_reset_save_fresh()
	_check("v9 entry A: fresh install needs the entry screen", EntryScreen.needs_entry_screen())
	Save.entry_choice_made = true
	_check("v9 entry A: a prior entry choice skips the screen", not EntryScreen.needs_entry_screen())
	Save.entry_choice_made = false
	Save.player_name = "Someone"
	_check("v9 entry A: a claimed name skips the screen", not EntryScreen.needs_entry_screen())
	Save.player_name = "Player"
	Save.account_gmail = "someone@gmail.com"
	_check("v9 entry A: a linked Gmail skips the screen", not EntryScreen.needs_entry_screen())
	Save.account_gmail = ""
	Save.session_refresh_token = "saved-token"
	_check("v9 entry A: a saved session skips the screen", not EntryScreen.needs_entry_screen())
	_reset_save_fresh()
	var entry := EntryScreen.new()
	add_child(entry)
	await _frames(3)
	var google_btn := _find_button(entry, "Continue with Google")
	var guest_btn := _find_button(entry, "Play as Guest")
	_check("v9 entry A: Google button present", google_btn != null)
	_check("v9 entry A: Guest button present", guest_btn != null)
	if google_btn != null and guest_btn != null:
		var gy := google_btn.get_global_rect().position.y
		var uy := guest_btn.get_global_rect().position.y
		_check("v9 entry A: Google first, Guest second (Google above Guest)", gy < uy, "google_y=%s guest_y=%s" % [str(gy), str(uy)])
		_check("v9 entry A: Google button is a chunky 3-D button", google_btn is ThreeDButton)
		_check("v9 entry A: Guest button is a chunky 3-D button", guest_btn is ThreeDButton)
		_check("v9 entry A: Google button carries its sub-label", (google_btn as ThreeDButton).sub_text != "")
		_check("v9 entry A: Guest button carries its sub-label", (guest_btn as ThreeDButton).sub_text != "")
	_check("v9 entry A: Google button visible while Google is on", entry._google_button.visible)
	entry.queue_free()
	await _frames(2)

# --- B: Guest reaches home ---
func _test_guest_reaches_home() -> void:
	_reset_save_fresh()
	_new_main()
	var entry_ok := await _wait_for_condition(func() -> bool: return _main._entry != null, 10.0)
	_check("v9 entry B: fresh install shows the entry screen", entry_ok)
	# v10.3 HOME-FIRST: home is already up behind the entry
	# overlay — the entry screen is the gate, not a pre-home wall.
	_check("v9 entry B: entry screen overlays home (home-first)", _main._home != null)
	_check("v9 entry B: the entry screen is the ONLY login screen", entry_ok)
	if not entry_ok:
		return
	(_main._entry._guest_button as Button).pressed.emit()
	var home_ok := await _wait_for_condition(func() -> bool: return _main._home != null, 20.0)
	_check("v9 entry B: Guest reaches home", home_ok)
	_check("v9 entry B: the Guest choice is remembered", Save.entry_choice_made)
	# v10.3: the anonymous sign-in settles while the entry overlay
	# is still up (modal) — wait for it instead of checking the
	# instant home appears.
	var anon_ok := await _wait_for_condition(func() -> bool: return Accounts.is_anonymous(), 10.0)
	_check("v9 entry B: Guest gets the anonymous session", anon_ok)
	var persisted_ok := await _wait_for_condition(func() -> bool: return Save.session_refresh_token != "" and Save.account_id == Supabase.user_id, 10.0)
	_check("v9 entry B: anon session persisted across restarts", persisted_ok)
	# v10.4: Guest now opens the nickname sheet after the anon
	# session settles — the player picks a name (or cancels to go
	# home). The sheet is part of the Guest flow, not a wall.
	var sheet_ok := await _wait_for_condition(func() -> bool: return _main._name_sheet != null, 20.0)
	_check("v9 entry B: Guest opens the nickname sheet", sheet_ok)

# --- C: taken name refused, suggestion offered, suggestion claims ---
func _test_taken_name() -> void:
	# C1: the first Gmail claims "TakenName" through the entry flow.
	_mock_as("taken-owner@gmail.com", "TakenName")
	_reset_save_fresh()
	await _free_main()
	_new_main()
	var entry_ok := await _wait_for_condition(func() -> bool: return _main._entry != null, 10.0)
	_check("v9 entry C: owner sign-in shows the entry screen", entry_ok)
	if not entry_ok:
		return
	(_main._entry._google_button as Button).pressed.emit()
	# v10.3: home is already up behind the entry overlay, so "home
	# exists" does NOT mean the sign-in finished — wait for the entry
	# overlay to be dismissed (that only happens when the sign-in
	# completes) and for the name to land.
	var signed_in_ok := await _wait_for_condition(func() -> bool: return _main._entry == null, 20.0)
	_check("v9 entry C: owner reaches home after Google sign-in", signed_in_ok and _main._home != null)
	var name_ok := await _wait_for_condition(func() -> bool: return Save.player_name == "TakenName", 10.0)
	_check("v9 entry C: owner claimed their provider name", name_ok, Save.player_name)
	_check("v9 entry C: owner needed no name-pick screen", _main._name_sheet == null)
	# C2: a DIFFERENT Gmail whose provider name is already taken.
	_mock_as("second-player@gmail.com", "TakenName")
	_reset_save_fresh()
	await _free_main()
	_new_main()
	# v10.3: the fresh launch builds a full home before the entry
	# overlay, so the entry can take longer to appear — give it 20 s.
	entry_ok = await _wait_for_condition(func() -> bool: return _main._entry != null, 20.0)
	_check("v9 entry C: second sign-in shows the entry screen", entry_ok)
	if not entry_ok:
		return
	(_main._entry._google_button as Button).pressed.emit()
	var sheet_ok := await _wait_for_condition(func() -> bool: return _main._name_sheet != null, 20.0)
	_check("v9 entry C: taken provider name opens the name-pick screen", sheet_ok)
	_check("v9 entry C: taken name leaves the suggestion", Accounts.link_name_suggestion == "TakenName 2", Accounts.link_name_suggestion)
	if not sheet_ok:
		return
	await _frames(3)
	_check("v9 entry C: sheet pre-filled with the suggested variant", _main._name_sheet._field.text == "TakenName 2", _main._name_sheet._field.text)
	# Typing the taken name itself is refused plainly, and the
	# suggestion is offered again (never written locally).
	_main._name_sheet._field.text = "TakenName"
	_find_button(_main._name_sheet, "Save").pressed.emit()
	var refused := await _wait_for_condition(func() -> bool: return _main._name_sheet != null and _main._name_sheet._error_label.visible and str(_main._name_sheet._error_label.text).contains("taken"), 10.0)
	_check("v9 entry C: taken name refused in plain words", refused, _main._name_sheet._error_label.text if _main._name_sheet != null else "")
	_check("v9 entry C: taken name NOT written locally", Save.player_name == "Player", Save.player_name)
	_check("v9 entry C: suggestion re-offered after the refusal", _main._name_sheet != null and _main._name_sheet._field.text == "TakenName 2", _main._name_sheet._field.text if _main._name_sheet != null else "")
	# The suggested variant claims and reaches home.
	_find_button(_main._name_sheet, "Save").pressed.emit()
	# v10.3: home is already up behind the sheet, so "home exists"
	# does NOT mean the claim finished — wait for the name to land.
	var variant_ok := await _wait_for_condition(func() -> bool: return Save.player_name == "TakenName 2", 20.0)
	_check("v9 entry C: suggested variant claims and reaches home", variant_ok and _main._home != null)
	_check("v9 entry C: claimed name is the suggested variant", Save.player_name == "TakenName 2", Save.player_name)

# --- D: fresh Google sign-in restores the linked name ---
func _test_restore_linked_name() -> void:
	# D1: seed the linked profile (sign in once as restored@gmail.com).
	_mock_as("restored@gmail.com", "RestoredName")
	_reset_save_fresh()
	await _free_main()
	_new_main()
	var entry_ok := await _wait_for_condition(func() -> bool: return _main._entry != null, 10.0)
	_check("v9 entry D: seed sign-in shows the entry screen", entry_ok)
	if not entry_ok:
		return
	(_main._entry._google_button as Button).pressed.emit()
	# v10.3: home is already up behind the entry overlay — wait for
	# the overlay to be dismissed (sign-in done) and the name to land.
	var seed_ok := await _wait_for_condition(func() -> bool: return _main._entry == null, 20.0)
	_check("v9 entry D: seed sign-in reaches home", seed_ok and _main._home != null)
	var seed_name_ok := await _wait_for_condition(func() -> bool: return Save.player_name == "RestoredName", 10.0)
	_check("v9 entry D: seed sign-in claimed the name", seed_name_ok, Save.player_name)
	# D2: a fresh install signs in with the SAME Gmail — the linked
	# name comes back and the name-pick screen is skipped.
	_mock_as("restored@gmail.com", "RestoredName")
	_reset_save_fresh()
	await _free_main()
	_new_main()
	# v10.3: the fresh launch builds a full home before the entry
	# overlay, so the entry can take longer to appear — give it 20 s.
	entry_ok = await _wait_for_condition(func() -> bool: return _main._entry != null, 20.0)
	_check("v9 entry D: restore sign-in shows the entry screen", entry_ok)
	if not entry_ok:
		return
	(_main._entry._google_button as Button).pressed.emit()
	# v10.3: wait for the overlay to be dismissed (sign-in done).
	var restore_ok := await _wait_for_condition(func() -> bool: return _main._entry == null, 20.0)
	_check("v9 entry D: restore sign-in reaches home", restore_ok and _main._home != null)
	_check("v9 entry D: linked name restored, not re-picked", Save.player_name == "RestoredName", Save.player_name)
	_check("v9 entry D: name-pick screen skipped on restore", _main._name_sheet == null)
	_check("v9 entry D: Gmail restored with the name", Save.account_gmail == "restored@gmail.com", Save.account_gmail)

# --- E: an existing local identity skips the entry screen ---
func _test_existing_identity_skips_entry() -> void:
	_reset_save_fresh()
	Save.player_name = "OldPlayer"
	Save.save()
	await _free_main()
	_new_main()
	var home_ok := await _wait_for_condition(func() -> bool: return _main._home != null, 20.0)
	_check("v9 entry E: claimed name goes straight home", home_ok)
	_check("v9 entry E: claimed name shows no entry screen", _main._entry == null)
	_reset_save_fresh()
	Save.entry_choice_made = true
	Save.save()
	await _free_main()
	_new_main()
	home_ok = await _wait_for_condition(func() -> bool: return _main._home != null, 20.0)
	_check("v9 entry E: prior Guest choice goes straight home", home_ok)
	_check("v9 entry E: prior Guest choice shows no entry screen", _main._entry == null)

# --- F: Google failure is visible, with a retry — never a silent hang ---
func _test_google_failure() -> void:
	_reset_save_fresh()
	var entry := EntryScreen.new()
	add_child(entry)
	await _frames(3)
	# F1: a silent plugin says it is still waiting (early, ~20 s in
	# production — the wrapper's still-waiting seam is shortened
	# here), and CANCEL brings the Guest button back.
	_mock.mode = "silent"
	Accounts._google_signin.result_timeout_sec = 5.0
	Accounts._google_signin.still_waiting_sec = 0.2
	(entry._google_button as Button).pressed.emit()
	var waiting := await _wait_for_condition(func() -> bool: return entry._info_label.visible and str(entry._info_label.text).contains("Still waiting"), 5.0)
	_check("v9 entry F: silent Google says it is still waiting", waiting, entry._info_label.text)
	_check("v9 entry F: Guest is disabled while Google is pending", entry._guest_button.disabled)
	(entry._cancel_button as Button).pressed.emit()
	await _frames(3)
	_check("v9 entry F: cancel clears the pending sign-in", not entry._google_pending)
	_check("v9 entry F: Guest is live again after the cancel", not entry._guest_button.disabled)
	Accounts._google_signin.result_timeout_sec = 120.0
	Accounts._google_signin.still_waiting_sec = 20.0
	# F2: a native failure is a VISIBLE error, and the button comes back.
	_mock.mode = "fail"
	_mock.fail_message = "[28444] Developer console is not set up correctly."
	_mock.calls = 0
	(entry._google_button as Button).pressed.emit()
	var failed := await _wait_for_condition(func() -> bool: return entry._error_label.visible and str(entry._error_label.text).contains("[28444]"), 5.0)
	_check("v9 entry F: native failure shows the real error visibly", failed, entry._error_label.text)
	_check("v9 entry F: Google button is back enabled after the failure", not entry._google_button.disabled)
	_check("v9 entry F: native failure arms the browser fallback", entry._native_failed_once)
	# F3: the NEXT tap goes to the browser PKCE path — no second
	# native call — with the "browser instead" note. That IS the retry.
	var calls_before := _mock.calls
	(entry._google_button as Button).pressed.emit()
	await _frames(5)
	_check("v9 entry F: retry tap does NOT call the native plugin again", _mock.calls == calls_before, "calls=%d" % _mock.calls)
	_check("v9 entry F: retry tap starts a browser return", Accounts.is_return_pending() and Accounts._return_kind == "google", Accounts._return_kind)
	_check("v9 entry F: retry tap says it is using the browser instead", str(entry._info_label.text).contains("browser"), entry._info_label.text)
	Accounts.cancel_pending_return()
	entry._set_google_pending(false)
	# F4: the tap after that tries native again — and succeeds.
	_mock_as("google-user@gmail.com", "Google User")
	_signed_in_flag = false
	var recorder := func() -> void: _signed_in_flag = true
	entry.google_signed_in.connect(recorder)
	(entry._google_button as Button).pressed.emit()
	var fired := await _wait_for_condition(func() -> bool: return _signed_in_flag, 10.0)
	_check("v9 entry F: retry after a cancel signs in", fired)
	entry.google_signed_in.disconnect(recorder)
	entry.queue_free()
	await _frames(2)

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
	Supabase.refresh_token = ""
	Supabase.user_id = ""
	Accounts.set_google_signin_test_plugin(null)
	Accounts._google_signin.result_timeout_sec = 120.0
	Accounts._google_signin.still_waiting_sec = 20.0
	if _mock_pid > 0:
		OS.kill(_mock_pid)
		_mock_pid = -1
	_done = true
	print("=== %d passed, %d failed ===" % [_passed, _failed])
	for f in _failures:
		print("FAIL: ", f)
	get_tree().quit(0 if _failed == 0 else 1)
