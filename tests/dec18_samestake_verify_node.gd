extends Node
## Dec 18 FINAL same-stake verify (user 14:20-14:21 Colombo):
## EVERY coin-stake match pairs exactly the same stake; real
## same-stake search runs a full 10 s first; then a disguised bot
## drops in carrying that same stake, level about 2-3 below to
## 2-or-more above the player's, premium/paid items matching
## level+stake, playing superbly (difficulty true to its level,
## weighted near/higher), name + cartoon icon only, never (BOT).
## High-stake big-level+paid-disc rule holds together with it.
## xvfb-run godot --resolution 720x1640 --path . \
##   res://tests/dec18_samestake_verify.tscn -- <outdir>
var OUT := "/tmp/samestake"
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
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		OUT = args[0]
	DirAccess.make_dir_recursive_absolute(OUT)
	_run()

func _run() -> void:
	# --- exact same stake, every amount ---
	_check("different stakes refused small (100 vs 250)",
		not Stakes.match_allowed(5, "striker05", 100, 5, "striker05", 250))
	_check("different stakes refused high (5000 vs 15000)",
		not Stakes.match_allowed(30, "striker15", 5000, 30, "striker15", 15000))
	_check("same stake pairs small (250 vs 250, Lv5/Lv7)",
		Stakes.match_allowed(5, "striker01", 250, 7, "striker01", 250))
	_check("same stake pairs high qualified (15000, Lv20/Lv45 paid)",
		Stakes.match_allowed(20, "striker10", 15000, 45, "striker20", 15000,
			false, false, ["striker10"], ["striker20"]))
	_check("high stake still refuses small level same stake",
		not Stakes.match_allowed(3, "striker01", 15000, 38, "striker15", 15000))
	_check("high stake still refuses free disc same stake",
		not Stakes.match_allowed(30, "striker01", 15000, 30, "striker15", 15000))
	_check("roster one different stake refused",
		not Stakes.random_match_stakes_agree(
			[{"stake": 500}, {"stake": 500}, {"stake": 900}], 500))

	# --- bot level band ---
	_check("band Lv10 stake500 = 7..15",
		Stakes.bot_level_band(10, 500) == [7, 15])
	_check("band Lv2 stake100 floor 1",
		Stakes.bot_level_band(2, 100) == [1, 7])
	_check("band Lv3 high stake floor 20, ceiling 38 (Dec 25: above-20 occurs)",
		Stakes.bot_level_band(3, 15000) == [20, 38])
	_check("band Lv30 high stake = 27..38 (Dec 25 stake ceiling)",
		Stakes.bot_level_band(30, 15000) == [27, 38])
	_check("band strict = own level",
		Stakes.bot_level_band(25, 50000, true) == [25, 25])
	_check("item tier: level only, stake never buys expensive disc",
		Stakes.bot_item_tier(2, 300000) == 1
		and Stakes.bot_item_tier(10, 300000) == 3
		and Stakes.bot_item_tier(20, 1000) == 5
		and Stakes.bot_item_tier(25, 40000) == 6
		and Stakes.bot_item_tier(30, 300000) == 7
		and Stakes.bot_item_tier(95, 300000) == 20)

	# --- bot sampling: same stake, band, premium, name only ---
	var BotId = preload("res://scripts/bot_identity.gd")
	for spec in [[3, 100], [10, 500], [3, 15000], [30, 15000],
			[25, 300000], [45, 5000]]:
		var plevel: int = spec[0]
		var stake: int = spec[1]
		var ok := true
		var detail := ""
		var at_or_above := 0
		for i in range(300):
			var idn: Dictionary = BotId.make_with_index(i % 40, plevel,
				(plevel - 1) * 500, Stakes.is_high_stake(stake), stake)
			var lv := int(idn["level"])
			if lv >= plevel:
				at_or_above += 1
			var tier := Stakes.bot_item_tier(lv, stake)
			if int(idn["stake"]) != stake \
					or not Stakes.bot_level_allowed(lv, plevel, stake) \
					or String(idn["striker"]) != "striker%02d" % tier \
					or String(idn["board"]) != "board%02d" % tier \
					or (lv >= 5 and not Stakes.is_paid_disc_id(String(idn["striker"]))) \
					or int(idn["difficulty"]) != BotId.difficulty_for(lv, plevel) \
					or String(idn["name"]).to_lower().contains("bot") \
					or String(idn["avatar_id"]) == "":
				ok = false
				detail = str(idn)
				break
			if Stakes.is_high_stake(stake) and lv < 20:
				ok = false
				detail = "small level at high stake " + str(idn)
				break
		_check("bot Lv%d stake %d: 300 samples same stake/band/premium/name-only" % [plevel, stake],
			ok, detail)
		_check("bot Lv%d stake %d: weighted near/higher (>=50%% at/above)" % [plevel, stake],
			at_or_above >= 150, "at_or_above=%d/300" % at_or_above)
	# strict bot: exactly own level, same stake
	var strict_ok := true
	for i in range(100):
		var idn: Dictionary = BotId.make_with_index(i % 40, 25, 24 * 500,
			true, 50000, true)
		if int(idn["level"]) != 25 or int(idn["stake"]) != 50000:
			strict_ok = false
	_check("strict bot exactly Lv25 carrying 50000", strict_ok)

	# --- ENet server pairing mirrors the rule ---
	var Server = load("res://server/net_server.gd")
	_check("server: different stakes refused",
		not Server.pair_allowed({"level": 5, "stake": 100, "striker": "striker05"},
			{"level": 5, "stake": 250, "striker": "striker05"}, 2))
	_check("server: same stake pairs",
		Server.pair_allowed({"level": 5, "stake": 250, "striker": "striker05"},
			{"level": 7, "stake": 250, "striker": "striker05"}, 2))
	_check("server: high stake small/free refused same stake",
		not Server.pair_allowed({"level": 3, "stake": 15000, "striker": "striker01"},
			{"level": 38, "stake": 15000, "striker": "striker15"}, 2))

	# --- source gates: 10 s search, wiring, SQL v7, texts ---
	var main_src := FileAccess.get_file_as_string("res://scripts/main.gd")
	_check("10s real search before bot",
		main_src.contains("MATCHMAKING_REAL_SEARCH_S := 10.0")
		and main_src.contains("if _search_elapsed < MATCHMAKING_REAL_SEARCH_S:")) # Dec 22 gate form
	_check("bot identity gets stake+strict",
		main_src.contains("high_stake_bot, stake, _search_strict"))
	_check("invite accept mirrors inviter stake, no own-stake picker",
		main_src.contains("INVITE_ACCEPT_SAME_STAKE")
		and not main_src.contains("Accepting %s's invite — choose YOUR stake"))
	var sql := FileAccess.get_file_as_string(
		"res://supabase/migrations/2026-12-18-same-stake-final-v7.sql")
	_check("SQL v7 exact stake + high-stake qualified + invite refusal",
		sql.contains("q.stake = me.stake")
		and sql.contains("me.stake >= 1000")
		and sql.contains(">= 20")
		and sql.contains("inv.stake <> inviter_stake")
		and sql.contains("qigrifiqtarjgklfxmfg"))
	var howto := FileAccess.get_file_as_string("res://scripts/howto.gd")
	_check("howto states same stake + 10s search",
		howto.contains("exactly the same stake")
		and howto.contains("search 10 seconds"))

	print("RESULT dec18_samestake %d/%d" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
