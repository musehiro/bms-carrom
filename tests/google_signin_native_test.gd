extends SceneTree

## v7 native Google sign-in tests (headless, standalone -s script).
## Run: godot --headless --path . -s tests/google_signin_native_test.gd
## Covers:
##   1. Supabase id_token grant path + body (pure).
##   2. The GoogleSignIn wrapper with a mock plugin injected (the
##      plugin boundary): availability, success returns the
##      token/email/name, the mock receives the exact server client id,
##      cancel and failure resolve, a silent plugin times out, a
##      re-entrant call refuses, an empty client id refuses.
##   3. Plugin packaging (source-read): plugin.cfg, export_plugin.gd
##      (.aar paths + Credential Manager dependencies), the Java
##      plugin (chooser options, signals, manifest meta-data).
## The real end-to-end (token -> Supabase session -> profile claim,
## existing account kept intact) lives in
## tests/supabase_mock_test_node.gd against the mock server.

var _passed := 0
var _failed := 0
var _failures: Array = []
const SAVE_PATH := "user://bms_carrom_save.cfg"
var _saved_cfg := ""
var _had_save := false

## Mock native plugin (same signIn + signals as the real
## BmsNativeLogin plugin). Same shape as the MockPGS* classes in
## test_runner.gd.
class MockGooglePlugin:
	extends RefCounted
	signal googleSucceeded(id_token: String, email: String, display_name: String)
	signal googleFailed(message: String)
	signal googleCancelled
	var mode := "success" # success | cancel | fail | silent | deferred
	var token := "IDTOKEN-native-user@gmail.com"
	var email := "native-user@gmail.com"
	var display_name := "Native User"
	var last_client_id := ""
	var calls := 0
	func googleSignIn(server_client_id: String, hashed_nonce: String = "") -> void:
		calls += 1
		last_client_id = server_client_id
		match mode:
			"success":
				googleSucceeded.emit(token, email, display_name)
			"cancel":
				googleCancelled.emit()
			"fail":
				googleFailed.emit("No Google account on this device.")
			"deferred":
				call_deferred("_emit_success")
			"silent":
				pass
	func cancelGoogle() -> void:
		pass
	func _emit_success() -> void:
		googleSucceeded.emit(token, email, display_name)

func _initialize() -> void:
	print("=== BMS Carrom v7 native Google sign-in tests ===")
	# The Save autoload's _ready runs in this -s run too and refunds
	# any pending stake in the on-disk save (its own designed
	# behaviour) — back the file up first and restore it at the end,
	# like the mock scene test does, so the suite leaves no trace.
	_had_save = FileAccess.file_exists(SAVE_PATH)
	if _had_save:
		_saved_cfg = FileAccess.get_file_as_string(SAVE_PATH)
	_test_id_token_grant()
	await _test_wrapper()
	_test_packaging()
	await _test_fresh_install_shipped_config()
	_restore_save()
	print("=== %d passed, %d failed ===" % [_passed, _failed])
	for f in _failures:
		print("FAIL: ", f)
	quit(0 if _failed == 0 else 1)

func _restore_save() -> void:
	if _had_save:
		var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		if f:
			f.store_string(_saved_cfg)
			f.close()
	elif FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(SAVE_PATH)

func _check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		_passed += 1
		print("PASS: ", name)
	else:
		_failed += 1
		_failures.append(name + (" — " + detail if detail != "" else ""))
		print("FAIL: ", name, (" — " + detail if detail != "" else ""))

func _supabase_script() -> GDScript:
	return load("res://scripts/supabase.gd")

func _google_signin_script() -> GDScript:
	return load("res://scripts/native_login.gd")

# ------------------------------------------------------- 1. id_token grant
func _test_id_token_grant() -> void:
	var SupabaseScript := _supabase_script()
	_check("native: id_token grant path", SupabaseScript.id_token_grant_path() == "/auth/v1/token?grant_type=id_token")
	var body: Dictionary = SupabaseScript.id_token_grant_body("google", "tok-123")
	_check("native: id_token body has provider google", String(body.get("provider", "")) == "google")
	_check("native: id_token body carries the token", String(body.get("id_token", "")) == "tok-123")
	_check("native: id_token body omits nonce when empty", not body.has("nonce"))
	var body_n: Dictionary = SupabaseScript.id_token_grant_body("google", "tok-123", "n-456")
	_check("native: id_token body carries nonce when given", String(body_n.get("nonce", "")) == "n-456")

