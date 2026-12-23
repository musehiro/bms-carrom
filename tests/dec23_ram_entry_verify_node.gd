extends Node
## Dec 22 v14.23 crash/RAM audit verify: user installed v14.22,
## Gmail login done, pressed 2 Player, game exited completely
## (any entry button would have done the same). Fixes: heavy
## textures ETC2, free-before-build on every entry, staggered
## ads/page preload (never on minimal RAM), no home board pin,
## home reused after entry, menu 30fps on minimal, cached
## ui_slide, avatar cache cap, carousel cache reuse.
## godot --headless --path . res://tests/dec23_ram_entry_verify.tscn
var _pass := 0
var _fail := 0
var _main = null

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

func _read(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	return f.get_as_text() if f != null else ""

func _ready() -> void:
	_run()

func _run() -> void:
	# --- source-level audit fixes ---
	var main_src := _read("res://scripts/main.gd")
	var page_block := main_src.get_slice("const PAGE_PRELOAD", 1).get_slice("]", 0)
	_check("PAGE_PRELOAD no royal dupes", not page_block.contains("royal/card_frame.png") and not page_block.contains("royal/panel_tall.png"))
	_check("PAGE_PRELOAD no striker/puck pins", not page_block.contains("strikers20c") and not page_block.contains("pucks20c"))
	# Dec 23 v14.25 TikTok-style preload supersedes the Dec 22
	# minimal-skip: ads warm on idle menu on every tier (minimal
	# 6 s / other 3 s), page art minimal next-match-only at 10 s.
	_check("ads preload idle-menu all tiers", main_src.contains("6.0 if _ram_tier() == \"minimal\" else 3.0") and not main_src.contains("create_timer(30.0)"))
	_check("page preload idle-menu all tiers", main_src.contains("10.0 if _ram_tier() == \"minimal\" else 5.0") and not main_src.contains("never on minimal-RAM"))
	_check("free-before-build guards >=6", main_src.count("gen != _screen_gen") >= 6, str(main_src.count("gen != _screen_gen")))
	_check("home reused after entry", main_src.contains("home after entry (reused)"))
	_check("no board warm on home", not main_src.contains("also warm THIS player's equipped"))
	_check("matchmaking warms board", main_src.contains("warm the equipped board/striker on loader threads"))
	_check("menu fps cap minimal", main_src.contains("30 if _ram_tier()"))
	_check("memory logging", main_src.contains("func _log_memory"))
	var carousel_src := _read("res://scripts/stage_carousel.gd")
	_check("carousel cache reuse", carousel_src.contains("CACHE_MODE_REUSE)"))
	# --- ETC2 imports ---
	for p in ["res://art/boards20h/board01.jpg.import", "res://art/boards20h/board20.jpg.import",
			"res://art/strikers20c/striker01.png.import", "res://art/royal/card_frame.png.import",
			"res://art/royal/panel_tall.png.import", "res://art/royal/trophy.png.import",
			"res://art/profile_user/back_btn.png.import"]:
		_check("ETC2 " + p.get_file(), _read(p).contains("compress/mode=2"))
	# --- RAM tiers (1GB phone must be minimal) ---
	_check("1GB tier minimal", BoardView.quality_tier_for_ram(1024 * 1024 * 1024) == "minimal")
	_check("2GB tier minimal", BoardView.quality_tier_for_ram(2048 * 1024 * 1024) == "minimal")
	_check("3GB tier low", BoardView.quality_tier_for_ram(3072 * 1024 * 1024) == "low")
	_check("8GB tier full", BoardView.quality_tier_for_ram(8192 * 1024 * 1024) == "full")
	# --- avatar cache cap ---
	for i in range(24):
		AvatarCatalog.texture_at(i % 80)
	_check("avatar cache capped", AvatarCatalog._tex_cache.size() <= 16, str(AvatarCatalog._tex_cache.size()))
	# --- ui_slide cached ---
	Sfx.ui_slide()
	var first = Sfx._ui_slide_stream
	Sfx.ui_slide()
	_check("ui_slide stream cached", first != null and Sfx._ui_slide_stream == first)
	# --- entry flows on the real Main scene ---
	var main_scene: PackedScene = load("res://scenes/main.tscn")
	_main = main_scene.instantiate()
	add_child(_main)
	var deadline := Time.get_ticks_msec() + 20000
	while _main._home == null and Time.get_ticks_msec() < deadline:
		await _frames(5)
	_check("home built", _main._home != null)
	_main._show_stage_carousel("classic")
	await _frames(10)
	var car_found := false
	for c in _main.get_children():
		if c.get_script() != null and String(c.get_script().resource_path).ends_with("stage_carousel.gd"):
			car_found = true
	_check("2P carousel entry builds", car_found)
	_main._show_home()
	await _frames(10)
	_check("back home", _main._home != null)
	_main._start_solo(1)
	await _frames(15)
	_check("BOT solo entry builds match", _main._match != null)
	_main._show_home()
	await _frames(10)
	_main._show_stage_carousel("freestyle")
	await _frames(10)
	car_found = false
	for c in _main.get_children():
		if c.get_script() != null and String(c.get_script().resource_path).ends_with("stage_carousel.gd"):
			car_found = true
	_check("freestyle carousel entry builds", car_found)
	_main._show_home()
	await _frames(10)
	_check("home again, fps sane", _main._home != null and Engine.max_fps >= 30)
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
