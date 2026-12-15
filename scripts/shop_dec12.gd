extends Control

## Dec 14 night rebuild: Shop in the approved royal style — title
## at the top (never cut off), back button, coin + gem balances,
## sections on burgundy cards, Cinzel, animated coins/gems/chests.
## Purchase behaviour unchanged from the Dec 12 shop.

signal closed

var start_tab := "gems"
var _coin_label: Label
var _gem_label: Label
var _toast: Label

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	size = get_viewport_rect().size
	RoyalUi.page_bg(self)
	RoyalUi.back_button(self, func() -> void: emit_signal("closed"))
	RoyalUi.title(self, "SHOP", 34, 48, 268.0)
	_coin_label = RoyalUi.coin_pill(self)
	# Gem balance under the coin pill.
	var gp := Panel.new()
	gp.add_theme_stylebox_override("panel",
		RoyalUi.tex_style(RoyalUi.BANNER_RED_TEX, 150.0, 90.0, 16.0))
	gp.position = Vector2(size.x - 252, 100)
	gp.size = Vector2(238, 58)
	gp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(gp)
	var gem := TextureRect.new()
	gem.texture = load("res://art/balance_gem.png")
	gem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	gem.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	gem.position = Vector2(size.x - 240, 106)
	gem.size = Vector2(46, 46)
	gem.pivot_offset = Vector2(23, 23)
	gem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(gem)
	var gtw := create_tween().bind_node(gem).set_loops()
	gtw.tween_property(gem, "scale", Vector2(1.18, 1.18), 0.7).set_trans(Tween.TRANS_SINE)
	gtw.tween_property(gem, "scale", Vector2.ONE, 0.7).set_trans(Tween.TRANS_SINE)
	gtw.tween_interval(1.4)
	_gem_label = RoyalUi.label("", 30, Color(1.0, 0.62, 0.72))
	_gem_label.position = Vector2(size.x - 186, 110)
	_gem_label.size = Vector2(168, 42)
	_gem_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_gem_label)
	_refresh_balances()

	RoyalUi.ornate_panel(self, Rect2(12, 170, size.x - 24, size.y - 182))
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(30, 222)
	scroll.size = Vector2(size.x - 60, size.y - 262)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 6)
	margin.add_theme_constant_override("margin_right", 6)
	margin.add_theme_constant_override("margin_bottom", 34)
	scroll.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 20)
	box.custom_minimum_size = Vector2(size.x - 108, 0)
	margin.add_child(box)

	_section(box, "SPECIAL OFFERS")
	_row3(box, [
		["NO ADS\n1 hour", "100,000 COINS", func() -> void: _buy_adfree()],
		["STARTER PACK\n50 gems + 250k", "$0.99", func() -> void: _buy(50, true)],
		["GOLDEN STRIKER\nLegendary", "1.5M COINS", func() -> void: _show_toast("Find it in EQUIPMENT — Strikers!")],
	])
	_section(box, "ROYAL REWARDS")
	_row3(box, [
		["COINS x500", "FREE", func() -> void: _buy(500, false)],
		["PUCKS x5", "WATCH AD", func() -> void: _show_toast("Watch an ad from the home screen!")],
		["TRAIL x5", "WATCH AD", func() -> void: _show_toast("Watch an ad from the home screen!")],
	])
	_section(box, "PREMIUM CHESTS")
	_row3(box, [
		["PRO CHEST", "100 GEMS", func() -> void: _buy_chest(100)],
		["MASTER CHEST", "200 GEMS", func() -> void: _buy_chest(200)],
		["SUPREME CHEST", "520 GEMS", func() -> void: _buy_chest(520)],
	], "res://art/home_user/chest.png")
	_section(box, "GEMS")
	_pack_grid(box, "gem", [[50, "$0.99"], [150, "$2.99"], [400, "$4.99"],
		[900, "$9.99"], [2000, "$19.99"], [5000, "$49.99"]], true)
	_section(box, "COINS")
	_pack_grid(box, "coin", [[250000, "5 gems"], [550000, "10 gems"],
		[1200000, "20 gems"], [3000000, "45 gems"], [7000000, "100 gems"],
		[15000000, "200 gems"]], false)

	_toast = RoyalUi.label("", 30, RoyalUi.GOLD_LIGHT)
	_toast.position = Vector2(24, size.y - 84)
	_toast.size = Vector2(size.x - 48, 48)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.z_index = 70
	add_child(_toast)

func _refresh_balances() -> void:
	var sv = get_node_or_null("/root/Save")
	_coin_label.text = RoyalUi.fmt_full(int(sv.coins)) if sv else "0"
	_gem_label.text = RoyalUi.fmt_full(int(sv.gems)) if sv else "0"

func _show_toast(text: String) -> void:
	_toast.text = text
	_toast.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_interval(2.2)
	tw.tween_property(_toast, "modulate:a", 0.0, 0.5)

