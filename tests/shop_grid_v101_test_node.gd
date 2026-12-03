extends Node
## v10.1 shop grid (W8) — the Shop screen is a 3-COLUMN GRID of item
## cards (video 11:10–11:19, k_672), not rows. Same content, same
## prices, same USING states, same buy/equip flow; only the layout
## changed. Setup mirrors lookpass_v101_test_node.gd: a fixed Save
## state, restored in _finish, plus the on-disk save restored too.
##
## Fixed state: level 3 (xp 1000, 500/level), 100000 coins, boards
## own classic only (equipped classic), strikers own classic + golden
## (equipped classic). So on boards: classic USING, mahogany buyable
## (1500, Lv 3), the rest locked by level. On strikers: classic
## USING, golden owned, ivory + crimson buyable, the rest locked.

const SAVE_PATH := "user://bms_carrom_save.cfg"

var _passed := 0
var _failed := 0
var _done := false
var _stage: Control
var _orig := {}
var _had_save := false
var _saved_cfg := ""

func _ready() -> void:
	# Headless scene runs start with a 64x64 root window; the real
	# game (and the xvfb renders) run at 720x1280, so size the root
	# to match before any screen is built.
	get_tree().root.size = Vector2(720, 1280)
	_stage = Control.new()
	_stage.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_stage)
	_had_save = FileAccess.file_exists(SAVE_PATH)
	if _had_save:
		var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
		if f:
			_saved_cfg = f.get_as_text()
			f.close()
	_orig = {
		"name": Save.player_name, "coins": Save.coins, "xp": Save.xp,
		"gmail": Save.account_gmail, "verified": Save.account_verified,
		"configured": Supabase.configured, "last_daily": Save.last_daily_claim,
		"last_spin": Save.last_lucky_spin_at, "spins": Save.lucky_spins_claimed,
		"chest_slots": Save.chest_slots.duplicate(true),
		"matches_played": Save.matches_played, "tutorial_seen": Save.tutorial_seen,
		"win_streak": Save.win_streak, "best_win_streak": Save.best_win_streak,
		"total_winnings": Save.total_match_winnings, "matches_won": Save.matches_won,
		"tour_wins": Save.tour_wins, "total_pocketed": Save.total_coins_pocketed,
		"pending_pot": Save.pending_pot, "interstitial_counter": Save.interstitial_counter,
		"owned_strikers": Save.owned_strikers.duplicate(),
		"equipped_striker": Save.equipped_striker,
		"owned_boards": Save.owned_boards.duplicate(),
		"equipped_board": Save.equipped_board,
	}
	Save.player_name = "Test Player"
	Save.coins = 100000
	Save.xp = 1000
	Save.account_gmail = ""
	Save.account_verified = false
	Supabase.configured = false
	Save.last_daily_claim = Time.get_date_string_from_system()
	Save.last_lucky_spin_at = 0
	Save.lucky_spins_claimed = 0
	Save.chest_slots = []
	Save.matches_played = 5
	Save.tutorial_seen = true
	Save.win_streak = 0
	Save.best_win_streak = 0
	Save.total_match_winnings = 0
	Save.matches_won = 0
	Save.tour_wins = 0
	Save.total_coins_pocketed = 0
	Save.pending_pot = 0
	Save.interstitial_counter = 0
	Save.owned_strikers = ["classic", "golden"]
	Save.equipped_striker = "classic"
	Save.owned_boards = ["classic"]
	Save.equipped_board = "classic"
	_run_tests()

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
	Save.owned_boards = _orig["owned_boards"]
	Save.equipped_board = _orig["equipped_board"]
	if _had_save:
		var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		if f:
			f.store_string(_saved_cfg)
			f.close()
		Save.load_save()
	print("=== shop grid v10.1: %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)

func _check(test_name: String, cond: bool, detail: String = "") -> void:
	if cond:
		_passed += 1
		print("PASS: ", test_name)
	else:
		_failed += 1
		print("FAIL: ", test_name, (" — " + detail if detail != "" else ""))

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame

func _find_label(root: Node, text: String) -> Label:
	for n in root.get_children():
		if n is Label and (n as Label).text == text:
			return n
		var found := _find_label(n, text)
		if found != null:
			return found
	return null

func _find_named(root: Node, node_name: String) -> Node:
	for n in root.get_children():
		if n.name == node_name:
			return n
		var found := _find_named(n, node_name)
		if found != null:
			return found
	return null

func _find_all_named(root: Node, node_name: String, out: Array) -> void:
	for n in root.get_children():
		if n.name == node_name:
			out.append(n)
		_find_all_named(n, node_name, out)

## All ShopCard panels currently shown (one per item on the tab).
## Cards are named "ShopCard_<id>" (siblings cannot share a name).
func _cards(shop: Control) -> Array:
	var out: Array = []
	for n in shop.get_children():
		_collect_cards(n, out)
	return out

func _collect_cards(root: Node, out: Array) -> void:
	for n in root.get_children():
		if String(n.name).begins_with("ShopCard_"):
			out.append(n)
		_collect_cards(n, out)

## The card whose ItemName label reads `item_name`, or null.
func _card_named(shop: Control, item_name: String) -> PanelContainer:
	for c in _cards(shop):
		var nm := _find_named(c, "ItemName") as Label
		if nm != null and nm.text == item_name:
			return c
	return null

func _card_button(card: Control) -> Button:
	return _find_named(card, "ItemButton") as Button

func _card_price(card: Control) -> String:
	var p := _find_named(card, "ItemPrice") as Label
	return "" if p == null else p.text

func _all_label_text(root: Node) -> String:
	var parts: Array = []
	_collect_labels(root, parts)
	return " ".join(parts)

func _collect_labels(root: Node, parts: Array) -> void:
	for n in root.get_children():
		if n is Label:
			parts.append((n as Label).text)
		if n is Button:
			parts.append((n as Button).text)
		_collect_labels(n, parts)

func _run_tests() -> void:
	await _frames(2)
	var shop := ShopScreen.new()
	_stage.add_child(shop)
	await _frames(4)
	await _test_boards_grid(shop)
	await _test_buy_and_equip_boards(shop)
	await _test_strikers_grid(shop)
	await _test_equip_striker(shop)
	shop.queue_free()
	_finish()

## Boards tab: 3-column grid, all 6 boards present with the same
## prices / states as the old rows, ribbon + tabs present, no gems
## or real-money text anywhere.
func _test_boards_grid(shop: Control) -> void:
	var grid := _find_named(shop, "ShopGrid") as GridContainer
	_check("shopgrid: grid exists with 3 columns",
		grid != null and grid.columns == 3,
		"grid=%s cols=%s" % [str(grid), str(grid.columns if grid != null else -1)])
	var cards := _cards(shop)
	_check("shopgrid: boards tab shows 6 cards, one per board",
		cards.size() == ShopData.BOARDS.size(),
		"%d cards / %d boards" % [cards.size(), ShopData.BOARDS.size()])
	var names_ok := true
	for b in ShopData.BOARDS:
		if _card_named(shop, String(b["name"])) == null:
			names_ok = false
	_check("shopgrid: every board name is present in the grid", names_ok)
	var thumbs: Array = []
	_find_all_named(shop, "ItemThumb", thumbs)
	_check("shopgrid: every board card has an item thumbnail",
		thumbs.size() == ShopData.BOARDS.size(),
		"%d thumbs / %d boards" % [thumbs.size(), ShopData.BOARDS.size()])
	# Same prices / states as the old rows at level 3.
	var expected := {
		"Classic Wood": "USING", "Royal Mahogany": "◉ 1500 coins",
		"Midnight Blue": "Unlocks at Lv 5", "Emerald Club": "Unlocks at Lv 8",
		"Golden Palace": "Unlocks at Lv 12", "BMS Signature": "Unlocks at Lv 15",
	}
	var states_ok := true
	var states_detail := ""
	for item_name in expected:
		var card := _card_named(shop, item_name)
		var got := "" if card == null else _card_price(card)
		if got != String(expected[item_name]):
			states_ok = false
			states_detail += "%s: got '%s' want '%s'; " % [item_name, got, String(expected[item_name])]
	_check("shopgrid: board prices and USING/locked states unchanged", states_ok, states_detail)
	# Finger-sized cards: each card is 216 px wide at 720 px viewport.
	var wide_ok := true
	for c in cards:
		if (c as Control).size.x < 200.0:
			wide_ok = false
	_check("shopgrid: every card is >= 200 px wide (finger-tappable)",
		wide_ok and not cards.is_empty(),
		"first card width=%s" % str((cards[0] as Control).size.x if not cards.is_empty() else -1))
	# Headers + tabs, like the video's ribbons + bottom tabs.
	_check("shopgrid: orange ribbon header says BOARDS",
		_find_label(shop, "BOARDS") != null)
	_check("shopgrid: both tab buttons present",
		_find_button_by_text(shop, "BOARDS") != null
		and _find_button_by_text(shop, "STRIKERS") != null)
	var scroll := _find_named(shop, "ShopScroll") as ScrollContainer
	_check("shopgrid: grid lives in a vertical scroll container",
		scroll != null and grid != null and grid.get_parent() == scroll)
	# Coins-only economy: no gems, no real-money prices anywhere.
	# ("gem" / "lkr" as substrings — no legit shop text contains
	# them; a bare "rs" check false-positives on the STRIKERS tab.)
	var blob := _all_label_text(shop).to_lower()
	_check("shopgrid: no gems / real-money text in the shop",
		not blob.contains("gem") and not blob.contains("lkr"),
		blob.substr(0, 120))
	_check("shopgrid: coins-only note present",
		_find_label(shop, "Coins only — no real-money purchases. Win matches to earn coins.") != null)

## Tapping a card's BUY buys + equips it (coins deducted); tapping
## EQUIP on an owned card equips it — the same flow as the old rows.
func _test_buy_and_equip_boards(shop: Control) -> void:
	var card := _card_named(shop, "Royal Mahogany")
	var btn := null if card == null else _card_button(card)
	_check("shopgrid: Royal Mahogany card has a BUY button",
		btn != null and (btn as Button).text == "BUY",
		"btn=%s" % str(null if btn == null else (btn as Button).text))
	var coins_before := Save.coins
	(btn as Button).pressed.emit()
	await _frames(4)
	_check("shopgrid: tapping BUY buys + equips the board",
		(Save.owned_boards as Array).has("mahogany") and Save.equipped_board == "mahogany",
		"owned=%s equipped=%s" % [str(Save.owned_boards), Save.equipped_board])
	_check("shopgrid: buying deducts the exact price",
		Save.coins == coins_before - 1500,
		"coins %d -> %d" % [coins_before, Save.coins])
	# Classic is now owned-but-not-equipped: its card offers EQUIP.
	var classic := _card_named(shop, "Classic Wood")
	var cbtn := null if classic == null else _card_button(classic)
	_check("shopgrid: owned board card offers EQUIP",
		cbtn != null and (cbtn as Button).text == "EQUIP",
		"btn=%s" % str(null if cbtn == null else (cbtn as Button).text))
	(cbtn as Button).pressed.emit()
	await _frames(4)
	_check("shopgrid: tapping EQUIP equips the owned board",
		Save.equipped_board == "classic", Save.equipped_board)

## Strikers tab (via the real STRIKERS tab button): 7 cards, same
## prices / states, stats on every card, and the 3-row grid scrolls
## (grid taller than the scroll viewport).
func _test_strikers_grid(shop: Control) -> void:
	# Press the real tab button, like a player would.
	var tab_btn := _find_button_by_text(shop, "STRIKERS")
	_check("shopgrid: STRIKERS tab button found", tab_btn != null)
	tab_btn.pressed.emit()
	await _frames(4)
	var grid := _find_named(shop, "ShopGrid") as GridContainer
	_check("shopgrid: grid still has 3 columns on the strikers tab",
		grid != null and grid.columns == 3)
	var cards := _cards(shop)
	_check("shopgrid: strikers tab shows 7 cards, one per striker",
		cards.size() == ShopData.STRIKERS.size(),
		"%d cards / %d strikers" % [cards.size(), ShopData.STRIKERS.size()])
	var names_ok := true
	for s in ShopData.STRIKERS:
		if _card_named(shop, String(s["name"])) == null:
			names_ok = false
	_check("shopgrid: every striker name is present in the grid", names_ok)
	var expected := {
		"Golden Sun": "USING", "Ivory Pearl": "◉ 800 coins",
		"Crimson King": "◉ 2000 coins", "Golden Striker": "Unlocks at Lv 5",
		"Shadow Black": "Unlocks at Lv 8", "BMS Gold": "Unlocks at Lv 12",
		"Diamond Elite": "Unlocks at Lv 15",
	}
	var states_ok := true
	var states_detail := ""
	for item_name in expected:
		var card := _card_named(shop, item_name)
		var got := "" if card == null else _card_price(card)
		if got != String(expected[item_name]):
			states_ok = false
			states_detail += "%s: got '%s' want '%s'; " % [item_name, got, String(expected[item_name])]
	_check("shopgrid: striker prices and USING/locked states unchanged", states_ok, states_detail)
	# Stats line on every striker card (same text as the old rows).
	var stats_ok := true
	for c in cards:
		if _find_label_containing(c, "Force ") == null:
			stats_ok = false
	_check("shopgrid: every striker card shows its Force/Aim/Time stats", stats_ok)
	_check("shopgrid: ribbon header now says STRIKERS",
		_find_label(shop, "STRIKERS") != null)
	var scroll := _find_named(shop, "ShopScroll") as ScrollContainer
	_check("shopgrid: 3-row striker grid scrolls (grid taller than viewport)",
		scroll != null and grid != null
		and grid.get_combined_minimum_size().y > scroll.size.y,
		"grid min h=%s scroll h=%s" % [
			str(grid.get_combined_minimum_size().y if grid != null else -1),
			str(scroll.size.y if scroll != null else -1)])

func _test_equip_striker(shop: Control) -> void:
	# The owned striker "Golden Striker" (id "golden") is locked at
	# Lv 3, so its card shows LOCKED even though it is owned (locked
	# beats owned, as in the old rows). Raise the level to 6 so it
	# unlocks, then its card must offer EQUIP and tapping it equips.
	Save.xp = 2500 # level 6: Golden Striker (Lv 5) unlocked, still owned
	(shop as ShopScreen)._refresh()
	await _frames(4)
	var card := _card_named(shop, "Golden Striker")
	var btn := null if card == null else _card_button(card)
	_check("shopgrid: owned striker card offers EQUIP once unlocked",
		btn != null and (btn as Button).text == "EQUIP",
		"btn=%s price='%s'" % [
			str(null if btn == null else (btn as Button).text),
			"" if card == null else _card_price(card)])
	(btn as Button).pressed.emit()
	await _frames(4)
	_check("shopgrid: tapping EQUIP equips the owned striker",
		Save.equipped_striker == "golden", Save.equipped_striker)

func _find_button_by_text(root: Node, text: String) -> Button:
	for n in root.get_children():
		if n is Button and (n as Button).text == text:
			return n
		var found := _find_button_by_text(n, text)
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
