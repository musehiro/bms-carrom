extends Node
## Dec 17 UI manager verify (UI spec + Gemini guide): NinePatch
## frames, reusable modal/button, safe area, MSDF Cinzel, gold
## shimmer, tween scale/modulate never size, HUD lossless +
## mipmaps + anisotropic filter, responsive audit.
## Run: xvfb-run godot --resolution 720x1640 --path . \
##   res://tests/dec17_ui_manager_verify.tscn -- <outdir>
## (also 720x1280 short phone)

var OUT := "/tmp/ui_manager"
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

func _shot(nm: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + "/" + nm + ".png")
	print("SHOT: ", nm, " ", img.get_size())

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		OUT = args[0]
	DirAccess.make_dir_recursive_absolute(OUT)
	var vp := get_viewport().get_visible_rect().size
	print("viewport canvas: ", vp)
	await _run(vp)
	print("RESULT: %d/%d PASS, %d FAIL" % [_pass, _pass + _fail, _fail])
	get_tree().quit(1 if _fail > 0 else 0)

func _run(vp: Vector2) -> void:
	# --- safe area pure math ---
	# Notch phone: 1080x2400 window, safe rect inset top 120px,
	# bottom 60px, canvas 720x1600 -> top 80, bottom 40 canvas.
	var ins := UiManager.safe_insets(Vector2(720, 1600),
		Vector2(1080, 2400), Rect2(0, 120, 1080, 2220))
	_check("safe notch top 80", absf(ins.y - 80.0) < 0.5, str(ins))
	_check("safe gesture bottom 40", absf(ins.w - 40.0) < 0.5, str(ins))
	# Desktop/headless: full safe rect -> only 46 top floor.
	var desk := UiManager.safe_insets(Vector2(720, 1280),
		Vector2(720, 1280), Rect2(0, 0, 720, 1280))
	_check("safe desktop floor 46", desk == Vector4(0, 46, 0, 0),
		str(desk))
	# Bogus rect can never eat the canvas.
	var bogus := UiManager.safe_insets(Vector2(720, 1280),
		Vector2(720, 1280), Rect2(700, 1200, 10, 10))
	_check("safe bogus clamped", bogus.x <= 180.0 and bogus.y <= 320.0,
		str(bogus))
	var clamped := UiManager.clamp_modal_size(Vector2(900, 2000),
		Vector2(720, 1600), ins)
	_check("modal clamp inside safe", clamped.x <= 672.0
		and clamped.y <= 1600.0 - 80.0 - 40.0 - 48.0, str(clamped))
	var centre := UiManager.safe_centre(Vector2(720, 1600), ins)
	_check("modal centre in safe area",
		absf(centre.y - (80.0 + 1560.0) * 0.5) < 0.5, str(centre))
	_check("live safe_top >= 46", UiManager.safe_top() >= 46.0,
		str(UiManager.safe_top()))
	_check("royal safe_top >= 46", RoyalUi.safe_top() >= 46.0)

	# --- nine-patch ---
	var sb := UiManager.nine_patch_style(RoyalUi.CARD_FRAME_TEX,
		110.0, 110.0, 30.0)
	_check("ninepatch style margins",
		sb.texture_margin_left == 110.0
		and sb.texture_margin_top == 110.0 and sb.draw_center)
	_check("ninepatch small button refused",
		not UiManager.nine_patch_fits(Vector2(220, 64), 150.0, 90.0))
	_check("ninepatch big panel fits",
		UiManager.nine_patch_fits(Vector2(696, 1000), 36.0, 56.0))
	var page := Control.new()
	page.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(page)
	RoyalUi.page_bg(page)
	var panel := RoyalUi.ornate_panel(page,
		Rect2(12, 170, vp.x - 24, vp.y - 340))
	_check("ornate panel is NinePatchRect",
		panel is NinePatchRect and panel.patch_margin_left == 36
		and panel.patch_margin_top == 56
		and panel.patch_margin_bottom == 50)
	_check("panel HUD filter",
		panel.texture_filter
			== CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC)
	var tall := RoyalUi.card(page, Rect2(60, 240, 300, 460))
	var tall_sb := tall.get_theme_stylebox("panel") as StyleBoxTexture
	_check("tall card nine-patch style",
		tall_sb != null and tall_sb.texture_margin_left == 36.0,
		str(tall_sb.texture_margin_left if tall_sb else -1))
	var small := RoyalUi.card(page, Rect2(400, 240, 260, 90))
	var small_sb := small.get_theme_stylebox("panel") as StyleBoxTexture
	_check("small card full-stretch kept",
		small_sb != null and small_sb.texture_margin_left == 0.0)
	# MSDF Cinzel at several sizes (screenshot evidence).
	var y := 760.0
	for fs in [20, 32, 52]:
		var l := RoyalUi.label("ROYAL CINZEL %d" % fs, fs,
			RoyalUi.GOLD_LIGHT)
		l.position = Vector2(60, y)
		l.size = Vector2(vp.x - 120, fs + 16)
		page.add_child(l)
		y += fs + 26.0
	var gold := UiManager.button("PLAY NOW", "gold", 30)
	gold.position = Vector2(60, y + 10)
	gold.size = Vector2(280, 72)
	page.add_child(gold)
	var red := UiManager.button("CANCEL", "red", 30)
	red.position = Vector2(380, y + 10)
	red.size = Vector2(280, 72)
	page.add_child(red)
	_check("button min touch", gold.custom_minimum_size.y >= 48.0
		and red.custom_minimum_size.y >= 48.0)
	await _frames(4)
	var bad := UiManager.audit_responsive(page, vp)
	_check("responsive audit page fits", bad.is_empty(), str(bad))
	await _shot("ui_manager_page_%dx%d" % [int(vp.x), int(vp.y)])

	# Press pop tweens scale (sample mid-press).
	gold.button_down.emit()
	var min_scale := 1.0
	for i in range(12):
		await get_tree().process_frame
		min_scale = minf(min_scale, gold.scale.x)
	_check("press pop scale tween", min_scale < 0.99,
		str(min_scale))
	gold.button_up.emit()
	await get_tree().create_timer(0.35).timeout
	_check("press pop returns to 1", absf(gold.scale.x - 1.0) < 0.01,
		str(gold.scale))

	# --- reusable modal: safe clamp, shimmer, entrance ---
	var pop := UiManager.modal("UI MANAGER TEST", Vector2(900, 900))
	var box: VBoxContainer = pop["box"]
	box.add_child(UiKit.body_label(
		"Safe-area modal with gold shimmer ribbon, MSDF Cinzel "
		+ "and a scale entrance. Content can never widen it.", 22))
	box.add_child(UiManager.button("CONFIRM", "gold", 28))
	box.add_child(UiManager.button("CANCEL", "red", 28))
	add_child(pop["dim"])
	await _frames(3)
	var win: PanelContainer = pop["win"]
	var wr := win.get_global_rect()
	_check("modal inside viewport",
		wr.position.x >= 0.0 and wr.position.y >= 0.0
		and wr.end.x <= vp.x + 1.0 and wr.end.y <= vp.y + 1.0,
		str(wr))
	_check("modal below safe top", wr.position.y >= 40.0, str(wr))
	_check("modal entrance scale tween running/settled",
		win.scale.x > 0.90 and win.scale.x <= 1.02, str(win.scale))
	var shimmer := _find_shimmer(win)
	_check("gold shimmer band in ribbon", shimmer != null)
	await get_tree().create_timer(0.45).timeout
	_check("modal scale settled 1", absf(win.scale.x - 1.0) < 0.01,
		str(win.scale))
	bad = UiManager.audit_responsive(pop["dim"], vp)
	_check("responsive audit modal fits", bad.is_empty(), str(bad))
	await _shot("ui_manager_modal_%dx%d" % [int(vp.x), int(vp.y)])
	# Shimmer actually sweeps (2.8s rest + 0.9s sweep).
	if shimmer != null:
		var x0: float = shimmer.position.x
		await get_tree().create_timer(3.4).timeout
		_check("gold shimmer sweeps", shimmer.position.x > x0 + 20.0,
			"%f -> %f" % [x0, shimmer.position.x])
		await _shot("ui_manager_shimmer_%dx%d" % [int(vp.x), int(vp.y)])
	(pop["dim"] as Control).queue_free()
	await _frames(2)

	# --- MSDF Cinzel + HUD imports (source of truth on disk) ---
	var font := load("res://art/royal/Cinzel-Bold.ttf") as FontFile
	_check("Cinzel MSDF enabled",
		font != null and font.multichannel_signed_distance_field)
	var imp := FileAccess.get_file_as_string(
		"res://art/royal/Cinzel-Bold.ttf.import")
	_check("Cinzel import MSDF+mipmaps",
		"multichannel_signed_distance_field=true" in imp
		and "generate_mipmaps=true" in imp)
	for path in ["res://art/royal/price_gold.png.import",
			"res://art/royal/card_frame.png.import",
			"res://art/balance_coin.png.import"]:
		var t := FileAccess.get_file_as_string(path)
		_check("HUD lossy q0.92 (v13.5 size) " + path.get_file(),
			"compress/mode=1" in t and "compress/lossy_quality=0.92" in t)
	# Dec 18 graphics quality: hero UI mipmaps ON so the aniso
	# filter HUD nodes request actually works (downscaled art
	# shimmered without them); avatars/frames size_limit 256
	# pays for the mipmap chains. Backgrounds uncapped (were
	# upscaled ~1.6x soft on tall phones).
	for path in ["res://art/frames_dec16/lv1.png.import",
			"res://art/avatars_dec17/avatar_01.png.import"]:
		var t := FileAccess.get_file_as_string(path)
		_check("HUD mipmaps on + size 256 (Dec 18) " + path.get_file(),
			"mipmaps/generate=true" in t
			and "process/size_limit=256" in t)
	for path in ["res://art/royal/trophy.png.import",
			"res://art/royal/stars.png.import",
			"res://art/royal/card_frame.png.import",
			"res://art/royal/panel_tall.png.import"]:
		var t := FileAccess.get_file_as_string(path)
		_check("hero mipmaps on (Dec 18) " + path.get_file(),
			"mipmaps/generate=true" in t
			and "compress/lossy_quality=0.92" in t)
	for path in ["res://art/royal/gameplay_bg.jpg.import",
			"res://art/royal/palace_bg.jpg.import",
			"res://art/bg_home_user.jpg.import"]:
		var t := FileAccess.get_file_as_string(path)
		_check("bg size uncapped (Dec 18) " + path.get_file(),
			"process/size_limit=0" in t)

	# --- tween rule: scale/modulate only, never size ---
	var offenders: Array = []
	var dir := DirAccess.open("res://scripts")
	for f in dir.get_files():
		if not f.ends_with(".gd"):
			continue
		var text := FileAccess.get_file_as_string("res://scripts/" + f)
		for line in text.split("\n"):
			if "tween_property" in line and ("\"size\"" in line
					or "\"custom_minimum_size\"" in line):
				offenders.append(f + ": " + line.strip_edges())
	_check("no size tweens in scripts", offenders.is_empty(),
		str(offenders))

func _find_shimmer(root: Node) -> TextureRect:
	for c in root.get_children(true):
		if c.name == "GoldShimmer":
			return c as TextureRect
		var found := _find_shimmer(c)
		if found != null:
			return found
	return null
