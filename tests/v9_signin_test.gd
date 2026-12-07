extends SceneTree

## v9 native Google sign-in tests (headless, standalone -s script).
## Run: godot --headless --path . -s tests/v9_signin_test.gd
## Covers the v9 gaps (the v8.1 fixes are covered by
## tests/google_signin_native_test.gd — watchdog, try/catch,
## in-flight reset, still_waiting):
##   1. Wrapper pre-flight: a plugin without signIn, or without the
##      three signals, fails LOUDLY with a dict (no mid-function
##      abort, no stranded _busy, the next tap still works) — and
##      reads as unavailable, so the caller falls back to the
##      browser path instead of a dead native tap.
##   2. Double-tap: a second sign_in() while one is in flight
##      refuses with "already in progress" and the plugin is called
##      exactly once.
##   3. cancel(): aborts a waiting run, clears the busy flag at once
##      (no 120 s zombie), asks the plugin to dismiss its chooser
##      (cancelSignIn when present), and the next sign-in works.
##   4. Timeout: still resolves as a timeout and the wrapper is
##      reusable afterwards.
##   5. Java source checks: watchdog 60 s (v9 — a modal chooser
##      outlives 20 s), cancelSignIn, generation-guarded callbacks
##      (a late callback after a watchdog fire is dropped).
##   6. Wiring source checks: Accounts cancels the wrapper when a
##      native return ends, the runner survives a non-Dictionary
##      result, the Main link sheet remembers a native failure.
## The real on-device account sheet can ONLY be proven by the user's
## phone test, and the pending SHA-1 registration may still block
## native sign-in until the user does it — these tests prove the
## GDScript/Java logic around it, not the device sheet.

var _passed := 0
var _failed := 0
var _failures: Array = []
const SAVE_PATH := "user://bms_carrom_save.cfg"
var _saved_cfg := ""
var _had_save := false

## Mock native plugin (same signIn + signals as the real
## GodotGoogleSignIn plugin, plus the v9 cancelSignIn).
class MockGooglePlugin:
	extends RefCounted
	signal signInSucceeded(id_token: String, email: String, display_name: String)
	signal signInFailed(message: String)
	signal signInCancelled
	var mode := "success" # success | cancel | fail | silent | deferred
	var token := "IDTOKEN-native-user@gmail.com"
	var email := "native-user@gmail.com"
	var display_name := "Native User"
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

## A plugin that exists but cannot answer: it has the signals but
## NO signIn method — the pre-flight must catch it.
class MockNoSignInPlugin:
	extends RefCounted
	signal signInSucceeded(id_token: String, email: String, display_name: String)
	signal signInFailed(message: String)
	signal signInCancelled

## A plugin with signIn but NO signals — the connect below would
## hard-error without the pre-flight.
class MockNoSignalsPlugin:
	extends RefCounted
	func signIn(server_client_id: String) -> void:
		pass

func _initialize() -> void:
	print("=== BMS Carrom v9 Google sign-in tests ===")
	_had_save = FileAccess.file_exists(SAVE_PATH)
	if _had_save:
		_saved_cfg = FileAccess.get_file_as_string(SAVE_PATH)
	await _test_wrapper()
	_test_java()
	_test_wiring()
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

func _google_signin_script() -> GDScript:
	return load("res://scripts/google_signin.gd")

func _frames(n: int) -> void:
	for i in range(n):
		await process_frame

func _wait_until_not_busy(wrapper: Object, frames: int = 30) -> bool:
	for i in range(frames):
		if not wrapper.is_busy():
			return true
		await process_frame
	return not wrapper.is_busy()

