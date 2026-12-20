extends Node
## Dec 19 night verify (user screenshot 6578 + 21:14 correction:
## v14.5 only moved the YOUR TURN label up, NOT the board itself
## — move the label a bit further up AND raise the whole board
## itself up to where the label was). Tall-phone share above the
## board 40% -> 6%: on his 720x1640 the board top rises
## y~442 -> ~320 (inside the old label band 286-330), centre
## ~798 -> ~676, size/proportions unchanged. YOUR TURN 2p
## 286-330 -> 262-306 (legend re-stacked 214-262 above it),
## 4p 340-384 -> 248-292 under the grid panel; aim-assist chip
## moves below the board, clear of the slider track. Chat/menu
## corners ride the board bottom; slider/aim stay clear.
##   xvfb-run godot --resolution 720x1640 --path . \
##     res://tests/dec19_board_up_more_verify.tscn -- <outdir>
var OUT := "/tmp/boardupmore"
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
	await _frames(8)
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

func _touch(pos: Vector2, pressed: bool) -> InputEventScreenTouch:
	var e := InputEventScreenTouch.new()
	e.index = 0
	e.position = pos
	e.pressed = pressed
	return e

func _drag_ev(pos: Vector2) -> InputEventScreenDrag:
	var e := InputEventScreenDrag.new()
	e.index = 0
	e.position = pos
	e.relative = Vector2.ZERO
	return e

