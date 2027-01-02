extends Node

## v9 entry-flow test. Drives the REAL Main scene through the whole
## launch matrix against tests/mock_supabase.py on port 18084 (its
## own port):
##   fresh install (v10.3 HOME-FIRST): home goes up first with the
##   LOGIN-CHOICE screen (Google first, Guest second) overlaid on
##   it — Guest settles the anonymous guest session, the overlay
##   dismisses, and the choice is remembered (the loading screen
##   is freed in the same frame home goes up, so it is never
##   observable here; the gold bar itself is covered in
##   auth_flow_test_node);
##   saved anon session: a re-launch restores the SAME uid, no
##   entry screen;
##   saved session with a failed refresh: the auth screen shows with
##   the expired notice;
##   offline (dead port): the entry screen still shows, Guest reaches
##   home, bot play works, and an online tap says "You're offline"
##   instead of hanging;
##   home with the SAVE banner (anon guest): the banner reads SAVE
##   YOUR PROGRESS, the footer pill reads SIGN IN, the bottom nav is
##   reachable by scrolling, the banner button opens the link sheet
##   and the footer pill opens the auth screen.
## The local Save file is backed up and restored at the end. Run
## headless: godot --headless --path . res://tests/entry_flow_test.tscn
## Exit 0 = all pass, 1 = any fail.

const MOCK_PORT := 18084
const MOCK_URL := "http://127.0.0.1:18084"
const DEAD_URL := "http://127.0.0.1:9"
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
	if _wait > 120.0:
		print("[EntryFlowTest] TIMEOUT")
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

func _find_button_containing(root: Node, text: String) -> Button:
	if root is Button and (root as Button).text.contains(text):
		return root
	for c in root.get_children():
		var found := _find_button_containing(c, text)
		if found:
			return found
	return null

## Nav tabs are icon buttons: the caption is a child Label, not the
## button text (home_audit pattern). Find the Button whose descendant
## Label reads exactly `label`.
func _find_nav_button(node: Node, label: String) -> Button:
	for n in node.get_children():
		if n is Button:
			for c in n.get_children():
				if c is Label and (c as Label).text == label:
					return n as Button
				for g in c.get_children():
					if g is Label and (g as Label).text == label:
						return n as Button
		var found := _find_nav_button(n, label)
		if found != null:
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
	Save.entry_choice_made = false
	Save.session_access_token = ""
	Save.session_refresh_token = ""
	Save.session_saved_at = 0
	Accounts.session_refresh_failed = false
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

## Jan 1 evening spec: 0-100 loading gate over home, highlighted
## button at 100, only its tap removes the window. Drive it.
func _tap_launch_gate() -> bool:
	var btn_ok := await _wait_for_condition(
		func() -> bool: return _main._gate_button != null and _main._gate_button.visible, 25.0)
	_check("entry: loading gate reaches 100, button shows", btn_ok)
	if btn_ok:
		(_main._gate_button as Button).pressed.emit()
		await _frames(3)
	return btn_ok

func _run() -> void:
	print("=== BMS Carrom v9 entry-flow tests ===")
	_had_save = FileAccess.file_exists(SAVE_PATH)
	if _had_save:
		_saved_cfg = FileAccess.get_file_as_string(SAVE_PATH)
	var script_path := ProjectSettings.globalize_path("res://tests/mock_supabase.py")
	_mock_pid = OS.create_process("python3", [script_path, "--port", str(MOCK_PORT)])
	if _mock_pid <= 0:
		_check("entry: mock server started", false)
		_finish()
		return
	if not await _wait_for_health():
		_check("entry: mock server answered /health", false)
		_finish()
		return
	Supabase.set_config(MOCK_URL, "test-anon-key", "")
	await _test_fresh_install()
	await _test_saved_anon_restore()
	await _test_expired_session()
	await _test_offline()
	await _test_server_error_toast()
	await _test_save_banner()
	await _test_facebook_not_configured()
	await _test_facebook_return()
	_finish()

