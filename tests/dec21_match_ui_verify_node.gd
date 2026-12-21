extends Node
## Dec 21 verify (user faults 3-6): premium royal turn timer
## top-left above the board (2p/4p/freestyle, bands, dim/freeze),
## authority turn queued while a shot is still rolling here and
## applied after settle (snapshot ease first, time as sent),
## shorter pull to full power, and EVERY profile pic tappable
## (2p both, 4p all four exact seats, 2p->4p conversion too).
## Screenshots at 720x1640, NO APK.
## xvfb-run godot --resolution 720x1640 --path . \
##   res://tests/dec21_match_ui_verify.tscn -- <outdir>
## Headless logic: godot --headless --path . \
##   res://tests/dec21_match_ui_verify.tscn -- <outdir>
var OUT := "/tmp/dec21matchui"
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
	if img != null and img.get_width() > 0:
		img.save_png(OUT + "/" + nm)
		print("SHOT: ", nm, " ", img.get_size())
	else:
		print("SHOT-SKIP (no image, headless?): ", nm)

func _find(root: Node, nm: String) -> Node:
	if root.name == nm:
		return root
	for c in root.get_children():
		var hit := _find(c, nm)
		if hit != null:
			return hit
	return null

## Real tap through the viewport GUI input path at a control's
## centre (press + release), like a finger on the pic.
func _tap(ctrl: Control) -> void:
	var centre := ctrl.get_global_rect().get_center()
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = centre
		ev.global_position = centre
		get_viewport().push_input(ev, true) # local coords
		await _frames(3)
	await _frames(6)

func _close_popup(m: Node) -> bool:
	var close_btn := _find(m, "ProfileClose") as Button
	if close_btn == null:
		return false
	await _tap(close_btn)
	await _frames(5)
	return _find(m, "ProfilePopup") == null

func _popup_name(m: Node) -> String:
	var l := _find(m, "ProfileName") as Label
	return l.text if l != null else "<none>"

