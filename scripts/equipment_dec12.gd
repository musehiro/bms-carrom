class_name EquipmentDec12
extends Control

## Dec 14 night rebuild: Equipment with top tabs
## Strikers / Boards / Pucks / Powers (no Trails page — the trail
## comes with the striker; Pockets cancelled). Scrollable 2-column
## grids, royal cards, Cinzel, user's back button. Tapping a
## striker opens its performance modal (FORCE/AIM/TIME/SPIN + BUY)
## with the animated trail attached to the disc side.

signal closed

var tab := 0
var _content: ScrollContainer
var _coin_label: Label
var _title_label: Label
var _tab_btns: Array = []
const TABS := ["Strikers", "Boards", "Pucks", "Powers"]

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	size = get_viewport_rect().size
	# Dec 15 v124: his page exactly — palace background, title in
	# his red banner (STRIKERS / BOARDS / PUCKS / POWERS), his
	# banner tab buttons on top, the big ornate gold panel behind
	# the scrollable ornate cards, gold price button on every card.
	RoyalUi.page_bg(self)
	RoyalUi.back_button(self, func() -> void: emit_signal("closed"))
	_title_label = RoyalUi.title(self, "STRIKERS", 34, 44, 268.0)
	_coin_label = RoyalUi.coin_pill(self)
	_refresh_coins()
	var tw := (size.x - 48.0) / 4.0
	for i in range(4):
		var b := RoyalUi.button(TABS[i].to_upper(), 25)
		b.position = Vector2(24 + i * tw, 122)
		b.size = Vector2(tw - 8, 74)
		var idx := i
		b.pressed.connect(func() -> void:
			tab = idx
			_rebuild())
		add_child(b)
		_tab_btns.append(b)
	RoyalUi.ornate_panel(self, Rect2(12, 206, size.x - 24, size.y - 218))
	_content = ScrollContainer.new()
	_content.position = Vector2(30, 232)
	_content.size = Vector2(size.x - 60, size.y - 272)
	_content.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_content)
	_rebuild()

func _refresh_coins() -> void:
	var sv = get_node_or_null("/root/Save")
	_coin_label.text = RoyalUi.fmt_full(int(sv.coins)) if sv else "0"

func _items() -> Array:
	var out: Array = []
	match tab:
		0:
			for i in range(20):
				out.append(ShopData.striker20(i))
		1:
			for i in range(20):
				out.append(ShopData.board20(i))
		2:
			for i in range(20):
				out.append(ShopData.puck20(i))
		3:
			for p in ShopData.POWERS:
				var d: Dictionary = p.duplicate()
				d["art"] = "res://art/royal/powers/%s.png" % d["id"]
				out.append(d)
	return out

func _owned(id: String) -> bool:
	var sv = get_node_or_null("/root/Save")
	if sv == null:
		return id in ["striker01", "board01", "puckset01"]
	match tab:
		0: return sv.owned_strikers.has(id)
		1: return sv.owned_boards.has(id)
		2: return sv.owned_pucks.has(id)
		_: return sv.owned_powers.has(id)

func _equipped_id() -> String:
	var sv = get_node_or_null("/root/Save")
	if sv == null:
		return ""
	match tab:
		0: return sv.equipped_striker
		1: return sv.equipped_board
		2: return sv.equipped_puck
		_: return ""

func _rebuild() -> void:
	if _title_label != null:
		_title_label.text = TABS[tab].to_upper()
	for i in range(4):
		var b: Button = _tab_btns[i]
		# Selected tab = his gold button (dark text), others his
		# red banner button (gold text).
		var bg := RoyalUi.GREEN if i == tab else RoyalUi.DEEP_RED
		var fg := RoyalUi.DARK_TEXT if i == tab else RoyalUi.GOLD_LIGHT
		b.add_theme_stylebox_override("normal", RoyalUi.card_style(bg, 22, 3))
		b.add_theme_stylebox_override("hover", RoyalUi.card_style(bg, 22, 3))
		b.add_theme_stylebox_override("pressed", RoyalUi.card_style(bg, 22, 3))
		b.add_theme_color_override("font_color", fg)
		b.add_theme_color_override("font_hover_color", fg)
		b.add_theme_color_override("font_pressed_color", fg)
	for c in _content.get_children():
		c.queue_free()
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 18)
	grid.custom_minimum_size = Vector2(size.x - 108, 0)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 6)
	margin.add_theme_constant_override("margin_right", 6)
	margin.add_theme_constant_override("margin_bottom", 30)
	margin.add_child(grid)
	_content.add_child(margin)
	var card_w := (size.x - 108.0 - 18.0) / 2.0
	for it in _items():
		grid.add_child(_make_card(it, card_w))
	_refresh_coins()

