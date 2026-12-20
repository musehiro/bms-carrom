extends Node
## Dec 18 CORRECTED verify (user rule, superseding BOTH level±2
## and the random-any-level rule from earlier that day): a player
## staking a large amount is a BIG-LEVEL player (Lv20+, Platinum)
## who earned his money and plays with a disc he PAID for, the
## opponent is the same, and the disguised bot after the 10 s
## wait is exactly the same way. Covers the pure rule (Stakes),
## the ENet server pairing, the bot fallback sampling (level +
## paid disc), source gates (Main wiring, SQL v6, picker/How-to
## text) and a live high-stake board vs a big-level paid-disc
## opponent (name only, normal XP, bot shoots with its own paid
## disc). Smaller stakes keep ±2/±4; SAME LEVEL same-level and
## qualified at high stake; equal stake still required; direct
## Bot unchanged.
## xvfb-run ~/tools/godot --resolution 720x1640 --path . \
##   res://tests/dec18_highstake_verify.tscn -- <outdir>
const SAVE_PATH := "user://bms_carrom_save.cfg"
var OUT := "/tmp/highstake"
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
	await _frames(5)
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

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		OUT = args[0]
	DirAccess.make_dir_recursive_absolute(OUT)
	_had_save = FileAccess.file_exists(SAVE_PATH)
	if _had_save:
		_saved_cfg = FileAccess.get_file_as_string(SAVE_PATH)
	_run()

func _reset_server(server: Node) -> void:
	(server._queue as Array).clear()
	(server._rooms as Dictionary).clear()
	(server._peer_room as Dictionary).clear()
	(server._invite_rooms as Dictionary).clear()
	(server._peer_invite as Dictionary).clear()

