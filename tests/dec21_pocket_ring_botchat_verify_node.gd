extends Node
## Dec 21 (user photo 6783 + bot chat refined 19:00):
## (1) Yellow aim ring was offset/cut against the painted hole,
## piece over the painting did not fall. Visual hole (d46) +
## ring now drawn exactly on the physics centre, cup covering
## the painted hole; capture/rim same centre, all 4 pockets.
## (2) Bot reaction: ~1 match in 2, one short phrase+smiley
## near profile, only clearly winning / about to lose, capped.
## xvfb-run godot --resolution 720x1640 --path . \
##   res://tests/dec21_pocket_ring_botchat_verify.tscn -- <outdir>
var OUT := "/tmp/pocketring"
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
	_test_geometry()
	_test_edge_falls_all_pockets()
	_test_bot_chat_logic()
	await _test_screenshots()
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)

func _test_geometry() -> void:
	_check("sizes kept coin32 disc44 pocket46",
		CarromPhysics.COIN_R == 16.0 and CarromPhysics.STRIKER_R == 22.0
		and CarromPhysics.POCKET_R == 23.0)
	var centers := CarromPhysics.pocket_centers()
	var sym := centers.size() == 4
	for c in centers:
		var d: Vector2 = (c as Vector2) - CarromPhysics.BOARD_CENTER
		if absf(absf(d.x) - absf(d.y)) > 0.001:
			sym = false
		if not centers.has(CarromPhysics.BOARD_CENTER - d):
			sym = false
	_check("all 4 centres symmetric/equal", sym, str(centers))
	var spec := BoardView.pocket_visual_spec()
	_check("visual hole = POCKET_R, ring concentric just outside",
		float(spec["hole_r"]) == CarromPhysics.POCKET_R
		and float(spec["ring_r"]) == CarromPhysics.POCKET_R + 4.0
		and float(spec["cup_r"]) > float(spec["ring_r"]))
	var coin := CarromPhysics.make_piece("white", Vector2.ZERO)
	_check("capture 28 / rim 44 unchanged",
		CarromPhysics.pocket_capture_radius(coin) == 28.0
		and CarromPhysics.pocket_rim_zone(coin) == 44.0)

func _test_edge_falls_all_pockets() -> void:
	# Resting piece overlapping the visual hole edge (centre 38px
	# out: disc overlaps hole r23) and one hanging further (42px)
	# must fall at EVERY pocket; one clear of the hole (47px)
	# legitimately rests.
	var centers := CarromPhysics.pocket_centers()
	var inward := [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]
	for dist in [30.0, 38.0, 42.0]:
		var all_in := true
		for i in range(4):
			var coin := CarromPhysics.make_piece("white",
				(centers[i] as Vector2) + (inward[i] as Vector2).normalized() * dist)
			var res := CarromPhysics.simulate([coin], 3.0)
			if not (res["pocketed"] as Array).has("white") \
					or int(coin.get("pocket_idx", -1)) != i:
				all_in = false
		_check("resting coin %dpx out falls at all 4 pockets" % int(dist), all_in)
	var all_stay := true
	for i in range(4):
		var start: Vector2 = (centers[i] as Vector2) \
			+ (inward[i] as Vector2).normalized() * 47.0
		var coin := CarromPhysics.make_piece("white", start)
		CarromPhysics.simulate([coin], 1.0)
		if not bool(coin["active"]):
			all_stay = false
	_check("coin clear of hole (47px) rests at all 4", all_stay)

func _test_bot_chat_logic() -> void:
	var chatty := 0
	for n in range(200):
		if QuickChat.bot_chatty(n * 7919 + 13):
			chatty += 1
	_check("roughly one match in two chatty", chatty > 70 and chatty < 130, str(chatty))
	_check("no reaction when not chatty / no mood",
		not QuickChat.bot_should_react(false, "winning", 0, 99)
		and not QuickChat.bot_should_react(true, "", 0, 99))
	_check("reaction allowed first clear moment",
		QuickChat.bot_should_react(true, "winning", 0, 0)
		and QuickChat.bot_should_react(true, "losing", 0, 0))
	_check("cap 2 per match + gap enforced",
		not QuickChat.bot_should_react(true, "winning", 2, 99)
		and not QuickChat.bot_should_react(true, "losing", 1, 2)
		and QuickChat.bot_should_react(true, "losing", 1, 5))
	var phrases_ok := true
	var seen := {}
	for mood in ["winning", "losing"]:
		for personality in range(12):
			for count in range(1, 3):
				var t := QuickChat.bot_reaction(mood, personality, count)
				seen[t] = true
				if not QuickChat.is_allowed_chat(t) or t.length() > 14 \
						or "bot" in t.to_lower():
					phrases_ok = false
	_check("phrases short, allowed, never reveal bot", phrases_ok)
	_check("phrases vary by personality", seen.size() >= 8, str(seen.size()))

func _test_screenshots() -> void:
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
	Save.equipped_board = "board01"
	Save.equipped_puck = "puckset01"
	var m := MatchScreen.new()
	m.setup("bot", 0, 0, "Luke8", 20, null, 0, 1000, 1000, false,
		false, "classic", {"board": "board01", "puck": "puckset01",
		"striker": "striker01"})
	add_child(m)
	await _frames(10)
	# Aim ring on the top-right pocket (the user's photo corner)
	# + a white coin resting over its edge.
	m.board_view.pocket_glow = 1
	var tr: Vector2 = CarromPhysics.pocket_centers()[1]
	var coin: Dictionary = {}
	for pc in m.pieces:
		if String(pc["kind"]) == "white":
			coin = pc
			break
	coin["pos"] = tr + Vector2(-1, 1).normalized() * 36.0
	coin["prev_pos"] = coin["pos"]
	coin["vel"] = Vector2.ZERO
	m.board_view.queue_redraw()
	await _shot("pocket-ring-tr-before.png")
	# Physics: that edge coin falls in.
	var res := CarromPhysics.simulate(m.pieces, 3.0)
	_check("edge coin over TR hole falls in",
		(res["pocketed"] as Array).has("white") and not bool(coin["active"]),
		str(res))
	m.board_view.add_to_pocket("white", 1)
	# Bot reaction bubble near the opponent profile.
	QuickChat.show_profile_bubble(m._hud_root,
		QuickChat.bot_reaction("winning", 3, 1))
	m.board_view.queue_redraw()
	await _shot("pocket-ring-tr-after-botchat.png")
	m.queue_free()
	await _frames(5)
	for k in snap:
		Save.set(k, snap[k])
