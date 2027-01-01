class_name NativeLogin
extends Node

## Fresh native login wrapper (Dec 17, 2026) — replaces the whole
## old login implementation. No browser anywhere: Google is the
## Android Credential Manager bottom sheet (GetGoogleIdOption,
## filterByAuthorizedAccounts=false, autoSelectEnabled=false,
## serverClientId = Web client id; explicit-chooser fallback in
## the plugin if the sheet finds no eligible account) and Facebook
## is the Facebook Android SDK native-app login (NATIVE_ONLY), both
## exposed by the BmsNativeLogin Android plugin
## (addons/BmsNativeLogin/). This wrapper owns the plugin signals,
## the wait/timeout/cancel bookkeeping and the test seam; Accounts
## owns the Supabase token exchange + profile claim/restore.
##
## Test seam: set_test_plugin(mock) injects a stand-in with the same
## methods + signals as the real plugin, so the whole path runs
## headless with no Android and no real account.

signal google_still_waiting
signal facebook_still_waiting

## Dec 21 Gmail-exit/power fix (v14.13 phone: register -> Gmail
## button -> bottom sheet appeared -> game exited completely; the
## phone killed it under load). While a native sheet (Google
## Credential Manager / Facebook app) is up, this game is BEHIND
## another app's UI: it must not keep rendering its full-screen
## layered UI at panel rate, or a low/mid phone under memory
## pressure kills it before the player picks an account. The
## governor caps rendering at SHEET_MAX_FPS + low-processor mode
## for exactly the sheet wait, then restores the normal 60 fps
## cap (project.godot run/max_fps) the moment the sheet answers —
## before the Supabase exchange, so the spinner/home are smooth.
## Main also reports focus loss/gain (ad, sheet, home button)
## through set_unfocused; any tap clears a stale unfocused flag
## (Main._input), so a missed focus-in can never strand 15 fps.
const NORMAL_MAX_FPS := 30 # Jan1: sheet close lands on home (30fps menu cap)
const SHEET_MAX_FPS := 15
static var _sheet_active := false
static var _unfocused := false

static func set_sheet_active(active: bool) -> void:
	_sheet_active = active
	_apply_power_mode()

static func set_unfocused(unfocused: bool) -> void:
	if _unfocused == unfocused:
		return
	_unfocused = unfocused
	_apply_power_mode()

static func is_power_capped() -> bool:
	return _sheet_active or _unfocused

static func _apply_power_mode() -> void:
	var capped := is_power_capped()
	Engine.max_fps = SHEET_MAX_FPS if capped else NORMAL_MAX_FPS
	OS.low_processor_usage_mode = capped

const PLUGIN_NAME := "BmsNativeLogin"

## How long a native run waits for the plugin before giving up.
## The chooser / Facebook app sheet is modal; tests shrink these.
var google_timeout_sec := 120.0
var facebook_timeout_sec := 120.0
## How long into the wait the still-waiting signal fires once, so
## the UI can say early that sign-in is still working.
var still_waiting_sec := 20.0

var _test_plugin: Object = null
var _google_busy := false
var _google_result: Dictionary = {}
var _google_ready := false
var _google_cancelled := false
var _facebook_busy := false
var _facebook_result: Dictionary = {}
var _facebook_ready := false
var _facebook_cancelled := false

func set_test_plugin(plugin: Object) -> void:
	_test_plugin = plugin

func _get_plugin() -> Object:
	if _test_plugin != null:
		return _test_plugin
	if Engine.has_singleton(PLUGIN_NAME):
		return Engine.get_singleton(PLUGIN_NAME)
	return null

## WHY a native path cannot run — "" when it can (Dec 18, v13.1
## phone screenshot 6456: red "not available" before any sheet).
## The old gate also required has_method()/has_signal() on the
## real JNISingleton; that introspection can false-negative on
## Godot Android plugins (singleton present, methods not listed),
## which killed the tap before Credential Manager was ever
## called. The other shipped plugins (AdMob, Play Games) gate on
## singleton existence only — same here for the REAL plugin: if
## the singleton loaded, the tap calls it and the Java side
## answers with the real result/error. The test mock is a plain
## GDScript object where introspection is reliable, so a broken
## mock still reads unavailable with the exact missing piece.
## There is no browser fallback any more.
func _unavailable_reason(methods: Array, signals: Array) -> String:
	if _test_plugin != null:
		for m in methods:
			if not _test_plugin.has_method(String(m)):
				return "missing method: " + String(m)
		for s in signals:
			if not _test_plugin.has_signal(String(s)):
				return "missing signal: " + String(s)
		return ""
	if not OS.has_feature("android"):
		return "not an Android build"
	if _get_plugin() == null:
		return "BmsNativeLogin plugin not loaded (singleton missing)"
	return ""

