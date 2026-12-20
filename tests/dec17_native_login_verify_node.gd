extends Node

## Dec 17, 2026 fresh native login verify.
## Proves, against tests/mock_supabase.py + a mock BmsNativeLogin
## plugin (same methods/signals as the Java plugin):
##   - no browser-redirect login path remains in shipped sources
##     (no shell_open, no authorize URL, no auth-callback host,
##     old GodotGoogleSignIn addon + google_signin.gd deleted);
##   - an OLD save carrying pending_return_*/google_pkce_* keys
##     loads with the profile intact and drops the dead keys;
##   - Guest (anonymous) still works;
##   - native Google LINK keeps the same Auth UID + coins;
##   - native Google sign-in restores, cancel + failure are
##     visible and leave the account alone;
##   - Facebook refuses honestly while the client token is empty;
##   - native Facebook sign-in + LINK work once configured
##     (same UID + coins on link);
##   - the supplied login design renders (screenshot to outdir).
## The real chooser/Facebook sheet can only be proven on the
## user's phone after the next APK — this is desktop proof only.
## Run: xvfb-run godot --resolution 720x1640 --path . \
##   res://tests/dec17_native_login_verify.tscn -- <outdir>

const MOCK_PORT := 18099
const MOCK_URL := "http://127.0.0.1:18099"
const SAVE_PATH := "user://bms_carrom_save.cfg"
const WEB_CLIENT_ID := "956452625463-j1sjlbkr7me6gpevv6c9bmonjbuuj01b.apps.googleusercontent.com"

var _passed := 0
var _failed := 0
var _failures: Array = []
var _done := false
var _wait := 0.0
var _mock_pid := -1
var _saved_cfg := ""
var _had_save := false
var _outdir := "/tmp"
var _finish_ok := false
var _finish_msg := ""
var _finish_count := 0

class MockNativePlugin:
	extends RefCounted
	signal googleSucceeded(id_token: String, email: String, display_name: String)
	signal googleFailed(message: String)
	signal googleCancelled
	signal facebookSucceeded(access_token: String, user_id: String)
	signal facebookFailed(message: String)
	signal facebookCancelled
	var google_mode := "success" # success | cancel | fail
	var fb_mode := "success"
	var token := "IDTOKEN-dec17@gmail.com"
	var email := "dec17@gmail.com"
	var display_name := "Dec17 Player"
	var fb_token := "FBTOKEN-Dec17 Facebook"
	var last_client_id := ""
	var last_hashed_nonce := ""
	var last_app_id := ""
	var last_client_token := ""
	var google_calls := 0
	var fb_calls := 0
	func googleSignIn(server_client_id: String, hashed_nonce: String = "") -> void:
		google_calls += 1
		last_client_id = server_client_id
		last_hashed_nonce = hashed_nonce
		match google_mode:
			"success":
				googleSucceeded.emit(token, email, display_name)
			"cancel":
				googleCancelled.emit()
			"fail":
				googleFailed.emit("No Google account on this device.")
	func cancelGoogle() -> void:
		pass
	func facebookSignIn(app_id: String, client_token: String) -> void:
		fb_calls += 1
		last_app_id = app_id
		last_client_token = client_token
		match fb_mode:
			"success":
				facebookSucceeded.emit(fb_token, "fb-dec17")
			"cancel":
				facebookCancelled.emit()
			"fail":
				facebookFailed.emit("Facebook app is not installed on this phone. Use Google or play as a guest.")
	func cancelFacebook() -> void:
		pass

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_outdir = args[0]
	_run()

func _process(delta: float) -> void:
	if _done:
		return
	_wait += delta
	if _wait > 120.0:
		_fail("dec17 verify timed out")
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

func _wait_for_condition(cond: Callable, timeout: float) -> bool:
	var t := 0.0
	while t < timeout:
		if bool(cond.call()):
			return true
		await get_tree().create_timer(0.05).timeout
		t += 0.05
	return bool(cond.call())

func _record(ok: bool, msg: String) -> void:
	_finish_ok = ok
	_finish_msg = msg
	_finish_count += 1