func _make_card(it: Dictionary, card_w: float) -> Control:
	var card_h := 378.0 if tab != 1 else 428.0
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(card_w, card_h)
	# His ornate gold card frame, exactly as supplied.
	var panel := TextureRect.new()
	panel.texture = RoyalUi.CARD_FRAME_TEX
	panel.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	panel.stretch_mode = TextureRect.STRETCH_SCALE
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(panel)
	var img := TextureRect.new()
	img.texture = load(it["art"])
	img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	img.position = Vector2(30, 80)
	img.size = Vector2(card_w - 60, card_h - 214)
	img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(img)
	if tab == 0:
		img.pivot_offset = img.size * 0.5
		var tw := create_tween().bind_node(img).set_loops()
		tw.tween_property(img, "scale", Vector2(1.045, 1.045), 1.1).set_trans(Tween.TRANS_SINE)
		tw.tween_property(img, "scale", Vector2.ONE, 1.1).set_trans(Tween.TRANS_SINE)
	var name_l := RoyalUi.label(str(it["name"]).to_upper(), 25, RoyalUi.GOLD_LIGHT)
	name_l.position = Vector2(14, 36)
	name_l.size = Vector2(card_w - 28, 38)
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	holder.add_child(name_l)
	var owned := _owned(str(it["id"]))
	var equipped := _equipped_id() == str(it["id"])
	var price := int(it.get("price", 0))
	var label := ""
	if equipped:
		label = "USING"
	elif owned:
		label = "USE"
	elif price == 0:
		label = "FREE"
	else:
		label = RoyalUi.fmt(price) + " COINS"
	# His gold price button on every card, like his BOARDS design.
	var btn := RoyalUi.button(label, 26, RoyalUi.GREEN)
	btn.position = Vector2(30, card_h - 104)
	btn.size = Vector2(card_w - 60, 72)
	holder.add_child(btn)
	var item: Dictionary = it
	if tab == 0:
		btn.pressed.connect(func() -> void: _striker_modal(item))
		var tap := Button.new()
		tap.flat = true
		tap.focus_mode = Control.FOCUS_NONE
		tap.position = Vector2(0, 0)
		tap.size = Vector2(card_w, card_h - 116)
		tap.pressed.connect(func() -> void: _striker_modal(item))
		holder.add_child(tap)
	else:
		btn.pressed.connect(func() -> void: _tap(item))
	return holder

func _striker_modal(it: Dictionary) -> void:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.z_index = 80
	add_child(dim)
	var pw := size.x * 0.88
	var ph := 880.0
	var panel := RoyalUi.card(dim, Rect2((size.x - pw) * 0.5, (size.y - ph) * 0.5, pw, ph),
		Color(0.20, 0.04, 0.08, 0.98))
	panel.pivot_offset = panel.size * 0.5
	panel.scale = Vector2(0.82, 0.82)
	create_tween().tween_property(panel, "scale", Vector2.ONE, 0.28) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var px := panel.position.x
	var py := panel.position.y
	var name_l := RoyalUi.label(str(it["name"]).to_upper(), 44, RoyalUi.GOLD_LIGHT)
	name_l.position = Vector2(px, py + 26)
	name_l.size = Vector2(pw, 60)
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dim.add_child(name_l)
	var disc := TextureRect.new()
	disc.texture = load(it["art"])
	disc.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	disc.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	disc.size = Vector2(300, 300)
	disc.position = Vector2(px + pw * 0.5 - 60, py + 96)
	disc.pivot_offset = Vector2(150, 150)
	dim.add_child(disc)
	var spin_tw := create_tween().set_loops()
	spin_tw.tween_property(disc, "rotation", TAU, 9.0)
	for k in range(7):
		var dot := Panel.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(1.0, 0.80, 0.35, 0.85 - k * 0.085)
		sb.set_corner_radius_all(14)
		dot.add_theme_stylebox_override("panel", sb)
		var ds := 30.0 - k * 2.6
		dot.size = Vector2(ds, ds)
		dot.position = Vector2(px + pw * 0.5 - 100 - k * 32, py + 246 - ds * 0.5)
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dim.add_child(dot)
		var tw := create_tween().set_loops()
		tw.tween_interval(k * 0.09)
		tw.tween_property(dot, "modulate:a", 0.25, 0.45)
		tw.tween_property(dot, "modulate:a", 1.0, 0.45)
	var stats := [["FORCE", int(it["force"])], ["AIM", int(it["aim"])],
		["TIME", int(it["time"]) * 5], ["SPIN", int(it["spin"])]]
	var sy := py + 436.0
	for s in stats:
		var lab := RoyalUi.label(s[0], 30, RoyalUi.CREAM)
		lab.position = Vector2(px + 48, sy)
		lab.size = Vector2(130, 42)
		dim.add_child(lab)
		var bar_bg := Panel.new()
		bar_bg.add_theme_stylebox_override("panel",
			RoyalUi.card_style(Color(0.10, 0.02, 0.04, 0.95), 14, 2))
		bar_bg.position = Vector2(px + 190, sy + 6)
		bar_bg.size = Vector2(pw - 310, 30)
		dim.add_child(bar_bg)
		var fill := Panel.new()
		var fsb := StyleBoxFlat.new()
		fsb.bg_color = RoyalUi.GOLD
		fsb.set_corner_radius_all(12)
		fill.add_theme_stylebox_override("panel", fsb)
		fill.position = bar_bg.position + Vector2(3, 3)
		fill.size = Vector2(0, 24)
		dim.add_child(fill)
		var target := (pw - 316.0) * clampf(float(s[1]) / 190.0, 0.08, 1.0)
		create_tween().tween_property(fill, "size:x", target, 0.6) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		var val := RoyalUi.label(str(int(s[1]) / 5) if s[0] == "TIME" else str(s[1]), 30, RoyalUi.GOLD_LIGHT)
		val.position = Vector2(px + pw - 112, sy)
		val.size = Vector2(84, 42)
		val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		dim.add_child(val)
		sy += 60.0
	var owned := _owned(str(it["id"]))
	var equipped := _equipped_id() == str(it["id"])
	var price := int(it.get("price", 0))
	var buy_label := "USING" if equipped else ("USE" if owned else
		("FREE" if price == 0 else "BUY — " + RoyalUi.fmt(price) + " COINS"))
	var buy := RoyalUi.button(buy_label, 34, RoyalUi.GREEN if owned or price == 0 else RoyalUi.DEEP_RED)
	buy.position = Vector2(px + 48, py + ph - 196)
	buy.size = Vector2(pw - 96, 80)
	dim.add_child(buy)
	buy.pressed.connect(func() -> void:
		dim.queue_free()
		_tap(it))
	var close := RoyalUi.button("CLOSE", 30)
	close.position = Vector2(px + pw * 0.5 - 110, py + ph - 100)
	close.size = Vector2(220, 66)
	dim.add_child(close)
	close.pressed.connect(func() -> void: dim.queue_free())

