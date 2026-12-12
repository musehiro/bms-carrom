extends Node

## v9-home test: the tile row above the modes (real Save data), the
## bottom-nav red badges (real counts, hidden at zero), the red "!"
## on the daily tile, the profile screen (real stats, honest empty
## states), the mode-tile sub-labels (ThreeDButton.sub_text), and
## the rebuilt home art (no flat smear anywhere — wood-grain
## variance above threshold in the old smear zones).
## Run headless: godot --headless --path . res://tests/v9_home_test.tscn
## Exit 0 = all pass, 1 = any fail.

var _passed := 0
var _failed := 0
var _done := false
var _wait := 0.0

var _orig := {}

func _ready() -> void:
	_orig = {
		"name": Save.player_name, "coins": Save.coins, "xp": Save.xp,
		"gmail": Save.account_gmail, "verified": Save.account_verified,
		"configured": Supabase.configured,
		"streak": Save.daily_streak, "last_daily": Save.last_daily_claim,
		"ad_count": Save.ad_count_today, "ad_coins": Save.ad_coins_today,
		"ad_prog": Save.ad_tier_progress, "ad_prog_tier": Save.ad_progress_tier,
		"ad_date": Save.ad_date,
		"played": Save.matches_played, "won": Save.matches_won,
		"win_streak": Save.win_streak, "points": Save.match_points,
		"incoming": Friends.incoming.duplicate(), "outgoing": Friends.outgoing.duplicate(),
	}
	Save.player_name = "Test Player"
	Save.coins = 5432
	Save.xp = 1200
	Save.account_gmail = "test.player@gmail.com"
	Save.account_verified = true
	Supabase.configured = false
	Save.daily_streak = 1
	Save.last_daily_claim = ""
	Save.ad_count_today = 0
	Save.ad_coins_today = 0
	Save.ad_tier_progress = 0
	Save.ad_progress_tier = 0
	Save.ad_date = ""
	Save.matches_played = 10
	Save.matches_won = 6
	Save.win_streak = 2
	Save.match_points = 42
	Friends.incoming = []
	Friends.outgoing = []
	_run()

func _process(delta: float) -> void:
	if _done:
		return
	_wait += delta
	if _wait > 60.0:
		print("[V9HomeTest] TIMEOUT")
		_finish()

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame

func _check(test_name: String, cond: bool, detail: String = "") -> void:
	if cond:
		_passed += 1
		print("PASS: ", test_name)
	else:
		_failed += 1
		print("FAIL: ", test_name, (" — " + detail if detail != "" else ""))

