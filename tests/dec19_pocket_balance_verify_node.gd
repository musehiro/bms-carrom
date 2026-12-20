extends Node
## Dec 19 (user screenshot 6567, board10 purple): a cream coin
## rested overlapping the bottom-left hole and never fell in.
## Measured: coin centre ~32px from the pocket centre (design
## px), disc overlapping the visible hole (~28-30px radius),
## outside capture 28 but inside the old rim zone 39 — yet it
## stayed, because the shot could settle in the same step
## positional correction pushed it over the rim, and physics
## only steps while phase == "shooting".
## Fix: rim zone = capture + piece radius (coin 44, striker
## 53) so any slow/resting disc overlapping the visible hole
## tips in, and all_stopped() is false while a piece hangs
## over a pocket, so the settle gate can never strand it.
## All 4 pockets share one centre offset / capture / rim zone.
## xvfb-run godot --resolution 720x1640 --path . \
##   res://tests/dec19_pocket_balance_verify.tscn -- <outdir>
var OUT := "/tmp/pocketbalance"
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
	_test_equal_pockets()
	_test_screenshot_6567()
	_test_all_pockets_tip_in()
	_test_clear_of_hole_stays()
	_test_striker_rim()
	_test_fast_clip_keeps_rolling()
	await _test_screenshots()
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)

func _test_equal_pockets() -> void:
	# One shared geometry: centres symmetric about the board
	# centre, same capture and rim zone at every pocket.
	var centers := CarromPhysics.pocket_centers()
	var sym := centers.size() == 4
	for c in centers:
		var d: Vector2 = (c as Vector2) - CarromPhysics.BOARD_CENTER
		if absf(absf(d.x) - absf(d.y)) > 0.001:
			sym = false
		if not centers.has(CarromPhysics.BOARD_CENTER - d):
			sym = false
	_check("all 4 pocket centres symmetric/equal", sym, str(centers))
	var coin := CarromPhysics.make_piece("white", Vector2.ZERO)
	var striker := CarromPhysics.make_piece("striker", Vector2.ZERO)
	_check("coin capture 28 / rim zone 44 (visible hole + disc)",
		absf(CarromPhysics.pocket_capture_radius(coin) - 28.0) < 0.001
		and absf(CarromPhysics.pocket_rim_zone(coin) - 44.0) < 0.001,
		"cap=%s rim=%s" % [str(CarromPhysics.pocket_capture_radius(coin)),
			str(CarromPhysics.pocket_rim_zone(coin))])
	_check("striker capture 31 / rim zone 53",
		absf(CarromPhysics.pocket_capture_radius(striker) - 31.0) < 0.001
		and absf(CarromPhysics.pocket_rim_zone(striker) - 53.0) < 0.001)

func _test_screenshot_6567() -> void:
	# The exact fault: cream coin resting ~32px from the
	# bottom-left pocket centre, overlapping the hole.
	var bl: Vector2 = CarromPhysics.pocket_centers()[2]
	var coin := CarromPhysics.make_piece("white", bl + Vector2(30, -10))
	_check("6567 setup centre ~32px out, over the hole edge",
		absf((coin["pos"] as Vector2).distance_to(bl) - 31.6) < 0.2)
	_check("6567 resting coin is NOT settled (settle gate)",
		not CarromPhysics.all_stopped([coin]))
	var res := CarromPhysics.simulate([coin], 3.0)
	_check("6567 coin falls in, shot then settles",
		(res["pocketed"] as Array).has("white")
		and not bool(coin["active"])
		and int(coin.get("pocket_idx", -1)) == 2
		and CarromPhysics.all_stopped([coin]), str(res))

func _test_all_pockets_tip_in() -> void:
	# Resting coin 42px out (disc overlapping the visible
	# hole, beyond the old 39 rim zone) tips in at EVERY
	# pocket — balanced, no pocket weaker than another.
	var centers := CarromPhysics.pocket_centers()
	var inward := [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]
	var all_in := true
	for i in range(4):
		var coin := CarromPhysics.make_piece("white",
			(centers[i] as Vector2) + (inward[i] as Vector2).normalized() * 42.0)
		if CarromPhysics.all_stopped([coin]):
			all_in = false
		var res := CarromPhysics.simulate([coin], 3.0)
		if not (res["pocketed"] as Array).has("white") \
				or int(coin.get("pocket_idx", -1)) != i:
			all_in = false
	_check("resting coin 42px out tips in at all 4 pockets", all_in)

