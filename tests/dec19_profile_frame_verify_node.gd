extends Node
## Dec 19 (user): Gmail/Google profile photo must sit INSIDE the
## round frame, circular-clipped like the cartoon avatars,
## everywhere (VS / match / home / profile). Fault: the opaque
## square photo drew as a square, corners sticking out past the
## frame hole. Fix is central in RoyalUi.avatar_texture (the one
## texture every screen draws): centre-crop + circular alpha.
## xvfb-run godot --resolution 720x1640 --path . \
##   res://tests/dec19_profile_frame_verify.tscn -- <outdir>
var OUT := "/tmp/profileframe"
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
	await _frames(25)
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + "/" + nm)
	print("SHOT: ", nm, " ", img.get_size())

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		OUT = args[0]
	DirAccess.make_dir_recursive_absolute(OUT)
	_run()

func _write_photo(path: String, w: int, h: int) -> void:
	# Opaque "Gmail photo": bright red everywhere, white centre
	# block, blue left/right bands (centre-crop must drop bands
	# on a wide photo, never stretch them in).
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.9, 0.05, 0.05, 1.0))
	img.fill_rect(Rect2i(0, 0, w / 8, h), Color(0.05, 0.05, 0.9, 1.0))
	img.fill_rect(Rect2i(w - w / 8, 0, w / 8, h), Color(0.05, 0.05, 0.9, 1.0))
	img.fill_rect(Rect2i(w / 2 - w / 8, h / 2 - h / 8, w / 4, h / 4),
		Color.WHITE)
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(img.save_png_to_buffer())
	f.close()

