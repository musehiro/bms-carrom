extends Node

## Dec 17, 2026 smooth login / performance spec verify.
## Adapted to the existing game (one scene, code-built screens,
## native login, no BGM track):
##   - login lock: Google/Facebook/Guest pending disables ALL
##     three buttons; guest double-tap emits once; loading
##     overlay shows while pending, RETRY/CANCEL above it;
##   - threaded load: ThreadedPreload collects home art off
##     the main thread (poll never blocks, progress -> 1);
##   - async HTTP: Supabase cap 12 s (use_threads OFF — probed:
##     threads on defeats the timeout in Godot 4.3), slow
##     local server proves frames keep running during a call
##     and the timeout cuts it (no main-thread freeze);
##   - ETC2/stream: project ETC2/ASTC import on, GL
##     Compatibility renderer (desktop + mobile), cheer is
##     threaded-loaded not preload()ed, no OS.delay anywhere.
## Run: xvfb-run godot --resolution 720x1640 --path . \
##   res://tests/dec17_performance_verify.tscn -- <outdir>

const SAVE_PATH := "user://bms_carrom_save.cfg"
const SLOW_PORT := 18117

var _passed := 0
var _failed := 0
var _outdir := "/tmp"
var _saved_cfg := ""
var _had_save := false
var _guest_emits := 0
var _frames := 0

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_outdir = args[0]
	_had_save = FileAccess.file_exists(SAVE_PATH)
	if _had_save:
		_saved_cfg = FileAccess.get_file_as_string(SAVE_PATH)
	_run()

func _process(_delta: float) -> void:
	_frames += 1

func _check(name: String, ok: bool, detail: String = "") -> void:
	if ok:
		_passed += 1
		print("PASS %s" % name)
	else:
		_failed += 1
		print("FAIL %s %s" % [name, detail])

