extends Node

## v10.1 windows-look scene suite: mounts EVERY restyled window at
## 720x1280 on real frames and checks the video look is actually
## there — orange ribbon header, deep-red/gold window panel, big
## gold amount display, chunky 3-D buttons — instead of trusting
## the style constants alone. One check name per window, so a
## regression names the window it broke.
##
## Windows covered (14): stake picker, Coin Rewards, winner, VS,
## profile, Victory Chests, stage select, equipment, shop,
## "Not enough Coins?", Lucky Shot wheel, Lucky Shot result,
## quick-chat menu, settings.
##
## Run: godot --headless --path . res://tests/windows_look_v101_test.tscn
## Exit 0 = all pass, 1 = any fail. The test runner runs this via
## _run_scene_suite ("v10.1 windows look").

const SAVE_PATH := "user://bms_carrom_save.cfg"

var _passed := 0
var _failed := 0
var _done := false

var _saved_cfg := ""
var _had_save := false
var _orig := {}
var _stage: Control = null

func _ready() -> void:
	(Engine.get_main_loop() as SceneTree).root.size = Vector2(720, 1280)
	_had_save = FileAccess.file_exists(SAVE_PATH)
	if _had_save:
		_saved_cfg = FileAccess.get_file_as_string(SAVE_PATH)
	_orig = {
		"name": Save.player_name, "coins": Save.coins, "xp": Save.xp,
		"gmail": Save.account_gmail, "verified": Save.account_verified,
		"configured": Supabase.configured,
		"last_daily": Save.last_daily_claim,
		"last_spin": Save.last_lucky_spin_at, "spins": Save.lucky_spins_claimed,
		"chest_slots": Save.chest_slots.duplicate(true),
		"matches_played": Save.matches_played, "tutorial_seen": Save.tutorial_seen,
		"win_streak": Save.win_streak, "best_win_streak": Save.best_win_streak,
		"total_winnings": Save.total_match_winnings, "matches_won": Save.matches_won,
		"tour_wins": Save.tour_wins, "total_pocketed": Save.total_coins_pocketed,
		"pending_pot": Save.pending_pot, "interstitial_counter": Save.interstitial_counter,
		"owned_strikers": Save.owned_strikers.duplicate(),
		"equipped_striker": Save.equipped_striker,
	}
	Save.player_name = "Test Player"
	Save.coins = 5432
	Save.xp = 1200
	Save.account_gmail = "test.player@gmail.com"
	Save.account_verified = true
	Supabase.configured = false
	Save.last_daily_claim = Save.today_str()
	Save.last_lucky_spin_at = 0
	Save.lucky_spins_claimed = 0
	Save.chest_slots = []
	Save.matches_played = 5
	Save.tutorial_seen = true
	_stage = Control.new()
	UiKit.full_rect(_stage)
	add_child(_stage)
	_run()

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
	Save.last_daily_claim = _orig["last_daily"]
	Save.last_lucky_spin_at = _orig["last_spin"]
	Save.lucky_spins_claimed = _orig["spins"]
	Save.chest_slots = _orig["chest_slots"]
	Save.matches_played = _orig["matches_played"]
	Save.tutorial_seen = _orig["tutorial_seen"]
	Save.win_streak = _orig["win_streak"]
	Save.best_win_streak = _orig["best_win_streak"]
	Save.total_match_winnings = _orig["total_winnings"]
	Save.matches_won = _orig["matches_won"]
	Save.tour_wins = _orig["tour_wins"]
	Save.total_coins_pocketed = _orig["total_pocketed"]
	Save.pending_pot = _orig["pending_pot"]
	Save.interstitial_counter = _orig["interstitial_counter"]
	Save.owned_strikers = _orig["owned_strikers"]
	Save.equipped_striker = _orig["equipped_striker"]
	if _had_save:
		var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		if f:
			f.store_string(_saved_cfg)
			f.close()
		Save.load_save()
	elif FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(SAVE_PATH)
		Save.load_save()
	print("=== windows look v10.1: %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)

# ------------------------------------------------------------ helpers

func _find_label(root: Node, text: String) -> Label:
	for n in root.get_children():
		if n is Label and (n as Label).text == text:
			return n
		var found := _find_label(n, text)
		if found != null:
			return found
	return null

func _find_label_containing(root: Node, text: String) -> Label:
	for n in root.get_children():
		if n is Label and (n as Label).text.contains(text):
			return n
		var found := _find_label_containing(n, text)
		if found != null:
			return found
	return null

func _find_button(root: Node, text: String) -> Button:
	for n in root.get_children():
		if n is Button and (n as Button).text == text:
			return n
		var found := _find_button(n, text)
		if found != null:
			return found
	return null

func _find_button_containing(root: Node, text: String) -> Button:
	for n in root.get_children():
		if n is Button and (n as Button).text.contains(text):
			return n
		var found := _find_button_containing(n, text)
		if found != null:
			return found
	return null

## Find a descendant by node name (Dec 7: the shop section calls
## this for "ItemImage" and "OvItemBack" — the helper was missing,
## so the whole suite failed to compile and the headless run hung
## forever on the parse error, which also stalled the full runner).
func _find_named(root: Node, node_name: String) -> Node:
	for n in root.get_children():
		if n.name == node_name:
			return n
		var found := _find_named(n, node_name)
		if found != null:
			return found
	return null

func _count_labels(root: Node, text: String) -> int:
	var c := 0
	for n in root.get_children():
		if n is Label and (n as Label).text == text:
			c += 1
		c += _count_labels(n, text)
	return c

## Background colour of the first PanelContainer stylebox under root.
func _panel_bg(root: Node) -> Color:
	for n in root.get_children():
		if n is PanelContainer:
			var sb := (n as PanelContainer).get_theme_stylebox("panel")
			if sb is StyleBoxFlat:
				return (sb as StyleBoxFlat).bg_color
		var found := _panel_bg(n)
		if found.a > 0.0:
			return found
	return Color(0, 0, 0, 0)

func _ribbon_title(root: Node) -> Label:
	for n in root.get_children():
		if n is Label and n.name == "RibbonTitle":
			return n
		var found := _ribbon_title(n)
		if found != null:
			return found
	return null

func _clear_stage() -> void:
	for c in _stage.get_children():
		c.queue_free()
	await _frames(2)

func _controls_outside(root: Node, vp: Vector2) -> String:
	if root is Control:
		var r := (root as Control).get_global_rect()
		if r.position.x < -0.5 or r.position.y < -0.5 \
				or r.position.x + r.size.x > vp.x + 0.5 \
				or r.position.y + r.size.y > vp.y + 0.5:
			return "%s rect %s leaves %s" % [root.name, str(r), str(vp)]
	for c in root.get_children():
		var bad := _controls_outside(c, vp)
		if bad != "":
			return bad
	return ""

# ------------------------------------------------------------ the suite

func _run() -> void:
	var home := HomeScreen.new()
	_stage.add_child(home)
	await _frames(5)

	# 1 — STAKE PICKER (k_100 family: deep-red + gold, big amount).
	var confirmed := [-1]
	var pop: Dictionary = UiKit.stake_picker(5432, func(s: int) -> void: confirmed[0] = s)
	_stage.add_child(pop["dim"])
	await _frames(5)
	_check("windows look stake picker: ribbon header shows the title",
		_ribbon_title(pop["dim"]) != null and _ribbon_title(pop["dim"]).text == "ONLINE — CHOOSE YOUR STAKE")
	_check("windows look stake picker: window panel is deep-red/gold",
		_panel_bg(pop["dim"]).is_equal_approx(UiKit.WINDOW_BG))
	_check("windows look stake picker: big amount display shows ◉ 0",
		(pop["stake_amount_display"] as Label).text == "◉ 0")
	var edit := pop["stake_edit"] as LineEdit
	edit.text = "500"
	edit.text_changed.emit("500")
	_check("windows look stake picker: typing 500 shows ◉ 500 big",
		(pop["stake_amount_display"] as Label).text == "◉ 500")
	_check("windows look stake picker: pot preview shows winner takes ◉ 1000",
		(pop["pot_preview"] as Label).text.contains("◉ 1000"),
		(pop["pot_preview"] as Label).text)
	_check("windows look stake picker: green FIND OPPONENT confirm present",
		(pop["confirm"] as Button).text == "FIND OPPONENT" and pop["confirm"] is ThreeDButton)
	var win: PanelContainer = null
	for c in pop["dim"].get_children():
		if c is PanelContainer:
			win = c
			break
	var wr := win.get_global_rect() if win != null else Rect2()
	_check("windows look stake picker: window fits 720x1280",
		wr.position.x >= 0.0 and wr.position.y >= 0.0
		and wr.position.x + wr.size.x <= 720.0
		and wr.position.y + wr.size.y <= 1280.0, str(wr))
	_check("windows look stake picker: every control inside the viewport",
		_controls_outside(pop["dim"], Vector2(720, 1280)) == "",
		_controls_outside(pop["dim"], Vector2(720, 1280)))
	(pop["dim"] as Control).queue_free()
	await _frames(2)

	# 2 — COIN REWARDS (k_472: orange ribbon, pot + bonus, segmented bar).
	var rewards := CoinRewardsPopup.new()
	_stage.add_child(rewards)
	rewards.setup(400)
	await _frames(5)
	_check("windows look coin rewards: ribbon header says Coin Rewards",
		_ribbon_title(rewards) != null and _ribbon_title(rewards).text == "Coin Rewards")
	_check("windows look coin rewards: window panel is deep-red/gold",
		_panel_bg(rewards).is_equal_approx(UiKit.WINDOW_BG))
	_check("windows look coin rewards: pot pile shows ◉ 400",
		_find_label(rewards, "◉ 400") != null)
	_check("windows look coin rewards: 7 bonus segments (30/50/75/100/75/50/30)",
		rewards.segment_panels.size() == 7)
	_check("windows look coin rewards: green Collect button with AD badge",
		rewards.collect_button != null and rewards.collect_button.text == "Collect"
		and rewards.ad_badge != null and rewards.ad_badge.text == "AD")
	rewards.land_on(3)
	await _frames(3)
	_check("windows look coin rewards: landing on 100% pays ◉ 400 bonus",
		rewards.bonus_coins == 400 and rewards.bonus_value_label.text == "+◉ 400")
	_check("windows look coin rewards: pointer sits under the landed segment",
		(rewards.pointer_labels[3] as Label).text == "%")
	rewards.queue_free()
	await _frames(2)

	# 3 — VICTORY CHESTS (video 10:00: gold title, Bronze chest, 4 slots).
	Save.chest_slots = [{"tier": "Bronze", "state": "locked", "unlock_at": 0}]
	var chests := Chests.new()
	_stage.add_child(chests)
	chests.setup(true)
	await _frames(5)
	_check("windows look chests: ribbon header says VICTORY CHESTS",
		_ribbon_title(chests) != null and _ribbon_title(chests).text == "VICTORY CHESTS")
	_check("windows look chests: window panel is deep-red/gold",
		_panel_bg(chests).is_equal_approx(UiKit.WINDOW_BG))
	_check("windows look chests: 4 chest slots shown",
		chests._slot_boxes.size() == 4)
	var slot0: Dictionary = chests._slot_boxes[0]
	_check("windows look chests: locked slot offers Start Unlocking",
		(slot0["action"] as Button).text == "Start Unlocking")
	_check("windows look chests: locked slot says Bronze chest",
		(slot0["status"] as Label).text == "Bronze chest")
	chests.queue_free()
	await _frames(2)

	# 4 — LUCKY SHOT wheel + 5 — result (video 16:20: Free Shot Ready).
	Save.last_lucky_spin_at = 0
	Save.lucky_spins_claimed = 0
	var lucky := LuckyShot.new()
	_stage.add_child(lucky)
	lucky.setup()
	await _frames(5)
	_check("windows look lucky wheel: ribbon header says Lucky Shot",
		_ribbon_title(lucky) != null and _ribbon_title(lucky).text == "Lucky Shot")
	_check("windows look lucky wheel: window panel is deep-red/gold",
		_panel_bg(lucky).is_equal_approx(UiKit.WINDOW_BG))
	_check("windows look lucky wheel: wheel + SPIN — FREE button present",
		lucky.wheel != null and lucky.spin_button != null
		and lucky.spin_button.text == "SPIN — FREE")
	# Gems build (v10.4): the wheel is mixed — index 3 is ◆ 10 gems,
	# not the old 250 coins. The old 50/100/150/250/400 table is gone.
	lucky.land_on(3)
	await _frames(3)
	_check("windows look lucky result: landing on 3 shows +◆ 10 gems!",
		lucky.result_label.text == "+◆ 10 gems!", lucky.result_label.text)
	_check("windows look lucky result: 10 gems granted once, no coins",
		lucky.granted_gems == 10 and lucky.granted_coins == 0)
	lucky.queue_free()
	await _frames(2)

	# 6 — NOT ENOUGH COINS? (video 11:40 offer popup family).
	Save.coins = 100
	Save.last_daily_claim = ""
	var offer := NotEnoughCoinsPopup.new()
	_stage.add_child(offer)
	offer.setup(200)
	await _frames(5)
	_check("windows look not-enough: ribbon header asks Not enough Coins?",
		_ribbon_title(offer) != null and _ribbon_title(offer).text == "Not enough Coins?")
	_check("windows look not-enough: window panel is deep-red/gold",
		_panel_bg(offer).is_equal_approx(UiKit.WINDOW_BG))
	_check("windows look not-enough: big gold shortfall display ◉ 100 more",
		_find_label(offer, "◉ 100 more") != null)
	_check("windows look not-enough: WATCH AD + DAILY BONUS offers present",
		offer.watch_button != null and offer.daily_button != null
		and offer.watch_button.text == "WATCH AD — EARN COINS")
	offer.queue_free()
	await _frames(2)
	Save.coins = 5432
	Save.last_daily_claim = Save.today_str()

	# 7 — QUICK CHAT menu (video 16:50: emoji grid + one-tap lines).
	var ms := MatchScreen.new()
	ms.setup("online", 1, Stakes.band_for_stake(100), "Ben", 5, null, 0, 100, 100)
	_stage.add_child(ms)
	await _frames(5)
	ms._ensure_quick_chat()
	ms._quick_chat.open()
	await _frames(5)
	var qc: QuickChat = ms._quick_chat
	_check("windows look quick chat: panel is the deep-red/gold window panel",
		(qc.get_theme_stylebox("panel") as StyleBoxFlat).bg_color.is_equal_approx(UiKit.WINDOW_BG))
	var emoji_count := 0
	for e in QuickChat.EMOJIS:
		if _find_button(qc, String(e)) != null:
			emoji_count += 1
	_check("windows look quick chat: 8 reaction symbols present",
		emoji_count == 8, str(emoji_count))
	var lines_ok := true
	for line in QuickChat.LINES:
		if _find_button(qc, String(line)) == null:
			lines_ok = false
	_check("windows look quick chat: all 6 one-tap lines present", lines_ok)
	var bubble := QuickChat.show_bubble(ms._hud_root, "Well played!", "opponent")
	await _frames(3)
	_check("windows look quick chat: speech bubble shows the line",
		bubble != null and _find_label(bubble, "Well played!") != null)
	ms.queue_free()
	await _frames(2)

	# 8 — PROFILE (k_684: avatar + name + ID, rank + gold bar, stats).
	var profile := ProfileScreen.new()
	_stage.add_child(profile)
	await _frames(5)
	_check("windows look profile: ribbon header says PROFILE",
		_ribbon_title(profile) != null and _ribbon_title(profile).text == "PROFILE")
	_check("windows look profile: player name + ID shown",
		profile._name_label != null and profile._id_label != null
		and profile._name_label.text != "" and profile._id_label.text != "")
	# Gems build (v10.4): the XP bar fill is #168CFF blue on a
	# #1B2742 track — not the old gold fill.
	_check("windows look profile: rank + blue XP progress bar present",
		profile._rank_value_label != null and profile._xp_bar != null
		and (profile._xp_bar.get_theme_stylebox("fill") as StyleBoxFlat).bg_color.is_equal_approx(Color(0.086, 0.549, 1.0)))
	profile.queue_free()
	await _frames(2)

	# 9 — EQUIPMENT (video 10:20: Collection Power banner, striker cards).
	Save.owned_strikers = ["classic", "golden"]
	Save.equipped_striker = "golden"
	var eq := EquipmentScreen.new()
	_stage.add_child(eq)
	await _frames(5)
	var eq_title := _find_label(eq, "EQUIPMENT")
	_check("windows look equipment: gold EQUIPMENT title",
		eq_title != null and eq_title.get_theme_color("font_color").is_equal_approx(UiKit.GOLD_LIGHT))
	_check("windows look equipment: COLLECTION POWER ribbon banner present",
		_ribbon_title(eq) != null and _ribbon_title(eq).text == "COLLECTION POWER")
	_check("windows look equipment: striker cards listed",
		eq._list != null and eq._list.get_child_count() > 0)
	var eq_back := _find_button(eq, "BACK")
	_check("windows look equipment: BACK button has padding (not squeezed)",
		eq_back != null and eq_back.get_global_rect().size.x >= 100.0
		and eq_back.get_global_rect().end.x <= 700.5,
		str(eq_back.get_global_rect()) if eq_back != null else "no BACK")
	eq.queue_free()
	await _frames(2)

	# 10 — SHOP (video 11:10: orange ribbon sections, gem-priced chests).
	# Image pages now (boss's 4-tab images, Dec 7): the boards page
	# image is the background, 7 live cards at the measured rects.
	var shop := ShopScreen.new()
	_stage.add_child(shop)
	await _frames(5)
	var shop_title := _find_label(shop, "SHOP")
	_check("windows look shop: gold SHOP title",
		shop_title != null and shop_title.get_theme_color("font_color").is_equal_approx(UiKit.GOLD_LIGHT))
	var item_img := _find_named(shop, "ItemImage") as TextureRect
	_check("windows look shop: boards page image is showing",
		item_img != null and item_img.visible and item_img.texture != null)
	_check("windows look shop: CARROM BOARDS ribbon section header present",
		_ribbon_title(shop) != null and _ribbon_title(shop).text == "CARROM BOARDS")
	# Boards live as image-page cards now (7 at the measured
	# rects — Dec 7 image-page rework), not in rows or a grid.
	var item_cards := 0
	if shop._item_cards != null:
		item_cards = shop._item_cards.get_child_count()
	_check("windows look shop: 7 board cards on the image page",
		item_cards == ShopData.BOARDS.size(), "%d cards" % item_cards)
	var shop_back := _find_named(shop, "OvItemBack") as Button
	_check("windows look shop: BACK button has padding (not squeezed)",
		shop_back != null and (shop_back as Control).get_rect().size.x >= 100.0
		and (shop_back as Control).get_rect().end.x <= 700.5,
		str((shop_back as Control).get_rect()) if shop_back != null else "no BACK")
	shop._set_tab("strikers")
	await _frames(3)
	_check("windows look shop: ribbon follows the tab to STRIKERS",
		_ribbon_title(shop) != null and _ribbon_title(shop).text == "STRIKERS")
	_check("windows look shop: strikers page image follows the tab",
		item_img != null and item_img.texture == ShopScreen.ITEM_PAGE_TEXTURES["strikers"])
	shop.queue_free()
	await _frames(2)

	# 11 — STAGE SELECT (video 10:10/11:30: stage cards, Entry fee).
	var stages := TourStageSelectScreen.new()
	_stage.add_child(stages)
	await _frames(5)
	var st_title := _find_label(stages, "WORLD TOUR")
	_check("windows look stage select: gold WORLD TOUR title",
		st_title != null and st_title.get_theme_color("font_color").is_equal_approx(UiKit.GOLD_LIGHT))
	_check("windows look stage select: stage cards show a gold Entry fee",
		_find_label_containing(stages, "Entry ◉") != null)
	_check("windows look stage select: 4 stage cards present",
		stages._stage_buttons.size() == 4)
	stages.queue_free()
	await _frames(2)

	# 12 — VS SCREEN (k_100: stage badge, big gold VS, avatars, tip).
	var vs := VsPairingScreen.new()
	vs.setup_search("Bm", 2, 2, 1, "discpool")
	_stage.add_child(vs)
	await _frames(5)
	vs.show_found({"mode": "2p", "game_mode": "discpool", "opponent": "Lakshmi",
		"opp_level": 3, "you_break": true, "opp_stake": 100, "your_seat": 0,
		"players": [{"name": "Bm", "level": 2, "stake": 100, "seat": 0},
			{"name": "Lakshmi", "level": 3, "stake": 100, "seat": 1}]})
	vs.debug_frozen = true
	if vs._pot_label != null:
		vs._pot_label.modulate.a = 1.0
	await _frames(5)
	_check("windows look VS: big gold VS present",
		_find_label(vs, "VS") != null)
	_check("windows look VS: both names shown",
		_find_label_containing(vs, "Bm") != null and _find_label_containing(vs, "Lakshmi") != null)
	_check("windows look VS: pot pill shows the pooled pot",
		vs._pot_label != null and vs._pot_label.text.contains("200"), vs._pot_label.text if vs._pot_label != null else "no pot label")
	_check("windows look VS: tip line + DISC POOL mode label present",
		_find_label_containing(vs, "Tip:") != null and _find_label_containing(vs, "DISC POOL") != null)
	vs.queue_free()
	await _frames(2)

	# 13 — WINNER SCREEN (k_571: gold Winner, avatars, rewards row).
	var ms3 := MatchScreen.new()
	ms3.setup("solo", 1, 0, "Medium Bot", 2, null, 0, 0, 0, false, false, "discpool")
	_stage.add_child(ms3)
	await _frames(5)
	ms3.rules_state["winner"] = 0
	ms3.rules_state["pocketed"] = [4, 1]
	ms3._my_coins_pocketed = 4
	ms3._any_real_shot = true
	ms3._show_result()
	await _frames(5)
	_check("windows look winner: gold ★ WINNER ★ present",
		_find_label(ms3, "★ WINNER ★") != null)
	_check("windows look winner: Winner tag over the winner avatar",
		_find_label(ms3, "Winner") != null)
	_check("windows look winner: result popup sits on the video panel + ribbon",
		_ribbon_title(ms3) != null and _ribbon_title(ms3).text == "MATCH RESULT")
	_check("windows look winner: an earn/collect button is offered",
		ms3._solo_earn_button != null or ms3._collect_button != null)
	ms3.queue_free()
	await _frames(2)

	# 14 — SETTINGS (home gear popup: sound, how to play, achievements).
	home._open_settings_popup()
	await _frames(5)
	_check("windows look settings: ribbon header says SETTINGS",
		_ribbon_title(home) != null and _ribbon_title(home).text == "SETTINGS")
	_check("windows look settings: SOUND + HOW TO PLAY + ACHIEVEMENTS present",
		_find_button_containing(home, "SOUND") != null
		and _find_button(home, "HOW TO PLAY") != null
		and _find_button(home, "ACHIEVEMENTS") != null)
	_check("windows look settings: BMS buddhika credit line present",
		_find_label_containing(home, "BMS buddhika") != null)
	home.queue_free()
	await _frames(2)

	_finish()
