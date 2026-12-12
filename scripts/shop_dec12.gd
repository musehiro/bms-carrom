extends Control
signal closed
var start_tab := "gems"
func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	size = get_viewport_rect().size
	var bg := ColorRect.new()
	bg.color = Color(0.25,0.02,0.05)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var panel := TextureRect.new()
	panel.texture = load("res://art/shop_dec12/shop_panel.png")
	panel.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	panel.stretch_mode = TextureRect.STRETCH_SCALE
	panel.size = Vector2(size.x*0.96, size.y*0.94)
	panel.position = Vector2(size.x*0.02, size.y*0.03)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(size.x*0.06, size.y*0.22)
	scroll.size = Vector2(size.x*0.88, size.y*0.70)
	add_child(scroll)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(size.x*0.86, 0)
	box.add_theme_constant_override("separation", 24)
	scroll.add_child(box)
	_section(box, "SPECIAL OFFERS")
	_offer(box)
	_section(box, "ROYAL REWARDS")
	_rewards(box)
	_section(box, "PREMIUM CHESTS")
	_chests(box)
	_section(box, "GEMS")
	_grid(box, "gem", [[50,"$0.99"],[150,"$2.99"],[400,"$4.99"],[900,"$9.99"],[2000,"$19.99"],[5000,"$49.99"]], true)
	_section(box, "COINS")
	_grid(box, "coin", [[250000,"5 gems"],[550000,"10 gems"],[1200000,"20 gems"],[3000000,"45 gems"],[7000000,"100 gems"],[15000000,"200 gems"]], false)
	var x := TextureButton.new()
	x.texture_normal = load("res://art/shop_dec12/btn5.png")
	x.ignore_texture_size = true
	x.stretch_mode = TextureButton.STRETCH_SCALE
	x.size = Vector2(84,84)
	x.position = Vector2(size.x-104, 28)
	x.z_index = 50
	add_child(x)
	x.pressed.connect(func() -> void: emit_signal("closed"))
func _section(box: VBoxContainer, t: String) -> void:
	var l := Label.new()
	l.text = t
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", load("res://art/Baloo2-Bold.ttf"))
	l.add_theme_font_size_override("font_size", 48)
	l.add_theme_color_override("font_color", Color(1,0.9,0.4))
	box.add_child(l)
func _grid(box: VBoxContainer, kind: String, packs: Array, is_gem: bool) -> void:
	for r in range(2):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 18)
		box.add_child(row)
		for c in range(3):
			var i := r*3+c
			var cell := VBoxContainer.new()
			cell.custom_minimum_size = Vector2(size.x*0.26, 0)
			row.add_child(cell)
			var b := TextureButton.new()
			b.texture_normal = load("res://art/shop_dec12/%s%d.png" % [kind,i])
			b.ignore_texture_size = true
			b.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
			b.custom_minimum_size = Vector2(size.x*0.26, size.x*0.26)
			b.pivot_offset = b.custom_minimum_size*0.5
			cell.add_child(b)
			var l := Label.new()
			l.text = "%s\n%s" % [_fmt(int(packs[i][0])), str(packs[i][1])]
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			l.add_theme_font_override("font", load("res://art/Baloo2-Bold.ttf"))
			l.add_theme_font_size_override("font_size", 32)
			l.add_theme_color_override("font_color", Color.WHITE)
			cell.add_child(l)
			var amt := int(packs[i][0])
			b.pressed.connect(func() -> void:
				var tw := create_tween()
				tw.tween_property(b,"scale",Vector2(0.9,0.9),0.08)
				tw.tween_property(b,"scale",Vector2.ONE,0.15)
				_buy(amt, is_gem))
func _buy(amt: int, is_gem: bool) -> void:
	var sv = get_node_or_null("/root/Save")
	if sv == null: return
	if is_gem:
		sv.gems += amt
	else:
		var cost: int = [5,10,20,45,100,200][[250000,550000,1200000,3000000,7000000,15000000].find(amt)]
		if sv.gems < cost: return
		sv.gems -= cost
		sv.coins += amt
	sv.save_now()
func _fmt(n: int) -> String:
	if n >= 1000000: return str(n/1000000) + "M"
	if n >= 1000: return str(n/1000) + "k"
	return str(n)

func _card(parent: Control, title: String, btn_text: String, fn: Callable) -> void:
	var cell := VBoxContainer.new()
	cell.custom_minimum_size = Vector2(size.x*0.26, 0)
	parent.add_child(cell)
	var l := Label.new()
	l.text = title
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_override("font", load("res://art/Baloo2-Bold.ttf"))
	l.add_theme_font_size_override("font_size", 30)
	l.add_theme_color_override("font_color", Color.WHITE)
	cell.add_child(l)
	var b := Button.new()
	b.text = btn_text
	b.custom_minimum_size = Vector2(size.x*0.26, 64)
	b.add_theme_font_override("font", load("res://art/Baloo2-Bold.ttf"))
	b.add_theme_font_size_override("font_size", 30)
	b.add_theme_color_override("font_color", Color.WHITE)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.1,0.65,0.2)
	sb.border_color = Color(1,0.85,0.3)
	sb.set_border_width_all(4)
	sb.set_corner_radius_all(20)
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb)
	b.add_theme_stylebox_override("pressed", sb)
	b.pressed.connect(fn)
	cell.add_child(b)
func _offer(box: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	box.add_child(row)
	_card(row, "NO ADS\n1 hour", "100,000 coins", func() -> void: pass)
	_card(row, "Starter Pack\n50 gems + 250k", "$0.99", func() -> void: _buy(50, true))
	_card(row, "Golden Striker\nLegendary", "1.5M coins", func() -> void: pass)
func _rewards(box: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	box.add_child(row)
	_card(row, "Coins x500", "FREE", func() -> void: _buy(500, false))
	_card(row, "Pucks x5", "Watch AD", func() -> void: pass)
	_card(row, "Trail x5", "Watch AD", func() -> void: pass)
func _chests(box: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	box.add_child(row)
	_card(row, "Pro Chest", "100 gems", func() -> void: pass)
	_card(row, "Master Chest", "200 gems", func() -> void: pass)
	_card(row, "Supreme Chest", "520 gems", func() -> void: pass)
