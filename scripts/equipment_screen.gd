class_name EquipmentScreen
extends Control

## Equipment screen (v10). Four tabs — Strikers / Pucks / Trails /
## Pockets — opened from the home bottom nav (Equipment). No Powers
## tab: we have no powers, and a fake tab would be worse than none.
##
## Strikers are the ShopData strikers (same items, same prices, same
## ownership as the shop — buying here buys there too). Their Force /
## Aim / Time bars are REAL: Force raises max shot power, Aim
## lengthens the aim guide, Time adds seconds to the turn timer in
## solo/tour matches (online turns stay fixed at 25 s for fairness).
## Pucks / Trails / Pockets are labelled "Cosmetic — looks only" on
## every card: a puck SET colours both pieces (light face + dark
## face — each piece one solid colour, queen stays red), trails draw
## a fading trail behind a moving striker, pockets change the pocket
## rim colour.
## Unlock is coins only — no real money, no second currency.
## Pure UI + Save: it only emits `closed`; Main wires the back button.

signal closed

const TABS := ["strikers", "pucks", "trails", "pockets"]
const TAB_TITLES := {"strikers": "Strikers", "pucks": "Pucks", "trails": "Trails", "pockets": "Pockets"}

var _coins_label: Label
var _gems_label: Label # v10.4: gem pill in the top bar, like home
var _collection_label: Label
var _list: VBoxContainer
var _tab := "strikers"
var _tab_buttons: Dictionary = {}
## Which tab the screen opens on — Main sets this before add_child.
var start_tab := "strikers"

func _ready() -> void:
	UiKit.full_rect(self)
	# v10.4 NEON: navy background (the old deep-red menu bg is gone).
	var bg := ColorRect.new()
	bg.color = Color(0.031, 0.051, 0.106) # #080D1B navy
	UiKit.full_rect(bg)
	add_child(bg)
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
	var title := UiKit.gold_title("EQUIPMENT", 44)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	top.add_child(title)
	_coins_label = Label.new()
	_coins_label.add_theme_font_size_override("font_size", 24)
	_coins_label.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	top.add_child(_coins_label)
	_gems_label = Label.new()
	_gems_label.add_theme_font_size_override("font_size", 24)
	_gems_label.add_theme_color_override("font_color", Color(0.0, 0.898, 1.0)) # cyan #00E5FF
	top.add_child(_gems_label)
	var back := UiKit.dark_button("BACK", 22)
	# v10.1 look fix: the button's native minimum is just the bare
	# text width, so the pill squeezed to ~53 px and "BACK" touched
	# both edges. Give it real horizontal padding.
	back.custom_minimum_size = Vector2(110, 68)
	back.pressed.connect(func() -> void: closed.emit())
	top.add_child(back)
	root.add_child(top)
	_collection_label = UiKit.body_label("", 20)
	_collection_label.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	root.add_child(_collection_label)
	# v10.1: gold "Collection Power" ribbon banner, like the video's
	# gold Collection Power banner over the striker grid.
	var power_ribbon := UiKit.ribbon_header("COLLECTION POWER", 24)
	root.add_child(power_ribbon)
	var note := UiKit.muted_label("Striker bars are real: Force = shot power, Aim = guide length, Time = seconds per turn (solo & tour; online turns are fixed 25s). Pucks, trails and pockets are looks only.", 16)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(note)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	for tab_id in TABS:
		var b := UiKit.dark_button(String(TAB_TITLES[tab_id]).to_upper(), 20)
		b.custom_minimum_size = Vector2(0, 64)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var captured: String = tab_id
		b.pressed.connect(func() -> void: _set_tab(captured))
		tabs.add_child(b)
		_tab_buttons[tab_id] = b
	root.add_child(tabs)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 10)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)
	var foot := UiKit.muted_label("Coins only — no real-money purchases. Win matches to earn coins.", 16)
	root.add_child(foot)
	_tab = start_tab
	_refresh()

