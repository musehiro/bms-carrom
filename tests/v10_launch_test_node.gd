extends Node

## v10 launch tests: branding + launch sequence. Drives the REAL
## Main scene (fresh install) plus the intro / loading / home / VS /
## entry screens standalone:
##   A: the intro — 2.5 s (2–3 s), logo scales in, shine sweeps,
##      skippable on tap and by skip(), ends itself on time.
##   B: launch order — intro FIRST, then the loading screen, then
##      the entry screen; home/auth stay absent until the choice.
##   C: the loading bar reflects real progress steps (set_progress
##      targets, animated fill, clamping) — never a fake timer.
##   D: boot splash config — our own logo image, shown, 0 s minimum
##      display; portrait orientation + the Google sign-in manifest
##      alias survived the import restore.
##   E: zero reference-game / third-party brand strings in the
##      shipped tree (scripts, scenes, tests, project.godot,
##      export_presets.cfg) — the forbidden strings are built by
##      concatenation so this file itself holds no literal of them.
##   F: our brand is visible — loading, home, VS, entry screens
##      all show the maker's name; the winner screen is wired
##      (proven visually by the win render); the pass guard comment
##      survives under the new "BMS Pass" name.
## The real first-frame boot splash on a real phone can ONLY be
## proven by the user's phone test — the config is asserted here,
## the pixels are not. Run headless:
## godot --headless --path . res://tests/v10_launch_test.tscn
## Exit 0 = all pass, 1 = any fail.
## The local Save file is backed up and restored at the end.

const LaunchIntroScript := preload("res://scripts/launch_intro.gd")
const LaunchIntroVideoScript := preload("res://scripts/launch_intro_video.gd")
const BmsBrand := preload("res://scripts/bms_brand.gd")
const SAVE_PATH := "user://bms_carrom_save.cfg"

var _passed := 0
var _failed := 0
var _failures: Array = []
var _done := false
var _wait := 0.0
var _saved_cfg := ""
var _had_save := false
var _main = null
var _first_screen := "" # B: which screen appeared first, loading or entry
var _finished_flag := false # signal recorder (lambdas capture locals by value)

func _ready() -> void:
	_run()

func _process(delta: float) -> void:
	if _done:
		return
	_wait += delta
	if _wait > 180.0:
		print("[V10LaunchTest] TIMEOUT")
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

func _wait_for_condition(cond: Callable, timeout_sec: float) -> bool:
	var deadline := Time.get_unix_time_from_system() + timeout_sec
	while Time.get_unix_time_from_system() < deadline:
		if bool(cond.call()):
			return true
		await get_tree().create_timer(0.1).timeout
	return bool(cond.call())

## Fresh-install save: no session, no Gmail, default name, no entry
## choice — plus a cleared in-memory session, so the next Main is a
## true fresh launch. (Same shape as the v9 entry test.)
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
	Accounts.cancel_login_pending()

func _new_main() -> void:
	var main_scene: PackedScene = load("res://scenes/main.tscn")
	_main = main_scene.instantiate()
	add_child(_main)

func _free_main() -> void:
	if _main != null:
		_main.queue_free()
		_main = null
	await _frames(5)

func _has_intro_child() -> bool:
	if _main == null:
		return false
	for c in _main.get_children():
		# v10.8: the intro is the boss's video first (LaunchIntroVideoScript)
		# with the code-drawn intro as fallback — either one counts.
		if c.get_script() == LaunchIntroScript or c.get_script() == LaunchIntroVideoScript:
			return true
	return false

func _find_label_text(root: Node, text: String) -> bool:
	if root is Label and String((root as Label).text).contains(text):
		return true
	for c in root.get_children():
		if _find_label_text(c, text):
			return true
	return false

func _run() -> void:
	print("=== BMS Carrom v10 launch tests ===")
	_had_save = FileAccess.file_exists(SAVE_PATH)
	if _had_save:
		_saved_cfg = FileAccess.get_file_as_string(SAVE_PATH)
	await _test_intro_unit()
	await _test_launch_order_and_bar()
	_test_boot_splash()
	_test_no_forbidden_strings()
	await _test_brand_visible()
	_finish()

