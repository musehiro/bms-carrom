extends Node
## Dec 18 (user screenshot 6460): a white coin rested over the
## bottom-left pocket, most of the disc covering the hole, and
## never fell in — its centre was 22px from the pocket centre,
## just outside the old 21px capture radius, while the board
## art's visible hole is ~27px radius. Capture radius is now
## 28px (coin) / 30px (striker), swept along the travelled
## segment and swept over resting pieces every substep; a slow
## or resting piece still hanging over the rim (centre within
## POCKET_R + piece radius) tips in instead of resting on the
## pocket, while a fast rim clip keeps rolling.
## xvfb-run godot --resolution 720x1640 --path . \
##   res://tests/dec18_pocket_capture_verify.tscn
var _pass := 0
var _fail := 0

func _check(nm: String, ok: bool, detail: String = "") -> void:
	if ok:
		_pass += 1
		print("PASS: ", nm)
	else:
		_fail += 1
		print("FAIL: ", nm, " ", detail)

func _ready() -> void:
	_test_capture_radius()
	_test_screenshot_6460_resting_over_hole()
	_test_resting_all_pockets()
	_test_rim_tip_in()
	_test_outside_rim_stays()
	_test_slow_rim_roll_falls()
	_test_fast_rim_clip_keeps_rolling()
	_test_swept_segment_radius()
	_test_striker_capture_and_rim()
	_test_rim_deterministic()
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)

func _bl() -> Vector2:
	return CarromPhysics.pocket_centers()[2] # bottom-left, screenshot 6460

func _test_capture_radius() -> void:
	var coin := CarromPhysics.make_piece("white", Vector2.ZERO)
	var striker := CarromPhysics.make_piece("striker", Vector2.ZERO)
	_check("coin capture radius covers visible hole (28)",
		absf(CarromPhysics.pocket_capture_radius(coin) - 28.0) < 0.001,
		str(CarromPhysics.pocket_capture_radius(coin)))
	# Dec 19 disc-bigger job: disc r22 vs coin r16 -> 28 + 6*0.5.
	_check("striker capture radius scaled for bigger disc (31)",
		absf(CarromPhysics.pocket_capture_radius(striker) - 31.0) < 0.001,
		str(CarromPhysics.pocket_capture_radius(striker)))

func _test_screenshot_6460_resting_over_hole() -> void:
	# Measured from screenshot 6460: coin centre 22px from the
	# bottom-left pocket centre, at rest, over the visible hole.
	var coin := CarromPhysics.make_piece("white", _bl() + Vector2(17, -14))
	_check("6460 setup centre is 22px out (old radius missed it)",
		absf((coin["pos"] as Vector2).distance_to(_bl()) - 22.0) < 0.1
		and (coin["pos"] as Vector2).distance_to(_bl()) > 21.0)
	var hit := CarromPhysics.step([coin], CarromPhysics.FIXED_DT)
	_check("6460 coin resting over hole falls in",
		hit.size() == 1 and not bool(coin["active"])
		and int(coin.get("pocket_idx", -1)) == 2,
		"hit=%d active=%s" % [hit.size(), str(coin["active"])])
	# Near the edge of the visible hole, still at rest.
	var edge := CarromPhysics.make_piece("black", _bl() + Vector2(19.5, -19.5))
	var hit2 := CarromPhysics.step([edge], CarromPhysics.FIXED_DT)
	_check("coin resting at 27.6px (hole edge) falls in",
		hit2.size() == 1 and not bool(edge["active"]))

func _test_resting_all_pockets() -> void:
	var centers := CarromPhysics.pocket_centers()
	var inward := [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]
	var all_in := true
	for i in range(4):
		var coin := CarromPhysics.make_piece("white",
			(centers[i] as Vector2) + (inward[i] as Vector2) * 15.6) # 22px out
		var hit := CarromPhysics.step([coin], CarromPhysics.FIXED_DT)
		if hit.size() != 1 or bool(coin["active"]) \
				or int(coin.get("pocket_idx", -1)) != i:
			all_in = false
	_check("resting coin 22px out falls in at all 4 pockets", all_in)