func _run() -> void:
	seed(20261218)
	Save.player_name = "Buddhika"
	Save.xp = 1000 # level 3
	Save.coins = 500000
	Save.match_points = 0
	Save.pending_pot = 0
	Save.pending_stake = 0
	Save.tutorial_seen = true
	Save.owned_strikers = ["striker01"]
	Save.equipped_striker = "striker01"

	# --- Pure rule: thresholds, paid discs, qualification ---
	_check("high stake starts at the top band (1000), big level is 20",
		Stakes.HIGH_STAKE_MIN == 1000 and Stakes.BIG_LEVEL_MIN == 20
		and not Stakes.is_high_stake(999) and Stakes.is_high_stake(1000)
		and not Stakes.is_big_level(19) and Stakes.is_big_level(20))
	_check("paid disc ids: striker02..20 + legacy paid, free/invalid no",
		Stakes.is_paid_disc_id("striker02") and Stakes.is_paid_disc_id("striker20")
		and Stakes.is_paid_disc_id("golden") and Stakes.is_paid_disc_id("diamond")
		and not Stakes.is_paid_disc_id("striker01")
		and not Stakes.is_paid_disc_id("classic")
		and not Stakes.is_paid_disc_id("striker21")
		and not Stakes.is_paid_disc_id("") and not Stakes.is_paid_disc_id("junk"))
	_check("qualified = big level + owned paid disc equipped",
		Stakes.high_stake_qualified(20, "striker10", ["striker01", "striker10"])
		and not Stakes.high_stake_qualified(19, "striker10", ["striker10"])
		and not Stakes.high_stake_qualified(30, "striker01", ["striker01"])
		and not Stakes.high_stake_qualified(30, "striker15", ["striker01"])
		and Stakes.high_stake_qualified(45, "striker20"))
	_check("windows: high=-1 (among big), strict=0, small=2/4",
		Stakes.level_window(5000) == -1 and Stakes.level_window(5000, true) == -1
		and Stakes.level_window(5000, false, true) == 0
		and Stakes.level_window(500) == 2 and Stakes.level_window(500, true) == 4)
	_check("high stake levels: both big pair at any gap, small never",
		Stakes.levels_match(20, 45, 5000) and Stakes.levels_match(45, 20, 300000)
		and not Stakes.levels_match(3, 38, 15000)
		and not Stakes.levels_match(38, 3, 15000)
		and not Stakes.levels_match(19, 20, 1000)
		and not Stakes.levels_match(1, 1, 5000, true))
	_check("pair_allowed: both qualified pair, either side failing refuses",
		Stakes.pair_allowed(20, "striker10", 45, "striker20", 5000)
		and not Stakes.pair_allowed(3, "striker01", 38, "striker15", 15000)
		and not Stakes.pair_allowed(38, "striker15", 3, "striker01", 15000)
		and not Stakes.pair_allowed(30, "striker01", 30, "striker15", 5000)
		and not Stakes.pair_allowed(30, "striker15", 30, "classic", 5000)
		and Stakes.pair_allowed(5, "striker01", 7, "striker01", 500))
	_check("below high stake ±2 still applies, ±4 after widening",
		Stakes.levels_match(5, 7, 999) and not Stakes.levels_match(5, 8, 999)
		and Stakes.levels_match(5, 9, 999, true)
		and not Stakes.levels_match(5, 10, 999, true)
		and not Stakes.levels_match(1, 40, 500, true))
	_check("SAME LEVEL: same level, qualified too at high stake",
		Stakes.pair_allowed(25, "striker12", 25, "striker14", 50000, false, true)
		and not Stakes.pair_allowed(25, "striker12", 29, "striker12", 50000, false, true)
		and not Stakes.pair_allowed(5, "striker12", 5, "striker12", 50000, false, true)
		and Stakes.pair_allowed(5, "striker01", 5, "striker01", 500, false, true))

	# --- ENet server pairing (legacy transport mirror) ---
	var server_script: GDScript = load("res://server/net_server.gd")
	var server: Node = server_script.new()
	server.name = "Net"
	add_child(server)
	var now := Time.get_unix_time_from_system()
	(server._queue as Array).append({"id": 11, "name": "A", "level": 20, "table": 2, "mode": "2p", "stake": 5000, "striker": "striker10", "at": now})
	(server._queue as Array).append({"id": 22, "name": "B", "level": 45, "table": 2, "mode": "2p", "stake": 5000, "striker": "striker20", "at": now})
	server._try_match()
	_check("server: high stake qualified Lv20 vs Lv45 pairs at once",
		(server._rooms as Dictionary).size() == 1
		and (server._queue as Array).is_empty())
	_reset_server(server)
	(server._queue as Array).append({"id": 11, "name": "A", "level": 3, "table": 2, "mode": "2p", "stake": 15000, "striker": "striker01", "at": now})
	(server._queue as Array).append({"id": 22, "name": "B", "level": 38, "table": 2, "mode": "2p", "stake": 15000, "striker": "striker15", "at": now})
	server._try_match()
	_check("server: high stake Lv3 free vs Lv38 paid never pairs",
		(server._rooms as Dictionary).is_empty()
		and (server._queue as Array).size() == 2)
	_reset_server(server)
	(server._queue as Array).append({"id": 11, "name": "A", "level": 30, "table": 2, "mode": "2p", "stake": 5000, "striker": "striker01", "at": now})
	(server._queue as Array).append({"id": 22, "name": "B", "level": 30, "table": 2, "mode": "2p", "stake": 5000, "striker": "striker15", "at": now})
	server._try_match()
	_check("server: high stake big level with free disc never pairs",
		(server._rooms as Dictionary).is_empty()
		and (server._queue as Array).size() == 2)
	_reset_server(server)
	for k in range(4):
		(server._queue as Array).append({"id": 31 + k, "name": "P%d" % k,
			"level": [20, 25, 30, 45][k], "table": 2, "mode": "4p",
			"stake": 10000, "striker": "striker%02d" % (10 + k), "at": now})
	server._try_match()
	_check("server: high stake 4p qualified 20/25/30/45 form one room",
		(server._rooms as Dictionary).size() == 1)
	_reset_server(server)
	for k in range(4):
		(server._queue as Array).append({"id": 31 + k, "name": "P%d" % k,
			"level": [20, 25, 30, 10][k], "table": 2, "mode": "4p",
			"stake": 10000, "striker": "striker%02d" % (10 + k), "at": now})
	server._try_match()
	_check("server: high stake 4p one Lv10 seat refuses the room",
		(server._rooms as Dictionary).is_empty())
	_reset_server(server)
	(server._queue as Array).append({"id": 41, "name": "A", "level": 1, "table": 1, "mode": "2p", "stake": 500, "striker": "striker01", "at": now - 40.0})
	(server._queue as Array).append({"id": 42, "name": "B", "level": 10, "table": 1, "mode": "2p", "stake": 500, "striker": "striker01", "at": now - 40.0})
	server._try_match()
	_check("server: below high stake far levels still refuse after widening",
		(server._rooms as Dictionary).is_empty()
		and (server._queue as Array).size() == 2)
	_reset_server(server)
	(server._queue as Array).append({"id": 51, "name": "A", "level": 30, "table": 2, "mode": "2p", "stake": 5000, "striker": "striker15", "at": now})
	(server._queue as Array).append({"id": 52, "name": "B", "level": 40, "table": 2, "mode": "2p", "stake": 6000, "striker": "striker15", "at": now})
	server._try_match()
	_check("server: high stake still needs the EXACT same stake",
		(server._rooms as Dictionary).is_empty()
		and (server._queue as Array).size() == 2)
	# Verified profile disc: owned equipped only.
	var prof := {"id": "u1", "coins": 100000, "xp": 14500,
		"owned_strikers": ["striker01", "striker15"],
		"equipped_striker": "striker15"}
	var chk: Dictionary = server_script.verify_profile("u1", "u1", prof, 5000)
	prof["equipped_striker"] = "striker20"
	var chk2: Dictionary = server_script.verify_profile("u1", "u1", prof, 5000)
	_check("server: verified disc is owned equipped, unowned verifies empty",
		String(chk.get("striker", "")) == "striker15"
		and int(chk.get("level", 0)) == 30
		and String(chk2.get("striker", "x")) == "")
	remove_child(server)
	server.queue_free()
	await _frames(3)

	# --- Disguised-bot fallback: big level + big paid disc ---
	var BotId = preload("res://scripts/bot_identity.gd")
	_check("bot pool floor mirrors Stakes.BIG_LEVEL_MIN",
		BotId.BIG_LEVEL_MIN == Stakes.BIG_LEVEL_MIN)
	var seen := {}
	var lo := 999
	var hi := 0
	var sample_ok := true
	for i in range(600):
		var idn: Dictionary = BotId.make_with_index(i % 40, 3, 1000, true)
		var lv := int(idn["level"])
		seen[lv] = true
		lo = mini(lo, lv)
		hi = maxi(hi, lv)
		if lv < Stakes.BIG_LEVEL_MIN or lv > BotId.RANDOM_LEVEL_MAX:
			sample_ok = false
		if not Stakes.is_paid_disc_id(String(idn.get("striker", ""))):
			sample_ok = false
		if not Stakes.high_stake_qualified(lv, String(idn.get("striker", ""))):
			sample_ok = false
		if int(idn["xp"]) < (lv - 1) * 500 or int(idn["xp"]) >= lv * 500:
			sample_ok = false
		if int(idn["difficulty"]) != BotId.difficulty_for(lv, 3):
			sample_ok = false
		if String(idn["name"]).to_lower().contains("bot"):
			sample_ok = false
		if String(idn.get("avatar_id", "")) == "":
			sample_ok = false
	_check("fallback bot: 600 samples all big level + paid disc, XP/difficulty/icon true, name only",
		sample_ok, "lo=%d hi=%d distinct=%d" % [lo, hi, seen.size()])
	_check("fallback bot: random really spans Lv20 to near-Master",
		lo <= 22 and hi >= 40 and seen.size() >= 18,
		"lo=%d hi=%d distinct=%d" % [lo, hi, seen.size()])
	var normal_ok := true
	for i in range(200):
		var idn2: Dictionary = BotId.make_with_index(i % 40, 10, 4999)
		if int(idn2["level"]) < 10 or int(idn2["level"]) > 11:
			normal_ok = false
	_check("fallback bot below high stake unchanged (player level / +1)",
		normal_ok)

	# --- Source gates: wiring + SQL + player-facing text ---
	var main_src := FileAccess.get_file_as_string("res://scripts/main.gd")
	# Dec 18 FINAL same-stake rule: identity gets stake+strict;
	# SAME LEVEL band = exactly own level (entry gate keeps it
	# big+paid at high stake), high stake band floor 20.
	_check("Main fallback: stake-aware bot identity (FINAL rule)",
		main_src.contains("var high_stake_bot := Stakes.is_high_stake(stake)")
		and main_src.contains("make_with_index(int(idx), Save.level(), Save.xp, high_stake_bot, stake, _search_strict)"))
	_check("Main: strict high-stake entry gate + opponent guard wired",
		main_src.contains("High-stake SAME LEVEL needs level %d+ and a paid disc equipped")
		and main_src.contains("func _random_match_opponents_qualified")
		and main_src.count("_random_match_opponents_qualified(") >= 3)
	_check("Main fallback: no tour champion override of band/stake/items",
		not main_src.contains("random_bot_near_level")
		and main_src.contains("No champion override"))
	_check("Main search text names the corrected rule",
		main_src.contains("High stake — big-level players (Lv20+) with a paid disc."))
	var sql := FileAccess.get_file_as_string(
		"res://supabase/migrations/2026-12-18-find-match-high-stake-big-level-paid-disc.sql")
	_check("SQL v6: both qualified off profiles, strict same, equal stake kept",
		sql.contains("when me.stake >= 1000 then")
		and sql.contains("(mp.xp / 500 + 1) >= 20")
		and sql.contains("(qp.xp / 500 + 1) >= 20")
		and sql.contains("owned_strikers @>")
		and sql.contains("q.stake = me.stake")
		and not sql.contains("when me.stake >= 1000 then true"))
	var sql5 := FileAccess.get_file_as_string(
		"res://supabase/migrations/2026-12-18-find-match-high-stake-any-level.sql")
	_check("SQL v5 any-level marked superseded do-not-apply",
		sql5.contains("SUPERSEDED SAME DAY — DO NOT APPLY"))
	var ui_src := FileAccess.get_file_as_string("res://scripts/ui_kit.gd")
	_check("stake picker tells the player the corrected rule before they stake",
		ui_src.contains("High stakes (◉ 1,000+) match big-level players (Lv20+) with a paid disc, both sides"))
	var howto_src := FileAccess.get_file_as_string("res://scripts/howto.gd")
	_check("How to Play states the corrected rule",
		howto_src.contains("both sides are level 20 or higher with a paid disc equipped"))

	# --- Live board: big-level paid-disc opponent, name only ---
	var big_id: Dictionary = {}
	for i in range(300):
		var cand: Dictionary = BotId.make_with_index(i % 40, 3, 1000, true)
		if int(cand["level"]) >= 30:
			big_id = cand
			break
	_check("sampled a big-level (Lv30+) fallback opponent with paid disc",
		not big_id.is_empty()
		and Stakes.is_paid_disc_id(String(big_id.get("striker", ""))))
	if not big_id.is_empty():
		var m := MatchScreen.new()
		m.setup("tour", int(big_id["difficulty"]), 2, String(big_id["name"]),
			int(big_id["level"]), null, 0, 15000, 15000, false, false,
			"classic", big_id)
		m.set_tour_stage("sunset-court")
		add_child(m)
		await _frames(15)
		_check("live board: big-level opponent shown by name only, no BOT",
			m.opponent_name == String(big_id["name"])
			and m.opponent_level == int(big_id["level"])
			and m.opponent_level >= Stakes.BIG_LEVEL_MIN
			and not _all_text(m).to_lower().contains("bot"),
			"%s Lv%d" % [m.opponent_name, m.opponent_level])
		_check("live board: bot shoots with its OWN big paid disc, mine stays free starter",
			m.striker_for_seat(1) == String(big_id["striker"])
			and Stakes.is_paid_disc_id(m.striker_for_seat(1))
			and m.striker_for_seat(0) == "striker01",
			"opp=%s mine=%s" % [m.striker_for_seat(1), m.striker_for_seat(0)])
		_check("live board: high-stake fallback earns normal XP, stake mirrored",
			m.opponent_is_matchmaking_bot and m._earns_xp()
			and m.your_stake == 15000 and m.opp_stake == 15000)
		await _shot("highstake-big-level-board.png")
		remove_child(m)
		m.queue_free()
		await _frames(5)

	# --- Direct Bot unchanged ---
	var dm := MatchScreen.new()
	dm.setup("solo", 1, 0, "BOT", 2, null, 0, 0, 0, true, false, "classic")
	add_child(dm)
	await _frames(10)
	_check("direct Bot label BOT only, no XP (unchanged)",
		dm.opponent_name == "BOT" and not dm._earns_xp())
	remove_child(dm)
	dm.queue_free()
	await _frames(3)

	if _had_save:
		var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		f.store_string(_saved_cfg)
		f.close()
	elif FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(SAVE_PATH)
	print("RESULT pass=%d fail=%d" % [_pass, _fail])
	get_tree().quit(1 if _fail > 0 else 0)