func _run() -> void:
	var had_save := FileAccess.file_exists(Save.SAVE_PATH)
	var saved := PackedByteArray()
	if had_save:
		saved = FileAccess.get_file_as_bytes(Save.SAVE_PATH)
	var had_cache := FileAccess.file_exists(Save.GOOGLE_AVATAR_CACHE)
	var cache_bytes := PackedByteArray()
	if had_cache:
		cache_bytes = FileAccess.get_file_as_bytes(Save.GOOGLE_AVATAR_CACHE)

	# ---- 1 google photo texture: circular, corners transparent
	_write_photo(Save.GOOGLE_AVATAR_CACHE, 400, 400)
	var tex := RoyalUi.avatar_texture("google")
	_check("google photo texture loads", tex != null)
	var img := tex.get_image()
	_check("google texture square, capped 256",
		img.get_width() == img.get_height() and img.get_width() <= 256,
		str(img.get_size()))
	var corners_clear := img.get_pixel(2, 2).a < 0.05 \
		and img.get_pixel(img.get_width() - 3, 2).a < 0.05 \
		and img.get_pixel(2, img.get_height() - 3).a < 0.05 \
		and img.get_pixel(img.get_width() - 3, img.get_height() - 3).a < 0.05
	_check("google photo corners transparent (circular clip)", corners_clear)
	var centre := img.get_pixel(img.get_width() / 2, img.get_height() / 2)
	_check("google photo centre opaque + unshifted (white block)",
		centre.a > 0.95 and centre.r > 0.9 and centre.g > 0.9, str(centre))
	var edge := img.get_pixel(img.get_width() / 2, 4)
	_check("google photo top edge inside circle still photo (red)",
		edge.a > 0.95 and edge.r > 0.7 and edge.b < 0.3, str(edge))
	_check("google texture cached (same object, no re-decode)",
		RoyalUi.avatar_texture("google") == tex)

	# ---- 2 wide uploaded photo: centre-crop, no stretch, circular
	var up_path := "user://uploaded_frame_test.png"
	_write_photo(up_path, 640, 320)
	Save.avatar_upload_path = up_path
	var utex := RoyalUi.avatar_texture("uploaded")
	_check("uploaded photo texture loads", utex != null)
	var uimg := utex.get_image()
	_check("uploaded wide photo centre-cropped square",
		uimg.get_width() == uimg.get_height(), str(uimg.get_size()))
	_check("uploaded corners transparent",
		uimg.get_pixel(2, 2).a < 0.05
		and uimg.get_pixel(uimg.get_width() - 3, uimg.get_height() - 3).a < 0.05)
	# Blue side bands are outside the centre square: mid-left edge
	# of the crop is red photo, not stretched blue.
	var left := uimg.get_pixel(6, uimg.get_height() / 2)
	_check("uploaded centre-crop drops side bands (red, not blue)",
		left.r > 0.7 and left.b < 0.3, str(left))

	# ---- 3 rendered: framed_avatar (home/friends/leaderboard)
	# + VS AvatarView, google photo inside the frame, no square
	Save.player_name = "Bm"
	Save.avatar_url = "https://example.invalid/google-photo.png"
	Save.avatar_id = "google"
	Save.xp = 8 * 500 # Lv9
	Save.world_rank = 0
	Save.save_now()
	var host := Control.new()
	host.set_anchors_preset(Control.PRESET_FULL_RECT)
	host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(host)
	var bg := ColorRect.new()
	bg.color = Color(0.08, 0.05, 0.10)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	host.add_child(bg)
	var title := Label.new()
	title.text = "Gmail photo in frame"
	title.add_theme_font_size_override("font_size", 40)
	title.position = Vector2(60, 60)
	host.add_child(title)
	RoyalUi.framed_avatar(host, Rect2(60, 160, 280, 280), "B", 80,
		Save.level(), 0, "google")
	RoyalUi.framed_avatar(host, Rect2(420, 160, 140, 140), "B", 48,
		Save.level(), 0, "cute_01")
	var vs = preload("res://scripts/vs_pairing.gd").AvatarView.new()
	vs.position = Vector2(60, 540)
	vs.size = Vector2(280, 280)
	host.add_child(vs)
	vs.set_person("Bm", Save.level(), 0, 0, "google")
	RoyalUi.framed_avatar(host, Rect2(420, 540, 200, 200), "B", 64,
		25, 0, "uploaded")
	await _shot("profile-frame-google.png")
	var shot := get_viewport().get_texture().get_image()
	# Corner of the big framed photo square (photo_rect inside the
	# 280 holder): must NOT be photo-red (square corner fault).
	var pr := ProfileFrame.photo_rect(Save.level(), 0, Vector2(280, 280))
	var corner := shot.get_pixel(int(60 + pr.position.x) + 3,
		int(160 + pr.position.y) + 3)
	_check("rendered framed corner is not square photo-red",
		not (corner.r > 0.7 and corner.g < 0.25 and corner.b < 0.25),
		str(corner))
	var mid := shot.get_pixel(int(60 + pr.get_center().x),
		int(160 + pr.get_center().y))
	_check("rendered framed centre is the photo (white block)",
		mid.r > 0.85 and mid.g > 0.85 and mid.b > 0.85, str(mid))
	# VS card photo corner likewise.
	var vpr := ProfileFrame.photo_rect(Save.level(), 0, Vector2(280, 280))
	var vcorner := shot.get_pixel(int(60 + vpr.position.x) + 3,
		int(540 + vpr.position.y) + 3)
	_check("rendered VS corner is not square photo-red",
		not (vcorner.r > 0.7 and vcorner.g < 0.25 and vcorner.b < 0.25),
		str(vcorner))

	# restore save + cache exactly
	DirAccess.remove_absolute(up_path)
	if had_cache:
		var f := FileAccess.open(Save.GOOGLE_AVATAR_CACHE, FileAccess.WRITE)
		f.store_buffer(cache_bytes)
		f.close()
	else:
		DirAccess.remove_absolute(Save.GOOGLE_AVATAR_CACHE)
	if had_save:
		var f := FileAccess.open(Save.SAVE_PATH, FileAccess.WRITE)
		f.store_buffer(saved)
		f.close()
		Save.load_save()
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
