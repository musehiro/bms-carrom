extends Node
## Dec 16 verify (user): login page built exactly from his supplied
## elements (6356 design; 6357 logo, 6358 google, 6359 guest,
## 6360 facebook, 6361 info) on the palace background, buttons
## work; royal Cinzel 3D gold-bevel text everywhere, no plain.
## xvfb-run godot --resolution 720x1640 --path . \
##   res://tests/dec16_login_font_verify.tscn -- <outdir>
var OUT := "/tmp/login-font"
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
	await _frames(6)
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + "/" + nm)
	print("SHOT: ", nm, " ", img.get_size())

func _find_button(root: Node, text: String) -> Button:
	if root is Button and (root as Button).text == text:
		return root
	for c in root.get_children():
		var found := _find_button(c, text)
		if found != null:
			return found
	return null

func _tex_paths(root: Node, out: Array) -> void:
	if root is TextureRect and (root as TextureRect).texture != null:
		out.append((root as TextureRect).texture.resource_path)
	if root is Button:
		var sb := (root as Button).get_theme_stylebox("normal") as StyleBoxTexture
		if sb != null and sb.texture != null:
			out.append(sb.texture.resource_path)
	for c in root.get_children():
		_tex_paths(c, out)

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		OUT = args[0]
	DirAccess.make_dir_recursive_absolute(OUT)
	Supabase.configured = true
	Supabase.google_enabled = true
	Supabase.facebook_enabled = true
	# --- login page from his elements ---
	var entry := EntryScreen.new()
	add_child(entry)
	await _frames(40) # slide-up/fade settle
	var paths: Array = []
	_tex_paths(entry, paths)
	print("INFO textures: ", paths)
	for want in ["res://art/login_dec16/logo.png",
			"res://art/login_dec16/btn_google.png",
			"res://art/login_dec16/btn_guest.png",
			"res://art/login_dec16/btn_facebook.png",
			"res://art/login_dec16/info.png",
			"res://art/royal/palace_bg.jpg"]:
		_check("login uses " + want.get_file(), paths.has(want))
	var google_btn := _find_button(entry, "Continue with Google")
	var guest_btn := _find_button(entry, "Play as Guest")
	var fb_btn := _find_button(entry, "Continue with Facebook")
	_check("google/guest/facebook buttons present",
		google_btn != null and guest_btn != null and fb_btn != null)
	if google_btn != null and guest_btn != null and fb_btn != null:
		_check("order google < guest < facebook",
			google_btn.get_global_rect().position.y < guest_btn.get_global_rect().position.y
			and guest_btn.get_global_rect().position.y < fb_btn.get_global_rect().position.y)
		_check("buttons enabled", not google_btn.disabled and not guest_btn.disabled
			and not fb_btn.disabled)
		_check("buttons big (element size)",
			google_btn.size.x >= 500.0 and google_btn.size.y >= 100.0,
			str(google_btn.size))
		var vp: Vector2 = get_viewport().get_visible_rect().size
		for b in [google_btn, guest_btn, fb_btn]:
			var r: Rect2 = b.get_global_rect()
			_check("button inside screen: " + b.text,
				r.position.x >= 0.0 and r.position.y >= 0.0
				and r.end.x <= vp.x + 1.0 and r.end.y <= vp.y + 1.0, str(r))
	# guest tap emits
	var guest_hit := [false]
	entry.guest_chosen.connect(func() -> void: guest_hit[0] = true)
	if guest_btn != null:
		guest_btn.pressed.emit()
	_check("guest button works (signal)", guest_hit[0])
	await _shot("login.png")
	entry.queue_free()
	await _frames(3)
	# --- royal font treatment: light, dark, invisible ---
	var light := Label.new()
	light.text = "100,000"
	light.add_theme_font_size_override("font_size", 32)
	light.add_theme_color_override("font_color", RoyalUi.GOLD_LIGHT)
	add_child(light)
	RoyalUi.style_text_node(light)
	_check("gold number: Cinzel", light.get_theme_font("font") == RoyalUi.FONT)
	_check("gold number: carved outline", light.get_theme_constant("outline_size") >= 3)
	_check("gold number: drop shadow", light.get_theme_constant("shadow_offset_y") >= 2
		and light.get_theme_color("font_shadow_color").a > 0.5)
	var dark := Label.new()
	dark.text = "BUY"
	dark.add_theme_color_override("font_color", RoyalUi.DARK_TEXT)
	add_child(dark)
	RoyalUi.style_text_node(dark)
	_check("dark letters: light emboss, no dark outline",
		dark.get_theme_constant("outline_size") == 0
		and dark.get_theme_color("font_shadow_color").get_luminance() > 0.8)
	var plain := Label.new()
	plain.text = "Plain page text 123"
	plain.position = Vector2(60, 200)
	plain.add_theme_font_size_override("font_size", 40)
	plain.add_theme_color_override("font_color", Color.WHITE)
	add_child(plain)
	RoyalUi.apply_cinzel(self)
	_check("plain label restyled royal", plain.get_theme_font("font") == RoyalUi.FONT
		and plain.get_theme_constant("outline_size") >= 3)
	await _shot("font-sample.png")
	print("=== %d passed, %d failed ===" % [_pass, _fail])
	get_tree().quit(0 if _fail == 0 else 1)
