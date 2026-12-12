class_name StageCarousel
extends Control

## 12 stage cards swipe carousel (Dec 11 art). Centre card big,
## neighbours peek, arrows + dots, code overlays for rewards/entry/rules.
signal stage_chosen(stage_id, entry_fee, reward)
signal closed

const STAGES := [
	["kandy", "Kandy Royal", 500, 900],
	["galle", "Galle Fort", 1000, 1800],
	["negombo", "Negombo Beach", 2500, 4500],
	["ella", "Ella Hills", 5000, 9000],
	["sigiriya", "Sigiriya Rock", 10000, 18000],
	["colombo", "Colombo Arena", 25000, 45000],
	["jaffna", "Jaffna Palm", 50000, 90000],
	["paris", "Paris Lights", 80000, 145000],
	["london", "London Bridge", 110000, 200000],
	["tokyo", "Tokyo Neon", 140000, 250000],
	["singapore", "Singapore Marina", 200000, 360000],
	["newyork", "New York Crown", 300000, 550000],
]

var mode_name := "Carrom"
var pieces := 9
var index := 5
var _cards: Array = []
var _dots: Label
var _drag_x := 0.0

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	size = get_viewport_rect().size
	var bg := ColorRect.new()
	bg.color = Color(0.25, 0.02, 0.05)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(bg)
	for i in range(STAGES.size()):
		var card := TextureRect.new()
		card.texture = load("res://art/stages_dec11/" + STAGES[i][0] + ".png")
		card.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		card.stretch_mode = TextureRect.STRETCH_SCALE
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(card)
		_cards.append(card)
	for side in [-1, 1]:
		var ab := Button.new()
		ab.text = "◀" if side < 0 else "▶"
		ab.add_theme_font_size_override("font_size", 64)
		ab.add_theme_color_override("font_color", Color(1, 0.85, 0.25))
		ab.flat = true
		ab.focus_mode = Control.FOCUS_NONE
		ab.set_meta("arrow", side)
		add_child(ab)
		ab.pressed.connect(_on_arrow.bind(side))
	var back := Button.new()
	back.text = "◀"
	back.flat = true
	back.add_theme_font_size_override("font_size", 56)
	back.add_theme_color_override("font_color", Color(1, 0.85, 0.25))
	back.position = Vector2(16, 36)
	back.size = Vector2(90, 90)
	back.z_index = 40
	add_child(back)
	back.pressed.connect(func() -> void: emit_signal("closed"))
	_dots = Label.new()
	_dots.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dots.add_theme_font_size_override("font_size", 36)
	_dots.add_theme_color_override("font_color", Color(1, 0.85, 0.4))
	add_child(_dots)
	_layout()

func _on_arrow(side: int) -> void:
	index = clampi(index + side, 0, STAGES.size() - 1)
	_layout()

func _process(_delta: float) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	for c in get_children():
		if c.has_meta("arrow"):
			var side: int = c.get_meta("arrow")
			c.modulate.a = 0.35 if (side < 0 and index == 0) or (side > 0 and index == STAGES.size() - 1) else 0.75 + 0.25 * sin(t * 3.0)

func _fmt(n: int) -> String:
	if n >= 1000000:
		return "1M"
	if n >= 1000:
		return str(n / 1000) + "k"
	return str(n)

func _layout() -> void:
	var s := get_viewport_rect().size
	if s.x <= 0.0:
		s = Vector2(720, 1640)
	var cw := s.x * 0.78
	var ch := cw * 1.5
	for i in range(_cards.size()):
		var card: TextureRect = _cards[i]
		var off := i - index
		var scale_k := 1.0 if off == 0 else 0.82
		card.size = Vector2(cw * scale_k, ch * scale_k)
		card.position = Vector2(s.x * 0.5 - card.size.x * 0.5 + off * s.x * 0.72,
			s.y * 0.5 - card.size.y * 0.5)
		card.modulate = Color.WHITE if off == 0 else Color(0.55, 0.55, 0.6)
		card.visible = abs(off) <= 1
		card.z_index = 10 - abs(off)
	# overlays on centre card: rewards / entry / rules
	for c in get_children():
		if c.has_meta("overlay"):
			c.queue_free()
	var st = STAGES[index]
	var cx := s.x * 0.5
	var top := s.y * 0.5 - ch * 0.5
	_overlay(_fmt(st[3]), Vector2(cx + 70, top + ch * 0.545), 46, Color(1, 0.9, 0.4))
	_overlay("Entry fee: " + _fmt(st[2]), Vector2(cx, top + ch * 0.765), 38, Color.WHITE)
	_overlay(str(pieces) + " pieces • " + mode_name, Vector2(cx, top + ch * 0.862), 32, Color(0.30, 0.15, 0.0), 0)
	_dots.text = ""
	for i in range(STAGES.size()):
		_dots.text += "●" if i == index else "○"
	for c in get_children():
		if c.has_meta("arrow"):
			var side: int = c.get_meta("arrow")
			c.size = Vector2(90, 120)
			c.position = Vector2(6 if side < 0 else s.x - 96, s.y * 0.5 - 60)
			c.z_index = 30
	var play := Button.new()
	play.text = "▶  PLAY"
	play.set_meta("overlay", true)
	play.add_theme_font_override("font", load("res://art/Baloo2-Bold.ttf"))
	play.add_theme_font_size_override("font_size", 48)
	play.add_theme_color_override("font_color", Color.WHITE)
	var psb := StyleBoxFlat.new()
	psb.bg_color = Color(0.1, 0.65, 0.2)
	psb.border_color = Color(1, 0.85, 0.3)
	psb.set_border_width_all(5)
	psb.set_corner_radius_all(36)
	play.add_theme_stylebox_override("normal", psb)
	play.add_theme_stylebox_override("hover", psb)
	play.add_theme_stylebox_override("pressed", psb)
	play.size = Vector2(340, 96)
	play.position = Vector2(cx - 170, top + ch + 24)
	play.z_index = 25
	add_child(play)
	play.pressed.connect(func() -> void:
		var st2 = STAGES[index]
		emit_signal("stage_chosen", st2[0], st2[2], st2[3]))
	_dots.position = Vector2(0, s.y * 0.5 + ch * 0.5 + 140)
	_dots.size = Vector2(s.x, 50)

func _overlay(text: String, centre: Vector2, fs: int, col: Color, outline: int = 10) -> void:
	var l := Label.new()
	l.text = text
	l.set_meta("overlay", true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_font_override("font", load("res://art/Baloo2-Bold.ttf"))
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	l.add_theme_color_override("font_outline_color", Color(0.2, 0.08, 0.02))
	l.add_theme_constant_override("outline_size", outline)
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.size = Vector2(600, 60)
	l.position = centre - Vector2(300, 30)
	l.z_index = 20
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		_drag_x = event.position.x
	elif event is InputEventMouseButton and not event.pressed:
		var dx: float = event.position.x - _drag_x
		if dx < -60 and index < STAGES.size() - 1:
			index += 1
			_layout()
		elif dx > 60 and index > 0:
			index -= 1
			_layout()
		elif abs(dx) <= 10:
			var st = STAGES[index]
			emit_signal("stage_chosen", st[0], st[2], st[3])
