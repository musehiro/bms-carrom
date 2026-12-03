class_name ShopScreen
extends Control

## Coins-only shop (design doc 6.4): 6 boards + 7 strikers. No real-money
## purchases in v1. Items unlock by level and price; stat differences are
## small and capped (+15%).
##
## v10.1 shop-grid: the screen is a 3-COLUMN GRID of item cards, like
## the video's shop (orange ribbon section headers, 3 cards across,
## item art on top, name + price below) — not rows. Same content,
## same prices, same USING states, same buy/equip flow; only the
## layout changed. 6 boards = 2 rows, 7 strikers = 3 rows (scrolls).

signal closed

var _coins_label: Label
var _grid: GridContainer
var _section_ribbon: HBoxContainer = null # v10.1 ribbon header
var _section_title: Label = null # the ribbon's title Label
var _tab := "boards"
# v8 home audit: the tab buttons, so the active tab can be styled to
# match the tab shown (Equipment -> boards, Store -> strikers).
var _boards_tab: Button = null
var _strikers_tab: Button = null
## Which tab the shop opens on — the home bottom nav lands
## Equipment on "boards" and Store on "strikers" (one shop screen,
## two sections). Main sets this before add_child.
var start_tab := "boards"

## 3 cards across 720 px: root margins 20 px each side leave 680 px.
## The ScrollContainer reserves 8 px for its vertical scrollbar in
## its minimum size, so the grid itself must stay <= 672 px wide —
## 3 x 216 + 2 x 10 gutters = 668 — or the root VBox grows past
## 680 and the BACK button slides off the right edge (708, caught
## by the windows-look suite). 216 px per card is still wide enough
## for a finger tap at phone size, and the video's grid is 3 across.
const GRID_COLUMNS := 3
const GRID_CARD_WIDTH := 216.0
const GRID_SEPARATION := 10.0

## One item card: a code-drawn preview of the item (mini board /
## striker disc, in the item's own colours — the reference's shop
## shows the item, never bare text), then name + description + the
## price / state line + its button, stacked vertically. Look pass
## (v10.1): the rows used to be bare text, which read empty next to
## the reference's chest cards.
class ItemThumb:
	extends Control
	var kind := "board" # board | striker
	var col_a := Color(0.88, 0.71, 0.47)
	var col_b := Color(0.42, 0.22, 0.11)
	var col_c := Color(0.85, 0.16, 0.16)
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		if kind == "striker":
			var c := size * 0.5
			var r := minf(size.x, size.y) * 0.42
			draw_circle(c, r, col_a)
			draw_arc(c, r, 0, TAU, 32, col_b, 4.0, true)
			draw_circle(c, r * 0.28, col_b)
			return
		var sb := StyleBoxFlat.new()
		sb.bg_color = col_a
		sb.border_color = col_b
		sb.set_border_width_all(3)
		sb.set_corner_radius_all(8)
		draw_style_box(sb, Rect2(Vector2.ZERO, size))
		var m := 10.0
		for p in [Vector2(m, m), Vector2(size.x - m, m), Vector2(m, size.y - m), Vector2(size.x - m, size.y - m)]:
			draw_circle(p, 4.5, Color(0.08, 0.06, 0.05))
		draw_circle(size * 0.5, 4.5, col_c)

