class_name EquipmentDec12
extends Control
signal closed
var tab := 0
var _content: Control
const TABS := ["Strikers", "Powers", "Pucks", "Trails", "Pockets"]
func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	size = get_viewport_rect().size
	var bg := TextureRect.new()
	bg.texture = load("res://art/equipment_dec12/equip-bg.png")
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	_text("Equipment", Vector2(size.x*0.5, 70), 54, Color(1,0.9,0.4))
	var back := _btn("◀", Rect2(16,36,80,80), func() -> void: emit_signal("closed"))
	back.add_theme_font_size_override("font_size", 52)
	for i in range(5):
		var img := TextureRect.new()
		img.texture = load("res://art/equipment_dec12/button-%d.png" % i)
		img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		img.stretch_mode = TextureRect.STRETCH_SCALE
		img.position = Vector2(16 + i*(size.x-32)/5.0, 120)
		img.size = Vector2((size.x-32)/5.0 - 8, 84)
		img.modulate = Color.WHITE if i == tab else Color(0.6,0.6,0.65)
		add_child(img)
		var b := _btn(TABS[i], Rect2(img.position, img.size), func() -> void: tab = i; _rebuild())
		b.add_theme_font_size_override("font_size", 30)
	_content = Control.new()
	_content.set_anchors_preset(Control.PRESET_FULL_RECT)
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_content)
	_rebuild()
func _rebuild() -> void:
	for c in _content.get_children(): c.queue_free()
	var items: Array = []
	var icons: Array = []
	if tab == 0:
		for i in range(ShopData.STRIKERS.size()):
			items.append(ShopData.STRIKERS[i]); icons.append("striker-%d" % i)
	elif tab == 1:
		for i in range(6):
			items.append({"name":["Freeze","Force","Precision","Time","Shield","Magnet"][i],"price":50000*(i+1)}); icons.append("trail-%d" % mini(i,4))
	elif tab == 2:
		for i in range(EquipmentData.PUCKS.size()):
			items.append(EquipmentData.PUCKS[i]); icons.append("puck-%d" % i)
	elif tab == 3:
		for i in range(EquipmentData.TRAILS.size()):
			items.append(EquipmentData.TRAILS[i]); icons.append("trail-%d" % mini(i,4))
	else:
		for i in range(EquipmentData.POCKETS.size()):
			items.append(EquipmentData.POCKETS[i]); icons.append("pocket-%d" % i)
	for i in range(items.size()):
		var it: Dictionary = items[i]
		var col := i % 2
		var row := i / 2
		var x := 24 + col*(size.x-48)/2.0
		var y := 230 + row*330
		var card := Panel.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.16,0.05,0.08,0.92)
		sb.border_color = Color(1,0.8,0.3)
		sb.set_border_width_all(4)
		sb.set_corner_radius_all(28)
		card.add_theme_stylebox_override("panel", sb)
		card.position = Vector2(x,y)
		card.size = Vector2((size.x-48)/2.0-12, 310)
		_content.add_child(card)
		var img := TextureRect.new()
		img.texture = load("res://art/equipment_dec12/%s.png" % icons[i])
		img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		img.position = Vector2(x+16,y+12)
		img.size = Vector2(card.size.x-32, 150)
		_content.add_child(img)
		_ctext(str(it["name"]), Vector2(x+card.size.x*0.5, y+185), 32, Color.WHITE)
		var price := int(it.get("price",0))
		var owned := _owned(str(it["id"]))
		var equipped := _equipped() == str(it["id"])
		var label := "USING" if equipped else ("USE" if owned else ("FREE" if price==0 else _fmt(price)+" coins"))
		var b := _btn(label, Rect2(x+36,y+222,card.size.x-72,64), func() -> void: _tap(it))
		b.add_theme_font_size_override("font_size", 30)
		b.reparent(_content)
func _owned(id: String) -> bool:
	var sv = get_node_or_null("/root/Save")
	if sv == null: return id in ["classic","none","golden_sun"]
	match tab:
		0: return sv.owned_strikers.has(id)
		1: return sv.owned_pucks.has(id)
		2: return sv.owned_trails.has(id)
		_: return sv.owned_pockets.has(id)
func _equipped() -> String:
	var sv = get_node_or_null("/root/Save")
	if sv == null: return ""
	match tab:
		0: return sv.equipped_striker
		1: return sv.equipped_puck
		2: return sv.equipped_trail
		_: return sv.equipped_pocket
