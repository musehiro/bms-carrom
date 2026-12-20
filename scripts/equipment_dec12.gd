class_name EquipmentDec12
extends Control

## Dec 14 night rebuild: Equipment with top tabs
## Strikers / Boards / Carrom Men / Powers (no Trails page — the trail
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
var _modal_open := false
var _build_gen := 0 # Dec 17 page lag: chunked card build token
var _buy_lock := false # Dec 17: double-tap can never double-buy # Dec 16: one striker modal at a time (stacked modals froze the phone)
# Dec 15 (user design 6100): the puck sets are CARROM MEN.
const TABS := ["Strikers", "Boards", "Carrom Men", "Powers"]

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	size = get_viewport_rect().size
	# Dec 15 v124: his page exactly — palace background, title in
	# his red banner (STRIKERS / BOARDS / CARROM MEN / POWERS), his
	# banner tab buttons on top, the big ornate gold panel behind
	# the scrollable ornate cards, gold price button on every card.
	RoyalUi.page_bg(self)
	RoyalUi.back_button(self, func() -> void: emit_signal("closed"))
	_title_label = RoyalUi.title(self, "STRIKERS", 34, 44, 268.0)
	_coin_label = RoyalUi.coin_pill(self)
	_refresh_coins()
	var tw := (size.x - 48.0) / 4.0
	for i in range(4):
		var b := RoyalUi.button(TABS[i].to_upper(), 19 if i == 2 else 25)
		b.position = Vector2(24 + i * tw, 122 + RoyalUi.SAFE_TOP)
		b.size = Vector2(tw - 8, 74)
		var idx := i
		b.pressed.connect(func() -> void:
			tab = idx
			_rebuild())
		add_child(b)
		_tab_btns.append(b)
	# Dec 15 v126 (user): tabs below the status bar; the grid
	# scrolls INSIDE the ornate frame, never outside/below it.
	_content = RoyalUi.framed_scroll(self, Rect2(12, 206 + RoyalUi.SAFE_TOP,
		size.x - 24, size.y - 218 - RoyalUi.SAFE_TOP))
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

func _power_count(id: String) -> int:
	var sv = get_node_or_null("/root/Save")
	return sv.power_count(id) if sv != null and sv.has_method("power_count") else 0

func _equipped_id() -> String:
	var sv = get_node_or_null("/root/Save")
	if sv == null:
		return ""
	match tab:
		0: return sv.equipped_striker
		1: return sv.equipped_board
		2: return sv.equipped_puck
		_: return sv.equipped_power

func _rebuild() -> void:
	_build_gen += 1 # cancel any pending chunked cards (tab switch)
	if _title_label != null:
		_title_label.text = TABS[tab].to_upper()
		_title_label.add_theme_font_size_override("font_size",
			34 if tab == 2 else 44)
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
	if tab == 3:
		_rebuild_powers()
		return
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 18)
	grid.custom_minimum_size = Vector2(size.x - 116, 0)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 6)
	margin.add_theme_constant_override("margin_right", 6)
	margin.add_theme_constant_override("margin_bottom", 30)
	margin.add_child(grid)
	_content.add_child(margin)
	var card_w := (size.x - 116.0 - 18.0) / 2.0
	# Dec 17 page lag: 20 cards (frame + aura + art + labels +
	# button each) built in one synchronous block froze the
	# tap for ~130 ms warm / ~300 ms cold on desktop — worse
	# on his phone. First rows build now so the page is up
	# instantly; the rest fill in over the next frames below
	# the fold. A tab switch bumps the generation and the
	# pending chunks for the old tab never build.
	var gen := _build_gen
	var items := _items()
	var first := mini(6, items.size())
	for i in range(first):
		grid.add_child(_make_card(items[i], card_w))
	_refresh_coins()
	# Dec 15 (user): each card pops in separately, own delay.
	RoyalUi.animate_in(grid, 0.05)
	if first < items.size():
		_build_more_cards(gen, grid, items, first, card_w)