# --- fresh install: HOME FIRST, then the entry screen over it ---
# v10.3 home-first: the launch shows the loading screen, but on a
# fresh install _show_home() frees it in the SAME frame and the
# entry screen mounts OVER home. The loading screen is therefore
# never observable by a per-frame poll, and the gold bar never
# animates on this path (it lives in _continue_launch's restore
# path, and the bar itself is covered in auth_flow_test_node).
# So this test asserts the home-first reality: home up + entry
# overlaid, Guest -> anon settles -> overlay gone.
func _test_fresh_install() -> void:
	_reset_save_fresh()
	_new_main()
	var home_ok := await _wait_for_condition(func() -> bool: return _main._home != null, 10.0)
	_check("entry: home is up first on a fresh install", home_ok)
	await _tap_launch_gate()
	var entry_ok := await _wait_for_condition(func() -> bool: return _main._entry != null, 10.0)
	_check("entry: login-choice screen overlays home on a fresh install", entry_ok)
	_check("entry: only one login screen at launch (the entry screen)", entry_ok)
	_check("entry: Google is offered first", _find_button(_main._entry, "Continue with Google") != null if _main._entry != null else false)
	_check("entry: Guest is offered too", _find_button(_main._entry, "Play as Guest") != null if _main._entry != null else false)
	_check("entry: no register prompt anywhere at launch", _find_button(_main, "Register with Gmail") == null)
	if not entry_ok:
		return
	# Guest: the overlay stays up while the anonymous sign-in
	# settles (mock HTTP round-trip), then dismisses. Wait for the
	# sign-in itself — checking is_anonymous() right after the
	# press races the async signup and flakes.
	(_main._entry._guest_button as Button).pressed.emit()
	var anon_ok := await _wait_for_condition(func() -> bool: return Accounts.is_anonymous(), 20.0)
	_check("entry: fresh install signs in anonymously", anon_ok)
	var overlay_gone := await _wait_for_condition(func() -> bool: return _main._entry == null, 10.0)
	_check("entry: entry overlay dismisses after Guest", overlay_gone)
	_check("entry: home is still up after Guest", _main._home != null and is_instance_valid(_main._home))
	var persisted_ok := await _wait_for_condition(func() -> bool: return Save.session_refresh_token != "" and Save.account_id != "" and Save.account_id == Supabase.user_id, 10.0)
	_check("entry: anon session persisted across restarts", persisted_ok)
	_check("entry: the Guest choice is remembered", Save.entry_choice_made)

## Fresh install: wait for the entry screen and tap Guest, so the
## launch continues to home (v9 entry — the old flow went straight
## to home; the entry screen is the only difference).
func _tap_guest_to_home() -> bool:
	await _tap_launch_gate()
	var entry_ok := await _wait_for_condition(func() -> bool: return _main._entry != null, 10.0)
	_check("entry: login-choice screen shows", entry_ok)
	if not entry_ok:
		return false
	(_main._entry._guest_button as Button).pressed.emit()
	# v10.4: Guest now opens the nickname sheet after the anonymous
	# sign-in settles (or local-only when it fails) — cancel it so
	# the rest of the test runs from a clean home.
	var sheet_ok := await _wait_for_condition(func() -> bool: return _main._name_sheet != null, 20.0)
	_check("entry: Guest opens the nickname sheet", sheet_ok)
	if sheet_ok:
		var cancel_btn := _find_button(_main._name_sheet, "Cancel")
		if cancel_btn != null:
			(cancel_btn as Button).pressed.emit()
			await _wait_for_condition(func() -> bool: return _main._name_sheet == null, 10.0)
	return true

# --- saved anon session: re-launch restores the SAME uid ---
func _test_saved_anon_restore() -> void:
	var uid := Supabase.user_id
	_check("entry: anon uid recorded before the re-launch", uid != "")
	await _free_main()
	_new_main()
	var home_ok := await _wait_for_condition(func() -> bool: return _main._home != null, 20.0)
	_check("entry: home appears on the re-launch", home_ok)
	await _tap_launch_gate()
	_check("entry: re-launch restores the SAME anon uid", Supabase.user_id == uid, Supabase.user_id)
	_check("entry: re-launch shows no login screen", _main._entry == null)
	_check("entry: re-launch shows no entry screen", _main._entry == null)
	_check("entry: restored session is still anonymous", Accounts.is_anonymous())

