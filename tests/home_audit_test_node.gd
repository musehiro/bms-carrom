extends Node

## Home audit test (v8, user 2026-12-01: "fix everything on the home
## page properly, the way it should work"). Goes through EVERY
## home-screen element and checks it does what it claims — top bar,
## hero tiles, five mode buttons, second-row pills, bottom nav,
## logo board, banners, ladder, invite box, shop tabs, and the
## Main-level leaderboard fallback toast. Run headless:
## godot --headless --path . res://tests/home_audit_test.tscn
## Exit 0 = all pass, 1 = any fail.
##
## NOTE on headless font metrics: the headless TextServer measures
## Baloo 2 with ~1.85x inflated line heights (get_height(24) = 72
## headless vs 39 on a real display / the font file's true 38.4), so
## ABSOLUTE viewport-fit assertions cannot run here — the home is
## 1706 px tall headless but fits its 720x1280 design viewport on a
## real display (verified under Xvfb: baseline banner ends at 1266).
## This suite therefore asserts structure + behaviour + scroll
## reachability, never absolute headless positions.

var _passed := 0
var _failed := 0
var _done := false
var _wait := 0.0

var _orig_name := ""
var _orig_coins := 0
var _orig_xp := 0
var _orig_gmail := ""
var _orig_verified := false
var _orig_configured := false
var _orig_sound := true
var _orig_daily_streak := 0
var _orig_last_daily := ""
var _orig_ad_count := 0
var _orig_ad_coins := 0
var _orig_ad_progress := 0
var _orig_ad_progress_tier := 0
var _orig_ad_date := ""
var _orig_aim_until := 0
var _orig_aim_ads := 0
var _orig_incoming: Array = []
var _orig_outgoing: Array = []

func _ready() -> void:
	_orig_name = Save.player_name
	_orig_coins = Save.coins
	_orig_xp = Save.xp
	_orig_gmail = Save.account_gmail
	_orig_verified = Save.account_verified
	_orig_configured = Supabase.configured
	_orig_sound = Save.sound_on
	_orig_daily_streak = Save.daily_streak
	_orig_last_daily = Save.last_daily_claim
	_orig_ad_count = Save.ad_count_today
	_orig_ad_coins = Save.ad_coins_today
	_orig_ad_progress = Save.ad_tier_progress
	_orig_ad_progress_tier = Save.ad_progress_tier
	_orig_ad_date = Save.ad_date
	_orig_aim_until = Save.aim_assist_until
	_orig_aim_ads = Save.aim_assist_ads_progress
	_orig_incoming = Friends.incoming.duplicate()
	_orig_outgoing = Friends.outgoing.duplicate()
	_baseline_save()
	_run()

