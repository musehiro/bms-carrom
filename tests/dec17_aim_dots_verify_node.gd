extends Node
## Dec 17 verify (user phone): only the arrow lengthened,
## dots missing, arrow grew little. Cause: guide prediction
## capped at level length (134px at level 1) so the tip
## swallowed the dotted stretch. Now: guide runs to the
## real coin at any level, tip stops short reserving dots
## past the arrowhead at every pull, eased growth, dotted
## circle readable. Tested at LEVEL 1 like his phone.
## xvfb-run godot --resolution 720x1640 --path . \
##   res://tests/dec17_aim_dots_verify.tscn -- <outdir>
var OUT := "/tmp/aimdots"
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

func _shot(nm: String, wait: int = 8) -> void:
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
	Save.xp = 0 # level 1, like the phone report
	Save.coins = 125000
	Save.tutorial_seen = true
	Save.world_rank = 0
	Save.equipped_striker = "striker01"
	Save.equipped_trail = "none"

	# Geometry at a realistic coin distance (~260px): arrow
	# grows a lot, dots remain past it at every pull, tip
	# never reaches/passes the coin.
	var g0 := BoardView.aim_pull_geometry(0.0, 260.0)
	var g1 := BoardView.aim_pull_geometry(0.15, 260.0)
	var g2 := BoardView.aim_pull_geometry(0.5, 260.0)
	var g3 := BoardView.aim_pull_geometry(1.0, 260.0)
	# Dec 17 night (screenshot 5917): arrow grows to a normal
	# FIXED max, not to the coin — growth steps are smaller.
	_check("arrow grows visibly small->mid->full to fixed max",
		float(g1["tip_dist"]) > float(g0["tip_dist"]) + 8.0
		and float(g2["tip_dist"]) > float(g1["tip_dist"]) + 20.0
		and float(g3["tip_dist"]) > float(g2["tip_dist"]) + 20.0
		and float(g3["tip_dist"]) <= BoardView.aim_max_len(1) + 0.01,
		"g=%s %s %s %s" % [g0, g1, g2, g3])
	# Dec 18: beginner exactly 5 dots at every pull.
	_check("beginner 5 dots fixed at every pull (Dec19 night)",
		int(g0["dots_visible"]) == 5
		and int(g3["dots_visible"]) == 5
		and float(g3["guide_len"]) > float(g0["guide_len"]) + 40.0,
		"g=%s %s %s %s" % [g0, g1, g2, g3])
	_check("tip capped before coin, never past",
		float(g3["tip_dist"]) < 260.0
		and float(g3["guide_len"]) <= 260.01)
	_check("dotted circle = max pull 110 (Dec19 Gemini)",
		float(g1["circle_r"]) == 110.0
		and float(g3["circle_r"]) == 110.0)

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
	_check("level 1 for this run", Save.level() == 1,
		"level=%d" % Save.level())

	for spec in [[42.0, "aim-small.png"], [140.0, "aim-mid.png"],
			[280.0, "aim-full.png"]]:
		m._dragging = true
		m._drag_mode = "aim"
		m._handle_drag(sp + Vector2(0, spec[0]))
		await _frames(8)
		_check("pull %s aiming on" % spec[0], bv.aim_visible)
		await _shot(spec[1], 4)
		# Pixel proof: white dot cores on the aim line past
		# the arrow tip, between tip and the coin cluster.
		var img := get_viewport().get_texture().get_image()
		var vp := get_viewport().get_visible_rect().size
		var f := float(img.get_width()) / vp.x
		var centre: Vector2 = bv.get_global_transform() * sp
		var pred := BoardView.predict_hit(sp, Vector2.UP,
			bv.pieces, 900.0)
		var hit_d: float = sp.distance_to(pred["hit_pos"])
		var geo := BoardView.aim_pull_geometry(bv.aim_power, hit_d)
		var tip_d := float(geo["tip_dist"])
		var white_hits := 0
		var sampled := 0
		# Dec 19 night: dots ride OVER the coin, so sample the
		# whole dot span (tip..guide end), not just to the coin.
		var d := tip_d + 12.0
		while d < float(geo["guide_len"]) - 2.0:
			# scan a small cross-section for a dot core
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
		print("PULL ", spec[0], " power=", bv.aim_power,
			" hit_d=", hit_d, " tip=", tip_d,
			" dots_len=", geo["dots_len"],
			" white=", white_hits, "/", sampled)
		_check("white dots past arrow visible (pull %s)" % spec[0],
			white_hits >= 2 or int(geo["dots_visible"]) == 0,
			"white=%d sampled=%d" % [white_hits, sampled])

	m.queue_free()
	await _frames(3)
	for k in snap:
		Save.set(k, snap[k])
	Save.save()
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
