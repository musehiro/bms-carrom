extends Node
## Dec 19 Gemini piece quality verify: carved concentric grooves,
## glossy top-left specular, soft fixed contact shadow (alpha
## ~0.38, scale 1.05, offsets (3,4)/(3.5,4.5), never rotates),
## golden #FFB830 pulsing ring on the active disc only, board
## vignette, warm ivory/charcoal classic faces, two-colour rule
## kept, disc clearly bigger. Screenshot eyed at 720x1640.
## xvfb-run godot --resolution 720x1640 --path . \
##   res://tests/dec19_piece_quality_verify.tscn -- <outdir>
var OUT := "/tmp/piecequality"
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

func _sample(img: Image, bv: Node2D, board_pos: Vector2) -> Color:
	var gp: Vector2 = bv.get_global_transform() * board_pos
	var acc := Color(0, 0, 0)
	var n := 0
	for dx in range(-2, 3):
		for dy in range(-2, 3):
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

	# --- Pure specs pin the Gemini values ---
	var gr := BoardView.piece_groove_radii(16.0)
	_check("grooves: 3 concentric radii inside coin",
		gr.size() == 3 and float(gr[0]) < 16.0 and float(gr[2]) > 0.0, str(gr))
	var sh := BoardView.piece_shadow_spec("white")
	var shd := BoardView.piece_shadow_spec("striker")
	_check("shadow: coin offset (3,4) scale 1.05 alpha 0.38",
		sh["offset"] == Vector2(3, 4) and is_equal_approx(float(sh["scale"]), 1.05)
		and is_equal_approx(float(sh["alpha"]), 0.38), str(sh))
	_check("shadow: disc offset (3.5,4.5)",
		shd["offset"] == Vector2(3.5, 4.5), str(shd))
	var g0 := BoardView.active_disc_glow_spec(0.0)
	var g1 := BoardView.active_disc_glow_spec(PI / 6.4)
	_check("glow: colour #FFB830",
		absf((g0["color"] as Color).r - 1.0) < 0.01
		and absf((g0["color"] as Color).g - 0.722) < 0.01
		and absf((g0["color"] as Color).b - 0.188) < 0.01, str(g0["color"]))
	_check("glow: pulse scale 1.0+-0.06 alpha 0.75+-0.2",
		absf(float(g1["scale"]) - 1.06) < 0.01
		and absf(float(g1["alpha"]) - 0.95) < 0.01
		and absf(float(g0["scale"]) - 1.0) < 0.01, "%s %s" % [g0, g1])
	_check("glow: on only his turn + ready, off travelling/opponent",
		BoardView.active_disc_glow_on(true, 0.0)
		and not BoardView.active_disc_glow_on(true, 400.0)
		and not BoardView.active_disc_glow_on(false, 0.0))
	var vg := BoardView.board_vignette_spec()
	_check("vignette: subtle edge/centre alphas",
		float(vg["edge_alpha"]) > 0.0 and float(vg["edge_alpha"]) < 0.25
		and float(vg["centre_alpha"]) > 0.0, str(vg))
	var white: Color = BoardView.piece_palette("white", "classic")["base"]
	var black: Color = BoardView.piece_palette("black", "classic")["base"]
	_check("classic faces: warm ivory (r>b) + charcoal, high contrast",
		white.r > white.b and white.get_luminance() > 0.85
		and black.get_luminance() < 0.12
		and white.get_luminance() - black.get_luminance() > 0.7,
		"%s %s" % [white, black])
	_check("sizes kept: coin 32 disc 44 pocket 46",
		CarromPhysics.COIN_R == 16.0 and CarromPhysics.STRIKER_R == 22.0
		and CarromPhysics.POCKET_R == 23.0)

	var snap := {}
	for k in ["player_name", "xp", "coins", "tutorial_seen",
			"world_rank", "equipped_striker", "equipped_trail",
			"equipped_board", "equipped_puck"]:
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
		"classic", {"board": "board01", "puck": "puckset01",
		"striker": "striker01"})
	add_child(m)
	await _frames(10)
	var bv = m.board_view
	bv.your_turn = true
	# Spread white/black/queen + striker apart, rest hidden.
	var placed := {}
	var spots := {"white": Vector2(-130, -140), "black": Vector2(-45, -140),
		"queen": Vector2(45, -140), "striker": Vector2(130, -140)}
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
	# Dec 19 board-up: raised board puts the sample row under the
	# YOU BREAK pill / turn banner — hide transient banners so
	# the pixel proof samples pieces, not the pill.
	m._msg_timer = 0.0
	m._toast_queue.clear()
	if m._msg_pill != null:
		m._msg_pill.visible = false
	if m._turn_banner != null:
		m._turn_banner.visible = false
	var img := await _shot("match-piece-quality.png")
	# Rendered proof: ivory vs charcoal vs red still two-colour,
	# specular top-left brighter than bottom-right of white coin.
	var wpx := _sample(img, bv, placed["white"] + Vector2(6, 6))
	var bpx := _sample(img, bv, placed["black"] + Vector2(6, 6))
	var qpx := _sample(img, bv, placed["queen"] + Vector2(6, 6))
	print("PIXELS ivory=", wpx, " charcoal=", bpx, " queen=", qpx)
	_check("rendered: ivory light, charcoal dark, queen red",
		wpx.get_luminance() > 0.6 and wpx.get_luminance() - bpx.get_luminance() > 0.3 and bpx.get_luminance() < 0.35
		and qpx.r > qpx.g + 0.2, "%s %s %s" % [wpx, bpx, qpx])
	# Shadow proof: board just bottom-right of white coin darker
	# than board just top-left at same distance.
	var sh_px := _sample(img, bv, placed["white"] + Vector2(15, 17))
	var lit_px := _sample(img, bv, placed["white"] + Vector2(-17, -15))
	print("PIXELS shadow=", sh_px, " lit=", lit_px)
	_check("rendered: contact shadow bottom-right darker",
		sh_px.get_luminance() < lit_px.get_luminance(), "%s vs %s" % [sh_px, lit_px])
	m.queue_free()
	await _frames(5)
	for k in snap:
		Save.set(k, snap[k])
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
