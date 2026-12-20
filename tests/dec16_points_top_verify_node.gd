extends Node
## Dec 16 verify (user, arrow 6383): the white 10 / black 10 /
## red +25 points set moves from BELOW the board to a neat centred
## row ABOVE the board; board drops a little to make the space.
## Row must not be covered by the YOUR TURN banner, must not
## overlap the stake/pot row or profile plate, nothing cut,
## board stays near edge-to-edge, slider/chat/menu/ad not crowded.
## Screenshots, NO APK.
## xvfb-run godot --resolution 720x1640 --path . \
##   res://tests/dec16_points_top_verify.tscn -- <outdir>
var OUT := "/tmp/pointstop"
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
	await _frames(45)
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + "/" + nm)
	print("SHOT: ", nm, " ", img.get_size())

func _find(root: Node, nm: String) -> Node:
	if root.name == nm:
		return root
	for c in root.get_children():
		var hit := _find(c, nm)
		if hit != null:
			return hit
	return null

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		OUT = args[0]
	DirAccess.make_dir_recursive_absolute(OUT)
	var snap := {}
	for k in ["player_name", "xp", "coins", "tutorial_seen",
			"world_rank", "matches_played"]:
		snap[k] = Save.get(k)
	Save.player_name = "Buddhika"
	Save.xp = 56 * 500 + 100 # Lv 57
	Save.coins = 125000
	Save.tutorial_seen = true
	Save.world_rank = 0

	var BotId = preload("res://scripts/bot_identity.gd")
	var identity: Dictionary = BotId.make_with_index(3, 5, 4 * 500)
	var bot_name := String(identity["name"])
	var m := MatchScreen.new()
	m.setup("tour", int(identity["difficulty"]), 1, bot_name,
		int(identity["level"]), null, 0, 5000, 5000, false, false,
		"classic", identity)
	m.pot_from_pairing = 10000
	m.opponent_is_matchmaking_bot = true # legend shows as online
	add_child(m)
	await _frames(25)
	if m.rules_state.has("pocketed"):
		m.rules_state["pocketed"] = [3, 5]
		m._update_hud()
	await _frames(10)

	var vp := get_viewport().get_visible_rect().size
	var cx := vp.x * 0.5
	var legend: Control = m._point_legend
	var lr := legend.get_global_rect()
	var board_img := _find(m, "BoardImage") as Control
	var br := board_img.get_global_rect()
	var pot := (_find(m, "PotPill") as Control).get_global_rect()
	var points := (_find(m, "PointsRow") as Control).get_global_rect()
	var turn := m._turn_pill.get_global_rect()
	var chat := (_find(m, "ChatButton") as Control).get_global_rect()
	var menu := (_find(m, "MenuButton") as Control).get_global_rect()
	var slider := (_find(m, "StrikerSlider") as Control).get_global_rect()
	print("GEOM vp=", vp, " legend=", lr, " board=", br,
		" pot=", pot, " points=", points, " turn=", turn,
		" chat=", chat, " menu=", menu, " slider=", slider)

	_check("legend visible (white10 black10 red+25 set)",
		legend.visible
		and GoldCheckPointLegend.points_text("white") == "10"
		and GoldCheckPointLegend.points_text("black") == "10"
		and GoldCheckPointLegend.points_text("queen") == "+25")
	_check("legend row centred, nothing cut at edges",
		absf(lr.get_center().x - cx) <= 1.5
		and lr.position.x >= 0.0 and lr.end.x <= vp.x,
		"legend=%s cx=%f" % [lr, cx])
	_check("legend ABOVE board, no below-board copy",
		lr.end.y <= br.position.y + 1.5,
		"legend=%s board=%s" % [lr, br])
	_check("legend below stake/pot + points rows, no overlap",
		lr.position.y >= pot.end.y - 1.5
		and lr.position.y >= points.end.y - 1.5,
		"legend=%s pot=%s points=%s" % [lr, pot, points])
	_check("YOUR TURN banner does not cover legend",
		not lr.intersects(turn),
		"legend=%s turn=%s" % [lr, turn])
	_check("board dropped a little, still near edge-to-edge wide",
		br.position.y >= 280.0 and br.size.x >= vp.x - 16.0
		and br.position.x >= -1.5 and br.end.x <= vp.x + 1.5,
		"board=%s vp=%s" % [br, vp])
	_check("chat/menu ride board bottom corners, not cut",
		absf(chat.end.y - br.end.y) <= 14.0
		and absf(menu.end.y - br.end.y) <= 14.0
		and chat.position.x >= 0.0 and menu.end.x <= vp.x,
		"chat=%s menu=%s board=%s" % [chat, menu, br])
	_check("slider clear below board bottom",
		slider.position.y >= br.end.y - 80.0
		and slider.end.y <= vp.y,
		"slider=%s board=%s vp=%s" % [slider, br, vp])
	# Input mapping: board centre on screen maps back to physics centre.
	var centre_screen: Vector2 = m._board_root.position
	_check("touch mapping follows dropped board",
		m._to_board_pos(centre_screen).distance_to(
			CarromPhysics.BOARD_CENTER) <= 0.5,
		"root=%s mapped=%s" % [centre_screen,
			m._to_board_pos(centre_screen)])

	await _shot("match-points-top.png")
	var img := get_viewport().get_texture().get_image()
	var crop := img.get_region(Rect2i(0, 30,
		int(vp.x), int(minf(430.0, vp.y * 0.42))))
	crop.save_png(OUT + "/match-points-top-hud.png")
	print("SHOT: match-points-top-hud.png ", crop.get_size())
	m.queue_free()
	await _frames(3)

	for k in snap:
		Save.set(k, snap[k])
	Save.save()
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
