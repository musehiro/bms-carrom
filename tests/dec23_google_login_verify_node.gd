extends Node
## Dec 23 v14.26 Google-login silent-loop verify (user video v14.24:
## CONTINUE WITH GOOGLE -> chooser -> select Gmail -> spinner ->
## silently back on the sign-in page, no error, could never enter).
## Root cause: _finish_entry_to_home's Dec 22 home-reuse path never
## dismissed the entry overlay, so a SUCCESSFUL sign-in stayed
## trapped behind the login screen. Also pinned here: pending
## stays through the Supabase exchange (watchdog/recovery alive),
## every failure carries a visible real reason + code, cancel is
## calm, timeout resolves once and retry works.
## godot --headless --path . res://tests/dec23_google_login_verify.tscn

const MOCK_PORT := 18098
const MOCK_URL := "http://127.0.0.1:18098"
const SAVE_PATH := "user://bms_carrom_save.cfg"
const WEB_CLIENT_ID := "956452625463-j1sjlbkr7me6gpevv6c9bmonjbuuj01b.apps.googleusercontent.com"

var _pass := 0
var _fail := 0
var _mock_pid := -1
var _saved_cfg := ""
var _had_save := false
var _done := false
var _finish_ok := false
var _finish_msg := ""
var _finish_count := 0

class MockNativePlugin:
	extends RefCounted
	signal googleSucceeded(id_token: String, email: String, display_name: String)
	signal googleFailed(message: String)
	signal googleCancelled
	signal facebookSucceeded(access_token: String, facebook_user_id: String)
	signal facebookFailed(message: String)
	signal facebookCancelled
	var google_mode := "success" # success | cancel | fail | never | badtoken
	func googleSignIn(_cid: String, _nonce: String = "") -> void:
		match google_mode:
			"success":
				googleSucceeded.emit("IDTOKEN-dec23@gmail.com", "dec23@gmail.com", "Dec23 Player")
			"badtoken":
				googleSucceeded.emit("NOT-A-REAL-TOKEN", "dec23@gmail.com", "Dec23 Player")
			"cancel":
				googleCancelled.emit()
			"fail":
				googleFailed.emit("Google sign-in failed (GetCredentialUnknownException: test detail). Please try again, or play as a guest.")
			"never":
				pass # chooser never answers — timeout path
	func cancelGoogle() -> void:
		pass
	func facebookSignIn(_a: String, _t: String) -> void:
		facebookCancelled.emit()
	func cancelFacebook() -> void:
		pass

func _check(nm: String, ok: bool, detail: String = "") -> void:
	if ok:
		_pass += 1
		print("PASS: ", nm)
	else:
		_fail += 1
		print("FAIL: ", nm, " ", detail)

