extends Node
## Dec 19 Gemini aim + no pocket flower verify.
## xvfb-run godot --resolution 720x1640 --path . \
##   res://tests/dec19_gemini_aim_verify.tscn -- <outdir>
var OUT := "/tmp/geminiaim"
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
func _shot(nm: String) -> Image:
	await _frames(12)
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + "/" + nm)
	print("SHOT: ", nm, " ", img.get_size())
	return img
func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		OUT = args[0]
	DirAccess.make_dir_recursive_absolute(OUT)
	var spec := BoardView.gemini_aim_spec()
	_check("spec: pull110 guide260 spacing14 r3.2",
		spec["max_pull_distance"] == 110.0 and spec["max_guide_length"] == 260.0
		and spec["dot_spacing"] == 14.0 and spec["dot_radius"] == 3.2, str(spec))
	_check("spec: arrow 26->95 start18 head16",
		spec["arrow_min"] == 26.0 and spec["arrow_max"] == 95.0
		and spec["arrow_start"] == 18.0 and spec["head_len"] == 16.0)
	_check("spec: circle .18/.35 back 18/2.5/11/.7 guide .95",
		spec["circle_fill_alpha"] == 0.18 and spec["circle_arc_alpha"] == 0.35
		and spec["back_dot_start"] == 18.0 and spec["back_dot_r"] == 2.5
		and spec["back_dot_spacing"] == 11.0 and spec["back_dot_alpha"] == 0.7
		and spec["guide_dot_alpha"] == 0.95)
	var lo := BoardView.aim_pull_geometry(0.0, 600.0)
	var mid := BoardView.aim_pull_geometry(0.5, 600.0)
	var hi := BoardView.aim_pull_geometry(1.0, 600.0)
	_check("arrow length 26 low, 95 max, tip=start+len",
		absf(float(lo["arrow_len"]) - 26.0) < 0.01
		and absf(float(hi["arrow_len"]) - 95.0) < 0.01
		and absf(float(hi["tip_dist"]) - 113.0) < 0.01, "%s %s" % [lo, hi])
	_check("circle r=110 max pull, back grows to 110",
		float(lo["circle_r"]) == 110.0 and float(hi["back_len"]) == 110.0
		and float(mid["back_len"]) == 55.0)
	# Dec 19 night (user): pressure-only length, free disc 5
	# dots fixed, guide drawn over a nearby coin, never cut.
	_check("free disc 5 dots every14 past tip+10",
		int(hi["dots_visible"]) == 5
		and absf(float(hi["guide_end"]) - 179.0) < 0.01, str(hi))
	var near := BoardView.aim_pull_geometry(1.0, 55.0)
	_check("near coin does not shorten arrow/guide",
		float(near["tip_dist"]) == float(hi["tip_dist"])
		and float(near["guide_end"]) == float(hi["guide_end"]), str(near))
	var c0 := BoardView.aim_power_colour(0.0)
	var c25 := BoardView.aim_power_colour(0.25)
	var c50 := BoardView.aim_power_colour(0.5)
	var c100 := BoardView.aim_power_colour(1.0)
	_check("colour yellow->orange->red by power",
		c0.g > 0.8 and c25.g > c50.g and c50.g > c100.g
		and c100.r > 0.95 and c100.g < 0.2, "%s %s %s %s" % [c0, c25, c50, c100])
	_check("paid disc keeps angle tier + length bonus",
		int(BoardView.aim_profile("striker20")["angle_tier"]) == 4
		and BoardView.aim_max_len(1, "striker20") > BoardView.aim_max_len(1, "striker01"))
	_check("sizes coin32 disc44 pocket46",
		CarromPhysics.COIN_R == 16.0 and CarromPhysics.STRIKER_R == 22.0
		and CarromPhysics.POCKET_R == 23.0)
	var snap := {}
	for k in ["player_name", "xp", "coins", "tutorial_seen", "world_rank",
			"equipped_striker", "equipped_trail", "equipped_board", "equipped_puck"]:
		snap[k] = Save.get(k)
	Save.player_name = "Buddhika"
	Save.xp = 1000
	Save.coins = 125000
	Save.tutorial_seen = true
	Save.world_rank = 0
	Save.equipped_striker = "striker01"
	Save.equipped_trail = "none"
	Save.equipped_board = "board01"
	Save.equipped_puck = "puckset01"
	var m := MatchScreen.new()
	m.setup("online", 0, 0, "Vishan", 5, null, 0, 100, 100, false, true,
		"classic", {"board": "board01", "puck": "puckset01", "striker": "striker01"})
	add_child(m)
	await _frames(200)
	var bv = m.board_view
	bv.your_turn = true
	var striker_pos: Vector2 = CarromPhysics.BOARD_CENTER + Vector2(0, 190)
	var coin_pos: Vector2 = striker_pos + Vector2(0, -200)
	var placed_striker := false
	var placed_coin := false
	for p in bv.pieces:
		var kind := String(p["kind"])
		if kind == "striker" and not placed_striker:
			p["pos"] = striker_pos
			p["prev_pos"] = striker_pos
			p["vel"] = Vector2.ZERO
			p["active"] = true
			placed_striker = true
		elif kind == "white" and not placed_coin:
			p["pos"] = coin_pos
			p["prev_pos"] = coin_pos
			p["vel"] = Vector2.ZERO
			p["active"] = true
			placed_coin = true
		elif kind != "striker":
			p["active"] = false
	bv.aim_visible = true
	bv.aim_from = striker_pos
	bv.aim_dir = Vector2.UP
	bv.aim_mode = "full"
	for spec2 in [[0.08, "aim-low-yellow.png"], [0.5, "aim-mid-orange.png"],
			[1.0, "aim-full-red-coin.png"]]:
		bv.aim_power = float(spec2[0])
		bv.queue_redraw()
		await _shot(String(spec2[1]))
	# Rail: hide coin, guide runs to rail / 260 cap.
	for p in bv.pieces:
		if String(p["kind"]) != "striker":
			p["active"] = false
	bv.aim_power = 1.0
	bv.queue_redraw()
	await _shot("aim-full-rail.png")
	bv.aim_visible = false
	# Pocket drop: no flower burst, stack stays, puff only.
	var pocket: Vector2 = CarromPhysics.pocket_centers()[0]
	bv.add_to_pocket("white", 0)
	bv.spawn_puff(pocket, Color(0.98, 0.96, 0.91), "white")
	_check("pocket: no motes/flashes state, puff only, stack kept",
		bv.get("_pocket_motes") == null and bv.get("_pocket_flashes") == null
		and bv._puffs.size() == 1 and bv.pocketed_stack.size() >= 1)
	bv.queue_redraw()
	await _shot("pocket-drop-no-flower-1.png")
	await _frames(10)
	bv.queue_redraw()
	await _shot("pocket-drop-no-flower-2.png")
	m.queue_free()
	await _frames(5)
	for k in snap:
		Save.set(k, snap[k])
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