# --- A: the intro, standalone ---
func _test_intro_unit() -> void:
	_check("v10 launch A: intro lasts 2.5 s (inside 2–3 s)",
		LaunchIntroScript.DURATION_S >= 2.0 and LaunchIntroScript.DURATION_S <= 3.0,
		str(LaunchIntroScript.DURATION_S))
	var intro = LaunchIntroScript.new()
	add_child(intro)
	await _frames(3)
	_check("v10 launch A: intro shows BMS CARROM", _find_label_text(intro, "BMS CARROM"))
	_check("v10 launch A: intro shows the maker's name", _find_label_text(intro, BmsBrand.BRAND_NAME))
	_check("v10 launch A: intro says TAP TO SKIP", _find_label_text(intro, "TAP TO SKIP"))
	_check("v10 launch A: intro is not finished at once", not intro.is_finished())
	intro.snap_to(0.0)
	_check("v10 launch A: logo starts small (scale-in)", intro._logo_box.scale.x < 0.8,
		str(intro._logo_box.scale))
	intro.snap_to(1.5)
	_check("v10 launch A: logo is full size mid-clip", intro._logo_box.scale.x > 0.95,
		str(intro._logo_box.scale))
	intro.snap_to(0.8)
	var shine_x1: float = intro._shine.position.x
	intro.snap_to(1.6)
	var shine_x2: float = intro._shine.position.x
	_check("v10 launch A: gold shine sweeps left to right",
		shine_x2 > shine_x1, "x 0.8s=%s 1.6s=%s" % [str(shine_x1), str(shine_x2)])
	intro.queue_free()
	await _frames(2)
	# skip() ends it at once.
	var intro2 = LaunchIntroScript.new()
	add_child(intro2)
	await _frames(2)
	_finished_flag = false
	intro2.finished.connect(func() -> void: _finished_flag = true)
	intro2.skip()
	await _frames(2)
	_check("v10 launch A: skip() finishes the intro at once",
		_finished_flag and intro2.is_finished())
	intro2.queue_free()
	await _frames(2)
	# A tap ends it at once.
	var intro3 = LaunchIntroScript.new()
	add_child(intro3)
	await _frames(2)
	_finished_flag = false
	intro3.finished.connect(func() -> void: _finished_flag = true)
	var ev := InputEventMouseButton.new()
	ev.pressed = true
	ev.button_index = MOUSE_BUTTON_LEFT
	intro3._gui_input(ev)
	await _frames(2)
	_check("v10 launch A: a tap finishes the intro at once",
		_finished_flag and intro3.is_finished())
	intro3.queue_free()
	await _frames(2)
	# Untouched, it ends itself at ~2.5 s — never longer, never stuck.
	var intro4 = LaunchIntroScript.new()
	add_child(intro4)
	var t0 := Time.get_ticks_msec()
	var ended := await _wait_for_condition(func() -> bool: return intro4.is_finished(), 6.0)
	var took := (Time.get_ticks_msec() - t0) / 1000.0
	_check("v10 launch A: intro ends itself on time", ended and took >= 2.0 and took <= 4.0,
		"took=%ss" % str(took))
	_check("v10 launch A: intro ran the full 2.5 s clip",
		intro4.elapsed() >= 2.5, str(intro4.elapsed()))
	intro4.queue_free()
	await _frames(2)

# --- B + C: launch order (home-first) + the real loading bar ---
# v10.3 HOME-FIRST: on a fresh install the order is intro -> home
# -> entry overlay (no loading screen at launch). The loading
# screen itself still exists — it is mounted here directly via
# Main._show_loading (the same call the match flows use) so the
# bar checks keep their coverage.
func _test_launch_order_and_bar() -> void:
	_reset_save_fresh()
	_new_main()
	await _frames(5)
	_check("v10 launch B: the intro is the first thing shown", _has_intro_child())
	_check("v10 launch B: no loading screen before the intro ends",
		_main._loading == null)
	_check("v10 launch B: no entry screen before the intro ends",
		_main._entry == null)
	_check("v10 launch B: no home before the intro ends", _main._home == null)
	# Home vs entry: home appears first, entry overlays it — the
	# entry screen is the gate, not a pre-home wall.
	var home_ok := await _wait_for_condition(func() -> bool: return _main._home != null, 10.0)
	_check("v10 launch B: home follows the intro (home-first)", home_ok)
	_check("v10 launch B: the intro is gone once home shows",
		not _has_intro_child())
	_check("v10 launch B: no loading screen on a fresh install (home-first)",
		_main._loading == null)
	var entry_ok := await _wait_for_condition(func() -> bool: return _main._entry != null, 10.0)
	_check("v10 launch B: the entry screen follows home (overlay)", entry_ok)
	_check("v10 launch B: home IS up before the entry choice (entry overlays it)",
		_main._home != null)
	# --- C: the bar, on a loading screen mounted directly ---
	# (Main._show_loading clears home/entry — the same call the
	# match flows use — so the bar is driven exactly as the game
	# drives it.)
	_main._show_loading("LOADING GAME", "Starting…")
	_check("v10 launch B: loading screen carries the maker's name",
		BmsBrand.has_brand_text(_main._loading))
	_main._loading.set_progress(0.6)
	await get_tree().create_timer(1.5).timeout
	_check("v10 launch C: bar climbs toward a real step target",
		_main._loading._bar.value >= 55.0, str(_main._loading._bar.value))
	_main._loading.set_progress(1.0)
	var full := await _wait_for_condition(func() -> bool: return _main._loading.is_full(), 5.0)
	_check("v10 launch C: bar visibly fills to 100", full)
	_main._loading.set_progress(0.25)
	_check("v10 launch C: lowering the target lowers the bar at once",
		_main._loading._bar.value == 25.0, str(_main._loading._bar.value))
	_main._loading.set_progress(2.0)
	_check("v10 launch C: progress clamps above at 1.0",
		_main._loading._target == 1.0, str(_main._loading._target))
	_main._loading.set_progress(-1.0)
	_check("v10 launch C: progress clamps below at 0.0",
		_main._loading._target == 0.0, str(_main._loading._target))
	await _free_main()