func _set_tab(t: String) -> void:
	_tab = t
	_refresh()

func _style_tabs() -> void:
	for tab_id in _tab_buttons.keys():
		var b: Button = _tab_buttons[tab_id]
		if not (b is ThreeDButton):
			continue
		var tb := b as ThreeDButton
		if tab_id == _tab:
			tb.set_colors(UiKit.TILE_GOLD["top"], UiKit.TILE_GOLD["bottom"], ThreeDButton.lip_for(UiKit.TILE_GOLD["bottom"]), UiKit.DARK_TEXT)
		else:
			tb.set_colors(UiKit.TILE_BLUE["top"], UiKit.TILE_BLUE["bottom"], UiKit.TILE_BLUE["lip"], Color.WHITE)

func _owned_array() -> Array:
	match _tab:
		"pucks":
			return Save.owned_pucks
		"trails":
			return Save.owned_trails
		"pockets":
			return Save.owned_pockets
		_:
			return Save.owned_strikers

func _equipped_id() -> String:
	match _tab:
		"pucks":
			return Save.equipped_puck
		"trails":
			return Save.equipped_trail
		"pockets":
			return Save.equipped_pocket
		_:
			return Save.equipped_striker

func _refresh() -> void:
	_style_tabs()
	_coins_label.text = "◉ %d" % Save.coins
	_gems_label.text = "◆ %d" % Save.gems
	_collection_label.text = "Collection: %d/%d owned" % [
		EquipmentData.owned_count(Save.owned_strikers, Save.owned_pucks, Save.owned_trails, Save.owned_pockets),
		EquipmentData.total_items()]
	for c in _list.get_children():
		c.queue_free()
	var items: Array = EquipmentData.items_for(_tab)
	var owned: Array = _owned_array()
	var equipped: String = _equipped_id()
	for item in items:
		_list.add_child(_item_card(item, owned.has(item["id"]), equipped == item["id"]))

## One item card: a small code-drawn preview of the item (striker
## disc / puck pair / trail swatch / pocket rim, in the item's own
## colours — the reference's equipment shows the item, never bare
## text), then name + rarity badge, description, striker stat bars
## (with the honest effect line) or the cosmetic label, and the
## price / state row with its button. Look pass (v10.1).
class ItemThumb:
	extends Control
	var kind := "disc" # disc | pucks | trail | pocket
	var col_a := Color(0.95, 0.78, 0.28)
	var col_b := Color(0.85, 0.55, 0.15)
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var c := size * 0.5
		match kind:
			"pucks":
				# The set's own colours (EquipmentData.PUCKS) — the
				# two circles ARE the set's light + dark faces.
				draw_circle(c + Vector2(-16, 0), 15, col_a)
				draw_arc(c + Vector2(-16, 0), 15, 0, TAU, 24, col_a.darkened(0.25), 2.0, true)
				draw_circle(c + Vector2(16, 0), 15, col_b)
				draw_arc(c + Vector2(16, 0), 15, 0, TAU, 24, col_b.lightened(0.35), 2.0, true)
			"trail":
				if col_a.a <= 0.0:
					draw_arc(c, 22, 0, TAU, 32, Color(0.80, 0.86, 0.84, 0.7), 3.0, true)
					draw_line(c + Vector2(-15, 15), c + Vector2(15, -15), Color(0.80, 0.86, 0.84, 0.7), 3.0, true)
				else:
					for i in range(3):
						var p := c + Vector2(-22 + float(i) * 22.0, 0)
						draw_circle(p, 9.0 - float(i) * 2.0, Color(col_a, 1.0 - float(i) * 0.3))
			"pocket":
				draw_circle(c, 24, Color(0.08, 0.06, 0.05))
				draw_arc(c, 24, 0, TAU, 32, col_a, 6.0, true)
				draw_circle(c, 10, Color(0.15, 0.12, 0.10))
			_:
				var r := minf(size.x, size.y) * 0.42
				draw_circle(c, r, col_a)
				draw_arc(c, r, 0, TAU, 32, col_b, 4.0, true)
				draw_circle(c, r * 0.28, col_b)

