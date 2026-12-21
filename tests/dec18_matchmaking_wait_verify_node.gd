extends Node
## Dec 18 verify (user): ALL random matchmaking modes/pages —
## no instant match, real players searched first for a full 10 s,
## then a disguised bot fills the seat(s), name only, never BOT.
## World Tour included. Direct Bot unchanged (instant, BOT).
## xvfb-run godot --resolution 720x1640 --path . \
##   res://tests/dec18_matchmaking_wait_verify.tscn -- <outdir>
const SAVE_PATH := "user://bms_carrom_save.cfg"
const MatchDisplaySet := preload("res://scripts/match_display_set.gd")
var OUT := "/tmp/mmwait"
var _pass := 0
var _fail := 0
var _saved_cfg := ""
var _had_save := false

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
	await _frames(5)
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + "/" + nm)
	print("SHOT: ", nm, " ", img.get_size())

func _all_text(root: Node) -> String:
	var out := ""
	if root is Label:
		out += (root as Label).text + "\n"
	elif root is Button:
		out += (root as Button).text + "\n"
	for c in root.get_children():
		out += _all_text(c)
	return out

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		OUT = args[0]
	DirAccess.make_dir_recursive_absolute(OUT)
	_had_save = FileAccess.file_exists(SAVE_PATH)
	if _had_save:
		_saved_cfg = FileAccess.get_file_as_string(SAVE_PATH)
	_run()