func _ready() -> void:
	UiKit.full_rect(self)
	# v10.1: deep-red menu background (video shop header), not flat dark.
	add_child(UiKit.red_gradient_background())
	var root := VBoxContainer.new()
	UiKit.full_rect(root)
	root.offset_left = 20
	root.offset_right = -20
	root.offset_top = 14
	root.offset_bottom = -14
	root.add_theme_constant_override("separation", 12)
	add_child(root)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	var title := UiKit.gold_title("SHOP", 44)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	top.add_child(title)
	_coins_label = Label.new()
	_coins_label.add_theme_font_size_override("font_size", 24)
	_coins_label.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	top.add_child(_coins_label)
	var back := UiKit.dark_button("BACK", 22)
	# v10.1 look fix: the button's native minimum is just the bare
	# text width, so the pill squeezed to ~53 px and "BACK" touched
	# both edges. Give it real horizontal padding.
	back.custom_minimum_size = Vector2(110, 68)
	back.pressed.connect(func() -> void: closed.emit())
	top.add_child(back)
	root.add_child(top)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 12)
	var b_tab := UiKit.gold_button("BOARDS", 24)
	b_tab.custom_minimum_size = Vector2(0, 72)
	b_tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_tab.pressed.connect(func() -> void: _set_tab("boards"))
	tabs.add_child(b_tab)
	var s_tab := UiKit.dark_button("STRIKERS", 24)
	s_tab.custom_minimum_size = Vector2(0, 72)
	s_tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s_tab.pressed.connect(func() -> void: _set_tab("strikers"))
	tabs.add_child(s_tab)
	_boards_tab = b_tab
	_strikers_tab = s_tab
	root.add_child(tabs)
	# v10.1: orange ribbon section header, like the video's
	# "Premium Chests" / "Gems" ribbons — names the section below.
	_section_ribbon = UiKit.ribbon_header("BOARDS", 26)
	_section_title = _section_ribbon.find_child("RibbonTitle", true, false) as Label
	root.add_child(_section_ribbon)
	var scroll := ScrollContainer.new()
	scroll.name = "ShopScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	_grid = GridContainer.new()
	_grid.name = "ShopGrid"
	_grid.columns = GRID_COLUMNS
	_grid.add_theme_constant_override("h_separation", GRID_SEPARATION)
	_grid.add_theme_constant_override("v_separation", GRID_SEPARATION)
	# Shrink-centre: the grid (668) is narrower than the 680 scroll
	# viewport, so centre the 6 px slack instead of leaving it all
	# on the right.
	_grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	scroll.add_child(_grid)
	var note := UiKit.muted_label("Coins only — no real-money purchases. Win matches to earn coins.", 16)
	root.add_child(note)
	_tab = start_tab
	_refresh()

func _set_tab(t: String) -> void:
	_tab = t
	_refresh()

## v8 home audit: the active tab reads active — gold with dark text —
## and the other tab reads inactive (dark blue, white text). Before
## this, opening via Store landed on the strikers list while BOARDS
## still looked like the active tab.
func _style_tabs() -> void:
	if _boards_tab == null or _strikers_tab == null:
		return
	var gold_top: Color = UiKit.TILE_GOLD["top"]
	var gold_bottom: Color = UiKit.TILE_GOLD["bottom"]
	var gold_lip: Color = UiKit.TILE_GOLD["lip"]
	var blue_top: Color = UiKit.TILE_BLUE["top"]
	var blue_bottom: Color = UiKit.TILE_BLUE["bottom"]
	var blue_lip: Color = UiKit.TILE_BLUE["lip"]
	if _tab == "boards":
		_boards_tab.set_colors(gold_top, gold_bottom, gold_lip, UiKit.DARK_TEXT)
		_strikers_tab.set_colors(blue_top, blue_bottom, blue_lip, Color.WHITE)
	else:
		_boards_tab.set_colors(blue_top, blue_bottom, blue_lip, Color.WHITE)
		_strikers_tab.set_colors(gold_top, gold_bottom, gold_lip, UiKit.DARK_TEXT)

func _refresh() -> void:
	_style_tabs()
	if _section_title != null:
		_section_title.text = "BOARDS" if _tab == "boards" else "STRIKERS"
	_coins_label.text = "◉ %d" % Save.coins
	for c in _grid.get_children():
		# Detach BEFORE freeing: queue_free() alone leaves the old
		# card in the tree until end of frame, so a new card with
		# the same "ShopCard_<id>" name would be auto-renamed to
		# "@PanelContainer@N" and lose its name. Detaching frees
		# the name at once; the old card itself is freed later.
		_grid.remove_child(c)
		c.queue_free()
	var items: Array = ShopData.BOARDS if _tab == "boards" else ShopData.STRIKERS
	for item in items:
		var owned: bool = (Save.owned_boards if _tab == "boards" else Save.owned_strikers).has(item["id"])
		var equipped: bool = (Save.equipped_board if _tab == "boards" else Save.equipped_striker) == item["id"]
		var locked := Save.level() < int(item["level"])
		_grid.add_child(_make_card(item, owned, equipped, locked))

