extends Node
## Dec 19 verify (user: move the board a bit up so the slider /
## aim do not interfere). Tall-phone share above the board
## 53% -> 40%, then Dec 19 night (screenshot 6578, 21:14: the
## board ITSELF up to where YOUR TURN was) 40% -> 6%: on his
## 720x1640 centre ~845 -> ~676, top y~442 -> ~320.
## Why it matters: a full-power aim pull is 280 board px
## straight down from the striker; at the old drop the finger
## ended over the slider strip, now it stays clear of it.
## The 1280 design layout is unchanged.
##   xvfb-run godot --resolution 720x1640 --path . \
##     res://tests/dec19_board_up_verify.tscn -- <outdir>
var OUT := "/tmp/boardup"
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

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		OUT = args[0]
	DirAccess.make_dir_recursive_absolute(OUT)
	var snap := {}
	for k in ["player_name", "xp", "coins", "tutorial_seen",
			"matches_played", "equipped_striker", "equipped_board",
			"equipped_puck", "equipped_trail", "aim_guide",
			"aim_line_on", "aim_assist_until"]:
		snap[k] = Save.get(k)
	Save.player_name = "Buddhika"
	Save.xp = 0
	Save.coins = 125000
	Save.tutorial_seen = true
	Save.equipped_striker = "striker01"
	Save.equipped_trail = "none"
	Save.aim_guide = "full"
	Save.aim_line_on = true
	Save.aim_assist_until = 0
	var vp := get_viewport().get_visible_rect().size
	var tag := "%dx%d" % [int(vp.x), int(vp.y)]
	print("INFO viewport=", vp)

	# --- Pure geometry.
	var drop1640 := MatchScreen.board_drop_for(Vector2(720, 1640))
	var scale1640 := MatchScreen.board_scale_for(Vector2(720, 1640))
	var centre1640 := CarromPhysics.BOARD_CENTER.y + drop1640
	var top1640 := centre1640 - 340.0 * scale1640
	var bottom1640 := centre1640 + 340.0 * scale1640
	print("INFO drop1640=", drop1640, " centre=", centre1640,
		" top=", top1640, " bottom=", bottom1640)
	_check("board raised to old label band (centre ~676, was 845)",
		absf(centre1640 - 676.0) < 6.0
		and 845.0 - centre1640 >= 160.0, str(centre1640))
	_check("1280 design layout unchanged (drop 64)",
		MatchScreen.board_drop_for(Vector2(720, 1280)) == 64.0)
	_check("shorter screens never lift (drop floors at 64)",
		MatchScreen.board_drop_for(Vector2(720, 1100)) == 64.0)
	_check("mid height shares smoothly (1440 drop 73.6)",
		absf(MatchScreen.board_drop_for(Vector2(720, 1440)) - 73.6) < 0.01)
	# Turn pill bottoms Dec 19 night: 2p 306, 4p 292.
	_check("board top clears HUD/turn pill (2p bottom 306)",
		top1640 > 306.0, "top=%s" % top1640)
	var strip := StrikerSlider.strip_layout(Vector2(720, 1640), bottom1640)
	var strip_top := float(strip["top"])
	print("INFO strip_top=", strip_top)
	_check("board bottom clears slider strip by >=250px",
		strip_top - bottom1640 >= 250.0,
		"gap=%s" % (strip_top - bottom1640))
	# Full-power pull: striker baseline screen y + 280 board px.
	var striker_y := centre1640 \
		+ (CarromPhysics.baseline_y(0) - CarromPhysics.BOARD_CENTER.y) \
		* scale1640
	var finger_y := striker_y + 280.0 * scale1640
	print("INFO striker_y=", striker_y, " full-pull finger_y=", finger_y)
	_check("full-power pull finger stays above slider strip",
		finger_y < strip_top,
		"finger=%s strip=%s" % [finger_y, strip_top])

	# --- Live match at this viewport.
	var m := MatchScreen.new()
	m.setup("solo", 0, 0, "BOT", 1, null, 0)
	add_child(m)
	await _frames(25)
	m.rules_state["turn"] = m.local_seat
	m.phase = "place"
	m._place_striker_for_turn()
	m._refresh_slider_state()
	m.turn_time_left = 999.0
	if m._turn_banner != null:
		m._turn_banner.visible = false
	if m._msg_pill != null:
		m._msg_pill.visible = false
	await _frames(5)
	var board := _find(m, "BoardImage") as Control
	var slider := _find(m, "StrikerSlider") as Control
	var brect := board.get_global_rect()
	var srect := slider.get_global_rect()
	print("INFO board=", brect, " slider=", srect)
	_check("live board matches pure geometry",
		absf(brect.get_center().y
			- (CarromPhysics.BOARD_CENTER.y
				+ MatchScreen.board_drop_for(vp))) < 2.0,
		str(brect))
	_check("live board bottom clears slider strip",
		brect.end.y < srect.position.y,
		"board_end=%s strip=%s" % [brect.end.y, srect.position.y])
	_check("live board top below HUD band, not clipped",
		brect.position.y > 200.0 and brect.position.x <= 6.0
		and brect.end.x >= vp.x - 6.0, str(brect))
	await _shot("match-board-up-" + tag + ".png")

	# Aim: press the disc, pull straight down to full power.
	# The finger must stay above the slider strip the whole way.
	var sp: Vector2 = m._striker["pos"]
	var press_at := m._to_screen_pos(sp)
	var pull_at := m._to_screen_pos(sp + Vector2(0, 280))
	m._unhandled_input(_touch(press_at, true))
	m._unhandled_input(_drag_ev(pull_at))
	print("INFO aim press=", press_at, " pull=", pull_at,
		" power=", m._aim_power, " mode=", m._drag_mode)
	_check("full downward pull aims at full power",
		m._drag_mode == "aim" and m._aim_power > 0.98,
		"mode=%s power=%s" % [m._drag_mode, m._aim_power])
	_check("aim finger never reaches slider strip",
		pull_at.y < srect.position.y,
		"finger=%s strip=%s" % [pull_at.y, srect.position.y])
	await _shot("match-board-up-aim-" + tag + ".png")
	# Pull back to the disc and release: cancels, fires nothing.
	m._unhandled_input(_drag_ev(press_at))
	m._unhandled_input(_touch(press_at, false))
	_check("cancelled pull fires no shot",
		m.phase == "place" and m._aim_power == 0.0,
		"phase=%s power=%s" % [m.phase, m._aim_power])

	# Slider still positions the disc after the lift.
	var x0: float = m._striker["pos"].x
	slider._gui_input(_touch(Vector2(560, slider.track_y_local), true))
	_check("slider tap far from handle does not jump disc",
		absf(float(m._striker["pos"].x) - x0) < 0.01,
		"x0=%s now=%s" % [x0, m._striker["pos"].x])
	slider._input(_drag_ev(Vector2(460, srect.position.y)))
	_check("slider drag moves disc",
		absf(float(m._striker["pos"].x) - x0) > 5.0,
		"x0=%s now=%s" % [x0, m._striker["pos"].x])
	slider._input(_touch(Vector2(460, srect.position.y), false))

	m.queue_free()
	await _frames(3)
	for k in snap:
		Save.set(k, snap[k])
	Save.save()
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