func _run() -> void:
	print("=== BMS Carrom Dec 17 native login verify ===")
	_had_save = FileAccess.file_exists(SAVE_PATH)
	if _had_save:
		_saved_cfg = FileAccess.get_file_as_string(SAVE_PATH)

	_test_no_browser_path()
	_test_old_save_compat()

	# Start the mock Supabase.
	var script_path := ProjectSettings.globalize_path("res://tests/mock_supabase.py")
	_mock_pid = OS.create_process("python3", [script_path, "--port", str(MOCK_PORT)])
	if _mock_pid <= 0:
		_fail("could not start the mock Supabase server")
		_finish()
		return
	var health := await _wait_for_health()
	_check("mock Supabase answers /health", health)
	if not health:
		_finish()
		return

	# Fresh local state.
	_reset_local()
	Supabase.set_config(MOCK_URL, "test-anon-key", WEB_CLIENT_ID, true, true, "1515571397309765", "")
	Supabase.access_token = ""
	Supabase.refresh_token = ""
	Supabase.user_id = ""
	var mock := MockNativePlugin.new()
	Accounts.set_native_login_test_plugin(mock)

	# --- Guest kept: anonymous session + name claim ---
	var anon := await Accounts.ensure_anonymous_session()
	_check("guest: anonymous session created", bool(anon.get("ok", false)) and Accounts.is_anonymous())
	var guest_uid := Supabase.user_id
	Save.coins = 4321
	Save.xp = 700
	Save.save()
	var claim := await Accounts.claim_display_name("Dec17 Guest")
	_check("guest: name claimed", bool(claim.get("ok", false)) and Save.player_name == "Dec17 Guest")

	# --- Native Google LINK: same UID, coins kept ---
	_check("google: native available with Web client id", Accounts.native_google_available(), Accounts.native_google_unavailable_reason())
	_finish_count = 0
	Accounts.google_link_finished.connect(_record)
	_check("google link: begins", Accounts.begin_google_link())
	var link_done := await _wait_for_condition(func() -> bool: return _finish_count > 0, 5.0)
	Accounts.google_link_finished.disconnect(_record)
	_check("google link: finished ok", link_done and _finish_ok, _finish_msg)
	_check("google link: SAME Auth UID (no new account)", Supabase.user_id == guest_uid)
	_check("google link: Gmail set + verified", Save.account_gmail == "dec17@gmail.com" and Accounts.is_verified())
	_check("google link: coins/XP kept (no wipe)", Save.coins == 4321 and Save.xp == 700)
	_check("google link: plugin got the exact Web client id", mock.last_client_id == WEB_CLIENT_ID)
	_check("google link: plugin got a SHA-256 hashed nonce (64 hex)",
		mock.last_hashed_nonce.length() == 64 and mock.last_hashed_nonce.is_valid_hex_number(false), mock.last_hashed_nonce)
	_check("google link: nothing pending after", not Accounts.is_login_pending())

	# --- Native Google sign-in restores the same account ---
	Accounts.sign_out()
	Save.player_name = "Player"
	Save.save()
	_finish_count = 0
	Accounts.google_finished.connect(_record)
	_check("google sign-in: begins", Accounts.begin_google_sign_in())
	var signin_done := await _wait_for_condition(func() -> bool: return _finish_count > 0, 5.0)
	Accounts.google_finished.disconnect(_record)
	_check("google sign-in: finished ok", signin_done and _finish_ok, _finish_msg)
	_check("google sign-in: same account restored (coins back)", Save.account_gmail == "dec17@gmail.com" and Save.coins == 4321, str(Save.coins))

	# --- Cancel + failure: visible, account untouched ---
	mock.google_mode = "cancel"
	_finish_count = 0
	Accounts.google_finished.connect(_record)
	Accounts.begin_google_sign_in()
	var cancel_done := await _wait_for_condition(func() -> bool: return _finish_count > 0, 5.0)
	_check("google cancel: finishes as failure", cancel_done and not _finish_ok, _finish_msg)
	mock.google_mode = "fail"
	_finish_count = 0
	Accounts.begin_google_sign_in()
	var fail_done := await _wait_for_condition(func() -> bool: return _finish_count > 0, 5.0)
	Accounts.google_finished.disconnect(_record)
	_check("google failure: finishes with the real message", fail_done and not _finish_ok and _finish_msg.contains("No Google account"), _finish_msg)
	_check("google cancel/failure: account untouched", Save.account_gmail == "dec17@gmail.com" and Save.coins == 4321)
	mock.google_mode = "success"

	# --- Facebook refuses honestly while client token is empty ---
	_check("facebook: unavailable without client token", not Accounts.native_facebook_available())
	_check("facebook: reason names the client token", Accounts.native_facebook_unavailable_reason().contains("client token"), Accounts.native_facebook_unavailable_reason())
	_finish_count = 0
	Accounts.facebook_finished.connect(_record)
	_check("facebook: tap refuses (no browser)", not Accounts.begin_facebook_sign_in())
	Accounts.facebook_finished.disconnect(_record)
	_check("facebook: refusal is visible + not-configured", _finish_count == 1 and not _finish_ok and _finish_msg.contains("not configured"), _finish_msg)
	_check("facebook: refusal leaves nothing pending", not Accounts.is_login_pending() and mock.fb_calls == 0)

	# --- Native Facebook sign-in once configured ---
	Supabase.set_config(MOCK_URL, "test-anon-key", WEB_CLIENT_ID, true, true, "1515571397309765", "test-client-token")
	_check("facebook: native available once configured", Accounts.native_facebook_available(), Accounts.native_facebook_unavailable_reason())
	Accounts.sign_out()
	Save.player_name = "Player"
	Save.save()
	_finish_count = 0
	Accounts.facebook_finished.connect(_record)
	_check("facebook sign-in: begins", Accounts.begin_facebook_sign_in())
	var fb_done := await _wait_for_condition(func() -> bool: return _finish_count > 0, 5.0)
	Accounts.facebook_finished.disconnect(_record)
	_check("facebook sign-in: finished ok", fb_done and _finish_ok, _finish_msg)
	_check("facebook sign-in: Facebook name claimed + verified", Save.player_name == "Dec17 Facebook" and Accounts.is_verified(), Save.player_name)
	_check("facebook sign-in: plugin got app id + client token", mock.last_app_id == "1515571397309765" and mock.last_client_token == "test-client-token")

	# --- Native Facebook LINK: same UID, coins kept ---
	Accounts.sign_out()
	Save.player_name = "Player"
	Save.save()
	var anon2 := await Accounts.ensure_anonymous_session()
	_check("facebook link: guest session created", bool(anon2.get("ok", false)) and Accounts.is_anonymous())
	var guest2_uid := Supabase.user_id
	Save.coins = 2222
	Save.save()
	var claim2 := await Accounts.claim_display_name("Dec17 FbGuest")
	_check("facebook link: guest name claimed", bool(claim2.get("ok", false)))
	mock.fb_token = "FBTOKEN-Dec17 Linker"
	_finish_count = 0
	Accounts.facebook_link_finished.connect(_record)
	_check("facebook link: begins", Accounts.begin_facebook_link())
	var fblink_done := await _wait_for_condition(func() -> bool: return _finish_count > 0, 5.0)
	Accounts.facebook_link_finished.disconnect(_record)
	_check("facebook link: finished ok", fblink_done and _finish_ok, _finish_msg)
	_check("facebook link: SAME Auth UID", Supabase.user_id == guest2_uid)
	_check("facebook link: coins kept", Save.coins == 2222, str(Save.coins))

	# --- Supplied login design renders + screenshot ---
	await _test_login_screenshot()
	_finish()

