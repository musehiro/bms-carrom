extends Control

## Dec 14 night rebuild: Shop in the approved royal style — title
## at the top (never cut off), back button, coin + gem balances,
## sections on burgundy cards, Cinzel, animated coins/gems/chests.
## Dec 18: purchases run through ShopData's one rule set
## (deduct-or-refuse; money items billing-only, never free).

signal closed

var start_tab := "gems"
var _coin_label: Label
var _gem_label: Label
var _toast: Label
var _royal_buttons := {} # kind -> Button (Dec 21 countdown states)
var _royal_busy := ""

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	size = get_viewport_rect().size
	RoyalUi.page_bg(self)
	RoyalUi.back_button(self, func() -> void: emit_signal("closed"))
	# Dec 15 (user design 6040): SHOP banner centred at top,
	# COINS / GEMS balance pills side by side under it, then the
	# 2x3 hero grid as the first screen. Existing sections and
	# every purchasable item stay below in the scroll.
	RoyalUi.title(self, "SHOP", 34, 52, 110.0)
	_coin_label = _balance_pill(42.0, "res://art/shop_mine/coins_small.png",
		Color(1.0, 0.90, 0.58))
	_gem_label = _balance_pill(size.x - 342.0,
		"res://art/shop_mine/gems_small.png", Color(1.0, 0.62, 0.72))
	_refresh_balances()

	# Scroll clipped INSIDE the ornate frame (Dec 15 v126).
	var panel_rect := Rect2(12, 252 + RoyalUi.SAFE_TOP, size.x - 24,
		size.y - 264 - RoyalUi.SAFE_TOP)
	var scroll := RoyalUi.framed_scroll(self, panel_rect)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 6)
	margin.add_theme_constant_override("margin_right", 6)
	margin.add_theme_constant_override("margin_bottom", 34)
	scroll.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 20)
	box.custom_minimum_size = Vector2(size.x - 116, 0)
	margin.add_child(box)

	# Hero 2x3 like his design, built ONLY from existing product
	# data/logic (data wins where it differs from the design's
	# 100,000 COINS $0.99 / ROYAL CHEST $4.99 / 500,000 COINS
	# $3.99 / MEGA CHEST $9.99 — no such products exist):
	# smallest coin pack, 50 gems, pro chest, next coin pack,
	# 150 gems, supreme chest. Same entries repeat in their
	# sections below; nothing purchasable was removed.
	_hero_grid(box, [
		["250,000 COINS", "5 GEMS", "res://art/shop_mine/coins_big.png",
			func() -> void: _buy_coins(250000)],
		["50 GEMS", "$0.99", "res://art/shop_mine/gems_big.png",
			func() -> void: _buy_gems(50)],
		["PRO CHEST", "100 GEMS", "res://art/home_user/chest.png",
			func() -> void: _buy_chest(100)],
		["550,000 COINS", "10 GEMS", "res://art/shop_mine/coins_big.png",
			func() -> void: _buy_coins(550000)],
		["150 GEMS", "$2.99", "res://art/shop_mine/gems_big.png",
			func() -> void: _buy_gems(150)],
		["SUPREME CHEST", "520 GEMS", "res://art/home_user/chest.png",
			func() -> void: _buy_chest(520)],
	])
	_section(box, "SPECIAL OFFERS")
	# Dec 15 v126 (user): no empty middle — every card carries a
	# fitting icon from the ones he supplied, no duplicates.
	_row3(box, [
		["NO ADS\n1 hour", "100,000 COINS", func() -> void: _buy_adfree(), "res://art/royal/powers/time.png"],
		["STARTER PACK\n50 gems + 250k", "$0.99", func() -> void: _buy_starter(), "res://art/shop_mine/gems_small.png"],
		["GOLDEN STRIKER\nLegendary", "1.5M COINS", func() -> void: _show_toast("Find it in EQUIPMENT — Strikers!"), "res://art/strikers20c/striker01.png"],
	])
	_section(box, "ROYAL REWARDS")
	# Dec 21 (user): every Royal Reward plays a long real Google
	# test rewarded ad first, grants only on completion, once a
	# day each, then shows the countdown to tomorrow, disabled.
	_row3(box, [
		["COINS x500", "FREE", func() -> void: _claim_royal("coins"), "res://art/shop_mine/coins_small.png", "coins"],
		["PUCKS x5", "WATCH AD", func() -> void: _claim_royal("pucks"), "res://art/pucks20c/set03.png", "pucks"],
		["TRAIL x5", "WATCH AD", func() -> void: _claim_royal("trail"), "res://art/strikers20c/striker03.png", "trail"],
	])
	_refresh_royal()
	var royal_timer := Timer.new()
	royal_timer.wait_time = 1.0
	royal_timer.timeout.connect(_refresh_royal)
	add_child(royal_timer)
	royal_timer.start()
	# Dec31 all-screens audit: never load a native ad on the
	# shop tap frame, stacked on shop art decoding. Warm it
	# once the page has settled; home already warms it too.
	get_tree().create_timer(3.0).timeout.connect(func() -> void:
		if is_inside_tree():
			Ads.preload_ads())
	_section(box, "PREMIUM CHESTS")
	_row3(box, [
		["PRO CHEST", "100 GEMS", func() -> void: _buy_chest(100)],
		["MASTER CHEST", "200 GEMS", func() -> void: _buy_chest(200)],
		["SUPREME CHEST", "520 GEMS", func() -> void: _buy_chest(520)],
	], "res://art/home_user/chest.png")
	_section(box, "GEMS")
	var gem_packs: Array = []
	for gp in ShopData.GEM_PACKS:
		gem_packs.append([int(gp["gems"]), String(gp["price"])])
	_pack_grid(box, "gem", gem_packs, true)
	_section(box, "COINS")
	var coin_packs: Array = []
	for cp in ShopData.COIN_PACKS:
		coin_packs.append([int(cp["coins"]), "%d gems" % int(cp["gems"])])
	_pack_grid(box, "coin", coin_packs, false)

	_toast = RoyalUi.label("", 30, RoyalUi.GOLD_LIGHT)
	_toast.position = Vector2(24, size.y - 84)
	_toast.size = Vector2(size.x - 48, 48)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.z_index = 70
	add_child(_toast)
	# Dec 15 (user): every element animates separately.
	RoyalUi.animate_in(self)
	RoyalUi.animate_in(box, 0.07)