func _run() -> void:
	# --- renderer / ETC2 / no-blocking source checks ---
	_check("renderer gl_compatibility",
		String(ProjectSettings.get_setting("rendering/renderer/rendering_method")) == "gl_compatibility")
	_check("renderer mobile gl_compatibility",
		String(ProjectSettings.get_setting("rendering/renderer/rendering_method.mobile")) == "gl_compatibility")
	_check("etc2_astc import on",
		bool(ProjectSettings.get_setting("rendering/textures/vram_compression/import_etc2_astc")))
	var supa := FileAccess.get_file_as_string("res://scripts/supabase.gd")
	_check("http timeout cap 12", Supabase.HTTP_TIMEOUT_MAX_SEC == 12.0)
	_check("http threads off (timeout works)", supa.contains("req.use_threads = false"))
	_check("http timeout clamped", supa.contains("clampf(timeout_sec, 1.0, HTTP_TIMEOUT_AUTH_SEC)") and Supabase.HTTP_TIMEOUT_AUTH_SEC == 15.0)
	var sfx_src := FileAccess.get_file_as_string("res://scripts/sfx.gd")
	_check("cheer not preload-decoded", not sfx_src.contains("preload(\"res://audio/cheer.wav\")"))
	_check("cheer threaded", sfx_src.contains("load_threaded_request(CHEER_PATH"))
	var delay_free := true
	for f in ["entry_screen", "supabase", "sfx", "main", "threaded_preload", "accounts", "native_login"]:
		var src := FileAccess.get_file_as_string("res://scripts/%s.gd" % f)
		if src.contains("OS.delay") or src.contains("delay_msec"):
			delay_free = false
	_check("no OS.delay blocking loops", delay_free)

	# --- threaded preload collects off-thread ---
	var tp = preload("res://scripts/threaded_preload.gd").new()
	tp.request(["res://art/home_user/bg.jpg", "res://art/royal/palace_bg.jpg"])
	var guard := 0
	while not tp.is_done() and guard < 600:
		tp.poll()
		await get_tree().process_frame
		guard += 1
	_check("threaded preload done", tp.is_done() and tp.cached_count() == 2,
		"cached=%d pending=%d" % [tp.cached_count(), tp.pending_count()])
	_check("threaded progress 1", tp.progress() == 1.0)

	# --- entry login lock + overlay ---
	var entry := EntryScreen.new()
	add_child(entry)
	await get_tree().process_frame
	await get_tree().process_frame
	entry.guest_chosen.connect(func() -> void: _guest_emits += 1)
	_check("overlay hidden at rest", not entry._overlay.visible)
	_check("buttons live at rest",
		not entry._google_button.disabled and not entry._guest_button.disabled
		and not entry._facebook_button.disabled)
	# Google pending locks everything + overlay, cancel above it.
	entry._set_google_pending(true, true)
	_check("google pending locks all three",
		entry._google_button.disabled and entry._guest_button.disabled
		and entry._facebook_button.disabled)
	_check("overlay shows on google pending", entry._overlay.visible
		and entry._overlay.mouse_filter == Control.MOUSE_FILTER_STOP)
	_check("cancel above overlay", entry._cancel_button.z_index > entry._overlay.z_index
		and entry._cancel_button.visible)
	entry.show_recovery_ui()
	_check("retry above overlay", entry._retry_button.z_index > entry._overlay.z_index
		and entry._retry_button.visible)
	# A second button cannot start while Google is pending.
	entry._on_facebook_pressed()
	entry._on_guest_pressed()
	_check("no second flow while google pending",
		not entry._facebook_pending and _guest_emits == 0)
	entry._set_google_pending(false)
	_check("unlock after google clears",
		not entry._google_button.disabled and not entry._guest_button.disabled
		and not entry._facebook_button.disabled and not entry._overlay.visible)
	# Facebook pending locks Google + Guest too.
	entry._facebook_pending = true
	entry._apply_login_lock()
	_check("facebook pending locks all three",
		entry._google_button.disabled and entry._guest_button.disabled
		and entry._facebook_button.disabled and entry._overlay.visible)
	entry._facebook_pending = false
	entry._apply_login_lock()
	# Guest double-tap emits exactly once and locks.
	entry._on_guest_pressed()
	entry._on_guest_pressed()
	entry._on_google_pressed()
	_check("guest double-tap emits once", _guest_emits == 1, "emits=%d" % _guest_emits)
	_check("guest locks all three + overlay",
		entry._google_button.disabled and entry._guest_button.disabled
		and entry._facebook_button.disabled and entry._overlay.visible)
	await get_tree().create_timer(0.9).timeout # slide-up settles
	var img := get_viewport().get_texture().get_image()
	img.save_png(_outdir + "/login_loading_overlay.png")
	entry.queue_free()
	await get_tree().process_frame

	# --- async HTTP: slow server, frames keep running, cap cuts ---
	var pid := OS.create_process("python3", ["-c",
		"import http.server,time\n"
		+ "class H(http.server.BaseHTTPRequestHandler):\n"
		+ " def do_GET(self):\n  time.sleep(8)\n  self.send_response(200);self.end_headers();self.wfile.write(b'{}')\n"
		+ " def log_message(self,*a): pass\n"
		+ "http.server.HTTPServer(('127.0.0.1',%d),H).serve_forever()" % SLOW_PORT])
	await get_tree().create_timer(0.6).timeout
	var old_url: String = Supabase.base_url
	var old_key: String = Supabase.anon_key
	var old_cfg: bool = Supabase.configured
	Supabase.set_config("http://127.0.0.1:%d" % SLOW_PORT, "testkey")
	var frames_before := _frames
	var t0 := Time.get_ticks_msec()
	var res: Dictionary = await Supabase._http(HTTPClient.METHOD_GET, "/slow",
		{}, false, PackedStringArray(), 2.0)
	var elapsed := float(Time.get_ticks_msec() - t0) / 1000.0
	var frames_during := _frames - frames_before
	_check("slow http timed out at cap", not bool(res.get("ok", true)) and elapsed < 4.0,
		"elapsed=%.2f res=%s" % [elapsed, str(res.get("error", ""))])
	_check("main thread free during http", frames_during > 30,
		"frames=%d elapsed=%.2f" % [frames_during, elapsed])
	Supabase.set_config(old_url, old_key)
	Supabase.configured = old_cfg
	if pid > 0:
		OS.kill(pid)
	_finish()

func _finish() -> void:
	if _had_save:
		var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		if f != null:
			f.store_string(_saved_cfg)
			f.close()
	print("RESULT dec17_performance %d/%d PASS" % [_passed, _passed + _failed])
	get_tree().quit(0 if _failed == 0 else 1)
