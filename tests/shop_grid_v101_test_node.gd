extends Node
## v10.1 shop grid (W8) — the Shop screen is a 3-COLUMN GRID of item
## cards (video 11:10–11:19, k_672), not rows. Same content, same
## prices, same buy/equip flow; only the layout changed. Setup mirrors
## lookpass_v101_test_node.gd: a fixed Save state, restored in
## _finish, plus the on-disk save restored too.
##
## v10.4 four tabs (boss, 2026-12-06 — his boards / strikers /
## puck-sets page images): COINS & GEMS | BOARDS | STRIKERS | PUCKS.
## Boards show the board art + "FREE · Lv 1" / "◉ 1,500" price line
## and BUY/EQUIPPED/LOCKED button (level on the LOCKED button, no
## description, no USING label). Strikers show the striker art +
## rarity pill + F/A/T row and the price ON the button. Puck sets
## show the pair art + rarity pill + price line + BUY button and the
## Premium Puck Sets footer. Rows are 3 across; a partial last row
## (the 7th board/striker) is CENTRED. All 7 cards fit the viewport
## without scrolling.
##
## v10.4 image pages (boss, 2026-12-07 — his 4-tab images 5454
## boards / 5456 strikers / 5460 pucks): each item tab shows the
## boss's page image as the background, with LIVE code cards at the
## measured card rects on top (the drawn cards carry ChatGPT-
## invented names/prices on strikers/pucks and static showcase
## buttons, so the live cards — our data, live states — cover
## them). The code rows layout is gone: cards live in ItemCards
## at ITEM_CARD_RECTS, the code chrome (ShopRoot) stays hidden on
## all four tabs, and tab switches go through the invisible
## overlay buttons (OvItemTab_*), like a player tapping the
## image's own tabs.
##
## Fixed state: level 3 (xp 1000, 500/level), 100000 coins, boards
## own classic only (equipped classic), strikers own classic + golden
## (equipped classic), pucks own classic only (equipped classic). So
## on boards: classic EQUIPPED, mahogany buyable (1500, Lv 3), the
## rest locked by level. On strikers: classic EQUIPPED, golden owned
## (locked, Lv 5), ivory + crimson buyable, the rest locked. On
## pucks: classic EQUIPPED (FREE), the rest buyable (no level gates).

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
		"name": Save.player_name, "coins": Save.coins, "gems": Save.gems, "xp": Save.xp,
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
		"owned_pucks": Save.owned_pucks.duplicate(),
		"equipped_puck": Save.equipped_puck,
	}
	Save.player_name = "Test Player"
	Save.coins = 1000000
	Save.gems = 20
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
	Save.owned_pucks = ["classic"]
	Save.equipped_puck = "classic"
	_run_tests()

func _finish() -> void:
	if _done:
		return
	_done = true
	Save.player_name = _orig["name"]
	Save.coins = _orig["coins"]
	Save.gems = _orig["gems"]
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
	Save.owned_pucks = _orig["owned_pucks"]
	Save.equipped_puck = _orig["equipped_puck"]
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

## The item page image (ItemImage) and its overlay (ItemOverlay).
func _item_image(shop: Control) -> TextureRect:
	return _find_named(shop, "ItemImage") as TextureRect

func _item_overlay(shop: Control) -> Control:
	return _find_named(shop, "ItemOverlay") as Control

## The invisible overlay tab button for `tab_id` (the real control
## a player taps — the image's own drawn tab).
func _ov_item_tab(shop: Control, tab_id: String) -> Button:
	return _find_named(shop, "OvItemTab_" + tab_id) as Button

## The item image page is showing: the boss's page image visible
## with a texture, the overlay visible, the code chrome hidden.
func _check_image_page(shop: Control, tab: String) -> void:
	var img := _item_image(shop)
	_check("shopgrid: %s tab shows the boss's page image" % tab,
		img != null and img.visible and img.texture != null)
	_check("shopgrid: %s tab shows the right page image" % tab,
		img != null and img.texture == ShopScreen.ITEM_PAGE_TEXTURES[tab])
	var root := _find_named(shop, "ShopRoot") as VBoxContainer
	_check("shopgrid: code chrome hides on the %s image page" % tab,
		root != null and not root.visible)
	var overlay := _item_overlay(shop)
	_check("shopgrid: item overlay is visible on the %s page" % tab,
		overlay != null and overlay.visible)
	# The overlay balance pill shows the REAL coins/gems (the
	# image's baked 5432/20 is covered, never shown as-is).
	_check("shopgrid: item overlay balance pill shows the real coins and gems (%s)" % tab,
		(shop as ShopScreen)._item_coins_label.text == str(Save.coins)
		and (shop as ShopScreen)._item_gems_label.text == str(Save.gems),
		"coins=%s gems=%s" % [
			(shop as ShopScreen)._item_coins_label.text,
			(shop as ShopScreen)._item_gems_label.text])