func _process(delta: float) -> void:
	if _done:
		return
	_wait += delta
	if _wait > 60.0:
		print("[HomeAuditTest] TIMEOUT")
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
	_restore()
	print("=== %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)

func _baseline_save() -> void:
	Save.player_name = "Test Player"
	Save.coins = 5432
	Save.xp = 1200
	Save.account_gmail = ""
	Save.account_verified = false
	Supabase.configured = false
	Save.sound_on = true
	Save.daily_streak = 0
	Save.last_daily_claim = ""
	Save.ad_count_today = 0
	Save.ad_coins_today = 0
	Save.ad_tier_progress = 0
	Save.ad_progress_tier = 0
	Save.ad_date = ""
	Save.aim_assist_until = 0
	Save.aim_assist_ads_progress = 0
	Friends.incoming = []
	Friends.outgoing = []

func _restore() -> void:
	Save.player_name = _orig_name
	Save.coins = _orig_coins
	Save.xp = _orig_xp
	Save.account_gmail = _orig_gmail
	Save.account_verified = _orig_verified
	Supabase.configured = _orig_configured
	Save.sound_on = _orig_sound
	Save.daily_streak = _orig_daily_streak
	Save.last_daily_claim = _orig_last_daily
	Save.ad_count_today = _orig_ad_count
	Save.ad_coins_today = _orig_ad_coins
	Save.ad_tier_progress = _orig_ad_progress
	Save.ad_progress_tier = _orig_ad_progress_tier
	Save.ad_date = _orig_ad_date
	Save.aim_assist_until = _orig_aim_until
	Save.aim_assist_ads_progress = _orig_aim_ads
	Friends.incoming = _orig_incoming
	Friends.outgoing = _orig_outgoing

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

func _find_button(node: Node, needle: String) -> Button:
	for n in node.get_children():
		if n is Button and String((n as Button).text).contains(needle):
			return n as Button
		var found := _find_button(n, needle)
		if found != null:
			return found
	return null

## Exact-text match (needed where a needle is a prefix of another
## button: "VERIFY" vs "VERIFY GMAIL", "4P" vs "4P ✓").
func _find_button_exact(node: Node, exact: String) -> Button:
	for n in node.get_children():
		if n is Button and String((n as Button).text) == exact:
			return n as Button
		var found := _find_button_exact(n, exact)
		if found != null:
			return found
	return null

func _find_label(node: Node, text: String) -> Label:
	for n in _all(node):
		if n is Label and (n as Label).text == text:
			return n as Label
	return null

func _find_nav_button(node: Node, label: String) -> Button:
	for n in node.get_children():
		if n is Button:
			for c in _all(n):
				if c is Label and (c as Label).text == label:
					return n as Button
		var found := _find_nav_button(n, label)
		if found != null:
			return found
	return null

func _find_icon_button(node: Node, kind: String) -> Button:
	for n in node.get_children():
		if n is PlayIcon and (n as PlayIcon).kind == kind:
			var p := n.get_parent()
			if p is Button:
				return p as Button
		var found := _find_icon_button(n, kind)
		if found != null:
			return found
	return null

func _new_home() -> HomeScreen:
	_baseline_save()
	var home := HomeScreen.new()
	add_child(home)
	return home

func _drop_home(home: HomeScreen) -> void:
	home.queue_free()

func _run() -> void:
	await _frames(2)
	await _test_top_bar()
	await _test_hero_tiles()
	await _test_coins_display()
	await _test_banners()
	await _test_ladder_xp_version()
	await _test_mode_and_nav_signals()
	await _test_invite_box()
	await _test_shop_tabs()
	await _test_button_heights()
	await _test_scroll_reachability()
	await _test_logo_board()
	await _test_leaderboard_toast()
	_finish()

# ------------------------------------------------------------ top bar
func _test_top_bar() -> void:
	var home := _new_home()
	await _frames(3)
	var buttons: Array = []
	var labels: Array = []
	_collect_texts(home, buttons, labels)
	var ljoined := " | ".join(labels)
	_check("audit top: name label shows the player name", ljoined.contains("Test Player"), ljoined)
	_check("audit top: coins label shows the balance", ljoined.contains("5,432"), ljoined)
	_check("audit top: level label shows the real level", ljoined.contains("Lv 3"), ljoined)
	_check("audit top: avatar shows the first letter of the name",
		_find_label(home, "T") != null)
	_check("audit top: level star shows the level number",
		_find_label(home, "3") != null)
	# Coins "+" opens the shop.
	var seen := {"shop": false}
	home.open_shop.connect(func() -> void: seen["shop"] = true)
	var plus := _find_button(home, "+")
	_check("audit top: coins + button exists", plus != null)
	if plus != null:
		plus.pressed.emit()
	_check("audit top: coins + emits open_shop", bool(seen["shop"]))
	# Settings gear: opens the popup; SOUND toggles; HOW TO /
	# ACHIEVEMENTS emit; the X closes the popup.
	var gear := _find_icon_button(home, "gear")
	_check("audit top: settings gear exists", gear != null)
	if gear != null:
		gear.pressed.emit()
		await _frames(2)
		var b2: Array = []
		var l2: Array = []
		_collect_texts(home, b2, l2)
		_check("audit top: gear opens SETTINGS", " | ".join(l2).contains("SETTINGS"), " | ".join(l2))
		var sound_btn := _find_button(home, "SOUND")
		_check("audit top: settings has a SOUND toggle", sound_btn != null)
		if sound_btn != null:
			var before := Save.sound_on
			sound_btn.pressed.emit()
			_check("audit top: SOUND toggle flips the saved setting", Save.sound_on != before)
			_check("audit top: SOUND toggle relabels itself",
				(sound_btn.text == "SOUND: OFF") == before, sound_btn.text)
		var howto_seen := {"fired": false}
		home.open_howto.connect(func() -> void: howto_seen["fired"] = true)
		var howto_btn := _find_button(home, "HOW TO PLAY")
		if howto_btn != null:
			howto_btn.pressed.emit()
			_check("audit top: settings HOW TO PLAY emits open_howto", bool(howto_seen["fired"]))
		else:
			_check("audit top: settings HOW TO PLAY button exists", false)
		var ach_seen := {"fired": false}
		home.achievements_chosen.connect(func() -> void: ach_seen["fired"] = true)
		# The HOW TO press closed the popup; reopen for achievements.
		gear.pressed.emit()
		await _frames(2)
		var ach_btn := _find_button(home, "ACHIEVEMENTS")
		if ach_btn != null:
			ach_btn.pressed.emit()
			_check("audit top: settings ACHIEVEMENTS emits achievements_chosen", bool(ach_seen["fired"]))
		else:
			_check("audit top: settings ACHIEVEMENTS button exists", false)
	_drop_home(home)
	await _frames(2)

# ---------------------------------------------------------- hero tiles
func _test_hero_tiles() -> void:
	var home := _new_home()
	await _frames(3)
	# Daily bonus tile: visible while claimable, names the amount.
	_check("audit hero: daily tile visible while claimable", home._daily_button.visible)
	_check("audit hero: daily label names the bonus",
		home._daily_label.text.contains("DAILY +%d" % Save.daily_bonus_amount()), home._daily_label.text)
	var seen := {"daily": false, "coins": false, "aim": false, "howto": false}
	home.watch_ad_daily.connect(func() -> void: seen["daily"] = true)
	home.watch_ad_coins.connect(func() -> void: seen["coins"] = true)
	home.open_aim_assist.connect(func() -> void: seen["aim"] = true)
	home.open_howto.connect(func() -> void: seen["howto"] = true)
	home._daily_button.pressed.emit()
	_check("audit hero: daily tile emits watch_ad_daily", bool(seen["daily"]))
	# Free-coins tile: states the deal (amount + ads), not just a name.
	_check("audit hero: free-coins label states amount and ads",
		home._free_coins_label.text.contains("FREE COINS") and home._free_coins_label.text.contains("+%d" % Save.ad_claim_amount()),
		home._free_coins_label.text)
	home._free_coins_button.pressed.emit()
	_check("audit hero: free-coins tile emits watch_ad_coins", bool(seen["coins"]))
	# Aim-assist tile: idle caption, emits on press.
	_check("audit hero: aim tile says AIM-ASSIST while idle", home._assist_label.text == "AIM-ASSIST", home._assist_label.text)
	home._assist_button.pressed.emit()
	_check("audit hero: aim tile emits open_aim_assist", bool(seen["aim"]))
	# How-to tile: caption + press.
	var howto_tile := _find_icon_button(home, "help")
	_check("audit hero: how-to tile exists", howto_tile != null)
	if howto_tile != null:
		howto_tile.pressed.emit()
		_check("audit hero: how-to tile emits open_howto", bool(seen["howto"]))
	# Ad cap: the free-coins tile disables and says so (never a dead tap).
	Save.ad_coins_today = Save.DAILY_AD_COIN_CAP
	home.refresh()
	await _frames(2)
	_check("audit hero: free-coins tile disables at the daily cap", home._free_coins_button.disabled)
	_check("audit hero: free-coins label says the cap is reached",
		home._free_coins_label.text.contains("cap reached"), home._free_coins_label.text)
	_drop_home(home)
	await _frames(2)

# ------------------------------------------------------- coins display
func _test_coins_display() -> void:
	var home := _new_home()
	await _frames(3)
	# The coins label must track the saved balance through refresh(),
	# formatted with thousands separators — never a stale number.
	Save.coins = 1234567
	home.refresh()
	_check("audit coins: label matches a large saved balance",
		home._coins_label.text == "1,234,567", home._coins_label.text)
	Save.coins = 0
	home.refresh()
	_check("audit coins: label shows 0 at zero balance", home._coins_label.text == "0", home._coins_label.text)
	Save.coins = 999
	home.refresh()
	_check("audit coins: label matches a small saved balance", home._coins_label.text == "999", home._coins_label.text)
	_drop_home(home)
	await _frames(2)

# ------------------------------------------------------------- banners
func _test_banners() -> void:
	# Out-of-coins banner: visible at zero, both buttons emit.
	var home := _new_home()
	Save.coins = 0
	home.refresh()
	await _frames(2)
	_check("audit banner: OUT OF COINS shows at zero coins", home._out_box.visible)
	var seen := {"ad": false, "bot": false}
	home.watch_ad_coins.connect(func() -> void: seen["ad"] = true)
	home.play_broke_bot.connect(func() -> void: seen["bot"] = true)
	var ad_btn := _find_button(home, "WATCH AD")
	if ad_btn != null:
		ad_btn.pressed.emit()
		_check("audit banner: WATCH AD emits watch_ad_coins", bool(seen["ad"]))
	else:
		_check("audit banner: WATCH AD button exists", false)
	var bot_btn := _find_button(home, "PLAY vs BOT")
	if bot_btn != null:
		bot_btn.pressed.emit()
		_check("audit banner: PLAY vs BOT emits play_broke_bot", bool(seen["bot"]))
	else:
		_check("audit banner: PLAY vs BOT button exists", false)
	_drop_home(home)
	await _frames(2)
	# Verify-Gmail banner: visible for an unverified account, and the
	# popup opens with a code field + SEND CODE + VERIFY.
	home = _new_home()
	Supabase.configured = true
	Save.account_gmail = "probe@example.com"
	Save.account_verified = false
	Save.coins = 5432
	home.refresh()
	await _frames(2)
	_check("audit banner: VERIFY GMAIL shows for an unverified account", home._verify_box.visible)
	var vbtn := _find_button(home, "VERIFY GMAIL")
	_check("audit banner: VERIFY GMAIL button exists", vbtn != null)
	if vbtn != null:
		vbtn.pressed.emit()
		await _frames(2)
		var found_code := false
		var found_send := false
		var found_verify := false
		for n in _all(home):
			if n is LineEdit and (n as LineEdit).placeholder_text == "6-digit code":
				found_code = true
			if n is Button and (n as Button).text == "SEND CODE":
				found_send = true
			if n is Button and (n as Button).text == "VERIFY":
				found_verify = true
		_check("audit banner: verify popup has the 6-digit code field", found_code)
		_check("audit banner: verify popup has SEND CODE", found_send)
		_check("audit banner: verify popup has VERIFY", found_verify)
	# Verified account: the banner goes away.
	Save.account_verified = true
	home.refresh()
	await _frames(2)
	_check("audit banner: VERIFY GMAIL hides once verified", not home._verify_box.visible)
	_drop_home(home)
	await _frames(2)

# ------------------------------------------------ ladder / xp / version
func _test_ladder_xp_version() -> void:
	var home := _new_home()
	await _frames(3)
	var buttons: Array = []
	var labels: Array = []
	_collect_texts(home, buttons, labels)
	var ljoined := " | ".join(labels)
	_check("audit ladder: strip names the ad ladder", ljoined.contains("AD LADDER"), ljoined)
	_check("audit ladder: tier amounts shown",
		ljoined.contains("+150") and ljoined.contains("+200") and ljoined.contains("+400"), ljoined)
	_check("audit ladder: today's progress shown",
		ljoined.contains("Today") and ljoined.contains("/ 2500"), ljoined)
	_check("audit xp: bar value is the XP into the level (1200 -> 200)",
		int(home._xp_bar.value) == 200, str(home._xp_bar.value))
	_check("audit xp: bar max is XP per level", int(home._xp_bar.max_value) == Save.XP_PER_LEVEL)
	_check("audit version: footer shows the app version",
		ljoined.contains("BMS Carrom " + HomeScreen.APP_VERSION), ljoined)
	_check("audit version: SIGN OUT present", " | ".join(buttons).contains("SIGN OUT"))
	_drop_home(home)
	await _frames(2)

# ------------------------------------------- mode buttons + bottom nav
func _test_mode_and_nav_signals() -> void:
	var home := _new_home()
	await _frames(3)
	var seen := {"carrom": false, "freestyle": false, "friends": false,
		"doubles": false, "arena": false, "same2p": false, "nearby": false}
	home.carrom_chosen.connect(func() -> void: seen["carrom"] = true)
	home.freestyle_chosen.connect(func() -> void: seen["freestyle"] = true)
	home.friends_chosen.connect(func() -> void: seen["friends"] = true)
	home.doubles_chosen.connect(func() -> void: seen["doubles"] = true)
	home.arena_chosen.connect(func() -> void: seen["arena"] = true)
	home.same_level_chosen.connect(func() -> void: seen["same2p"] = true)
	home.nearby_chosen.connect(func() -> void: seen["nearby"] = true)
	var press_map := {"Carrom": "carrom", "Freestyle": "freestyle",
		"Friends": "friends", "2v2": "doubles", "WORLD TOUR": "arena",
		"SAME 2 PLAYER": "same2p", "NEARBY": "nearby"}
	for needle in press_map.keys():
		var btn := _find_button(home, needle)
		_check("audit mode: %s button exists" % needle, btn != null)
		if btn != null:
			btn.pressed.emit()
	for key in seen.keys():
		_check("audit mode: pressing %s emits its signal" % key, bool(seen[key]))
	# Mode map: every flow id is reachable, unknown maps to empty.
	_check("audit mode: map carrom -> 2p", home.mode_flow("carrom") == "2p")
	_check("audit mode: map freestyle -> bot", home.mode_flow("freestyle") == "bot")
	_check("audit mode: map friends -> friends", home.mode_flow("friends") == "friends")
	_check("audit mode: map doubles -> 4p", home.mode_flow("doubles") == "4p")
	_check("audit mode: map arena -> tour", home.mode_flow("arena") == "tour")
	_check("audit mode: map same2p -> same2p", home.mode_flow("same2p") == "same2p")
	_check("audit mode: map nearby -> nearby", home.mode_flow("nearby") == "nearby")
	# Bottom nav: all five tabs emit.
	var nav_seen := {"friends": false, "leaderboard": false, "home": false,
		"equipment": false, "store": false}
	home.nav_friends.connect(func() -> void: nav_seen["friends"] = true)
	home.nav_leaderboard.connect(func() -> void: nav_seen["leaderboard"] = true)
	home.nav_home.connect(func() -> void: nav_seen["home"] = true)
	home.nav_equipment.connect(func() -> void: nav_seen["equipment"] = true)
	home.nav_store.connect(func() -> void: nav_seen["store"] = true)
	for tab in ["Friends", "Leaderboard", "Home", "Equipment", "Store"]:
		var btn := _find_nav_button(home, tab)
		_check("audit nav: %s tab exists" % tab, btn != null)
		if btn != null:
			btn.pressed.emit()
	for key in nav_seen.keys():
		_check("audit nav: tapping %s emits its signal" % key, bool(nav_seen[key]))
	# Friends tab carries the pending-invite count; expired invites
	# do not count.
	Friends.incoming = [{"from_name": "Asha", "mode": "2p", "stake": 100}]
	home.refresh()
	_check("audit nav: Friends tab shows the pending count",
		home._nav_friends_label.text == "Friends (1)", home._nav_friends_label.text)
	var old := Time.get_datetime_string_from_unix_time(
		Time.get_unix_time_from_system() - 2 * 86400, false)
	Friends.incoming = [{"from_name": "Old", "mode": "2p", "stake": 100, "created_at": old}]
	home.refresh()
	_check("audit nav: expired invites do not count",
		home._nav_friends_label.text == "Friends", home._nav_friends_label.text)
	_drop_home(home)
	await _frames(2)

# ---------------------------------------------------------- invite box
func _test_invite_box() -> void:
	var home := _new_home()
	await _frames(3)
	_check("audit invite: box starts closed", home._invite_panel == null)
	home.open_invite_box()
	await _frames(2)
	_check("audit invite: open_invite_box shows the panel", home._invite_panel != null)
	_check("audit invite: panel says INVITE BOX",
		_find_label(home, "✉  INVITE BOX") != null)
	# Search with too few letters: the box must SAY why nothing
	# happened (never a silent dead tap).
	home._search_edit.text = "x"
	var search_btn := _find_button(home, "SEARCH")
	_check("audit invite: SEARCH button exists", search_btn != null)
	if search_btn != null:
		search_btn.pressed.emit()
		await _frames(3)
		var err_found := false
		for n in _all(home):
			if n is Label and (n as Label).text.contains("at least 2 letters"):
				err_found = true
		_check("audit invite: short search shows its error in the box", err_found)
	# Close via the X button in the panel's own top row.
	var x_btn: Button = null
	if home._invite_panel != null:
		for n in _all(home._invite_panel):
			if n is Button and (n as Button).text == "✕":
				x_btn = n as Button
				break
	_check("audit invite: panel has a close X", x_btn != null)
	if x_btn != null:
		x_btn.pressed.emit()
		await _frames(2)
		_check("audit invite: X closes the panel", home._invite_panel == null)
	# 4-player pick guard: 2 picks disable SEND and say so; 3 enable it.
	home._search_results = [
		{"id": "p1", "display_name": "Asha", "level": 3},
		{"id": "p2", "display_name": "Ben", "level": 4},
		{"id": "p3", "display_name": "Cara", "level": 5},
	]
	home.open_invite_box()
	await _frames(2)
	var pick_count := 0
	for i in range(2):
		var pick_btn: Button = null
		for n in _all(home._invite_panel):
			if n is Button and (n as Button).text == "4P":
				pick_btn = n as Button
				break
		if pick_btn == null:
			break
		pick_btn.pressed.emit()
		await _frames(2)
		pick_count += 1
	_check("audit invite: picked 2 friends", pick_count == 2, str(pick_count))
	var send2 := _find_button(home, "PICK 1 MORE FRIEND")
	_check("audit invite: 2 picks disable SEND with guidance", send2 != null and send2.disabled)
	var pick3: Button = null
	for n in _all(home._invite_panel):
		if n is Button and (n as Button).text == "4P":
			pick3 = n as Button
			break
	if pick3 != null:
		pick3.pressed.emit()
		await _frames(2)
	var send3 := _find_button(home, "SEND 4-PLAYER INVITE (3)")
	_check("audit invite: 3 picks enable SEND 4-PLAYER INVITE (3)",
		send3 != null and not send3.disabled)
	_drop_home(home)
	await _frames(2)

# ------------------------------------------------------------ shop tabs
func _test_shop_tabs() -> void:
	# Store must land on STRIKERS (not just open the shop): the tab
	# indicator has to match the tab shown.
	var shop := ShopScreen.new()
	shop.start_tab = "strikers"
	add_child(shop)
	await _frames(3)
	_check("audit shop: start_tab strikers opens the strikers tab", shop._tab == "strikers", shop._tab)
	var first := ""
	for n in _all(shop):
		if n is Label and (n as Label).get_theme_font_size("font_size") == 26:
			first = (n as Label).text
			break
	_check("audit shop: strikers tab lists strikers first (Golden Sun)",
		first == "Golden Sun", first)
	var b_tab: Button = null
	var s_tab: Button = null
	for n in _all(shop):
		if n is Button and (n as Button).text == "BOARDS":
			b_tab = n as Button
		if n is Button and (n as Button).text == "STRIKERS":
			s_tab = n as Button
	_check("audit shop: both tab buttons exist", b_tab != null and s_tab != null)
	if b_tab != null and s_tab != null:
		var gold_top: Color = UiKit.TILE_GOLD["top"]
		_check("audit shop: STRIKERS tab reads active (gold) on the strikers tab",
			(s_tab.get("top_color") as Color).is_equal_approx(gold_top), str(s_tab.get("top_color")))
		_check("audit shop: BOARDS tab reads inactive on the strikers tab",
			not (b_tab.get("top_color") as Color).is_equal_approx(gold_top), str(b_tab.get("top_color")))
	shop.queue_free()
	await _frames(2)
	var shop2 := ShopScreen.new()
	shop2.start_tab = "boards"
	add_child(shop2)
	await _frames(3)
	var b2: Button = null
	var s2: Button = null
	for n in _all(shop2):
		if n is Button and (n as Button).text == "BOARDS":
			b2 = n as Button
		if n is Button and (n as Button).text == "STRIKERS":
			s2 = n as Button
	if b2 != null and s2 != null:
		var gold_top2: Color = UiKit.TILE_GOLD["top"]
		_check("audit shop: BOARDS tab reads active (gold) on the boards tab",
			(b2.get("top_color") as Color).is_equal_approx(gold_top2), str(b2.get("top_color")))
		_check("audit shop: STRIKERS tab reads inactive on the boards tab",
			not (s2.get("top_color") as Color).is_equal_approx(gold_top2), str(s2.get("top_color")))
	shop2.queue_free()
	await _frames(2)

# ------------------------------------------------------ button heights
## ThreeDButton._get_minimum_size is dead code for layout (Button's
## C++ minimum wins), so buttons without an explicit height render at
## the native one-line height — 36 px on a real display, half the
## intended chunky height (font*2+24). Home popups and banners must
## carry their intended height explicitly.
func _test_button_heights() -> void:
	var home := _new_home()
	Supabase.configured = true
	Save.account_gmail = "probe@example.com"
	Save.account_verified = false
	Save.coins = 0
	home.refresh()
	await _frames(3)
	# Banner buttons (verify + out-of-coins).
	var vbtn := _find_button(home, "VERIFY GMAIL")
	_check("audit height: VERIFY GMAIL banner button is chunky (68)",
		vbtn != null and int(vbtn.custom_minimum_size.y) == 68,
		str(vbtn.custom_minimum_size) if vbtn != null else "missing")
	var wbtn := _find_button(home, "WATCH AD")
	_check("audit height: WATCH AD banner button is chunky (68)",
		wbtn != null and int(wbtn.custom_minimum_size.y) == 68,
		str(wbtn.custom_minimum_size) if wbtn != null else "missing")
	var bbtn := _find_button(home, "PLAY vs BOT")
	_check("audit height: PLAY vs BOT banner button is chunky (68)",
		bbtn != null and int(bbtn.custom_minimum_size.y) == 68,
		str(bbtn.custom_minimum_size) if bbtn != null else "missing")
	# Settings popup buttons.
	var gear := _find_icon_button(home, "gear")
	if gear != null:
		gear.pressed.emit()
		await _frames(2)
		for pair in [["SOUND", 68], ["HOW TO PLAY", 68], ["ACHIEVEMENTS", 68]]:
			var b := _find_button(home, String(pair[0]))
			_check("audit height: settings %s is chunky (%d)" % [String(pair[0]), int(pair[1])],
				b != null and int(b.custom_minimum_size.y) == int(pair[1]),
				str(b.custom_minimum_size) if b != null else "missing")
	# Verify popup buttons.
	var vbtn2 := _find_button(home, "VERIFY GMAIL")
	if vbtn2 != null:
		vbtn2.pressed.emit()
		await _frames(2)
		var send := _find_button(home, "SEND CODE")
		_check("audit height: SEND CODE is chunky (68)",
			send != null and int(send.custom_minimum_size.y) == 68,
			str(send.custom_minimum_size) if send != null else "missing")
		var ver := _find_button_exact(home, "VERIFY")
		_check("audit height: VERIFY is chunky (72)",
			ver != null and int(ver.custom_minimum_size.y) == 72,
			str(ver.custom_minimum_size) if ver != null else "missing")
	_drop_home(home)
	await _frames(2)

# ------------------------------------------------ scroll reachability
func _test_scroll_reachability() -> void:
	var home := _new_home()
	await _frames(3)
	var scroll: ScrollContainer = null
	for c in home.get_children():
		if c is ScrollContainer:
			scroll = c as ScrollContainer
	_check("audit scroll: home content scrolls vertically", scroll != null)
	if scroll == null:
		_drop_home(home)
		return
	_check("audit scroll: no horizontal scrolling",
		scroll.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED)
	# Both banners at once (unverified + broke): the worst case — the
	# nav must be reachable by scrolling to the bottom.
	Supabase.configured = true
	Save.account_gmail = "probe@example.com"
	Save.account_verified = false
	Save.coins = 0
	home.refresh()
	await _frames(3)
	var vp_h := get_viewport().get_visible_rect().size.y
	var nav := _find_nav_button(home, "Home")
	_check("audit scroll: nav tab exists in the both-banners state", nav != null)
	if nav != null:
		var bar := scroll.get_v_scroll_bar()
		scroll.scroll_vertical = int(bar.max_value)
		await _frames(3)
		var r := nav.get_global_rect()
		_check("audit scroll: nav fully in view after scrolling to the bottom (both banners)",
			r.position.y >= 0.0 and r.end.y <= vp_h + 1.0, str(r))
		var banner := _find_label(home, "Sponsored")
		if banner != null:
			var slot := banner.get_parent().get_parent() as Control
			var br := slot.get_global_rect()
			_check("audit scroll: banner-ad slot fully in view after scrolling (both banners)",
				br.position.y >= 0.0 and br.end.y <= vp_h + 1.0, str(br))
		scroll.scroll_vertical = 0
		await _frames(2)
	_drop_home(home)
	await _frames(2)

# ---------------------------------------------------------- logo board
# v8.5: the board + logo are the user's baked art (art/bg_home_user.jpg)
# — the code-drawn board/logo are gone from the home, so this section
# proves the baked art (its pixels, its place, no doubling) instead of
# the code-drawn nodes. The PlayLogo readability constant stays pinned
# (the class is still drawn by the play menu).
func _test_logo_board() -> void:
	var home := _new_home()
	await _frames(3)
	var board: Control = null
	var logo: PlayLogo = null
	var art: TextureRect = null
	var spacer: Control = null
	for n in _all(home):
		if n is Control and n.has_method("board_rect") and n.has_method("board_rect_for"):
			board = n as Control
		if n is PlayLogo:
			logo = n as PlayLogo
		if n is TextureRect and n.name == "HomeArt":
			art = n as TextureRect
		if n is Control and n.get_parent() is CenterContainer and (n as Control).custom_minimum_size.is_equal_approx(Vector2(506, 320)):
			spacer = n as Control
	_check("audit logo: home art background present", art != null)
	_check("audit logo: home art is the user's board art", art != null and art.texture != null and art.texture.resource_path == "res://art/bg_home_user.jpg", art.texture.resource_path if art != null and art.texture != null else "no art")
	_check("audit logo: no code-drawn board doubles the baked art", board == null)
	_check("audit logo: no code-drawn logo doubles the baked art", logo == null)
	_check("audit logo: hero spacer present (old logo wrap's place)", spacer != null)
	if spacer != null:
		_check("audit logo: hero spacer does not eat taps", spacer.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	# NEON (2026-12-03): the logo is a real transparent node
	# (art/logo_neon.png), not baked into the background — so the
	# crown/BMS gold + CARROM ribbon red are read off the LOGO image.
	var logo_img := Image.new()
	if logo_img.load("res://art/logo_neon.png") == OK:
		var gold := 0
		var red := 0
		for y in range(0, 728):
			for x in range(0, 790):
				var c := logo_img.get_pixel(x, y)
				if c.r > 0.7 and c.g > 0.43 and c.b < 0.55:
					gold += 1
				if c.r > 0.47 and c.g < 0.43 and c.b < 0.43:
					red += 1
		_check("audit logo: crown + BMS read gold in the logo art", gold > 1000, str(gold))
		_check("audit logo: CARROM ribbon reads red in the logo art", red > 2000, str(red))
	else:
		_check("audit logo: neon logo image loads", false)
	var consts := (load("res://scripts/play_logo.gd") as GDScript).get_script_constant_map()
	if consts.has("BMS_OUTLINE"):
		var outline: Color = consts["BMS_OUTLINE"]
		_check("audit logo: BMS outline is dark (reads on light wood)",
			outline.get_luminance() < 0.15, str(outline))
	_drop_home(home)
	await _frames(2)

# ------------------------------------------- leaderboard fallback toast
func _test_leaderboard_toast() -> void:
	# Main wires the Leaderboard tab: Play Games UI when available,
	# the exact fallback toast when it is not — never a dead button.
	# Headless PlayGames is unavailable, so the toast path must fire.
	_baseline_save()
	var MainScript: GDScript = load("res://scripts/main.gd")
	var main = MainScript.new()
	add_child(main)
	await _frames(3)
	_check("audit main: Play Games is unavailable headless", not PlayGames.is_available())
	main._show_home()
	await _frames(3)
	_check("audit main: home built by Main", main._home != null)
	var nav := _find_nav_button(main, "Leaderboard")
	_check("audit main: Leaderboard nav tab exists", nav != null)
	if nav != null:
		nav.pressed.emit()
		await _frames(2)
		var toast_found := false
		for n in _all(main):
			if n is Label and (n as Label).text == "Leaderboard needs Google Play Games":
				toast_found = true
		_check("audit main: Leaderboard toasts the fallback when Play Games is unavailable", toast_found)
		# The other nav tabs still work through Main: Equipment opens
		# the shop at boards, Store at strikers.
		var eq := _find_nav_button(main, "Equipment")
		if eq != null:
			eq.pressed.emit()
			await _frames(3)
			var shop_found := false
			var shop_tab := ""
			for n in _all(main):
				if n is ShopScreen:
					shop_found = true
					shop_tab = (n as ShopScreen)._tab
			_check("audit main: Equipment opens the shop at the boards tab",
				shop_found and shop_tab == "boards", shop_tab)
			# Back home, then Store.
			for n in _all(main):
				if n is Button and (n as Button).text == "BACK":
					(n as Button).pressed.emit()
					break
			await _frames(3)
			var store := _find_nav_button(main, "Store")
			if store != null:
				store.pressed.emit()
				await _frames(3)
				var shop_found2 := false
				var shop_tab2 := ""
				for n in _all(main):
					if n is ShopScreen:
						shop_found2 = true
						shop_tab2 = (n as ShopScreen)._tab
				_check("audit main: Store opens the shop at the strikers tab",
					shop_found2 and shop_tab2 == "strikers", shop_tab2)
			else:
				_check("audit main: Store nav tab exists after returning home", false)
		else:
			_check("audit main: Equipment nav tab exists", false)
	main.queue_free()
	await _frames(2)