func _test_no_browser_path() -> void:
	var accounts := FileAccess.get_file_as_string("res://scripts/accounts.gd")
	var supabase := FileAccess.get_file_as_string("res://scripts/supabase.gd")
	var entry := FileAccess.get_file_as_string("res://scripts/entry_screen.gd")
	var main := FileAccess.get_file_as_string("res://scripts/main.gd")
	_check("no-browser: accounts.gd has no shell_open", not accounts.contains("OS.shell_open"))
	_check("no-browser: accounts.gd has no loopback listener", not accounts.contains("TCPServer"))
	_check("no-browser: supabase.gd has no authorize URL builder",
		not supabase.contains("func google_authorize_url") and not supabase.contains("func facebook_authorize_url")
		and not supabase.contains("func link_identity_authorize_url"))
	_check("no-browser: supabase.gd has no callback parser", not supabase.contains("func parse_callback"))
	_check("no-browser: entry/main have no browser fallback",
		not entry.contains("browser fallback") and not main.contains("browser instead"))
	var manifest := FileAccess.get_file_as_string("res://android/build/AndroidManifest.xml")
	_check("no-browser: manifest has no auth-callback host", not manifest.contains('android:host="auth-callback"'))
	var godot_app := FileAccess.get_file_as_string("res://android/build/src/com/godot/game/GodotApp.java")
	_check("no-browser: GodotApp has no deep-link handler", not godot_app.contains("onNewIntent") and not godot_app.contains("handleDeepLink"))
	_check("no-browser: old GodotGoogleSignIn addon deleted", not FileAccess.file_exists("res://addons/GodotGoogleSignIn/plugin.cfg"))
	_check("no-browser: old google_signin.gd deleted", not FileAccess.file_exists("res://scripts/google_signin.gd"))
	_check("native: BmsNativeLogin addon present", FileAccess.file_exists("res://addons/BmsNativeLogin/plugin.cfg"))
	var java := FileAccess.get_file_as_string("res://addons/BmsNativeLogin/android/src/main/java/org/musehiro/carrom/nativelogin/BmsNativeLogin.java")
	_check("native: Java bottom sheet GetGoogleIdOption", java.contains("GetGoogleIdOption.Builder"))
	_check("native: bottom sheet all accounts (filter=false)", java.contains("setFilterByAuthorizedAccounts(false)"))
	_check("native: bottom sheet no auto-select", java.contains("setAutoSelectEnabled(false)"))
	_check("native: bottom sheet serverClientId = Web id", java.contains("setServerClientId(serverClientId)"))
	_check("native: explicit chooser fallback kept", java.contains("GetSignInWithGoogleOption"))
	_check("native: no shell_open anywhere in plugin", not java.contains("shell_open"))
	_check("native: singleton name exact BmsNativeLogin", java.contains('return "BmsNativeLogin"'))
	_check("native: signals success/fail/cancel exact", java.contains('"googleSucceeded"') and java.contains('"googleFailed"') and java.contains('"googleCancelled"'))
	_check("native: Java Facebook is NATIVE_ONLY", java.contains("LoginBehavior.NATIVE_ONLY") and not java.contains("NATIVE_WITH_FALLBACK"))