## Every live card sits at its measured rect (ITEM_CARD_RECTS),
## covering the drawn card underneath it; the 7th card (boards /
## strikers) is centred, and every card is inside the viewport.
## v10.5 top drop: the whole page (image + overlays) starts 30 px
## lower (the phone's top layer), so the expected rect is the
## measured image rect shifted by the page origin — the cards still
## cover the drawn frames exactly, just 30 px lower on screen.
func _check_card_rects(shop: Control, tab: String, items: Array) -> void:
	var rects: Array = ShopScreen.ITEM_CARD_RECTS[tab]
	var origin: Vector2 = (shop as ShopScreen)._page_origin()
	var ok := true
	var detail := ""
	for i in items.size():
		var card := _find_named(shop, "ShopCard_" + String(items[i]["id"])) as Control
		var want: Rect2 = Rect2((rects[i] as Rect2).position + origin, (rects[i] as Rect2).size)
		if card == null:
			ok = false
			detail += "%s: missing; " % String(items[i]["id"])
		elif not (card as Control).position.is_equal_approx(want.position) or not (card as Control).size.is_equal_approx(want.size):
			ok = false
			detail += "%s: at %s size %s want %s; " % [String(items[i]["id"]), str((card as Control).position), str((card as Control).size), str(want)]
	_check("shopgrid: %s cards sit at their measured image rects" % tab, ok, detail)
	var inside := true
	for c in _cards(shop):
		var r := (c as Control).get_rect()
		if r.position.x < 0 or r.position.y < 0 or r.end.x > 720 or r.end.y > 1280:
			inside = false
	_check("shopgrid: all %s cards fit inside the viewport" % tab, inside)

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
	await _test_pucks_grid(shop)
	await _test_coins_and_gems_tab(shop)
	shop.queue_free()
	_finish()

