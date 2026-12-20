extends Node
## Dec 16 verify (user 08:23-08:26): (1) matchmaking bot shows
## ONLY a normal player name — never BOT/(BOT)/World Tour or any
## revealing label on VS, match HUD, win/lose or profile popup;
## direct Bot mode / World Tour keep their plain BOT labels.
## (2) Profile frame by level, and world #1 gold / #2 silver /
## #3 platinum frames with the number, via the one shared
## ProfileFrame function everywhere a profile pic shows.
## Real world ranks are NOT live yet: rank frames below are
## STAGED SAMPLES for screenshots only, never claimed real.
## Screenshots, NO APK.
## xvfb-run godot --resolution 720x1640 --path . \
##   res://tests/dec16_bot_name_rank_frames_verify.tscn -- <outdir>
var OUT := "/tmp/botrank"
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
	await _frames(45)
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + "/" + nm)
	print("SHOT: ", nm, " ", img.get_size())

func _find(root: Node, nm: String) -> Node:
	if root.name == nm:
		return root
	for c in root.get_children():
		var hit := _find(c, nm)
		if hit != null:
			return hit
	return null

func _label(root: Node, nm: String) -> Label:
	return _find(root, nm) as Label

## Every visible Label/Button text under root, joined.
func _all_text(root: Node) -> String:
	var out := ""
	if root is Label:
		out += (root as Label).text + "\n"
	elif root is Button:
		out += (root as Button).text + "\n"
	for c in root.get_children():
		out += _all_text(c)
	return out