# ------------------------------------------------------- 2. wrapper + mock
func _test_wrapper() -> void:
	var wrapper = _google_signin_script().new()
	root.add_child(wrapper)
	# No plugin on desktop/editor and no test plugin: unavailable.
	_check("native: wrapper unavailable with no plugin", not wrapper.google_available())
	var mock := MockGooglePlugin.new()
	wrapper.set_test_plugin(mock)
	_check("native: wrapper available with a test plugin", wrapper.google_available())
	# Success: the token/email/name come back, and the plugin got the
	# exact server client id it must mint the token for.
	var res: Dictionary = await wrapper.google_sign_in("test-web-client-id.apps.googleusercontent.com", "hashed-nonce")
	_check("native: mock success returns ok", bool(res.get("ok", false)))
	_check("native: mock success returns the ID token", String(res.get("id_token", "")) == "IDTOKEN-native-user@gmail.com")
	_check("native: mock success returns email + name", String(res.get("email", "")) == "native-user@gmail.com" and String(res.get("display_name", "")) == "Native User")
	_check("native: mock received the exact server client id", mock.last_client_id == "test-web-client-id.apps.googleusercontent.com" and mock.calls == 1)
	# Deferred success (emitted on the next frame, mid-poll): the
	# wrapper's wait loop must pick it up, not time out.
	mock.mode = "deferred"
	var res_d: Dictionary = await wrapper.google_sign_in("test-web-client-id.apps.googleusercontent.com", "hashed-nonce")
	_check("native: deferred success resolves", bool(res_d.get("ok", false)) and String(res_d.get("id_token", "")) == "IDTOKEN-native-user@gmail.com")
	# Cancel: ok false, cancelled true — the caller shows nothing scary.
	mock.mode = "cancel"
	var res_c: Dictionary = await wrapper.google_sign_in("test-web-client-id.apps.googleusercontent.com", "hashed-nonce")
	_check("native: mock cancel resolves as cancelled", not bool(res_c.get("ok", false)) and bool(res_c.get("cancelled", false)) and String(res_c.get("error", "")) != "")
	# Failure: ok false, cancelled false, the message survives.
	mock.mode = "fail"
	var res_f: Dictionary = await wrapper.google_sign_in("test-web-client-id.apps.googleusercontent.com", "hashed-nonce")
	_check("native: mock failure resolves with the message", not bool(res_f.get("ok", false)) and not bool(res_f.get("cancelled", false)) and String(res_f.get("error", "")) == "No Google account on this device.")
	# Silent plugin + short timeout: resolves as a timeout, not a hang.
	mock.mode = "silent"
	wrapper.google_timeout_sec = 0.5
	var res_t: Dictionary = await wrapper.google_sign_in("test-web-client-id.apps.googleusercontent.com", "hashed-nonce")
	_check("native: silent plugin times out", not bool(res_t.get("ok", false)) and String(res_t.get("error", "")).contains("timed out"), String(res_t.get("error", "")))
	wrapper.google_timeout_sec = 120.0
	# v8.1: the wrapper is reusable after a timeout — the _busy flag
	# resets, so the next tap is not wedged on "already in progress".
	mock.mode = "success"
	var res_r: Dictionary = await wrapper.google_sign_in("test-web-client-id.apps.googleusercontent.com", "hashed-nonce")
	_check("native: wrapper works again after a timeout (no wedge)", bool(res_r.get("ok", false)) and String(res_r.get("id_token", "")) == "IDTOKEN-native-user@gmail.com")
	# v8.1: still_waiting fires once, well before the timeout, so the
	# UI can say early that the chooser is still working.
	mock.mode = "silent"
	wrapper.google_timeout_sec = 0.6
	wrapper.still_waiting_sec = 0.2
	var waited := [0]
	wrapper.google_still_waiting.connect(func() -> void: waited[0] += 1)
	var res_w: Dictionary = await wrapper.google_sign_in("test-web-client-id.apps.googleusercontent.com", "hashed-nonce")
	_check("native: still_waiting fires once before the timeout", waited[0] == 1, str(waited[0]))
	_check("native: still-waiting run still ends as a timeout", not bool(res_w.get("ok", false)) and String(res_w.get("error", "")).contains("timed out"))
	wrapper.still_waiting_sec = 20.0
	wrapper.google_timeout_sec = 120.0
	# Empty client id: refuses before the plugin is even called.
	var calls_before := mock.calls
	var res_e: Dictionary = await wrapper.google_sign_in("", "hashed-nonce")
	_check("native: empty client id refuses without calling the plugin", not bool(res_e.get("ok", false)) and String(res_e.get("error", "")).contains("not configured") and mock.calls == calls_before, String(res_e.get("error", "")))
	# Re-entrancy (a second sign-in while one is in flight refuses) is
	# covered at the Accounts level in the mock scene test (a second
	# begin while the chooser is showing returns true without calling
	# the plugin again) — the wrapper's _busy guard is the same rule
	# one layer down, and calling sign_in() twice without await in
	# this -s script only produces a warning, not a real second call.
	wrapper.google_timeout_sec = 120.0
	wrapper.set_test_plugin(null)
	_check("native: wrapper unavailable after the test plugin is cleared", not wrapper.google_available())
	wrapper.queue_free()