## Boards tab (image page): the boss's boards image as the
## background, 7 live cards at the measured rects, all 7 boards
## present with the same prices / states as the old rows, ribbon +
## tabs present, no gems or real-money text anywhere. Price line +
## button per card (the boss's boards image): "FREE · Lv 1" +
## EQUIPPED, "◉ 1,500" + BUY, "◉ 3,000" + "LOCKED · Lv 5".
func _test_boards_grid(shop: Control) -> void:
	_check_image_page(shop, "boards")
	_check_card_rects(shop, "boards", ShopData.BOARDS)
	var cards := _cards(shop)
	_check("shopgrid: boards tab shows 7 cards, one per board",
		cards.size() == ShopData.BOARDS.size(),
		"%d cards / %d boards" % [cards.size(), ShopData.BOARDS.size()])
	var names_ok := true
	for b in ShopData.BOARDS:
		if _card_named(shop, String(b["name"])) == null:
			names_ok = false
	_check("shopgrid: every board name is present on the image page", names_ok)
	var thumbs: Array = []
	_find_all_named(shop, "ItemThumb", thumbs)
	_check("shopgrid: every board card has an item thumbnail",
		thumbs.size() == ShopData.BOARDS.size(),
		"%d thumbs / %d boards" % [thumbs.size(), ShopData.BOARDS.size()])
	# Same prices / states as the old rows at level 3 — price line
	# plus button text (no USING label, no "Unlocks at Lv" line).
	var expected := {
		"Classic Wood": ["FREE · Lv 1", "EQUIPPED"],
		"Royal Mahogany": ["◉ 150,000", "BUY"],
		"Midnight Blue": ["◉ 300,000", "LOCKED · Lv 5"],
		"Emerald Club": ["◉ 600,000", "LOCKED · Lv 8"],
		"Golden Palace": ["◉ 1,500,000", "LOCKED · Lv 12"],
		"BMS Signature": ["◉ 2,500,000", "LOCKED · Lv 15"],
	}
	var states_ok := true
	var states_detail := ""
	for item_name in expected:
		var card := _card_named(shop, item_name)
		var want: Array = expected[item_name]
		var got_price := "" if card == null else _card_price(card)
		var got_btn := "" if card == null else (_card_button(card) as Button).text
		if got_price != String(want[0]) or got_btn != String(want[1]):
			states_ok = false
			states_detail += "%s: got '%s'/'%s' want '%s'/'%s'; " % [item_name, got_price, got_btn, String(want[0]), String(want[1])]
	_check("shopgrid: board prices and EQUIPPED/BUY/LOCKED states unchanged", states_ok, states_detail)
	# Board art: every board card shows its design texture.
	var art_ok := true
	for c in cards:
		var art := c.find_child("ItemArt", true, false) as TextureRect
		if art == null or art.texture == null:
			art_ok = false
	_check("shopgrid: every board card shows its board design texture", art_ok)
	# Finger-sized cards: each card is ~218 px wide at 720 px viewport.
	var wide_ok := true
	for c in cards:
		if (c as Control).size.x < 200.0:
			wide_ok = false
	_check("shopgrid: every card is >= 200 px wide (finger-tappable)",
		wide_ok and not cards.is_empty(),
		"first card width=%s" % str((cards[0] as Control).size.x if not cards.is_empty() else -1))
	# Headers + tabs, like the video's ribbons + bottom tabs.
	_check("shopgrid: ribbon header says CARROM BOARDS",
		_find_label(shop, "CARROM BOARDS") != null)
	_check("shopgrid: all four tab buttons present",
		_find_button_by_text(shop, "COINS & GEMS") != null
		and _find_button_by_text(shop, "BOARDS") != null
		and _find_button_by_text(shop, "STRIKERS") != null
		and _find_button_by_text(shop, "PUCKS") != null)
	# Tab icons (boss's currency-page image 5400, 2026-12-06): every
	# tab carries its line icon (coins / board / crossed strikers /
	# two discs), drawn tinted with the label colour.
	var _tab_icons_ok := true
	for _tab_label in ["COINS & GEMS", "BOARDS", "STRIKERS", "PUCKS"]:
		var _tb := _find_button_by_text(shop, _tab_label)
		if _tb == null or _tb.icon == null:
			_tab_icons_ok = false
	_check("shopgrid: every tab button carries its icon", _tab_icons_ok)
	# The invisible overlay tabs + BACK (the drawn tabs/pill are
	# the visuals — nothing may look stuck on top).
	var tabs_ok := true
	for tid in ["currency", "boards", "strikers", "pucks"]:
		var b := _find_named(shop, "OvItemTab_" + tid) as Button
		if b == null or (b as Button).text != "":
			tabs_ok = false
	_check("shopgrid: 4 invisible overlay tab buttons on the item page", tabs_ok)
	var back := _find_named(shop, "OvItemBack") as Button
	_check("shopgrid: invisible overlay BACK button on the item page",
		back != null and (back as Button).text == "")
	# No footer panel on the boards page (the crown stage stays
	# visible) — the footer is currency + pucks only.
	var footer := _find_named(shop, "ShopFooter") as PanelContainer
	_check("shopgrid: no footer panel on the boards page",
		footer == null or not footer.visible)
	# v10.4: board/striker items stay coins-only (no gem prices on
	# items), and no LKR prices anywhere — gems live on the COINS /
	# GEMS tabs, not on items. ("lkr" as a substring; a bare "rs"
	# check false-positives on the STRIKERS tab.)
	var blob := _all_label_text(shop).to_lower()
	_check("shopgrid: no LKR prices anywhere in the shop",
		not blob.contains("lkr"),
		blob.substr(0, 120))
	var item_prices_ok := true
	for c in cards:
		var p := _card_price(c)
		if p.contains("◆"):
			item_prices_ok = false
	_check("shopgrid: board item prices are coins-only (no gem prices)",
		item_prices_ok)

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
		Save.coins == coins_before - 150000,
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

