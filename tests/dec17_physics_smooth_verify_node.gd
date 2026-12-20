extends Node
## Dec 17 (user Godot physics spec, adapted to the custom solver):
## 120 ticks, solver iterations 8-12, render interpolation, CCD
## (fast pieces never tunnel through coins/walls/pockets), friction
## 0.05-0.15, bounce 0.75-0.9, damp 1.35/1.5 (board-scaled), max
## speed clamp, clean stop, shot impulse applied in _physics_process.
## Rules + online determinism preserved: identical inputs replay
## bit-identically. xvfb-run godot --resolution 720x1640 --path . \
##   res://tests/dec17_physics_smooth_verify.tscn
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

func _ready() -> void:
	_test_spec_constants()
	_test_fast_no_tunnel_coin()
	_test_fast_wall()
	_test_fast_pocket()
	_test_speed_clamp_and_clean_stop()
	_test_stopping_distance()
	_test_break_deterministic_no_overlap()
	_test_interpolation()
	await _test_impulse_on_physics_tick()
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)

func _test_spec_constants() -> void:
	_check("ticks 120 (solver)", CarromPhysics.TICKS_PER_SECOND == 120
		and absf(CarromPhysics.FIXED_DT - 1.0 / 120.0) < 0.000001)
	_check("ticks 120 (project setting)",
		int(ProjectSettings.get_setting("physics/common/physics_ticks_per_second", 0)) == 120,
		str(ProjectSettings.get_setting("physics/common/physics_ticks_per_second", 0)))
	_check("solver iterations 8-12",
		CarromPhysics.SOLVER_ITERATIONS >= 8 and CarromPhysics.SOLVER_ITERATIONS <= 12,
		str(CarromPhysics.SOLVER_ITERATIONS))
	_check("friction mu 0.05-0.15",
		CarromPhysics.FRICTION_MU >= 0.05 and CarromPhysics.FRICTION_MU <= 0.15,
		str(CarromPhysics.FRICTION_MU))
	_check("bounce coin+wall 0.75-0.9",
		CarromPhysics.REST_COIN >= 0.75 and CarromPhysics.REST_COIN <= 0.9
		and CarromPhysics.REST_WALL >= 0.75 and CarromPhysics.REST_WALL <= 0.9,
		"%f/%f" % [CarromPhysics.REST_COIN, CarromPhysics.REST_WALL])
	_check("damp striker 1.35 / coin 1.5",
		absf(CarromPhysics.DAMP_STRIKER - 1.35) < 0.001
		and absf(CarromPhysics.DAMP_COIN - 1.5) < 0.001)
	_check("ccd substeps engage at hard max speed",
		CarromPhysics.ccd_substeps(
			[CarromPhysics.make_piece("striker", Vector2.ZERO)], CarromPhysics.FIXED_DT) == 1)
	var fast := CarromPhysics.make_piece("striker", Vector2(360, 700))
	fast["vel"] = Vector2(0, -CarromPhysics.HARD_MAX_SPEED)
	_check("ccd substeps >1 at hard max, move <=6px/substep",
		CarromPhysics.ccd_substeps([fast], CarromPhysics.FIXED_DT) >= 3,
		str(CarromPhysics.ccd_substeps([fast], CarromPhysics.FIXED_DT)))

func _test_fast_no_tunnel_coin() -> void:
	# Head-on at hard max speed: the coin must be struck, never
	# passed through.
	var striker := CarromPhysics.make_piece("striker", Vector2(360, 760))
	striker["vel"] = Vector2(0, -CarromPhysics.HARD_MAX_SPEED)
	var coin := CarromPhysics.make_piece("white", Vector2(360, 590))
	var pieces := [striker, coin]
	var coin_hit := false
	for i in range(240):
		CarromPhysics.step(pieces, CarromPhysics.FIXED_DT)
		if (coin["vel"] as Vector2).length() > 50.0 or not bool(coin["active"]):
			coin_hit = true
			break
	_check("fast striker hits coin (no tunnel)", coin_hit,
		"coin vel=%s pos=%s" % [str(coin["vel"]), str(coin["pos"])])
	# Grazing fast shot offset by 20px (< striker+coin radii 30):
	# still must interact, not slip through the overlap zone.
	var s2 := CarromPhysics.make_piece("striker", Vector2(380, 760))
	s2["vel"] = Vector2(0, -CarromPhysics.HARD_MAX_SPEED)
	var c2 := CarromPhysics.make_piece("black", Vector2(360, 590))
	var pieces2 := [s2, c2]
	var grazed := false
	for i in range(240):
		CarromPhysics.step(pieces2, CarromPhysics.FIXED_DT)
		if (c2["vel"] as Vector2).length() > 20.0 or not bool(c2["active"]):
			grazed = true
			break
	_check("fast grazing striker clips coin (no tunnel)", grazed,
		"coin vel=%s" % str(c2["vel"]))

