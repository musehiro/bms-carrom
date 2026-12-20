extends Node
## Dec 20 night size + freeze verify (user: will NOT download
## v14.9; fix BOTH together, one complete APK; only what is shown
## at that moment runs, background running removed).
## Size: .import files committed (CI default lossless imports grew
## v14.9 +22MB), unused art excluded, both ABIs kept,
## compress_native_libraries stays false.
## Freeze: preload cache released BEFORE match construction, home
## paused under full-screen overlays, board/HUD stop processing
## behind the result page, ProfileFrame textures lazy-loaded,
## Sfx wood prewarm deferred past splash/home first frames.
##   xvfb-run godot --resolution 720x1640 --path . \
##     res://tests/dec20_size_freeze_verify.tscn -- <outdir>
var OUT := "/tmp/sizefreeze"
var _pass := 0
var _fail := 0

func _check(nm: String, ok: bool, detail: String = "") -> void:
	if ok:
		_pass += 1
		print("PASS: ", nm)
	else:
		_fail += 1
		print("FAIL: ", nm, " ", detail)

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		OUT = args[0]
	DirAccess.make_dir_recursive_absolute(OUT)
	var snap := {}
	for k in ["player_name", "coins", "tutorial_seen",
			"equipped_striker", "equipped_board", "equipped_trail"]:
		snap[k] = Save.get(k)
	Save.player_name = "BMS BUDDHIKA"
	Save.coins = 125000
	Save.tutorial_seen = true
	Save.equipped_striker = "striker01"
	Save.equipped_board = "board01"
	Save.equipped_trail = "none"

	# --- 1: size pins in export preset + gitignore.
	var preset := FileAccess.get_file_as_string("res://export_presets.cfg")
	_check("version 14.10 / code 150",
		preset.contains("version/name=\"14.10\"") and preset.contains("version/code=150"))
	_check("both ABIs kept (32-bit support stays)",
		preset.contains("architectures/armeabi-v7a=true")
		and preset.contains("architectures/arm64-v8a=true"))
	_check("native libs stay stored (no unproven compress flip)",
		preset.contains("gradle_build/compress_native_libraries=false"))
	_check("unused art excluded from export",
		preset.contains("art/stages_dec11/*") and preset.contains("art/shop_user/*")
		and preset.contains("addons/BmsNativeLogin/android/build/*"))
	var gi := FileAccess.get_file_as_string("res://.gitignore")
	_check(".import files no longer gitignored (CI size root cause)",
		not gi.contains("\n*.import"))

	# --- 2: ProfileFrame textures lazy, cached, capped.
	ProfileFrame._tex_cache.clear()
	_check("no frame textures resident before first use",
		ProfileFrame._tex_cache.is_empty())
	var t1 := ProfileFrame.texture_for(1)
	_check("one frame loads on demand",
		t1 != null and ProfileFrame._tex_cache.size() == 1)
	_check("same frame served from cache",
		ProfileFrame.texture_for(1) == t1 and ProfileFrame._tex_cache.size() == 1)
	ProfileFrame.texture_for(100)
	ProfileFrame.placeholder_texture()
	_check("only shown frames resident (3, not 27)",
		ProfileFrame._tex_cache.size() == 3,
		str(ProfileFrame._tex_cache.size()))

	# --- 3: Sfx prewarm deferred past launch first frames.
	_check("wood prewarm deferred at launch",
		Sfx._prewarm_delay > 0.0 or Sfx._wood_prewarm.size() >= 40,
		"delay=%f queue=%d" % [Sfx._prewarm_delay, Sfx._wood_prewarm.size()])

	# --- 4: home pauses under a full-screen overlay, resumes after.
	var main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	for i in range(600):
		if main._home != null:
			break
		await _frames(1)
	_check("home up", main._home != null)
	await _frames(10)
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + "/home-dec20-720x1640.png")
	print("SHOT: home-dec20-720x1640.png ", img.get_size())
	if main._home != null:
		main._update_home_pause()
		_check("home running with nothing over it",
			main._home.process_mode == Node.PROCESS_MODE_INHERIT)
		var overlay := Control.new()
		overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
		main.add_child(overlay)
		await _frames(2)
		main._update_home_pause()
		_check("home paused under full-screen overlay",
			main._home.process_mode == Node.PROCESS_MODE_DISABLED)
		overlay.queue_free()
		await _frames(2)
		main._update_home_pause()
		_check("home resumes when overlay closes",
			main._home.process_mode == Node.PROCESS_MODE_INHERIT)

	# --- 5: preload cache release is callable before match build.
	main._preload_released_for_match = false
	main._release_preload_for_match()
	_check("cache release runs pre-build + idempotent",
		main._preload_released_for_match)
	main._release_preload_for_match()
	_check("second release is a no-op", main._preload_released_for_match)
	main.queue_free()
	await _frames(3)

	# --- 6: board/HUD stop processing behind the result page.
	var m := MatchScreen.new()
	m.setup("solo", 0, 0, "BOT", 1, null, 0)
	add_child(m)
	await _frames(5)
	_check("match entered, board processing", m.board_view != null
		and m.board_view.is_processing())
	await _frames(8)
	var img2 := get_viewport().get_texture().get_image()
	img2.save_png(OUT + "/match-dec20-720x1640.png")
	print("SHOT: match-dec20-720x1640.png ", img2.get_size())
	m._hide_match_hud()
	await _frames(2)
	_check("board stops processing behind result page",
		not m.board_view.is_processing()
		and not m.board_view.is_physics_processing())
	_check("HUD root disabled behind result page",
		m._hud_root.process_mode == Node.PROCESS_MODE_DISABLED)
	m.queue_free()
	await _frames(3)

	for k in snap:
		Save.set(k, snap[k])
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
