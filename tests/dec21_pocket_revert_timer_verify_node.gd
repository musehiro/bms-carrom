extends Node
## Dec 21 night (user): (1) v14.15 pocket cup/ring REJECTED —
## no added ring/cup on top, previous board pocket look
## exactly; yellow aim ring removed entirely (20 paintings
## differ, cannot centre exactly on every painted hole).
## Capture/physics centres stay aligned with the visible hole.
## (2) Turn countdown shows to BOTH players in EVERY match,
## counting down and ending on every turn — bot/freestyle/
## 4P/online included, no one-sided timer.
## xvfb-run godot --resolution 720x1640 --path . \
##   res://tests/dec21_pocket_revert_timer_verify.tscn -- <outdir>
var OUT := "/tmp/pocketrevert"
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
	await _frames(20)
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + "/" + nm)
	print("SHOT: ", nm, " ", img.get_size())

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		OUT = args[0]
	DirAccess.make_dir_recursive_absolute(OUT)
	_test_pocket_geometry()
	_test_edge_falls_all_pockets()
	await _test_timer_both_sides()
	await _test_screenshots()
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)

func _test_pocket_geometry() -> void:
	_check("sizes kept coin32 disc44 pocket46",
		CarromPhysics.COIN_R == 16.0 and CarromPhysics.STRIKER_R == 22.0
		and CarromPhysics.POCKET_R == 23.0)
	var centers := CarromPhysics.pocket_centers()
	_check("centres aligned inset 30 all 4",
		centers == [Vector2(84, 314), Vector2(636, 314),
			Vector2(84, 866), Vector2(636, 866)], str(centers))
	var coin := CarromPhysics.make_piece("white", Vector2.ZERO)
	_check("capture 28 / rim 44 unchanged",
		CarromPhysics.pocket_capture_radius(coin) == 28.0
		and CarromPhysics.pocket_rim_zone(coin) == 44.0)

func _test_edge_falls_all_pockets() -> void:
	var centers := CarromPhysics.pocket_centers()
	var inward := [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]
	for dist in [30.0, 38.0, 42.0]:
		var all_in := true
		for i in range(4):
			var c := CarromPhysics.make_piece("white",
				(centers[i] as Vector2) + (inward[i] as Vector2).normalized() * dist)
			var res := CarromPhysics.simulate([c], 3.0)
			if not (res["pocketed"] as Array).has("white") \
					or int(c.get("pocket_idx", -1)) != i:
				all_in = false
		_check("resting coin %dpx out falls at all 4 pockets" % int(dist), all_in)
	var all_stay := true
	for i in range(4):
		var c2 := CarromPhysics.make_piece("white",
			(centers[i] as Vector2) + (inward[i] as Vector2).normalized() * 47.0)
		CarromPhysics.simulate([c2], 1.0)
		if not bool(c2["active"]):
			all_stay = false
	_check("coin clear of hole (47px) rests at all 4", all_stay)

## One match instance, timer driven by hand: set the turn,
## run _process(0.5) with the bot plan parked, read the clock.
func _timer_ticks(m: MatchScreen, turn: int) -> bool:
	m.phase = "place"
	m.rules_state["turn"] = turn
	m.turn_time_max = 25.0
	m.turn_time_left = 15.0
	m._refresh_turn_timer()
	var undimmed: bool = not m._turn_timer.dimmed
	m._ai_stage = 1 # park the bot: plan exists, never fires here
	m._ai_shot = {"dir": Vector2.DOWN, "power": 0.5, "striker_x": 360.0}
	m._ai_plan = CarromAI.human_plan(m._ai_shot, 1, 360.0)
	m._ai_t = 0.0
	m._process(0.5)
	return undimmed and absf(m.turn_time_left - 14.5) < 0.001

