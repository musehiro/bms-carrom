extends Node

## Dec 17, 2026 page/button lag verify (user evening: app
## freezes going to pages, some buttons answer late).
## Root causes pinned here:
##   - Cinzel has no ◉/●/○/▶/◀/★/✓/✕/◆ glyphs, so every
##     price/dots label shaped through the OS system-font
##     fallback (483 ms / 40 labels measured) — bundled
##     SymbolFallback subset now attached to Cinzel;
##   - style_text_node re-applied on every apply_cinzel /
##     animate_in pass (signature skip now);
##   - equipment built all 20 cards synchronously on the tap
##     (chunked now: first rows instant, rest next frames);
##   - nav lock swallowed touches for 300 ms after every
##     screen change (120 ms now — double-tap echo only);
##   - BoardView redrew the full dynamic layer every frame
##     even idle (30 fps idle, full rate moving/aiming);
##   - UI click tones re-synthesized per tap (cached now).
## Run: xvfb-run godot --resolution 720x1640 --path . \
##   res://tests/dec17_page_lag_verify.tscn -- <outdir>

const SAVE_PATH := "user://bms_carrom_save.cfg"
var _passed := 0
var _failed := 0
var _outdir := "/tmp"
var _saved_cfg := ""
var _had_save := false

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_outdir = args[0]
	DirAccess.make_dir_recursive_absolute(_outdir)
	_had_save = FileAccess.file_exists(SAVE_PATH)
	if _had_save:
		_saved_cfg = FileAccess.get_file_as_string(SAVE_PATH)
	get_tree().node_added.connect(RoyalUi.style_text_node)
	PolishFx.install(self)
	_run()

func _check(name: String, ok: bool, detail: String = "") -> void:
	if ok:
		_passed += 1
		print("PASS %s" % name)
	else:
		_failed += 1
		print("FAIL %s %s" % [name, detail])

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame

func _shot(nm: String) -> void:
	await _frames(3)
	var img := get_viewport().get_texture().get_image()
	img.save_png(_outdir + "/" + nm)