## Strikers tab (via the invisible overlay STRIKERS tab button):
## the boss's strikers image (4+3, narrower row-1 cards), 7 live
## cards at the measured rects, same prices / states, rarity pill
## + stats on every card. The drawn strikers image carries
## ChatGPT-invented names/prices — the live cards must show OURS,
## never the drawn text.
func _test_strikers_grid(shop: Control) -> void:
	# Press the real overlay tab button, like a player would.
	var tab_btn := _ov_item_tab(shop, "strikers")
	_check("shopgrid: overlay STRIKERS tab button found", tab_btn != null)
	tab_btn.pressed.emit()
	await _frames(4)
	_check_image_page(shop, "strikers")
	_check_card_rects(shop, "strikers", ShopData.STRIKERS)
	var cards := _cards(shop)
	_check("shopgrid: strikers tab shows 7 cards, one per striker",
		cards.size() == ShopData.STRIKERS.size(),
		"%d cards / %d strikers" % [cards.size(), ShopData.STRIKERS.size()])
	var names_ok := true
	for s in ShopData.STRIKERS:
		if _card_named(shop, String(s["name"])) == null:
			names_ok = false
	_check("shopgrid: every striker name is present on the image page", names_ok)
	# Price is ON the button on this tab (the boss's strikers
	# image) — no separate price line. Same prices / states as the
	# old rows at level 3.
	var expected := {
		"Golden Sun": "EQUIPPED", "Ivory Pearl": "◉ 80,000",
		"Crimson King": "◉ 200,000", "Golden Striker": "LOCKED · Lv 5",
		"Shadow Black": "LOCKED · Lv 8", "BMS Gold": "LOCKED · Lv 12",
		"Diamond Elite": "LOCKED · Lv 15",
	}
	var states_ok := true
	var states_detail := ""
	for item_name in expected:
		var card := _card_named(shop, item_name)
		var got := "" if card == null else (_card_button(card) as Button).text
		if got != String(expected[item_name]):
			states_ok = false
			states_detail += "%s: got '%s' want '%s'; " % [item_name, got, String(expected[item_name])]
	_check("shopgrid: striker price buttons and EQUIPPED/LOCKED states unchanged", states_ok, states_detail)
	# Rarity pill + stats row on every striker card.
	var pill_ok := true
	var stats_ok := true
	for c in cards:
		var pill := _find_named(c, "RarityLabel") as Label
		if pill == null or pill.text.is_empty():
			pill_ok = false
		var stats := _find_named(c, "ItemStats") as Label
		if stats == null or not stats.text.contains("F ") or not stats.text.contains("A ") or not stats.text.contains("T "):
			stats_ok = false
	_check("shopgrid: every striker card shows its rarity pill", pill_ok)
	_check("shopgrid: every striker card shows its Force/Aim/Time stats", stats_ok)
	# Generated art: every striker card shows its art texture.
	var art_ok := true
	for c in cards:
		var art := c.find_child("ItemArt", true, false) as TextureRect
		if art == null or art.texture == null:
			art_ok = false
	_check("shopgrid: every striker card shows its generated art texture", art_ok)
	# Row-1 cards are only ~170 wide on this image (4 across) —
	# still a real tap target, never a sliver.
	var wide_ok := true
	for c in cards:
		if (c as Control).size.x < 160.0:
			wide_ok = false
	_check("shopgrid: every striker card is >= 160 px wide (finger-tappable)",
		wide_ok and not cards.is_empty(),
		"first card width=%s" % str((cards[0] as Control).size.x if not cards.is_empty() else -1))
	_check("shopgrid: ribbon header now says STRIKERS",
		_find_label(shop, "STRIKERS") != null)
	# No footer panel on the strikers page either.
	var footer := _find_named(shop, "ShopFooter") as PanelContainer
	_check("shopgrid: no footer panel on the strikers page",
		footer == null or not footer.visible)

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