# ------------------------------------------------------- 1. wrapper
func _test_wrapper() -> void:
	var wrapper = _google_signin_script().new()
	root.add_child(wrapper)
	# --- v9 gap 1: a plugin without signIn reads as unavailable and
	# fails loudly, without stranding the wrapper.
	var broken := MockNoSignInPlugin.new()
	wrapper.set_test_plugin(broken)
	_check("v9: plugin without signIn reads as unavailable", not wrapper.is_available())
	var res_broken: Dictionary = await wrapper.sign_in("test-web-client-id.apps.googleusercontent.com")
	_check("v9: plugin without signIn fails loudly, not silently", not bool(res_broken.get("ok", false)) and String(res_broken.get("error", "")).contains("not available"), String(res_broken.get("error", "")))
	_check("v9: broken plugin leaves the wrapper idle (no wedge)", not wrapper.is_busy())
	# --- v9 gap 1b: a plugin with signIn but no signals, same story.
	var nosig := MockNoSignalsPlugin.new()
	wrapper.set_test_plugin(nosig)
	_check("v9: plugin without signals reads as unavailable", not wrapper.is_available())
	var res_nosig: Dictionary = await wrapper.sign_in("test-web-client-id.apps.googleusercontent.com")
	_check("v9: plugin without signals fails loudly, not silently", not bool(res_nosig.get("ok", false)) and String(res_nosig.get("error", "")) != "")
	_check("v9: no-signals plugin leaves the wrapper idle", not wrapper.is_busy())
	# --- the wrapper still works once a good plugin is injected.
	var mock := MockGooglePlugin.new()
	wrapper.set_test_plugin(mock)
	_check("v9: wrapper available with a good test plugin", wrapper.is_available())
	var res_ok: Dictionary = await wrapper.sign_in("test-web-client-id.apps.googleusercontent.com")
	_check("v9: good plugin still succeeds after broken ones", bool(res_ok.get("ok", false)) and String(res_ok.get("id_token", "")) == "IDTOKEN-native-user@gmail.com")
	# --- v9: double-tap cannot start two sign-ins. The first run is
	# deferred (answers on the next frame); the second call, made
	# while it is in flight, must refuse with "already in progress"
	# and the plugin must have been called exactly once.
	mock.mode = "deferred"
	mock.calls = 0
	wrapper.sign_in("test-web-client-id.apps.googleusercontent.com") # fire-and-forget: runs to its first await, _busy=true
	var res_second: Dictionary = await wrapper.sign_in("test-web-client-id.apps.googleusercontent.com")
	_check("v9: double-tap refuses with already-in-progress", not bool(res_second.get("ok", false)) and String(res_second.get("error", "")).contains("already in progress"), String(res_second.get("error", "")))
	_check("v9: double-tap called the plugin exactly once", mock.calls == 1, str(mock.calls))
	_check("v9: first run still in flight after the refused second", wrapper.is_busy())
	# The deferred first run completes; the wrapper is reusable.
	_check("v9: deferred first run finishes", await _wait_until_not_busy(wrapper))
	mock.mode = "success"
	var res_after: Dictionary = await wrapper.sign_in("test-web-client-id.apps.googleusercontent.com")
	_check("v9: wrapper works again after a double-tap (no wedge)", bool(res_after.get("ok", false)))
	# --- v9: cancel() aborts a waiting run at once. Silent plugin,
	# long timeout: cancel must clear the busy flag immediately (not
	# after the 120 s wait) and ask the plugin to dismiss its
	# chooser; the next sign-in must work.
	mock.mode = "silent"
	mock.cancel_calls = 0
	wrapper.result_timeout_sec = 30.0
	wrapper.sign_in("test-web-client-id.apps.googleusercontent.com") # fire-and-forget
	await _frames(2)
	_check("v9: silent run is busy before cancel", wrapper.is_busy())
	wrapper.cancel()
	_check("v9: cancel clears the busy flag at once", not wrapper.is_busy())
	_check("v9: cancel asks the plugin to dismiss its chooser", mock.cancel_calls == 1, str(mock.cancel_calls))
	_check("v9: cancelled run is gone (no zombie still busy)", await _wait_until_not_busy(wrapper, 5))
	mock.mode = "success"
	var res_post_cancel: Dictionary = await wrapper.sign_in("test-web-client-id.apps.googleusercontent.com")
	_check("v9: sign-in works right after a cancel (no already-in-progress)", bool(res_post_cancel.get("ok", false)), String(res_post_cancel.get("error", "")))
	wrapper.result_timeout_sec = 120.0
	# --- v9: cancel() is safe when idle (no-op, no error).
	wrapper.cancel()
	_check("v9: cancel when idle is a safe no-op", not wrapper.is_busy())
	var res_idle: Dictionary = await wrapper.sign_in("test-web-client-id.apps.googleusercontent.com")
	_check("v9: sign-in still works after an idle cancel", bool(res_idle.get("ok", false)))
	# --- timeout still resolves as a timeout and stays reusable.
	mock.mode = "silent"
	wrapper.result_timeout_sec = 0.5
	var res_t: Dictionary = await wrapper.sign_in("test-web-client-id.apps.googleusercontent.com")
	_check("v9: silent plugin still times out", not bool(res_t.get("ok", false)) and String(res_t.get("error", "")).contains("timed out"), String(res_t.get("error", "")))
	_check("v9: wrapper idle after a timeout", not wrapper.is_busy())
	mock.mode = "success"
	wrapper.result_timeout_sec = 120.0
	var res_r: Dictionary = await wrapper.sign_in("test-web-client-id.apps.googleusercontent.com")
	_check("v9: wrapper reusable after a timeout", bool(res_r.get("ok", false)))
	# --- failure keeps its message and leaves the wrapper reusable.
	mock.mode = "fail"
	mock.fail_message = "[28444] Developer console is not set up correctly."
	var res_f: Dictionary = await wrapper.sign_in("test-web-client-id.apps.googleusercontent.com")
	_check("v9: plugin failure keeps the real message (SHA-1 style)", not bool(res_f.get("ok", false)) and String(res_f.get("error", "")).contains("[28444]"), String(res_f.get("error", "")))
	mock.mode = "success"
	var res_f2: Dictionary = await wrapper.sign_in("test-web-client-id.apps.googleusercontent.com")
	_check("v9: wrapper reusable after a failure", bool(res_f2.get("ok", false)))
	wrapper.set_test_plugin(null)
	_check("v9: wrapper unavailable after the test plugin is cleared", not wrapper.is_available())
	wrapper.queue_free()

