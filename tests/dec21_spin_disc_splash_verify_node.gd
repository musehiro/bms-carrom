extends Node
## Dec 21 v14.11 verify (user: three together, one complete APK):
## (1) SPIN stat works in gameplay, scaled per disc;
## (2) starter disc normal white, Golden Sun bought with earnings;
## (3) no black screen before the splash video, faster entry.
##   xvfb-run godot --resolution 720x1640 --path . \
##     res://tests/dec21_spin_disc_splash_verify.tscn -- <outdir>
var OUT := "/tmp/spindisc"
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
	img.save_png(OUT + "/" + nm)

## Striker fired diagonally at the right cushion; returns its
## velocity just after the bounce (spin decides rebound + kick).
func _wall_bounce(spin: float) -> Vector2:
	var pieces: Array = [CarromPhysics.make_piece("striker",
		Vector2(640, 590))]
	pieces[0]["spin"] = spin
	pieces[0]["vel"] = Vector2(700, 300)
	for i in range(240):
		CarromPhysics.step(pieces, CarromPhysics.FIXED_DT)
		if (pieces[0]["vel"] as Vector2).x < 0.0:
			break
	return pieces[0]["vel"]

## Striker clips a coin off-centre; returns [striker vel, coin vel].
func _coin_clip(spin: float) -> Array:
	var pieces: Array = [
		CarromPhysics.make_piece("striker", Vector2(360, 700)),
		CarromPhysics.make_piece("white", Vector2(378, 640))]
	pieces[0]["spin"] = spin
	pieces[0]["vel"] = Vector2(0, -800)
	for i in range(240):
		CarromPhysics.step(pieces, CarromPhysics.FIXED_DT)
		if (pieces[1]["vel"] as Vector2).length() > 50.0:
			break
	return [pieces[0]["vel"], pieces[1]["vel"]]

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		OUT = args[0]
	DirAccess.make_dir_recursive_absolute(OUT)
	var snap := {}
	for k in ["coins", "equipped_striker", "owned_strikers"]:
		snap[k] = Save.get(k)

	# --- version
	var preset := FileAccess.get_file_as_string("res://export_presets.cfg")
	_check("version 14.11 / code 151",
		preset.contains("version/name=\"14.11\"") and preset.contains("version/code=151"))
	_check("both ABIs kept",
		preset.contains("architectures/armeabi-v7a=true")
		and preset.contains("architectures/arm64-v8a=true"))

	# --- (2) white starter, Golden Sun paid
	var s1 := ShopData.striker20(0)
	var s2 := ShopData.striker20(1)
	var s20 := ShopData.striker20(19)
	_check("starter is Classic White, free",
		String(s1["name"]) == "Classic White" and int(s1["price"]) == 0, str(s1))
	_check("starter weaker in every stat",
		int(s1["force"]) < int(s2["force"]) and int(s1["aim"]) < int(s2["aim"])
		and int(s1["spin"]) < int(s2["spin"]),
		"%s vs %s" % [str(s1), str(s2)])
	_check("Golden Sun is striker02, bought with coins",
		String(s2["name"]) == "Golden Sun" and int(s2["price"]) > 0, str(s2))
	_check("every disc after the starter costs coins",
		range(1, 20).all(func(i): return int(ShopData.striker20(i)["price"]) > 0))
	_check("stats climb to the top disc",
		int(s20["spin"]) == 157 and int(s20["force"]) == 119, str(s20))
	_check("classic fallback is the white starter too",
		String(ShopData.striker_by_id("classic")["name"]) == "Classic White"
		and int(ShopData.striker_by_id("classic")["spin"]) == 80)
	# Starter art is the white pearl disc, slot 2 the gold sun:
	# centre pixels tell them apart (white ~bright, gold ~saturated).
	var t1 := (load("res://art/strikers20c/striker01.png") as Texture2D).get_image()
	t1.decompress()
	var t2 := (load("res://art/strikers20c/striker02.png") as Texture2D).get_image()
	t2.decompress()
	var c1 := t1.get_pixel(t1.get_width() / 2, t1.get_height() / 4)
	var c2 := t2.get_pixel(t2.get_width() / 2, t2.get_height() / 4)
	_check("striker01 art is white, striker02 art is gold",
		c1.r > 0.85 and c1.g > 0.80 and c2.r > c2.b + 0.25,
		"c1=%s c2=%s" % [str(c1), str(c2)])

	# --- (1) SPIN in gameplay, scaled per disc
	_check("spin factors: white 0.80 < Golden Sun 1.03 < top 1.57",
		absf(ShopData.spin_factor("striker01") - 0.80) < 0.001
		and absf(ShopData.spin_factor("striker02") - 1.03) < 0.001
		and absf(ShopData.spin_factor("striker20") - 1.57) < 0.001)
	_check("wall restitution scales with spin, 1.0 = old solver",
		CarromPhysics.wall_restitution(0.80) < CarromPhysics.REST_WALL
		and absf(CarromPhysics.wall_restitution(1.0) - CarromPhysics.REST_WALL) < 0.0001
		and CarromPhysics.wall_restitution(1.57) > CarromPhysics.REST_WALL)
	var bw := _wall_bounce(0.80)
	var bn := _wall_bounce(1.0)
	var bt := _wall_bounce(1.57)
	_check("cushion rebound: white softest, top disc liveliest",
		absf(bw.x) < absf(bn.x) and absf(bn.x) < absf(bt.x),
		"white=%s neutral=%s top=%s" % [str(bw), str(bn), str(bt)])
	_check("cushion tangential kick scales with spin",
		bw.y < bn.y and bn.y < bt.y,
		"white=%s neutral=%s top=%s" % [str(bw), str(bn), str(bt)])
	var cw := _coin_clip(0.80)
	var ct := _coin_clip(1.57)
	_check("coin contact: top disc keeps more sideways speed",
		absf((ct[0] as Vector2).x) > absf((cw[0] as Vector2).x),
		"white striker=%s top striker=%s" % [str(cw[0]), str(ct[0])])
	_check("coin contact: spin throws the coin sideways (top vs white differ)",
		((ct[1] as Vector2) - (cw[1] as Vector2)).length() > 5.0,
		"white coin=%s top coin=%s" % [str(cw[1]), str(ct[1])])
	# Determinism: same spin, same result, bit for bit (online).
	_check("spin physics deterministic",
		_wall_bounce(1.57) == bt and _coin_clip(0.80)[0] == cw[0])
	# Shot message carries spin (both phones replay the same stroke).
	var match_src := FileAccess.get_file_as_string("res://scripts/match.gd")
	_check("shot message carries spin, remote replay reads it",
		match_src.contains("\"spin\": spin_f")
		and match_src.contains("data.get(\"spin\", -1.0)"))
	_check("shooter disc decides force+spin (bot never uses mine)",
		match_src.contains("ShopData.max_speed(shooter_disc)")
		and match_src.contains("ShopData.spin_factor(shooter_disc)"))

	# --- (3) splash: boot poster, not black; faster clip
	var proj := FileAccess.get_file_as_string("res://project.godot")
	_check("boot splash image set", proj.contains("boot_splash/image=\"res://art/splash_bg.png\""))
	var boot := (load("res://art/splash_bg.png") as Texture2D).get_image()
	boot.decompress()
	var bright := 0
	var samples := 0
	for yy in range(0, boot.get_height(), 16):
		for xx in range(0, boot.get_width(), 16):
			samples += 1
			var px := boot.get_pixel(xx, yy)
			if px.r + px.g + px.b > 0.9:
				bright += 1
	_check("boot image is the crown poster, not a black frame",
		float(bright) / float(maxi(samples, 1)) > 0.05,
		"bright %d/%d" % [bright, samples])
	var intro_src := FileAccess.get_file_as_string("res://scripts/launch_intro_video.gd")
	_check("splash watchdog tightened to 4.0 s",
		intro_src.contains("create_timer(4.0)"))
	var vid := load("res://art/splash_crown.ogv") as VideoStream
	_check("splash video loads", vid != null)

	# --- screenshots: equipment strikers (white first, sun paid)
	Save.coins = 500000
	Save.owned_strikers = ["striker01"]
	Save.equipped_striker = "striker01"
	var eq = EquipmentDec12.new()
	add_child(eq)
	await _frames(30)
	await _shot("equipment-strikers-white-first.png")
	eq._striker_modal(ShopData.striker20(0))
	await _frames(30)
	await _shot("modal-classic-white.png")
	for c in eq.get_children():
		if c is ColorRect and c.z_index == 80:
			c.queue_free()
	await _frames(5)
	eq._striker_modal(ShopData.striker20(1))
	await _frames(30)
	await _shot("modal-golden-sun-paid.png")
	eq.queue_free()
	await _frames(5)

	# Splash poster frame as the player first sees it.
	var splash = preload("res://scripts/launch_intro_video.gd").new()
	add_child(splash)
	await _frames(10)
	await _shot("splash-first-frame.png")
	splash.queue_free()

	for k in snap:
		Save.set(k, snap[k])
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
