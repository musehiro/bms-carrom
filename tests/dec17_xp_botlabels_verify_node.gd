extends Node
## Dec 17 + Dec 18 (user): ONLY direct Bot / Freestyle earn
## 0 XP; World Tour searches like matchmaking and earns. The fallback
## bot earns NORMAL online XP/level/coins/points exactly like a
## real player (name only + Mode: Online, nothing revealing);
## direct Bot label is BOT only.
## xvfb-run godot --resolution 720x1640 --path . \
##   res://tests/dec17_xp_botlabels_verify.tscn -- <outdir>
const SAVE_PATH := "user://bms_carrom_save.cfg"
var OUT := "/tmp/xpbot"
var _pass := 0
var _fail := 0
var _saved_cfg := ""
var _had_save := false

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
	await _frames(40)
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + "/" + nm)
	print("SHOT: ", nm, " ", img.get_size())

func _all_text(root: Node) -> String:
	var out := ""
	if root is Label:
		out += (root as Label).text + "\n"
	elif root is Button:
		out += (root as Button).text + "\n"
	for c in root.get_children():
		out += _all_text(c)
	return out

func _no_reveal(root: Node) -> bool:
	var t := _all_text(root).to_lower()
	return not t.contains("bot") and not t.contains("world tour") \
		and not t.contains("computer") and not t.contains("practice")

## Play one forced result. Returns [match, xp_delta, mp_delta].
func _play(p_mode: String, opp: String, identity: Dictionary,
		winner: int, stake: int, practice: bool,
		my_coins: int, queen: bool, xp_start: int = 1000) -> Array:
	Save.player_name = "Buddhika"
	Save.xp = xp_start
	Save.coins = 500000
	Save.match_points = 0
	Save.pending_pot = 0
	Save.pending_stake = 0
	Save.tutorial_seen = true
	var m := MatchScreen.new()
	m.setup(p_mode, 3, 0, opp, 25, null, 0, stake, stake, practice,
		p_mode == "online", "classic", identity)
	add_child(m)
	await _frames(15)
	m.rules_state["winner"] = winner
	m.rules_state["pocketed"] = [9, 3] if winner == 0 else [3, 9]
	m._my_coins_pocketed = my_coins
	m.local_covered_queen = queen
	m._any_real_shot = true
	var xp0 := Save.xp
	var mp0 := Save.match_points
	m._show_result()
	# Dec 17 evening: a loss holds the board 1 s before the Lose
	# page (and its XP) — wait past it instead of racing frames.
	await get_tree().create_timer(1.6).timeout
	await _frames(10)
	return [m, Save.xp - xp0, Save.match_points - mp0]