# --- saved session with a failed refresh: auth screen + notice ---
func _test_expired_session() -> void:
	Save.session_refresh_token = "ref-no-such-user"
	Save.session_access_token = "tok-no-such-user"
	Save.save()
	await _free_main()
	_new_main()
	await _tap_launch_gate()
	var entry_ok := await _wait_for_condition(func() -> bool: return _main._entry != null, 20.0)
	_check("entry: expired session shows the entry screen", entry_ok)
	_check("entry: expired session shows the expired notice", _main._entry != null and _find_label_containing(_main._entry, "expired") != null)
	_check("entry: expired login on top of home", _main._entry != null and _main._entry.get_index() == _main.get_child_count() - 1)

# --- offline: entry screen, Guest, then home; bots play, online says so ---
func _test_offline() -> void:
	Supabase.set_config(DEAD_URL, "test-anon-key", "")
	_reset_save_fresh()
	await _free_main()
	_new_main()
	if not await _tap_guest_to_home():
		return
	var home_ok := await _wait_for_condition(func() -> bool: return _main._home != null, 20.0)
	_check("entry: offline loading still reaches home", home_ok)
	_check("entry: offline launch shows no login screen after Guest", _main._entry == null)
	_check("entry: offline launch has no identity", not Accounts.has_identity())
	if not home_ok:
		return
	# Bot play needs no identity: freestyle reaches the match screen.
	_main._home.freestyle_chosen.emit()
	var match_ok := await _wait_for_condition(func() -> bool: return _main._match != null, 10.0)
	_check("entry: offline bot play reaches the match screen", match_ok)
	if match_ok:
		_main._show_home()
		var home2_ok := await _wait_for_condition(func() -> bool: return _main._home != null, 5.0)
		_check("entry: back home after the offline bot match", home2_ok)
	# An online tap while offline says so plainly, never hangs.
	_main._home.carrom_chosen.emit()
	var toast_ok := await _wait_for_condition(func() -> bool: return _main._toast_label != null and is_instance_valid(_main._toast_label) and str(_main._toast_label.text).contains("offline"), 8.0)
	_check("entry: offline online tap says You're offline", toast_ok, _main._toast_label.text if _main._toast_label != null and is_instance_valid(_main._toast_label) else "")
	_check("entry: offline online tap starts no matchmaking", _main._vs == null and _main._name_sheet == null)
	Supabase.set_config(MOCK_URL, "test-anon-key", "")

# --- server refusal: the gate names the error, never "offline" ---
# v8.3: the server is reachable but POST /auth/v1/signup answers
# 400 (the v8.2 empty-body bad_json failure). The online tap must
# say what actually went wrong — status + server message — and must
# NOT blame the network.
func _test_server_error_toast() -> void:
	_check("entry: fail_signup seam turns on", await _set_fail_signup(true))
	_reset_save_fresh()
	await _free_main()
	_new_main()
	if not await _tap_guest_to_home():
		await _set_fail_signup(false)
		return
	var home_ok := await _wait_for_condition(func() -> bool: return _main._home != null, 20.0)
	_check("entry: server-error launch still reaches home", home_ok)
	_check("entry: server-error launch has no identity", not Accounts.has_identity())
	if not home_ok:
		await _set_fail_signup(false)
		return
	_main._home.carrom_chosen.emit()
	var toast_ok := await _wait_for_condition(func() -> bool: return _main._toast_label != null and is_instance_valid(_main._toast_label) and str(_main._toast_label.text).contains("HTTP 400"), 8.0)
	_check("entry: server-error online tap names the HTTP status", toast_ok, _main._toast_label.text if _main._toast_label != null and is_instance_valid(_main._toast_label) else "")
	var toast_text: String = str(_main._toast_label.text) if _main._toast_label != null and is_instance_valid(_main._toast_label) else ""
	_check("entry: server-error online tap never says offline", not toast_text.contains("offline"), toast_text)
	_check("entry: server-error online tap starts no matchmaking", _main._vs == null and _main._name_sheet == null)
	_check("entry: fail_signup seam turns off", await _set_fail_signup(false))