func _section(box: VBoxContainer, text: String) -> void:
	var l := RoyalUi.label(text, 42, RoyalUi.GOLD_LIGHT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.custom_minimum_size = Vector2(size.x - 108, 56)
	box.add_child(l)

func _row3(box: VBoxContainer, cards: Array, art: String = "") -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	box.add_child(row)
	var cw := (size.x - 108.0 - 32.0) / 3.0
	for c in cards:
		var holder := Control.new()
		holder.custom_minimum_size = Vector2(cw, 268 if art != "" else 196)
		row.add_child(holder)
		var panel := Panel.new()
		panel.add_theme_stylebox_override("panel", RoyalUi.card_style())
		panel.set_anchors_preset(Control.PRESET_FULL_RECT)
		holder.add_child(panel)
		var y := 14.0
		if art != "":
			var img := TextureRect.new()
			img.texture = load(art)
			img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			img.position = Vector2(cw * 0.5 - 52, 10)
			img.size = Vector2(104, 92)
			img.pivot_offset = Vector2(52, 46)
			img.mouse_filter = Control.MOUSE_FILTER_IGNORE
			holder.add_child(img)
			var tw := create_tween().bind_node(img).set_loops()
			tw.tween_property(img, "rotation", 0.06, 0.9).set_trans(Tween.TRANS_SINE)
			tw.tween_property(img, "rotation", -0.06, 0.9).set_trans(Tween.TRANS_SINE)
			y = 108.0
		var title_l := RoyalUi.label(str(c[0]), 21)
		title_l.position = Vector2(6, y)
		title_l.size = Vector2(cw - 12, 76)
		title_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		holder.add_child(title_l)
		var btn := RoyalUi.button(str(c[1]), 22, RoyalUi.GREEN)
		btn.position = Vector2(12, holder.custom_minimum_size.y - 84)
		btn.size = Vector2(cw - 24, 68)
		var fn: Callable = c[2]
		btn.pressed.connect(fn)
		holder.add_child(btn)

func _pack_grid(box: VBoxContainer, kind: String, packs: Array, is_gem: bool) -> void:
	for r in range(2):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)
		box.add_child(row)
		var cw := (size.x - 108.0 - 32.0) / 3.0
		for c in range(3):
			var i := r * 3 + c
			var holder := Control.new()
			holder.custom_minimum_size = Vector2(cw, 286)
			row.add_child(holder)
			var panel := Panel.new()
			panel.add_theme_stylebox_override("panel", RoyalUi.card_style())
			panel.set_anchors_preset(Control.PRESET_FULL_RECT)
			holder.add_child(panel)
			var img := TextureRect.new()
			img.texture = load("res://art/shop_dec12/%s%d.png" % [kind, i])
			img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			img.position = Vector2(14, 12)
			img.size = Vector2(cw - 28, 128)
			img.pivot_offset = img.size * 0.5
			img.mouse_filter = Control.MOUSE_FILTER_IGNORE
			holder.add_child(img)
			var tw := create_tween().bind_node(img).set_loops()
			tw.tween_interval(i * 0.22)
			tw.tween_property(img, "scale", Vector2(1.07, 1.07), 0.8).set_trans(Tween.TRANS_SINE)
			tw.tween_property(img, "scale", Vector2.ONE, 0.8).set_trans(Tween.TRANS_SINE)
			var amt := int(packs[i][0])
			var amt_l := RoyalUi.label(RoyalUi.fmt_full(amt), 32, RoyalUi.GOLD_LIGHT)
			amt_l.position = Vector2(6, 148)
			amt_l.size = Vector2(cw - 12, 44)
			amt_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			holder.add_child(amt_l)
			var btn := RoyalUi.button(str(packs[i][1]).to_upper(), 27, RoyalUi.GREEN)
			btn.position = Vector2(12, 202)
			btn.size = Vector2(cw - 24, 68)
			btn.pressed.connect(func() -> void: _buy(amt, is_gem))
			holder.add_child(btn)

func _buy(amt: int, is_gem: bool) -> void:
	var sv = get_node_or_null("/root/Save")
	if sv == null:
		return
	if is_gem:
		sv.gems += amt
	else:
		var costs := [5, 10, 20, 45, 100, 200]
		var amounts := [250000, 550000, 1200000, 3000000, 7000000, 15000000]
		var idx := amounts.find(amt)
		if idx >= 0:
			if sv.gems < costs[idx]:
				_show_toast("Not enough gems yet!")
				return
			sv.gems -= costs[idx]
		sv.coins += amt
	sv.save_now()
	_refresh_balances()
	_show_toast("Added to your balance!")

func _buy_adfree() -> void:
	var sv = get_node_or_null("/root/Save")
	if sv == null:
		return
	if sv.spend_coins(100000):
		sv.save_now()
		_refresh_balances()
		_show_toast("Ad-free for 1 hour!")
	else:
		_show_toast("Not enough coins yet!")

func _buy_chest(gem_cost: int) -> void:
	var sv = get_node_or_null("/root/Save")
	if sv == null:
		return
	if sv.gems < gem_cost:
		_show_toast("Not enough gems yet!")
		return
	sv.gems -= gem_cost
	sv.coins += gem_cost * 5000
	sv.save_now()
	_refresh_balances()
	_show_toast("Chest opened — coins added!")