## Render the real Win/Lose window the way Main builds it.
func _flow(m: MatchScreen, won: bool, pot: int, entry: int) -> WinLoseFlow:
	var f := WinLoseFlow.new()
	f.won = won
	f.win_coins = pot
	f.coins_claimable = pot if won else 0
	f.bonus_base = pot
	f.win_gems = WinLoseFlow.gems_for_pot(pot) if won else 0
	f.chest_awarded = won
	f.entry_fee = entry
	f.player_name = Save.player_name
	f.opponent_name = m.opponent_name
	f.result_info = m.last_result_info
	add_child(f)
	f.show_banner()
	return f

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		OUT = args[0]
	DirAccess.make_dir_recursive_absolute(OUT)
	_had_save = FileAccess.file_exists(SAVE_PATH)
	if _had_save:
		_saved_cfg = FileAccess.get_file_as_string(SAVE_PATH)
	var BotId = preload("res://scripts/bot_identity.gd")
	var identity: Dictionary = BotId.make_with_index(3, 25, 1000)
	var bot_name := String(identity["name"])
	_check("identity name has no BOT label",
		not bot_name.to_lower().contains("bot"), bot_name)

	# --- real online: XP paid (base+win+queen+points = 340) ---
	var r := await _play("online", "RealPlayer", {}, 0, 5000, false, 9, true)
	var m: MatchScreen = r[0]
	_check("online win XP = 100+50+25+165 points = 340",
		int(r[1]) == 340 and m.last_result_xp == 340, str(r[1]))
	_check("online win points = 165", int(r[2]) == 165, str(r[2]))
	_check("online win line Mode: Online + XP +340",
		m.last_result_info.contains("Mode: Online")
		and m.last_result_info.contains("XP +340"), m.last_result_info)
	var f := _flow(m, true, 10000, 5000)
	await _frames(10)
	_check("online Win window vs name + mode + XP",
		_all_text(f).contains("Buddhika  vs  RealPlayer")
		and _all_text(f).contains("Mode: Online")
		and _all_text(f).contains("XP +340"), _all_text(f))
	var online_pot := m.last_result_pot
	await _shot("win-online-xp.png")
	f.queue_free()
	m.queue_free()
	await _frames(5)

	# --- real online loss: XP still paid (100+30 points = 130) ---
	r = await _play("online", "RealPlayer", {}, 1, 5000, false, 3, false)
	m = r[0]
	_check("online loss XP = 100+30 points = 130",
		int(r[1]) == 130 and m.last_result_xp == 130, str(r[1]))
	_check("online loss line Mode: Online + XP +130",
		m.last_result_info.contains("Mode: Online")
		and m.last_result_info.contains("XP +130"), m.last_result_info)
	m.queue_free()
	await _frames(5)

	# --- matchmaking bot win: NORMAL online XP (user 08:47),
	# level progress + pot exactly as vs a real player, name only.
	# xp_start 1300 (Lv 3) + 340 = 1640 -> LEVEL UP Lv 4. ---
	r = await _play("tour", bot_name, identity, 0, 5000, false, 9, true, 1300)
	m = r[0]
	_check("matchmaking bot earns XP, shows as online",
		m.opponent_is_matchmaking_bot and m._shows_as_online()
		and m._earns_xp())
	_check("matchmaking bot win XP = 340 like real online",
		int(r[1]) == 340 and m.last_result_xp == 340, str(r[1]))
	_check("matchmaking bot win level progress: Lv 3 -> Lv 4",
		Save.xp == 1640 and Save.level() == 4
		and m.last_result_info.contains("LEVEL UP! Lv 4"),
		"%d xp Lv %d %s" % [Save.xp, Save.level(), m.last_result_info])
	_check("matchmaking bot win pot = real online pot",
		m.last_result_pot == online_pot and online_pot > 0,
		"%d vs %d" % [m.last_result_pot, online_pot])
	_check("matchmaking bot win points kept = 165", int(r[2]) == 165, str(r[2]))
	_check("matchmaking bot win line Mode: Online + XP +340, no reason",
		m.last_result_info.contains("Mode: Online")
		and m.last_result_info.contains("XP +340")
		and not m.last_result_info.contains("online matches only"),
		m.last_result_info)
	f = _flow(m, true, 10000, 5000)
	await _frames(10)
	_check("matchmaking bot Win window name only + Mode: Online + XP",
		_all_text(f).contains("Buddhika  vs  " + bot_name)
		and _all_text(f).contains("Mode: Online")
		and _all_text(f).contains("XP +340") and _no_reveal(f), _all_text(f))
	await _shot("win-matchmaking-name-only.png")
	f.queue_free()
	m.queue_free()
	await _frames(5)

	# --- matchmaking bot loss: NORMAL online XP, name only ---
	r = await _play("tour", bot_name, identity, 1, 5000, false, 3, false)
	m = r[0]
	_check("matchmaking bot loss XP = 130 like real online, points = 30",
		int(r[1]) == 130 and m.last_result_xp == 130
		and int(r[2]) == 30, "%d/%d" % [int(r[1]), int(r[2])])
	f = _flow(m, false, 0, 5000)
	await _frames(10)
	_check("matchmaking bot Lose window name only + Mode: Online + XP",
		_all_text(f).contains("Buddhika  vs  " + bot_name)
		and _all_text(f).contains("Mode: Online")
		and _all_text(f).contains("XP +130") and _no_reveal(f), _all_text(f))
	await _shot("lose-matchmaking-name-only.png")
	f.queue_free()
	m.queue_free()
	await _frames(5)

	# --- matchmaking bot HUD: name only ---
	Save.player_name = "Buddhika"
	Save.xp = 1000
	Save.coins = 500000
	Save.tutorial_seen = true
	m = MatchScreen.new()
	m.setup("tour", int(identity["difficulty"]), 0, bot_name,
		int(identity["level"]), null, 0, 5000, 5000, false, false,
		"classic", identity)
	m.pot_from_pairing = 10000
	add_child(m)
	await _frames(20)
	_check("matchmaking bot HUD name only, no reveal",
		m.opponent_name == bot_name and _no_reveal(m), _all_text(m))
	await _shot("hud-matchmaking-name-only.png")
	m.queue_free()
	await _frames(5)

	# --- direct Bot win: 0 XP, label BOT only ---
	r = await _play("solo", "BOT", {}, 0, 0, false, 9, true)
	m = r[0]
	_check("direct Bot win XP = 0, points = 0",
		int(r[1]) == 0 and int(r[2]) == 0, "%d/%d" % [int(r[1]), int(r[2])])
	_check("direct Bot label BOT only + honest XP line",
		m.opponent_name == "BOT"
		and m.last_result_info.contains("Mode: Practice")
		and m.last_result_info.contains("XP +0 — online matches only"),
		m.last_result_info)
	f = _flow(m, true, 0, 0)
	await _frames(10)
	_check("direct Bot Win window vs BOT + XP +0 reason",
		_all_text(f).contains("Buddhika  vs  BOT")
		and _all_text(f).contains("XP +0 — online matches only"),
		_all_text(f))
	await _shot("win-direct-bot.png")
	f.queue_free()
	m.queue_free()
	await _frames(5)

	# --- direct Bot HUD + loss: BOT only, 0 XP ---
	Save.player_name = "Buddhika"
	Save.xp = 1000
	Save.coins = 500000
	m = MatchScreen.new()
	m.setup("solo", 1, 0, "BOT", 2, null, 0, 0, 0, true, false, "classic")
	add_child(m)
	await _frames(20)
	_check("direct Bot HUD label BOT only",
		m.opponent_name == "BOT" and _all_text(m).contains("BOT"),
		_all_text(m))
	await _shot("hud-direct-bot.png")
	m.queue_free()
	await _frames(5)
	r = await _play("solo", "BOT", {}, 1, 0, true, 3, false)
	m = r[0]
	_check("direct Bot loss XP = 0", int(r[1]) == 0, str(r[1]))
	f = _flow(m, false, 0, 0)
	await _frames(10)
	_check("direct Bot Lose window vs BOT + Mode: Practice + XP +0",
		_all_text(f).contains("Buddhika  vs  BOT")
		and _all_text(f).contains("Mode: Practice")
		and _all_text(f).contains("XP +0"), _all_text(f))
	await _shot("lose-direct-bot.png")
	f.queue_free()
	m.queue_free()
	await _frames(5)

	# --- Freestyle (solo practice shape): 0 XP ---
	r = await _play("solo", "BOT", {}, 0, 0, true, 9, true)
	m = r[0]
	_check("Freestyle win XP = 0, points = 0",
		int(r[1]) == 0 and int(r[2]) == 0, "%d/%d" % [int(r[1]), int(r[2])])
	m.queue_free()
	await _frames(5)

	# --- World Tour (Dec 18): searched matchmaking, disguised
	# name-only opponent, normal XP/points like online ---
	var tw0 := Save.tour_wins
	var tour_id := {"name": "Kasun", "level": 14, "xp": 6700,
		"difficulty": 3, "is_matchmaking_bot": true}
	r = await _play("tour", "Kasun", tour_id, 0, 100, false, 9, true)
	m = r[0]
	_check("World Tour win earns normal XP + points, name only",
		int(r[1]) > 0 and int(r[2]) > 0
		and m.opponent_name == "Kasun",
		"%d/%d %s" % [int(r[1]), int(r[2]), m.opponent_name])
	_check("World Tour line has XP, never BOT",
		m.last_result_info.contains("XP +")
		and not m.last_result_info.contains("BOT"),
		m.last_result_info)
	f = _flow(m, true, 200, 100)
	await _frames(10)
	_check("World Tour Win window name only, no BOT",
		_all_text(f).contains("Buddhika  vs  Kasun")
		and not _all_text(f).contains("(BOT)"), _all_text(f))
	await _shot("win-world-tour.png")
	f.queue_free()
	m.queue_free()
	await _frames(5)
	r = await _play("tour", "Kasun", tour_id, 1, 100, false, 3, false)
	m = r[0]
	_check("World Tour loss earns normal XP", int(r[1]) > 0, str(r[1]))
	m.queue_free()
	await _frames(5)

	# --- UI honesty: How to Play states the XP rule; no BOT (Practice) ---
	_check("How to Play XP rule present",
		HowToScreen.RULES_TEXT.contains("Online and World Tour matches earn XP")
		and HowToScreen.RULES_TEXT.contains("earn 0 XP"))
	var main_src := FileAccess.get_file_as_string("res://scripts/main.gd")
	_check("no BOT (Practice) label anywhere in Main",
		not main_src.contains("BOT (Practice)"))

	if _had_save:
		var fh := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		fh.store_string(_saved_cfg)
		fh.close()
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