func _timer_checks(m: MatchScreen, tag: String) -> void:
	var t := _find(m, "TurnTimerRoyal") as Control
	_check(tag + ": TurnTimerRoyal exists", t != null)
	if t == null:
		return
	_check(tag + ": timer visible, mouse IGNORE, 104x44",
		t.visible and t.mouse_filter == Control.MOUSE_FILTER_IGNORE
		and absf(t.size.x - 104.0) < 1.0
		and absf(t.size.y - 44.0) < 1.0,
		"size=%s filter=%s" % [t.size, t.mouse_filter])
	# Offsets, not global rects: the HUD pop-in animation
	# scales both pills transiently (headless frames are fast).
	var pill_mid := (m._turn_pill.offset_top
		+ m._turn_pill.offset_bottom) * 0.5
	_check(tag + ": timer top-left at pill height, clears pill",
		t.offset_left <= 12.0 and t.offset_right == 112.0
		and absf((t.offset_top + t.offset_bottom) * 0.5
			- pill_mid) < 0.01,
		"timer offsets=%s..%s pill_mid=%f" % [t.offset_left,
			t.offset_right, pill_mid])

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		OUT = args[0]
	DirAccess.make_dir_recursive_absolute(OUT)
	var snap := {}
	for k in ["player_name", "xp", "coins", "tutorial_seen",
			"world_rank", "equipped_striker", "equipped_puck",
			"pending_stake"]:
		snap[k] = Save.get(k)
	Save.player_name = "Buddhika"
	Save.xp = 24 * 500 + 240
	Save.coins = 125000
	Save.tutorial_seen = true
	Save.world_rank = 0
	Save.equipped_striker = "striker01"
	Save.equipped_puck = "puckset01"

	# --- 5) pull curve pins (Dec 21: full at 240, low end same) ---
	_check("pull_power 0 -> 0", MatchScreen.pull_power(0.0) == 0.0)
	_check("pull_power 60 -> 0.214 (old len/280)",
		absf(MatchScreen.pull_power(60.0) - 60.0 / 280.0) < 0.001,
		str(MatchScreen.pull_power(60.0)))
	_check("pull_power 120 -> 0.429 (knee, old len/280)",
		absf(MatchScreen.pull_power(120.0) - 120.0 / 280.0) < 0.001,
		str(MatchScreen.pull_power(120.0)))
	_check("pull_power 180 -> 0.714 (steepened)",
		absf(MatchScreen.pull_power(180.0) - 0.7142857) < 0.001,
		str(MatchScreen.pull_power(180.0)))
	_check("pull_power 240 -> 1.0 full",
		MatchScreen.pull_power(240.0) == 1.0)
	_check("pull_power 280 -> 1.0 (clamped)",
		MatchScreen.pull_power(280.0) == 1.0)

	# --- 3+6) 2p solo: timer + both profile taps ---
	var m := MatchScreen.new()
	m.setup("solo", 1, 0, "BOT", 4, null, 0, 0, 0, true, false,
		"classic")
	add_child(m)
	await _frames(20)
	_timer_checks(m, "2p")
	m.phase = "place"
	m.rules_state["turn"] = m.local_seat
	m.turn_time_max = 25.0
	m.turn_time_left = 19.6
	m._refresh_turn_timer()
	_check("2p timer shows ceil seconds + fraction",
		m._turn_timer.seconds_shown == 20
		and absf(m._turn_timer.fraction_shown - 19.6 / 25.0) < 0.01
		and not m._turn_timer.dimmed,
		"secs=%d frac=%f dim=%s" % [m._turn_timer.seconds_shown,
			m._turn_timer.fraction_shown, m._turn_timer.dimmed])
	_check("2p timer gold above 10s",
		m._turn_timer.current_color
			== MatchScreen.TurnTimerRoyal.band_color(19.6))
	m.turn_time_left = 9.6
	m._refresh_turn_timer()
	_check("2p timer orange at <=10s",
		m._turn_timer.current_color
			== MatchScreen.TurnTimerRoyal.band_color(9.6)
		and m._turn_timer.seconds_shown == 10)
	m.turn_time_left = 4.6
	m._refresh_turn_timer()
	_check("2p timer red at <=5s",
		m._turn_timer.current_color
			== MatchScreen.TurnTimerRoyal.band_color(4.6)
		and m._turn_timer.seconds_shown == 5)
	# Frozen + dimmed while shooting.
	m.turn_time_left = 15.0
	m.phase = "shooting"
	m._refresh_turn_timer()
	var dim_shooting: bool = m._turn_timer.dimmed
	m._process(0.5)
	_check("2p timer frozen+dimmed while shooting",
		dim_shooting and m.turn_time_left == 15.0
		and m._turn_timer.seconds_shown == 15,
		"left=%f secs=%d" % [m.turn_time_left,
			m._turn_timer.seconds_shown])
	# Dec 21 night (user): bot turn counts down undimmed too —
	# both players see the timing in every match.
	m.phase = "place"
	m.rules_state["turn"] = 1 - m.local_seat
	m._refresh_turn_timer()
	var dim_bot: bool = m._turn_timer.dimmed
	m._ai_stage = 1 # keep the bot from rolling a shot in _process
	m._ai_shot = {"dir": Vector2.DOWN, "power": 0.5,
		"striker_x": 360.0}
	m._ai_plan = CarromAI.human_plan(m._ai_shot, 1, 360.0)
	m._ai_t = 0.0
	m._process(0.5)
	_check("2p timer counts down undimmed on solo bot turn",
		not dim_bot and absf(m.turn_time_left - 14.5) < 0.001,
		"left=%f dim=%s" % [m.turn_time_left, dim_bot])
	m.rules_state["turn"] = m.local_seat
	m.turn_time_left = 18.4
	m._update_hud()
	await _frames(5)
	await _shot("timer-2p.png")
	var tap_me := _find(m, "ProfileTapMe") as Button
	var tap_opp := _find(m, "ProfileTapOpp") as Button
	_check("2p both profile taps exist",
		tap_me != null and tap_opp != null)
	await _tap(tap_me)
	_check("2p my pic tap opens my profile",
		_popup_name(m) == "Buddhika", _popup_name(m))
	_check("2p my popup closes cleanly", await _close_popup(m))
	await _tap(tap_opp)
	_check("2p opp pic tap opens opp profile",
		_popup_name(m) == "BOT", _popup_name(m))
	await _shot("profile-2p-popup.png")
	_check("2p opp popup closes cleanly", await _close_popup(m))
	m.queue_free()
	await _frames(5)

	# --- 3) freestyle shares the HUD + timer ---
	var mf := MatchScreen.new()
	mf.setup("solo", 1, 0, "BOT", 4, null, 0, 0, 0, true, false,
		"freestyle")
	add_child(mf)
	await _frames(20)
	_timer_checks(mf, "freestyle")
	mf.phase = "place"
	mf.rules_state["turn"] = mf.local_seat
	mf.turn_time_max = 25.0
	mf.turn_time_left = 12.4
	mf._refresh_turn_timer()
	_check("freestyle timer updates",
		mf._turn_timer.seconds_shown == 13
		and not mf._turn_timer.dimmed)
	mf.phase = "shooting"
	mf._refresh_turn_timer()
	_check("freestyle timer dims while shooting",
		mf._turn_timer.dimmed)
	mf.queue_free()
	await _frames(5)

	# --- 4) queued turn/state while shooting (online, non-auth) ---
	var mo := MatchScreen.new()
	mo.setup("online", 0, 0, "Vishan", 5, null, 1, 0, 0, false,
		true, "classic")
	add_child(mo)
	await _frames(20)
	_check("online test phone is non-authority",
		not mo._is_turn_authority())
	mo.is_break = false
	mo.rules_state["turn"] = 1 # opponent shooting (my frame)
	mo.phase = "shooting"
	mo.turn_time_max = 25.0
	mo.turn_time_left = 7.0
	mo._remote_shot_in_flight = true
	var striker_before: Vector2 = mo._striker["pos"]
	# Shooter/authority snapshot first (sender frame: turn 1 = me),
	# then the authority turn (sender frame turn 1 = me, 19 s left).
	var st := mo._serialize_state()
	st["seq"] = 7
	st["from_seat"] = 1
	# Sender frame throughout: authority broke (seat 0 there),
	# turn passes to me (seat 1 there). Translation flips both.
	(st["rules"] as Dictionary)["turn"] = 1
	(st["rules"] as Dictionary)["breaker"] = 0
	mo._on_remote_state(st)
	mo._on_turn_message({"turn": 1, "time_left": 19.0,
		"time_max": 25.0, "seq": 5, "from_seat": 1,
		"reason": "pass"})
	_check("queued turn NOT applied while shooting",
		int(mo.rules_state["turn"]) == 1 and mo.phase == "shooting"
		and mo.turn_time_left == 7.0
		and (mo._striker["pos"] as Vector2) == striker_before
		and not mo._pending_turn_message.is_empty()
		and not mo._pending_remote_state.is_empty(),
		"turn=%s left=%f" % [mo.rules_state["turn"],
			mo.turn_time_left])
	# Settle: resolve applies snapshot ease, then queued turn.
	for pc in mo.pieces:
		(pc as Dictionary)["vel"] = Vector2.ZERO
	mo.phase = "settling"
	mo._resolve_shot()
	_check("queued turn applied after settle, time as sent",
		mo.phase == "place" and int(mo.rules_state["turn"]) == 0
		and mo.turn_time_left == 19.0
		and mo._pending_turn_message.is_empty()
		and mo._pending_remote_state.is_empty(),
		"phase=%s turn=%s left=%f" % [mo.phase,
			mo.rules_state["turn"], mo.turn_time_left])
	# Local drag gated while the snapshot ease runs.
	if not mo._remote_sync_targets.is_empty():
		var press := InputEventMouseButton.new()
		press.button_index = MOUSE_BUTTON_LEFT
		press.pressed = true
		press.position = mo._to_screen_pos(mo._striker["pos"])
		mo._unhandled_input(press)
		_check("local drag gated during snapshot ease",
			not mo._dragging)
	else:
		_check("local drag gated during snapshot ease", false,
			"ease already finished — gate untested")
	# Next remote shot gated on the ease, plays when it lands.
	mo.rules_state["turn"] = 1
	var cur: Vector2 = mo._striker["pos"]
	var sender_pos := MatchScreen._mirror_board_pos(cur)
	mo._on_remote_shot({"sx": sender_pos.x, "sy": sender_pos.y,
		"seat": 0, "dx": 0.0, "dy": -1.0, "power": 0.4,
		"spd": 300.0, "seq": 9, "from_seat": 1})
	_check("remote shot gated during snapshot ease",
		mo.phase == "place"
		and not mo._pending_remote_shot.is_empty(),
		"phase=%s" % mo.phase)
	# Poll: at Xvfb frame rates the shot can settle inside a
	# fixed frame wait; catch the shooting phase as it starts.
	var saw_shooting := false
	for i in range(300):
		await get_tree().process_frame
		if mo.phase == "shooting":
			saw_shooting = true
			break
	_check("gated remote shot plays after ease lands",
		saw_shooting, "phase=%s" % mo.phase)
	# Stale shooter-seq turn dropped (shot 3 < known shot 9).
	for pc2 in mo.pieces:
		(pc2 as Dictionary)["vel"] = Vector2.ZERO
	mo.phase = "settling"
	mo._resolve_shot()
	var turn_before := int(mo.rules_state["turn"])
	mo._on_turn_message({"turn": 0, "time_left": 22.0,
		"time_max": 25.0, "seq": 6, "from_seat": 1,
		"reason": "pass", "shot_seq": 3, "shot_seat": 0})
	_check("stale shot_seq turn dropped",
		int(mo.rules_state["turn"]) == turn_before
		and mo.turn_time_left != 22.0,
		"turn=%s left=%f" % [mo.rules_state["turn"],
			mo.turn_time_left])
	# Settle failsafe: queued turn force-applies at ~12 s.
	mo.rules_state["turn"] = 0
	mo.phase = "shooting"
	mo._shooting_elapsed = 11.9
	mo._on_turn_message({"turn": 0, "time_left": 22.0,
		"time_max": 25.0, "seq": 7, "from_seat": 1,
		"reason": "pass", "shot_seq": 9, "shot_seat": 0})
	_check("failsafe turn queued while shooting",
		int(mo.rules_state["turn"]) == 0
		and not mo._pending_turn_message.is_empty())
	mo._tick_shooting_failsafe(0.2)
	_check("failsafe force-settles + applies queued turn",
		mo.phase == "place" and int(mo.rules_state["turn"]) == 1
		and mo.turn_time_left == 22.0,
		"phase=%s turn=%s left=%f" % [mo.phase,
			mo.rules_state["turn"], mo.turn_time_left])
	mo.queue_free()
	await _frames(5)

	# --- 6) 2p -> 4p conversion path gets taps + timer move ---
	var mc := MatchScreen.new()
	mc.setup("solo", 1, 0, "BOT", 4, null, 0, 0, 0, true, false,
		"classic")
	add_child(mc)
	await _frames(15)
	mc.setup_4p([
		{"name": "Buddhika", "level": 25, "stake": 0, "seat": 0},
		{"name": "Amal", "level": 20, "stake": 0, "seat": 1},
		{"name": "Nimal", "level": 22, "stake": 0, "seat": 2},
		{"name": "Saman", "level": 18, "stake": 0, "seat": 3}],
		0, 0, null, true, "classic")
	await _frames(15)
	var conv_ok := true
	for slot in range(4):
		if _find(mc, "ProfileTap4_%d" % slot) == null:
			conv_ok = false
	_check("conversion path: all 4 profile taps exist", conv_ok)
	_timer_checks(mc, "converted-4p")
	mc.queue_free()
	await _frames(5)

	# --- 3+6) native 4p: timer + all four exact-seat taps ---
	var m4 := MatchScreen.new()
	m4.setup_4p([
		{"name": "Buddhika", "level": 25, "stake": 0, "seat": 0},
		{"name": "Amal", "level": 20, "stake": 0, "seat": 1},
		{"name": "Nimal", "level": 22, "stake": 0, "seat": 2},
		{"name": "Saman", "level": 18, "stake": 0, "seat": 3}],
		0, 0, null, true, "classic")
	add_child(m4)
	await _frames(20)
	_timer_checks(m4, "4p")
	m4.turn_time_left = 24.0
	m4._refresh_turn_timer()
	_check("4p timer updates",
		m4._turn_timer.seconds_shown == 24)
	await _shot("timer-4p.png")
	# Slot order [me, partner(seat2), opp(seat1), opp(seat3)].
	var expected := ["Buddhika", "Nimal", "Amal", "Saman"]
	for slot in range(4):
		m4.turn_time_left = 24.0
		var tap := _find(m4, "ProfileTap4_%d" % slot) as Button
		_check("4p ProfileTap4_%d exists" % slot, tap != null)
		if tap == null:
			continue
		await _tap(tap)
		_check("4p slot %d tap opens %s" % [slot, expected[slot]],
			_popup_name(m4) == expected[slot], _popup_name(m4))
		if slot == 1:
			await _shot("profile-4p-popup.png")
		_check("4p slot %d popup closes cleanly" % slot,
			await _close_popup(m4))
	m4.queue_free()
	await _frames(5)

	for k in snap:
		Save.set(k, snap[k])
	Save.save()
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