func _test_old_save_compat() -> void:
	# An old save from the browser-login build: dead pending keys
	# alongside a real profile. Loading must keep the profile and
	# the next save must drop the dead keys.
	var cfg := ConfigFile.new()
	cfg.set_value("account", "id", "old-uid-123")
	cfg.set_value("account", "gmail", "old.player@gmail.com")
	cfg.set_value("account", "verified", true)
	cfg.set_value("account", "google_pkce_verifier", "dead-verifier")
	cfg.set_value("account", "google_pkce_deadline", 123456)
	cfg.set_value("account", "pending_return_verifier", "dead-verifier-2")
	cfg.set_value("account", "pending_return_deadline", 123456)
	cfg.set_value("account", "pending_return_kind", "google")
	cfg.set_value("settings", "player_name", "Old Player")
	cfg.set_value("player", "coins", 9876)
	cfg.save(SAVE_PATH)
	Save.load_save()
	_check("save-compat: old save profile intact", Save.player_name == "Old Player" and Save.coins == 9876 and Save.account_gmail == "old.player@gmail.com",
		"%s %d %s" % [Save.player_name, Save.coins, Save.account_gmail])
	Save.save()
	var text := FileAccess.get_file_as_string(SAVE_PATH)
	_check("save-compat: dead pending keys dropped on save",
		not text.contains("pending_return") and not text.contains("google_pkce"))
	_check("save-compat: profile still intact after save", Save.coins == 9876 and Save.player_name == "Old Player")

func _reset_local() -> void:
	Save.coins = 1000
	Save.xp = 0
	Save.matches_played = 0
	Save.matches_won = 0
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

func _test_login_screenshot() -> void:
	var entry = load("res://scripts/entry_screen.gd").new()
	add_child(entry)
	await get_tree().create_timer(0.6).timeout
	var texts: Array = []
	_collect_button_texts(entry, texts)
	_check("login design: Google button present", texts.has("Continue with Google"), str(texts))
	_check("login design: Facebook button present", texts.has("Continue with Facebook"), str(texts))
	var has_guest := false
	for t in texts:
		if String(t).to_lower().contains("guest"):
			has_guest = true
	_check("login design: Guest button present", has_guest, str(texts))
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var path := _outdir.path_join("login_entry_720x1640.png")
	var err := img.save_png(path)
	_check("login design: screenshot saved", err == OK, path)
	print("SCREENSHOT: ", path, " size=", img.get_size())
	entry.queue_free()

func _collect_button_texts(node: Node, out: Array) -> void:
	for n in node.get_children():
		if n is Button:
			out.append((n as Button).text)
		_collect_button_texts(n, out)

func _wait_for_health() -> bool:
	for i in range(60):
		var http := HTTPRequest.new()
		add_child(http)
		var err := http.request(MOCK_URL + "/health")
		if err == OK:
			var res: Array = await http.request_completed
			http.queue_free()
			if int(res[1]) == 200:
				return true
		else:
			http.queue_free()
		await get_tree().create_timer(0.2).timeout
	return false

func _finish() -> void:
	if _done:
		return
	_done = true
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
	Supabase.refresh_token = ""
	Supabase.user_id = ""
	if _mock_pid > 0:
		OS.kill(_mock_pid)
		_mock_pid = -1
	print("=== %d passed, %d failed ===" % [_passed, _failed])
	for f in _failures:
		print("FAIL: ", f)
	get_tree().quit(0 if _failed == 0 else 1)