func _test_fast_wall() -> void:
	var coin := CarromPhysics.make_piece("white", Vector2(360, 590))
	coin["vel"] = Vector2(CarromPhysics.HARD_MAX_SPEED, -CarromPhysics.HARD_MAX_SPEED * 0.7)
	var pieces := [coin]
	var inside := true
	var bounced := false
	var half := CarromPhysics.SURFACE_HALF
	for i in range(600):
		CarromPhysics.step(pieces, CarromPhysics.FIXED_DT)
		var pos: Vector2 = coin["pos"]
		if absf(pos.x - 360.0) > half or absf(pos.y - 590.0) > half:
			inside = false
		if (coin["vel"] as Vector2).x < 0.0:
			bounced = true
		if CarromPhysics.all_stopped(pieces):
			break
	_check("fast coin never leaves surface (walls)", inside, str(coin["pos"]))
	_check("fast coin bounces off cushion", bounced)
	_check("fast coin comes to clean rest", CarromPhysics.all_stopped(pieces)
		and (coin["vel"] as Vector2) == Vector2.ZERO, str(coin["vel"]))

func _test_fast_pocket() -> void:
	var pocket: Vector2 = CarromPhysics.pocket_centers()[0]
	var coin := CarromPhysics.make_piece("white", pocket + Vector2(220, 220))
	coin["vel"] = (pocket - (coin["pos"] as Vector2)).normalized() * CarromPhysics.HARD_MAX_SPEED
	var res := CarromPhysics.simulate([coin], 3.0)
	_check("fast coin drops in pocket (no jump-over)",
		(res["pocketed"] as Array).has("white") and not bool(coin["active"]), str(res))
	# Swept segment: both endpoints outside capture, path through it.
	var from := pocket + Vector2(-40, 12)
	var to := pocket + Vector2(40, 12)
	_check("swept pocket segment catches crossing path",
		from.distance_to(pocket) > CarromPhysics.POCKET_CAPTURE
		and to.distance_to(pocket) > CarromPhysics.POCKET_CAPTURE
		and CarromPhysics._pocket_hit_segment(from, to) == 0)
	# Resting coin nudged into the hole by correction is captured.
	var rest := CarromPhysics.make_piece("black", pocket + Vector2(10, 0))
	var hit := CarromPhysics.step([rest], CarromPhysics.FIXED_DT)
	_check("coin at rest over pocket falls in", hit.size() == 1 and not bool(rest["active"]))

func _test_speed_clamp_and_clean_stop() -> void:
	var coin := CarromPhysics.make_piece("white", Vector2(360, 590))
	coin["vel"] = Vector2(5000, 0)
	CarromPhysics.step([coin], CarromPhysics.FIXED_DT)
	_check("speed clamped to hard max",
		(coin["vel"] as Vector2).length() <= CarromPhysics.HARD_MAX_SPEED,
		str((coin["vel"] as Vector2).length()))
	var slow := CarromPhysics.make_piece("white", Vector2(360, 590))
	slow["vel"] = Vector2(9, 0)
	CarromPhysics.step([slow], CarromPhysics.FIXED_DT)
	_check("below stop threshold = exactly rest",
		(slow["vel"] as Vector2) == Vector2.ZERO and CarromPhysics.all_stopped([slow]),
		str(slow["vel"]))

func _travel_distance(speed: float) -> float:
	var coin := CarromPhysics.make_piece("white", Vector2(360, 590))
	coin["vel"] = Vector2(speed, 0)
	var pieces := [coin]
	var dist := 0.0
	var last: Vector2 = coin["pos"]
	for i in range(120 * 10):
		CarromPhysics.step(pieces, CarromPhysics.FIXED_DT)
		dist += (coin["pos"] as Vector2).distance_to(last)
		last = coin["pos"]
		if CarromPhysics.all_stopped(pieces):
			break
	return dist