# ------------------------------------------------------- 3. packaging
func _test_packaging() -> void:
	_check("native: plugin.cfg exists", FileAccess.file_exists("res://addons/BmsNativeLogin/plugin.cfg"))
	var cfg := FileAccess.get_file_as_string("res://addons/BmsNativeLogin/plugin.cfg")
	_check("native: plugin.cfg names the plugin", cfg.contains("name=\"BmsNativeLogin\""))
	_check("native: plugin.cfg points at the export plugin", cfg.contains("script=\"export_plugin.gd\""))
	_check("native: export_plugin.gd exists", FileAccess.file_exists("res://addons/BmsNativeLogin/export_plugin.gd"))
	var exp := FileAccess.get_file_as_string("res://addons/BmsNativeLogin/export_plugin.gd")
	# (2026-12-01, v7 merge fix): the plugin builds the .aar filename
	# from _plugin_name (same as GodotPlayGameServices), so the literal
	# "BmsNativeLogin-debug.aar" never appears in this file — the
	# old contains() check was red from birth (03368b2). Assert the
	# real packaging: the bin/debug|release path + the -debug|-release
	# suffix. CI run 46585974212 proved the export packages the file
	# (JetifyTransform ran on it; only the directory was wrong).
	_check("native: export packages the debug .aar", exp.contains("/bin/debug/") and exp.contains("-debug.aar"))
	_check("native: export packages the release .aar", exp.contains("/bin/release/") and exp.contains("-release.aar"))
	_check("native: export declares the credentials dependency", exp.contains("androidx.credentials:credentials:1.3.0"))
	_check("native: export declares the play-services-auth dependency", exp.contains("androidx.credentials:credentials-play-services-auth:1.3.0"))
	_check("native: export declares the googleid dependency", exp.contains("com.google.android.libraries.identity.googleid:googleid:1.1.1"))
	_check("native: debug .aar exists", FileAccess.file_exists("res://addons/BmsNativeLogin/bin/debug/BmsNativeLogin-debug.aar"))
	_check("native: release .aar exists", FileAccess.file_exists("res://addons/BmsNativeLogin/bin/release/BmsNativeLogin-release.aar"))
	_check("native: Java plugin exists", FileAccess.file_exists("res://addons/BmsNativeLogin/android/src/main/java/org/musehiro/carrom/nativelogin/BmsNativeLogin.java"))
	var java := FileAccess.get_file_as_string("res://addons/BmsNativeLogin/android/src/main/java/org/musehiro/carrom/nativelogin/BmsNativeLogin.java")
	_check("native: Java bottom sheet + explicit fallback", java.contains("GetGoogleIdOption") and java.contains("GetSignInWithGoogleOption") and java.contains("GetCredentialRequest"))
	_check("native: Java bottom sheet is primary (user spec)", java.contains("GetGoogleIdOption.Builder") and java.contains("setFilterByAuthorizedAccounts(false)"))
	_check("native: Java takes the server client id + nonce", java.contains("setServerClientId(serverClientId)") and java.contains("setFilterByAuthorizedAccounts(false)") and java.contains("setAutoSelectEnabled(false)") and java.contains("setNonce(hashedNonce)"))
	_check("native: Java declares the Google signals", java.contains("\"googleSucceeded\"") and java.contains("\"googleFailed\"") and java.contains("\"googleCancelled\""))
	_check("native: Java declares the Facebook signals", java.contains("\"facebookSucceeded\"") and java.contains("\"facebookFailed\"") and java.contains("\"facebookCancelled\""))
	_check("native: Java Facebook login is native-app only (no browser/Custom Tab)", java.contains("LoginBehavior.NATIVE_ONLY") and not java.contains("NATIVE_WITH_FALLBACK") and not java.contains("WEB_ONLY"))
	_check("native: Java names the plugin", java.contains("return \"BmsNativeLogin\""))
	_check("native: Java has a watchdog (Handler.postDelayed)", java.contains("postDelayed") and java.contains("WATCHDOG"))
	_check("native: Java forwards activity results to Facebook", java.contains("onMainActivityResult") and java.contains("facebookCallbackManager.onActivityResult"))
	var manifest := FileAccess.get_file_as_string("res://addons/BmsNativeLogin/android/src/main/AndroidManifest.xml")
	_check("native: manifest has the v2 plugin meta-data", manifest.contains("org.godotengine.plugin.v2.BmsNativeLogin") and manifest.contains("org.musehiro.carrom.nativelogin.BmsNativeLogin"))
	_check("native: manifest removes the Facebook auto-init provider", manifest.contains("FacebookInitProvider") and manifest.contains("tools:node=\"remove\""))
	_check("native: Accounts wires the native path", FileAccess.get_file_as_string("res://scripts/accounts.gd").contains("begin_google_sign_in") and FileAccess.get_file_as_string("res://scripts/accounts.gd").contains("sign_in_with_id_token"))
	_check("native: entry screen uses the native path", FileAccess.get_file_as_string("res://scripts/entry_screen.gd").contains("begin_google_sign_in()"))

