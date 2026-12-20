extends Node
## Dec 18 verify (user screenshot 6475, 11:45-11:48): board /
## pieces / disc proportions like his screenshot, disc side-to-side
## ONLY from the bottom slider (no board drag), smooth slider /
## aim / pieces even on a fast shot, turn timer 20 -> 25 s.
## Run at 720x1640, 720x1280, 412x915, 360x800:
##   xvfb-run godot --resolution 720x1640 --path . \
##     res://tests/dec18_size_slider_verify.tscn -- <outdir>
var OUT := "/tmp/sizeslider"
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

	# --- 1. Proportions vs screenshot 6475 (720x1640 measured:
	# board ~706 wide y486..1203 centre ~845, man ~37, disc ~40).
	var scale1640 := MatchScreen.board_scale_for(Vector2(720, 1640))
	var board_w := 680.0 * scale1640
	var coin_px := 2.0 * CarromPhysics.COIN_R * scale1640
	var disc_px := 2.0 * CarromPhysics.STRIKER_R * scale1640
	var centre1640 := CarromPhysics.BOARD_CENTER.y \
		+ MatchScreen.board_drop_for(Vector2(720, 1640))
	print("INFO board_w=", board_w, " coin_px=", coin_px,
		" disc_px=", disc_px, " centre1640=", centre1640)
	_check("board near edge-to-edge like screenshot (706)",
		board_w >= 700.0 and board_w <= 716.0, str(board_w))
	_check("pieces clearly readable, near screenshot size (37)",
		coin_px >= 32.0 and coin_px <= 38.0, str(coin_px))
	# Dec 19 (user order + ICF ratios he supplied): disc is a
	# bit bigger than the pieces, clearly — d44 design px,
	# ~46 on screen vs coin ~37. Supersedes the Dec 18 ~40.
	_check("disc clearly bigger than pieces (~46, Dec 19 order)",
		disc_px >= 44.0 and disc_px <= 48.0
			and disc_px >= coin_px * 1.25, str(disc_px))
	# Dec 19 night (user 21:14: board itself up to where YOUR
	# TURN was): centre ~676, was ~845 — see board_drop_for.
	_check("tall phone board raised to label band (~676, Dec 19)",
		absf(centre1640 - 676.0) < 6.0, str(centre1640))
	_check("1280 design layout unchanged (drop 64)",
		MatchScreen.board_drop_for(Vector2(720, 1280)) == 64.0)
	# Full cluster starts touching, never overlapping (both setups).
	for setup_name in ["classic", "discpool2", "discpool4"]:
		var pieces: Array
		if setup_name == "classic":
			pieces = CarromPhysics.setup_pieces()
		elif setup_name == "discpool2":
			pieces = CarromPhysics.setup_pieces_discpool(2)
		else:
			pieces = CarromPhysics.setup_pieces_discpool(4)
		var worst := -999.0
		for i in range(pieces.size()):
			for j in range(i + 1, pieces.size()):
				var a: Dictionary = pieces[i]
				var b: Dictionary = pieces[j]
				if String(a["kind"]) == "striker" \
						or String(b["kind"]) == "striker":
					continue
				var overlap: float = float(a["r"]) + float(b["r"]) \
					- (a["pos"] as Vector2).distance_to(b["pos"])
				worst = maxf(worst, overlap)
		_check("%s cluster no overlap at setup" % setup_name,
			worst <= 0.01, "worst=%s" % str(worst))

	# --- 4. Turn time 25 s everywhere.
	_check("online fixed turn 25s",
		MatchScreen.TURN_TIME_SECONDS == 25.0)
	_check("solo standard disc 25s, paid bonus kept (diamond 30)",
		ShopData.shot_time("classic") == 25.0
		and ShopData.shot_time("striker01") == 25.0
		and ShopData.shot_time("diamond") == 30.0
		and ShopData.shot_time("striker20") == 29.0,
		"%s %s %s" % [ShopData.shot_time("classic"),
			ShopData.shot_time("diamond"),
			ShopData.shot_time("striker20")])
	var howto_text := FileAccess.get_file_as_string(
		"res://scripts/howto.gd")
	var equip_text := FileAccess.get_file_as_string(
		"res://scripts/equipment_screen.gd")
	_check("on-screen text matches 25s (How to Play + equipment)",
		howto_text.contains("25 seconds per shot")
		and equip_text.contains("fixed 25s")
		and not equip_text.contains("fixed 20s"))

	# --- 3a. Smoothness, pure: interpolation + aim pacing.
	var view := BoardView.new()
	add_child(view)
	var fp := CarromPhysics.make_piece("white", Vector2(200, 200))
	fp["prev_pos"] = Vector2(182.5, 200) # one hard-max step behind
	view.interp_active = true
	var mono := true
	var last_x := -1.0
	for alpha in [0.0, 0.25, 0.5, 0.75, 1.0]:
		view.interp_fraction_override = alpha
		var rx: float = view.render_pos(fp).x
		if rx < last_x:
			mono = false
		last_x = rx
	_check("render interpolation monotonic prev->pos", mono
		and absf(last_x - 200.0) < 0.01)
	view.interp_fraction_override = -1.0
	# Aim focus pacing is time-based: 0.5 s at 60 Hz == at 120 Hz.
	var a60 := 80.0
	for i in range(30):
		a60 = BoardView.aim_slow_adjust(a60, 128.0, 1.0 / 60.0)
	var a120 := 80.0
	for i in range(60):
		a120 = BoardView.aim_slow_adjust(a120, 128.0, 1.0 / 120.0)
	_check("aim adjustment same speed at 60/120 Hz",
		absf(a60 - a120) < 1.0, "60=%s 120=%s" % [a60, a120])
	# Trail points are distance-paced, not frame-paced.
	var tp := CarromPhysics.make_piece("striker", Vector2(100, 590))
	tp["vel"] = Vector2(1000, 0)
	view.pieces = [tp]
	view.interp_active = false
	for i in range(30):
		tp["pos"] = (tp["pos"] as Vector2) + Vector2(1000.0 / 60.0, 0)
		view._process(1.0 / 60.0)
	var spacing_ok := view._trail.size() >= 25
	for i in range(1, view._trail.size()):
		if (view._trail[i]["pos"] as Vector2).distance_to(
				view._trail[i - 1]["pos"]) < 9.9:
			spacing_ok = false
	_check("fast disc trail distance-paced (~10px spacing)",
		spacing_ok, "points=%d" % view._trail.size())
	view.queue_free()
	await _frames(2)

	# --- 3b. Fast shot: no tunnelling, settles separated.
	var striker := CarromPhysics.make_piece("striker",
		Vector2(360, 760))
	striker["vel"] = Vector2(0, -CarromPhysics.HARD_MAX_SPEED)
	var coin := CarromPhysics.make_piece("white", Vector2(360, 590))
	var pair := [striker, coin]
	var hit_coin := false
	var max_render_step := 0.0
	for i in range(240):
		var before: Vector2 = striker["pos"]
		CarromPhysics.step(pair, CarromPhysics.FIXED_DT)
		max_render_step = maxf(max_render_step,
			before.distance_to(striker["pos"]))
		if (coin["vel"] as Vector2).length() > 50.0 \
				or not bool(coin["active"]):
			hit_coin = true
			break
	_check("full-power shot hits coin, never tunnels", hit_coin)
	var break_pieces := CarromPhysics.setup_pieces()
	var bs: Dictionary = break_pieces[break_pieces.size() - 1]
	bs["vel"] = Vector2(0.12, -1).normalized() \
		* CarromPhysics.HARD_MAX_SPEED
	CarromPhysics.simulate(break_pieces, 10.0)
	var worst2 := -999.0
	for i in range(break_pieces.size()):
		for j in range(i + 1, break_pieces.size()):
			var a2: Dictionary = break_pieces[i]
			var b2: Dictionary = break_pieces[j]
			if bool(a2["active"]) and bool(b2["active"]):
				worst2 = maxf(worst2, float(a2["r"])
					+ float(b2["r"]) - (a2["pos"] as Vector2)
					.distance_to(b2["pos"]))
	_check("hardest break settles, cluster separated",
		CarromPhysics.all_stopped(break_pieces) and worst2 <= 1.0,
		"worst=%s" % str(worst2))

	# --- Live match: geometry + slider-only + timer.
	var m := MatchScreen.new()
	m.setup("solo", 0, 0, "BOT", 1, null, 0)
	add_child(m)
	await _frames(25)
	m.rules_state["turn"] = m.local_seat
	m.phase = "place"
	m._place_striker_for_turn()
	m._refresh_slider_state()
	m.turn_time_left = 999.0 # freeze clock for the checks/shots
	if m._turn_banner != null:
		m._turn_banner.visible = false
	if m._msg_pill != null:
		m._msg_pill.visible = false
	await _frames(5)
	_check("live turn clock starts at 25s base",
		m._shot_time() == 25.0, str(m._shot_time()))
	var board := _find(m, "BoardImage") as Control
	var slider := _find(m, "StrikerSlider") as Control
	var brect := board.get_global_rect()
	var srect := slider.get_global_rect()
	print("INFO board=", brect, " slider=", srect, " vp=", vp)
	_check("board edge-to-edge, centred, not clipped",
		brect.position.x <= 6.0 and brect.end.x >= vp.x - 6.0
		and absf(brect.get_center().x - vp.x * 0.5) < 2.0
		and brect.position.y > 200.0, str(brect))
	_check("board bottom clears slider strip",
		brect.end.y < srect.position.y,
		"board_end=%s strip=%s" % [brect.end.y, srect.position.y])
	_check("slider strip clears power bar",
		srect.end.y < vp.y - 154.0 + 1.0,
		"strip_end=%s power_top=%s" % [srect.end.y, vp.y - 154.0])
	var chat_b := _find(m, "ChatButton") as Button
	var menu_b := _find(m, "MenuButton") as Button
	_check("chat/menu clear of slider strip",
		chat_b.get_global_rect().end.y <= srect.position.y + 1.0
		and menu_b.get_global_rect().end.y <= srect.position.y + 1.0,
		"chat_end=%s strip_top=%s" % [
			chat_b.get_global_rect().end.y, srect.position.y])
	if vp.y > 1500.0:
		_check("tall screen board centre lifted (Dec 19)",
			# Dec 19 night: centre ~676/1640 = 0.412 of height.
			absf(brect.get_center().y - vp.y * 0.412) < 40.0,
			"centre=%s vp=%s" % [brect.get_center().y, vp.y])
	await _shot("match-size-" + tag + ".png")

	# Slider: press far from handle = NO jump; drag = exact 1:1.
	var x0: float = m._striker["pos"].x
	slider._gui_input(_touch(Vector2(560, slider.track_y_local), true))
	_check("slider tap far from handle does not jump disc",
		absf(float(m._striker["pos"].x) - x0) < 0.01,
		"x0=%s now=%s" % [x0, m._striker["pos"].x])
	var xs: Array = [float(m._striker["pos"].x)]
	for step in range(1, 11):
		slider._input(_drag_ev(Vector2(560 - step * 20,
			srect.position.y - 120.0)))
		xs.append(float(m._striker["pos"].x))
	var smooth := true
	for i in range(1, xs.size()):
		var d: float = xs[i - 1] - xs[i]
		# 20px finger on a 460px track = 20/460 of the 388px
		# baseline = ~16.9px disc travel, every step alike.
		if d < 15.0 or d > 19.0:
			smooth = false
	_check("slider drag smooth, disc follows exactly 1:1",
		smooth, "xs=%s" % str(xs))
	slider._input(_touch(Vector2(360, srect.position.y - 120.0),
		false))
	await _shot("match-slider-" + tag + ".png")

	# Board drag must NOT position: baseline press + drag = nothing.
	var x1: float = m._striker["pos"].x
	m._unhandled_input(_touch(m._to_screen_pos(Vector2(500, 799)),
		true))
	m._unhandled_input(_drag_ev(m._to_screen_pos(Vector2(450, 799))))
	_check("board baseline drag does not move disc",
		not m._dragging
		and absf(float(m._striker["pos"].x) - x1) < 0.01,
		"dragging=%s x=%s" % [m._dragging, m._striker["pos"].x])
	m._unhandled_input(_touch(m._to_screen_pos(Vector2(450, 799)),
		false))
	# Disc sideways drag = aim pull only, disc stays put; pull back
	# to the disc cancels cleanly, release fires nothing.
	var sp: Vector2 = m._striker["pos"]
	m._unhandled_input(_touch(m._to_screen_pos(sp), true))
	m._unhandled_input(_drag_ev(m._to_screen_pos(sp + Vector2(110, 0))))
	_check("disc sideways drag aims, disc does not slide",
		m._drag_mode == "aim"
		and (m._striker["pos"] as Vector2).distance_to(sp) < 0.01
		and m._aim_dir.distance_to(Vector2(-1, 0)) < 0.05,
		"mode=%s pos=%s dir=%s" % [m._drag_mode,
			m._striker["pos"], m._aim_dir])
	await _shot("match-aim-" + tag + ".png")
	m._unhandled_input(_drag_ev(m._to_screen_pos(sp)))
	m._unhandled_input(_touch(m._to_screen_pos(sp), false))
	_check("cancelled pull fires no shot",
		m.phase == "place" and m._aim_power == 0.0,
		"phase=%s power=%s" % [m.phase, m._aim_power])
	_check("drag_mode_for_press: baseline is not a slide",
		MatchScreen.drag_mode_for_press(Vector2(360, 799),
			Vector2(200, 799), 0) == ""
		and MatchScreen.drag_mode_for_press(Vector2(151, 590),
			Vector2(151, 400), 2) == ""
		and MatchScreen.drag_mode_for_press(Vector2(360, 799),
			Vector2(360, 799), 0) == "aim")

	m.queue_free()
	await _frames(3)
	for k in snap:
		Save.set(k, snap[k])
	Save.save()
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