func _run() -> void:
	seed(20261218)
	Save.player_name = "Buddhika"
	Save.xp = 1000
	Save.coins = 500000
	Save.match_points = 0
	Save.pending_pot = 0
	Save.pending_stake = 0
	Save.tutorial_seen = true
	Save.tour_wins = 0
	Save.tour_wins_by_stage = {}

	# --- Source gates: the 10 s rule is wired everywhere ---
	var main_src := FileAccess.get_file_as_string("res://scripts/main.gd")
	_check("real search is a full 10 s constant",
		main_src.contains("const MATCHMAKING_REAL_SEARCH_S := 10.0"))
	_check("fallback gate uses the 10 s constant (no 5 s fast path)",
		main_src.contains("_search_elapsed < MATCHMAKING_REAL_SEARCH_S") # v14.13 gate extracted to _maybe_start_bot_fallback
		and not main_src.contains("_search_elapsed >= 5.0"))
	_check("fallback gate covers 4p too (no players==2 gate)",
		not main_src.contains("and _search_players == 2 and _vs_active"))
	_check("World Tour entry goes through real matchmaking search",
		main_src.contains('_start_matchmaking(stake, "", 2, false, false, "classic", stage_id)'))
	_check("no (BOT) label built anywhere in Main",
		not main_src.contains("(BOT)"))
	_check("no instant tour match function remains",
		not main_src.contains("func _start_tour_match"))
	# Fallback may only be entered from the timed gate (+ debug shot).
	var fallback_calls := main_src.count("_start_bot_fallback_match()")
	_check("bot fallback only from the 10 s gate (rematch re-searches)",
		fallback_calls == 1, "calls=%d" % fallback_calls)
	_check("rematch re-searches real players (2p/4p + tour)",
		main_src.contains('_start_matchmaking(stake, "", players, false, false, gm)')
		and main_src.contains("_start_tour_random(_last_tour_stake, _last_tour_stage)"))
	_check("direct Bot unchanged (instant, plain BOT)",
		main_src.contains('var names := ["BOT", "BOT", "BOT", "BOT", "BOT", "BOT"]'))

	# --- AI rotation: side baselines map to the top frame ---
	var centre := CarromPhysics.BOARD_CENTER
	var left := CarromPhysics.baseline_pos(3, 4)
	var right := CarromPhysics.baseline_pos(1, 4)
	var top_y := CarromPhysics.baseline_y(1)
	_check("seat 3 (left) baseline rotates onto the top baseline",
		absf(MatchScreen.ai_frame_point(3, left).y - top_y) < 0.01,
		str(MatchScreen.ai_frame_point(3, left)))
	_check("seat 1 (right) baseline rotates onto the top baseline",
		absf(MatchScreen.ai_frame_point(1, right).y - top_y) < 0.01,
		str(MatchScreen.ai_frame_point(1, right)))
	var probe := centre + Vector2(120, -80)
	_check("frame/unframe round-trips on both side seats",
		MatchScreen.ai_unframe_point(3, MatchScreen.ai_frame_point(3, probe)).distance_to(probe) < 0.01
		and MatchScreen.ai_unframe_point(1, MatchScreen.ai_frame_point(1, probe)).distance_to(probe) < 0.01)

	# --- 4-player fallback board: 3 disguised bots, name only ---
	var BotId = preload("res://scripts/bot_identity.gd")
	var roster: Array = [{"id": "me", "name": "Buddhika", "level": 3,
		"stake": 100, "seat": 0, "avatar_id": Save.effective_avatar_id(),
		"board": Save.equipped_board, "puck": Save.equipped_puck,
		"striker": Save.equipped_striker}]
	for i in range(3):
		var idn: Dictionary = BotId.make_with_index(i * 7 + 1, 3, 1000)
		var set4: Dictionary = MatchDisplaySet.bot_set_for_level(int(idn["level"]))
		roster.append({"id": "opp%d" % (i + 1), "name": idn["name"],
			"level": idn["level"], "xp": idn["xp"], "stake": 100,
			"seat": i + 1, "avatar_id": idn["avatar_id"],
			"country": idn["country"], "flag_kind": idn["flag_kind"],
			"flag_stripes": idn["flag_stripes"],
			"flag_vertical": idn["flag_vertical"],
			"difficulty": idn["difficulty"],
			"identity_index": idn["identity_index"],
			"is_matchmaking_bot": true,
			"board": String(set4["board"]), "puck": String(set4["puck"]),
			"striker": String(set4["striker"])})
	var names4 := [String(roster[1]["name"]), String(roster[2]["name"]),
		String(roster[3]["name"])]
	_check("4p bot names are plain player names, distinct, no BOT",
		names4[0] != names4[1] and names4[1] != names4[2]
		and not " ".join(names4).to_lower().contains("bot"),
		" ".join(names4))
	var m := MatchScreen.new()
	m.setup_4p(roster, 0, 1, null, true, "classic", true)
	add_child(m)
	await _frames(15)
	_check("4p fallback shows as online and earns XP",
		m.opponent_is_matchmaking_bot and m._shows_as_online() and m._earns_xp())
	_check("4p fallback has 3 bot seats (partner included)",
		m.bot_seats.size() == 3 and m.bot_seats.has(1)
		and m.bot_seats.has(2) and m.bot_seats.has(3))
	_check("4p HUD shows names only, no BOT/computer text",
		not _all_text(m).to_lower().contains("bot")
		and not _all_text(m).to_lower().contains("computer"),
		_all_text(m).substr(0, 300))
	await _shot("4p-fallback-board.png")

	# --- Each bot seat actually plays from its own baseline ---
	for seat in [1, 2, 3]:
		m.rules_state["turn"] = seat
		m.rules_state["over"] = false
		m.phase = "place"
		m._ai_stage = 0
		m._place_striker_for_turn()
		var base := CarromPhysics.baseline_pos(seat, 4)
		var axis_ok := true
		var moved := 0.0
		var start_pos: Vector2 = m._striker["pos"]
		var fired := false
		for step in range(240):
			m._run_ai(1.0 / 30.0)
			var pos: Vector2 = m._striker["pos"]
			# Dec 19 round-board seats: 1 right / 3 left slide in y,
			# 2 top slides in x.
			if CarromPhysics.baseline_axis(seat, 4) == "x" and absf(pos.y - base.y) > 0.6:
				axis_ok = false
			if CarromPhysics.baseline_axis(seat, 4) == "y" and absf(pos.x - base.x) > 0.6:
				axis_ok = false
			moved = maxf(moved, pos.distance_to(start_pos))
			if m.phase != "place":
				fired = true
				break
		_check("bot seat %d slides on its own baseline and shoots" % seat,
			axis_ok and fired and moved > 5.0,
			"axis=%s fired=%s moved=%.1f phase=%s" % [axis_ok, fired, moved, m.phase])
		# Settle the shot before the next seat's turn.
		for step in range(600):
			if m.phase == "place" or m.result_shown:
				break
			await get_tree().physics_frame
		m.result_shown = false
		m.phase = "place"
	remove_child(m)
	m.queue_free()
	await _frames(5)

	# --- World Tour disguised board: stage win + XP, name only ---
	var tour_id: Dictionary = BotId.make_with_index(5, 3, 1000)
	tour_id["level"] = 14
	tour_id["xp"] = 13 * 500 + 200
	tour_id["difficulty"] = 3
	var tm := MatchScreen.new()
	tm.setup("tour", 3, 2, String(tour_id["name"]), 14, null, 0,
		15000, 15000, false, false, "classic", tour_id)
	tm.set_tour_stage("sunset-court")
	add_child(tm)
	await _frames(15)
	_check("tour opponent name only in HUD, no BOT",
		tm.opponent_name == String(tour_id["name"])
		and not _all_text(tm).contains("(BOT)"), tm.opponent_name)
	var xp0 := Save.xp
	tm.rules_state["winner"] = 0
	tm.rules_state["pocketed"] = [9, 3]
	tm._my_coins_pocketed = 9
	tm.local_covered_queen = true
	tm._any_real_shot = true
	tm._show_result()
	await _frames(10)
	_check("tour stage win counts (tour_wins + stage record)",
		Save.tour_wins == 1
		and int(Save.tour_wins_by_stage.get("sunset-court", 0)) == 1,
		"tour=%d stage=%s" % [Save.tour_wins, str(Save.tour_wins_by_stage)])
	_check("tour win earns normal XP (searched matchmaking)",
		Save.xp > xp0, "xp %d -> %d" % [xp0, Save.xp])
	_check("tour result line names the stage, never BOT",
		tm.last_result_info.contains("World Tour")
		and not tm.last_result_info.contains("BOT"), tm.last_result_info)
	await _shot("tour-result.png")
	remove_child(tm)
	tm.queue_free()
	await _frames(5)

	# --- Direct Bot still plain BOT, 0 XP ---
	var dm := MatchScreen.new()
	dm.setup("solo", 1, 0, "BOT", 2, null, 0, 0, 0, true, false, "classic")
	add_child(dm)
	await _frames(10)
	_check("direct Bot label BOT only, no XP",
		dm.opponent_name == "BOT" and not dm._earns_xp())
	remove_child(dm)
	dm.queue_free()

	# Restore the real save exactly as found.
	if _had_save:
		var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		f.store_string(_saved_cfg)
		f.close()
	elif FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(SAVE_PATH)
	print("RESULT pass=%d fail=%d" % [_pass, _fail])
	get_tree().quit(1 if _fail > 0 else 0)