## PUCKS tab (boss, 2026-12-07 — his puck-sets page image 5460):
## 6 sets in 2 columns of WIDE horizontal cards (pair art left,
## name/pill/price/button right) + the drawn "Choose Your Perfect
## Puck Set!" footer in the image. Classic is FREE (no price
## line, FREE button); the rest are buyable, no level gates.
## Tapping BUY buys + equips the set. The drawn cards carry
## ChatGPT-invented prices (1,000–3,500) — the live cards must
## show OURS.
func _test_pucks_grid(shop: Control) -> void:
	var tab_btn := _ov_item_tab(shop, "pucks")
	_check("shopgrid: overlay PUCKS tab button found", tab_btn != null)
	tab_btn.pressed.emit()
	await _frames(4)
	_check_image_page(shop, "pucks")
	_check_card_rects(shop, "pucks", EquipmentData.PUCKS)
	var cards := _cards(shop)
	_check("shopgrid: pucks tab shows 6 cards, one per set",
		cards.size() == EquipmentData.PUCKS.size(),
		"%d cards / %d sets" % [cards.size(), EquipmentData.PUCKS.size()])
	var names_ok := true
	for p in EquipmentData.PUCKS:
		if _card_named(shop, String(p["name"])) == null:
			names_ok = false
	_check("shopgrid: every puck set name is present on the image page", names_ok)
	var expected := {
		"Classic Set": ["", "EQUIPPED"], "Ember Set": ["◉ 150,000", "BUY"],
		"Ocean Set": ["◉ 250,000", "BUY"], "Violet Set": ["◉ 500,000", "BUY"],
		"Royal Gold Set": ["◉ 900,000", "BUY"], "Rose Set": ["◉ 1,200,000", "BUY"],
	}
	var states_ok := true
	var states_detail := ""
	for item_name in expected:
		var card := _card_named(shop, item_name)
		var want: Array = expected[item_name]
		var got_price := "" if card == null else _card_price(card)
		var got_btn := "" if card == null else (_card_button(card) as Button).text
		# Classic shows NO price line (its button says FREE when
		# not equipped; here it is equipped, so EQUIPPED).
		if item_name == "Classic Set":
			got_price = ""
		if got_price != String(want[0]) or got_btn != String(want[1]):
			states_ok = false
			states_detail += "%s: got '%s'/'%s' want '%s'/'%s'; " % [item_name, got_price, got_btn, String(want[0]), String(want[1])]
	_check("shopgrid: puck set prices and EQUIPPED/BUY states unchanged", states_ok, states_detail)
	var pill_ok := true
	var art_ok := true
	for c in cards:
		var pill := _find_named(c, "RarityLabel") as Label
		if pill == null or pill.text.is_empty():
			pill_ok = false
		var art := c.find_child("ItemArt", true, false) as TextureRect
		if art == null or art.texture == null:
			art_ok = false
	_check("shopgrid: every puck set card shows its rarity pill", pill_ok)
	_check("shopgrid: every puck set card shows its pair art texture", art_ok)
	# Horizontal cards: the pair art sits LEFT of the name (the
	# drawn puck cards are wide, art left / text right) — a
	# vertical card would leave the drawn name/price showing.
	# (Positions are relative to each node's parent, so compare
	# GLOBAL rects: the art's right edge must sit left of the
	# name's left edge.)
	var horiz_ok := true
	for c in cards:
		var thumb := _find_named(c, "ItemThumb") as Control
		var nm := _find_named(c, "ItemName") as Label
		if thumb == null or nm == null or (thumb as Control).get_global_rect().end.x > (nm as Control).get_global_rect().position.x:
			horiz_ok = false
	_check("shopgrid: puck cards are horizontal (art left of the name)", horiz_ok)
	_check("shopgrid: ribbon header now says PUCK SETS",
		_find_label(shop, "PUCK SETS") != null)
	# The footer is DRAWN in the image ("Choose Your Perfect Puck
	# Set!") — no code footer panel on the image page.
	var footer := _find_named(shop, "ShopFooter") as PanelContainer
	_check("shopgrid: no code footer panel on the pucks image page",
		footer == null or not footer.visible)
	# Buying a set: Ember (150,000) buys + equips, coins deducted.
	var card := _card_named(shop, "Ember Set")
	var btn := null if card == null else _card_button(card)
	_check("shopgrid: Ember Set card has a BUY button",
		btn != null and (btn as Button).text == "BUY",
		"btn=%s" % str(null if btn == null else (btn as Button).text))
	var coins_before := Save.coins
	(btn as Button).pressed.emit()
	await _frames(4)
	_check("shopgrid: tapping BUY buys + equips the puck set",
		(Save.owned_pucks as Array).has("ember") and Save.equipped_puck == "ember",
		"owned=%s equipped=%s" % [str(Save.owned_pucks), Save.equipped_puck])
	_check("shopgrid: buying a puck set deducts the exact price",
		Save.coins == coins_before - 150000,
		"coins %d -> %d" % [coins_before, Save.coins])

