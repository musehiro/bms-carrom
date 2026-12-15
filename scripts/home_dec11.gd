class_name HomeDec11
extends Control

## Dec 11/12 home: ChatGPT element art, everything animated.
## Design space 841x1870, scaled to fit viewport (720x1640 phone).
signal carrom_chosen
signal discpool_chosen
signal freestyle_chosen
signal arena_chosen
signal lucky_shot_chosen
signal chests_chosen
signal daily_chosen
signal leaderboard_chosen
signal shop_chosen
signal friends_chosen
signal equipment_chosen
signal events_chosen
signal profile_chosen
signal settings_chosen
signal mail_chosen
signal adfree_chosen
signal doubles_chosen
signal same_level_chosen
signal nearby_chosen
signal nav_friends
signal nav_leaderboard
signal nav_home
signal nav_equipment
signal nav_store
signal achievements_chosen
signal open_shop
signal open_shop_currency
signal open_howto
signal open_aim_assist
signal watch_ad_coins
signal watch_ad_daily
signal sign_out_requested
signal save_progress_requested
signal sign_in_requested
signal play_broke_bot
signal profile_requested
signal pass_requested
signal invite_accept_chosen(invite)
signal invite_send_chosen(player)
signal group_invite_send_chosen(players)

const DW := 841.0
const DH := 1870.0

var coins_label: Label
var gems_label: Label
var level_label: Label
var _t := 0.0
var _anim: Array = []  # [node, base_pos, kind, phase]

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := TextureRect.new()
	bg.texture = load("res://art/home_user/bg.jpg")
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	_u("profile_top", Rect2(0, 10, 300, 140), "profile_requested")
	_u("coins", Rect2(310, 15, 250, 90), "open_shop_currency")
	_u("gems", Rect2(575, 15, 250, 90), "open_shop_currency")
	coins_label = _label(Rect2(330, 30, 150, 60), "100,000")
	gems_label = _label(Rect2(595, 30, 150, 60), "0")
	level_label = _label(Rect2(140, 108, 150, 42), "LV 1")
	# Dec 15: no duplicate gem pill visual (it read as a second
	# empty gem balance); the daily-bonus tap zone stays.
	_zone(Rect2(520, 115, 300, 80), "watch_ad_daily", null)
	_u("shop", Rect2(5, 300, 130, 145), "nav_store")
	_u("equip", Rect2(5, 460, 130, 145), "nav_equipment")
	_u("friends", Rect2(5, 620, 130, 145), "nav_friends")
	_u("leader", Rect2(5, 780, 130, 145), "nav_leaderboard")
	_u("wheel", Rect2(706, 300, 130, 145), "chests_chosen")
	_u("chest", Rect2(706, 460, 130, 145), "chests_chosen")
	_u("mail", Rect2(706, 620, 130, 145), "mail_chosen")
	_u("settings", Rect2(706, 780, 130, 145), "_settings")
	_u("bot", Rect2(150, 560, 260, 240), "discpool_chosen")
	_u("2p", Rect2(430, 560, 260, 240), "carrom_chosen")
	_u("4p", Rect2(150, 820, 260, 240), "doubles_chosen")
	_u("free", Rect2(430, 820, 260, 240), "freestyle_chosen")
	_u("home", Rect2(5, 1680, 160, 165), "nav_home")
	_u("pass", Rect2(170, 1680, 160, 165), "pass_requested")
	_u("events", Rect2(340, 1660, 170, 185), "events_chosen")
	_u("howto", Rect2(515, 1680, 160, 165), "open_howto")
	_u("profile", Rect2(680, 1680, 160, 165), "profile_requested")
	refresh()

func _u(tex_name: String, r: Rect2, sig: String) -> void:
	var sc := _scale()
	var tr := TextureRect.new()
	tr.texture = load("res://art/home_user/" + tex_name + ".png")
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.position = Vector2(r.position.x * sc.x, r.position.y * sc.y)
	tr.size = Vector2(r.size.x * sc.x, r.size.y * sc.y)
	tr.pivot_offset = tr.size * 0.5
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tr)
	_anim.append([tr, tr.position, "bob", randf() * TAU])
	if sig != "":
		_zone(r, sig, tr)

func _icon(tex_name: String, r: Rect2, sig: String) -> void:
	var sc := _scale()
	var tr := TextureRect.new()
	tr.texture = load("res://art/dec13_named/" + tex_name + ".png")
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.position = Vector2(r.position.x * sc.x, r.position.y * sc.y)
	tr.size = Vector2(r.size.x * sc.x, r.size.y * sc.y)
	tr.pivot_offset = tr.size * 0.5
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tr)
	_anim.append([tr, tr.position, "bob", randf() * TAU])
	if sig != "":
		_zone(r, sig, tr)

