extends Node

## Dec 21, 2026 Gmail-exit + power verify (v14.13 phone: register
## -> Gmail button -> bottom sheet appeared -> game exited
## completely; user: game runs too much, phone killed it, draws
## lots of power). Desktop proof only — the real sheet + whether
## the phone still kills the game can only be proven on
## Buddhika's phone in the v14.14 APK.
## Run: xvfb-run godot --resolution 720x1640 --path . \
##   res://tests/dec21_gmail_exit_power_verify.tscn

var _passed := 0
var _failed := 0

class SheetPlugin:
	extends RefCounted
	signal googleSucceeded(id_token: String, email: String, display_name: String)
	signal googleFailed(message: String)
	signal googleCancelled
	signal facebookSucceeded(access_token: String, user_id: String)
	signal facebookFailed(message: String)
	signal facebookCancelled
	var fps_at_google_call := -1
	var low_at_google_call := false
	func googleSignIn(_id: String, _nonce: String) -> void:
		# Record the power state at the exact moment the sheet
		# would open, then answer like a picked account.
		fps_at_google_call = Engine.max_fps
		low_at_google_call = OS.low_processor_usage_mode
		googleSucceeded.emit("tok", "a@b.c", "A")
	func cancelGoogle() -> void:
		pass
	func facebookSignIn(_app: String, _tok: String) -> void:
		facebookSucceeded.emit("ftok", "fb1")
	func cancelFacebook() -> void:
		pass

func _check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		_passed += 1
		print("PASS: ", name)
	else:
		_failed += 1
		print("FAIL: ", name, (" — " + detail if detail != "" else ""))

func _src(path: String) -> String:
	return FileAccess.get_file_as_string(path)

func _ready() -> void:
	_run()

func _run() -> void:
	# ---- FPS cap in project settings ----
	_check("power: project max_fps is 60",
		int(ProjectSettings.get_setting("application/run/max_fps", 0)) == 60,
		str(ProjectSettings.get_setting("application/run/max_fps", 0)))

	# ---- Governor: sheet + unfocused caps, restore ----
	var nl = load("res://scripts/native_login.gd")
	nl.set_sheet_active(false)
	nl.set_unfocused(false)
	_check("power: normal cap 60 fps", Engine.max_fps == 60, str(Engine.max_fps))
	_check("power: low-processor off normally", not OS.low_processor_usage_mode)
	nl.set_sheet_active(true)
	_check("power: sheet cap 15 fps", Engine.max_fps == 15, str(Engine.max_fps))
	_check("power: low-processor on during sheet", OS.low_processor_usage_mode)
	nl.set_sheet_active(false)
	_check("power: restored to 60 after sheet", Engine.max_fps == 60, str(Engine.max_fps))
	nl.set_unfocused(true)
	_check("power: unfocused cap 15 fps", Engine.max_fps == 15, str(Engine.max_fps))
	nl.set_unfocused(false)
	_check("power: focus back restores 60", Engine.max_fps == 60, str(Engine.max_fps))

	# ---- Mock Google run: capped AT the sheet call, restored after ----
	var wrapper = nl.new()
	add_child(wrapper)
	var mock := SheetPlugin.new()
	wrapper.set_test_plugin(mock)
	var res: Dictionary = await wrapper.google_sign_in("web-client-id", "noncehash")
	_check("gmail: mock sign-in ok", bool(res.get("ok", false)), str(res))
	_check("gmail: capped 15 fps when sheet opens",
		mock.fps_at_google_call == 15, str(mock.fps_at_google_call))
	_check("gmail: low-processor when sheet opens", mock.low_at_google_call)
	_check("gmail: 60 fps restored after sheet answers",
		Engine.max_fps == 60, str(Engine.max_fps))
	_check("gmail: low-processor off after sheet",
		not OS.low_processor_usage_mode)

	# ---- Entry screen: no home preload, idle costs nothing ----
	var entry_src := _src("res://scripts/entry_screen.gd")
	_check("entry: no HOME_PRELOAD request",
		not entry_src.contains("_preload.request(HOME_PRELOAD)"))
	_check("entry: idle _process off", entry_src.contains("set_process(false)"))
	_check("entry: spinner tween pauses when overlay hidden",
		entry_src.contains("_spinner_tween.pause()"))

	# ---- Main: home hidden under entry, ads/page preload deferred,
	#      preload cache released during login, focus governor ----
	var main_src := _src("res://scripts/main.gd")
	_check("main: home hidden when entry shows",
		main_src.contains("_home.visible = false"))
	_check("main: home restored when entry dismisses",
		main_src.contains("_home.visible = true"))
	_check("main: ads preload waits while entry up",
		main_src.contains("func _schedule_ads_preload()")
		and main_src.contains("if _entry != null:\n\t\t\t_schedule_ads_preload()"))
	_check("main: page preload waits while entry up",
		main_src.contains("func _schedule_page_preload(home_ref: Control)"))
	_check("main: preload cache released during login sheet",
		main_src.contains("_preload.release_except([])"))
	_check("main: focus loss caps rendering",
		main_src.contains("NOTIFICATION_APPLICATION_FOCUS_OUT")
		and main_src.contains("set_unfocused(true)"))
	_check("main: tap clears stale unfocused cap",
		main_src.contains("set_unfocused(false)"))

	# ---- Java plugin: Throwable can never kill the game ----
	var java_src := _src("res://addons/BmsNativeLogin/android/src/main/java/org/musehiro/carrom/nativelogin/BmsNativeLogin.java")
	_check("java: Throwable guards present",
		java_src.count("catch (Throwable") >= 5,
		str(java_src.count("catch (Throwable")))
	_check("java: no bare catch (Exception left",
		not java_src.contains("catch (Exception"))
	_check("java: bottom sheet option kept",
		java_src.contains("GetGoogleIdOption")
		and java_src.contains("setFilterByAuthorizedAccounts(false)")
		and java_src.contains("setAutoSelectEnabled(false)"))
	_check("java: explicit chooser fallback kept",
		java_src.contains("GetSignInWithGoogleOption"))

	# ---- Version bump ----
	var preset := _src("res://export_presets.cfg")
	_check("version: 14.14 / code 154",
		preset.contains('version/name="14.14"')
		and preset.contains("version/code=154"))

	# ---- Guest still works from the entry screen ----
	var entry = load("res://scripts/entry_screen.gd").new()
	add_child(entry)
	await get_tree().process_frame
	await get_tree().process_frame
	var guest_fired := [false]
	entry.guest_chosen.connect(func() -> void: guest_fired[0] = true)
	entry._on_guest_pressed()
	_check("guest: tap emits guest_chosen", guest_fired[0])
	_check("guest: buttons lock after tap", entry._guest_button.disabled)
	entry.queue_free()

	print("dec21_gmail_exit_power: %d passed, %d failed" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)