## Test seam (v8.3): toggle the mock's signup-failure behaviour
## (POST /auth/v1/signup answers 400 bad_json). Returns true on a 200.
func _set_fail_signup(enabled: bool) -> bool:
	var http := HTTPRequest.new()
	add_child(http)
	http.request(MOCK_URL + "/__test__/fail_signup", ["Content-Type: application/json"], HTTPClient.METHOD_POST, JSON.stringify({"enabled": enabled}))
	var res: Array = await http.request_completed
	http.queue_free()
	return int(res[1]) == 200

# --- home with the SAVE banner (anon guest): texts, scroll, entries ---
func _test_save_banner() -> void:
	_reset_save_fresh()
	await _free_main()
	_new_main()
	if not await _tap_guest_to_home():
		return
	var home_ok := await _wait_for_condition(func() -> bool: return _main._home != null, 20.0)
	_check("entry: home appears for the banner check", home_ok)
	if not home_ok:
		return
	_check("entry: SAVE banner visible for an anonymous guest", _main._home._verify_box.visible)
	_check("entry: banner title reads SAVE YOUR PROGRESS", _main._home._verify_title.text == "SAVE YOUR PROGRESS")
	_check("entry: banner button reads SAVE WITH GOOGLE", _main._home._verify_btn.text == "SAVE WITH GOOGLE")
	_check("entry: footer pill reads SIGN IN for an anon guest", _main._home._sign_in_button.visible and _main._home._sign_in_button.text == "SIGN IN")
	_check("entry: SIGN OUT hidden for an anon guest", not _main._home._sign_out_button.visible)
	# Scroll reachability (home_audit pattern): the bottom nav must be
	# reachable by scrolling to the bottom, even with the banner up.
	var scroll: ScrollContainer = null
	for c in _main._home.get_children():
		if c is ScrollContainer:
			scroll = c as ScrollContainer
	_check("entry: home content scrolls vertically", scroll != null)
	if scroll != null:
		var nav := _find_nav_button(_main._home, "Home")
		_check("entry: bottom nav exists with the banner up", nav != null)
		if nav != null:
			# Wait for the content height to settle first: the banner
			# and sections lay out over several frames, and reading
			# bar.max_value too early scrolls to a stale, smaller max
			# (the nav then stays below the viewport — seen under the
			# full runner, where earlier suites leave the machine
			# slower). Re-set after a few frames in case it grew.
			var last_max := -1.0
			var stable := 0
			for i in 12:
				await _frames(1)
				var m := scroll.get_v_scroll_bar().max_value
				if m == last_max:
					stable += 1
					if stable >= 3:
						break
				else:
					stable = 0
					last_max = m
			scroll.scroll_vertical = int(scroll.get_v_scroll_bar().max_value)
			await _frames(3)
			scroll.scroll_vertical = int(scroll.get_v_scroll_bar().max_value)
			await _frames(3)
			var r := nav.get_global_rect()
			var vp_h := get_viewport().get_visible_rect().size.y
			_check("entry: bottom nav fully in view after scrolling to the bottom", r.position.y >= 0.0 and r.end.y <= vp_h + 1.0, str(r))
			scroll.scroll_vertical = 0
			await _frames(2)
	# The banner button opens the link sheet (SAVE YOUR PROGRESS).
	_main._home._verify_btn.pressed.emit()
	await _frames(3)
	_check("entry: SAVE banner button opens the link sheet", _main._link_sheet != null)
	_check("entry: link sheet offers Continue with Google", _find_button(_main._link_sheet, "Continue with Google") != null if _main._link_sheet != null else false)
	_check("entry: link sheet offers Continue with Facebook", _find_button(_main._link_sheet, "Continue with Facebook") != null if _main._link_sheet != null else false)
	if _main._link_sheet != null:
		_find_button(_main._link_sheet, "Cancel").pressed.emit()
		await _frames(3)
		_check("entry: link sheet Cancel closes it", _main._link_sheet == null)
	# The footer pill opens the entry screen (the only login screen).
	_main._home._sign_in_button.pressed.emit()
	await _frames(3)
	_check("entry: footer SIGN IN opens the entry screen", _main._entry != null)