func _card(tex_name: String, r: Rect2, sig: String) -> void:
	var sc := _scale()
	var tr := TextureRect.new()
	tr.texture = load("res://art/dec13_named/" + tex_name + ".png")
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.position = Vector2(r.position.x * sc.x, r.position.y * sc.y)
	tr.size = Vector2(r.size.x * sc.x, r.size.y * sc.y)
	tr.pivot_offset = tr.size * 0.5
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tr)
	_anim.append([tr, tr.position, "shine", 0.0])
	if sig != "":
		_zone(r, sig, tr)

func _mode_btn(text: String, r: Rect2, sig: String, tex: String) -> void:
	var sc := _scale()
	var tr := TextureRect.new()
	tr.texture = load("res://art/dec13_named/" + tex + ".png")
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.position = Vector2(r.position.x * sc.x, r.position.y * sc.y)
	tr.size = Vector2(r.size.x * sc.x, r.size.y * sc.y)
	tr.pivot_offset = tr.size * 0.5
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tr)
	_anim.append([tr, tr.position, "pulse", randf() * TAU])
	var l := _label(r, text)
	l.add_theme_font_size_override("font_size", int(64 * sc.x))
	_zone(r, sig, tr)

func _scale() -> Vector2:
	var s := get_viewport_rect().size
	if s.x <= 0.0:
		s = Vector2(720, 1640)
	return Vector2(s.x / DW, s.y / DH)

func _add(tex_name: String, r: Rect2, sig: String, kind: String) -> void:
	var sc := _scale()
	var tr := TextureRect.new()
	tr.texture = load("res://art/home_dec11/" + tex_name + ".png")
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.position = Vector2(r.position.x * sc.x, r.position.y * sc.y)
	tr.size = Vector2(r.size.x * sc.x, r.size.y * sc.y)
	tr.pivot_offset = tr.size * 0.5
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tr)
	_anim.append([tr, tr.position, kind, randf() * TAU])
	if sig != "":
		_zone(r, sig, tr)

func _zone(r: Rect2, sig: String, squash: TextureRect = null) -> void:
	var sc := _scale()
	var b := Button.new()
	b.flat = true
	b.position = Vector2(r.position.x * sc.x, r.position.y * sc.y)
	b.size = Vector2(r.size.x * sc.x, r.size.y * sc.y)
	b.focus_mode = Control.FOCUS_NONE
	add_child(b)
	b.pressed.connect(func() -> void:
		if sig.begins_with("_"):
			call(sig)
		else:
			emit_signal(sig))
	if squash != null:
		b.button_down.connect(func() -> void: squash.scale = Vector2(0.96, 0.94))
		b.button_up.connect(func() -> void: squash.scale = Vector2.ONE)

func _label(r: Rect2, text: String) -> Label:
	var sc := _scale()
	var l := Label.new()
	l.text = text
	l.position = Vector2(r.position.x * sc.x, r.position.y * sc.y)
	l.size = Vector2(r.size.x * sc.x, r.size.y * sc.y)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", load("res://art/royal/Cinzel-Bold.ttf"))
	l.add_theme_font_size_override("font_size", int(38 * sc.x))
	l.add_theme_color_override("font_color", Color(1,0.85,0.35))
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l

func _maybe_golden_trial() -> void:
	var sv = get_node_or_null("/root/Save")
	if sv == null:
		return
	if int(sv.get("matches_played")) < 20:
		return
	if bool(sv.get("golden_trial_offered")):
		return
	if "golden" in sv.get("owned_strikers"):
		return
	sv.set("golden_trial_offered", true)
	sv.call("save")
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.65)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.size = get_viewport_rect().size
	dim.z_index = 50
	add_child(dim)
	var vs := get_viewport_rect().size
	var panel := Panel.new()
	panel.size = Vector2(vs.x * 0.84, 560)
	panel.position = Vector2(vs.x * 0.08, vs.y * 0.28)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.32, 0.05, 0.08)
	sb.border_color = Color(1, 0.8, 0.25)
	sb.set_border_width_all(6)
	sb.set_corner_radius_all(28)
	panel.add_theme_stylebox_override("panel", sb)
	dim.add_child(panel)
	var title := Label.new()
	title.text = "Golden Striker FREE!"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", load("res://art/royal/Cinzel-Bold.ttf"))
	title.add_theme_font_size_override("font_size", 50)
	title.add_theme_color_override("font_color", Color(1, 0.85, 0.3))
	title.size = Vector2(panel.size.x, 80)
	title.position.y = 30
	panel.add_child(title)
	var body := Label.new()
	body.text = "You played 20 matches!\nClaim the Golden Striker and play\n2 games FREE with it!"
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_theme_font_override("font", load("res://art/royal/Cinzel-Bold.ttf"))
	body.add_theme_font_size_override("font_size", 38)
	body.add_theme_color_override("font_color", Color.WHITE)
	body.size = Vector2(panel.size.x - 40, 220)
	body.position = Vector2(20, 130)
	panel.add_child(body)
	var claim := Button.new()
	claim.text = "CLAIM"
	claim.add_theme_font_override("font", load("res://art/royal/Cinzel-Bold.ttf"))
	claim.add_theme_font_size_override("font_size", 48)
	claim.size = Vector2(panel.size.x - 100, 110)
	claim.position = Vector2(50, 380)
	panel.add_child(claim)
	claim.pressed.connect(func() -> void:
		sv.set("striker_before_trial", String(sv.get("equipped_striker")))
		sv.set("equipped_striker", "golden")
		sv.set("golden_trial_left", 2)
		sv.call("save")
		dim.queue_free())