func google_unavailable_reason() -> String:
	return _unavailable_reason(["googleSignIn", "cancelGoogle"],
		["googleSucceeded", "googleFailed", "googleCancelled"])

func facebook_unavailable_reason() -> String:
	return _unavailable_reason(["facebookSignIn", "cancelFacebook"],
		["facebookSucceeded", "facebookFailed", "facebookCancelled"])

func google_available() -> bool:
	return google_unavailable_reason() == ""

func facebook_available() -> bool:
	return facebook_unavailable_reason() == ""

func is_google_busy() -> bool:
	return _google_busy

func is_facebook_busy() -> bool:
	return _facebook_busy

## Abort a Google run still waiting (CANCEL/RETRY): disconnect,
## ask the plugin to dismiss its chooser, wake the wait loop.
func cancel_google() -> void:
	set_sheet_active(false)
	var plugin := _get_plugin()
	if plugin != null:
		_disconnect_google(plugin)
		plugin.call("cancelGoogle")
	_google_busy = false
	_google_ready = false
	_google_result = {}
	_google_cancelled = true

## Abort a Facebook run still waiting. The Facebook app sheet
## cannot be dismissed by us; the plugin drops its late answer.
func cancel_facebook() -> void:
	set_sheet_active(false)
	var plugin := _get_plugin()
	if plugin != null:
		_disconnect_facebook(plugin)
		plugin.call("cancelFacebook")
	_facebook_busy = false
	_facebook_ready = false
	_facebook_result = {}
	_facebook_cancelled = true

## Name-based connect/disconnect: never touch plugin.<signal>
## property access on the real JNISingleton (Dec 18 — introspection
## there is the suspect in the v13.1 red "not available").
func _connect_plugin(plugin: Object, pairs: Array) -> void:
	for pair in pairs:
		var sig := String(pair[0])
		var cb: Callable = pair[1]
		if not plugin.is_connected(sig, cb):
			plugin.connect(sig, cb)

func _disconnect_plugin(plugin: Object, pairs: Array) -> void:
	for pair in pairs:
		var sig := String(pair[0])
		var cb: Callable = pair[1]
		if plugin.is_connected(sig, cb):
			plugin.disconnect(sig, cb)

func _disconnect_google(plugin: Object) -> void:
	_disconnect_plugin(plugin, [["googleSucceeded", _on_google_succeeded],
		["googleFailed", _on_google_failed],
		["googleCancelled", _on_google_cancelled]])

func _disconnect_facebook(plugin: Object) -> void:
	_disconnect_plugin(plugin, [["facebookSucceeded", _on_facebook_succeeded],
		["facebookFailed", _on_facebook_failed],
		["facebookCancelled", _on_facebook_cancelled]])

## Show the in-app Google account chooser. Returns
## {ok, id_token, email, display_name, error, cancelled}.
## `hashed_nonce` is the SHA-256 hex of the raw nonce Accounts
## sends to Supabase with the token exchange.
func google_sign_in(server_client_id: String, hashed_nonce: String) -> Dictionary:
	if _google_busy:
		return _google_fail("Google sign-in is already in progress.")
	var plugin := _get_plugin()
	if plugin == null or not google_available():
		return _google_fail("Google sign-in is not available right now (%s) — play as a guest, or try again." % google_unavailable_reason())
	if server_client_id == "":
		return _google_fail("Google sign-in is not configured yet (no Web client ID).")
	_google_busy = true
	_google_result = {}
	_google_ready = false
	_google_cancelled = false
	_connect_plugin(plugin, [["googleSucceeded", _on_google_succeeded],
		["googleFailed", _on_google_failed],
		["googleCancelled", _on_google_cancelled]])
	print("[BMS_AUTH] google start")
	set_sheet_active(true)
	plugin.call("googleSignIn", server_client_id, hashed_nonce)
	await _wait_google()
	set_sheet_active(false)
	_disconnect_google(plugin)
	_google_busy = false
	if _google_cancelled:
		return {"ok": false, "id_token": "", "email": "", "display_name": "",
			"error": "Google sign-in was cancelled.", "cancelled": true}
	if not _google_ready:
		print("[BMS_AUTH] google result=fail code=wrapper_timeout")
		return _google_fail("Google sign-in timed out — try again, or play as a guest.")
	return _google_result

func _google_fail(message: String) -> Dictionary:
	return {"ok": false, "id_token": "", "email": "", "display_name": "",
		"error": message, "cancelled": false}

