class_name GoogleSignIn
extends Node

## Native Google sign-in wrapper (v7).
##
## The OTHER apps' pattern: tap the Gmail icon -> a small IN-APP
## account-chooser window listing the device's Gmails right there ->
## tap one -> OK/Continue -> registered inside the app. No browser.
##
## That chooser is Android's Credential Manager bottom sheet
## (GetGoogleIdOption), exposed to GDScript by the
## GodotGoogleSignIn Android plugin (addons/GodotGoogleSignIn/ — a v2
## plugin, same packaging as GodotPlayGameServices). The plugin mints
## a Google ID token for the Web OAuth client id (the server client
## id) and hands it back on its signals; this wrapper exchanges the
## token with Supabase (signInWithIdToken) — the exchange itself lives
## in Accounts, next to the browser flow, so both paths share the
## profile claim/restore tail.
##
## The plugin is Android-only and needs the Web client id
## (backend_config.json google_client_id — the SAME Web OAuth client
## already configured in Supabase Auth -> Providers -> Google). While
## either is missing, is_available() is false and the caller falls
## back to the browser flow (Accounts.begin_google_sign_in) — the
## button never dies, it just signs in the old way. On desktop/editor
## there is no plugin, so the browser flow is the only path there.
##
## Test seam: set_test_plugin(mock) injects a stand-in for the native
## plugin (same signIn method + signInSucceeded / signInFailed /
## signInCancelled signals) so the whole path runs headless with no
## Android and no real Google account. result_timeout_sec is the
## other seam — the chooser is modal, so a real run waits up to 120 s
## for the player; tests shrink it. still_waiting_sec is the third:
## the wait loop emits still_waiting once after this long so the UI
## can say early that the chooser is still working (v8.1 — 20 s on a
## real device, where 120 s of silent staring reads as a hang).

signal still_waiting

const PLUGIN_NAME := "GodotGoogleSignIn"

## How long sign_in() waits for the plugin to answer before giving
## up. 120 s on a real device (the chooser is modal — the player may
## take a while to pick); tests set it small.
var result_timeout_sec := 120.0

## How long into the wait still_waiting fires once (v8.1). 20 s on a
## real device — long enough that a normal pick has already answered,
## short enough that a hung chooser is named long before the 120 s
## timeout. Tests set it small.
var still_waiting_sec := 20.0

var _test_plugin: Object = null
var _busy := false
var _result: Dictionary = {}
var _result_ready := false

## True when the native chooser can run: a test plugin is injected,
## or the real plugin singleton exists on Android.
func is_available() -> bool:
	if _test_plugin != null:
		return true
	return OS.has_feature("android") and Engine.has_singleton(PLUGIN_NAME)

## Test seam: inject a mock plugin (same signIn + signals as the
## real one). Pass null to clear it.
func set_test_plugin(plugin: Object) -> void:
	_test_plugin = plugin

func _get_plugin() -> Object:
	if _test_plugin != null:
		return _test_plugin
	if Engine.has_singleton(PLUGIN_NAME):
		return Engine.get_singleton(PLUGIN_NAME)
	return null

## Show the native account chooser and wait for its answer. Returns
## {ok, id_token, email, display_name, error, cancelled} — ok is true
## only when the chooser returned an ID token. cancelled is true when
## the player dismissed the chooser (back button / tap outside) — the
## caller shows nothing scary for that, just lets them tap again.
## Never throws; a plugin that never answers resolves as a timeout.
func sign_in(server_client_id: String) -> Dictionary:
	if _busy:
		return {"ok": false, "id_token": "", "email": "", "display_name": "",
			"error": "Google sign-in is already in progress.", "cancelled": false}
	var plugin := _get_plugin()
	if plugin == null:
		return {"ok": false, "id_token": "", "email": "", "display_name": "",
			"error": "Google sign-in is not available on this device.", "cancelled": false}
	if server_client_id == "":
		return {"ok": false, "id_token": "", "email": "", "display_name": "",
			"error": "Google sign-in is not configured yet (no Web client ID).", "cancelled": false}
	_busy = true
	_result = {}
	_result_ready = false
	plugin.signInSucceeded.connect(_on_plugin_succeeded)
	plugin.signInFailed.connect(_on_plugin_failed)
	plugin.signInCancelled.connect(_on_plugin_cancelled)
	plugin.signIn(server_client_id)
	var deadline := Time.get_unix_time_from_system() + result_timeout_sec
	var wait_started := Time.get_unix_time_from_system()
	var still_waiting_fired := false
	while not _result_ready and Time.get_unix_time_from_system() < deadline:
		# v8.1: say early that the chooser is still working — a silent
		# 120 s wait reads as a hang. Fires once, at still_waiting_sec.
		if not still_waiting_fired and Time.get_unix_time_from_system() - wait_started >= still_waiting_sec:
			still_waiting_fired = true
			still_waiting.emit()
		# The timer comes from the main loop, not get_tree(): the
		# wrapper is a child of the Accounts autoload on the phone
		# (in-tree), but a headless -s test adds it before the tree
		# is fully up, where get_tree() is still null — and a null
		# timer would throw out of this wait and strand _busy=true.
		var tree := Engine.get_main_loop() as SceneTree
		if tree == null:
			break
		await tree.create_timer(0.1).timeout
	plugin.signInSucceeded.disconnect(_on_plugin_succeeded)
	plugin.signInFailed.disconnect(_on_plugin_failed)
	plugin.signInCancelled.disconnect(_on_plugin_cancelled)
	_busy = false
	if not _result_ready:
		return {"ok": false, "id_token": "", "email": "", "display_name": "",
			"error": "Google sign-in timed out — try again.", "cancelled": false}
	return _result

func _on_plugin_succeeded(id_token: String, email: String, display_name: String) -> void:
	if _result_ready:
		return
	_result = {"ok": true, "id_token": id_token, "email": email,
		"display_name": display_name, "error": "", "cancelled": false}
	_result_ready = true

func _on_plugin_failed(message: String) -> void:
	if _result_ready:
		return
	_result = {"ok": false, "id_token": "", "email": "", "display_name": "",
		"error": message if message != "" else "Google sign-in failed.", "cancelled": false}
	_result_ready = true

func _on_plugin_cancelled() -> void:
	if _result_ready:
		return
	_result = {"ok": false, "id_token": "", "email": "", "display_name": "",
		"error": "Google sign-in was cancelled.", "cancelled": true}
	_result_ready = true