func _build_more_cards(gen: int, grid: GridContainer,
		items: Array, start: int, card_w: float) -> void:
	await get_tree().process_frame
	if gen != _build_gen or not is_inside_tree() \
			or not is_instance_valid(grid):
		return
	var end := mini(start + 7, items.size())
	for i in range(start, end):
		grid.add_child(_make_card(items[i], card_w))
	if end < items.size():
		_build_more_cards(gen, grid, items, end, card_w)

## Dec 15 (user design 6161): POWERS is a vertical list of
## rows — round icon left, name centre-left, gold price pill
## right — not the 2-column card grid. Same data/prices/buy
## flow (_tap -> confirm -> _do_buy); owned shows OWNED.
func _rebuild_powers() -> void:
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 6)
	margin.add_theme_constant_override("margin_right", 6)
	margin.add_theme_constant_override("margin_bottom", 30)
	_content.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 18)
	box.custom_minimum_size = Vector2(size.x - 116, 0)
	margin.add_child(box)
	var row_w := size.x - 116.0
	# Dec 17 (user): say the consumable rule on the page — buy a
	# charge, use it in one match, then it is gone; buy again.
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(row_w, 64) # clear of the frame top bar
	box.add_child(spacer)
	# Dec 17 fix5: the instruction sits INSIDE the frame with clear
	# space on both sides — it ran edge to edge, cut by the frame.
	var note_margin := MarginContainer.new()
	note_margin.add_theme_constant_override("margin_left", 30)
	note_margin.add_theme_constant_override("margin_right", 30)
	box.add_child(note_margin)
	var note := RoyalUi.label("Buy a power = ONE use in ONE match. After use it is gone — buy again to use again. Equip one with USE.", 19, RoyalUi.CREAM)
	note.name = "PowersNote"
	note.custom_minimum_size = Vector2(row_w - 60, 62)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	note_margin.add_child(note)
	for it in _items():
		var holder := Control.new()
		holder.custom_minimum_size = Vector2(row_w, 168)
		box.add_child(holder)
		var panel := Panel.new()
		panel.add_theme_stylebox_override("panel", RoyalUi.card_style())
		panel.set_anchors_preset(Control.PRESET_FULL_RECT)
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(panel)
		var img := TextureRect.new()
		img.texture = load(it["art"])
		img.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC # Dec 16: clear thumbnails, no blur
		img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		img.position = Vector2(26, 26)
		img.size = Vector2(116, 116)
		img.pivot_offset = img.size * 0.5
		img.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(img)
		RoyalUi.bob(img, 3.0, 1.8)
		var name_l := RoyalUi.label(str(it["name"]).to_upper(), 38,
			RoyalUi.GOLD_LIGHT)
		name_l.position = Vector2(164, 26)
		name_l.size = Vector2(row_w - 164 - 222, 50)
		name_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		name_l.clip_text = true
		holder.add_child(name_l)
		var desc_l := RoyalUi.label(str(it.get("desc", "")), 18,
			RoyalUi.CREAM)
		desc_l.position = Vector2(164, 74)
		# Dec 17: the text column ENDS before the price pill
		# (pill starts at row_w - 214) — it used to run 140 px
		# underneath it, hiding the end of every description.
		desc_l.clip_text = true
		desc_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_l.custom_minimum_size = Vector2(row_w - 164 - 230, 90)
		holder.add_child(desc_l)
		# Size AFTER entering the tree: set before add_child, the
		# label resets to its full text width and runs under the pill.
		desc_l.size = Vector2(row_w - 164 - 230, 90)
		var count := _power_count(str(it["id"]))
		var equipped := _equipped_id() == str(it["id"]) and count > 0
		var price := int(it.get("price", 0))
		# Consumable (Dec 17 user): count shown big — USE x2 /
		# USING x1; at zero the price/buy pill returns. Buying
		# more stacks charges via the BUY +1 button under it.
		var pill := RoyalUi.button(
			("USING x%d" % count) if equipped else (("USE x%d" % count) if count > 0 else RoyalUi.fmt_full(price)), 30,
			RoyalUi.GREEN)
		if equipped:
			_style_using(pill)
		pill.position = Vector2(row_w - 214, 30 if count > 0 else 48)
		pill.size = Vector2(188, 64 if count > 0 else 72)
		holder.add_child(pill)
		var item: Dictionary = it
		pill.pressed.connect(func() -> void: _tap(item))
		if count > 0:
			var more := RoyalUi.button("BUY +1  " + RoyalUi.fmt_full(price), 22, RoyalUi.GREEN)
			more.position = Vector2(row_w - 214, 102)
			more.size = Vector2(188, 50)
			holder.add_child(more)
			more.pressed.connect(func() -> void: _confirm_buy(item))
	_refresh_coins()
	RoyalUi.animate_in(box, 0.06)