func _tap(it: Dictionary) -> void:
	var sv = get_node_or_null("/root/Save")
	if sv == null: return
	var id := str(it["id"])
	if not _owned(id) and int(it.get("price",0)) > 0:
		_confirm_buy(it)
		return
	if not _owned(id):
		var price := int(it.get("price",0))
		if price > 0 and not sv.spend_coins(price): return
		match tab:
			0: sv.owned_strikers.append(id)
			1: sv.owned_pucks.append(id)
			2: sv.owned_trails.append(id)
			_: sv.owned_pockets.append(id)
	match tab:
		0: sv.equipped_striker = id
		1: sv.equipped_puck = id
		2: sv.equipped_trail = id
		_: sv.equipped_pocket = id
	sv.save_now()
	_rebuild()
func _fmt(n:int) -> String:
	if n>=1000000: return (str(n/1000000) if n%1000000==0 else str(n/100000.0/10.0))+"M"
	if n>=1000: return str(n/1000)+"k"
	return str(n)
func _text(t:String, c:Vector2, fs:int, col:Color) -> void:
	var l := Label.new(); l.text=t; l.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", load("res://art/Baloo2-Bold.ttf"))
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0.2,0.08,0.02))
	l.add_theme_constant_override("outline_size", 8)
	l.size=Vector2(600,70); l.position=c-Vector2(300,35); l.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(l)
func _ctext(t:String, c:Vector2, fs:int, col:Color) -> void:
	var l := Label.new(); l.text=t; l.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", load("res://art/Baloo2-Bold.ttf"))
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	l.size=Vector2(400,50); l.position=c-Vector2(200,25); l.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_content.add_child(l)
func _btn(t:String, r:Rect2, cb:Callable) -> Button:
	var b := Button.new(); b.text=t; b.flat=true; b.focus_mode=Control.FOCUS_NONE
	b.position=r.position; b.size=r.size
	b.add_theme_font_override("font", load("res://art/Baloo2-Bold.ttf"))
	b.add_theme_color_override("font_color", Color.WHITE)
	b.add_theme_color_override("font_outline_color", Color(0.2,0.08,0.02))
	b.add_theme_constant_override("outline_size", 8)
	b.pressed.connect(cb)
	add_child(b)
	return b

func _confirm_buy(it: Dictionary) -> void:
	var sv = get_node_or_null("/root/Save")
	var price := int(it.get("price",0))
	var dim := ColorRect.new()
	dim.color = Color(0,0,0,0.65)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var panel := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.22,0.04,0.07)
	sb.border_color = Color(1,0.8,0.3)
	sb.set_border_width_all(5)
	sb.set_corner_radius_all(32)
	panel.add_theme_stylebox_override("panel", sb)
	panel.size = Vector2(size.x*0.84, 430)
	panel.position = Vector2(size.x*0.08, size.y*0.5-215)
	panel.pivot_offset = panel.size*0.5
	panel.scale = Vector2(0.8,0.8)
	add_child(panel)
	create_tween().tween_property(panel,"scale",Vector2.ONE,0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var bal := int(sv.coins)
	var txt := str(it["name"]) + "\n\nPrice: " + _fmt(price) + " coins\nYour coins: " + _fmt(bal) + "\nAfter buying: " + _fmt(bal-price) + " coins"
	if bal < price:
		txt += "\n\nNot enough coins!"
	var l := Label.new()
	l.text = txt
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", load("res://art/Baloo2-Bold.ttf"))
	l.add_theme_font_size_override("font_size", 36)
	l.add_theme_color_override("font_color", Color.WHITE)
	l.size = Vector2(panel.size.x-40, 260)
	l.position = panel.position + Vector2(20,30)
	add_child(l)
	var buy := _btn("BUY", Rect2(panel.position+Vector2(40,320), Vector2(220,76)), func() -> void:
		dim.queue_free(); panel.queue_free(); l.queue_free()
		_do_buy(it))
	buy.add_theme_font_size_override("font_size", 38)
	var cancel := _btn("CANCEL", Rect2(panel.position+Vector2(panel.size.x-260,320), Vector2(220,76)), func() -> void:
		dim.queue_free(); panel.queue_free(); l.queue_free(); buy.queue_free())
	cancel.add_theme_font_size_override("font_size", 38)
	buy.pressed.connect(func() -> void: cancel.queue_free())
func _do_buy(it: Dictionary) -> void:
	var sv = get_node_or_null("/root/Save")
	var id := str(it["id"])
	var price := int(it.get("price",0))
	if price > 0 and not sv.spend_coins(price): return
	match tab:
		0: sv.owned_strikers.append(id)
		1: sv.owned_pucks.append(id)
		2: sv.owned_trails.append(id)
		_: sv.owned_pockets.append(id)
	match tab:
		0: sv.equipped_striker = id
		1: sv.equipped_puck = id
		2: sv.equipped_trail = id
		_: sv.equipped_pocket = id
	sv.save_now()
	_rebuild()