func _test_clear_of_hole_stays() -> void:
	# 47px out: disc clear of the visible hole — legitimately
	# resting on the board at every pocket, settled at once.
	var centers := CarromPhysics.pocket_centers()
	var inward := [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]
	var all_stay := true
	for i in range(4):
		var start: Vector2 = (centers[i] as Vector2) \
			+ (inward[i] as Vector2).normalized() * 47.0
		var coin := CarromPhysics.make_piece("white", start)
		if not CarromPhysics.all_stopped([coin]):
			all_stay = false
		CarromPhysics.simulate([coin], 1.0)
		if not bool(coin["active"]) \
				or (coin["pos"] as Vector2).distance_to(start) > 0.01:
			all_stay = false
	_check("coin clear of the hole (47px) rests at all 4 pockets", all_stay)

func _test_striker_rim() -> void:
	# Striker disc overlapping the hole at rest (50px out,
	# rim zone 53) tips in — foul, never resting on the pocket.
	var bl: Vector2 = CarromPhysics.pocket_centers()[2]
	var striker := CarromPhysics.make_piece("striker",
		bl + Vector2(1, -1).normalized() * 50.0)
	_check("striker hanging over rim is not settled",
		not CarromPhysics.all_stopped([striker]))
	var res := CarromPhysics.simulate([striker], 3.0)
	_check("striker hanging over rim tips in",
		bool(res["striker_pocketed"]) and not bool(striker["active"]),
		str(res))

func _test_fast_clip_keeps_rolling() -> void:
	# Fast rim clip at 40px: outside capture, too fast for rim
	# pull — clips past, stays in play (not a fall).
	var bl: Vector2 = CarromPhysics.pocket_centers()[2]
	var coin := CarromPhysics.make_piece("white", bl + Vector2(40, -140))
	coin["vel"] = Vector2(0, 900)
	for i in range(40):
		CarromPhysics.step([coin], CarromPhysics.FIXED_DT)
	_check("fast rim clip at 40px is not captured",
		bool(coin["active"]),
		"pos=%s vel=%s" % [str(coin["pos"]), str(coin["vel"])])

func _test_screenshots() -> void:
	# Board10 (the screenshot 6567 board): cream coin over the
	# bottom-left hole, then after the physics falls it in.
	var snap := {}
	for k in ["player_name", "xp", "coins", "tutorial_seen",
			"world_rank", "equipped_striker", "equipped_trail",
			"equipped_board", "equipped_puck"]:
		snap[k] = Save.get(k)
	Save.player_name = "Buddhika"
	Save.xp = 2 * 500
	Save.coins = 125000
	Save.tutorial_seen = true
	Save.world_rank = 0
	Save.equipped_striker = "striker01"
	Save.equipped_trail = "none"
	Save.equipped_board = "board10"
	Save.equipped_puck = "puckset01"
	var m := MatchScreen.new()
	m.setup("online", 0, 0, "Luke8", 20, null, 0, 1000, 1000, false,
		true, "classic", {"board": "board10", "puck": "puckset01",
		"striker": "striker01"})
	add_child(m)
	await _frames(10)
	var bl: Vector2 = CarromPhysics.pocket_centers()[2]
	var cream: Dictionary = {}
	for p in m.pieces:
		if String(p["kind"]) == "white":
			cream = p
			break
	cream["pos"] = bl + Vector2(30, -10)
	cream["prev_pos"] = cream["pos"]
	cream["vel"] = Vector2.ZERO
	m.board_view.queue_redraw()
	await _shot("6567-coin-over-hole-before.png")
	var res := CarromPhysics.simulate(m.pieces, 3.0)
	_check("screenshot board10 coin pocketed by physics",
		(res["pocketed"] as Array).has("white") and not bool(cream["active"]),
		str(res))
	m.board_view.add_to_pocket("white", 2)
	m.board_view.queue_redraw()
	await _shot("6567-coin-fallen-in-after.png")
	m.queue_free()
	await _frames(5)
	for k in snap:
		Save.set(k, snap[k])
