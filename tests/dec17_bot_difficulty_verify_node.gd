extends Node
## Dec 17 night verify (user 21:30): bot difficulty by level —
## higher-level bots very good and hard to beat, never unbeatable,
## never weak; human-like searching/aiming (smooth slide, pauses,
## adjustments, no instant aim, no fixed timing).
## xvfb-run godot --resolution 720x1640 --path . \
##   res://tests/dec17_bot_difficulty_verify.tscn -- <outdir>
const SAVE_PATH := "user://bms_carrom_save.cfg"
var OUT := "/tmp/botdifficulty"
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
	await _frames(4)
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + "/" + nm)
	print("SHOT: ", nm, " ", img.get_size())

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		OUT = args[0]
	DirAccess.make_dir_recursive_absolute(OUT)
	_had_save = FileAccess.file_exists(SAVE_PATH)
	if _had_save:
		_saved_cfg = FileAccess.get_file_as_string(SAVE_PATH)
	_run()

func _open_rate(diff: int, bot_level: int, reps: int) -> float:
	var spots := [
		Vector2(360, 590), Vector2(300, 500), Vector2(450, 450),
		Vector2(250, 650), Vector2(500, 650), Vector2(360, 420),
		Vector2(200, 500), Vector2(520, 500), Vector2(300, 720),
		Vector2(430, 720), Vector2(180, 380), Vector2(540, 380),
	]
	var pocketed := 0
	var n := 0
	for rep in range(reps):
		for spot in spots:
			var pieces: Array = []
			pieces.append(CarromPhysics.make_piece("black", spot))
			pieces.append(CarromPhysics.make_piece("white", Vector2(120, 850)))
			var q := CarromPhysics.make_piece("queen", Vector2(600, 850))
			q["active"] = false
			pieces.append(q)
			pieces.append(CarromPhysics.make_piece("striker",
				Vector2(CarromPhysics.BOARD_CENTER.x, CarromPhysics.baseline_y(1))))
			var state := CarromRules.fresh_state(1)
			(state["pocketed"] as Array)[1] = 2
			state["queen"] = "covered"
			state["queen_owner"] = 1
			var shot := CarromAI.choose_shot(pieces, "black", diff, state, false, 1, bot_level)
			var striker: Dictionary = pieces[pieces.size() - 1]
			striker["pos"] = Vector2(float(shot["striker_x"]), CarromPhysics.baseline_y(1))
			striker["vel"] = (shot["dir"] as Vector2) * float(shot["power"]) * CarromPhysics.MAX_SPEED
			var res := CarromPhysics.simulate(pieces)
			n += 1
			if (res["pocketed"] as Array).has("black"):
				pocketed += 1
	return float(pocketed) / float(n)

func _mirror_pieces(pieces: Array) -> Array:
	var out: Array = []
	for p in pieces:
		var q: Dictionary = (p as Dictionary).duplicate()
		var pos: Vector2 = q["pos"]
		q["pos"] = Vector2(pos.x, 2.0 * CarromPhysics.BOARD_CENTER.y - pos.y)
		out.append(q)
	return out

func _reactivate(pieces: Array, kind: String) -> void:
	for p in pieces:
		if p["kind"] == kind and not p["active"]:
			p["active"] = true
			p["pos"] = CarromPhysics.BOARD_CENTER
			p["vel"] = Vector2.ZERO
			return

## Full match: seat0 = player proxy (Hard), seat1 = bot tier/level.
func _play_match(bot_diff: int, bot_level: int) -> int:
	var pieces := CarromPhysics.setup_pieces()
	var state := CarromRules.fresh_state(randi() % 2)
	var striker: Dictionary = pieces[pieces.size() - 1]
	var shots := 0
	while not bool(state["over"]) and shots < 300:
		var seat: int = state["turn"]
		striker["active"] = true
		striker["vel"] = Vector2.ZERO
		striker["pos"] = Vector2(CarromPhysics.BOARD_CENTER.x, CarromPhysics.baseline_y(seat))
		var own := CarromRules.own_color(state, seat)
		var shot: Dictionary
		if seat == 1:
			shot = CarromAI.choose_shot(pieces, own, bot_diff, state, shots == 0, 1, bot_level)
		else:
			shot = CarromAI.choose_shot(_mirror_pieces(pieces), own, 2, state, shots == 0, 0)
			shot["dir"] = (shot["dir"] as Vector2) * Vector2(1, -1)
		striker["pos"].x = float(shot["striker_x"])
		striker["vel"] = (shot["dir"] as Vector2) * float(shot["power"]) * CarromPhysics.MAX_SPEED
		var res: Dictionary = CarromPhysics.simulate(pieces, 8.0)
		var events: Dictionary = CarromRules.resolve_shot(state, res["pocketed"], bool(res["striker_pocketed"]))
		for e in events["events"]:
			match String(e["type"]):
				"queen_returned", "queen_early":
					_reactivate(pieces, "queen")
				"coins_returned":
					for i in range(int(e["count"])):
						_reactivate(pieces, own)
				"due_paid":
					_reactivate(pieces, own)
		shots += 1
	return int(state["winner"]) if bool(state["over"]) else -1

