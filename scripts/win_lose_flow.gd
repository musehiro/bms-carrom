class_name WinLoseFlow
extends Control

## Dec 12 win/lose flow (user videos): win = YOU WIN+confetti+sound ->
## Coin Rewards bonus% -> Ads Break -> ad -> Victory Chest -> Winner VS.
## Lose = OPPONENT WINS -> Coin Rewards refund% -> Ads Break -> ad ->
## VS (winner opponent) -> Support Chest. Art: art/winlose_dec12/.
signal finished(won, coins_awarded)
signal ad_requested(kind)  # "bonus" / "refund" / "chest" / "support"

var won := true
var win_coins := 100000
var entry_fee := 55000
var player_name := "Bm"
var opponent_name := "Opponent"
var player_avatar: Texture2D = null
var opponent_avatar: Texture2D = null
var _pct := 30
var _in_ads_break := false
var _pct_dir := 1
var _amount_label: Label
var _pct_label: Label
var _t := 0.0

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_STOP

func _bg(col := Color(0.3, 0.02, 0.06, 0.92)) -> void:
	var r := ColorRect.new()
	r.color = col
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(r)

func _img(path: String, rect: Rect2) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = load(path)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	tr.position = rect.position
	tr.size = rect.size
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tr)
	return tr

func _text(t: String, centre: Vector2, fs: int, col := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = t
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_font_override("font", load("res://art/royal/Cinzel-Bold.ttf"))
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	l.add_theme_color_override("font_outline_color", Color(0.25, 0.1, 0.02))
	l.add_theme_constant_override("outline_size", 10)
	l.add_theme_constant_override("shadow_offset_x", 3)
	l.add_theme_constant_override("shadow_offset_y", 3)
	l.size = Vector2(680, 80)
	l.position = centre - Vector2(340, 40)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l

func _button(t: String, rect: Rect2, fn: Callable) -> Button:
	var b := Button.new()
	b.flat = true
	b.text = t
	b.add_theme_color_override("font_color", Color.WHITE)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", Color(1, 0.95, 0.8))
	b.add_theme_color_override("font_outline_color", Color(0.1, 0.3, 0.05))
	b.add_theme_constant_override("outline_size", 8)
	b.z_index = 50
	b.position = rect.position
	b.size = rect.size
	b.add_theme_font_size_override("font_size", 40)
	b.add_theme_font_override("font", load("res://art/royal/Cinzel-Bold.ttf"))
	add_child(b)
	b.pressed.connect(fn)
	return b

func _clear() -> void:
	for c in get_children():
		c.queue_free()

func show_banner() -> void:
	_clear()
	# Dec 14: royal win/lose banner — trophy, animated stars,
	# confetti on a win; grey stars on a loss.
	var bg := TextureRect.new()
	bg.texture = preload("res://art/royal/gameplay_bg.jpg")
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var s := get_viewport_rect().size
	var stars := _img("res://art/royal/stars.png",
		Rect2(s.x * 0.5 - 210, s.y * 0.10, 420, 200))
	if not won:
		stars.modulate = Color(0.45, 0.45, 0.5)
	stars.pivot_offset = stars.size * 0.5
	stars.scale = Vector2(0.2, 0.2)
	create_tween().tween_property(stars, "scale", Vector2.ONE, 0.55) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var trophy := _img("res://art/royal/trophy.png",
		Rect2(s.x * 0.5 - 190, s.y * 0.26, 380, 420))
	if not won:
		trophy.modulate = Color(0.55, 0.55, 0.6)
	_bob(trophy)
	_text("YOU WIN!" if won else "OPPONENT WINS", Vector2(s.x * 0.5, s.y * 0.66),
		72, Color(1, 0.85, 0.25) if won else Color(0.92, 0.90, 0.88))
	_text(player_name + "  vs  " + opponent_name, Vector2(s.x * 0.5, s.y * 0.73),
		36, Color(0.98, 0.94, 0.86))
	if won:
		_confetti()
		_sparkles(Vector2(s.x * 0.5, s.y * 0.40), Vector2(260, 220))
	_play("win" if won else "lose")
	get_tree().create_timer(2.4).timeout.connect(show_coin_rewards)

func _confetti() -> void:
	var p := CPUParticles2D.new()
	var s := get_viewport_rect().size
	p.position = Vector2(s.x * 0.5, -20)
	p.amount = 160
	p.lifetime = 2.4
	p.one_shot = true
	p.explosiveness = 0.9
	p.direction = Vector2(0, 1)
	p.spread = 55.0
	p.initial_velocity_min = 260.0
	p.initial_velocity_max = 520.0
	p.gravity = Vector2(0, 420)
	p.scale_amount_min = 4.0
	p.scale_amount_max = 8.0
	p.color_ramp = _ramp()
	add_child(p)
	p.emitting = true

func _ramp() -> Gradient:
	var g := Gradient.new()
	g.set_color(0, Color(1, 0.8, 0.2))
	g.add_point(0.35, Color(0.95, 0.25, 0.35))
	g.add_point(0.7, Color(0.25, 0.8, 0.45))
	g.set_color(1, Color(0.3, 0.6, 1))
	return g

func _sparkles(centre: Vector2, spread: Vector2) -> void:
	var p := CPUParticles2D.new()
	p.position = centre
	p.amount = 40
	p.lifetime = 1.6
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = spread
	p.direction = Vector2(0, -1)
	p.spread = 40.0
	p.initial_velocity_min = 30.0
	p.initial_velocity_max = 90.0
	p.gravity = Vector2(0, -40)
	p.scale_amount_min = 3.0
	p.scale_amount_max = 6.0
	p.color = Color(1, 0.85, 0.3)
	add_child(p)
	p.emitting = true

func _bob(node: Control) -> void:
	node.pivot_offset = node.size * 0.5
	var tw := create_tween().set_loops()
	tw.tween_property(node, "scale", Vector2(1.03, 1.03), 0.7).set_trans(Tween.TRANS_SINE)
	tw.tween_property(node, "scale", Vector2.ONE, 0.7).set_trans(Tween.TRANS_SINE)

func _play(kind: String) -> void:
	# Own synthesized sounds via Sfx autoload when present.
	var sfx = get_node_or_null("/root/Sfx")
	if sfx != null and sfx.has_method("play"):
		sfx.call("play", kind)

func show_coin_rewards() -> void:
	_clear()
	_bg()
	var s := get_viewport_rect().size
	var w := s.x * 0.86
	var panel := _img("res://art/winlose_dec12/coin-rewards-panel.png",
		Rect2(s.x * 0.5 - w * 0.5, s.y * 0.16, w, w * 1.09))
	# no panel bob: text is separate, must move WITH image or not at all
	_sparkles(Vector2(s.x * 0.5, s.y * 0.16 + w * 0.42), Vector2(w * 0.32, w * 0.16))
	_text("Coin Rewards", Vector2(s.x * 0.5, s.y * 0.16 + w * 0.10), 52, Color.WHITE)
	_amount_label = _text("", Vector2(s.x * 0.5, s.y * 0.16 + w * 0.56), 60, Color(1, 0.9, 0.4))
	_pct_label = _text("", Vector2(s.x * 0.5, s.y * 0.16 + w * 0.64), 40, Color.WHITE)
	_text("Get extra coins by watching an ad" if won else "Watch an ad for entry-fee refund",
		Vector2(s.x * 0.5, s.y * 0.16 + w * 0.76), 27, Color(0.95, 0.9, 0.8))
	_button("Collect  ▶ AD", Rect2(s.x * 0.5 - 170, s.y * 0.16 + w * 0.845, 340, 72),
		func() -> void: show_ads_break("bonus" if won else "refund"))
	_button("✕", Rect2(s.x - 96, 36, 72, 72), func() -> void: show_chest())
	_update_amount()

func _base_amount() -> int:
	return win_coins if won else entry_fee

func _update_amount() -> void:
	if _amount_label == null:
		return
	var amt := int(_base_amount() * _pct / 100.0)
	_amount_label.text = str(amt)
	_pct_label.text = ("Bonus " if won else "Refund ") + str(_pct) + "%"

func _process(delta: float) -> void:
	if _amount_label == null or not is_instance_valid(_amount_label):
		return
	_t += delta
	if _t > 0.18:
		_t = 0.0
		var steps := [10, 20, 30, 40, 50, 60, 70, 80, 90, 100, 90, 80, 70, 60, 50, 40, 30, 20]
		var i := steps.find(_pct)
		_pct = steps[(i + 1) % steps.size()]
		_update_amount()

func show_ads_break(kind: String) -> void:
	_in_ads_break = true
	_amount_label = null
	_clear()
	_bg()
	var s := get_viewport_rect().size
	var w := s.x * 0.8
	_img("res://art/winlose_dec12/ads-break.png",
		Rect2(s.x * 0.5 - w * 0.5, s.y * 0.2, w, w * 1.09))
	_text("Ads Break", Vector2(s.x * 0.5, s.y * 0.2 + w * 0.72), 52)
	_text("Please wait while an ad is being set up", Vector2(s.x * 0.5, s.y * 0.2 + w * 0.84), 32)
	_button("✕", Rect2(s.x - 96, 36, 72, 72), func() -> void: ad_finished())
	emit_signal("ad_requested", kind)
	# never get stuck: if ad never returns, move on after 10s
	get_tree().create_timer(10.0).timeout.connect(func() -> void:
		if is_instance_valid(self) and _in_ads_break:
			ad_finished())

func ad_finished() -> void:
	if not _in_ads_break:
		return
	_in_ads_break = false
	show_chest()

func show_chest() -> void:
	_clear()
	_bg()
	var s := get_viewport_rect().size
	var w := s.x * 0.84
	var chest := _img("res://art/winlose_dec12/" + ("victory-chest.png" if won else "support-chest.png"),
		Rect2(s.x * 0.5 - w * 0.5, s.y * 0.18, w, w))
	_bob(chest)
	_sparkles(Vector2(s.x * 0.5, s.y * 0.18 + w * 0.45), Vector2(w * 0.36, w * 0.3))
	_text("Victory Chest" if won else "Support Chest", Vector2(s.x * 0.5, s.y * 0.14), 56, Color(1, 0.9, 0.4))
	_play("chest")
	_button("Watch  ▶ AD", Rect2(s.x * 0.5 - 170, s.y * 0.18 + w + 30, 340, 84),
		func() -> void:
			emit_signal("ad_requested", "chest" if won else "support")
			get_tree().create_timer(6.0).timeout.connect(func() -> void: show_vs()))
	_button("✕", Rect2(s.x - 110, 60, 80, 80), show_vs)

func _avatar(centre: Vector2, is_player: bool) -> void:
	var tex: Texture2D = player_avatar if is_player else opponent_avatar
	if tex != null:
		var pic := TextureRect.new()
		pic.texture = tex
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		pic.size = Vector2(190, 190)
		pic.position = centre - Vector2(95, 95)
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(pic)
	var frame := Panel.new()
	frame.size = Vector2(190, 190)
	frame.position = centre - Vector2(95, 95)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.15, 0.45, 0.9) if is_player else Color(0.45, 0.2, 0.55)
	sb.border_color = Color(1, 0.8, 0.25)
	sb.set_border_width_all(8)
	sb.set_corner_radius_all(24)
	frame.add_theme_stylebox_override("panel", sb)
	add_child(frame)
	var tw := create_tween().set_loops()
	tw.tween_property(frame, "modulate", Color(1.25, 1.15, 0.85), 0.6)
	tw.tween_property(frame, "modulate", Color.WHITE, 0.6)
	_sparkles(centre, Vector2(105, 105))
	var head := Panel.new()
	head.size = Vector2(76, 76)
	head.position = centre - Vector2(38, 62)
	var hb := StyleBoxFlat.new()
	hb.bg_color = Color(0.85, 0.92, 1)
	hb.set_corner_radius_all(38)
	head.add_theme_stylebox_override("panel", hb)
	add_child(head)
	var shoulders := Panel.new()
	shoulders.size = Vector2(130, 70)
	shoulders.position = centre - Vector2(65, -18)
	var shb := StyleBoxFlat.new()
	shb.bg_color = Color(0.85, 0.92, 1)
	shb.set_corner_radius_all(34)
	shoulders.add_theme_stylebox_override("panel", shb)
	add_child(shoulders)
	_bob(frame)