func _finish() -> void:
	if _done:
		return
	_done = true
	Save.player_name = _orig["name"]
	Save.coins = _orig["coins"]
	Save.xp = _orig["xp"]
	Save.account_gmail = _orig["gmail"]
	Save.account_verified = _orig["verified"]
	Supabase.configured = _orig["configured"]
	Save.daily_streak = _orig["streak"]
	Save.last_daily_claim = _orig["last_daily"]
	Save.ad_count_today = _orig["ad_count"]
	Save.ad_coins_today = _orig["ad_coins"]
	Save.ad_tier_progress = _orig["ad_prog"]
	Save.ad_progress_tier = _orig["ad_prog_tier"]
	Save.ad_date = _orig["ad_date"]
	Save.matches_played = _orig["played"]
	Save.matches_won = _orig["won"]
	Save.win_streak = _orig["win_streak"]
	Save.match_points = _orig["points"]
	Friends.incoming = _orig["incoming"]
	Friends.outgoing = _orig["outgoing"]
	print("=== %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)

func _all(node: Node) -> Array:
	var out: Array = [node]
	for c in node.get_children():
		out.append_array(_all(c))
	return out

func _collect_texts(node: Node, buttons: Array, labels: Array) -> void:
	for n in node.get_children():
		if n is Button:
			buttons.append((n as Button).text)
		if n is Label:
			labels.append((n as Label).text)
		_collect_texts(n, buttons, labels)

## The tile-row button whose child labels include the exact title.
func _find_tile_button(home: Control, title: String) -> Button:
	for n in _all(home):
		if n is Button:
			for c in _all(n):
				if c is Label and (c as Label).text == title:
					return n as Button
	return null

## Buttons with empty text, in tree order (profile pencils + back).
func _empty_text_buttons(node: Node) -> Array:
	var out: Array = []
	for n in _all(node):
		if n is Button and (n as Button).text == "":
			out.append(n)
	return out

func _find_label(node: Node, text: String) -> Label:
	for n in _all(node):
		if n is Label and (n as Label).text == text:
			return n as Label
	return null

func _new_home() -> HomeScreen:
	var home := HomeScreen.new()
	add_child(home)
	return home

func _drop(node: Node) -> void:
	node.queue_free()

func _run() -> void:
	_test_countdown_pure()
	await _test_tile_row()
	await _test_badges()
	await _test_daily_badge()
	await _test_sub_labels()
	await _test_profile()
	await _test_no_fakes()
	_test_art()
	_finish()

# ------------------------------------------------------- pure countdown
func _test_countdown_pure() -> void:
	_check("countdown: 3661 -> 01:01:01", HomeScreen.format_countdown(3661) == "01:01:01", HomeScreen.format_countdown(3661))
	_check("countdown: 0 -> 00:00:00", HomeScreen.format_countdown(0) == "00:00:00")
	_check("countdown: 59 -> 00:00:59", HomeScreen.format_countdown(59) == "00:00:59")
	_check("countdown: negative clamps to 00:00:00", HomeScreen.format_countdown(-5) == "00:00:00")
	_check("countdown: 1s to midnight at 23:59:59",
		HomeScreen.seconds_until_next_daily({"hour": 23, "minute": 59, "second": 59}) == 1)
	_check("countdown: full day at 00:00:00",
		HomeScreen.seconds_until_next_daily({"hour": 0, "minute": 0, "second": 0}) == 86400)
	_check("countdown: half day at 12:00:00",
		HomeScreen.seconds_until_next_daily({"hour": 12, "minute": 0, "second": 0}) == 43200)

# ------------------------------------------------------------- tile row
func _test_tile_row() -> void:
	var home := _new_home()
	await _frames(3)
	# Daily claimable (last_daily_claim == ""): the tile says so.
	_check("tiles: Free Rewards tile exists", _find_tile_button(home, "Free Rewards") != null)
	_check("tiles: Free Coins tile exists", _find_tile_button(home, "Free Coins") != null)
	_check("tiles: Leaderboards tile exists", _find_tile_button(home, "Leaderboards") != null)
	_check("tiles: rewards value is the real daily bonus",
		(home._tile_value_labels["rewards"] as Label).text == "Collect now! +20000",
		(home._tile_value_labels["rewards"] as Label).text)
	_check("tiles: coins value is the real ladder tier + ads left",
		(home._tile_value_labels["coins"] as Label).text == "+15000 · 2 ads left",
		(home._tile_value_labels["coins"] as Label).text)
	_check("tiles: leader value is the real match-points total",
		(home._tile_value_labels["leader"] as Label).text == "Match Points: 42",
		(home._tile_value_labels["leader"] as Label).text)
	var seen := {"daily": false, "coins": false, "leader": false}
	home.watch_ad_daily.connect(func() -> void: seen["daily"] = true)
	home.watch_ad_coins.connect(func() -> void: seen["coins"] = true)
	home.nav_leaderboard.connect(func() -> void: seen["leader"] = true)
	var rb := _find_tile_button(home, "Free Rewards")
	if rb != null:
		rb.pressed.emit()
	_check("tiles: Free Rewards press emits watch_ad_daily", bool(seen["daily"]))
	var cb := _find_tile_button(home, "Free Coins")
	if cb != null:
		cb.pressed.emit()
	_check("tiles: Free Coins press emits watch_ad_coins", bool(seen["coins"]))
	var lb := _find_tile_button(home, "Leaderboards")
	if lb != null:
		lb.pressed.emit()
	_check("tiles: Leaderboards press emits nav_leaderboard", bool(seen["leader"]))
	# Daily already claimed today: the tile shows a REAL countdown,
	# never a fake "Collect now!".
	Save.last_daily_claim = Save.today_str()
	home.refresh()
	await _frames(2)
	var rewards_text := (home._tile_value_labels["rewards"] as Label).text
	_check("tiles: claimed daily shows a real countdown, not a reward",
		rewards_text.begins_with("Next in ") and rewards_text.length() == len("Next in 00:00:00"),
		rewards_text)
	# Ladder part-watched: the coins value names the ads left.
	Save.last_daily_claim = ""
	Save.ad_tier_progress = 1
	Save.ad_progress_tier = 0
	home.refresh()
	await _frames(2)
	_check("tiles: part-watched tier shows the ads left",
		(home._tile_value_labels["coins"] as Label).text == "+15000 · 1 ad left",
		(home._tile_value_labels["coins"] as Label).text)
	# Cap reached: the coins value says so.
	Save.ad_tier_progress = 0
	Save.ad_coins_today = Save.DAILY_AD_COIN_CAP
	home.refresh()
	await _frames(2)
	_check("tiles: capped ladder says Cap reached",
		(home._tile_value_labels["coins"] as Label).text == "Cap reached",
		(home._tile_value_labels["coins"] as Label).text)
	Save.ad_coins_today = 0
	_drop(home)
	await _frames(2)

# -------------------------------------------------------------- badges
func _test_badges() -> void:
	var home := _new_home()
	await _frames(3)
	# No invites: no badge, never a "0".
	_check("badges: Friends badge hidden at zero", not home._nav_friends_badge.visible)
	# Two pending invites: badge "2".
	Friends.incoming = [
		{"id": "inv1", "from_name": "A", "mode": "2p", "stake": 100, "status": "pending", "created_at": ""},
		{"id": "inv2", "from_name": "B", "mode": "2p", "stake": 100, "status": "pending", "created_at": ""},
	]
	home.refresh()
	await _frames(2)
	_check("badges: Friends badge shows the real pending count",
		home._nav_friends_badge.visible and home._nav_friends_badge.text == "2",
		home._nav_friends_badge.text)
	_check("badges: Friends label still names the count (pinned)",
		home._nav_friends_label.text == "Friends (2)", home._nav_friends_label.text)
	# An expired invite does not count (24 h expiry, no created_at
	# here means unparseable -> not expired; use a stale timestamp).
	Friends.incoming = [
		{"id": "inv1", "from_name": "A", "mode": "2p", "stake": 100, "status": "pending", "created_at": "2020-01-01T00:00:00"},
		{"id": "inv2", "from_name": "B", "mode": "2p", "stake": 100, "status": "pending", "created_at": ""},
	]
	home.refresh()
	await _frames(2)
	_check("badges: expired invite does not count",
		home._nav_friends_badge.visible and home._nav_friends_badge.text == "1",
		home._nav_friends_badge.text)
	Friends.incoming = []
	home.refresh()
	await _frames(2)
	# Events count: daily available (1) + chests ready (0 today).
	Save.last_daily_claim = ""
	home.refresh()
	await _frames(2)
	_check("badges: events count is 1 while the daily is available",
		HomeScreen.events_badge_count() == 1, str(HomeScreen.events_badge_count()))
	_check("badges: chests ready is 0 until the rewards work lands",
		HomeScreen.chests_ready_count() == 0, str(HomeScreen.chests_ready_count()))
	_check("badges: Free Rewards tile shows the events badge",
		home._tile_rewards_badge.visible and home._tile_rewards_badge.text == "1",
		home._tile_rewards_badge.text)
	Save.last_daily_claim = Save.today_str()
	home.refresh()
	await _frames(2)
	_check("badges: events count is 0 once the daily is claimed",
		HomeScreen.events_badge_count() == 0, str(HomeScreen.events_badge_count()))
	_check("badges: Free Rewards badge hides at zero", not home._tile_rewards_badge.visible)
	Save.last_daily_claim = ""
	_drop(home)
	await _frames(2)

# --------------------------------------------------------- daily "!"
func _test_daily_badge() -> void:
	var home := _new_home()
	await _frames(3)
	Save.last_daily_claim = ""
	home.refresh()
	await _frames(2)
	_check("daily!: badge shows while the daily is claimable",
		home._daily_badge.visible and home._daily_badge.text == "!" and home._daily_button.visible)
	Save.last_daily_claim = Save.today_str()
	home.refresh()
	await _frames(2)
	_check("daily!: badge hides once the daily is claimed",
		not home._daily_badge.visible and not home._daily_button.visible)
	Save.last_daily_claim = ""
	_drop(home)
	await _frames(2)

# ----------------------------------------------------------- sub-labels
func _test_sub_labels() -> void:
	var home := _new_home()
	await _frames(3)
	# ThreeDButton: empty sub_text by default.
	var plain := ThreeDButton.new()
	_check("sub: new ThreeDButton has no sub-label", plain.sub_text == "")
	plain.queue_free()
	var cases := {
		"Carrom": "1 vs 1 — online", "Freestyle": "Play with a bot",
		"Friends": "Invite & play", "2v2": "Doubles — online",
		"WORLD TOUR": "Press to play now", "SAME 2 PLAYER": "Same level only",
		"NEARBY": "Play nearby",
	}
	for main_text in cases.keys():
		var btn: Button = null
		for n in _all(home):
			if n is Button and (n as Button).text == main_text:
				btn = n as Button
				break
		_check("sub: %s button exists with main text only" % main_text, btn != null)
		if btn != null:
			_check("sub: %s carries its descriptor as sub_text" % main_text,
				String(btn.get("sub_text")) == String(cases[main_text]),
				String(btn.get("sub_text")))
			_check("sub: %s text has no baked second line" % main_text,
				not (btn as Button).text.contains("\n"), (btn as Button).text)
	# The mode buttons still emit their signals (sub_text changed
	# nothing about the press path).
	var seen := {"carrom": false}
	home.carrom_chosen.connect(func() -> void: seen["carrom"] = true)
	for n in _all(home):
		if n is Button and (n as Button).text == "Carrom":
			(n as Button).pressed.emit()
			break
	_check("sub: pressing Carrom still emits carrom_chosen", bool(seen["carrom"]))
	_drop(home)
	await _frames(2)

# -------------------------------------------------------------- profile
func _test_profile() -> void:
	var prof := ProfileScreen.new()
	add_child(prof)
	await _frames(3)
	_check("profile: rename is supported by the claim RPC", ProfileScreen.rename_supported())
	_check("profile: name label shows the real name",
		prof._name_label.text == "Test Player", prof._name_label.text)
	_check("profile: ID label names the player + a stable number",
		prof._id_label.text.begins_with("ID: Test Player_") and prof._id_label.text.length() == len("ID: Test Player_12345"),
		prof._id_label.text)
	_check("profile: ID number is stable for the same account id",
		ProfileScreen.profile_number("abc-12345-def") == ProfileScreen.profile_number("abc-12345-def"))
	_check("profile: rank label is the real rank",
		prof._rank_value_label.text == "Rookie", prof._rank_value_label.text)
	_check("profile: XP text is into-level over per-level",
		prof._xp_text_label.text == "200/500", prof._xp_text_label.text)
	_check("profile: star badge shows the real level",
		prof._level_star_label.text == "3", prof._level_star_label.text)
	var buttons: Array = []
	var labels: Array = []
	_collect_texts(prof, buttons, labels)
	var ljoined := " | ".join(labels)
	_check("profile: No Club row present", ljoined.contains("No Club"), ljoined)
	_check("profile: equipped striker card shows its real name",
		ljoined.contains("Golden Sun"), ljoined)
	_check("profile: equipped board card shows its real name",
		ljoined.contains("Classic Wood"), ljoined)
	_check("profile: striker stat bars present",
		ljoined.contains("Force") and ljoined.contains("Aim") and ljoined.contains("Time"), ljoined)
	_check("profile: Medals card is an honest empty state",
		ljoined.contains("No medals yet"), ljoined)
	_check("profile: Album Tokens card is an honest empty state",
		ljoined.contains("No album tokens yet"), ljoined)
	_check("profile: Total Winnings row present (0 until v9-match lands)",
		ljoined.contains("Total Winnings:"), ljoined)
	_check("profile: stats name the real games won",
		ljoined.contains("6 out of 10"), ljoined)
	_check("profile: stats name the real win rate",
		ljoined.contains("60%"), ljoined)
	_check("profile: stats name the real current streak",
		ljoined.contains("Current Win Streak:") and ljoined.contains("2"), ljoined)
	_check("profile: World Rank Record is an honest dash",
		ljoined.contains("World Rank Record:"), ljoined)
	_check("profile: no ads banner text anywhere",
		not ljoined.contains("Ads are Currently Active"), ljoined)
	_check("profile: no country flag anywhere",
		not ljoined.contains("Flag") and not ljoined.contains("Sri Lanka"), ljoined)
	# Pencil (card) -> rename request; empty-text buttons in tree
	# order on the Info tab: card pencil, striker pencil, board
	# pencil, back.
	var empty_btns := _empty_text_buttons(prof)
	_check("profile: four icon buttons (3 pencils + back)", empty_btns.size() == 4, str(empty_btns.size()))
	var seen := {"rename": false, "strikers": false, "boards": false, "closed": false}
	prof.rename_name_requested.connect(func() -> void: seen["rename"] = true)
	prof.open_strikers_requested.connect(func() -> void: seen["strikers"] = true)
	prof.open_boards_requested.connect(func() -> void: seen["boards"] = true)
	prof.closed.connect(func() -> void: seen["closed"] = true)
	if empty_btns.size() == 4:
		(empty_btns[0] as Button).pressed.emit()
		_check("profile: card pencil emits rename_name_requested", bool(seen["rename"]))
		(empty_btns[1] as Button).pressed.emit()
		_check("profile: striker pencil opens the strikers tab", bool(seen["strikers"]))
		(empty_btns[2] as Button).pressed.emit()
		_check("profile: board pencil opens the boards tab", bool(seen["boards"]))
	# Tabs: Avatars shows the equipped striker, Frames the board.
	var avatars_btn: Button = null
	var frames_btn: Button = null
	var info_btn: Button = null
	for n in _all(prof):
		if n is Button:
			match (n as Button).text:
				"Avatars":
					avatars_btn = n as Button
				"Frames":
					frames_btn = n as Button
				"Info":
					info_btn = n as Button
	if avatars_btn != null:
		avatars_btn.pressed.emit()
		await _frames(2)
		var labels2: Array = []
		var buttons2: Array = []
		_collect_texts(prof, buttons2, labels2)
		_check("profile: Avatars tab shows the equipped striker",
			" | ".join(labels2).contains("Golden Sun"), " | ".join(labels2))
	if frames_btn != null:
		frames_btn.pressed.emit()
		await _frames(2)
		var labels3: Array = []
		var buttons3: Array = []
		_collect_texts(prof, buttons3, labels3)
		_check("profile: Frames tab shows the equipped board",
			" | ".join(labels3).contains("Classic Wood"), " | ".join(labels3))
	if info_btn != null:
		info_btn.pressed.emit()
		await _frames(2)
	# Read-only fallback (dormant while rename is supported): the
	# view exists and names the player.
	prof._show_readonly_name_view()
	await _frames(2)
	var labels4: Array = []
	var buttons4: Array = []
	_collect_texts(prof, buttons4, labels4)
	_check("profile: read-only name view names the player",
		" | ".join(labels4).contains("YOUR NAME"), " | ".join(labels4))
	# Back arrow -> closed.
	empty_btns = _empty_text_buttons(prof)
	if empty_btns.size() >= 4:
		(empty_btns[3] as Button).pressed.emit()
	_check("profile: back arrow emits closed", bool(seen["closed"]))
	_drop(prof)
	await _frames(2)

# ------------------------------------------------------------ no fakes
func _test_no_fakes() -> void:
	var home := _new_home()
	await _frames(3)
	var buttons: Array = []
	var labels: Array = []
	_collect_texts(home, buttons, labels)
	var alljoined := " | ".join(buttons) + " || " + " | ".join(labels)
	# v10 shipped the REAL BMS Pass (banner below the tile row, opens
	# BmsPassScreen — reality proved in v10_tourpass: the banner emits
	# pass_requested). So the v9 "nowhere" check is stale: assert the
	# banner is present instead of absent.
	_check("fakes: BMS Pass banner is present (real v10 feature)",
		alljoined.contains("BMS PASS"), alljoined)
	_check("fakes: no level-gated mode anywhere",
		not alljoined.contains("Locked: Lvl") and not alljoined.contains("Reach level"), alljoined)
	# v10.4: gems are a REAL currency now (user 2026-12-05, like the
	# reference video) — the pin flips: the gem pill must show the
	# real Save.gems balance, never an invented number.
	_check("fakes: gem pill shows the real Save.gems balance",
		home._gems_label.text == home._fmt(Save.gems), home._gems_label.text)
	_check("fakes: no chest slots anywhere", not alljoined.contains("CHEST"), alljoined)
	var prof := ProfileScreen.new()
	add_child(prof)
	await _frames(2)
	var buttons2: Array = []
	var labels2: Array = []
	_collect_texts(prof, buttons2, labels2)
	var pjoined := " | ".join(buttons2) + " || " + " | ".join(labels2)
	_check("fakes: profile has no BMS Pass either",
		not pjoined.contains("BMS PASS") and not pjoined.contains("BMS Pass"), pjoined)
	_drop(prof)
	_drop(home)
	await _frames(2)

# -------------------------------------------------------------- the art
func _test_art() -> void:
	var img := Image.load_from_file("res://art/bg_home_user.jpg")
	_check("art: the rebuilt background loads", img != null)
	if img == null:
		return
	_check("art: the rebuilt background is 720x1600", img.get_size() == Vector2i(720, 1600), str(img.get_size()))
	# Luminance stddev (sampled every 4th pixel) in the old smear
	# zones — the v8.5 clone measured ~2-4 here (flat orange /
	# dark smear); the procedural planks measure 13-15.
	_check("art: left tile zone has real wood grain (no dark smear)",
		_zone_stddev(img, 0, 190, 110, 560) > 10.0,
		str(_zone_stddev(img, 0, 190, 110, 560)))
	_check("art: right tile zone has real wood grain (no flat patch)",
		_zone_stddev(img, 610, 190, 720, 510) > 10.0,
		str(_zone_stddev(img, 610, 190, 720, 510)))
	_check("art: mid region has real wood grain (no vertical smear)",
		_zone_stddev(img, 100, 470, 620, 900) > 10.0,
		str(_zone_stddev(img, 100, 470, 620, 900)))
	_check("art: button band has real wood grain",
		_zone_stddev(img, 20, 545, 700, 1020) > 10.0,
		str(_zone_stddev(img, 20, 545, 700, 1020)))
	# NEON (2026-12-03): the lounge is a real room — its dark navy
	# and purple walls are flat (stddev < 4) and that is FINE; the
	# brightest flat block is only ~52 luminance (dark purple wall).
	# The v8.5 smear problem was flat BRIGHT orange patches (lum
	# ~140+). So: no flat block may be bright.
	var flat_bright := 0.0
	for by in range(450, 1600, 32):
		for bx in range(0, 720, 32):
			var s := _zone_stddev(img, bx, by, mini(bx + 32, 720), mini(by + 32, 1600))
			if s < 4.0:
				var m := _zone_mean(img, bx, by, mini(bx + 32, 720), mini(by + 32, 1600))
				flat_bright = maxf(flat_bright, 0.299 * m.x + 0.587 * m.y + 0.114 * m.z)
	_check("art: no flat bright block below the board (flat blocks are dark wall, brightest ~52)",
		flat_bright < 100.0, str(flat_bright))
	# NEON: the crown + BMS gold live in the real logo node
	# (art/logo_neon.png), not baked into the background — so the
	# gold is read off the logo image.
	var logo_img := Image.load_from_file("res://art/logo_neon.png")
	if logo_img != null:
		var gold := 0
		for y in range(0, 728, 2):
			for x in range(0, 790, 2):
				var c := logo_img.get_pixel(x, y)
				if c.r > 0.7 and c.g > 0.43 and c.b < 0.55:
					gold += 1
		_check("art: crown gold is still crisp (logo art)", gold > 1000, str(gold))
	else:
		_check("art: neon logo image loads", false)
	# NEON: the board table is dark wood in the lounge — warm brown
	# (r > g > b), not the old bright tan. The zone is the table top
	# behind the logo.
	var board := _zone_mean(img, 250, 200, 470, 300)
	_check("art: board table is warm brown wood", board.x > 100.0 and board.x > board.y and board.y > board.z, str(board))
	# No baked side tile survives: the left/right tile zones hold
	# no saturated purple or blue tile colour.
	_check("art: no baked purple tile survives on the left",
		_zone_mean(img, 20, 340, 100, 410).z < 110.0,
		str(_zone_mean(img, 20, 340, 100, 410)))
	_check("art: no baked blue tile survives on the right",
		_zone_mean(img, 620, 340, 700, 410).z < 110.0,
		str(_zone_mean(img, 620, 340, 700, 410)))

## Luminance stddev over a rect, sampled every 4th pixel.
func _zone_stddev(img: Image, x0: int, y0: int, x1: int, y1: int) -> float:
	var n := 0
	var mean := 0.0
	var m2 := 0.0
	for y in range(y0, y1, 4):
		for x in range(x0, x1, 4):
			var c := img.get_pixel(x, y)
			var lum := 0.299 * c.r + 0.587 * c.g + 0.114 * c.b
			n += 1
			var d := lum - mean
			mean += d / n
			m2 += d * (lum - mean)
	return sqrt(m2 / maxi(1, n - 1)) * 255.0

## Mean RGB (0-255) over a rect, sampled every 4th pixel.
func _zone_mean(img: Image, x0: int, y0: int, x1: int, y1: int) -> Vector3:
	var n := 0
	var acc := Vector3.ZERO
	for y in range(y0, y1, 4):
		for x in range(x0, x1, 4):
			var c := img.get_pixel(x, y)
			acc += Vector3(c.r, c.g, c.b)
			n += 1
	acc /= maxi(1, n)
	return acc * 255.0