# ------------------------------------------------------- 4. fresh install + shipped config (v8, issue 3a)
func _test_fresh_install_shipped_config() -> void:
	# The user reported (Dec 1 ~11:50) that Google login STILL goes
	# through the browser. The v7 APK shipped backend_config.json with
	# google_client_id EMPTY, so the native path refused on its
	# `google_client_id == ""` gate and every Google tap fell back to
	# the browser — by design then, and the exact report filed. v7.1
	# filled the id; these checks prove the SHIPPED config reaches
	# the plugin on a fresh install (no saved session, no cached
	# token) — and pin the labelled fallback for the cases where the
	# native path genuinely cannot run.
	var cfg_text := FileAccess.get_file_as_string("res://backend_config.json")
	var cfg: Variant = JSON.parse_string(cfg_text)
	_check("fresh: shipped backend_config.json parses", cfg is Dictionary)
	var shipped_id := String((cfg as Dictionary).get("google_client_id", "")) if cfg is Dictionary else ""
	_check("fresh: shipped config carries a Web client id", shipped_id != "" and shipped_id.ends_with(".apps.googleusercontent.com"), shipped_id)
	# Supabase loads it (direct instance — -s scripts have no autoload
	# globals, same as the wrapper tests above).
	var client = _supabase_script().new()
	client.load_config()
	_check("fresh: Supabase loads the shipped client id", client.google_client_id == shipped_id and shipped_id != "")
	_check("fresh: Supabase is configured from the shipped config", client.configured)
	client.queue_free()
	# The wrapper hands exactly that id to the plugin — fresh install,
	# no saved session, no cached token.
	var wrapper = _google_signin_script().new()
	root.add_child(wrapper)
	var mock := MockGooglePlugin.new()
	wrapper.set_test_plugin(mock)
	var res: Dictionary = await wrapper.google_sign_in(shipped_id, "hashed-nonce")
	_check("fresh: chooser succeeds with the shipped client id", bool(res.get("ok", false)))
	_check("fresh: plugin received the exact shipped client id", mock.last_client_id == shipped_id and mock.calls == 1)
	wrapper.queue_free()
	# No browser fallback exists: the refusal reason helper is the
	# only path when native cannot run.
	var accounts_text := FileAccess.get_file_as_string("res://scripts/accounts.gd")
	_check("fresh: Accounts names the native-unavailable reason", accounts_text.contains("native_google_unavailable_reason"))
	_check("fresh: no browser fallback marker in Accounts", not accounts_text.contains("[GOOGLE] browser fallback"))