func _wait_google() -> void:
	var deadline := Time.get_unix_time_from_system() + google_timeout_sec
	var started := Time.get_unix_time_from_system()
	var fired := false
	while not _google_ready and not _google_cancelled \
			and Time.get_unix_time_from_system() < deadline:
		if not fired and Time.get_unix_time_from_system() - started >= still_waiting_sec:
			fired = true
			google_still_waiting.emit()
		var tree := Engine.get_main_loop() as SceneTree
		if tree == null:
			break
		await tree.create_timer(0.25).timeout

## Dec 18 Google-timeout fix: plugin signals are handed to the
## main thread with call_deferred before touching wait state, so
## a callback delivered off-thread can never strand the spinner.
func _on_google_succeeded(id_token: String, email: String, display_name: String) -> void:
	call_deferred("_apply_google_succeeded", id_token, email, display_name)

func _apply_google_succeeded(id_token: String, email: String, display_name: String) -> void:
	if _google_ready:
		return
	print("[BMS_AUTH] google result=ok")
	_google_result = {"ok": true, "id_token": id_token, "email": email,
		"display_name": display_name, "error": "", "cancelled": false}
	_google_ready = true

func _on_google_failed(message: String) -> void:
	call_deferred("_apply_google_failed", message)

func _apply_google_failed(message: String) -> void:
	if _google_ready:
		return
	print("[BMS_AUTH] google result=fail")
	_google_result = _google_fail(message if message != "" else "Google sign-in failed.")
	_google_ready = true

func _on_google_cancelled() -> void:
	call_deferred("_apply_google_cancelled")

func _apply_google_cancelled() -> void:
	if _google_ready:
		return
	print("[BMS_AUTH] google result=cancelled")
	_google_result = {"ok": false, "id_token": "", "email": "", "display_name": "",
		"error": "Google sign-in was cancelled.", "cancelled": true}
	_google_ready = true

## Native Facebook app login. Returns
## {ok, access_token, facebook_user_id, error, cancelled}.
func facebook_sign_in(app_id: String, client_token: String) -> Dictionary:
	if _facebook_busy:
		return _facebook_fail("Facebook sign-in is already in progress.")
	var plugin := _get_plugin()
	if plugin == null or not facebook_available():
		return _facebook_fail("Facebook sign-in is not available right now (%s) — use Google, or play as a guest." % facebook_unavailable_reason())
	if app_id == "" or client_token == "":
		return _facebook_fail("Facebook sign-in is not configured yet. Please use Google for now.")
	_facebook_busy = true
	_facebook_result = {}
	_facebook_ready = false
	_facebook_cancelled = false
	_connect_plugin(plugin, [["facebookSucceeded", _on_facebook_succeeded],
		["facebookFailed", _on_facebook_failed],
		["facebookCancelled", _on_facebook_cancelled]])
	set_sheet_active(true)
	plugin.call("facebookSignIn", app_id, client_token)
	await _wait_facebook()
	set_sheet_active(false)
	_disconnect_facebook(plugin)
	_facebook_busy = false
	if _facebook_cancelled:
		return {"ok": false, "access_token": "", "facebook_user_id": "",
			"error": "Facebook sign-in was cancelled.", "cancelled": true}
	if not _facebook_ready:
		return _facebook_fail("Facebook sign-in timed out — try again, or use Google.")
	return _facebook_result

func _facebook_fail(message: String) -> Dictionary:
	return {"ok": false, "access_token": "", "facebook_user_id": "",
		"error": message, "cancelled": false}

func _wait_facebook() -> void:
	var deadline := Time.get_unix_time_from_system() + facebook_timeout_sec
	var started := Time.get_unix_time_from_system()
	var fired := false
	while not _facebook_ready and not _facebook_cancelled \
			and Time.get_unix_time_from_system() < deadline:
		if not fired and Time.get_unix_time_from_system() - started >= still_waiting_sec:
			fired = true
			facebook_still_waiting.emit()
		var tree := Engine.get_main_loop() as SceneTree
		if tree == null:
			break
		await tree.create_timer(0.25).timeout

func _on_facebook_succeeded(access_token: String, facebook_user_id: String) -> void:
	if _facebook_ready:
		return
	_facebook_result = {"ok": true, "access_token": access_token,
		"facebook_user_id": facebook_user_id, "error": "", "cancelled": false}
	_facebook_ready = true

func _on_facebook_failed(message: String) -> void:
	if _facebook_ready:
		return
	_facebook_result = _facebook_fail(message if message != "" else "Facebook sign-in failed.")
	_facebook_ready = true

func _on_facebook_cancelled() -> void:
	if _facebook_ready:
		return
	_facebook_result = {"ok": false, "access_token": "", "facebook_user_id": "",
		"error": "Facebook sign-in was cancelled.", "cancelled": true}
	_facebook_ready = true