func _settings() -> void:
	emit_signal("settings_chosen")
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.size = get_viewport_rect().size
	add_child(dim)
	var panel := Panel.new()
	var vs := get_viewport_rect().size
	panel.size = Vector2(vs.x * 0.82, 520)
	panel.position = Vector2(vs.x * 0.09, vs.y * 0.3)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.32, 0.05, 0.08)
	sb.border_color = Color(1, 0.8, 0.25)
	sb.set_border_width_all(6)
	sb.set_corner_radius_all(28)
	panel.add_theme_stylebox_override("panel", sb)
	dim.add_child(panel)
	var title := Label.new()
	title.text = "Settings"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", load("res://art/royal/Cinzel-Bold.ttf"))
	title.add_theme_font_size_override("font_size", 54)
	title.add_theme_color_override("font_color", Color(1, 0.9, 0.4))
	title.size = Vector2(panel.size.x, 80)
	panel.add_child(title)
	var sv = get_node_or_null("/root/Save")
	var rows := [["Sound", "sound_on"], ["Vibration", "vibration_on"]]
	for i in range(rows.size()):
		var b := Button.new()
		var key: String = rows[i][1]
		var on := true
		if sv != null:
			on = bool(sv.get(key))
		b.text = rows[i][0] + ":  " + ("ON" if on else "OFF")
		b.add_theme_font_override("font", load("res://art/royal/Cinzel-Bold.ttf"))
		b.add_theme_font_size_override("font_size", 44)
		b.size = Vector2(panel.size.x - 80, 96)
		b.position = Vector2(40, 120 + i * 120)
		panel.add_child(b)
		b.pressed.connect(func() -> void:
			if sv != null:
				var now := not bool(sv.get(key))
				sv.set(key, now)
				if sv.has_method("save"):
					sv.call("save")
				if key == "sound_on":
					AudioServer.set_bus_mute(0, not now)
				b.text = rows[i][0] + ":  " + ("ON" if now else "OFF"))
	var close := Button.new()
	close.text = "Close"
	close.add_theme_font_override("font", load("res://art/royal/Cinzel-Bold.ttf"))
	close.add_theme_font_size_override("font_size", 44)
	close.size = Vector2(panel.size.x - 80, 96)
	close.position = Vector2(40, 380)
	panel.add_child(close)
	close.pressed.connect(dim.queue_free)

func refresh() -> void:
	if coins_label == null:
		return
	# Save autoload values when available; preview defaults otherwise.
	if Engine.has_singleton("Save") or get_node_or_null("/root/Save") != null:
		var sv = get_node_or_null("/root/Save")
		if sv != null:
			coins_label.text = _fmt(int(sv.get("coins")))
			gems_label.text = _fmt(int(sv.get("gems")))
			level_label.text = "LV %d" % int(sv.call("level"))

func _fmt(n: int) -> String:
	var s := str(n)
	var out := ""
	while s.length() > 3:
		out = "," + s.right(3) + out
		s = s.left(s.length() - 3)
	return s + out

func _process(delta: float) -> void:
	_t += delta
	for a in _anim:
		var node: TextureRect = a[0]
		var base: Vector2 = a[1]
		var kind: String = a[2]
		var ph: float = a[3]
		match kind:
			"bob":
				node.position.y = base.y + sin(_t * 2.0 + ph) * 4.0
			"glow":
				var k := 1.0 + sin(_t * 2.4 + ph) * 0.012
				if node.scale.x >= 0.99:
					node.scale = Vector2(k, k)
				node.modulate = Color(1, 1, 1).lerp(Color(1.12, 1.08, 0.95), 0.5 + 0.5 * sin(_t * 2.4 + ph))
			"shine", "pulse":
				var k2 := 1.0 + sin(_t * 3.0 + ph) * 0.02
				node.scale = Vector2(k2, k2)
				node.modulate = Color(1, 1, 1).lerp(Color(1.15, 1.1, 0.9), 0.5 + 0.5 * sin(_t * 3.0 + ph))

func _add_mode(i: int, rect: Rect2, sig: String) -> void:
	var b := TextureButton.new()
	b.texture_normal = load("res://art/shop_dec12/mode%d.png" % i)
	b.ignore_texture_size = true
	b.stretch_mode = TextureButton.STRETCH_SCALE
	b.position = Vector2(rect.position.x/DW*size.x, rect.position.y/DH*size.y)
	b.size = Vector2(rect.size.x/DW*size.x, rect.size.y/DH*size.y)
	b.pivot_offset = b.size*0.5
	add_child(b)
	b.pressed.connect(func() -> void: emit_signal(sig))