func _make_card(it: Dictionary, card_w: float) -> Control:
	# Dec 17 fix5: board cards 428 -> 390 so the third row (with its
	# price button) sits inside the frame at 720x1640, not cut below it.
	var card_h := 378.0 if tab != 1 else 390.0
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
	# Dec 15 v126 (user, reference video): discs glow with rotating
	# rays / flames in their own colour while shown in equipment.
	if tab == 0 or tab == 2:
		var num := int(str(it["id"]).right(2))
		if tab == 0 or num >= 3:
			RoyalUi.disc_aura(holder, Rect2(6, 56, card_w - 12, card_h - 166),
				_disc_colour(num, tab), tab == 0 and num == 3)
	var img := TextureRect.new()
	img.texture = load(it["art"])
	img.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC # Dec 16: clear thumbnails, no blur
	img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	img.position = Vector2(30, 84)
	img.size = Vector2(card_w - 60, card_h - 200)
	img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(img)
	# Dec 16 freeze hardening: NO per-card looping scale tween.
	# 20 cards x (aura redraw + scale tween) kept the whole grid
	# repainting every frame on his phone; the aura alone carries
	# the glow/rotation he asked for. Modal disc still animates.
	var name_l := RoyalUi.label(str(it["name"]).to_upper(), 25, RoyalUi.GOLD_LIGHT)
	name_l.position = Vector2(14, 42)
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
	# Dec 17 (user): USING must be clearly distinct from USE at a
	# glance, not just a longer word on the same gold button — the
	# one set in use gets a deep-green button with gold border and
	# cream letters; USE/price keep his gold button.
	var btn := RoyalUi.button(label, 26, RoyalUi.GREEN)
	if equipped:
		_style_using(btn)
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
	if _modal_open:
		return
	_modal_open = true
	var dim := ColorRect.new()
	dim.tree_exited.connect(func() -> void: _modal_open = false)
	dim.color = Color(0, 0, 0, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.z_index = 80
	add_child(dim)
	var pw := size.x * 0.88
	var ph := 920.0
	var panel := RoyalUi.card(dim, Rect2((size.x - pw) * 0.5, (size.y - ph) * 0.5, pw, ph),
		Color(0.20, 0.04, 0.08, 0.98))
	panel.pivot_offset = panel.size * 0.5
	panel.scale = Vector2(0.82, 0.82)
	create_tween().bind_node(panel).tween_property(panel, "scale", Vector2.ONE, 0.28) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var px := panel.position.x
	var py := panel.position.y
	var name_l := RoyalUi.label(str(it["name"]).to_upper(), 44, RoyalUi.GOLD_LIGHT)
	name_l.position = Vector2(px, py + 86) # Dec 15: clear of frame ornament
	name_l.size = Vector2(pw, 60)
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dim.add_child(name_l)
	var disc_num := int(str(it["id"]).right(2))
	RoyalUi.disc_aura(dim, Rect2(px + pw * 0.5 - 110, py + 108, 380, 380),
		_disc_colour(disc_num, 0), disc_num == 3)
	var disc := TextureRect.new()
	disc.texture = load(it["art"])
	disc.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	disc.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	disc.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	disc.size = Vector2(300, 300)
	disc.position = Vector2(px + pw * 0.5 - 60, py + 148)
	disc.pivot_offset = Vector2(150, 150)
	dim.add_child(disc)
	RoyalUi.sparkle(dim, Vector2(px + pw * 0.5 + 90, py + 298), Vector2(120, 110), Color(1, 0.85, 0.3), 26)
	var spin_tw := create_tween().bind_node(disc).set_loops() # Dec 16: die with the modal, never tween a freed disc
	spin_tw.tween_property(disc, "rotation", TAU, 9.0)
	for k in range(7):
		var dot := Panel.new()
		var sb := StyleBoxFlat.new()
		var tcol := _disc_colour(disc_num, 0)
		sb.bg_color = Color(tcol, 0.85 - k * 0.085)
		sb.set_corner_radius_all(14)
		dot.add_theme_stylebox_override("panel", sb)
		var ds := 30.0 - k * 2.6
		dot.size = Vector2(ds, ds)
		dot.position = Vector2(px + pw * 0.5 - 100 - k * 32, py + 298 - ds * 0.5)
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dim.add_child(dot)
		var tw := create_tween().bind_node(dot).set_loops()
		tw.tween_interval(k * 0.09)
		tw.tween_property(dot, "modulate:a", 0.25, 0.45)
		tw.tween_property(dot, "modulate:a", 1.0, 0.45)
	# Dec 16 (user): show the TRUE percent — each stat as % of the
	# best striker's stat, and the bar fills to that same percent
	# (before: label 100 with a half-full bar, /190 for every stat).
	var stats := [["FORCE", int(it["force"]), 119], ["AIM", int(it["aim"]), 176],
		["TIME", int(it["time"]), 24], ["SPIN", int(it["spin"]), 157]]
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
		var target := (pw - 316.0) * clampf(float(s[1]) / float(s[2]), 0.08, 1.0)
		create_tween().bind_node(fill).tween_property(fill, "size:x", target, 0.6) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		var pct := int(round(float(s[1]) / float(s[2]) * 100.0))
		var val := RoyalUi.label(("%ds" % int(s[1])) if s[0] == "TIME" else ("%d%%" % pct), 30, RoyalUi.GOLD_LIGHT)
		val.position = Vector2(px + pw - 112, sy)
		val.size = Vector2(84, 42)
		val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		dim.add_child(val)
		sy += 60.0
	# Dec 21: SPIN is real gameplay now — say what it does.
	var spin_note := RoyalUi.label("SPIN = cushion rebound + sideways coin throw", 21, RoyalUi.CREAM)
	spin_note.position = Vector2(px, sy + 2)
	spin_note.size = Vector2(pw, 30)
	spin_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dim.add_child(spin_note)
	var owned := _owned(str(it["id"]))
	var equipped := _equipped_id() == str(it["id"])
	var price := int(it.get("price", 0))
	var buy_label := "USING" if equipped else ("USE" if owned else
		("FREE" if price == 0 else "BUY — " + RoyalUi.fmt(price) + " COINS"))
	var buy := RoyalUi.button(buy_label, 34, RoyalUi.GREEN if owned or price == 0 else RoyalUi.DEEP_RED)
	if equipped:
		_style_using(buy) # Dec 17: USING distinct from USE here too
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
	if tab == 3 and _power_count(id) <= 0:
		_confirm_buy(it)
		return
	if not _owned(id):
		_confirm_buy(it)
		return
	_equip(id)

## Dec 17 (user): the one USING button is deep green with a gold
## border and cream letters, so the set in use is unmistakable
## next to the gold USE/price buttons.
func _style_using(btn: Button) -> void:
	# Dec 17 fix5 (user): royal ornate emerald/gold button — the
	# emerald twin of his gold USE button (same shape, gold trim,
	# diamonds), cream letters. Not a plain flat rectangle.
	var sb := RoyalUi.using_style()
	for state in ["normal", "hover", "pressed", "disabled"]:
		btn.add_theme_stylebox_override(state, sb)
	for col in ["font_color", "font_hover_color", "font_pressed_color",
			"font_disabled_color"]:
		btn.add_theme_color_override(col, RoyalUi.CREAM)
	btn.add_theme_color_override("font_outline_color", Color(0.02, 0.10, 0.04, 0.9))
	btn.add_theme_constant_override("outline_size", 4)
	btn.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))

