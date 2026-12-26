extends Node
## Dec 22 verify (user video 07:49 + screenshots 09:17-09:19):
## (1) RED ONLY ON ACTUAL OVERLAP — striker overlapping a
## piece even slightly (centre dist < 22+16=38) = red ring,
## no shot; near with any clear gap (incl. exactly touching
## at 38.0 and the old v14.19 margin zone 38-44) = no red,
## shot allowed, every side; bot never chooses an overlap
## spot and is not blocked by a merely-near piece;
## (2) sounds match his sample: slide = quiet bright wooden
## scrape only while moving, volume/pitch follow speed,
## stops when the slider stops; wooden hits bright tak,
## force-scaled; (3) free starter plain (v14.19 kept).
## xvfb-run godot --resolution 720x1280 --path . \
##   res://tests/dec22_block_sound_starter_verify.tscn -- <outdir>
var OUT := "/tmp/blockstarter"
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
	await _frames(4)
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + "/" + nm)
	print("SHOT: ", nm, " ", img.get_size())

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		OUT = args[0]
	DirAccess.make_dir_recursive_absolute(OUT)
	_run()

func _run() -> void:
	seed(20261222)
	# --- (1) placement block, every side (2P + 4P seats) ---
	for pc in [2, 4]:
		for seat in range(pc):
			var base := CarromPhysics.baseline_pos(seat, pc)
			var axis := CarromPhysics.baseline_axis(seat, pc)
			var along := Vector2.RIGHT if axis == "x" else Vector2.DOWN
			var near := [CarromPhysics.make_piece("black",
				base + along * 30.0),
				CarromPhysics.make_piece("striker", base)]
			_check("blocked seat %d pc %d (overlap)" % [seat, pc],
				CarromPhysics.placement_blocked(near, base))
			var clear := [CarromPhysics.make_piece("black",
				base + along * 90.0),
				CarromPhysics.make_piece("striker", base)]
			_check("clear seat %d pc %d" % [seat, pc],
				not CarromPhysics.placement_blocked(clear, base))
			var fixed := CarromPhysics.nearest_clear_baseline_pos(
				near, base, axis)
			_check("nearest clear seat %d pc %d" % [seat, pc],
				not CarromPhysics.placement_blocked(near, fixed)
				and fixed != base)
	# Overlap boundary: radii 22+16 = 38 centre distance.
	# Slight overlap blocks; exactly touching and any clear
	# gap (incl. old margin zone) never blocks.
	var b0 := CarromPhysics.baseline_pos(0, 2)
	for d in [20.0, 30.0, 37.0, 37.9]:
		var ps := [CarromPhysics.make_piece("queen",
			b0 + Vector2(d, 0))]
		_check("overlap blocked at centre dist %.1f" % d,
			CarromPhysics.placement_blocked(ps, b0))
	for d in [38.0, 38.5, 39.0, 41.0, 44.0, 60.0]:
		var ps2 := [CarromPhysics.make_piece("white",
			b0 + Vector2(d, 0))]
		_check("clear gap NOT blocked at centre dist %.1f" % d,
			not CarromPhysics.placement_blocked(ps2, b0))
	var gone := CarromPhysics.make_piece("black", b0)
	gone["active"] = false
	_check("pocketed piece never blocks",
		not CarromPhysics.placement_blocked([gone], b0))

	# --- bot never chooses a blocked spot ---
	# Top baseline crowded with pieces; only gaps are clear.
	var bot_ok := true
	var bot_detail := ""
	for rep in range(40):
		var pieces: Array = []
		for i in range(4):
			pieces.append(CarromPhysics.make_piece("black",
				Vector2(190.0 + float(i) * 100.0,
					CarromPhysics.baseline_y(1))))
		pieces.append(CarromPhysics.make_piece("black",
			Vector2(360, 560)))
		pieces.append(CarromPhysics.make_piece("white",
			Vector2(200, 700)))
		var q := CarromPhysics.make_piece("queen", Vector2(600, 850))
		q["active"] = false
		pieces.append(q)
		pieces.append(CarromPhysics.make_piece("striker",
			Vector2(360, CarromPhysics.baseline_y(1))))
		var state := CarromRules.fresh_state(1)
		(state["pocketed"] as Array)[1] = 2
		state["queen"] = "covered"
		state["queen_owner"] = 1
		var mode := rep % 3
		if mode == 1:
			state = CarromRules.fresh_state(1, 2, "freestyle")
		elif mode == 2:
			state = CarromRules.fresh_state(1, 4)
		var shot := CarromAI.choose_shot(pieces, "black",
			rep % 6, state, rep == 0, 1, 10, 5, false)
		var spot := Vector2(float(shot["striker_x"]),
			CarromPhysics.baseline_y(1))
		if CarromPhysics.placement_blocked(pieces, spot):
			bot_ok = false
			bot_detail = "rep %d spot %s" % [rep, spot]
			break
	_check("bot shot spot never blocked (40 boards/modes)",
		bot_ok, bot_detail)

	# --- (2) slide rub: only while moving, volume follows ---
	# Dec 22 Gemini: mute under 15 px/s.
	_check("slide silent at rest / creep",
		not Sfx.slide_should_play(0.0)
		and not Sfx.slide_should_play(14.0)
		and Sfx.slide_should_play(120.0))
	_check("slide volume+pitch follow speed",
		Sfx.slide_volume_db(80.0) < Sfx.slide_volume_db(300.0)
		and Sfx.slide_volume_db(300.0) < Sfx.slide_volume_db(700.0)
		and Sfx.slide_pitch(80.0) < Sfx.slide_pitch(700.0))
	# Dec 26 (user): travelling-disc "so" too loud — cut to
	# -50..-22 dB, pitch top 1.10, LP top 3000 Hz.
	_check("slide volume -50..-22, quiet at placement speed",
		Sfx.slide_volume_db(15.0) <= -49.0
		and Sfx.slide_volume_db(700.0) <= -38.0
		and Sfx.slide_volume_db(1400.0) <= -21.5
		and Sfx.slide_volume_db(1400.0) >= -22.5
		and Sfx.slide_pitch(15.0) <= 0.73
		and Sfx.slide_pitch(1400.0) <= 1.11
		and Sfx.slide_lp_hz(15.0) <= 950.0
		and Sfx.slide_lp_hz(1400.0) <= 3050.0)
	var slide: AudioStreamWAV = Sfx.make_slide_stream()
	slide.save_to_wav(OUT + "/slide.wav")
	_check("slide stream loops cleanly (wood rub, no click end)",
		slide.loop_mode == AudioStreamWAV.LOOP_FORWARD
		and slide.loop_end > slide.loop_begin
		and slide.data.size() > 40000)
	Sfx.striker_slide_update(0.0)
	_check("slide player stopped at rest",
		not Sfx.is_striker_sliding())
	Sfx.striker_slide_update(320.0)
	_check("slide player plays while moving",
		Sfx.is_striker_sliding())
	Sfx.striker_slide_update(0.0)
	_check("slide player stops when slider stops",
		not Sfx.is_striker_sliding())
	# Wooden hits still force-scaled (real wood, Dec 17 kept).
	_check("wooden hit volume scales with impact",
		Sfx.hit_volume_db("striker", 0.1)
			< Sfx.hit_volume_db("striker", 0.6)
		and Sfx.hit_volume_db("striker", 0.6)
			< Sfx.hit_volume_db("striker", 1.0)
		and Sfx.hit_volume_db("piece", 0.1)
			< Sfx.hit_volume_db("piece", 1.0))

	# --- (3) starter plain, paid keeps effect/power ---
	var free := BoardView.tail_profile("striker01")
	_check("starter tail removed (0 strands/length/sparkles)",
		int(free["strands"]) == 0
		and float(free["base_len"]) == 0.0
		and int(free["sparkles"]) == 0)
	var paid := BoardView.tail_profile("striker10")
	_check("paid disc keeps its tail",
		int(paid["strands"]) >= 1 and float(paid["base_len"]) > 40.0)
	_check("starter aim = 5 dots, paid more",
		int(BoardView.aim_profile("striker01")["dot_count"]) == 5
		and int(BoardView.aim_profile("striker10")["dot_count"]) > 5)
	_check("starter no force/spin boost (baseline only)",
		ShopData.max_speed("striker01") <= CarromPhysics.MAX_SPEED
		and ShopData.spin_factor("striker01") <= 1.0
		and CarromPhysics.wall_restitution(
			ShopData.spin_factor("striker01"))
			<= CarromPhysics.REST_WALL)
	_check("paid disc keeps scaled force/spin",
		ShopData.max_speed("striker20") > CarromPhysics.MAX_SPEED
		and ShopData.spin_factor("striker20") > 1.0
		and CarromPhysics.wall_restitution(
			ShopData.spin_factor("striker20"))
			> CarromPhysics.REST_WALL)
	_check("starter price 0 / classic is starter too",
		int(ShopData.striker_by_id("striker01")["price"]) == 0
		and int(BoardView.tail_profile("classic")["strands"]) == 0)

	# --- live board screenshots FIRST ---
	# (a) near piece, clear gap: NO red, aim shows, can shoot.
	# (b) slight overlap: red ring, blocked.
	var bv := BoardView.new()
	add_child(bv)
	bv.your_turn = true
	bv.striker_id = "striker01"
	var centre := CarromPhysics.BOARD_CENTER
	var striker_pos := Vector2(centre.x - 60.0,
		CarromPhysics.baseline_y(0))
	bv.pieces = [
		{"kind": "striker", "pos": striker_pos,
			"r": CarromPhysics.STRIKER_R, "active": true,
			"vel": Vector2.ZERO},
		# centre dist ~41: 3 px clear gap, inside old margin
		{"kind": "black", "pos": striker_pos + Vector2(40, -8),
			"r": CarromPhysics.COIN_R, "active": true,
			"vel": Vector2.ZERO},
		{"kind": "white", "pos": centre + Vector2(90, -40),
			"r": CarromPhysics.COIN_R, "active": true,
			"vel": Vector2.ZERO},
		{"kind": "white", "pos": centre + Vector2(-120, 60),
			"r": CarromPhysics.COIN_R, "active": true,
			"vel": Vector2.ZERO},
		{"kind": "queen", "pos": centre,
			"r": CarromPhysics.COIN_R, "active": true,
			"vel": Vector2.ZERO},
	]
	bv.placement_blocked = CarromPhysics.placement_blocked(
		bv.pieces, striker_pos)
	bv.aim_visible = true
	bv.aim_from = striker_pos
	bv.aim_dir = Vector2(0.25, -1.0).normalized()
	bv.aim_power = 0.62
	_check("near clear gap: no red, can shoot",
		not bv.placement_blocked)
	await _shot("a-near-clear-gap-no-red.png")
	# Slide into slight overlap (centre dist ~34 < 38): red.
	bv.pieces[1]["pos"] = striker_pos + Vector2(33, -7)
	bv.placement_blocked = CarromPhysics.placement_blocked(
		bv.pieces, striker_pos)
	bv.aim_visible = false
	_check("slight overlap: red ring blocked",
		bv.placement_blocked and not bv.disc_is_bought())
	await _shot("b-slight-overlap-red-ring.png")
	# Slide clear again: red gone, aim arrow + 5 dots show.
	striker_pos = Vector2(centre.x + 130.0,
		CarromPhysics.baseline_y(0))
	bv.pieces[0]["pos"] = striker_pos
	bv.placement_blocked = CarromPhysics.placement_blocked(
		bv.pieces, striker_pos)
	bv.aim_visible = true
	bv.aim_from = striker_pos
	bv.aim_dir = Vector2(-0.25, -1.0).normalized()
	bv.aim_power = 0.62
	_check("live clear after sliding away",
		not bv.placement_blocked)
	await _shot("c-clear-aim.png")
	# Starter moving: no trail spawns. Paid moving: trail spawns.
	bv.aim_visible = false
	bv.pieces[0]["vel"] = Vector2(500, -500)
	await get_tree().create_timer(0.35).timeout
	_check("starter leaves no trail/effect moving",
		bv._trail.is_empty())
	bv.striker_id = "striker10"
	await get_tree().create_timer(0.35).timeout
	_check("paid disc trail still spawns moving",
		not bv._trail.is_empty() and bv.disc_is_bought())
	bv.queue_free()
	await _frames(3)
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