func _tap(it: Dictionary) -> void:
	var sv = get_node_or_null("/root/Save")
	if sv == null:
		return
	var id := str(it["id"])
	if not _owned(id):
		_confirm_buy(it)
		return
	_equip(id)

func _equip(id: String) -> void:
	var sv = get_node_or_null("/root/Save")
	match tab:
		0: sv.equipped_striker = id
		1: sv.equipped_board = id
		2: sv.equipped_puck = id
	sv.save_now()
	_rebuild()

func _confirm_buy(it: Dictionary) -> void:
	var sv = get_node_or_null("/root/Save")
	var price := int(it.get("price", 0))
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.z_index = 90
	add_child(dim)
	var pw := size.x * 0.84
	var panel := RoyalUi.card(dim, Rect2((size.x - pw) * 0.5, size.y * 0.5 - 260, pw, 520),
		Color(0.20, 0.04, 0.08, 0.98))
	panel.pivot_offset = panel.size * 0.5
	panel.scale = Vector2(0.82, 0.82)
	create_tween().tween_property(panel, "scale", Vector2.ONE, 0.28) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var bal := int(sv.coins)
	var txt := str(it["name"]).to_upper() + "\n\nPrice: " + RoyalUi.fmt_full(price) \
		+ " coins\nYour coins: " + RoyalUi.fmt_full(bal) \
		+ "\nAfter buying: " + RoyalUi.fmt_full(bal - price) + " coins"
	if bal < price:
		txt += "\n\nNot enough coins yet!"
	var l := RoyalUi.label(txt, 34)
	l.position = panel.position + Vector2(24, 40)
	l.size = Vector2(pw - 48, 300)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dim.add_child(l)
	var buy := RoyalUi.button("BUY", 36, RoyalUi.GREEN)
	buy.position = panel.position + Vector2(40, 396)
	buy.size = Vector2(230, 80)
	dim.add_child(buy)
	buy.disabled = bal < price
	buy.pressed.connect(func() -> void:
		dim.queue_free()
		_do_buy(it))
	var cancel := RoyalUi.button("CANCEL", 36)
	cancel.position = panel.position + Vector2(pw - 270, 396)
	cancel.size = Vector2(230, 80)
	dim.add_child(cancel)
	cancel.pressed.connect(func() -> void: dim.queue_free())

func _do_buy(it: Dictionary) -> void:
	var sv = get_node_or_null("/root/Save")
	var id := str(it["id"])
	var price := int(it.get("price", 0))
	if price > 0 and not sv.spend_coins(price):
		return
	match tab:
		0: sv.owned_strikers.append(id)
		1: sv.owned_boards.append(id)
		2: sv.owned_pucks.append(id)
		3: sv.owned_powers.append(id)
	sv.save_now()
	if tab != 3:
		_equip(id)
	else:
		_rebuild()