func _no_bot_label(root: Node) -> bool:
	var t := _all_text(root).to_lower()
	return not t.contains("bot") and not t.contains("world tour") \
		and not t.contains("computer")

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		OUT = args[0]
	DirAccess.make_dir_recursive_absolute(OUT)
	var snap := {}
	for k in ["player_name", "xp", "coins", "gems", "matches_played",
			"matches_won", "solo_wins", "online_wins", "tour_wins",
			"queens_covered", "win_streak", "best_win_streak",
			"total_coins_pocketed", "tutorial_seen", "pending_stake",
			"pending_pot", "total_match_winnings", "match_points",
			"online_draws", "world_rank", "interstitial_counter"]:
		snap[k] = Save.get(k)
	Save.player_name = "Buddhika"
	Save.xp = 24 * 500 + 240 # Lv 25
	Save.coins = 125000
	Save.tutorial_seen = true
	Save.matches_played = 180
	Save.world_rank = 0 # real rank not live yet
	var BotId = preload("res://scripts/bot_identity.gd")

	# --- frame table: level tiers + world top-3 ---
	# Dec 16 supplied frames: LV1-9 exact, then highest tier at/below.
	_check("Lv3 LV.3, Lv15 LV.15, Lv60 LV.60 supplied tiers",
		ProfileFrame.frame_name(3) == "LV.3"
		and ProfileFrame.frame_name(15) == "LV.15"
		and ProfileFrame.frame_name(60) == "LV.60")
	_check("world 1 supplied / 2 silver / 3 platinum names",
		ProfileFrame.frame_name(25, 1) == "WORLD #1"
		and ProfileFrame.frame_name(25, 2) == "World #2 Silver"
		and ProfileFrame.frame_name(25, 3) == "World #3 Platinum")
	_check("rank frame beats low level, rank 4+ = level frame",
		ProfileFrame.frame_name(2, 1) == "WORLD #1"
		and ProfileFrame.frame_name(25, 4) == "LV.25"
		and ProfileFrame.frame_name(25, 0) == "LV.25")
	_check("supplied art untinted, world2/3 own silver/platinum art",
		ProfileFrame.tint_for(25, 1) == Color.WHITE
		and ProfileFrame.tint_for(25, 0) == Color.WHITE
		and ProfileFrame.texture_for(25, 2).resource_path
			== "res://art/frames_dec16/world2.png"
		and ProfileFrame.texture_for(25, 3).resource_path
			== "res://art/frames_dec16/world3.png")
	_check("rank sparkle most, grows 3<2<1",
		ProfileFrame.sparkle_count(25, 1) > ProfileFrame.sparkle_count(25, 2)
		and ProfileFrame.sparkle_count(25, 2) > ProfileFrame.sparkle_count(25, 3)
		and ProfileFrame.sparkle_count(25, 3) > ProfileFrame.sparkle_count(60))
	# Overlay: rank survives HUD-style set_level(level) refresh.
	var host := Control.new()
	host.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(host)
	var holder := RoyalUi.framed_avatar(host, Rect2(60, 60, 160, 160),
		"A", 56, 3, 1)
	var ov = holder.get_node_or_null("LevelFrameOverlay")
	_check("framed_avatar world #1 overlay meta + animates",
		ov != null and int(ov.get_meta("world_rank")) == 1
		and String(ov.get_meta("tier_name")) == "WORLD #1"
		and ov.is_processing())
	ov.set_level(4) # HUD refresh shape: level only
	_check("set_level(level) keeps world rank",
		int(ov.get_meta("world_rank")) == 1)
	host.queue_free()
	await _frames(3)

	# --- leaderboard / friends rows carry the rank frame ---
	var lb := LeaderboardDec13.new()
	add_child(lb)
	await _frames(8)
	for r in [1, 2, 3]:
		var row: Control = lb._row(str(r), "Sample%d" % r, 25, 9000, false, 640.0)
		add_child(row)
		await _frames(2)
		var rov = _find(row, "LevelFrameOverlay")
		_check("leaderboard row #%d rank frame" % r,
			rov != null and int(rov.get_meta("world_rank")) == r)
		row.queue_free()
	var myrow: Control = lb._row("—", "Buddhika", 25, 100, true, 640.0)
	add_child(myrow)
	await _frames(2)
	var mov = _find(myrow, "LevelFrameOverlay")
	_check("unranked leaderboard row = level frame",
		mov != null and int(mov.get_meta("world_rank")) == 0)
	myrow.queue_free()
	lb.queue_free()
	await _frames(3)

	# --- bot identity: name only (400 identities) ---
	var name_ok := true
	for idx in range(40):
		for trial in range(10):
			var idn: Dictionary = BotId.make_with_index(idx, 25, Save.xp)
			if String(idn["name"]).to_lower().contains("bot") \
					or String(idn["name"]) == "":
				name_ok = false
	_check("matchmaking bot name only (400 identities)", name_ok)
	var identity: Dictionary = BotId.make_with_index(3, 25, Save.xp)
	var bot_name := String(identity["name"])

	# --- VS found: bot name + flag + level only ---
	var vs := VsPairingScreen.new()
	vs.setup_search("Buddhika", 25, 2, 1, "classic", Save.world_rank)
	add_child(vs)
	await _frames(10)
	vs.show_found({"mode": "2p", "opponent": bot_name,
		"opp_level": identity["level"], "you_break": true,
		"opp_stake": 5000, "players": [
			{"id": "me", "name": "Buddhika", "level": 25,
				"stake": 5000, "seat": 0},
			{"id": "opp", "name": bot_name,
				"level": identity["level"], "stake": 5000, "seat": 1,
				"avatar_id": identity["avatar_id"],
				"flag_kind": identity["flag_kind"],
				"flag_stripes": identity["flag_stripes"],
				"flag_vertical": identity["flag_vertical"]}]})
	await _frames(10)
	var opp_card: Dictionary = vs._right_cards[0]
	_check("VS bot name only", opp_card["name_label"].text == bot_name,
		opp_card["name_label"].text)
	_check("VS bot avatar level + flag, no rank frame",
		opp_card["view"].level == int(identity["level"])
		and opp_card["view"].world_rank == 0
		and not opp_card["view"].flag_stripes.is_empty())
	_check("VS no BOT/World Tour/computer text", _no_bot_label(vs),
		_all_text(vs))
	await _shot("vs-bot-name-only.png")
	vs.queue_free()
	await _frames(5)

	# --- VS staged rank sample: me #2 silver, opponent #1 gold ---
	vs = VsPairingScreen.new()
	vs.setup_search("Buddhika", 25, 2, 1, "classic", 2)
	add_child(vs)
	await _frames(10)
	vs.show_found({"mode": "2p", "opponent": "SampleChamp",
		"opp_level": 40, "opp_world_rank": 1, "you_break": true,
		"opp_stake": 5000, "players": [
			{"id": "me", "name": "Buddhika", "level": 25,
				"world_rank": 2, "stake": 5000, "seat": 0},
			{"id": "opp", "name": "SampleChamp", "level": 40,
				"world_rank": 1, "stake": 5000, "seat": 1}]})
	await _frames(10)
	_check("VS staged rank frames wired (me 2, opp 1)",
		vs._left_cards[0]["view"].world_rank == 2
		and vs._right_cards[0]["view"].world_rank == 1)
	await _shot("vs-rank-frames-sample.png")
	vs.queue_free()
	await _frames(5)

	# --- match HUD + popup: bot name only, online labels ---
	var m := MatchScreen.new()
	m.setup("tour", int(identity["difficulty"]), 1, bot_name,
		int(identity["level"]), null, 0, 5000, 5000, false, false,
		"classic", identity)
	m.pot_from_pairing = 10000
	add_child(m)
	await _frames(20)
	_check("match knows matchmaking bot, shows as online",
		m.opponent_is_matchmaking_bot and m._shows_as_online())
	_check("HUD opponent name only",
		_label(m, "OppName").text == bot_name, _label(m, "OppName").text)
	_check("HUD no BOT/World Tour/computer text", _no_bot_label(m),
		_all_text(m))
	_check("stage/mode labels read Online, never World Tour",
		m._stage_name().begins_with("Online Match")
		and m._mode_label_text().begins_with("Mode: Online"),
		m._stage_name() + " | " + m._mode_label_text())
	await _shot("match-hud-bot-name-only.png")
	(_find(m, "ProfileTapOpp") as Button).pressed.emit()
	await _frames(10)
	_check("popup bot name only, no revealing text",
		_label(m, "ProfileName").text == bot_name and _no_bot_label(m),
		_label(m, "ProfileName").text)
	await _shot("popup-bot-name-only.png")
	(_find(m, "ProfileClose") as Button).pressed.emit()
	await _frames(5)

	# --- win vs bot: name only, online counters/points ---
	var ow0 := Save.online_wins
	var tw0 := Save.tour_wins
	var mp0 := Save.match_points
	m.rules_state["winner"] = 0
	m.rules_state["pocketed"] = [9, 3]
	m._my_coins_pocketed = 9
	m._any_real_shot = true
	m._show_result()
	await _frames(15)
	# Dec 17 fix 3/6: the result lands on Main's Win/Lose window
	# (old in-match OppTag/ModeLabel window is deleted) — render
	# that window exactly as Main builds it and check it there.
	var wf := WinLoseFlow.new()
	wf.won = true
	wf.win_coins = 10000
	wf.coins_claimable = 10000
	wf.bonus_base = 10000
	wf.entry_fee = 5000
	wf.player_name = "Buddhika"
	wf.opponent_name = m.opponent_name
	wf.result_info = m.last_result_info
	add_child(wf)
	wf.show_banner()
	await _frames(10)
	_check("win screen opponent name only",
		_all_text(wf).contains("Buddhika  vs  " + bot_name), _all_text(wf))
	_check("win screen no BOT/World Tour/computer text",
		_no_bot_label(wf), _all_text(wf))
	_check("win mode label Online + XP +0 (real-online-only XP)",
		_all_text(wf).contains("Mode: Online")
		and _all_text(wf).contains("XP +0"), _all_text(wf))
	_check("win counts online, not tour; points earned",
		Save.online_wins == ow0 + 1 and Save.tour_wins == tw0
		and Save.match_points > mp0,
		"online %d->%d tour %d->%d mp %d->%d" % [ow0, Save.online_wins,
			tw0, Save.tour_wins, mp0, Save.match_points])
	await _shot("win-bot-name-only.png")
	wf.queue_free()
	m.queue_free()
	await _frames(5)

	# --- lose vs bot: Online loss line, name only ---
	Save.coins = 125000
	m = MatchScreen.new()
	m.setup("tour", int(identity["difficulty"]), 1, bot_name,
		int(identity["level"]), null, 1, 5000, 5000, false, false,
		"classic", identity)
	add_child(m)
	await _frames(15)
	m.rules_state["winner"] = 1
	m.rules_state["pocketed"] = [3, 9]
	m._any_real_shot = true
	m._show_result()
	await _frames(15)
	var lf := WinLoseFlow.new()
	lf.won = false
	lf.entry_fee = 5000
	lf.player_name = "Buddhika"
	lf.opponent_name = m.opponent_name
	lf.result_info = m.last_result_info
	add_child(lf)
	lf.show_banner()
	await _frames(10)
	_check("lose screen no BOT/World Tour/computer text",
		_no_bot_label(lf), _all_text(lf))
	_check("lose line reads Mode: Online, name only, XP +0",
		_all_text(lf).contains("Buddhika  vs  " + bot_name)
		and _all_text(lf).contains("Mode: Online")
		and _all_text(lf).contains("XP +0"), _all_text(lf))
	await _shot("lose-bot-name-only.png")
	lf.queue_free()
	m.queue_free()
	await _frames(5)

	# --- direct Bot plainly labelled; World Tour name only (Dec 18) ---
	var solo := MatchScreen.new()
	solo.setup("solo", 3, 0, "BOT", 4, null, 0, 0, 0, true, false, "classic")
	_check("direct Bot mode still BOT, not matchmaking bot",
		solo.opponent_name == "BOT"
		and not solo.opponent_is_matchmaking_bot
		and not solo._shows_as_online())
	solo.free()
	var tour := MatchScreen.new()
	tour.setup("tour", 3, 0, "Kasun", 20, null, 0, 100, 100,
		false, false, "classic",
		{"name": "Kasun", "level": 20, "xp": 9700, "difficulty": 3,
			"is_matchmaking_bot": true})
	tour.set_tour_stage("sunset-court")
	_check("World Tour stage labelled, opponent name only (Dec 18)",
		tour._mode_label_text().contains("World Tour")
		and tour.opponent_name == "Kasun"
		and tour.opponent_is_matchmaking_bot)
	tour.free()

	# --- frames sheet: low/mid/high level + world 1/2/3 SAMPLES ---
	var vp := get_viewport().get_visible_rect().size
	var sheet := Control.new()
	sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(sheet)
	RoyalUi.page_bg(sheet)
	var title := RoyalUi.label("PROFILE FRAMES", 40, RoyalUi.GOLD_LIGHT)
	title.position = Vector2(0, 46)
	title.size = Vector2(vp.x, 56)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sheet.add_child(title)
	var cells := [
		[3, 0, "Lv 3 — LV.3 frame"], [15, 0, "Lv 15 — LV.15 frame"],
		[25, 0, "Lv 25 — LV.25 frame"], [60, 0, "Lv 60 — LV.60 frame"],
		[40, 1, "WORLD #1 supplied (sample)"],
		[40, 2, "WORLD #2 — Silver (sample)"],
		[40, 3, "WORLD #3 — Platinum (sample)"],
		[7, 0, "Lv 7 — LV.7 frame"]]
	var cols := 2 if vp.x >= 600.0 else 2
	var cell_w := vp.x / float(cols)
	var cell_h := (vp.y - 130.0) / 4.0
	var pic := minf(cell_w, cell_h) * 0.72
	for i in range(cells.size()):
		var lv: int = cells[i][0]
		var wr: int = cells[i][1]
		var cx := cell_w * (float(i % cols) + 0.5)
		var cy := 120.0 + cell_h * (float(i / cols) + 0.44)
		var cell := Control.new()
		cell.position = Vector2(cx - pic * 0.5, cy - pic * 0.5)
		cell.size = Vector2(pic, pic)
		sheet.add_child(cell)
		var face := TextureRect.new()
		face.name = "FramePhoto"
		face.texture = AvatarCatalog.texture_at(i * 2)
		face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		face.stretch_mode = TextureRect.STRETCH_SCALE
		face.position = Vector2(pic, pic) * 0.16
		face.size = Vector2(pic, pic) * 0.68
		cell.add_child(face)
		var fr := TextureRect.new()
		fr.texture = preload("res://art/royal/profile_frame.png")
		fr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		fr.stretch_mode = TextureRect.STRETCH_SCALE
		fr.set_anchors_preset(Control.PRESET_FULL_RECT)
		cell.add_child(fr)
		var o := ProfileFrame.apply(fr, cell, lv, wr)
		_check("sheet %s overlay" % cells[i][2],
			int(o.get_meta("world_rank")) == wr
			and String(o.get_meta("tier_name"))
				== ProfileFrame.frame_name(lv, wr))
		var cap := RoyalUi.label(String(cells[i][2]),
			clampi(int(vp.x * 0.029), 13, 21), RoyalUi.GOLD_LIGHT)
		cap.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cap.position = Vector2(cx - cell_w * 0.5, cy + pic * 0.52)
		cap.size = Vector2(cell_w, 56)
		cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sheet.add_child(cap)
	await _shot("frames-sheet.png")
	sheet.queue_free()
	await _frames(3)

	for k in snap:
		Save.set(k, snap[k])
	Save.save()
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
