extends Node
## Dec 19 night (user 23:11): arrow/dot length = pull-back
## pressure ONLY. A piece right in front of the disc must not
## shorten the arrow; it lengthens OVER the piece.
## xvfb-run godot --resolution 720x1640 --path . \
##   res://tests/dec19_arrow_pressure_verify.tscn -- <outdir>
var OUT := "/tmp/arrowpressure"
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
func _shot(nm: String) -> Image:
	await _frames(12)
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + "/" + nm)
	print("SHOT: ", nm, " ", img.get_size())
	return img
func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		OUT = args[0]
	DirAccess.make_dir_recursive_absolute(OUT)
	# Tip identical whatever the nearest-piece distance is.
	for pw in [0.1, 0.5, 1.0]:
		var tips := []
		for hd in [38.0, 55.0, 80.0, 200.0, 600.0]:
			tips.append(float(BoardView.aim_pull_geometry(pw, hd)["tip_dist"]))
		var same := true
		for t in tips:
			if absf(t - tips[0]) > 0.01:
				same = false
		_check("tip pressure-only at power %.1f (hit 38..600)" % pw,
			same, str(tips))
	# Close piece: arrow still visibly lengthens with pressure.
	var close_lo := BoardView.aim_pull_geometry(0.15, 55.0)
	var close_hi := BoardView.aim_pull_geometry(1.0, 55.0)
	_check("close piece: full-pull tip 113 over the coin",
		absf(float(close_hi["tip_dist"]) - 113.0) < 0.01, str(close_hi))
	_check("close piece: tip grows >50px low->full pressure",
		float(close_hi["tip_dist"]) - float(close_lo["tip_dist"]) > 50.0,
		"%s -> %s" % [close_lo["tip_dist"], close_hi["tip_dist"]])
	_check("close piece: guide length grows with pressure",
		float(close_hi["guide_len"]) > float(close_lo["guide_len"]) + 50.0)
	# Dot counts: free 5 fixed, level adds nothing, paid more.
	_check("free disc 5 dots at any hit/power",
		int(BoardView.aim_pull_geometry(0.1, 40.0)["dots_visible"]) == 5
		and int(BoardView.aim_pull_geometry(1.0, 40.0)["dots_visible"]) == 5
		and int(BoardView.aim_pull_geometry(1.0, 600.0)["dots_visible"]) == 5)
	_check("level adds no dots/length (Lv1 == Lv600)",
		int(BoardView.aim_pull_geometry(1.0, 55.0, 600)["dots_visible"]) == 5
		and absf(float(BoardView.aim_pull_geometry(1.0, 55.0, 600)["tip_dist"])
			- float(BoardView.aim_pull_geometry(1.0, 55.0, 1)["tip_dist"])) < 0.01)
	_check("paid discs gradually more dots (6 .. 24)",
		int(BoardView.aim_pull_geometry(1.0, 55.0, 1, "striker02")["dots_visible"]) == 6
		and int(BoardView.aim_pull_geometry(1.0, 55.0, 1, "striker10")["dots_visible"]) == 14
		and int(BoardView.aim_pull_geometry(1.0, 55.0, 1, "striker20")["dots_visible"]) == 24)
	_check("paid disc tip also pressure-only close up",
		absf(float(BoardView.aim_pull_geometry(1.0, 40.0, 1, "striker20")["tip_dist"])
			- float(BoardView.aim_pull_geometry(1.0, 600.0, 1, "striker20")["tip_dist"])) < 0.01)
	_check("aim-assist at least 10 dots",
		int(BoardView.aim_pull_geometry(1.0, 55.0, 1, "classic", -1.0, true)["dots_visible"]) >= 10)
	var snap := {}
	for k in ["player_name", "xp", "coins", "tutorial_seen", "world_rank",
			"equipped_striker", "equipped_trail", "equipped_board", "equipped_puck"]:
		snap[k] = Save.get(k)
	Save.player_name = "Buddhika"
	Save.xp = 1000
	Save.coins = 125000
	Save.tutorial_seen = true
	Save.world_rank = 0
	Save.equipped_striker = "striker01"
	Save.equipped_trail = "none"
	Save.equipped_board = "board01"
	Save.equipped_puck = "puckset01"
	var m := MatchScreen.new()
	m.setup("online", 0, 0, "Vishan", 5, null, 0, 100, 100, false, true,
		"classic", {"board": "board01", "puck": "puckset01", "striker": "striker01"})
	add_child(m)
	await _frames(200)
	var bv = m.board_view
	bv.your_turn = true
	var striker_pos: Vector2 = CarromPhysics.BOARD_CENTER + Vector2(0, 190)
	var coin_pos: Vector2 = striker_pos + Vector2(0, -55) # right in front
	for p in bv.pieces:
		var kind := String(p["kind"])
		if kind == "striker":
			p["pos"] = striker_pos
			p["prev_pos"] = striker_pos
			p["vel"] = Vector2.ZERO
			p["active"] = true
		elif kind == "white" and coin_pos != Vector2.ZERO:
			p["pos"] = coin_pos
			p["prev_pos"] = coin_pos
			p["vel"] = Vector2.ZERO
			p["active"] = true
			coin_pos = Vector2.ZERO
		elif kind != "striker":
			p["active"] = false
	bv.aim_visible = true
	bv.aim_from = striker_pos
	bv.aim_dir = Vector2.UP
	bv.aim_mode = "full"
	bv.aim_power = 0.15
	bv.queue_redraw()
	var img_lo := await _shot("close-aim-low-pressure.png")
	bv.aim_power = 1.0
	bv.queue_redraw()
	var img_hi := await _shot("close-aim-high-pressure.png")
	# Pixel proof: scan the centre column band for arrow-red.
	# Full pressure paints a long red arrow over/past the close
	# coin (many red px, reaching high); low pressure is a
	# short yellow arrow (no red in the band at all).
	var hi_red := 0
	var lo_red := 0
	var hi_top := 100000
	for img_i in range(2):
		var img: Image = img_hi if img_i == 0 else img_lo
		for y in range(300, 1150):
			for x in range(348, 373):
				var c := img.get_pixel(x, y)
				if c.r > 0.75 and c.g < 0.4 and c.b < 0.4:
					if img_i == 0:
						hi_red += 1
						hi_top = mini(hi_top, y)
					else:
						lo_red += 1
	print("PIXEL hi_red=", hi_red, " lo_red=", lo_red, " hi_top=", hi_top)
	_check("full pressure: long red arrow over/past close coin",
		hi_red > 300, "hi_red=%d top=%d" % [hi_red, hi_top])
	_check("low pressure: short yellow arrow, no red length",
		lo_red < 30, "lo_red=%d" % lo_red)
	bv.aim_visible = false
	bv.queue_redraw()
	await _shot("normal-match.png")
	m.queue_free()
	await _frames(5)
	for k in snap:
		Save.set(k, snap[k])
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