func _item_card(item: Dictionary, is_owned: bool, is_equipped: bool) -> PanelContainer:
	var panel := PanelContainer.new()
	if is_equipped:
		# Neon (reference equipment.png): the equipped item's card
		# gets a gold border with a cyan glow; the "USING" label
		# below is the green equipped indicator.
		var style := UiKit.window_panel_style(14, 2)
		style.border_color = UiKit.GOLD
		style.shadow_color = Color(0.0, 0.898, 1.0, 0.35) # cyan glow
		style.shadow_size = 8
		panel.add_theme_stylebox_override("panel", style)
	else:
		panel.add_theme_stylebox_override("panel", UiKit.window_panel_style(14, 2))
	var outer := HBoxContainer.new()
	outer.add_theme_constant_override("separation", 12)
	panel.add_child(outer)
	var thumb := ItemThumb.new()
	thumb.name = "ItemThumb"
	match _tab:
		"pucks":
			thumb.kind = "pucks"
			thumb.col_a = item.get("white", Color(0.96, 0.94, 0.90))
			thumb.col_b = item.get("black", Color(0.12, 0.11, 0.12))
		"trails":
			thumb.kind = "trail"
			thumb.col_a = item.get("color", Color(0, 0, 0, 0))
		"pockets":
			thumb.kind = "pocket"
			thumb.col_a = item.get("rim", Color(0.85, 0.16, 0.14))
		_:
			thumb.kind = "disc"
			thumb.col_a = item.get("color", Color(0.95, 0.78, 0.28))
			thumb.col_b = item.get("ring", Color(0.85, 0.55, 0.15))
	thumb.custom_minimum_size = Vector2(72, 72)
	thumb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	outer.add_child(thumb)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 6)
	outer.add_child(vb)
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 10)
	var nm := Label.new()
	nm.text = String(item["name"])
	nm.add_theme_font_size_override("font_size", 26)
	nm.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_row.add_child(nm)
	var rarity: String = EquipmentData.striker_rarity(String(item["id"])) if _tab == "strikers" else String(item.get("rarity", "Classic"))
	var badge := Label.new()
	badge.text = "◆ %s" % rarity.to_upper()
	badge.add_theme_font_size_override("font_size", 18)
	badge.add_theme_color_override("font_color", EquipmentData.rarity_color(rarity))
	name_row.add_child(badge)
	vb.add_child(name_row)
	vb.add_child(UiKit.body_label(String(item["desc"]), 19))
	if _tab == "strikers":
		vb.add_child(_stat_row("Force", int(item["force"]), 115))
		vb.add_child(_stat_row("Aim", int(item["aim"]), 115))
		vb.add_child(_stat_row("Time", int(item["time"]), 29) # Dec 18: 25s base, best disc 29s = bar max)
		var eff := UiKit.muted_label(_striker_effect_text(item), 16)
		eff.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vb.add_child(eff)
	else:
		vb.add_child(UiKit.muted_label("Cosmetic — looks only", 16))
	var row := HBoxContainer.new()
	var price := Label.new()
	price.add_theme_font_size_override("font_size", 22)
	var locked := _tab == "strikers" and Save.level() < int(item.get("level", 1))
	if is_equipped:
		# Look pass (v10.1): same double "EQUIPPED" as the shop —
		# the button carries the state, the label says USING.
		price.text = "USING"
		price.add_theme_color_override("font_color", Color(0.4, 0.9, 0.5))
	elif locked:
		price.text = "Unlocks at Lv %d" % int(item.get("level", 1))
		price.add_theme_color_override("font_color", UiKit.MUTED)
	elif is_owned:
		price.text = "Owned"
		price.add_theme_color_override("font_color", UiKit.TEXT)
	else:
		price.text = "◉ %d coins" % int(item["price"])
		price.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	price.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(price)
	var btn: Button
	if is_equipped:
		btn = UiKit.dark_button("EQUIPPED", 20)
		btn.disabled = true
	elif locked:
		btn = UiKit.dark_button("LOCKED", 20)
		btn.disabled = true
	elif is_owned:
		btn = UiKit.gold_button("EQUIP", 20)
		var id := String(item["id"])
		btn.pressed.connect(func() -> void: _equip(id))
	else:
		btn = UiKit.gold_button("BUY", 20)
		var id := String(item["id"])
		btn.pressed.connect(func() -> void: _buy(id))
	btn.custom_minimum_size = Vector2(150, 48)
	row.add_child(btn)
	vb.add_child(row)
	return panel

## Honest effect line for a striker, against the Classic baseline
## (Force 100 = standard power, Aim 100 = standard guide, Time
## 25 s = standard turn, Dec 18). Only real differences are named.
static func _striker_effect_text(item: Dictionary) -> String:
	var parts: Array = []
	var force := int(item.get("force", 100)) - 100
	var aim := int(item.get("aim", 100)) - 100
	var time := int(item.get("time", 25)) - 25
	if force != 0:
		parts.append("%+d%% shot power" % force)
	if aim != 0:
		parts.append("%+d%% aim-guide length" % aim)
	if time != 0:
		parts.append("%+ds per turn (solo & tour)" % time)
	if parts.is_empty():
		return "Standard power, guide and turn time."
	return "Effect: " + ", ".join(parts) + "."

## One segmented stat bar: name + 10 segments + value (same honest
## bars as the Profile screen).
func _stat_row(stat_name: String, value: int, max_value: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var key := Label.new()
	key.text = stat_name
	key.add_theme_font_size_override("font_size", 16)
	key.add_theme_color_override("font_color", UiKit.TEXT)
	key.custom_minimum_size = Vector2(52, 0)
	row.add_child(key)
	var segs := HBoxContainer.new()
	segs.add_theme_constant_override("separation", 2)
	segs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	segs.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(segs)
	var filled := clampi(int(roundf(float(value) / float(maxi(1, max_value)) * 10.0)), 0, 10)
	for i in range(10):
		var seg := ColorRect.new()
		seg.color = Color(0.35, 0.85, 0.35) if i < filled else Color(0.22, 0.15, 0.10)
		seg.custom_minimum_size = Vector2(0, 12)
		seg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		segs.add_child(seg)
	var val := Label.new()
	val.text = str(value)
	val.add_theme_font_size_override("font_size", 16)
	val.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	val.custom_minimum_size = Vector2(36, 0)
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(val)
	return row

func _buy(id: String) -> void:
	var item: Dictionary = _item_by_id(id)
	if item.is_empty():
		return
	if _tab == "strikers" and Save.level() < int(item.get("level", 1)):
		return
	if not Save.spend_coins(int(item["price"])):
		return
	match _tab:
		"pucks":
			Save.owned_pucks.append(id)
			Save.equipped_puck = id
		"trails":
			Save.owned_trails.append(id)
			Save.equipped_trail = id
		"pockets":
			Save.owned_pockets.append(id)
			Save.equipped_pocket = id
		_:
			Save.owned_strikers.append(id)
			Save.equipped_striker = id
	Save.save()
	Sfx.win()
	_refresh()

## Equip only what is owned — an unowned id is refused silently
## (the button for it never says EQUIP in the first place).
func _equip(id: String) -> void:
	if not _owned_array().has(id):
		return
	match _tab:
		"pucks":
			Save.equipped_puck = id
		"trails":
			Save.equipped_trail = id
		"pockets":
			Save.equipped_pocket = id
		_:
			Save.equipped_striker = id
	Save.save()
	Sfx.tap()
	_refresh()

func _item_by_id(id: String) -> Dictionary:
	for item in EquipmentData.items_for(_tab):
		if item["id"] == id:
			return item
	return {}