func _equip(id: String) -> void:
	var sv = get_node_or_null("/root/Save")
	if sv == null or not _owned(id):
		return # only an owned set can be put in use
	match tab:
		0: sv.equipped_striker = id
		1: sv.equipped_board = id
		2: sv.equipped_puck = id
		3: sv.equipped_power = id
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
	var txt := str(it["name"]).to_upper() + ("\n\nONE use in ONE match, then it is gone.\nBuy again to use it again." if tab == 3 else "") + "\n\nPrice: " + RoyalUi.fmt_full(price) \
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
		buy.disabled = true # double-tap buys once
		dim.queue_free()
		_do_buy(it))
	var cancel := RoyalUi.button("CANCEL", 36)
	cancel.position = panel.position + Vector2(pw - 270, 396)
	cancel.size = Vector2(230, 80)
	dim.add_child(cancel)
	cancel.pressed.connect(func() -> void: dim.queue_free())

func _release_buy_lock() -> void:
	_buy_lock = false

func _do_buy(it: Dictionary) -> void:
	if _buy_lock:
		return
	_buy_lock = true
	call_deferred("_release_buy_lock")
	var sv = get_node_or_null("/root/Save")
	var id := str(it["id"])
	var price := int(it.get("price", 0))
	# Dec 18: an already-owned striker/board/puck set is never
	# charged for or added twice (powers stack by design).
	match tab:
		0:
			if sv.owned_strikers.has(id):
				_equip(id)
				return
		1:
			if sv.owned_boards.has(id):
				_equip(id)
				return
		2:
			if sv.owned_pucks.has(id):
				_rebuild()
				return
	if price > 0 and not sv.spend_coins(price):
		return
	match tab:
		0: sv.owned_strikers.append(id)
		1: sv.owned_boards.append(id)
		2:
			if not sv.owned_pucks.has(id):
				sv.owned_pucks.append(id)
		3:
			sv.add_power_charge(id) # exactly one charge per purchase
	sv.save_now()
	if tab == 2 or tab == 3:
		# Dec 17 (user): after buying a puck set its button says
		# USE — buying does not put it in use by itself. The set
		# in use stays USING until he clicks USE on the bought
		# set; whichever owned set's USE he clicks is the set he
		# plays with.
		_rebuild()
	else:
		_equip(id)