func _roster(stake: int) -> Array:
	return [
		{"name": "Alice", "level": 30, "stake": stake, "seat": 0, "avatar_id": ""},
		{"name": "Ruwan", "level": 12, "stake": stake, "seat": 1, "avatar_id": ""},
		{"name": "PartnerPal", "level": 18, "stake": stake, "seat": 2, "avatar_id": ""},
		{"name": "Lefty", "level": 9, "stake": stake, "seat": 3, "avatar_id": ""}]

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		OUT = args[0]
	DirAccess.make_dir_recursive_absolute(OUT)
	var snap := {}
	for k in ["player_name", "xp", "coins", "tutorial_seen",
			"matches_played", "equipped_striker", "equipped_board",
			"equipped_puck", "equipped_trail", "aim_guide",
			"aim_line_on", "aim_assist_until", "pending_stake",
			"pending_pot"]:
		snap[k] = Save.get(k)
	Save.player_name = "BMS BUDDHIKA"
	Save.xp = 0
	Save.coins = 125000
	Save.tutorial_seen = true
	Save.equipped_striker = "striker01"
	Save.equipped_trail = "none"
	Save.aim_guide = "full"
	Save.aim_line_on = true
	Save.aim_assist_until = 0
	var vp := get_viewport().get_visible_rect().size
	print("INFO viewport=", vp)

	# --- Pure geometry: board itself up to where the label was.
	var drop1640 := MatchScreen.board_drop_for(Vector2(720, 1640))
	var scale1640 := MatchScreen.board_scale_for(Vector2(720, 1640))
	var centre1640 := CarromPhysics.BOARD_CENTER.y + drop1640
	var top1640 := centre1640 - 340.0 * scale1640
	var bottom1640 := centre1640 + 340.0 * scale1640
	print("INFO drop1640=", drop1640, " centre=", centre1640,
		" top=", top1640, " bottom=", bottom1640)
	_check("board top raised into old YOUR TURN band (286-330, was 442)",
		top1640 >= 286.0 and top1640 <= 330.0 and 442.0 - top1640 >= 100.0,
		"top=%s" % top1640)
	_check("board centre ~676 (was 798), size unchanged",
		absf(centre1640 - 676.0) < 6.0
		and absf((bottom1640 - top1640) - 712.0) < 2.0,
		"centre=%s h=%s" % [centre1640, bottom1640 - top1640])
	_check("1280 design layout unchanged (drop 64)",
		MatchScreen.board_drop_for(Vector2(720, 1280)) == 64.0)
	_check("shorter screens never lift (drop floors at 64)",
		MatchScreen.board_drop_for(Vector2(720, 1100)) == 64.0)
	_check("mid height shares smoothly (1440 drop 73.6)",
		absf(MatchScreen.board_drop_for(Vector2(720, 1440)) - 73.6) < 0.01)
	var strip := StrikerSlider.strip_layout(Vector2(720, 1640), bottom1640)
	var strip_top := float(strip["top"])
	_check("board bottom clears slider strip by >=250px",
		strip_top - bottom1640 >= 250.0,
		"gap=%s" % (strip_top - bottom1640))
	var striker_y := centre1640 \
		+ (CarromPhysics.baseline_y(0) - CarromPhysics.BOARD_CENTER.y) \
		* scale1640
	var finger_y := striker_y + 280.0 * scale1640
	_check("full-power pull finger stays above slider strip",
		finger_y < strip_top - 100.0,
		"finger=%s strip=%s" % [finger_y, strip_top])
	_check("assist chip below board, above slider strip",
		MatchScreen.assist_chip_top_for(Vector2(720, 1640)) > bottom1640
		and MatchScreen.assist_chip_top_for(Vector2(720, 1640)) + 30.0 < strip_top,
		str(MatchScreen.assist_chip_top_for(Vector2(720, 1640))))

	# --- Live solo match (his 6578 screen).
	var m := MatchScreen.new()
	m.setup("solo", 0, 0, "BOT", 1, null, 0)
	add_child(m)
	await _frames(25)
	m.rules_state["turn"] = m.local_seat
	m.phase = "place"
	m._place_striker_for_turn()
	m._refresh_slider_state()
	m.turn_time_left = 999.0
	m._update_hud()
	if m._turn_banner != null:
		m._turn_banner.visible = false
	if m._msg_pill != null:
		m._msg_pill.visible = false
	await _frames(5)
	var board := _find(m, "BoardImage") as Control
	var slider := _find(m, "StrikerSlider") as Control
	var brect := board.get_global_rect()
	var srect := slider.get_global_rect()
	var turn := m._turn_pill.get_global_rect()
	var chat := (_find(m, "ChatButton") as Control).get_global_rect()
	var menu := (_find(m, "MenuButton") as Control).get_global_rect()
	print("INFO solo board=", brect, " turn=", turn,
		" chat=", chat, " menu=", menu, " slider=", srect)
	_check("live board top at old label band, not just label moved",
		brect.position.y >= 286.0 and brect.position.y <= 330.0
		and 442.0 - brect.position.y >= 100.0, str(brect))
	_check("YOUR TURN label a bit further up (262, was 286), clear of board",
		absf(turn.position.y - 262.0) < 2.0
		and turn.end.y <= brect.position.y + 1.0,
		"turn=%s board_top=%s" % [turn, brect.position.y])
	_check("board size/proportions unchanged (712x712, edge to edge)",
		absf(brect.size.x - 712.0) < 2.0 and absf(brect.size.y - 712.0) < 2.0
		and brect.position.x <= 6.0 and brect.end.x >= vp.x - 6.0,
		str(brect))
	_check("chat/menu ride raised board bottom corners, not cut",
		absf(chat.end.y - brect.end.y) <= 14.0
		and absf(menu.end.y - brect.end.y) <= 14.0
		and chat.position.x >= 0.0 and menu.end.x <= vp.x,
		"chat=%s menu=%s board=%s" % [chat, menu, brect])
	_check("slider clear below raised board",
		brect.end.y < srect.position.y,
		"board_end=%s strip=%s" % [brect.end.y, srect.position.y])
	await _shot("match-board-up-more-solo-720x1640.png")

	# Aim: full downward pull, finger above slider strip.
	var sp: Vector2 = m._striker["pos"]
	var press_at := m._to_screen_pos(sp)
	var pull_at := m._to_screen_pos(sp + Vector2(0, 280))
	m._unhandled_input(_touch(press_at, true))
	m._unhandled_input(_drag_ev(pull_at))
	_check("full downward pull aims at full power",
		m._drag_mode == "aim" and m._aim_power > 0.98,
		"mode=%s power=%s" % [m._drag_mode, m._aim_power])
	_check("aim finger never reaches slider strip",
		pull_at.y < srect.position.y - 100.0,
		"finger=%s strip=%s" % [pull_at.y, srect.position.y])
	await _shot("match-board-up-more-aim-720x1640.png")
	m._unhandled_input(_drag_ev(press_at))
	m._unhandled_input(_touch(press_at, false))
	_check("cancelled pull fires no shot",
		m.phase == "place" and m._aim_power == 0.0,
		"phase=%s power=%s" % [m.phase, m._aim_power])
	var x0: float = m._striker["pos"].x
	slider._gui_input(_touch(Vector2(560, slider.track_y_local), true))
	slider._input(_drag_ev(Vector2(460, srect.position.y)))
	_check("slider drag still moves disc",
		absf(float(m._striker["pos"].x) - x0) > 5.0,
		"x0=%s now=%s" % [x0, m._striker["pos"].x])
	slider._input(_touch(Vector2(460, srect.position.y), false))
	m.queue_free()
	await _frames(5)

	# --- Live online staked 2p: legend + pot + turn re-stack.
	var BotId = preload("res://scripts/bot_identity.gd")
	var identity: Dictionary = BotId.make_with_index(3, 5, 4 * 500)
	var m2 := MatchScreen.new()
	m2.setup("tour", int(identity["difficulty"]), 1,
		String(identity["name"]), int(identity["level"]), null, 0,
		5000, 5000, false, false, "classic", identity)
	m2.pot_from_pairing = 10000
	m2.opponent_is_matchmaking_bot = true
	add_child(m2)
	await _frames(25)
	m2._update_hud()
	if m2._turn_banner != null:
		m2._turn_banner.visible = false
	if m2._msg_pill != null:
		m2._msg_pill.visible = false
	await _frames(5)
	var legend: Control = m2._point_legend
	var lr := legend.get_global_rect()
	var br2 := (_find(m2, "BoardImage") as Control).get_global_rect()
	var pot := (_find(m2, "PotPill") as Control).get_global_rect()
	var turn2 := m2._turn_pill.get_global_rect()
	print("INFO online legend=", lr, " pot=", pot,
		" turn=", turn2, " board=", br2)
	_check("online legend visible, below pot, above YOUR TURN, no overlap",
		legend.visible and lr.position.y >= pot.end.y - 1.5
		and lr.end.y <= turn2.position.y + 1.5,
		"legend=%s pot=%s turn=%s" % [lr, pot, turn2])
	_check("online YOUR TURN clear of raised board top",
		turn2.end.y <= br2.position.y + 1.0,
		"turn=%s board=%s" % [turn2, br2])
	await _shot("match-board-up-more-online-720x1640.png")
	m2.queue_free()
	await _frames(5)

	# --- Live 4p: grid panel + turn pill + raised board.
	Save.coins = 125000
	var m3 := MatchScreen.new()
	m3.setup_4p(_roster(500), 0, 0, null, true, "classic", true)
	add_child(m3)
	await _frames(25)
	m3._update_hud()
	if m3._turn_banner != null:
		m3._turn_banner.visible = false
	if m3._msg_pill != null:
		m3._msg_pill.visible = false
	await _frames(5)
	var panel3 := m3._opp_panel.get_global_rect()
	var turn3 := m3._turn_pill.get_global_rect()
	var br3 := (_find(m3, "BoardImage") as Control).get_global_rect()
	print("INFO 4p panel=", panel3, " turn=", turn3, " board=", br3)
	_check("4p YOUR TURN below grid panel, clear of raised board",
		turn3.position.y >= panel3.end.y - 1.0
		and turn3.end.y <= br3.position.y + 1.0,
		"panel=%s turn=%s board=%s" % [panel3, turn3, br3])
	_check("4p board top raised same as 2p (~320)",
		br3.position.y >= 286.0 and br3.position.y <= 330.0, str(br3))
	await _shot("match-board-up-more-4p-720x1640.png")
	m3.queue_free()
	await _frames(3)

	for k in snap:
		Save.set(k, snap[k])
	Save.save()
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