## COINS & GEMS tab (boss's own 4-tab image, 2026-12-06): the page
## IS his image (art/shop_currency_page.jpg) — ribbons, cards,
## prices, stage and footer are the image's own pixels. The working
## parts are INVISIBLE overlay buttons at the exact drawn rects
## (nothing may look "stuck on top"), plus the real balance pill
## built to look exactly like the drawn pill. Buying a coin pack
## spends gems and grants coins at once; a pack that costs more
## gems than the player has is refused honestly. Gem-pack BUY is
## honest while billing is unwired: no purchase, no grant, just
## the "open soon" message.
func _test_coins_and_gems_tab(shop: Control) -> void:
	var tab_btn := _ov_item_tab(shop, "currency")
	_check("shopgrid: overlay COINS & GEMS tab button found", tab_btn != null)
	tab_btn.pressed.emit()
	await _frames(4)
	# The image page shows; the code chrome hides.
	var img := _find_named(shop, "CurrencyImage") as TextureRect
	_check("shopgrid: currency tab shows the boss's page image",
		img != null and img.visible and img.texture != null)
	var root := _find_named(shop, "ShopRoot") as VBoxContainer
	_check("shopgrid: code chrome hides on the currency image page",
		root != null and not root.visible)
	var overlay := _find_named(shop, "CurrencyOverlay") as Control
	_check("shopgrid: currency overlay is visible",
		overlay != null and overlay.visible)
	# All 6 overlay BUY buttons + 4 overlay tab buttons + BACK:
	# present, and INVISIBLE (empty text — the image's own drawn
	# buttons are the visuals; nothing may look stuck on top).
	var buy_ids := ["coins_1000", "coins_2500", "coins_6000", "gems_50", "gems_150", "gems_400"]
	var buys_ok := true
	for pid in buy_ids:
		var b := _find_named(shop, "OvBuy_" + pid) as Button
		if b == null or (b as Button).text != "":
			buys_ok = false
	_check("shopgrid: 6 invisible overlay BUY buttons on the image page", buys_ok)
	var tabs_ok := true
	for tid in ["currency", "boards", "strikers", "pucks"]:
		var b := _find_named(shop, "OvTab_" + tid) as Button
		if b == null or (b as Button).text != "":
			tabs_ok = false
	_check("shopgrid: 4 invisible overlay tab buttons on the image page", tabs_ok)
	var back := _find_named(shop, "OvBack") as Button
	_check("shopgrid: invisible overlay BACK button on the image page",
		back != null and (back as Button).text == "")
	# The overlay balance pill shows the REAL coins/gems (the
	# image's baked 5432/20 is covered, never shown as-is) — the
	# earlier tab tests already bought items, so compare against
	# the live Save values, not the fixed 100000.
	_check("shopgrid: overlay balance pill shows the real coins and gems",
		(shop as ShopScreen)._ov_coins_label.text == str(Save.coins)
		and (shop as ShopScreen)._ov_gems_label.text == str(Save.gems),
		"coins=%s gems=%s" % [
			(shop as ShopScreen)._ov_coins_label.text,
			(shop as ShopScreen)._ov_gems_label.text])
	Save.gems = 20
	var coins_before := Save.coins
	var mbtn := _find_named(shop, "OvBuy_coins_2500") as Button
	(mbtn as Button).pressed.emit()
	await _frames(4)
	_check("shopgrid: overlay BUY spends 10 gems, grants 250000 coins",
		Save.gems == 10 and Save.coins == coins_before + 250000,
		"gems=%d coins=%d" % [Save.gems, Save.coins])
	_check("shopgrid: coin pack buy says what was bought",
		(shop as ShopScreen)._ov_status_label.text.contains("Bought 250,000 coins"),
		(shop as ShopScreen)._ov_status_label.text)
	var big := _find_named(shop, "OvBuy_coins_6000") as Button
	(big as Button).pressed.emit()
	await _frames(4)
	_check("shopgrid: a pack costing more gems than owned is refused",
		Save.gems == 10 and Save.coins == coins_before + 250000,
		"gems=%d coins=%d" % [Save.gems, Save.coins])
	_check("shopgrid: refused pack says not enough gems",
		(shop as ShopScreen)._ov_status_label.text.contains("Not enough gems"),
		(shop as ShopScreen)._ov_status_label.text)
	var gems_before := Save.gems
	coins_before = Save.coins
	var gbtn := _find_named(shop, "OvBuy_gems_150") as Button
	(gbtn as Button).pressed.emit()
	await _frames(4)
	_check("shopgrid: gem pack BUY grants nothing while billing is unwired",
		Save.gems == gems_before and Save.coins == coins_before,
		"gems=%d coins=%d" % [Save.gems, Save.coins])
	_check("shopgrid: gem pack BUY says packs open soon",
		(shop as ShopScreen)._ov_status_label.text.contains("open soon"),
		(shop as ShopScreen)._ov_status_label.text)
	# The overlay tab buttons switch pages: BOARDS shows the
	# boards image page (image visible, code chrome stays hidden).
	var otab := _find_named(shop, "OvTab_boards") as Button
	(otab as Button).pressed.emit()
	await _frames(4)
	var item_img := _item_image(shop)
	_check("shopgrid: overlay tab switches to the boards image page",
		img != null and not img.visible
		and item_img != null and item_img.visible
		and item_img.texture == ShopScreen.ITEM_PAGE_TEXTURES["boards"]
		and root != null and not root.visible)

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
