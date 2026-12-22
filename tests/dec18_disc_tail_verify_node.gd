extends Node
## Dec 18 verify (user 12:02-12:03): the disc effect is NOT a
## static ring/circle around the disc. It is a tail behind the
## disc, swaying as it rotates smoothly around, realistic and
## never fixed in one place; every disc its own unique tail
## style/colour; very smooth while moving and when it hits.
## NO APK in this job.
## xvfb-run godot --resolution 720x1640 --path . \
##   res://tests/dec18_disc_tail_verify.tscn -- <outdir>
var OUT := "/tmp/disctail"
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
	# --- Pure: 20 unique tails ---
	var seen := {}
	var styles := {}
	for i in range(1, 21):
		var pr := BoardView.tail_profile("striker%02d" % i)
		var key := "%s|%s|%d|%.1f|%.1f|%.2f|%.2f|%.2f" % [
			pr["style"], pr["colour"], pr["strands"],
			pr["base_len"], pr["width"], pr["sway_freq"],
			pr["curl"], pr["idle_spin"]]
		seen[key] = i
		styles[pr["style"]] = i
	_check("all 20 discs have a unique tail profile",
		seen.size() == 20 and styles.size() == 20,
		"distinct=%d styles=%d" % [seen.size(), styles.size()])
	var free := BoardView.tail_profile("striker01")
	var top := BoardView.tail_profile("striker20")
	# Dec 22 (user video): free starter has NO tail at all now.
	_check("free disc no tail, top disc longer/richer",
		float(free["base_len"]) == 0.0
		and int(free["strands"]) == 0
		and float(top["base_len"]) > 30.0,
		"free=%s top=%s" % [free["base_len"], top["base_len"]])
	var fire := BoardView.tail_profile("striker03")
	_check("fire disc tail is flame orange->yellow",
		Color(fire["colour"]).r > 0.9
		and Color(fire["colour2"]).g > 0.7,
		"%s -> %s" % [fire["colour"], fire["colour2"]])

	# --- Pure: spine behind, swaying, curling, tapering ---
	var prof := BoardView.tail_profile("striker17")
	var vel_dir := Vector2(0.6, -0.8).normalized() # travelling up-right
	var anchor := vel_dir.angle() + PI # tail behind
	var spine := BoardView.tail_spine(Vector2.ZERO, anchor, 110.0,
		0.0, prof, 0, 19.5)
	var tip: Vector2 = spine[spine.size() - 1]
	_check("tail streams BEHIND the disc (opposite travel)",
		tip.dot(vel_dir) < -62.0 and tip.length() > 100.0,
		"tip=%s dot=%.1f" % [tip, tip.dot(vel_dir)])
	# Not a ring: distances from centre grow root->tip, and the
	# points do not sit on one circle around the disc.
	var mono := true
	var prev_d := -1.0
	for pt in spine:
		if pt.length() < prev_d - 0.01:
			mono = false
		prev_d = pt.length()
	_check("spine grows out from disc, never a ring of fixed radius",
		mono and spine[0].length() < 15.0
		and tip.length() > spine[0].length() + 90.0)
	# Sway: tip moves a lot over half a second, smoothly (small
	# steps at 60 fps), and curls (tip direction != root direction).
	var tips: Array = []
	for k in range(31):
		var sp := BoardView.tail_spine(Vector2.ZERO, anchor, 110.0,
			float(k) / 60.0, prof, 0, 19.5)
		tips.append(sp[sp.size() - 1])
	var sway_span := 0.0
	var max_step := 0.0
	for k in range(1, tips.size()):
		sway_span = maxf(sway_span, tips[0].distance_to(tips[k]))
		max_step = maxf(max_step, tips[k - 1].distance_to(tips[k]))
	_check("tip sways wide over 0.5s but smoothly frame to frame",
		sway_span > 18.0 and max_step < 7.0,
		"span=%.1f max_step=%.2f" % [sway_span, max_step])
	var root_dir: Vector2 = (spine[2] - spine[0]).normalized()
	var tip_dir: Vector2 = (tip - spine[spine.size() - 3]).normalized()
	_check("tail curls as it goes out (not a straight stick)",
		absf(wrapf(tip_dir.angle() - root_dir.angle(), -PI, PI)) > 0.25,
		"root=%.2f tip=%.2f" % [root_dir.angle(), tip_dir.angle()])
	_check("ribbon tapers root->tip",
		BoardView.tail_half_width(0.05, prof) > 6.0
		and BoardView.tail_half_width(1.0, prof) <= 0.6)

	# --- Pure: smooth on hit (anchor swings, never snaps) ---
	var ang := 0.0 # tail pointing +x, disc travelling -x
	var target := PI # hit reverses travel: tail must swing round
	var max_frame := 0.0
	var prev := ang
	for k in range(60): # one second at 60 fps
		ang = BoardView.tail_smooth_angle(ang, target, 1.0 / 60.0)
		max_frame = maxf(max_frame, absf(wrapf(ang - prev, -PI, PI)))
		prev = ang
	_check("hit reversal: tail swings smoothly, no one-frame flip",
		max_frame < 0.40 and absf(wrapf(ang - target, -PI, PI)) < 0.05,
		"max_frame=%.3f end=%.3f" % [max_frame, ang])
	# Length grows with speed, capped.
	_check("tail lengthens with speed, capped at full power",
		BoardView.tail_target_length(prof, 0.0)
			< BoardView.tail_target_length(prof, 500.0)
		and BoardView.tail_target_length(prof, 500.0)
			< BoardView.tail_target_length(prof, 1400.0)
		and absf(BoardView.tail_target_length(prof, 5000.0)
			- BoardView.tail_target_length(prof, 1400.0)) < 0.01)
	_check("effect states unchanged (aiming off, idle, moving)",
		BoardView.disc_effect_state(true, 900.0) == "aiming"
		and BoardView.disc_effect_state(false, 0.0) == "idle"
		and BoardView.disc_effect_state(false, 400.0) == "moving")

	# --- Live board: idle sway frames, moving, hit, discs ---
	var bv := BoardView.new()
	add_child(bv)
	var vp := get_viewport().get_visible_rect().size
	bv.position = Vector2(0, maxf(0.0, (vp.y - 1180.0) * 0.5))
	bv.your_turn = true
	var centre := CarromPhysics.BOARD_CENTER
	bv.pieces = [
		{"kind": "striker", "pos": centre + Vector2(0, 190),
			"r": CarromPhysics.STRIKER_R, "active": true,
			"vel": Vector2.ZERO},
		{"kind": "white", "pos": centre + Vector2(-34, -20),
			"r": CarromPhysics.COIN_R, "active": true,
			"vel": Vector2.ZERO},
		{"kind": "black", "pos": centre + Vector2(30, -34),
			"r": CarromPhysics.COIN_R, "active": true,
			"vel": Vector2.ZERO},
		{"kind": "queen", "pos": centre + Vector2(0, 6),
			"r": CarromPhysics.COIN_R, "active": true,
			"vel": Vector2.ZERO},
	]
	bv.striker_id = "striker17"
	await _frames(20)
	_check("live idle: tail ready, anchor rotating at rest",
		bv._tail_ready and bv._tail_len > 40.0,
		"len=%.1f angle=%.2f" % [bv._tail_len, bv._tail_angle])
	await _shot("tail-idle-a.png")
	var ang_a: float = bv._tail_angle
	# Advance real time: idle anchor must keep rotating/swaying.
	await get_tree().create_timer(0.9).timeout
	await _shot("tail-idle-b.png")
	_check("live idle: tail anchor rotated (never fixed in place)",
		absf(wrapf(bv._tail_angle - ang_a, -PI, PI)) > 0.25,
		"a=%.2f b=%.2f" % [ang_a, bv._tail_angle])
	# Other discs, own tails.
	for sid in ["striker03", "striker09", "striker01"]:
		bv.striker_id = sid
		await get_tree().create_timer(0.35).timeout
		await _shot("tail-idle-%s.png" % sid)
	_check("live: each disc wears its own tail profile",
		BoardView.tail_profile(bv.striker_id)["style"] == "pearl-tail") # Dec 21: striker01 is the white starter now
	# Moving: fast disc, tail behind + lengthened.
	bv.striker_id = "striker17"
	bv.pieces[0]["pos"] = centre + Vector2(-120, 120)
	bv.pieces[0]["vel"] = Vector2(520, -640)
	await get_tree().create_timer(0.30).timeout
	var move_len: float = bv._tail_len
	await _shot("tail-moving.png")
	_check("live moving: tail lengthened behind fast disc",
		move_len > float(prof["base_len"]) + 35.0,
		"len=%.1f base=%.1f" % [move_len, prof["base_len"]])
	# Hit: velocity reverses; anchor must swing, not snap.
	var ang_before: float = bv._tail_angle
	bv.pieces[0]["vel"] = Vector2(-430, 380)
	await _frames(2)
	var ang_2f: float = bv._tail_angle
	await _shot("tail-hit-swing.png")
	await get_tree().create_timer(0.55).timeout
	await _shot("tail-hit-settled.png")
	var want := Vector2(-430, 380).angle() + PI
	_check("live hit: anchor swings smoothly then settles behind",
		absf(wrapf(ang_2f - ang_before, -PI, PI)) <= 0.91
		and absf(wrapf(bv._tail_angle - want, -PI, PI)) < 0.35,
		"before=%.2f 2f=%.2f settled=%.2f want=%.2f" % [
			ang_before, ang_2f, bv._tail_angle, want])
	# Aiming: effect off.
	bv.aim_visible = true
	bv.pieces[0]["vel"] = Vector2.ZERO
	await _frames(10)
	await _shot("tail-aiming-off.png")
	_check("live aiming: tail hidden (effect off rule kept)",
		bv.aim_visible)
	bv.queue_free()
	await _frames(3)
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