## One balance pill (his red banner element + animated icon +
## centred amount) under the SHOP banner; returns its label.
func _balance_pill(x: float, art: String, col: Color) -> Label:
	var pill := Panel.new()
	pill.add_theme_stylebox_override("panel",
		RoyalUi.tex_style(RoyalUi.BANNER_RED_TEX, 150.0, 90.0, 16.0))
	pill.position = Vector2(x, 168 + RoyalUi.SAFE_TOP)
	pill.size = Vector2(300, 62)
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(pill)
	var icon := TextureRect.new()
	icon.texture = load(art)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.position = Vector2(x + 18, 175 + RoyalUi.SAFE_TOP)
	icon.size = Vector2(48, 48)
	icon.pivot_offset = Vector2(24, 24)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(icon)
	RoyalUi.bob(icon, 3.0, 1.5)
	RoyalUi.sparkle(self, Vector2(x + 42, 199 + RoyalUi.SAFE_TOP),
		Vector2(30, 18), Color(1, 0.85, 0.3), 14)
	var l := RoyalUi.label("", 32, col)
	l.position = Vector2(x + 72, 176 + RoyalUi.SAFE_TOP)
	l.size = Vector2(210, 46)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(l)
	return l

## His 2x3 hero grid: name centred at the card top, big art in
## the middle, gold price button at the bottom of every card.
func _hero_grid(box: VBoxContainer, cards: Array) -> void:
	var cw := (size.x - 116.0 - 18.0) / 2.0
	for r in range(3):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 18)
		box.add_child(row)
		for c in range(2):
			var card: Array = cards[r * 2 + c]
			var holder := Control.new()
			# Dec 17 fix5: hero cards 356 -> 328 so SPECIAL OFFERS sits
			# inside the frame, not on its bottom border.
			holder.custom_minimum_size = Vector2(cw, 328)
			row.add_child(holder)
			var panel := Panel.new()
			panel.add_theme_stylebox_override("panel",
				RoyalUi.card_style())
			panel.set_anchors_preset(Control.PRESET_FULL_RECT)
			panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
			holder.add_child(panel)
			var name_l := RoyalUi.label(str(card[0]), 29,
				RoyalUi.GOLD_LIGHT)
			name_l.position = Vector2(12, 34)
			name_l.size = Vector2(cw - 24, 44)
			name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			name_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			holder.add_child(name_l)
			var img := TextureRect.new()
			img.texture = load(str(card[2]))
			img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			img.position = Vector2(cw * 0.5 - 82, 80)
			img.size = Vector2(164, 140)
			img.pivot_offset = img.size * 0.5
			img.mouse_filter = Control.MOUSE_FILTER_IGNORE
			holder.add_child(img)
			RoyalUi.bob(img, 4.0, 1.7)
			RoyalUi.sparkle(holder, Vector2(cw * 0.5, 160),
				Vector2(56, 42), Color(1, 0.85, 0.3), 14)
			var btn := RoyalUi.button(str(card[1]), 30, RoyalUi.GREEN)
			btn.position = Vector2(28, 238)
			btn.size = Vector2(cw - 56, 72)
			var fn: Callable = card[3]
			btn.pressed.connect(fn)
			holder.add_child(btn)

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
	l.custom_minimum_size = Vector2(size.x - 116, 56)
	box.add_child(l)

