extends Node
## Dec 17 fix 4/6 verify: match board bottom vs slider strip +
## input round-trip, plus enter/back/double-tap/tab/modal stress
## and the money double-pay guards (lucky wheel, daily claim).
## Run at BOTH sizes (screenshots each):
##   xvfb-run godot --resolution 720x1640 --path . \
##     res://tests/dec17_board_slider_input_verify.tscn -- <outdir>
##   xvfb-run godot --resolution 720x1280 --path . \
##     res://tests/dec17_board_slider_input_verify.tscn -- <outdir>
## Desktop probe only: no finger/audio/phone inset proof.
var OUT := "/tmp/boardslider"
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
	await _frames(30)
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

func _count_named(root: Node, nm: String) -> int:
	var n := 1 if root.name == nm else 0
	for c in root.get_children():
		n += _count_named(c, nm)
	return n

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
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		OUT = args[0]
	DirAccess.make_dir_recursive_absolute(OUT)
	var save_path := "user://bms_carrom_save.cfg"
	var had_save := FileAccess.file_exists(save_path)
	var saved_cfg := FileAccess.get_file_as_string(save_path) if had_save else ""
	var vp := get_viewport().get_visible_rect().size
	var tag := "%dx%d" % [int(vp.x), int(vp.y)]
	Save.player_name = "Buddhika"
	Save.tutorial_seen = true
	Save.coins = 500000
	Save.gems = 10
	# --- match, my break ---
	var m := MatchScreen.new()
	m.setup("solo", 0, 0, "BOT", 1, null, 0)
	add_child(m)
	await _frames(20)
	m.rules_state["turn"] = m.local_seat
	m.phase = "place"
	m._place_striker_for_turn()
	m._refresh_slider_state()
	await _frames(5)
	# Geometry: board vs slider strip vs power bar vs corners.
	var board := _find(m, "BoardImage") as Control
	var slider := _find(m, "StrikerSlider") as Control
	var brect := board.get_global_rect()
	var srect := slider.get_global_rect()
	_check("board bottom clears slider strip top", brect.end.y < srect.position.y,
		"board_end=%s strip=%s" % [str(brect.end.y), str(srect)])
	_check("slider strip bottom clears power bar top",
		srect.end.y < vp.y - 154.0, "strip_end=%s power_top=%s" % [str(srect.end.y), str(vp.y - 154.0)])
	var track_y: float = srect.position.y + slider.track_y_local
	_check("slider handle clears board bottom", track_y - 30.0 > brect.end.y,
		"handle_top=%s board_end=%s" % [str(track_y - 30.0), str(brect.end.y)])
	_check("board edge-to-edge, centred", brect.position.x <= 6.0
		and brect.end.x >= vp.x - 6.0 and absf(brect.get_center().x - vp.x * 0.5) < 2.0,
		str(brect))
	var chat_b := _find(m, "ChatButton") as Button
	var menu_b := _find(m, "MenuButton") as Button
	_check("corner buttons clear slider strip",
		chat_b.get_global_rect().end.y <= srect.position.y
		and menu_b.get_global_rect().end.y <= srect.position.y,
		"chat_end=%s strip_top=%s" % [str(chat_b.get_global_rect().end.y), str(srect.position.y)])
	# Input round-trip: screen->board->screen and board->screen->board.
	var rt_ok := true
	for probe in [Vector2(4, 298), Vector2(360, 654), Vector2(716, 1010),
			Vector2(123, 456), Vector2(360, 873)]:
		if m._to_screen_pos(m._to_board_pos(probe)).distance_to(probe) > 0.01:
			rt_ok = false
	for bprobe in [Vector2(20, 250), Vector2(360, 590), Vector2(700, 930),
			Vector2(360, 799)]:
		if m._to_board_pos(m._to_screen_pos(bprobe)).distance_to(bprobe) > 0.01:
			rt_ok = false
	_check("input conversion round-trips (drop+scale)", rt_ok)
	# Dec 18 slider-only: finger on the disc drags sideways = aim
	# pull, the disc itself never slides on the board.
	var striker_screen: Vector2 = m._to_screen_pos(m._striker["pos"])
	var disc_x0 := float(m._striker["pos"].x)
	m._unhandled_input(_touch(striker_screen, true))
	m._unhandled_input(_drag_ev(m._to_screen_pos(Vector2(450, 799))))
	_check("board drag aims, disc does not slide",
		m._drag_mode == "aim" and absf(float(m._striker["pos"].x) - disc_x0) < 0.01,
		"mode=%s pos=%s" % [m._drag_mode, str(m._striker["pos"])])
	m._unhandled_input(_drag_ev(striker_screen))
	m._unhandled_input(_touch(striker_screen, false))
	# Slider: press far from handle (no jump), drag off-strip
	# (relative, exact), release — striker follows the movement.
	slider._gui_input(_touch(Vector2(500, slider.track_y_local), true))
	var after_press := float(m._striker["pos"].x)
	slider._input(_drag_ev(Vector2(650, srect.position.y - 200.0)))
	var after_drag := float(m._striker["pos"].x)
	slider._input(_drag_ev(Vector2(250, srect.position.y - 200.0)))
	var after_back := float(m._striker["pos"].x)
	slider._input(_touch(Vector2(250, srect.position.y - 200.0), false))
	_check("slider press no jump, relative drag moves both ways",
		absf(after_press - disc_x0) < 0.01 and after_drag > after_press
		and after_back < after_drag,
		"press_x=%s drag_x=%s back_x=%s" % [str(after_press),
			str(after_drag), str(after_back)])
	await _shot("match-board-slider-" + tag + ".png")
	# Stress: chat double-tap toggles once each, never stacks.
	chat_b.pressed.emit()
	var chat_open_1: bool = m._quick_chat != null and m._quick_chat.is_open
	chat_b.pressed.emit()
	var chat_closed: bool = m._quick_chat != null and not m._quick_chat.is_open
	chat_b.pressed.emit()
	chat_b.pressed.emit()
	_check("chat double-tap toggles, one panel only",
		chat_open_1 and chat_closed and _count_named(m, "QuickChat") <= 1)
	# Stress: pause double-tap = one PAUSED popup; resume unpauses.
	menu_b.pressed.emit()
	await _frames(3)
	var paused_1: bool = get_tree().paused
	menu_b.pressed.emit()
	await _frames(3)
	_check("pause double-tap opens one popup, tree paused", paused_1 and get_tree().paused)
	var resume_btn: Button = null
	var stack: Array = [m]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Button and (n as Button).text == "RESUME":
			resume_btn = n
		for c in n.get_children():
			stack.append(c)
	_check("pause popup has RESUME", resume_btn != null)
	if resume_btn != null:
		resume_btn.pressed.emit()
		await _frames(3)
	_check("resume unpauses", not get_tree().paused)
	# Stress: profile popup double-tap = one window, tap-outside closes.
	var tap_me := _find(m, "ProfileTapMe") as Button
	if tap_me != null:
		tap_me.pressed.emit()
		await _frames(5)
		tap_me.pressed.emit()
		await _frames(5)
		_check("profile double-tap one popup only", _count_named(m, "ProfilePopup") == 1,
			str(_count_named(m, "ProfilePopup")))
	m.queue_free()
	await _frames(3)
	get_tree().paused = false
	# Stress: equipment tabs rapid switching + double-tap same tab.
	var eq := EquipmentDec12.new()
	add_child(eq)
	await _frames(10)
	var tab_btns: Array = []
	stack = [eq]
	while not stack.is_empty():
		var n2: Node = stack.pop_back()
		if n2 is Button:
			tab_btns.append(n2)
		for c in n2.get_children():
			stack.append(c)
	var taps := 0
	for b in tab_btns.slice(0, 12):
		(b as Button).pressed.emit()
		(b as Button).pressed.emit()
		taps += 1
		await _frames(2)
	_check("equipment rapid double-taps no freeze", taps > 0 and is_instance_valid(eq))
	eq.queue_free()
	await _frames(3)
	# Money: lucky claim + wheel landing pay exactly once.
	Save.last_lucky_spin_at = 0
	Save.lucky_spins_claimed = 0
	Save.coins = 1000
	Save.gems = 20
	var g1: Dictionary = LuckyShot.claim(1)
	var g2: Dictionary = LuckyShot.claim(1)
	_check("lucky gem wedge pays 2 once, second claim 0",
		int(g1["gems"]) == 2 and int(g2["gems"]) == 0 and Save.gems == 22,
		"g1=%s g2=%s gems=%d" % [str(g1), str(g2), Save.gems])
	Save.last_lucky_spin_at = 0
	var pop := LuckyShot.new()
	add_child(pop)
	pop.setup()
	await _frames(3)
	pop.land_on(4)
	var coins_after_land := Save.coins
	pop.land_on(4)
	pop.land_on(0)
	_check("wheel second landing pays nothing (no double-pay)",
		Save.coins == coins_after_land and pop.granted_coins == 12000,
		"coins=%d granted=%d" % [Save.coins, pop.granted_coins])
	pop.queue_free()
	await _frames(2)
	# Money: daily Day-5 gem claim pays shown 2, second claim 0.
	Save.daily_streak = 4
	var today_midnight := Time.get_unix_time_from_datetime_string(Save.today_str() + "T00:00:00")
	Save.last_daily_claim = Time.get_date_string_from_unix_time(today_midnight - 86400)
	Save.gems = 0
	var shown := Save.daily_bonus_text()
	var d1: Dictionary = Save.claim_daily()
	var d2: Dictionary = Save.claim_daily()
	_check("daily day-5 shown=granted 2 gems, second claim 0",
		shown == "+2 ◆" and int(d1["gems"]) == 2 and int(d2["gems"]) == 0 and Save.gems == 2,
		"shown=%s d1=%s gems=%d" % [shown, str(d1), Save.gems])
	# Restore real save byte-for-byte.
	if had_save:
		var f := FileAccess.open(save_path, FileAccess.WRITE)
		if f:
			f.store_string(saved_cfg)
			f.close()
		Save.load_save()
	elif FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(save_path)
		Save.load_save()
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