func _run() -> void:
	await _frames(2)
	# --- symbol fallback ---
	RoyalUi.ensure_symbol_fallback()
	var font: Font = RoyalUi.FONT
	var glyphs_ok := true
	for ch in ["◉", "●", "○", "▶", "◀", "★", "✓", "✕", "◆", "✦", "♥"]:
		if not font.has_char(ch.unicode_at(0)):
			glyphs_ok = false
	_check("cinzel+symbols has UI glyphs", glyphs_ok)
	_check("symbol fallback attached once",
		(font as FontFile).fallbacks.size() >= 1)
	var host := Control.new()
	host.size = Vector2(720, 400)
	add_child(host)
	# Warm the glyph atlas at this size first (one-time cost,
	# paid at launch by the first screen), then time the batch
	# the way a page open pays it.
	for i in range(5):
		host.add_child(RoyalUi.label("TOTAL POT ◉ 160,000", 34, Color.WHITE))
	await _frames(2)
	var t0 := Time.get_ticks_usec()
	for i in range(40):
		var l := RoyalUi.label("TOTAL POT ◉ 160,000", 34, Color.WHITE)
		host.add_child(l)
	var label_ms := (Time.get_ticks_usec() - t0) / 1000.0
	print("TIMING 40 coin labels ms=%.2f" % label_ms)
	_check("40 coin labels fast (was ~483ms)", label_ms < 150.0,
		"ms=%.1f" % label_ms)
	# --- style signature skip ---
	var sig_l := RoyalUi.label("HELLO", 30, RoyalUi.CREAM)
	host.add_child(sig_l)
	await _frames(1)
	var sig1 := String(sig_l.get_meta("royal_style_sig", ""))
	RoyalUi.apply_cinzel(host)
	_check("style signature stored", sig1 != "")
	sig_l.add_theme_color_override("font_color", RoyalUi.DARK_TEXT)
	RoyalUi.style_text_node(sig_l)
	_check("colour change restyles",
		String(sig_l.get_meta("royal_style_sig", "")) != sig1)
	host.queue_free()
	await _frames(2)
	# --- nav lock ---
	var main_src := FileAccess.get_file_as_string("res://scripts/main.gd")
	_check("nav lock 120ms", main_src.contains("const NAV_LOCK_MS := 120")
		and main_src.contains("Time.get_ticks_msec() + NAV_LOCK_MS"))
	_check("page art threaded preload wired",
		main_src.contains("PAGE_PRELOAD") and main_src.contains("_preload.request(PAGE_PRELOAD)"))
	# --- physics catch-up cap (verify, already landed) ---
	_check("physics 120 ticks",
		int(ProjectSettings.get_setting("physics/common/physics_ticks_per_second")) == 120)
	_check("physics steps capped",
		int(ProjectSettings.get_setting("physics/common/max_physics_steps_per_frame")) == 8)
	# --- stage carousel warm build (was ~1700ms) ---
	var warm := StageCarousel.new()
	add_child(warm)
	await _frames(3)
	remove_child(warm)
	warm.queue_free()
	await _frames(2)
	t0 = Time.get_ticks_usec()
	var stage := StageCarousel.new()
	add_child(stage)
	var stage_ms := (Time.get_ticks_usec() - t0) / 1000.0
	print("TIMING stage carousel warm build ms=%.2f" % stage_ms)
	_check("stage carousel warm build fast", stage_ms < 400.0,
		"ms=%.1f" % stage_ms)
	await _shot("stage_carousel.png")
	remove_child(stage)
	stage.queue_free()
	await _frames(2)
	# --- equipment chunked build ---
	t0 = Time.get_ticks_usec()
	var eq := EquipmentDec12.new()
	add_child(eq)
	var eq_ms := (Time.get_ticks_usec() - t0) / 1000.0
	print("TIMING equipment first-frame build ms=%.2f" % eq_ms)
	_check("equipment first frame fast", eq_ms < 250.0, "ms=%.1f" % eq_ms)
	var cards_now := _count_cards(eq)
	_check("equipment first chunk only", cards_now <= 6,
		"cards=%d" % cards_now)
	await _frames(6)
	_check("equipment all 20 cards after frames",
		_count_cards(eq) == 20, "cards=%d" % _count_cards(eq))
	await _shot("equipment.png")
	# Tab switch cancels pending chunks: powers, then boards.
	eq.tab = 3
	eq._rebuild()
	await _frames(3)
	eq.tab = 1
	eq._rebuild()
	await _frames(6)
	_check("equipment tab switch rebuilds 20",
		_count_cards(eq) == 20, "cards=%d" % _count_cards(eq))
	remove_child(eq)
	eq.queue_free()
	await _frames(2)
	# --- shop warm build + shot ---
	var shop = preload("res://scripts/shop_dec12.gd").new()
	shop.start_tab = "currency"
	add_child(shop)
	await _frames(3)
	await _shot("shop.png")
	remove_child(shop)
	shop.queue_free()
	await _frames(2)
	# --- board idle throttle ---
	var bv := BoardView.new()
	add_child(bv)
	await _frames(2)
	_check("board idle not full rate", not bv._needs_full_rate_redraw())
	bv.aim_visible = true
	_check("board aiming full rate", bv._needs_full_rate_redraw())
	bv.aim_visible = false
	bv.pieces = [{"kind": "white", "active": true,
		"pos": Vector2(360, 500), "vel": Vector2(300, 0)}]
	_check("board rolling full rate", bv._needs_full_rate_redraw())
	bv.pieces = [{"kind": "white", "active": true,
		"pos": Vector2(360, 500), "vel": Vector2.ZERO}]
	bv._idle_redraw_accum = 0.0
	bv._process(0.01)
	var accum_grew := bv._idle_redraw_accum > 0.0
	bv._process(0.03)
	_check("board idle redraw throttled ~30fps",
		accum_grew and bv._idle_redraw_accum == 0.0)
	remove_child(bv)
	bv.queue_free()
	await _frames(2)
	# --- sfx tone cache ---
	var sfx = get_node_or_null("/root/Sfx")
	if sfx != null:
		var a = sfx._ui_tone("click", 1400.0, 0.045, 130.0, 0.25)
		var b = sfx._ui_tone("click", 1400.0, 0.045, 130.0, 0.25)
		_check("ui click tone cached", a == b)
	else:
		_check("ui click tone cached", false, "no Sfx autoload")
	_finish()

func _count_cards(eq: Node) -> int:
	# Card holders are the GridContainer's children.
	var found := [0]
	_find_grid(eq, found)
	return found[0]

func _find_grid(n: Node, found: Array) -> void:
	if n is GridContainer:
		found[0] = n.get_child_count()
	for c in n.get_children():
		_find_grid(c, found)

func _finish() -> void:
	if _had_save:
		var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		if f != null:
			f.store_string(_saved_cfg)
			f.close()
	print("RESULT dec17_page_lag %d/%d PASS" % [_passed, _passed + _failed])
	get_tree().quit(0 if _failed == 0 else 1)