func _row3(box: VBoxContainer, cards: Array, art: String = "") -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	box.add_child(row)
	var cw := (size.x - 116.0 - 32.0) / 3.0
	var idx := 0
	for c in cards:
		var holder := Control.new()
		holder.custom_minimum_size = Vector2(cw, 268 if art != "" else 252)
		row.add_child(holder)
		var panel := Panel.new()
		panel.add_theme_stylebox_override("panel", RoyalUi.card_style())
		panel.set_anchors_preset(Control.PRESET_FULL_RECT)
		holder.add_child(panel)
		var card_art: String = art if art != "" else (str(c[3]) if c.size() > 3 else "")
		if art != "":
			# Dec 15 v126 (user): the Premium bag sits CENTRED inside
			# its box (it had dropped low / sat small at the top),
			# bigger, each tier a little grander; name smaller below
			# so it fits inside the card (SUPREME CHEST was clipped).
			var bag_w := 118.0 + float(idx) * 14.0
			var img := TextureRect.new()
			img.texture = load(card_art)
			img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			img.position = Vector2(cw * 0.5 - bag_w * 0.5, 26)
			img.size = Vector2(bag_w, 132)
			img.pivot_offset = img.size * 0.5
			img.mouse_filter = Control.MOUSE_FILTER_IGNORE
			if idx == 1:
				img.modulate = Color(1.08, 1.0, 0.92)
			elif idx == 2:
				img.modulate = Color(1.16, 1.02, 0.82)
			holder.add_child(img)
			RoyalUi.bob(img, 4.0, 1.7)
			RoyalUi.sparkle(holder, Vector2(cw * 0.5, 92), Vector2(52, 40),
				Color(1, 0.85, 0.3), 14)
			var title_l := RoyalUi.label(str(c[0]), 18)
			title_l.position = Vector2(6, 166)
			title_l.size = Vector2(cw - 12, 30)
			title_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			holder.add_child(title_l)
		else:
			var title_l := RoyalUi.label(str(c[0]), 21)
			title_l.position = Vector2(6, 14)
			title_l.size = Vector2(cw - 12, 62)
			title_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			title_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			holder.add_child(title_l)
			if card_art != "":
				# Fitting supplied icon filling the middle, animated.
				var img := TextureRect.new()
				img.texture = load(card_art)
				img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				img.position = Vector2(cw * 0.5 - 52, 76)
				img.size = Vector2(104, 92)
				img.pivot_offset = img.size * 0.5
				img.mouse_filter = Control.MOUSE_FILTER_IGNORE
				holder.add_child(img)
				RoyalUi.bob(img, 4.0, 1.6)
				RoyalUi.sparkle(holder, Vector2(cw * 0.5, 122), Vector2(48, 36),
					Color(1, 0.85, 0.3), 12)
		var btn := RoyalUi.button(str(c[1]), 22, RoyalUi.GREEN)
		btn.position = Vector2(12, holder.custom_minimum_size.y - 84)
		btn.size = Vector2(cw - 24, 68)
		var fn: Callable = c[2]
		btn.pressed.connect(fn)
		holder.add_child(btn)
		if c.size() > 4:
			_royal_buttons[String(c[4])] = btn
		idx += 1