func show_vs() -> void:
	_load_player_avatar()
	_clear()
	var s := get_viewport_rect().size
	_img("res://art/winlose_dec12/winner-vs-bg.png", Rect2(0, 0, s.x, s.y))
	if won:
		_confetti()
	_sparkles(Vector2(s.x * 0.5, s.y * 0.4), Vector2(s.x * 0.4, s.y * 0.25))
	_avatar(Vector2(s.x * 0.28, s.y * 0.42), true)
	_avatar(Vector2(s.x * 0.72, s.y * 0.42), false)
	_text("Winner", Vector2(s.x * (0.28 if won else 0.72), s.y * 0.28), 64, Color(1, 0.85, 0.25))
	_text(player_name, Vector2(s.x * 0.28, s.y * 0.52), 44)
	_text("VS", Vector2(s.x * 0.5, s.y * 0.44), 72, Color(1, 0.85, 0.25))
	_text(opponent_name, Vector2(s.x * 0.72, s.y * 0.52), 44)
	_text("Rewards  " + str(win_coins if won else int(entry_fee * 0.3)),
		Vector2(s.x * 0.5, s.y * 0.66), 44, Color(1, 0.9, 0.4))
	_button("Continue", Rect2(s.x * 0.5 - 170, s.y * 0.78, 340, 84),
		func() -> void: emit_signal("finished", won, win_coins if won else 0))

func _load_player_avatar() -> void:
	var sv = get_node_or_null("/root/Save")
	if sv == null or String(sv.get("avatar_url")) == "" or player_avatar != null:
		return
	var http := HTTPRequest.new()
	add_child(http)
	http.request_completed.connect(func(_r, code, _h, body):
		if code == 200 and body.size() > 0:
			var img := Image.new()
			if img.load_jpg_from_buffer(body) == OK or img.load_png_from_buffer(body) == OK:
				player_avatar = ImageTexture.create_from_image(img)
				show_vs())
	http.request(String(sv.get("avatar_url")))