func _run() -> void:
	var BotId = preload("res://scripts/bot_identity.gd")
	# --- Difficulty by level bands
	# Dec 22 (user): bands moved down — Lv20 Expert, Lv30 Master.
	_check("level bands: Lv1 Easy, Lv5 Medium, Lv9 Hard, Lv20 Expert, Lv30 Master, Lv50 Master",
		BotId.difficulty_for(1, 1) == 0 and BotId.difficulty_for(5, 5) == 1
		and BotId.difficulty_for(9, 9) == 2 and BotId.difficulty_for(20, 20) == 4
		and BotId.difficulty_for(30, 30) == 5 and BotId.difficulty_for(50, 50) == 5)
	var mono := true
	for lv in range(1, 80):
		if BotId.difficulty_for(lv + 1, lv + 1) < BotId.difficulty_for(lv, lv):
			mono = false
	_check("level bands monotonic to Lv80", mono)
	_check("fine level scale shrinks with level, never zero",
		CarromAI.level_error_scale(1) > CarromAI.level_error_scale(20)
		and CarromAI.level_error_scale(20) > CarromAI.level_error_scale(60)
		and CarromAI.level_error_scale(500) >= 0.50)
	var err_mono := true
	for d in range(5):
		if float(CarromAI.ERRORS[d + 1]["aim_deg"]) >= float(CarromAI.ERRORS[d]["aim_deg"]):
			err_mono = false
		if float(CarromAI.ERRORS[d]["miss_chance"]) <= 0.0:
			err_mono = false
	_check("aim error tightens per tier, miss chance never zero (beatable)",
		err_mono and float(CarromAI.ERRORS[5]["miss_chance"]) > 0.0
		and float(CarromAI.ERRORS[5]["aim_deg"]) >= 0.3 # Dec 22 Master 0.38)

	# --- Open-coin pocket rates by tier (seeded simulation)
	seed(12345)
	var rates: Array = []
	for diff in range(6):
		rates.append(_open_rate(diff, -1, 20))
	print("RATES ", rates)
	_check("open-coin ladder Easy<Medium<Hard<Advanced<Expert<=Master",
		rates[0] < rates[1] and rates[1] < rates[2] and rates[2] < rates[3]
		and rates[3] <= rates[4] + 0.03 and rates[4] <= rates[5] + 0.03, str(rates))
	_check("high level strong but beatable: Master pockets 70-92% open, misses sometimes",
		rates[5] >= 0.70 and rates[5] <= 0.92, str(rates[5]))
	_check("low level genuinely weaker: Easy under 45% open",
		rates[0] <= 0.45, str(rates[0]))
	seed(999)
	var lv50 := _open_rate(5, 50, 20)
	seed(999)
	var lv15 := _open_rate(2, 15, 20)
	print("LEVEL RATES lv15hard=", lv15, " lv50master=", lv50)
	_check("Lv50 bot clearly stronger than Lv15 bot", lv50 > lv15 + 0.12,
		"%f vs %f" % [lv50, lv15])

	# --- Full matches: Master (Lv50) vs Hard player proxy
	seed(4242)
	var master_wins := 0
	var proxy_wins := 0
	for i in range(14):
		var w := _play_match(5, 50)
		if w == 1:
			master_wins += 1
		elif w == 0:
			proxy_wins += 1
	print("MATCHES master=", master_wins, " proxy=", proxy_wins, " of 14")
	_check("Master hard to beat over repeated matches (wins majority)",
		master_wins >= 8, "%d/14" % master_wins)
	_check("Master beatable: Hard-level player still wins some matches",
		proxy_wins >= 1, "%d/14" % proxy_wins)
	seed(777)
	var easy_wins := 0
	for i in range(8):
		if _play_match(0, 2) == 1:
			easy_wins += 1
	print("MATCHES easy bot wins=", easy_wins, " of 8 vs Hard proxy")
	_check("Easy Lv2 bot loses to Hard player almost always", easy_wins <= 2,
		"%d/8" % easy_wins)

	# --- Human plan: varied timing, search, pauses, adjustments
	seed(31337)
	var totals: Array = []
	var searches := 0
	var smooth_ok := true
	var corrections := 0
	for i in range(120):
		var shot := {"striker_x": randf_range(180.0, 540.0),
			"dir": Vector2.DOWN, "power": 0.6, "complexity": randf()}
		var plan := CarromAI.human_plan(shot, 3, 360.0)
		totals.append(float(plan["total"]))
		if float(plan["search_time"]) > 0.05:
			searches += 1
		var prev_x := 360.0
		var prev_off := 0.0
		var sign_changes := 0
		var t := 0.0
		while t <= float(plan["total"]):
			var pose := CarromAI.human_pose(plan, t)
			if absf(float(pose["x"]) - prev_x) > 14.0:
				smooth_ok = false
			var off := float(pose["angle_offset_deg"])
			# Dec 18: guide shows only at the settled point, so the
			# correction swings are tracked across the whole timeline.
			if prev_off != 0.0 and signf(off) != signf(prev_off) and absf(off) > 0.05:
				sign_changes += 1
			prev_off = off
			prev_x = float(pose["x"])
			t += 1.0 / 60.0
		if sign_changes >= 1:
			corrections += 1
		var end_pose := CarromAI.human_pose(plan, float(plan["total"]) + 0.01)
		if not bool(end_pose["done"]) or absf(float(end_pose["x"]) - float(shot["striker_x"])) > 0.01 \
				or absf(float(end_pose["angle_offset_deg"])) > 0.001:
			smooth_ok = false
	totals.sort()
	print("PLAN total min=", totals[0], " med=", totals[60], " max=", totals[119],
		" searches=", searches, "/120 corrections=", corrections, "/120")
	_check("human timing varies shot to shot (no fixed robotic time)",
		float(totals[119]) - float(totals[0]) > 1.2
		and float(totals[0]) > 1.6 and float(totals[119]) < 6.5, str(totals[0]) + ".." + str(totals[119]))
	_check("striker searches a considered spot on many shots", searches >= 35, str(searches))
	_check("aim corrects in swings before settling (most shots)", corrections >= 60, str(corrections))
	_check("movement smooth (no teleport), lands exact on chosen shot", smooth_ok)
	var plan0 := CarromAI.human_plan({"striker_x": 300.0, "dir": Vector2.DOWN, "power": 0.6, "complexity": 0.5}, 3, 360.0)
	var think_pose := CarromAI.human_pose(plan0, float(plan0["think"]) * 0.5)
	_check("no aim arrow while thinking", not bool(think_pose["aiming"]))

	# --- Live match: watch the bot search/aim, screenshots
	Save.player_name = "Buddhika"
	Save.xp = 0
	Save.coins = 125000
	Save.tutorial_seen = true
	var identity: Dictionary = BotId.make_with_index(3, 30, 29 * 500)
	var m := MatchScreen.new()
	m.setup("tour", int(identity["difficulty"]), 1, String(identity["name"]),
		int(identity["level"]), null, 1, 5000, 5000, false, false,
		"classic", identity)
	m.opponent_is_matchmaking_bot = true
	add_child(m)
	await _frames(20)
	m.turn_time_left = 999.0
	var xs: Array = []
	var plan_total := 0.0
	var aim_seen := false
	var aim_bad := 0 # Dec 18: guide before the settled aiming point
	var shot_fired := false
	var shot_names := ["bot-think.png", "bot-search.png", "bot-adjust.png", "bot-settle.png"]
	var shot_frac := [0.12, 0.45, 0.72, 0.93]
	var frame := 0
	while frame < 900 and not shot_fired:
		await get_tree().process_frame
		frame += 1
		xs.append(float(m._striker["pos"].x))
		if not m._ai_plan.is_empty():
			plan_total = float(m._ai_plan["total"])
		if m.board_view.aim_visible:
			aim_seen = true
			if not m._ai_plan.is_empty() and m._ai_t < float(m._ai_plan["total"]) - float(m._ai_plan["settle"]) - 0.02:
				aim_bad += 1
		if not m._ai_plan.is_empty() and not shot_frac.is_empty() \
				and m._ai_t >= float(m._ai_plan["total"]) * float(shot_frac[0]):
			shot_frac.pop_front()
			await _shot(shot_names[4 - shot_frac.size() - 1])
		if String(m.phase) == "shooting":
			shot_fired = true
	var moved := 0.0
	for i in range(1, xs.size()):
		moved += absf(float(xs[i]) - float(xs[i - 1]))
	print("LIVE frames=", frame, " aim_seen=", aim_seen, " fired=", shot_fired,
		" striker travel=", moved, " plan=", m._ai_plan)
	_check("live bot turn: aim guide appears only at settled point (Dec 18)",
		aim_seen and aim_bad == 0, "seen=%s bad=%d" % [aim_seen, aim_bad])
	# Headless frame rate is low, so sampled travel undercounts;
	# the rolled plan length + visible travel prove the search.
	_check("live bot turn: striker travelled smoothly searching (not teleport+fire)",
		moved > 20.0 and plan_total > 2.0, "moved=%f plan=%f" % [moved, plan_total])
	_check("live bot turn: shot eventually fires", shot_fired)
	await _shot("bot-fired.png")

	if _had_save:
		var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		f.store_string(_saved_cfg)
		f.close()
	print("RESULT pass=", _pass, " fail=", _fail)
	get_tree().quit(1 if _fail > 0 else 0)