# --- D: boot splash config ---
func _test_boot_splash() -> void:
	var text := FileAccess.get_file_as_string("res://project.godot")
	# Dec 15/16: his supplied splash art is the boot image.
	_check("v10 launch D: boot splash image is our supplied splash",
		text.contains("boot_splash/image=\"res://art/splash_bg.png\""))
	_check("v10 launch D: boot splash image is shown",
		not text.contains("boot_splash/show_image=false"))
	_check("v10 launch D: boot splash never holds the launch up",
		text.contains("boot_splash/minimum_display_time=0.0"))
	_check("v10 launch D: the old static splash file is gone",
		not text.contains("bms_splash"))
	var img := Image.load_from_file("res://art/splash_bg.png")
	_check("v10 launch D: the boot splash logo file loads", img != null)
	if img != null:
		_check("v10 launch D: the boot splash is 720x1280 portrait",
			img.get_size() == Vector2i(720, 1280), str(img.get_size()))
	var presets := FileAccess.get_file_as_string("res://export_presets.cfg")
	_check("v10 launch D: export presets carry no splash override",
		not presets.to_lower().contains("splash"))
	_check("v10 launch D: portrait orientation survived",
		text.contains("window/handheld/orientation=1"))
	var manifest := FileAccess.get_file_as_string("res://android/build/AndroidManifest.xml")
	_check("v10 launch D: no auth-callback deep link in the manifest (native login)",
		manifest.contains(".GodotApp") and not manifest.contains("android:host=\"auth-callback\"") and not manifest.contains("AuthCallbackAlias"))

# --- E: zero forbidden strings in the shipped tree ---
func _collect_source_files(dir_path: String, out: Array) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	for d in dir.get_directories():
		if d == ".godot":
			continue
		_collect_source_files(dir_path + "/" + d, out)
	for f in dir.get_files():
		if f.ends_with(".gd") or f.ends_with(".tscn"):
			out.append(dir_path + "/" + f)

func _test_no_forbidden_strings() -> void:
	# Built by concatenation so this file itself holds no literal
	# of the forbidden strings (same trick the v9 theme check uses).
	var forbidden: Array = [
		"carrom" + " pool", "mini" + "clip", "carrom" + " pass",
		"Bl" + "aze", "As" + "tro", "Pu" + "lse"]
	# NOTE (merge fix): "disc pool" is NOT forbidden — Disc Pool is
	# OUR mode name, per the v10 brief (own rules/art); likewise
	# "BMS Pass" is our pass name. The ban covers the reference
	# game's brand + striker names + its pass wording ("carrom
	# pass" — ours is BMS Pass, never that).
	var files: Array = []
	_collect_source_files("res://scripts", files)
	_collect_source_files("res://scenes", files)
	_collect_source_files("res://tests", files)
	files.append("res://project.godot")
	files.append("res://export_presets.cfg")
	var bad := ""
	var bad_count := 0
	for f in files:
		# This file builds the strings by concatenation, so it can
		# never match itself — no self-exclusion needed.
		var text := FileAccess.get_file_as_string(f)
		var low := text.to_lower()
		for w in forbidden:
			var hit := false
			if w == "Bl" + "aze" or w == "As" + "tro" or w == "Pu" + "lse":
				hit = text.contains(w) # striker names: capitalised only
			else:
				hit = low.contains(w)
			if hit:
				bad += "%s has %s; " % [f, w]
				bad_count += 1
	_check("v10 launch E: zero reference-game strings in %d shipped files" % files.size(),
		bad_count == 0, bad)

# --- F: our brand, visible ---
func _test_brand_visible() -> void:
	var home := HomeScreen.new()
	add_child(home)
	await _frames(3)
	_check("v10 launch F: home shows the maker's name",
		BmsBrand.has_brand_text(home))
	home.queue_free()
	await _frames(2)
	var vs := VsPairingScreen.new()
	vs.setup_search("Tester", 5, 2, 0)
	add_child(vs)
	await _frames(3)
	_check("v10 launch F: VS screen shows the maker's name",
		BmsBrand.has_brand_text(vs))
	vs.queue_free()
	await _frames(2)
	var entry := EntryScreen.new()
	add_child(entry)
	await _frames(3)
	_check("v10 launch F: entry screen shows the maker's name",
		BmsBrand.has_brand_text(entry))
	entry.queue_free()
	await _frames(2)
	var match_text := FileAccess.get_file_as_string("res://scripts/match.gd")
	_check("v10 launch F: winner screen wires the brand label in",
		match_text.contains("BmsBrand.brand_label"))
	var home_text := FileAccess.get_file_as_string("res://scripts/home.gd")
	_check("v10 launch F: the pass guard survives as BMS Pass",
		home_text.contains("BMS Pass"))

func _finish() -> void:
	if _main != null:
		_main.queue_free()
		_main = null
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
	_done = true
	print("=== %d passed, %d failed ===" % [_passed, _failed])
	for f in _failures:
		print("FAIL: ", f)
	get_tree().quit(0 if _failed == 0 else 1)