# ------------------------------------------------------- 2. Java source
func _test_java() -> void:
	var java := FileAccess.get_file_as_string("res://addons/GodotGoogleSignIn/android/src/main/java/org/musehiro/carrom/googlesignin/GodotGoogleSignIn.java")
	# v9: the watchdog is 60 s, not 20 s — the chooser is modal and
	# the player may legitimately take a while to pick.
	_check("v9: Java watchdog is 60 s (chooser is modal)", java.contains("WATCHDOG_MS = 60000L"), "WATCHDOG_MS value")
	_check("v9: Java watchdog is not 20 s any more", not java.contains("WATCHDOG_MS = 20000L"))
	# v9: the watchdog invalidates its generation when it fires, so
	# a callback that arrives afterwards is dropped, not double-sent.
	_check("v9: watchdog bumps the generation when it fires", java.contains("signInGeneration++;"))
	_check("v9: onResult drops a stale generation", java.contains("onResult dropped: stale"))
	_check("v9: onError drops a stale generation", java.contains("onError dropped: stale"))
	# v9: cancelSignIn dismisses the chooser via the stored signal.
	_check("v9: Java has cancelSignIn", java.contains("public void cancelSignIn()"))
	_check("v9: cancelSignIn cancels the stored signal", java.contains("cancellationSignal.cancel()"))
	_check("v9: cancellation signal is stored per request", java.contains("cancellationSignal = new CancellationSignal()"))
	# v8.1 guards still present (regression net for this file).
	_check("v9: Java watchdog still exists (postDelayed)", java.contains("postDelayed") and java.contains("WATCHDOG_MS"))
	_check("v9: Java try/catch still guards getCredentialAsync", java.contains("getCredentialAsync threw"))

# ------------------------------------------------------- 3. GDScript wiring
func _test_wiring() -> void:
	var accounts := FileAccess.get_file_as_string("res://scripts/accounts.gd")
	_check("v9: Accounts cancels the wrapper when a native return ends", accounts.contains("_google_signin.cancel()"))
	_check("v9: Accounts runner survives a non-Dictionary result", accounts.contains("if res is not Dictionary:"))
	var main := FileAccess.get_file_as_string("res://scripts/main.gd")
	_check("v9: link sheet remembers a native failure", main.contains("_link_native_failed_once"))
	_check("v9: link sheet guards a double-tap while pending", main.contains("_link_sheet_state.get(\"pending\", false)"))
	var entry := FileAccess.get_file_as_string("res://scripts/entry_screen.gd")
	_check("v9: entry screen guards a Google tap while pending", entry.contains("if _google_pending:"))
	_check("v9: entry screen only says Connecting while still pending", entry.contains("if _google_pending:\n\t\t\t_set_message(_info_label, \"Connecting to Google"))
	var wrapper := FileAccess.get_file_as_string("res://scripts/google_signin.gd")
	_check("v9: wrapper has a cancel()", wrapper.contains("func cancel() -> void:"))
	_check("v9: wrapper pre-flights the plugin (has_method/has_signal)", wrapper.contains("_plugin_usable"))
	_check("v9: wrapper cancel wakes the wait loop (cancelled flag)", wrapper.contains("_cancelled"))
