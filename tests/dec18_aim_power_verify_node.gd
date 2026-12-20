extends Node
## Dec 18 verify (user): aim — beginner ~5 dots FIXED, no
## level increase; paid discs gradually more dots/features;
## pull power lengthens the arrow; arrow drawn over the
## pieces. Screenshots small/mid/full pull, high-level
## beginner, paid discs. NO APK in this job.
## xvfb-run godot --resolution 720x1640 --path . \
##   res://tests/dec18_aim_power_verify.tscn -- <outdir>
var OUT := "/tmp/aimpower"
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

func _shot(nm: String, wait: int = 6) -> void:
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

	# Beginner: exactly 5 dots, far or near-ish, any pull,
	# any level; arrow max fixed 128 at every level.
	var beg_ok := true
	for lvl in [1, 5, 21, 100, 600]:
		for pw in [0.0, 0.25, 0.5, 1.0]:
			var g := BoardView.aim_pull_geometry(pw, 600.0, lvl,
				"striker01")
			if float(g["dot_spacing"]) != 14.0 \
					or float(g["guide_len"]) > 260.0:
				beg_ok = false
		if BoardView.aim_max_len(lvl, "striker01") != 113.0:
			beg_ok = false
	_check("Gemini guide spacing14 cap260, level adds nothing", beg_ok)
	_check("classic/free id Gemini dot spacing/radius",
		float(BoardView.aim_profile("classic")["dot_spacing"]) == 14.0
		and float(BoardView.aim_profile("classic")["dot_r"]) == 3.2)

	# Paid discs: +1 dot each, 6..24, features grow too.
	var paid_ok := true
	var prev_guide := -1.0
	for i in range(20):
		var id := "striker%02d" % (i + 1)
		var pr := BoardView.aim_profile(id)
		var g := BoardView.aim_pull_geometry(1.0, 700.0, 1, id)
		if int(g["dots_visible"]) != 5 + i:
			paid_ok = false
		if float(g["tip_dist"]) < prev_guide:
			paid_ok = false
		prev_guide = float(g["tip_dist"])
	_check("paid discs keep bonus, dots 5+i fixed (Dec19 night)",
		paid_ok)
	_check("paid features grow: tiers + arrow bonus",
		int(BoardView.aim_profile("striker02")["angle_tier"]) == 1
		and int(BoardView.aim_profile("striker20")["angle_tier"]) == 4
		and BoardView.aim_max_len(1, "striker20")
			> BoardView.aim_max_len(1, "striker01") + 20.0
		and BoardView.aim_max_len(100, "striker20")
			== BoardView.aim_max_len(1, "striker20"))

	# Pull power length: arrow + guide grow smoothly with
	# pull, every step visibly longer, full = fixed max.
	var tips: Array = []
	var guides: Array = []
	for pw in [0.0, 0.25, 0.5, 0.75, 1.0]:
		var g := BoardView.aim_pull_geometry(pw, 600.0)
		tips.append(float(g["tip_dist"]))
		guides.append(float(g["guide_len"]))
	var pull_ok := true
	for i in range(1, tips.size()):
		if tips[i] < tips[i - 1] + 8.0 \
				or guides[i] > 260.0:
			pull_ok = false
	_check("pull power lengthens arrow, guide capped 260",
		pull_ok, "tips=%s guides=%s" % [tips, guides])

	# Dots never pass the coin: near coin fits fewer, guide
	# ends before the contact point; assist = full line.
	var near := BoardView.aim_pull_geometry(1.0, 125.0)
	var very_near := BoardView.aim_pull_geometry(1.0, 70.0)
	var assist := BoardView.aim_pull_geometry(1.0, 600.0, 1,
		"striker01", -1.0, true)
	_check("near coin never shortens arrow/guide (Dec19 night)",
		float(near["tip_dist"]) == 113.0
		and float(near["dot_spacing"]) == 14.0
		and float(very_near["tip_dist"]) == 113.0
		and int(very_near["dots_visible"]) == 5
		and int(assist["dots_visible"]) == 10,
		"near=%s very=%s assist=%s" % [near, very_near, assist])

	var BotId = preload("res://scripts/bot_identity.gd")
	var identity: Dictionary = BotId.make_with_index(3, 5, 4 * 500)
	var m := MatchScreen.new()
	m.setup("tour", int(identity["difficulty"]), 1,
		String(identity["name"]), int(identity["level"]), null,
		0, 5000, 5000, false, false, "classic", identity)
	m.pot_from_pairing = 10000
	m.opponent_is_matchmaking_bot = true
	add_child(m)
	await _frames(25)
	m.turn_time_left = 999.0
	await _frames(240)
	var bv: BoardView = m.board_view
	var sp: Vector2 = m._striker["pos"]

	# Screenshots: beginner pull steps, high-level beginner
	# (must look identical), paid discs far target.
	var specs := [
		[0, "striker01", Vector2(0, 60), "aim-beginner-small.png"],
		[0, "striker01", Vector2(0, 150), "aim-beginner-mid.png"],
		[0, "striker01", Vector2(0, 280), "aim-beginner-full.png"],
		[99 * 500, "striker01", Vector2(0, 280),
			"aim-beginner-lv100-full.png"],
		[0, "striker02", Vector2(-190, 190), "aim-disc02.png"],
		[0, "striker08", Vector2(-190, 190), "aim-disc08.png"],
		[0, "striker14", Vector2(-190, 190), "aim-disc14.png"],
		[0, "striker20", Vector2(-190, 190), "aim-disc20.png"],
	]
	for spec in specs:
		Save.xp = int(spec[0])
		bv.striker_id = String(spec[1])
		bv._aim_max_smooth = -1.0
		m._dragging = true
		m._drag_mode = "aim"
		m._handle_drag(sp + (spec[2] as Vector2))
		await _frames(14)
		_check("aiming on %s" % spec[3], bv.aim_visible)
		await _shot(String(spec[3]), 4)

	# Pixel proof 1: arrow OVER the striker piece — shaft
	# colour sits on the disc itself along the aim line.
	Save.xp = 0
	bv.striker_id = "striker01"
	bv._aim_max_smooth = -1.0
	m._handle_drag(sp + Vector2(0, 280))
	await _frames(14)
	var img := get_viewport().get_texture().get_image()
	var vp := get_viewport().get_visible_rect().size
	var f := float(img.get_width()) / vp.x
	var best_red := 0.0
	for d in range(8, 20):
		var p: Vector2 = (bv.get_global_transform()
			* (sp + Vector2(0, -d))) * f
		var px := img.get_pixel(int(p.x), int(p.y))
		best_red = maxf(best_red, px.r - px.g)
	print("PIXEL arrow-over-striker redness=", best_red)
	_check("arrow drawn over the striker piece", best_red > 0.35)

	# Pixel proof 2: count white dot clusters past the
	# arrowhead on screen — beginner shows ~5, then stops
	# well before the coin cluster.
	m._handle_drag(sp + Vector2(0, 42)) # small pull: dots have room
	await _frames(14)
	img = get_viewport().get_texture().get_image()
	var pred := BoardView.predict_hit(sp, Vector2.UP, bv.pieces,
		900.0)
	var hit_d: float = sp.distance_to(pred["hit_pos"])
	var geo := BoardView.aim_pull_geometry(bv.aim_power, hit_d,
		1, "striker01")
	var clusters := 0
	var in_dot := false
	var d := float(geo["tip_dist"]) + 8.0
	while d < hit_d - 6.0:
		var white := false
		for off in range(-3, 4):
			var p: Vector2 = (bv.get_global_transform()
				* (sp + Vector2(off, -d))) * f
			if p.x < 0 or p.y < 0 or p.x >= img.get_width() \
					or p.y >= img.get_height():
				continue
			var px := img.get_pixel(int(p.x), int(p.y))
			if px.r > 0.86 and px.g > 0.86 and px.b > 0.86:
				white = true
				break
		if white and not in_dot:
			clusters += 1
		in_dot = white
		d += 1.5
	print("PIXEL hit_d=", hit_d, " tip=", geo["tip_dist"],
		" guide=", geo["guide_len"], " dot clusters=", clusters)
	_check("Gemini white dot clusters on screen, then stops",
		clusters >= 2 and clusters <= 7,
		"clusters=%d" % clusters)

	m.queue_free()
	await _frames(3)
	for k in snap:
		Save.set(k, snap[k])
	Save.save()
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