func _test_rim_tip_in() -> void:
	# Centre 31.1px out: outside capture, disc still hangs over
	# the hole (POCKET_R + COIN_R = 39). At rest it must tip in,
	# never rest on the pocket.
	var coin := CarromPhysics.make_piece("white", _bl() + Vector2(22, -22))
	var pocketed := false
	for i in range(120):
		var hit := CarromPhysics.step([coin], CarromPhysics.FIXED_DT)
		if hit.size() == 1:
			pocketed = true
			break
	_check("resting coin hanging over rim tips in",
		pocketed and not bool(coin["active"]),
		"pos=%s vel=%s" % [str(coin["pos"]), str(coin["vel"])])

func _test_outside_rim_stays() -> void:
	# Centre 47.4px out: beyond the Dec 19 rim zone (capture
	# 28 + coin 16 = 44, screenshot 6567), the coin no longer
	# overlaps the visible hole, so it is legitimately resting
	# on the board and must stay put. (At 42.4px it now tips
	# in — its disc still overlaps the hole the player sees.)
	var coin := CarromPhysics.make_piece("white", _bl() + Vector2(33.5, -33.5))
	for i in range(60):
		CarromPhysics.step([coin], CarromPhysics.FIXED_DT)
	_check("coin clear of the hole rests on the board",
		bool(coin["active"]) and (coin["vel"] as Vector2) == Vector2.ZERO
		and (coin["pos"] as Vector2).distance_to(_bl() + Vector2(33.5, -33.5)) < 0.01,
		"pos=%s vel=%s" % [str(coin["pos"]), str(coin["vel"])])

func _test_slow_rim_roll_falls() -> void:
	# Slow tangential roll past the pocket at 30px: rim pull
	# curves it in instead of letting it die on the rim.
	var coin := CarromPhysics.make_piece("white", _bl() + Vector2(30, -25))
	coin["vel"] = Vector2(0, 120)
	var res := CarromPhysics.simulate([coin], 3.0)
	_check("slow roll over the rim falls in",
		(res["pocketed"] as Array).has("white") and not bool(coin["active"]),
		str(res))

func _test_fast_rim_clip_keeps_rolling() -> void:
	# Same 30px line at 900px/s: outside capture radius and too
	# fast for rim pull, so it clips past and stays in play.
	var coin := CarromPhysics.make_piece("white", _bl() + Vector2(30, -140))
	coin["vel"] = Vector2(0, 900)
	for i in range(40):
		CarromPhysics.step([coin], CarromPhysics.FIXED_DT)
	_check("fast rim clip at 30px is not captured",
		bool(coin["active"]), "pos=%s vel=%s" % [str(coin["pos"]), str(coin["vel"])])

func _test_swept_segment_radius() -> void:
	var pocket := _bl()
	# Path passing 26px from the centre, both endpoints far
	# outside: swept capture takes it (no jump-over at speed).
	var from := pocket + Vector2(26, -60)
	var to := pocket + Vector2(26, 60)
	_check("swept segment within capture radius hits",
		from.distance_to(pocket) > CarromPhysics.POCKET_CAPTURE
		and CarromPhysics._pocket_hit_segment(from, to) == 2)
	# Path passing 30px out is a rim clip, not a capture.
	var from2 := pocket + Vector2(30, -60)
	var to2 := pocket + Vector2(30, 60)
	_check("swept segment at rim distance misses",
		CarromPhysics._pocket_hit_segment(from2, to2) == -1)

func _test_striker_capture_and_rim() -> void:
	var striker := CarromPhysics.make_piece("striker", _bl() + Vector2(21, -21))
	var hit := CarromPhysics.step([striker], CarromPhysics.FIXED_DT)
	_check("striker resting 29.7px out falls in (foul, not resting)",
		hit.size() == 1 and not bool(striker["active"]))
	var rim := CarromPhysics.make_piece("striker", _bl() + Vector2(24.7, -24.7))
	var pocketed := false
	for i in range(120):
		if CarromPhysics.step([rim], CarromPhysics.FIXED_DT).size() == 1:
			pocketed = true
			break
	_check("striker hanging over rim (34.9px) tips in",
		pocketed and not bool(rim["active"]))

func _test_rim_deterministic() -> void:
	var sigs: Array = []
	for run in range(2):
		var coin := CarromPhysics.make_piece("white", _bl() + Vector2(22, -22))
		for i in range(120):
			CarromPhysics.step([coin], CarromPhysics.FIXED_DT)
			if not bool(coin["active"]):
				break
		sigs.append("%s:%s" % [str(coin["pos"]), str(coin["active"])])
	_check("rim tip-in replay identical (online determinism)",
		sigs[0] == sigs[1], "%s vs %s" % [sigs[0], sigs[1]])