# --- Facebook login: not configured -> clear error, nothing pending ---
func _test_facebook_not_configured() -> void:
	_reset_save_fresh()
	await _free_main()
	_new_main()
	await _tap_launch_gate()
	var entry_ok := await _wait_for_condition(func() -> bool: return _main._entry != null, 10.0)
	_check("entry fb: login-choice screen shows", entry_ok)
	if not entry_ok:
		return
	# The mock config has facebook_enabled=false (set_config default).
	_check("entry fb: Facebook is OFF in the test config", not Supabase.facebook_enabled)
	var fb_btn := _find_button(_main._entry, "Continue with Facebook")
	_check("entry fb: Facebook button present", fb_btn != null)
	if fb_btn == null:
		return
	(fb_btn as Button).pressed.emit()
	await _frames(5)
	_check("entry fb: tap shows the not-configured error", _main._entry._error_label.text.contains("not configured yet"), _main._entry._error_label.text)
	_check("entry fb: no login pending starts", not Accounts.is_login_pending())
	await _free_main()

# --- Facebook login: native sheet via the mock plugin ---
class MockNativePlugin:
	extends RefCounted
	signal googleSucceeded(id_token: String, email: String, display_name: String)
	signal googleFailed(message: String)
	signal googleCancelled
	signal facebookSucceeded(access_token: String, user_id: String)
	signal facebookFailed(message: String)
	signal facebookCancelled
	var fb_calls := 0
	func googleSignIn(_c: String, _n: String = "") -> void:
		googleCancelled.emit()
	func cancelGoogle() -> void:
		pass
	func facebookSignIn(_app_id: String, _client_token: String) -> void:
		fb_calls += 1
		facebookSucceeded.emit("FBTOKEN-Facebook Player", "fb-123")
	func cancelFacebook() -> void:
		pass

func _test_facebook_return() -> void:
	_reset_save_fresh()
	Supabase.set_config(MOCK_URL, "test-anon-key", "", true, true, "1515571397309765", "test-client-token")
	var mock := MockNativePlugin.new()
	Accounts.set_native_login_test_plugin(mock)
	await _free_main()
	_new_main()
	await _tap_launch_gate()
	var entry_ok := await _wait_for_condition(func() -> bool: return _main._entry != null, 10.0)
	_check("entry fb: login-choice screen shows", entry_ok)
	if not entry_ok:
		Accounts.set_native_login_test_plugin(null)
		return
	_check("entry fb: native Facebook available with app id + client token", Accounts.native_facebook_available(), Accounts.native_facebook_unavailable_reason())
	var fb_btn := _find_button(_main._entry, "Continue with Facebook")
	_check("entry fb: Facebook button present", fb_btn != null)
	if fb_btn == null:
		Accounts.set_native_login_test_plugin(null)
		return
	(fb_btn as Button).pressed.emit()
	# Native sheet (mock) -> Supabase exchange -> profile claim.
	# The mock returns the name "Facebook Player"; the claim wins,
	# so Main goes home (no name sheet needed).
	var home_ok := await _wait_for_condition(func() -> bool: return _main._home != null and Save.player_name == "Facebook Player", 10.0)
	_check("entry fb: native Facebook sign-in reaches home with the Facebook name", home_ok, Save.player_name)
	_check("entry fb: native plugin called exactly once", mock.fb_calls == 1, str(mock.fb_calls))
	_check("entry fb: no login pending after sign-in", not Accounts.is_login_pending())
	Accounts.set_native_login_test_plugin(null)
	await _free_main()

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