func _test_timer_both_sides() -> void:
	var snap := {}
	for k in ["player_name", "coins", "tutorial_seen",
			"equipped_striker", "equipped_board", "equipped_puck"]:
		snap[k] = Save.get(k)
	Save.player_name = "Buddhika"
	Save.coins = 125000
	Save.tutorial_seen = true
	Save.equipped_striker = "striker01"
	Save.equipped_board = "board01"
	Save.equipped_puck = "puckset01"

	# Solo bot: my turn AND bot turn count down, undimmed.
	var m := MatchScreen.new()
	m.setup("solo", 1, 0, "BOT", 4, null, 0, 0, 0, true, false, "classic")
	add_child(m)
	await _frames(20)
	_check("solo my turn counts down undimmed",
		_timer_ticks(m, m.local_seat), "left=%f" % m.turn_time_left)
	_check("solo BOT turn counts down undimmed",
		_timer_ticks(m, 1 - m.local_seat), "left=%f" % m.turn_time_left)
	# Bot clock ending passes the turn + drops the stale plan.
	m.phase = "place"
	m.rules_state["turn"] = 1 - m.local_seat
	m.turn_time_max = 25.0
	m.turn_time_left = 0.2
	m._ai_stage = 1
	m._process(0.5)
	_check("bot timeout ends turn, plan reset, clock refilled",
		int(m.rules_state["turn"]) == m.local_seat
		and m._ai_stage == 0 and m.turn_time_left == m.turn_time_max,
		"turn=%s ai=%d left=%f" % [str(m.rules_state["turn"]),
			m._ai_stage, m.turn_time_left])
	m.queue_free()
	await _frames(5)

	# Freestyle bot: same both-sides clock.
	var mf := MatchScreen.new()
	mf.setup("solo", 1, 0, "BOT", 4, null, 0, 0, 0, true, false, "freestyle")
	add_child(mf)
	await _frames(20)
	_check("freestyle my turn counts down", _timer_ticks(mf, mf.local_seat))
	_check("freestyle BOT turn counts down",
		_timer_ticks(mf, 1 - mf.local_seat))
	mf.queue_free()
	await _frames(5)

	# 4P local bots: every seat's clock runs in front of me.
	var roster: Array = []
	for i in range(4):
		roster.append({"name": "P%d" % i, "level": 3, "stake": 0,
			"is_matchmaking_bot": i != 0})
	var m4 := MatchScreen.new()
	m4.setup_4p(roster, 0, 0, null, true, "classic", true)
	add_child(m4)
	await _frames(20)
	var all4 := true
	for seat in range(4):
		if not _timer_ticks(m4, seat):
			all4 = false
	_check("4P local bots: all 4 seats count down undimmed", all4)
	m4.queue_free()
	await _frames(5)

	# Online authority phone: opponent turn ticks (deciding).
	var ma := MatchScreen.new()
	ma.setup("online", 0, 0, "Vishan", 5, null, 0, 0, 0, false,
		true, "classic")
	add_child(ma)
	await _frames(20)
	ma.is_break = false
	ma._any_real_shot = true
	_check("online authority: my turn counts down",
		_timer_ticks(ma, ma.local_seat))
	_check("online authority: OPPONENT turn counts down",
		_timer_ticks(ma, 1 - ma.local_seat))
	ma.queue_free()
	await _frames(5)

	# Online non-authority phone: display clock ticks both turns.
	var mo := MatchScreen.new()
	mo.setup("online", 0, 0, "Vishan", 5, null, 1, 0, 0, false,
		true, "classic")
	add_child(mo)
	await _frames(20)
	mo.is_break = false
	mo._any_real_shot = true
	mo._remote_shot_in_flight = false
	_check("online peer: my turn display counts down",
		_timer_ticks(mo, mo.local_seat))
	_check("online peer: OPPONENT turn display counts down",
		_timer_ticks(mo, 1 - mo.local_seat))
	mo.queue_free()
	await _frames(5)

	for k in snap:
		Save.set(k, snap[k])

func _test_screenshots() -> void:
	var snap := {}
	for k in ["player_name", "coins", "tutorial_seen",
			"equipped_striker", "equipped_board", "equipped_puck"]:
		snap[k] = Save.get(k)
	Save.player_name = "Buddhika"
	Save.coins = 125000
	Save.tutorial_seen = true
	Save.equipped_striker = "striker01"
	Save.equipped_board = "board01"
	Save.equipped_puck = "puckset01"
	var m := MatchScreen.new()
	m.setup("solo", 1, 0, "BOT", 4, null, 0, 1000, 1000, true,
		false, "classic", {"board": "board01", "puck": "puckset01",
		"striker": "striker01"})
	add_child(m)
	await _frames(10)
	m.phase = "place"
	m.rules_state["turn"] = 1 - m.local_seat # bot turn: timer live
	m.turn_time_max = 25.0
	m.turn_time_left = 17.4
	m._refresh_turn_timer()
	# Aim-assist state set — must draw NO yellow ring now.
	m.board_view.pocket_glow = 1
	m.board_view.queue_redraw()
	for i in range(4):
		var sp: Vector2 = m._to_screen_pos(
			CarromPhysics.pocket_centers()[i])
		print("POCKET_SCREEN %d %f %f" % [i, sp.x, sp.y])
	await _shot("pockets-full-board.png")
	m.queue_free()
	await _frames(5)
	for k in snap:
		Save.set(k, snap[k])