## Each disc's own effect colour (Dec 15 v126): named hues for the
## first discs (gold sun, pearl, crimson flame...), then a spread
## of royal hues so every disc animates differently.
static func _disc_colour(num: int, p_tab: int) -> Color:
	var named := [Color(0.95, 0.92, 0.85), Color(1.0, 0.78, 0.25),
		Color(1.0, 0.38, 0.08), Color(0.92, 0.22, 0.30),
		Color(0.45, 0.55, 1.0), Color(1.0, 0.85, 0.35),
		Color(0.65, 0.90, 1.0), Color(1.0, 0.35, 0.45),
		Color(0.25, 0.95, 0.60), Color(0.30, 0.55, 1.0),
		Color(0.75, 0.45, 1.0), Color(1.0, 0.65, 0.55),
		Color(0.85, 0.88, 0.95), Color(1.0, 0.62, 0.20),
		Color(0.20, 0.90, 0.80), Color(0.95, 0.80, 0.40),
		Color(1.0, 0.70, 0.30), Color(1.0, 0.55, 0.75),
		Color(1.0, 0.80, 0.30), Color(0.95, 0.75, 0.85)]
	if num >= 1 and num <= named.size():
		return named[num - 1]
	return Color.from_hsv(fmod(0.08 + float(num) * 0.055, 1.0), 0.6, 1.0)
