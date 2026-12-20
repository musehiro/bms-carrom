extends Node
## Dec 16 night championship-rules deep audit (user 22:25-22:47):
## ICF in-board rules inside ONE board (no 25pt/8-board match),
## championship icon VISIBLE but locked COMING SOON on home,
## WATCH AD amount ON the button (Win + Lose), bought-set HUD
## labels name the actual colours. NO APK.
## xvfb-run godot --resolution 720x1640 --path . \
##   res://tests/dec17_championship_verify.tscn -- <outdir>
var OUT := "/tmp/championship"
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
	await _frames(30)
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + "/" + nm)
	print("SHOT: ", nm, " ", img.get_size())
	return img
func _find_label(root: Node, nm: String) -> Label:
	for n in root.get_children():
		if n is Label and n.name == nm:
			return n
		var r := _find_label(n, nm)
		if r != null:
			return r
	return null

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		OUT = args[0]
	DirAccess.make_dir_recursive_absolute(OUT)
	_run()

func _run() -> void:
	# --- Law 108: own last + striker, queen on board = lose by 3
	var s := CarromRules.fresh_state(0)
	s["pocketed"] = [8, 4]
	CarromRules.resolve_shot(s, ["white"], true)
	_check("108 own last+striker queen up: lose by 3",
		bool(s["over"]) and int(s["winner"]) == 1
		and CarromRules.board_score(s, 1) == 3, str(s))
	# --- Law 109: queen + own last + opp last + striker = lose by 3
	s = CarromRules.fresh_state(0)
	s["pocketed"] = [8, 8]
	CarromRules.resolve_shot(s, ["queen", "white", "black"], true)
	_check("109 queen+both last+striker: lose by 3",
		bool(s["over"]) and int(s["winner"]) == 1
		and CarromRules.board_score(s, 1) == 3, str(s))
	# --- Law 110: both last + striker, shooter covered queen = lose by 1
	s = CarromRules.fresh_state(0)
	s["pocketed"] = [8, 8]
	s["queen"] = "covered"
	s["queen_owner"] = 0
	CarromRules.resolve_shot(s, ["white", "black"], true)
	_check("110 both last+striker queen mine: lose by 1",
		bool(s["over"]) and int(s["winner"]) == 1
		and CarromRules.board_score(s, 1) == 1, str(s))
	# --- Law 112: both last + striker, opponent covered = lose by 3
	s = CarromRules.fresh_state(0)
	s["pocketed"] = [8, 8]
	s["queen"] = "covered"
	s["queen_owner"] = 1
	CarromRules.resolve_shot(s, ["white", "black"], true)
	_check("112 both last+striker queen theirs: lose by 3",
		bool(s["over"]) and int(s["winner"]) == 1
		and CarromRules.board_score(s, 1) == 3, str(s))
	# --- Dec 18 disc rule: own last + striker, queen covered by me
	#     = one piece back, turn PASSES, board NOT over
	s = CarromRules.fresh_state(0)
	s["pocketed"] = [8, 4]
	s["queen"] = "covered"
	s["queen_owner"] = 0
	CarromRules.resolve_shot(s, ["white"], true)
	_check("Dec18 own last+disc queen covered: piece back, turn passes",
		not bool(s["over"]) and int(s["turn"]) == 1
		and int(s["pocketed"][0]) == 8, str(s))
	# --- Dec 18: disc + own + opp: one own back, opp stays, turn passes
	s = CarromRules.fresh_state(0)
	s["pocketed"] = [3, 2]
	CarromRules.resolve_shot(s, ["white", "black"], true)
	_check("Dec18 disc+own+opp: piece returned, opp counts, turn passes",
		int(s["turn"]) == 1 and int(s["pocketed"][1]) == 3
		and int(s["pocketed"][0]) == 3, str(s))
	# --- Law 95d: queen + striker with all nine on board = lose turn
	s = CarromRules.fresh_state(0)
	CarromRules.resolve_shot(s, ["queen"], true)
	_check("95d queen+striker all nine up: queen back, turn lost",
		String(s["queen"]) == "returned" and int(s["turn"]) == 1, str(s))
	# --- Own+opp last, queen covered by opponent: opp wins by 3
	s = CarromRules.fresh_state(0)
	s["pocketed"] = [8, 8]
	s["queen"] = "covered"
	s["queen_owner"] = 1
	CarromRules.resolve_shot(s, ["white", "black"], false)
	_check("both last queen theirs: opponent wins by 3",
		bool(s["over"]) and int(s["winner"]) == 1
		and CarromRules.board_score(s, 1) == 3, str(s))
	# --- Physics: exact stack separates; wall clamp keeps inside
	var pieces: Array = [
		CarromPhysics.make_piece("white", Vector2(360, 590)),
		CarromPhysics.make_piece("black", Vector2(360, 590)),
		CarromPhysics.make_piece("white", Vector2(360 + 306 - 5, 590))]
	pieces[0]["vel"] = Vector2(10, 0)
	pieces[2]["vel"] = Vector2(500, 0)
	for i in range(30):
		CarromPhysics.step(pieces, CarromPhysics.FIXED_DT)
	var d: float = (pieces[0]["pos"] as Vector2).distance_to(pieces[1]["pos"])
	_check("stacked coins separate (no frozen merge)", d > 20.0, "d=%.1f" % d)
	var right_edge: float = CarromPhysics.BOARD_CENTER.x + CarromPhysics.SURFACE_HALF
	_check("coin never leaves surface (overboard clamp)",
		(pieces[2]["pos"] as Vector2).x <= right_edge - CarromPhysics.COIN_R + 0.01,
		str(pieces[2]["pos"]))
	# --- Colour words: every bought set names actual colours
	var bad := ""
	for n in range(1, 21):
		var id := "puckset%02d" % n
		if EquipmentData.colour_word(id, true) == "" or EquipmentData.colour_word(id, false) == "":
			bad = id
	_check("all 20 sets have light+dark colour words", bad == "", bad)
	_check("gold set reads GOLD not WHITE",
		EquipmentData.colour_word("puckset06", true) == "GOLD")
	_check("emerald set reads GREEN / DARK GREEN",
		EquipmentData.colour_word("puckset02", true) == "GREEN"
		and EquipmentData.colour_word("puckset02", false) == "DARK GREEN")
	_check("classic set still WHITE / BLACK",
		EquipmentData.colour_word("puckset01", true) == "WHITE"
		and EquipmentData.colour_word("puckset01", false) == "BLACK")
	_check("announce names actual colours",
		CarromRules.announce_line(0, 0, "X", 2, "GOLD", "DARK GOLD") == "You break — YOU ARE GOLD")
	# --- HowTo wording
	_check("howto: board score + break attempts + last-coin striker",
		HowToScreen.RULES_TEXT.contains("Official board score")
		and HowToScreen.RULES_TEXT.contains("3 attempts")
		and HowToScreen.RULES_TEXT.contains("striker goes in with your last coin"))

	# --- Home: championship icon visible, locked, COMING SOON
	var snap := {}
	for k in ["player_name", "xp", "coins", "tutorial_seen", "world_rank",
			"equipped_striker", "equipped_trail", "equipped_board", "equipped_puck"]:
		snap[k] = Save.get(k)
	Save.player_name = "Buddhika"
	Save.coins = 125000
	Save.tutorial_seen = true
	Save.equipped_board = "board01"
	Save.equipped_puck = "puckset01"
	Save.xp = 2 * 500
	var home := HomeDec11.new()
	var mode_signals: Array = []
	for sig in ["carrom_chosen", "bot_chosen", "doubles_chosen", "freestyle_chosen",
			"arena_chosen", "nearby_chosen", "search_friend_chosen", "same_level_chosen"]:
		home.connect(sig, func() -> void: mode_signals.append(sig))
	add_child(home)
	await _frames(10)
	var champ_btn := home.find_child("ChampionshipButton", true, false) as Button
	var champ_icon := home.find_child("ChampionshipIcon", true, false) as TextureRect
	var soon := _find_label(home, "ChampionshipComingSoon")
	_check("home: championship button + icon + COMING SOON visible",
		champ_btn != null and champ_icon != null and champ_icon.visible
		and champ_icon.texture != null and soon != null
		and soon.text == "COMING SOON")
	var vp: Vector2 = get_viewport().get_visible_rect().size
	_check("home: championship plate inside screen, nothing cut",
		champ_btn != null and champ_btn.position.x >= 0
		and champ_btn.position.x + champ_btn.size.x <= vp.x + 1
		and champ_btn.position.y + champ_btn.size.y <= vp.y,
		"%s %s vp %s" % [champ_btn.position, champ_btn.size, vp] if champ_btn else "no btn")
	await _shot("home-championship-locked.png")
	if champ_btn != null:
		champ_btn.pressed.emit()
		await _frames(10)
		_check("championship tap starts NO mode", mode_signals.is_empty(), str(mode_signals))
		_check("championship tap shows COMING SOON note",
			home.find_child("ChampionshipNote", true, false) != null)
		await _shot("home-championship-tap.png")
	home.queue_free()
	await _frames(5)

	# --- Borrowed gold set match: HUD words match pieces
	var m := MatchScreen.new()
	m.setup("online", 0, 0, "ProPlayer", 21, null, 1, 0, 0, false, true, "classic",
		{"board": "board14", "puck": "puckset06"})
	add_child(m)
	await _frames(10)
	_check("borrowed gold set in match", m.display_puck == "puckset06")
	_check("HUD colour words = GOLD / DARK GOLD (never WHITE)",
		m._opp_colour_word.text in ["GOLD", "DARK GOLD"]
		and m._my_colour_word.text in ["GOLD", "DARK GOLD"]
		and m._opp_colour_word.text != m._my_colour_word.text,
		"%s / %s" % [m._opp_colour_word.text, m._my_colour_word.text])
	_check("turn label names actual colour",
		not m._turn_label.text.contains("WHITE"), m._turn_label.text)
	# Break attempts Law 45a/b: miss = same player retries
	m.is_break = true
	m.break_misses = 0
	m.rules_state["turn"] = 0
	for attempt in range(3):
		m._shot_pocketed = []
		m._shot_striker_pocketed = false
		m._shot_start_pos = {}
		for i in range(m.pieces.size()):
			m._shot_start_pos[i] = m.pieces[i]["pos"]
		m._resolve_shot()
		await _frames(3)
		if attempt < 2:
			_check("break miss %d: same player retries" % (attempt + 1),
				int(m.rules_state["turn"]) == 0 and m.is_break,
				"turn=%d misses=%d" % [int(m.rules_state["turn"]), m.break_misses])
	_check("break miss 3: break passes, still break phase",
		int(m.rules_state["turn"]) == 1 and m.is_break and m.break_misses == 0,
		"turn=%d" % int(m.rules_state["turn"]))
	await _shot("borrowed-gold-set-hud.png")
	m.queue_free()
	await _frames(5)

	# --- WATCH AD amount ON button: Win +60,000 / Lose +3,000
	Save.coins = 500000
	var f := WinLoseFlow.new()
	f.won = true
	f.win_coins = 60000
	f.coins_claimable = 60000
	f.bonus_base = 60000
	f.entry_fee = 30000
	f.player_name = "Buddhika"
	f.opponent_name = "BOT (HARD)"
	f.result_info = "XP +175  •  Official board score 5"
	add_child(f)
	await _frames(3)
	f.show_banner()
	await _frames(90)
	var win_img := await _shot("win-watchad-amount.png")
	var amt := _find_label(f, "WatchAdAmount")
	_check("win: amount ON button = +60,000",
		amt != null and amt.text.contains("+60,000"),
		amt.text if amt else "no label")
	_check("win: amount label is button child (rides press)",
		amt != null and amt.get_parent() == f._ad_button)
	if f._ad_button != null:
		var r := Rect2i(f._ad_button.position - Vector2(10, 10),
			f._ad_button.size + Vector2(20, 20))
		win_img.get_region(r).save_png(OUT + "/win-watchad-closeup.png")
	var before := Save.coins
	f.on_optional_ad_earned()
	_check("win: credited exactly the button amount",
		Save.coins == before + 60000, str(Save.coins - before))
	f.queue_free()
	await _frames(5)
	var g := WinLoseFlow.new()
	g.won = false
	g.win_coins = 0
	g.coins_claimable = 0
	g.bonus_base = 0
	g.entry_fee = 30000
	g.player_name = "Buddhika"
	g.opponent_name = "BOT (HARD)"
	g.result_info = "XP +40  •  Official board score 3"
	add_child(g)
	await _frames(3)
	g.show_banner()
	await _frames(90)
	var lose_img := await _shot("lose-watchad-amount.png")
	var amt2 := _find_label(g, "WatchAdAmount")
	_check("lose: amount ON button = +3,000",
		amt2 != null and amt2.text.contains("+3,000"),
		amt2.text if amt2 else "no label")
	if g._ad_button != null:
		var r2 := Rect2i(g._ad_button.position - Vector2(10, 10),
			g._ad_button.size + Vector2(20, 20))
		lose_img.get_region(r2).save_png(OUT + "/lose-watchad-closeup.png")
	before = Save.coins
	g.on_optional_ad_earned()
	_check("lose: credited exactly the button amount",
		Save.coins == before + 3000, str(Save.coins - before))
	g.queue_free()
	await _frames(5)
	for k in snap:
		Save.set(k, snap[k])
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
