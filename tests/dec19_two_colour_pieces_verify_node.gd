extends Node
## Dec 19 verify (user 07:00-07:01, screenshot 6530): piece size
## is good, but the two players' pieces must be TWO distinct
## colours (never all one colour), queen distinct, and at the top
## each player's corresponding piece shown in their colour.
## Root cause pinned here: the Dec 18 disc-tail edit removed the
## `if kind == "striker"` guard in BoardView._draw_piece, so every
## white/black coin drew the gold striker art. This test samples
## the RENDERED pixels of white/black/queen pieces — a palette
## check alone passed while the board showed all gold.
## xvfb-run godot --resolution 720x1640 --path . \
##   res://tests/dec19_two_colour_pieces_verify.tscn -- <outdir>
var OUT := "/tmp/twocolour"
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
	await _frames(20)
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + "/" + nm)
	print("SHOT: ", nm, " ", img.get_size())
	return img

## Average colour in a small box around a board-space point,
## mapped through the board view's global transform.
func _sample(img: Image, bv: Node2D, board_pos: Vector2) -> Color:
	var gp: Vector2 = bv.get_global_transform() * board_pos
	var acc := Color(0, 0, 0)
	var n := 0
	for dx in range(-3, 4):
		for dy in range(-3, 4):
			var x := int(gp.x) + dx
			var y := int(gp.y) + dy
			if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
				acc += img.get_pixel(x, y)
				n += 1
	return acc / float(maxi(n, 1))

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		OUT = args[0]
	DirAccess.make_dir_recursive_absolute(OUT)

	# --- Every set: two distinct faces, queen stays red ---
	var sets_ok := true
	var worst := 1.0
	for i in range(1, 21):
		var e := EquipmentData.puck_by_id("puckset%02d" % i)
		var gap: float = (e["white"] as Color).get_luminance() \
			- (e["black"] as Color).get_luminance()
		worst = minf(worst, gap)
		if gap < 0.35:
			sets_ok = false
	_check("all 20 puck sets: light/dark faces clearly distinct",
		sets_ok, "worst luminance gap %.2f" % worst)
	var queen: Color = BoardView.piece_palette("queen", "classic")["base"]
	_check("queen distinct red", queen.r > 0.6 and queen.g < 0.3
		and queen.b < 0.3, str(queen))
	_check("coin size unchanged r16, striker bigger r22 (Dec 19)",
		CarromPhysics.COIN_R == 16.0 and CarromPhysics.STRIKER_R == 22.0)

	# --- Legend pieces follow the display set ---
	var legend := GoldCheckPointLegend.new()
	add_child(legend)
	var gold := EquipmentData.puck_by_id("puckset06")
	legend.set_faces(gold["white"], gold["black"])
	_check("legend shows set light/dark faces, queen red",
		legend._face("white") == gold["white"]
		and legend._face("black") == gold["black"]
		and legend._face("queen") == GoldCheckPointLegend.QUEEN_FACE)
	legend.queue_free()

	var snap := {}
	for k in ["player_name", "xp", "coins", "tutorial_seen",
			"world_rank", "equipped_striker", "equipped_trail",
			"equipped_board", "equipped_puck"]:
		snap[k] = Save.get(k)
	Save.player_name = "Buddhika"
	Save.xp = 2 * 500 # level 3, like his screenshot
	Save.coins = 125000
	Save.tutorial_seen = true
	Save.world_rank = 0
	Save.equipped_striker = "striker01"
	Save.equipped_trail = "none"
	Save.equipped_board = "board01"
	Save.equipped_puck = "puckset01"

	# --- Live online match like screenshot 6530: I break (white),
	# opponent black, classic set. Top chips + board must agree. ---
	var m := MatchScreen.new()
	m.setup("online", 0, 0, "Vishan", 5, null, 0, 100, 100, false, true,
		"classic", {"board": "board01", "puck": "puckset01",
			"striker": "striker01"})
	add_child(m)
	await _frames(10)
	_check("my colour white, opponent black",
		CarromRules.own_color(m.rules_state, m.local_seat) == "white"
		and CarromRules.opp_color(m.rules_state, m.local_seat) == "black")
	_check("top chips: mine white piece, opponent black piece",
		m._my_colour_chip.own_colour == "white"
		and m._my_colour_chip.own_base.get_luminance() > 0.8
		and m._opp_colour_chip.own_colour == "black"
		and m._opp_colour_chip.own_base.get_luminance() < 0.1,
		"%s %s" % [m._my_colour_chip.own_base, m._opp_colour_chip.own_base])
	_check("self-left: my chip left of opponent chip",
		m._my_colour_chip.get_global_rect().position.x
		< m._opp_colour_chip.get_global_rect().position.x)
	_check("legend faces are classic white/black in this match",
		m._point_legend.light_face.get_luminance() > 0.8
		and m._point_legend.dark_face.get_luminance() < 0.1)
	await _shot("match-classic-two-colours.png")

	# Pixel proof on the rendered board: spread one white, one
	# black and the queen apart (other coins hidden) and sample.
	var bv = m.board_view
	var placed := {}
	var spots := {"white": Vector2(-120, -40), "black": Vector2(0, -40),
		"queen": Vector2(120, -40)}
	for p in bv.pieces:
		var kind := String(p["kind"])
		if spots.has(kind) and not placed.has(kind):
			p["pos"] = CarromPhysics.BOARD_CENTER + spots[kind]
			p["prev_pos"] = p["pos"]
			p["vel"] = Vector2.ZERO
			p["active"] = true
			placed[kind] = p["pos"]
		elif kind != "striker":
			p["active"] = false
	bv.queue_redraw()
	var img := await _shot("board-pixels-classic.png")
	var wpx := _sample(img, bv, placed["white"] + Vector2(6, 6))
	var bpx := _sample(img, bv, placed["black"] + Vector2(6, 6))
	var qpx := _sample(img, bv, placed["queen"] + Vector2(6, 6))
	print("PIXELS classic white=", wpx, " black=", bpx, " queen=", qpx)
	_check("rendered white piece is white (not gold striker art)",
		wpx.get_luminance() > 0.75 and absf(wpx.r - wpx.b) < 0.15, str(wpx))
	_check("rendered black piece is black (not gold striker art)",
		bpx.get_luminance() < 0.35, str(bpx))
	_check("rendered queen is red",
		qpx.r > 0.45 and qpx.r > qpx.g + 0.25, str(qpx))
	m.queue_free()
	await _frames(5)

	# --- Borrowed gold set (higher-level opponent): board, chips
	# and legend all gold vs dark gold, still two colours. ---
	var m2 := MatchScreen.new()
	m2.setup("online", 0, 0, "ProPlayer", 21, null, 1, 0, 0, false, true,
		"classic", {"board": "board14", "puck": "puckset06",
			"striker": "striker03"})
	add_child(m2)
	await _frames(10)
	_check("gold set: chips gold vs dark gold",
		m2._opp_colour_chip.own_base == gold["white"]
		and m2._my_colour_chip.own_base == gold["black"],
		"%s %s" % [m2._my_colour_chip.own_base, m2._opp_colour_chip.own_base])
	_check("gold set: legend gold vs dark gold",
		m2._point_legend.light_face == gold["white"]
		and m2._point_legend.dark_face == gold["black"])
	await _shot("match-gold-two-colours.png")
	var bv2 = m2.board_view
	var placed2 := {}
	for p in bv2.pieces:
		var kind := String(p["kind"])
		if spots.has(kind) and not placed2.has(kind):
			p["pos"] = CarromPhysics.BOARD_CENTER + spots[kind]
			p["prev_pos"] = p["pos"]
			p["vel"] = Vector2.ZERO
			p["active"] = true
			placed2[kind] = p["pos"]
		elif kind != "striker":
			p["active"] = false
	bv2.queue_redraw()
	var img2 := await _shot("board-pixels-gold.png")
	var gpx := _sample(img2, bv2, placed2["white"] + Vector2(6, 6))
	var dpx := _sample(img2, bv2, placed2["black"] + Vector2(6, 6))
	print("PIXELS gold light=", gpx, " dark=", dpx)
	_check("rendered gold-set pieces: bright gold vs dark gold",
		gpx.get_luminance() > 0.55 and dpx.get_luminance() < 0.40
		and gpx.get_luminance() - dpx.get_luminance() > 0.35,
		"%s %s" % [gpx, dpx])
	m2.queue_free()
	await _frames(5)

	# --- Bot match: same two colours on the board ---
	var m3 := MatchScreen.new()
	m3.setup("tour", 2, 0, "TourBot", 5, null, 0, 0, 0, false, false,
		"classic", {})
	add_child(m3)
	await _frames(10)
	# Tour/bot display set may be the bot's set — chips must be
	# that set's two distinct faces, mine = my side's face.
	var bot_set := EquipmentData.puck_by_id(
		m3.display_puck if m3.display_puck != "" else Save.equipped_puck)
	_check("bot match: chips are display set's two distinct faces",
		m3._my_colour_chip.own_base == bot_set["white"]
		and m3._opp_colour_chip.own_base == bot_set["black"]
		and (bot_set["white"] as Color).get_luminance()
			- (bot_set["black"] as Color).get_luminance() > 0.35,
		"%s %s %s" % [m3.display_puck, m3._my_colour_chip.own_base,
			m3._opp_colour_chip.own_base])
	await _shot("match-bot-two-colours.png")
	m3.queue_free()
	await _frames(5)

	for k in snap:
		Save.set(k, snap[k])
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
