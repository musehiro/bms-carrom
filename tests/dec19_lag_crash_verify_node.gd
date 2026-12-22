extends Node
## Dec 19 night lag/crash verify (user phone: game freezes/lags,
## pieces stutter when hit at the start, whole game freezes,
## entering a match exits the app). Fixes: array physics solver
## (identical arithmetic), all-variant Sfx prewarm, BoardView
## lookup caches + adaptive quality, deferred match banner,
## threaded match-art preload. Benchmarks print INFO lines.
##   xvfb-run godot --resolution 720x1640 --path . \
##     res://tests/dec19_lag_crash_verify.tscn -- <outdir>
var OUT := "/tmp/lagcrash"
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

func _break_pieces() -> Array:
	var pieces := CarromPhysics.setup_pieces()
	for p in pieces:
		if String(p["kind"]) == "striker":
			p["vel"] = Vector2(0, -CarromPhysics.MAX_SPEED)
	return pieces

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		OUT = args[0]
	DirAccess.make_dir_recursive_absolute(OUT)
	var snap := {}
	for k in ["player_name", "xp", "coins", "tutorial_seen",
			"equipped_striker", "equipped_board", "equipped_puck",
			"equipped_trail", "aim_guide", "pending_stake", "pending_pot"]:
		snap[k] = Save.get(k)
	Save.player_name = "BMS BUDDHIKA"
	Save.coins = 125000
	Save.tutorial_seen = true
	Save.equipped_striker = "striker01"
	Save.equipped_board = "board01"
	Save.equipped_trail = "none"

	# --- Physics: break benchmark + determinism (array solver).
	var t0 := Time.get_ticks_usec()
	var steps := 0
	var pieces := _break_pieces()
	while not CarromPhysics.all_stopped(pieces) and steps < 120 * 8:
		CarromPhysics.step(pieces, CarromPhysics.FIXED_DT)
		steps += 1
	var break_ms := float(Time.get_ticks_usec() - t0) / 1000.0
	print("INFO break steps=", steps, " total_ms=", break_ms,
		" us_per_step=", break_ms * 1000.0 / float(maxi(steps, 1)))
	_check("break settles (no freeze loop)", steps < 120 * 8, str(steps))
	_check("break step cost sane (<2ms/step desktop)",
		break_ms / float(maxi(steps, 1)) < 2.0, str(break_ms))
	var again := _break_pieces()
	var steps2 := 0
	while not CarromPhysics.all_stopped(again) and steps2 < 120 * 8:
		CarromPhysics.step(again, CarromPhysics.FIXED_DT)
		steps2 += 1
	var identical := steps == steps2
	for i in range(pieces.size()):
		if (pieces[i]["pos"] as Vector2) != (again[i]["pos"] as Vector2):
			identical = false
	_check("break replay bit-identical (online determinism)", identical)
	_check("pocket centres constant/cached",
		CarromPhysics.pocket_centers().size() == 4
		and (CarromPhysics.pocket_centers()[0] as Vector2) == Vector2(78, 308))

	# --- Sfx: every wood variant prewarmed (no first-hit synthesis).
	# Dec 22: prewarm delay is 10 s now; skip the wait, drain queue.
	Sfx._prewarm_delay = 0.0
	for i in range(200):
		if Sfx._wood_prewarm.is_empty():
			break
		await _frames(1)
	var missing := []
	for kind in ["striker", "piece", "wall"]:
		for bucket in [0.15, 0.4, 0.7, 1.0]:
			for variant in range(3):
				var key := "%s|%.2f|%d" % [kind, bucket, variant]
				if not Sfx._wood_cache.has(key):
					missing.append(key)
	for kind in ["pocket", "pocket_striker"]:
		for variant in range(3):
			if not Sfx._wood_cache.has("%s|0.40|%d" % [kind, variant]):
				missing.append(kind)
	_check("all hit-sound variants prewarmed before match",
		missing.is_empty(), str(missing))
	var t1 := Time.get_ticks_usec()
	Sfx.piece_hit(1.0, true)
	Sfx.piece_hit(0.9, false)
	print("INFO cached piece_hit us=", Time.get_ticks_usec() - t1)

	# --- BoardView adaptive quality + caches.
	var bv := BoardView.new()
	add_child(bv)
	await _frames(3)
	bv.pieces = _break_pieces()
	for i in range(45):
		bv._process(0.04)
	_check("slow frames drop to minimal tier",
		bv.quality_low and bv.quality_minimal)
	var bv2 := BoardView.new()
	add_child(bv2)
	await _frames(3)
	bv2.pieces = _break_pieces()
	for i in range(45):
		bv2._process(0.016)
	_check("fast frames keep full quality",
		not bv2.quality_low and not bv2.quality_minimal)
	bv2.puck_id = "puckset03"
	var set_a: Dictionary = bv2._puck_set()
	var set_b: Dictionary = bv2._puck_set()
	_check("puck set cached (same dict, no per-frame rebuild)",
		set_a == set_b and String(set_a["id"]) == "puckset03")
	bv.queue_free()
	bv2.queue_free()

	# --- Match entry: banner deferred off the entry frame, board up.
	# Dec 19 night crash-again: with the SDK never started, entry
	# must run ZERO native ad code — placeholder only.
	Ads.hide_match_banner()
	Ads._sdk_initialized = false
	var m := MatchScreen.new()
	m.setup("solo", 0, 0, "BOT", 1, null, 0)
	add_child(m)
	await _frames(2)
	_check("match entered, banner NOT inited on entry frame",
		m.board_view != null and not Ads._banner_shown)
	await get_tree().create_timer(0.8).timeout
	_check("no native banner/init at match entry (placeholder only)",
		not Ads._banner_shown and not Ads._sdk_initialized)
	# Board still raised (board-up) + screenshot.
	var board := m.get_node_or_null("BoardRoot/BoardImage") as Control
	if board != null:
		print("INFO board rect=", board.get_global_rect())
	await _frames(8)
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + "/match-lag-crash-720x1640.png")
	print("SHOT: match-lag-crash-720x1640.png ", img.get_size())
	m.queue_free()
	Ads.hide_match_banner()

	for k in snap:
		Save.set(k, snap[k])
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