## One grid card: art on top, name, description (+ stats for
## strikers), price / state line, full-width action button. Same
## prices, same states, same buy/equip wiring as the old rows.
func _make_card(item: Dictionary, owned: bool, equipped: bool, locked: bool) -> PanelContainer:
	var card := PanelContainer.new()
	# Unique name per item (siblings cannot share a name — Godot
	# would rename the later ones "ShopCard@2" — and tests find
	# cards by this prefix).
	card.name = "ShopCard_" + String(item["id"])
	card.add_theme_stylebox_override("panel", UiKit.window_panel_style(14, 2))
	# Fixed column width: 3 × 216 + 2 × 10 gutters = 668, inside the
	# 680 root width (see the GRID_CARD_WIDTH note: the scrollbar
	# reserve eats the other 12 px).
	card.custom_minimum_size = Vector2(GRID_CARD_WIDTH, 0)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	card.add_child(vb)
	var thumb := ItemThumb.new()
	thumb.name = "ItemThumb"
	if _tab == "boards":
		thumb.kind = "board"
		thumb.col_a = item.get("surface", Color(0.88, 0.71, 0.47))
		thumb.col_b = item.get("frame", Color(0.42, 0.22, 0.11))
		thumb.col_c = item.get("accent", Color(0.85, 0.16, 0.16))
	else:
		thumb.kind = "striker"
		thumb.col_a = item.get("color", Color(0.95, 0.78, 0.28))
		thumb.col_b = item.get("ring", Color(0.85, 0.55, 0.15))
	thumb.custom_minimum_size = Vector2(0, 120)
	thumb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_child(thumb)
	var nm := Label.new()
	nm.name = "ItemName"
	nm.text = item["name"]
	nm.add_theme_font_size_override("font_size", 22)
	nm.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(nm)
	var desc := Label.new()
	desc.text = item["desc"]
	desc.add_theme_font_size_override("font_size", 15)
	desc.add_theme_color_override("font_color", UiKit.MUTED)
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(desc)
	if _tab == "strikers":
		var stats := Label.new()
		stats.text = "Force %d • Aim %d • Time %ds" % [int(item["force"]), int(item["aim"]), int(item["time"])]
		stats.add_theme_font_size_override("font_size", 15)
		stats.add_theme_color_override("font_color", UiKit.MUTED)
		stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vb.add_child(stats)
	var price := Label.new()
	price.name = "ItemPrice"
	price.add_theme_font_size_override("font_size", 20)
	price.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if equipped:
		# Look pass (v10.1): the left label said "EQUIPPED" in
		# green AND the button said "EQUIPPED" — the same word
		# twice in one row. The button carries the state; the
		# label says USING, like the reference's green USING tab.
		price.text = "USING"
		price.add_theme_color_override("font_color", Color(0.4, 0.9, 0.5))
	elif locked:
		price.text = "Unlocks at Lv %d" % int(item["level"])
		price.add_theme_color_override("font_color", UiKit.MUTED)
	elif owned:
		price.text = "Owned"
		price.add_theme_color_override("font_color", UiKit.TEXT)
	else:
		price.text = "◉ %d coins" % int(item["price"])
		price.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	vb.add_child(price)
	var btn: Button
	if equipped:
		btn = UiKit.dark_button("EQUIPPED", 20)
		btn.disabled = true
	elif locked:
		btn = UiKit.dark_button("LOCKED", 20)
		btn.disabled = true
	elif owned:
		btn = UiKit.gold_button("EQUIP", 20)
		var id := String(item["id"])
		btn.pressed.connect(func() -> void: _equip(id))
	else:
		btn = UiKit.gold_button("BUY", 20)
		var id := String(item["id"])
		btn.pressed.connect(func() -> void: _buy(id))
	btn.name = "ItemButton"
	btn.custom_minimum_size = Vector2(0, 52)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_child(btn)
	return card

func _buy(id: String) -> void:
	var item: Dictionary = ShopData.board_by_id(id) if _tab == "boards" else ShopData.striker_by_id(id)
	if Save.level() < int(item["level"]):
		return
	if not Save.spend_coins(int(item["price"])):
		return
	if _tab == "boards":
		Save.owned_boards.append(id)
		Save.equipped_board = id
	else:
		Save.owned_strikers.append(id)
		Save.equipped_striker = id
	Save.save()
	Sfx.win()
	_refresh()

func _equip(id: String) -> void:
	if _tab == "boards":
		Save.equipped_board = id
	else:
		Save.equipped_striker = id
	Save.save()
	Sfx.tap()
	_refresh()
