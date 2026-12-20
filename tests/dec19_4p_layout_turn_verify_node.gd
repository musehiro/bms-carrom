extends Node
## Dec 19 (user, screenshot 6569): 4-player layout + turn order.
## - ALL FOUR players shown with profile pics in a 2x2 grid:
##   me + partner LEFT column, opponents RIGHT column, top/bottom.
## - Two piece types per team shown: my team one type, opponents
##   the other, chip in every cell.
## - Turn passes round the board to the player on the RIGHT:
##   seats 0 bottom, 1 right, 2 top (partner opposite), 3 left;
##   a miss passes 0 -> 1 -> 2 -> 3 -> 0.
## xvfb-run godot --resolution 720x1640 --path . res://tests/dec19_4p_layout_turn_verify.tscn -- <outdir>
var OUT := "/tmp/4playout"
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
	await _frames(25)
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + "/" + nm)
	print("SHOT: ", nm, " ", img.get_size())

func _cx(c: Control) -> float:
	return c.get_global_rect().get_center().x

func _cy(c: Control) -> float:
	return c.get_global_rect().get_center().y

func _roster() -> Array:
	return [
		{"name": "Alice", "level": 30, "stake": 100, "seat": 0, "avatar_id": ""},
		{"name": "Ruwan", "level": 12, "stake": 100, "seat": 1, "avatar_id": ""},
		{"name": "PartnerPal", "level": 18, "stake": 100, "seat": 2, "avatar_id": ""},
		{"name": "Lefty", "level": 9, "stake": 100, "seat": 3, "avatar_id": ""}]

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		OUT = args[0]
	DirAccess.make_dir_recursive_absolute(OUT)
	var save_bytes := FileAccess.get_file_as_bytes(Save.SAVE_PATH)
	var snap := {}
	for k in ["player_name", "xp", "coins", "tutorial_seen", "world_rank",
			"equipped_striker", "equipped_trail", "equipped_board", "equipped_puck",
			"pending_stake", "pending_pot"]:
		snap[k] = Save.get(k)
	Save.player_name = "BUDDHIKA"
	Save.xp = 29 * 500
	Save.coins = 125000
	Save.tutorial_seen = true
	Save.world_rank = 0
	Save.pending_stake = 0
	Save.pending_pot = 0

	# --- Seat sides round the board (4p), singles unchanged. ---
	var c := CarromPhysics.BOARD_CENTER
	_check("4p seat sides bottom/right/top/left",
		CarromPhysics.seat_side(0, 4) == "bottom"
		and CarromPhysics.seat_side(1, 4) == "right"
		and CarromPhysics.seat_side(2, 4) == "top"
		and CarromPhysics.seat_side(3, 4) == "left")
	_check("4p baselines on those sides, partner opposite",
		CarromPhysics.baseline_pos(0, 4).y > c.y
		and CarromPhysics.baseline_pos(1, 4).x > c.x
		and CarromPhysics.baseline_pos(2, 4).y < c.y
		and CarromPhysics.baseline_pos(3, 4).x < c.x)
	_check("2p baselines unchanged (me bottom, opponent top)",
		CarromPhysics.baseline_pos(0).y > c.y
		and CarromPhysics.baseline_pos(1).y < c.y
		and CarromPhysics.baseline_axis(1) == "x"
		and CarromPhysics.baseline_axis(1, 4) == "y"
		and CarromPhysics.baseline_axis(2, 4) == "x")

	# --- Turn passes to the right player, round the board. ---
	var st := CarromRules.fresh_state(0, 4)
	var order: Array = [int(st["turn"])]
	for i in range(4):
		CarromRules.resolve_shot(st, [], false) # clean miss
		order.append(int(st["turn"]))
	_check("miss passes turn 0->1(right)->2(partner)->3(left)->0",
		order == [0, 1, 2, 3, 0], str(order))
	_check("teams alternate round the board (0,2 vs 1,3)",
		CarromRules.team_of(st, 0) == CarromRules.team_of(st, 2)
		and CarromRules.team_of(st, 1) == CarromRules.team_of(st, 3)
		and CarromRules.team_of(st, 0) != CarromRules.team_of(st, 1))

	# --- AI frame: every 4p seat baseline rotates onto the top. ---
	var top_y := CarromPhysics.baseline_y(1)
	var ai_ok := true
	for seat in range(4):
		var framed := MatchScreen.ai_frame_point(seat,
			CarromPhysics.baseline_pos(seat, 4), 4)
		if absf(framed.y - top_y) > 0.01:
			ai_ok = false
		var probe := c + Vector2(120, -80)
		if MatchScreen.ai_unframe_point(seat,
				MatchScreen.ai_frame_point(seat, probe, 4), 4).distance_to(probe) > 0.01:
			ai_ok = false
	_check("AI frame: all 4 seats rotate to top and back", ai_ok)
	_check("AI frame: 2p bot seat stays top (identity)",
		MatchScreen.ai_frame_point(1, Vector2(c.x, top_y), 2) == Vector2(c.x, top_y))

	# --- Match HUD: all 4 players, me+partner left, opps right. ---
	var m := MatchScreen.new()
	m.setup_4p(_roster(), 0, 0, null, true, "classic", true)
	add_child(m)
	await _frames(15)
	_check("4 cells built", m._cells4.size() == 4, str(m._cells4.size()))
	if m._cells4.size() == 4:
		var cells: Array = m._cells4
		var names: Array = []
		for cell in cells:
			names.append((cell["name"] as Label).text)
		_check("cells name me/partner/opponents with tags",
			names[0].contains("BUDDHIKA") and names[0].contains("YOU")
			and names[1].contains("PartnerPal") and names[1].contains("PARTNER")
			and names[2].contains("Ruwan") and names[2].contains("OPP")
			and names[3].contains("Lefty") and names[3].contains("OPP"),
			str(names))
		_check("me+partner LEFT column, opponents RIGHT column",
			_cx(cells[0]["root"]) < 360.0 and _cx(cells[1]["root"]) < 360.0
			and _cx(cells[2]["root"]) > 360.0 and _cx(cells[3]["root"]) > 360.0,
			"%f %f %f %f" % [_cx(cells[0]["root"]), _cx(cells[1]["root"]),
				_cx(cells[2]["root"]), _cx(cells[3]["root"])])
		_check("top/bottom profile rows",
			_cy(cells[0]["root"]) < _cy(cells[1]["root"])
			and _cy(cells[2]["root"]) < _cy(cells[3]["root"])
			and absf(_cy(cells[0]["root"]) - _cy(cells[2]["root"])) < 2.0)
		var profiles_ok := true
		for cell in cells:
			var root: Control = cell["root"]
			if not root.visible or root.size.x < 200.0 or root.size.y < 40.0:
				profiles_ok = false
			if (cell["avatar_label"] as Label).text == "" \
					and not (cell["avatar_pic"] as TextureRect).visible:
				profiles_ok = false
		_check("all 4 profiles visible with pic/initial", profiles_ok)
		# Two piece types: my team one, opponents the other.
		var chips: Array = []
		for cell in cells:
			chips.append((cell["chip"] as MatchScreen.PieceChip).own_colour)
		_check("two piece types per team shown in cells",
			chips[0] == chips[1] and chips[2] == chips[3]
			and chips[0] != chips[2], str(chips))
		var scores_ok := true
		for cell in cells:
			if not (cell["score"] as Label).text.begins_with("Points:"):
				scores_ok = false
			if not (cell["level"] as Label).text.begins_with("Lv "):
				scores_ok = false
		_check("every cell shows level + points", scores_ok)
		# Cells fully inside the panel, nothing cut at the edges.
		var panel_rect: Rect2 = m._opp_panel.get_global_rect()
		var inside := true
		for cell in cells:
			if not panel_rect.grow(1.0).encloses((cell["root"] as Control).get_global_rect()):
				inside = false
		_check("all cells inside panel (nothing clipped)", inside,
			str(panel_rect))
		# Turn glow follows the turn seat round the grid.
		m.rules_state["turn"] = 1
		m._update_hud()
		await _frames(3)
		var glow: StyleBoxFlat = cells[2]["style"]
		var dim: StyleBoxFlat = cells[0]["style"]
		_check("turn glow on right opponent's cell",
			glow.border_color == UiKit.GOLD and dim.border_color != UiKit.GOLD)
		m.rules_state["turn"] = 0
		m._update_hud()
	# Striker waits on each turn seat's own side, round the board.
	var sides_ok := true
	var expect := [Vector2(0, 1), Vector2(1, 0), Vector2(0, -1), Vector2(-1, 0)]
	for seat in range(4):
		m.rules_state["turn"] = seat
		m._place_striker_for_turn()
		var d: Vector2 = (m._striker["pos"] as Vector2) - c
		if signf(d.x) != expect[seat].x and expect[seat].x != 0.0:
			sides_ok = false
		if signf(d.y) != expect[seat].y and expect[seat].y != 0.0:
			sides_ok = false
	_check("striker on bottom/right/top/left baselines in turn order", sides_ok)
	m.rules_state["turn"] = 0
	m._place_striker_for_turn()
	m._update_hud()
	await _shot("match-4p-grid.png")
	m.queue_free()
	await _frames(5)

	# --- Local seat 2 (online): still me+partner LEFT. ---
	var m2 := MatchScreen.new()
	m2.setup_4p(_roster(), 2, 1, null)
	add_child(m2)
	await _frames(15)
	if m2._cells4.size() == 4:
		var n0: String = (m2._cells4[0]["name"] as Label).text
		var n1: String = (m2._cells4[1]["name"] as Label).text
		_check("local seat 2: me+partner still LEFT column",
			n0.contains("BUDDHIKA") and n1.contains("BUDDHIKA") == false
			and _cx(m2._cells4[0]["root"]) < 360.0
			and _cx(m2._cells4[1]["root"]) < 360.0
			and _cx(m2._cells4[2]["root"]) > 360.0, n0 + " / " + n1)
	await _shot("match-4p-grid-seat2.png")
	m2.queue_free()
	await _frames(5)

	# --- 2p->4p conversion path (setup after add_child). ---
	var m3 := MatchScreen.new()
	add_child(m3)
	await _frames(10)
	m3.setup_4p(_roster(), 0, 0, null, true, "classic", true)
	await _frames(15)
	_check("converted HUD has the 4p grid", m3._cells4.size() == 4
		and _cx(m3._cells4[0]["root"]) < 360.0
		and _cx(m3._cells4[2]["root"]) > 360.0)
	await _shot("match-4p-grid-converted.png")
	m3.queue_free()
	await _frames(5)

	for k in snap:
		Save.set(k, snap[k])
	if not save_bytes.is_empty():
		var f := FileAccess.open(Save.SAVE_PATH, FileAccess.WRITE)
		f.store_buffer(save_bytes)
		f.close()
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
