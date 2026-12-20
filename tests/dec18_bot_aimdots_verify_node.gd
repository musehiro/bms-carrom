extends Node
## Dec 18 verify (user): bot moving the disc side to side shows
## NO aim dots/arrow; only when settled at the aiming point do
## the dots show, briefly, before the shot. Human-like search /
## pause / slide / overshoot timing (Dec 17) stays.
## NO APK in this job.
## xvfb-run godot --resolution 720x1640 --path . \
##   res://tests/dec18_bot_aimdots_verify.tscn -- <outdir>
const BotId := preload("res://scripts/bot_identity.gd")
var OUT := "/tmp/botaimdots"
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
	await _frames(3)
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + "/" + nm)
	print("SHOT: ", nm, " ", img.get_size())

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		OUT = args[0]
	DirAccess.make_dir_recursive_absolute(OUT)
	_run()

func _run() -> void:
	# --- Pure timeline: 240 rolled plans, every difficulty ---
	seed(20261218)
	var guide_while_moving := 0
	var guide_before_settle := 0
	var guide_off_final := 0
	var guide_missing := 0
	var guide_not_brief := 0
	var settle_lo := 99.0
	var settle_hi := 0.0
	var total_lo := 99.0
	var total_hi := 0.0
	var searches := 0
	var guide_start_off := 0
	var pull_builds := 0
	var lands_exact := true
	var done_clean := true
	for i in range(240):
		var diff := i % 6
		var shot := {"striker_x": randf_range(180.0, 540.0),
			"dir": Vector2.DOWN, "power": 0.6, "complexity": randf()}
		var plan := CarromAI.human_plan(shot, diff, 360.0)
		var total := float(plan["total"])
		var settle := float(plan["settle"])
		var settle_start := total - settle
		settle_lo = minf(settle_lo, settle)
		settle_hi = maxf(settle_hi, settle)
		total_lo = minf(total_lo, total)
		total_hi = maxf(total_hi, total)
		if float(plan["search_time"]) > 0.05:
			searches += 1
		if settle < 0.35 or settle > 1.0 or settle / total > 0.35:
			guide_not_brief += 1
		var guide_seen := false
		var first_guide_off := 0.0
		var first_guide_pull := -1.0
		var last_guide_pull := 0.0
		var prev_guide_x := -9999.0
		var t := 0.0
		while t <= total:
			var pose := CarromAI.human_pose(plan, t)
			var x := float(pose["x"])
			var guide := bool(pose.get("guide_visible", false))
			if guide != bool(pose["aiming"]):
				guide_before_settle += 1
			if guide:
				if not guide_seen:
					first_guide_off = float(pose["angle_offset_deg"])
					first_guide_pull = float(pose["power_frac"])
				guide_seen = true
				last_guide_pull = float(pose["power_frac"])
				# Moving = x changes between guide samples (the
				# arrival step from the last slide sample is the
				# disc stopping, not sliding with the guide on).
				if prev_guide_x > -9000.0 and absf(x - prev_guide_x) > 0.01:
					guide_while_moving += 1
				prev_guide_x = x
				if t < settle_start - 0.001:
					guide_before_settle += 1
				if absf(x - float(plan["final_x"])) > 0.01:
					guide_off_final += 1
				if String(pose["phase"]) != "aim":
					guide_before_settle += 1
			t += 1.0 / 120.0
		if not guide_seen:
			guide_missing += 1
		if absf(first_guide_off) > 0.4:
			guide_start_off += 1
		if first_guide_pull >= 0.0 and first_guide_pull < 0.85 \
				and last_guide_pull > 0.9:
			pull_builds += 1
		var end_pose := CarromAI.human_pose(plan, total + 0.01)
		if not bool(end_pose["done"]) \
				or absf(float(end_pose["x"]) - float(shot["striker_x"])) > 0.01 \
				or absf(float(end_pose["angle_offset_deg"])) > 0.001:
			lands_exact = false
		if bool(end_pose.get("guide_visible", true)) or bool(end_pose["aiming"]):
			done_clean = false
	print("PLANS settle=", settle_lo, "..", settle_hi, " total=", total_lo,
		"..", total_hi, " searches=", searches, "/240 guide_start_off=",
		guide_start_off, " pull_builds=", pull_builds)
	_check("no dots/arrow while disc moves side to side (240 plans)",
		guide_while_moving == 0, str(guide_while_moving))
	_check("guide only in settled aim window, never think/search/pause/slide",
		guide_before_settle == 0, str(guide_before_settle))
	_check("guide only at the final aiming point", guide_off_final == 0,
		str(guide_off_final))
	_check("guide shows on every shot, briefly (0.35-1.0s, <35% of turn)",
		guide_missing == 0 and guide_not_brief == 0,
		"missing=%d notbrief=%d" % [guide_missing, guide_not_brief])
	_check("settled guide starts slightly off and corrects (human)",
		guide_start_off >= 200, str(guide_start_off))
	_check("pull builds during the brief guide window", pull_builds >= 200,
		str(pull_builds))
	_check("search slide still happens on many shots", searches >= 80,
		str(searches))
	_check("timing still varied, lands exact on chosen shot",
		total_hi - total_lo > 1.2 and lands_exact,
		"%f..%f" % [total_lo, total_hi])
	_check("guide gone the moment the shot fires (done pose)", done_clean)

	# Phase-by-phase spot check on one forced-search plan.
	var plan0 := {}
	for i in range(200):
		plan0 = CarromAI.human_plan({"striker_x": 300.0, "dir": Vector2.DOWN,
			"power": 0.6, "complexity": 0.5}, 3, 360.0)
		if float(plan0["search_time"]) > 0.2:
			break
	var think_t := float(plan0["think"])
	var search_t := think_t + float(plan0["search_time"]) * 0.5
	var pause_t := think_t + float(plan0["search_time"]) \
		+ float(plan0["search_pause"]) * 0.5
	var slide_t := think_t + float(plan0["search_time"]) \
		+ float(plan0["search_pause"]) + float(plan0["aim_time"]) * 0.5
	var aim_t := float(plan0["total"]) - float(plan0["settle"]) * 0.5
	_check("spot: think/search/pause/slide all guide-free",
		not bool(CarromAI.human_pose(plan0, think_t * 0.5)["guide_visible"])
		and not bool(CarromAI.human_pose(plan0, search_t)["guide_visible"])
		and not bool(CarromAI.human_pose(plan0, pause_t)["guide_visible"])
		and not bool(CarromAI.human_pose(plan0, slide_t)["guide_visible"]))
	var aim_pose := CarromAI.human_pose(plan0, aim_t)
	_check("spot: settled aim shows guide at final x",
		bool(aim_pose["guide_visible"])
		and absf(float(aim_pose["x"]) - 300.0) < 0.01, str(aim_pose))

	# --- Live match: watch a real bot turn frame by frame ---
	var snap := {}
	for k in ["player_name", "xp", "coins", "tutorial_seen"]:
		snap[k] = Save.get(k)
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
	var guide_seen_live := false
	var guide_bad_live := 0
	var guide_frames := 0
	var moving_frames := 0
	var shot_fired := false
	var final_x := -1.0
	var settle_start_live := -1.0
	var start_x := float(m._striker["pos"].x)
	var took_slide_shot := false
	var took_aim_shot := false
	var frame := 0
	while frame < 1200 and not shot_fired:
		await get_tree().process_frame
		frame += 1
		if not m._ai_plan.is_empty():
			final_x = float(m._ai_plan["final_x"])
			settle_start_live = float(m._ai_plan["total"]) \
				- float(m._ai_plan["settle"])
		var sx := float(m._striker["pos"].x)
		if absf(sx - start_x) > 30.0:
			moving_frames += 1
		if m.board_view.aim_visible:
			guide_seen_live = true
			guide_frames += 1
			if final_x >= 0.0 and absf(sx - final_x) > 1.5:
				guide_bad_live += 1
			if settle_start_live >= 0.0 and m._ai_t < settle_start_live - 0.02:
				guide_bad_live += 1
			if not took_aim_shot:
				took_aim_shot = true
				await _shot("bot-settled-aim-guide.png")
		elif not took_slide_shot and not m._ai_plan.is_empty() \
				and absf(sx - start_x) > 40.0 and m._ai_t > 0.3:
			took_slide_shot = true
			await _shot("bot-sliding-no-guide.png")
		if String(m.phase) == "shooting":
			shot_fired = true
	print("LIVE frames=", frame, " guide_seen=", guide_seen_live,
		" guide_frames=", guide_frames, " guide_bad=", guide_bad_live,
		" moved_frames=", moving_frames, " fired=", shot_fired)
	_check("live: disc slid side to side searching", moving_frames > 3,
		str(moving_frames))
	_check("live: no guide while sliding / before settled point",
		guide_bad_live == 0, str(guide_bad_live))
	_check("live: guide shows briefly at settled point before shot",
		guide_seen_live and guide_frames >= 1, str(guide_frames))
	_check("live: shot eventually fires", shot_fired)
	await _shot("bot-fired.png")
	m.queue_free()
	await _frames(5)
	for k in snap:
		Save.set(k, snap[k])
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