func _read(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	return f.get_as_text() if f != null else ""

func _record(ok: bool, msg: String) -> void:
	_finish_ok = ok
	_finish_msg = msg
	_finish_count += 1

func _wait_finish(timeout: float) -> bool:
	var t := 0.0
	while t < timeout and _finish_count == 0:
		await get_tree().create_timer(0.05).timeout
		t += 0.05
	return _finish_count > 0

func _ready() -> void:
	_run()

func _run() -> void:
	# --- source pins: the root cause + silent-loop guards ---
	var main_src := _read("res://scripts/main.gd")
	var fin := main_src.substr(main_src.find("func _finish_entry_to_home()"))
	fin = fin.substr(0, fin.find("\nfunc ", 10))
	_check("finish-entry dismisses overlay (root cause)",
		fin.contains("_dismiss_entry_overlay()"), fin.substr(0, 200))
	var acc_src := _read("res://scripts/accounts.gd")
	_check("pending not ended before exchange",
		not acc_src.contains("return\n\t_end_login_pending()\n\tif res is not Dictionary"))
	_check("emit guard: non-empty failure + log + stale drop",
		acc_src.contains("message.strip_edges() == \"\"")
		and acc_src.contains("finished ok=false reason=")
		and acc_src.contains("run_id != _run_id"))
	var entry_src := _read("res://scripts/entry_screen.gd")
	_check("entry failure clears stale info, never empty error",
		entry_src.contains("message.strip_edges() != \"\" else \"Google sign-in failed."))
	var sb_src := _read("res://scripts/supabase.gd")
	_check("exchange error carries error_code/HTTP detail",
		sb_src.contains("error_code") and sb_src.contains("HTTP %d"))
	var presets := _read("res://export_presets.cfg")
	_check("version 14.26/166", presets.contains("version/code=166")
		and presets.contains("version/name=\"14.26\""))

	# --- entry UI logic: empty failure still shows, info cleared ---
	var entry = EntryScreen.new()
	add_child(entry)
	await get_tree().process_frame
	await get_tree().process_frame
	entry._set_google_pending(true, true)
	entry._set_message(entry._info_label, "Connecting to Google — pick your account, then you're in.")
	entry._on_google_finished(false, "")
	_check("entry: empty failure shows visible error",
		entry._error_label.visible and entry._error_label.text != "",
		entry._error_label.text)
	_check("entry: stale connecting line cleared on failure",
		not entry._info_label.visible and not entry._google_pending)
	var signed := [false]
	entry.google_signed_in.connect(func() -> void: signed[0] = true)
	entry._set_google_pending(true, true)
	entry._on_google_finished(true, "")
	_check("entry: success emits google_signed_in, error cleared",
		signed[0] and not entry._error_label.visible)
	entry.queue_free()
	await get_tree().process_frame

	# --- accounts logic against mock Supabase + mock plugin ---
	_had_save = FileAccess.file_exists(SAVE_PATH)
	if _had_save:
		_saved_cfg = FileAccess.get_file_as_string(SAVE_PATH)
	var script_path := ProjectSettings.globalize_path("res://tests/mock_supabase.py")
	_mock_pid = OS.create_process("python3", [script_path, "--port", str(MOCK_PORT)])
	_check("mock supabase started", _mock_pid > 0)
	var health := false
	for i in range(60):
		var req := HTTPRequest.new()
		add_child(req)
		if req.request(MOCK_URL + "/health") == OK:
			var res: Array = await req.request_completed
			health = int(res[1]) == 200
		req.queue_free()
		if health:
			break
		await get_tree().create_timer(0.1).timeout
	_check("mock supabase healthy", health)
	if not health:
		_finish()
		return
	Save.coins = 1000
	Save.player_name = "Player"
	Save.account_gmail = ""
	Save.session_access_token = ""
	Save.session_refresh_token = ""
	Save.save()
	Supabase.set_config(MOCK_URL, "test-anon-key", WEB_CLIENT_ID, true, false, "", "")
	Supabase.access_token = ""
	Supabase.refresh_token = ""
	Supabase.user_id = ""
	var mock := MockNativePlugin.new()
	Accounts.set_native_login_test_plugin(mock)
	Accounts.google_finished.connect(_record)

	# success
	mock.google_mode = "success"
	_finish_count = 0
	Accounts.begin_google_sign_in()
	_check("success: finishes ok", await _wait_finish(5.0) and _finish_ok, _finish_msg)
	_check("success: gmail set, nothing pending",
		Save.account_gmail == "dec23@gmail.com" and not Accounts.is_login_pending())
	Accounts.sign_out()

	# exchange failure: real reason + HTTP code shown
	mock.google_mode = "badtoken"
	_finish_count = 0
	Accounts.begin_google_sign_in()
	_check("exchange fail: finishes not-ok", await _wait_finish(5.0) and not _finish_ok)
	_check("exchange fail: real reason + code in message",
		_finish_msg.contains("Invalid ID token") and _finish_msg.contains("HTTP 400"),
		_finish_msg)
	_check("exchange fail: nothing pending (retry possible)",
		not Accounts.is_login_pending())

	# native failure: detailed reason passes through
	mock.google_mode = "fail"
	_finish_count = 0
	Accounts.begin_google_sign_in()
	_check("native fail: reason shown",
		await _wait_finish(5.0) and not _finish_ok
		and _finish_msg.contains("GetCredentialUnknownException"), _finish_msg)

	# cancel: calm message
	mock.google_mode = "cancel"
	_finish_count = 0
	Accounts.begin_google_sign_in()
	_check("cancel: calm message, not pending",
		await _wait_finish(5.0) and not _finish_ok
		and _finish_msg.contains("cancelled") and not Accounts.is_login_pending(),
		_finish_msg)

	# timeout: chooser never answers -> deadline resolves ONCE
	mock.google_mode = "never"
	_finish_count = 0
	Accounts.begin_google_sign_in()
	_check("timeout: pending while waiting", Accounts.is_login_pending())
	Accounts._login_deadline = Time.get_unix_time_from_system() - 1.0
	_check("timeout: finishes with timeout message",
		await _wait_finish(5.0) and not _finish_ok
		and _finish_msg.contains("timed out"), _finish_msg)
	await get_tree().create_timer(0.6).timeout
	_check("timeout: resolved exactly once, nothing pending",
		_finish_count == 1 and not Accounts.is_login_pending(),
		str(_finish_count))

	# retry after timeout works
	mock.google_mode = "success"
	_finish_count = 0
	Accounts.begin_google_sign_in()
	_check("retry after timeout: success",
		await _wait_finish(5.0) and _finish_ok, _finish_msg)
	Accounts.google_finished.disconnect(_record)
	_finish()

func _finish() -> void:
	if _done:
		return
	_done = true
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
	print("=== dec23 google login: %d passed, %d failed ===" % [_pass, _fail])
	get_tree().quit(0 if _fail == 0 else 1)
