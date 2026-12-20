extends Node
## Dec 17 night verify (user, screenshot 5917): arrow max is a
## normal FIXED distance; near target shorter, far longer,
## adjusting slowly. Dec 18 spec: beginner 5 dots fixed,
## level adds nothing, paid discs gradually more dots;
## every bought disc has its own aim style /
## length / angle features. Screenshots near/far, levels,
## discs. NO APK in this job (APK after).
## xvfb-run godot --resolution 720x1640 --path . \
##   res://tests/dec17_aim_level_disc_verify.tscn -- <outdir>
var OUT := "/tmp/aimleveldisc"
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

func _shot(nm: String, wait: int = 10) -> void:
	await _frames(wait)
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + "/" + nm)
	print("SHOT: ", nm, " ", img.get_size())

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		OUT = args[0]
	DirAccess.make_dir_recursive_absolute(OUT)
	var snap := {}
	for k in ["player_name", "xp", "coins", "tutorial_seen",
			"world_rank", "matches_played", "equipped_striker",
			"equipped_trail"]:
		snap[k] = Save.get(k)
	Save.player_name = "Buddhika"
	Save.xp = 0
	Save.coins = 125000
	Save.tutorial_seen = true
	Save.world_rank = 0
	Save.equipped_striker = "striker01"
	Save.equipped_trail = "none"

	# Fixed normal max: far coin, full pull, level 1 free disc
	# stops at the fixed max, nowhere near the coin.
	var far := BoardView.aim_pull_geometry(1.0, 600.0)
	_check("arrow max normal fixed, far coin not reached",
		absf(BoardView.aim_max_len(1) - 113.0) < 0.01
		and float(far["tip_dist"]) <= 113.0
		and float(far["tip_dist"]) > 105.0
		and int(far["dots_visible"]) == 5
		and float(far["guide_len"]) <= 260.0, str(far))
	# Near shorter, far longer, adjusting SLOWLY: doubling
	# distance past mid-board adds only a few px.
	var near := BoardView.aim_pull_geometry(1.0, 125.0)
	var mid := BoardView.aim_pull_geometry(1.0, 260.0)
	var far2 := BoardView.aim_pull_geometry(1.0, 520.0)
	_check("pressure-only: near/mid/far guide identical (Dec19 night)",
		float(near["guide_end"]) == float(mid["guide_end"])
		and float(mid["guide_end"]) == float(far2["guide_end"])
		and float(near["tip_dist"]) == float(far2["tip_dist"]),
		"near=%s mid=%s far=%s" % [near["tip_dist"],
			mid["tip_dist"], far2["tip_dist"]])
	# Slow temporal adjustment: one step moves <=4px.
	var step := BoardView.aim_slow_adjust(90.0, 128.0)
	_check("drawn length adjusts slowly, no jump",
		step > 90.0 and step <= 94.0
		and BoardView.aim_slow_adjust(-1.0, 128.0) == 128.0)
	# Dec 18: dot count fixed for the disc at every pull;
	# pull power lengthens arrow + whole guide instead.
	var d_small := BoardView.aim_pull_geometry(0.15, 400.0)
	var d_full := BoardView.aim_pull_geometry(1.0, 400.0)
	_check("5 dots fixed, arrow+guide grow with pull (Dec19 night)",
		int(d_small["dots_visible"]) == 5
		and float(d_full["tip_dist"]) > float(d_small["tip_dist"]) + 40.0
		and float(d_full["guide_len"]) <= 260.0
		and int(near["dots_visible"]) >= 1,
		"small=%s full=%s near=%s" % [d_small, d_full, near])
	# Dec 18: levelling up adds NOTHING (no dots, no length).
	_check("level up adds no length and no dots",
		BoardView.aim_max_len(2) == BoardView.aim_max_len(1)
		and BoardView.aim_max_len(600) == BoardView.aim_max_len(1)
		and int(BoardView.aim_pull_geometry(1.0, 600.0, 600)["dots_visible"]) == 5)
	# Every bought disc: unique profile (style, length, head,
	# shaft, dots, angle tier/lengths), length grows with disc.
	var seen := {}
	var unique_ok := true
	var len_ok := true
	var prev_bonus := -1.0
	for i in range(20):
		var id := "striker%02d" % (i + 1)
		var pr := BoardView.aim_profile(id)
		var key := "%s|%.2f|%d|%.1f|%.1f|%.1f|%.2f|%.2f|%d|%.0f" % [
			pr["style"], pr["length_bonus"], pr["head_shape"],
			pr["head_len"], pr["head_half"], pr["shaft_w"],
			pr["dot_spacing"], pr["dot_r"], pr["angle_tier"],
			pr["coin_path_len"]]
		if seen.has(key):
			unique_ok = false
		seen[key] = true
		if float(pr["length_bonus"]) <= prev_bonus and i > 0:
			len_ok = false
		prev_bonus = float(pr["length_bonus"])
	_check("all 20 discs unique aim style/length/angles", unique_ok)
	_check("bought disc length bonus grows per disc", len_ok
		and BoardView.aim_max_len(1, "striker20")
			> BoardView.aim_max_len(1, "striker02") + 20.0)
	_check("angle tiers grow: free none, bought coin..pocket",
		int(BoardView.aim_profile("striker01")["angle_tier"]) == 0
		and int(BoardView.aim_profile("striker02")["angle_tier"]) == 1
		and int(BoardView.aim_profile("striker08")["angle_tier"]) == 2
		and int(BoardView.aim_profile("striker14")["angle_tier"]) == 3
		and int(BoardView.aim_profile("striker20")["angle_tier"]) == 4)

	var BotId = preload("res://scripts/bot_identity.gd")
	var identity: Dictionary = BotId.make_with_index(3, 5, 4 * 500)
	var m := MatchScreen.new()
	m.setup("tour", int(identity["difficulty"]), 1, String(identity["name"]),
		int(identity["level"]), null, 0, 5000, 5000, false, false,
		"classic", identity)
	m.pot_from_pairing = 10000
	m.opponent_is_matchmaking_bot = true
	add_child(m)
	await _frames(25)
	m.turn_time_left = 999.0
	await _frames(240)
	var bv: BoardView = m.board_view
	var sp: Vector2 = m._striker["pos"]

	# Screenshots: level 1 free disc full pull (near cluster),
	# level 21, then bought discs of each angle tier.
	var specs := [
		[0, "striker01", "aim-lv1-free-full.png"],
		[20 * 500, "striker01", "aim-lv21-free-full.png", Vector2(-190, 190)],
		[0, "striker02", "aim-disc02-pearl.png"],
		[0, "striker08", "aim-disc08-crystal.png"],
		[0, "striker14", "aim-disc14-dragon.png"],
		[0, "striker20", "aim-disc20-fleur.png"],
		[0, "striker01", "aim-far-target.png", Vector2(-190, 190)],
		[0, "striker20", "aim-far-disc20.png", Vector2(-190, 190)],
	]
	for spec in specs:
		Save.xp = int(spec[0])
		bv.striker_id = String(spec[1])
		bv._aim_max_smooth = -1.0
		m._dragging = true
		m._drag_mode = "aim"
		var drag: Vector2 = spec[3] if spec.size() > 3 else Vector2(0, 280)
		m._handle_drag(sp + drag)
		await _frames(14)
		_check("aiming on %s" % spec[2], bv.aim_visible)
		await _shot(String(spec[2]), 4)

	# Pixel proof: white dots past the arrow, level 1 free.
	Save.xp = 0
	bv.striker_id = "striker01"
	bv._aim_max_smooth = -1.0
	m._handle_drag(sp + Vector2(0, 42)) # small pull: dots have room
	await _frames(14)
	var img := get_viewport().get_texture().get_image()
	var vp := get_viewport().get_visible_rect().size
	var f := float(img.get_width()) / vp.x
	var pred := BoardView.predict_hit(sp, Vector2.UP, bv.pieces, 900.0)
	var hit_d: float = sp.distance_to(pred["hit_pos"])
	var geo := BoardView.aim_pull_geometry(bv.aim_power, hit_d, 1, "striker01")
	var white_hits := 0
	var sampled := 0
	var d := float(geo["tip_dist"]) + 12.0
	while d < hit_d - 4.0:
		for off in range(-4, 5):
			var p: Vector2 = (bv.get_global_transform()
				* (sp + Vector2(off, -d))) * f
			if p.x < 0 or p.y < 0 or p.x >= img.get_width() \
					or p.y >= img.get_height():
				continue
			var px := img.get_pixel(int(p.x), int(p.y))
			if px.r > 0.80 and px.g > 0.80 and px.b > 0.80:
				white_hits += 1
				break
		sampled += 1
		d += 3.0
	print("PIXEL hit_d=", hit_d, " tip=", geo["tip_dist"],
		" dots=", geo["dots_len"], " white=", white_hits, "/", sampled)
	_check("white dots past arrow visible on screen",
		sampled >= 5 and white_hits >= 3,
		"white=%d sampled=%d" % [white_hits, sampled])

	m.queue_free()
	await _frames(3)
	for k in snap:
		Save.set(k, snap[k])
	Save.save()
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
