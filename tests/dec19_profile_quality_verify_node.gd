extends Node
## Dec 19 (user screenshot 6571): profile page premium quality.
## The plain BLUE XP bar and squashed plain star he called out
## are replaced: royal ruby/gold animated bar with XP text
## centred inside, faceted gold star medallion (square, level
## centred in the enamel), velvet/gold card plates, his pill
## plates, lossless+mipmapped profile art (sharp text/patterns).
## Photo stays circular inside its frame (profile-frame order).
## xvfb-run godot --resolution 720x1640 --path . \
##   res://tests/dec19_profile_quality_verify.tscn -- <outdir>
var OUT := "/tmp/profilequality"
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

func _find(root: Node, nm: String) -> Node:
	if root.name == nm:
		return root
	for c in root.get_children():
		var hit := _find(c, nm)
		if hit != null:
			return hit
	return null

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		OUT = args[0]
	DirAccess.make_dir_recursive_absolute(OUT)
	_run()

func _run() -> void:
	var had_save := FileAccess.file_exists(Save.SAVE_PATH)
	var saved := PackedByteArray()
	if had_save:
		saved = FileAccess.get_file_as_bytes(Save.SAVE_PATH)
	Save.player_name = "BM"
	Save.account_id = "91707-sample"
	Save.xp = 1200 # Lv3, 200/500
	Save.coins = 124900
	Save.gems = 25
	Save.matches_played = 12
	Save.matches_won = 7
	Save.win_streak = 3
	Supabase.configured = false
	var stage := Control.new()
	UiKit.full_rect(stage)
	add_child(stage)
	var profile := ProfileScreen.new()
	stage.add_child(profile)
	await _frames(90) # bar fill-in animation settles
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + "/profile_quality.png")
	print("SHOT: ", img.get_size())

	var bar = _find(profile, "ProfileXpBar")
	_check("xp bar exists", bar != null)
	_check("bar frac is real xp", bar != null
		and absf(bar.frac - 0.4) < 0.001, str(bar.frac if bar else -1))
	_check("bar text centred inside", bar != null
		and bar.label_text == "200 / 500 XP",
		String(bar.label_text) if bar else "")
	_check("bar fill animated to frac", bar != null
		and absf(bar._shown - 0.4) < 0.02, str(bar._shown if bar else -1))
	# Rendered pixels: fill is ruby/red, never the old blue.
	if bar != null:
		var bp: Vector2 = bar.global_position + Vector2(
			bar.size.x * 0.18, bar.size.y * 0.55)
		var px := img.get_pixel(int(bp.x), int(bp.y))
		_check("bar fill ruby not blue", px.r > 0.45 and px.b < 0.35,
			str(px))
		var tp: Vector2 = bar.global_position + Vector2(
			bar.size.x * 0.85, bar.size.y * 0.5)
		var tx := img.get_pixel(int(tp.x), int(tp.y))
		_check("bar track burgundy not navy", tx.r > tx.b, str(tx))
	var star = _find(profile, "ProfileLevelStar")
	_check("star exists square", star != null
		and absf(star.size.x - star.size.y) < 1.0
		and star.size.x >= 80.0,
		str(star.size) if star else "")
	_check("star is royal medallion art", star != null
		and star.texture.resource_path.ends_with("xp_star_royal.png"),
		star.texture.resource_path if star and star.texture else "")
	var lvl = _find(profile, "ProfileLevelText")
	_check("level text real + centred on star", lvl != null
		and lvl.text == "3" and star != null
		and lvl.global_position.distance_to(star.global_position) < 2.0
		and lvl.size == star.size,
		(lvl.text + " " + str(lvl.global_position)) if lvl else "")
	if star != null:
		var sp: Vector2 = star.global_position + star.size * Vector2(0.5, 0.16)
		var sx := img.get_pixel(int(sp.x), int(sp.y))
		_check("star point bright gold", sx.r > 0.8 and sx.g > 0.55,
			str(sx))
	# Photo inside frame: FramePhoto present, square, circular tex.
	var photo = _find(profile, "FramePhoto")
	_check("frame photo present square", photo != null
		and absf(photo.size.x - photo.size.y) < 2.0,
		str(photo.size) if photo else "")
	# Cards use the velvet plate, pills his pill plate.
	var card_tex_ok := false
	var pill_tex_ok := false
	var stack: Array = [profile]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		if n is PanelContainer:
			var sb = n.get_theme_stylebox("panel")
			if sb is StyleBoxTexture and sb.texture != null:
				if sb.texture.resource_path.ends_with("card_velvet.png"):
					card_tex_ok = true
				if sb.texture.resource_path.ends_with("window_pill.png"):
					pill_tex_ok = true
	_check("cards velvet/gold plate", card_tex_ok)
	_check("short rows his pill plate", pill_tex_ok)
	# No label text sits outside the 720-wide page.
	var labels_inside := true
	stack = [profile]
	while not stack.is_empty():
		var n2: Node = stack.pop_back()
		stack.append_array(n2.get_children())
		if n2 is Label and n2.is_visible_in_tree() and n2.text != "":
			var r: Rect2 = n2.get_global_rect()
			if r.position.x < 40.0 or r.position.x + r.size.x > 680.0:
				labels_inside = false
				print("  label outside: ", n2.text, " ", r)
	_check("all labels inside frame", labels_inside)
	# Tabs still work.
	profile._set_tab("avatars")
	await _frames(40)
	var img2 := get_viewport().get_texture().get_image()
	img2.save_png(OUT + "/profile_quality_avatars.png")
	_check("avatars tab renders", _find(profile, "AvatarCell_cute_01") != null
		or _find(profile, "AvatarStatus") != null)
	profile._set_tab("info")
	await _frames(20)
	if had_save:
		var f := FileAccess.open(Save.SAVE_PATH, FileAccess.WRITE)
		f.store_buffer(saved)
		f.close()
	print("PROFILE_QUALITY %d/%d" % [_pass, _pass + _fail])
	get_tree().quit()
