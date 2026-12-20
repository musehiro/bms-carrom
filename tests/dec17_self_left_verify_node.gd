extends Node
## Dec 17 (user 06:36, screenshot 6415): on each player's OWN phone
## that player is on the LEFT (pic/name/level/piece/points/dots),
## opponent RIGHT — Bot/World Tour/online/matchmaking, whatever
## the breaker/colour/seat; same rule on the VS page; names whole,
## never cut ("NEWPLAYER" showed as "NEWPLAYEI"). NO APK.
## xvfb-run godot --resolution 720x1640 --path . res://tests/dec17_self_left_verify.tscn -- <outdir>
var OUT := "/tmp/selfleft"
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

func _fits(lbl: Label) -> bool:
	var font := lbl.get_theme_font("font")
	var sz := lbl.get_theme_font_size("font_size")
	return font.get_string_size(lbl.text, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x <= lbl.size.x + 0.5

func _hud_checks(m: MatchScreen, tag: String) -> void:
	var my_name: Label = m._my_top_name_label
	var opp_name: Label = m._opp_name_label
	_check(tag + ": my name LEFT, opponent name RIGHT",
		_cx(my_name) < 360.0 and _cx(opp_name) > 360.0,
		"my=%f opp=%f" % [_cx(my_name), _cx(opp_name)])
	_check(tag + ": names are me/opponent", my_name.text == "BUDDHIKA" and opp_name.text == "NEWPLAYER",
		my_name.text + "/" + opp_name.text)
	_check(tag + ": both names whole (not cut)", _fits(my_name) and _fits(opp_name),
		"my w=%f opp w=%f" % [my_name.size.x, opp_name.size.x])
	_check(tag + ": my level+piece LEFT, opponent's RIGHT",
		_cx(m._my_top_level_label) < 360.0 and _cx(m._my_colour_chip) < 360.0
		and _cx(m._opp_colour_chip) > 360.0,
		"mylv=%f mychip=%f oppchip=%f" % [_cx(m._my_top_level_label), _cx(m._my_colour_chip), _cx(m._opp_colour_chip)])
	_check(tag + ": my points/count/dots LEFT, opponent's RIGHT",
		_cx(m._my_colour_word) < 360.0 and _cx(m._my_score_label) < 360.0 and _cx(m._my_top_dots) < 360.0
		and _cx(m._opp_dots) > 360.0 and _cx(m._opp_score_label) > 360.0 and _cx(m._opp_colour_word) > 360.0)
	_check(tag + ": dots mirror (mine L-to-R, opponent's R-to-L)",
		not m._my_top_dots.mirror and m._opp_dots.mirror)
	_check(tag + ": points labels whole", _fits(m._my_score_label) and _fits(m._opp_score_label),
		m._my_score_label.text + " | " + m._opp_score_label.text)
	# Profile taps sit on the correct pics: mine left, opponent right.
	var tap_me: Button = null
	var tap_opp: Button = null
	var stack: Array = [m]
	while not stack.is_empty():
		var nd: Node = stack.pop_back()
		if nd.name == "ProfileTapMe":
			tap_me = nd
		elif nd.name == "ProfileTapOpp":
			tap_opp = nd
		for c in nd.get_children():
			stack.append(c)
	_check(tag + ": profile tap mine LEFT / opponent RIGHT",
		tap_me != null and tap_opp != null and _cx(tap_me) < 360.0 and _cx(tap_opp) > 360.0)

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
	Save.xp = 29 * 500 # Lv 30, like his screenshot
	Save.coins = 125000
	Save.tutorial_seen = true
	Save.world_rank = 0
	Save.equipped_board = "board01"
	Save.equipped_puck = "puckset02" # Emerald Ring: GREEN / DARK GREEN
	Save.pending_stake = 0
	Save.pending_pot = 0

	# 1. His screenshot case: I break (GREEN), NEWPLAYER Lv 5.
	var m := MatchScreen.new()
	m.setup("solo", 0, 0, "NEWPLAYER", 5, null, 0, 0, 0, false)
	add_child(m)
	await _frames(12)
	_hud_checks(m, "bot I-break")
	_check("bot I-break: my colour word left is mine (GREEN), opp DARK GREEN right",
		m._my_colour_word.text == "GREEN" and m._opp_colour_word.text == "DARK GREEN",
		m._my_colour_word.text + "/" + m._opp_colour_word.text)
	await _shot("match-self-left-i-break.png")
	m.queue_free()
	await _frames(5)

	# 2. Opponent breaks (my colour flips) — still me LEFT, online.
	var m2 := MatchScreen.new()
	m2.setup("online", 0, 0, "NEWPLAYER", 5, null, 1, 0, 0, false, true)
	add_child(m2)
	await _frames(12)
	m2.rules_state["pocketed"] = [3, 5]
	m2._update_hud()
	await _frames(3)
	_hud_checks(m2, "online opp-breaks")
	_check("online opp-breaks: colours flipped, sides not",
		m2._my_colour_word.text == "DARK GREEN" and m2._opp_colour_word.text == "GREEN",
		m2._my_colour_word.text + "/" + m2._opp_colour_word.text)
	_check("online: my count LEFT (3/9), opponent RIGHT (5/9)",
		m2._my_score_label.text.begins_with("3/9") and m2._opp_score_label.text.begins_with("5/9"),
		m2._my_score_label.text + " | " + m2._opp_score_label.text)
	_check("online: dots counts mine/opponent", m2._my_top_dots.filled + m2._opp_dots.filled == 8
		and m2._my_top_dots.filled != m2._opp_dots.filled,
		"%d/%d" % [m2._my_top_dots.filled, m2._opp_dots.filled])
	# Turn glow/dim follows the correct person on each side.
	m2.rules_state["turn"] = 1
	m2._update_hud()
	var opp_bright: Color = m2._opp_name_label.get_theme_color("font_color")
	var my_dim: Color = m2._my_top_name_label.get_theme_color("font_color")
	m2.rules_state["turn"] = 0
	m2._update_hud()
	var my_bright: Color = m2._my_top_name_label.get_theme_color("font_color")
	var opp_dim: Color = m2._opp_name_label.get_theme_color("font_color")
	_check("turn dimming on correct names both ways",
		opp_bright == UiKit.TEXT and my_bright == UiKit.TEXT
		and my_dim.r < 0.6 and opp_dim.r < 0.6)
	await _shot("match-self-left-opp-breaks.png")
	m2.queue_free()
	await _frames(5)

	# 3. World Tour.
	var m3 := MatchScreen.new()
	m3.setup("tour", 3, 0, "NEWPLAYER", 5, null, 1, 0, 0, false)
	add_child(m3)
	await _frames(12)
	_hud_checks(m3, "world-tour")
	m3.queue_free()
	await _frames(5)

	# 4. VS page: my seat is 1 (opponent breaks) — still me LEFT.
	var vs := VsPairingScreen.new()
	vs.set_anchors_preset(Control.PRESET_FULL_RECT)
	vs.setup_search("BUDDHIKA", 30, 2, 0) # production order: setup, then add
	add_child(vs)
	vs.show_found({"mode": "2p", "your_seat": 1, "you_break": false, "players": [
		{"id": "opp", "name": "NEWPLAYER", "level": 5, "stake": 0, "seat": 0},
		{"id": "me", "name": "BUDDHIKA", "level": 30, "stake": 0, "seat": 1}]})
	await _frames(12)
	_check("VS seat1: me LEFT, opponent RIGHT",
		String(vs._left_cards[0]["name_label"].text) == "BUDDHIKA"
		and String(vs._right_cards[0]["name_label"].text) == "NEWPLAYER",
		vs._left_cards[0]["name_label"].text + "/" + vs._right_cards[0]["name_label"].text)
	await _shot("vs-self-left-seat1.png")
	vs.queue_free()
	await _frames(5)

	# 5. VS page: my seat 0 — me LEFT as before.
	var vs2 := VsPairingScreen.new()
	vs2.set_anchors_preset(Control.PRESET_FULL_RECT)
	vs2.setup_search("BUDDHIKA", 30, 2, 0)
	add_child(vs2)
	vs2.show_found({"mode": "2p", "your_seat": 0, "you_break": true, "players": [
		{"id": "me", "name": "BUDDHIKA", "level": 30, "stake": 0, "seat": 0},
		{"id": "opp", "name": "NEWPLAYER", "level": 5, "stake": 0, "seat": 1}]})
	await _frames(12)
	_check("VS seat0: me LEFT, opponent RIGHT",
		String(vs2._left_cards[0]["name_label"].text) == "BUDDHIKA"
		and String(vs2._right_cards[0]["name_label"].text) == "NEWPLAYER")
	vs2.queue_free()
	await _frames(5)

	# 6. 4P (Dec 19 grid): me+partner LEFT, opponents RIGHT, all shown.
	var m4 := MatchScreen.new()
	m4.setup_4p([
		{"name": "Alice", "level": 5, "stake": 0, "seat": 0},
		{"name": "BUDDHIKA", "level": 30, "stake": 0, "seat": 1},
		{"name": "Carol", "level": 5, "stake": 0, "seat": 2},
		{"name": "Dave", "level": 7, "stake": 0, "seat": 3}], 1, 0, null)
	add_child(m4)
	await _frames(12)
	_check("4P: grid has all 4 players", m4._cells4.size() == 4, str(m4._cells4.size()))
	if m4._cells4.size() == 4:
		var own_nm: Label = m4._cells4[0]["name"]
		_check("4P: own cell names me (YOU) on the LEFT",
			own_nm.text == "BUDDHIKA (YOU)" and _cx(m4._cells4[0]["root"]) < 360.0,
			own_nm.text)
		_check("4P: partner LEFT, opponents RIGHT",
			_cx(m4._cells4[1]["root"]) < 360.0
			and _cx(m4._cells4[2]["root"]) > 360.0
			and _cx(m4._cells4[3]["root"]) > 360.0)
	await _shot("match-4p-own-row.png")
	m4.queue_free()
	await _frames(5)

	for k in snap:
		Save.set(k, snap[k])
	if not save_bytes.is_empty():
		var f := FileAccess.open(Save.SAVE_PATH, FileAccess.WRITE)
		f.store_buffer(save_bytes)
		f.close()
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