func _pack_grid(box: VBoxContainer, kind: String, packs: Array, is_gem: bool) -> void:
	for r in range(2):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)
		box.add_child(row)
		var cw := (size.x - 116.0 - 32.0) / 3.0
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
			# Dec 15 v126 (user): HIS supplied gem/coin images (red
			# gems, gold coins), small art for small packs, big art
			# for big packs, growing inside the card.
			var art_path := ""
			if kind == "gem":
				art_path = "res://art/shop_mine/gems_small.png" if i < 3 else "res://art/shop_mine/gems_big.png"
			else:
				art_path = "res://art/shop_mine/coins_small.png" if i < 3 else "res://art/shop_mine/coins_big.png"
			img.texture = load(art_path)
			img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			var grow := 0.72 + 0.09 * float(i % 3) + (0.10 if i >= 3 else 0.0)
			var iw := (cw - 28.0) * grow
			img.position = Vector2((cw - iw) * 0.5, 12 + (128.0 - 128.0 * grow) * 0.5)
			img.size = Vector2(iw, 128.0 * grow)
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
			btn.pressed.connect(func() -> void: _buy_gems(amt) if is_gem else _buy_coins(amt))
			holder.add_child(btn)

## Dec 18 (user shop video): every purchase goes through the one
## ShopData rule set — gems/coins deducted first or refused, money
## items grant only through real Play Billing (not wired yet, so
## they refuse plainly and grant nothing). No tap adds free items.
func _settle(res: Dictionary) -> void:
	_refresh_balances()
	_show_toast(String(res.get("msg", "")))

func _buy_coins(amt: int) -> void:
	var sv = get_node_or_null("/root/Save")
	if sv != null:
		_settle(ShopData.buy_coin_pack(sv, amt))

func _buy_gems(amt: int) -> void:
	var sv = get_node_or_null("/root/Save")
	var pack := ShopData.gem_pack_for_gems(amt)
	if sv != null and not pack.is_empty():
		_settle(ShopData.buy_money_item(sv, String(pack["label"]),
			String(pack["price"])))

func _buy_starter() -> void:
	var sv = get_node_or_null("/root/Save")
	if sv != null:
		_settle(ShopData.buy_money_item(sv,
			String(ShopData.STARTER_PACK["label"]),
			String(ShopData.STARTER_PACK["price"])))

## Dec 21 Royal Rewards: tap -> real rewarded test ad -> grant
## on earn only. Fail/early close = nothing, claimable again.
func _claim_royal(kind: String) -> void:
	var sv = get_node_or_null("/root/Save")
	if sv == null or _royal_busy != "":
		return
	if not ShopData.royal_available(sv, kind):
		_show_toast("Already claimed today — come back tomorrow!")
		_refresh_royal()
		return
	_royal_busy = kind
	_refresh_royal()
	_show_toast("Loading ad…")
	var reason := "shop_" + kind
	var earned := func(r: String, _sim: bool) -> void:
		if r != reason:
			return
		_royal_busy = ""
		match kind:
			"coins": _settle(ShopData.claim_free_coins(sv))
			"pucks": _settle(ShopData.claim_royal_pucks(sv))
			"trail": _settle(ShopData.claim_royal_trail(sv))
		_refresh_royal()
	var failed := func(r: String) -> void:
		if r != reason:
			return
		_royal_busy = ""
		_show_toast("Ad didn't finish — no reward. Tap to try again.")
		_refresh_royal()
	Ads.rewarded_earned.connect(earned, CONNECT_ONE_SHOT)
	Ads.rewarded_failed.connect(failed, CONNECT_ONE_SHOT)
	Ads.show_rewarded(reason)

## Button states: FREE/WATCH AD when claimable; after claiming,
## disabled with the live countdown to tomorrow's claim.
func _refresh_royal() -> void:
	var sv = get_node_or_null("/root/Save")
	if sv == null:
		return
	for kind in _royal_buttons.keys():
		var btn: Button = _royal_buttons[kind]
		if not is_instance_valid(btn):
			continue
		if _royal_busy == kind:
			btn.disabled = true
			btn.text = "LOADING…"
		elif ShopData.royal_available(sv, kind):
			btn.disabled = false
			btn.text = "FREE" if kind == "coins" else "WATCH AD"
		else:
			btn.disabled = true
			var left: int = sv.seconds_to_midnight()
			btn.text = "%02d:%02d:%02d" % [left / 3600, (left % 3600) / 60, left % 60]

func _buy_adfree() -> void:
	var sv = get_node_or_null("/root/Save")
	if sv != null:
		_settle(ShopData.buy_adfree(sv))

func _buy_chest(gem_cost: int) -> void:
	var sv = get_node_or_null("/root/Save")
	if sv != null:
		_settle(ShopData.buy_chest(sv, gem_cost))