func _test_stopping_distance() -> void:
	# Old solver (friction 420 only): 1000px/s -> ~1190px travel.
	# Adapted damp+friction must stay in the same neighbourhood so
	# power/AI calibration holds; slow coins glide a little longer.
	var d1000 := _travel_distance(1000.0)
	_check("stopping distance @1000 close to old solver", d1000 > 900.0 and d1000 < 1550.0,
		"dist=%f" % d1000)
	var d300 := _travel_distance(300.0)
	_check("slow coin glides, still stops promptly", d300 > 80.0 and d300 < 240.0,
		"dist=%f" % d300)
	print("INFO: travel @1000=%f @300=%f" % [d1000, d300])

func _break_once() -> Dictionary:
	var pieces := CarromPhysics.setup_pieces()
	var striker: Dictionary = pieces[pieces.size() - 1]
	striker["vel"] = Vector2(0.12, -1).normalized() * CarromPhysics.MAX_SPEED
	var res := CarromPhysics.simulate(pieces, 10.0)
	var sig := ""
	for p in pieces:
		sig += "%s:%.3f,%.3f,%s;" % [String(p["kind"]), (p["pos"] as Vector2).x,
			(p["pos"] as Vector2).y, str(bool(p["active"]))]
	return {"pieces": pieces, "res": res, "sig": sig}

func _test_break_deterministic_no_overlap() -> void:
	var a := _break_once()
	var b := _break_once()
	_check("full-power break settles", CarromPhysics.all_stopped(a["pieces"]))
	_check("break replay bit-identical (online determinism)", a["sig"] == b["sig"])
	var worst := 0.0
	var inside := true
	var half := CarromPhysics.SURFACE_HALF
	var pieces: Array = a["pieces"]
	for i in range(pieces.size()):
		var p: Dictionary = pieces[i]
		if not bool(p["active"]):
			continue
		if absf((p["pos"] as Vector2).x - 360.0) > half \
				or absf((p["pos"] as Vector2).y - 590.0) > half:
			inside = false
		for j in range(i + 1, pieces.size()):
			var q: Dictionary = pieces[j]
			if not bool(q["active"]):
				continue
			var overlap: float = float(p["r"]) + float(q["r"]) \
				- (p["pos"] as Vector2).distance_to(q["pos"])
			worst = maxf(worst, overlap)
	_check("cluster fully separated at rest (solver iterations)", worst <= 1.0,
		"worst overlap=%f" % worst)
	_check("all pieces inside surface after break", inside)

func _test_interpolation() -> void:
	var view := BoardView.new()
	add_child(view)
	var p := CarromPhysics.make_piece("white", Vector2(200, 200))
	p["prev_pos"] = Vector2(188, 200) # one fast step behind
	view.interp_active = false
	_check("interpolation off draws exact pos", view.render_pos(p) == Vector2(200, 200))
	view.interp_active = true
	# Dec 18: alpha is the engine physics interpolation fraction;
	# the override seam pins it deterministically for this check.
	view.interp_fraction_override = 0.5
	var mid := view.render_pos(p)
	_check("interpolation lerps prev->pos mid-step",
		mid.x > 191.0 and mid.x < 197.0 and absf(mid.y - 200.0) < 0.01, str(mid))
	p["prev_pos"] = Vector2(600, 200) # teleport: never smear
	_check("teleport guard draws exact pos", view.render_pos(p) == Vector2(200, 200))
	view.queue_free()

func _test_impulse_on_physics_tick() -> void:
	var m := MatchScreen.new()
	m.setup("solo", 0, 0, "BOT", 1, null, 0, 0, 0, true, false, "classic")
	add_child(m)
	await _frames(15)
	m.set_process(false)
	m.set_physics_process(false) # manual ticks: prove where impulse lands
	m.rules_state["turn"] = m.local_seat
	m.phase = "place"
	m.is_break = false
	m._shoot(Vector2(0, -1), 0.5, true)
	_check("impulse queued, not applied in _shoot",
		m._has_pending_impulse and (m._striker["vel"] as Vector2) == Vector2.ZERO,
		"vel=%s" % str(m._striker["vel"]))
	_check("queued impulse carries exact shot speed",
		absf(m._pending_impulse.length() - 0.5 * ShopData.max_speed(Save.equipped_striker)) < 1.0,
		str(m._pending_impulse.length()))
	m._physics_process(CarromPhysics.FIXED_DT)
	_check("impulse applied on physics tick",
		not m._has_pending_impulse and (m._striker["vel"] as Vector2).length() > 100.0,
		"vel=%s" % str(m._striker["vel"]))
	_check("render interpolation active while rolling", m.board_view.interp_active)
	m.queue_free()
	await _frames(5)
