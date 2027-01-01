class_name StageCarousel
extends Control

## Dec 16 stage cards (user supplied 6315-6324): his red/gold card
## frame (6315) + coin/ticket icons (6316) + 8 stage scenes
## (6317-6324) replace the old Dec 11 slide windows for BOTH the
## 2-player and 4-player flows. Swipe/arrows slide, a TAP on a card
## enters that stage at once (main checks the balance and starts
## matchmaking with the entry as the stake; equal-stake pairing
## means every player in the match paid the same entry).
##
## Amounts are exact (Stakes.stage_pot / stage_per_winner):
##   2P: entry each -> pot = 2x entry -> winner gets the whole pot.
##   4P: entry each -> pot = 4x entry -> each winning-pair player
##       gets half the pot (2x entry).
## Dec 17 (user screenshot 6431): the amounts looked pasted OVER
## the card and shifted while sliding — they were loose overlay
## labels rebuilt for the centre card only, and the press squash
## scaled scene+frame but not the labels. Now every card is one
## unit: scene, his frame, ribbon name, the three amount rows
## (icon inside the row plate, text in a fixed box beside it,
## font auto-fit once) and the ENTER plate are children of the
## card, laid out in card-local coordinates. Sliding, scaling
## and the press squash move the whole card together, so the
## rows can never drift off their plates. Side cards carry their
## own amounts too, dimmed, like real cards in a row.
## The centre-card glow hugs the card (inset rect, small shadow):
## the old 44-58px halo bled a big yellow box across the screen
## and over the name popup (6431). Popups themselves now sit at
## z 100 (UiKit.popup_window), above every card/arrow/button here.
## Freeze-safe: only centre +/-1 scene textures are held (lazy,
## CACHE_MODE_IGNORE), frame/icons are small and shared.
signal stage_chosen(stage_id, entry_fee, reward, players)
signal closed

# [id, name, entry] — entry ladder kept exact from the old cards.
const STAGES := [
	["negombo", "Negombo Beach", 500],
	["kandy", "Kandy Royal", 1000],
	["galle", "Galle Fort", 2500],
	["colombo", "Colombo Arena", 5000],
	["sigiriya", "Sigiriya Rock", 10000],
	["ella", "Ella Hills", 25000],
	["tokyo", "Tokyo Neon", 50000],
	["tajmahal", "Taj Mahal", 80000],
]
const ART := "res://art/stages_dec16/"
# Frame geometry (his 560x840 frame.png, measured): scene window
# x .125-.875 y .077-.446, ribbon centre y .468, amount rows
# x .125-.875 centres y .573/.669/.762, gold plate x .196-.804
# centre y .863. All card content is placed from these fractions.
const ROW_Y := [0.573, 0.669, 0.762]

var mode_name := "Carrom"
var pieces := 9
var players := 2 # 2 or 4 — set by Main before add_child
# Dec 21 (user): Freestyle entry is a horizontal scroll of cards
# alternating 2P low, 4P low, 2P higher, 4P higher... repeating
# up the existing stake tiers. Each card carries its own player
# count; other modes keep the stage list + fixed players.
var freestyle := false
var _data: Array = [] # [id, name, entry, players, scene_id]
var index := 0
var _cards: Array = [] # outer Control per card (position/scale)
var _inners: Array = [] # inner Control per card (press squash)
var _scenes: Array = []
var _name_labels: Array = []
var _row_labels: Array = [] # per card: [entry, pot, winner] Labels
var _row_icons: Array = [] # per card: [ticket, coins, coins]
var _plate_labels: Array = []
var _dots: Label
var _balance: Label
var _card_buttons: Array = []
var _press_pos := Vector2.ZERO
var _frame_tex: Texture2D
var _coin_tex: Texture2D
var _ticket_tex: Texture2D
var _font: Font
var _card_glow: PolishFx.GlowLayer
var _card_sparkles: PolishFx.SparkleLayer
var _slide_tweens: Array = []
var _last_choose_msec := -10000

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_STOP
	RoyalUi.page_bg(self)
	RoyalUi.title(self, "FREESTYLE" if freestyle else "STAGES", 30, 46)
	# Breathing gold glow behind the centre card + twinkles over
	# its scene window (capped, code-drawn; rects follow the
	# centre card in _layout, inset so the halo hugs the card).
	_card_glow = PolishFx.glow(self, Rect2(), PolishFx.GOLD)
	_card_glow.z_index = 6
	_card_sparkles = PolishFx.sparkles(self, Rect2(), PolishFx.GOLD, 10, 31)
	_card_sparkles.z_index = 15
	_frame_tex = load(ART + "frame.png")
	_coin_tex = load(ART + "coins.png")
	_ticket_tex = load(ART + "ticket.png")
	_font = load("res://art/royal/Cinzel-Bold.ttf")
	if freestyle:
		for st in STAGES:
			for pl in [2, 4]:
				_data.append(["freestyle_%dp_%d" % [pl, int(st[2])],
					"Freestyle %d Players" % pl, int(st[2]), pl, String(st[0])])
	else:
		for st in STAGES:
			_data.append([st[0], st[1], int(st[2]), players, String(st[0])])
	for i in range(_data.size()):
		_build_card(i)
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
	RoyalUi.back_button(self, func() -> void: emit_signal("closed"))
	_balance = Label.new()
	_balance.z_index = 20 # above the centre-card glow halo
	_balance.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_balance.add_theme_font_override("font", _font)
	_balance.add_theme_color_override("font_color", Color(1, 0.9, 0.45))
	_balance.add_theme_color_override("font_outline_color", Color(0.2, 0.08, 0.02))
	_balance.add_theme_constant_override("outline_size", 8)
	add_child(_balance)
	_dots = Label.new()
	_dots.z_index = 20 # above the centre-card glow halo
	_dots.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dots.add_theme_font_size_override("font_size", 34)
	_dots.add_theme_color_override("font_color", Color(1, 0.85, 0.4))
	add_child(_dots)
	_layout(false)
	RoyalUi.animate_in(self, 0.08)

## One card = one unit. Everything the player reads on the card
## is a child of its inner Control, so slide/scale/squash can
## never separate the amounts from their row plates (6431).
func _build_card(i: int) -> void:
	var card := Control.new()
	card.name = "StageCardUnit%d" % i
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(card)
	_cards.append(card)
	var inner := Control.new()
	inner.name = "Inner"
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(inner)
	_inners.append(inner)
	var scene := TextureRect.new()
	scene.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	scene.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	scene.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scene.clip_contents = true
	inner.add_child(scene)
	_scenes.append(scene)
	var frame := TextureRect.new()
	frame.texture = _frame_tex
	frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	frame.stretch_mode = TextureRect.STRETCH_SCALE
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_child(frame)
	var st = _data[i]
	var entry := int(st[2])
	var card_players := int(st[3])
	var pot := Stakes.stage_pot(entry, card_players)
	var per_winner := Stakes.stage_per_winner(entry, card_players)
	_name_labels.append(_card_label(inner, String(st[1]).to_upper(),
		Color(1, 0.95, 0.8), 8))
	var icons: Array = []
	for tex in [_ticket_tex, _coin_tex, _coin_tex]:
		var t := TextureRect.new()
		t.texture = tex
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.add_child(t)
		icons.append(t)
	_row_icons.append(icons)
	var win_text := "WINNER GETS  ◉ " + fmt(per_winner) if card_players == 2 \
		else "EACH WINNER  ◉ " + fmt(per_winner)
	_row_labels.append([
		_card_label(inner, "ENTRY  ◉ " + fmt(entry), Color.WHITE, 6),
		_card_label(inner, "TOTAL POT  ◉ " + fmt(pot), Color(1, 0.9, 0.4), 6),
		_card_label(inner, win_text, Color(0.65, 1, 0.7), 6),
	])
	_plate_labels.append(_card_label(inner, "", Color(0.30, 0.15, 0.0), 0))
	# Tap target rides the card unit (scaled with it), above the
	# visuals but below arrows/popups. Whole card incl. the
	# ENTER plate is the button.
	var btn := Button.new()
	btn.name = "StageCard%d" % i
	btn.flat = true
	btn.focus_mode = Control.FOCUS_NONE
	btn.modulate = Color(1, 1, 1, 0)
	var card_i := i
	btn.button_down.connect(func() -> void:
		_press_pos = get_global_mouse_position()
		_card_press(card_i, 0.98))
	btn.button_up.connect(func() -> void:
		_card_press(card_i, 1.0)
		_on_card_released(card_i))
	card.add_child(btn)
	_card_buttons.append(btn)

func _card_label(parent: Control, text: String, col: Color,
		outline: int) -> Label:
	var l := Label.new()
	l.text = text
	l.set_meta("overlay", true) # dec16 verify finds the plate text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", _font)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	l.add_theme_color_override("font_outline_color", Color(0.2, 0.08, 0.02))
	l.add_theme_constant_override("outline_size", outline)
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 1)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

## Centre/side card squashes smoothly under the finger — the
## WHOLE card (scene, frame, amounts, plate) together, since
## they all live in the inner Control — and springs back.
func _card_press(i: int, depth: float) -> void:
	var inner: Control = _inners[i]
	inner.pivot_offset = inner.size * 0.5
	var tw := inner.create_tween()
	tw.tween_property(inner, "scale", Vector2(depth, depth), 0.09) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _on_arrow(side: int) -> void:
	var before := index
	index = clampi(index + side, 0, _data.size() - 1)
	if index != before:
		_slide_sound()
	_layout(true)

func _slide_sound() -> void:
	var sfx := get_node_or_null("/root/Sfx")
	if sfx != null and sfx.has_method("ui_slide"):
		sfx.ui_slide()

## Tap (not swipe) enters THAT stage at once; swipe only slides.
## A tap may drift up to the swipe threshold and still count —
## the old 30px dead zone swallowed ENTER taps (6431).
func _on_card_released(card_i: int) -> void:
	var dx := get_global_mouse_position().x - _press_pos.x
	if dx < -60.0 and index < _data.size() - 1:
		index += 1
		_slide_sound()
		_layout(true)
		return
	if dx > 60.0 and index > 0:
		index -= 1
		_slide_sound()
		_layout(true)
		return
	if absf(dx) <= 60.0:
		index = card_i
		_layout(true)
		_choose(card_i)

func _choose(i: int) -> void:
	# One ENTER tap = one entry attempt. A fast double-tap must
	# not queue two matchmaking starts / two name sheets; after
	# the debounce a fresh tap works again (name cancelled,
	# not-enough-coins closed, ...).
	var now := Time.get_ticks_msec()
	if now - _last_choose_msec < 700:
		return
	_last_choose_msec = now
	var st = _data[i]
	emit_signal("stage_chosen", st[0], st[2],
		Stakes.stage_per_winner(int(st[2]), int(st[3])), int(st[3]))

var _arrow_accum := 0.0

func _process(delta: float) -> void:
	# Dec 18 graphics quality: arrow pulse at ~30 fps (was every
	# frame looping all children); phase from the wall clock, so
	# the pulse itself is unchanged.
	_arrow_accum += delta
	if _arrow_accum < QualityManager.anim_step():
		return
	_arrow_accum = 0.0
	var t := Time.get_ticks_msec() / 1000.0
	for c in get_children():
		if c.has_meta("arrow"):
			var side: int = c.get_meta("arrow")
			c.modulate.a = 0.35 if (side < 0 and index == 0) or (side > 0 and index == _data.size() - 1) else 0.75 + 0.25 * sin(t * 3.0)

static func fmt(n: int) -> String:
	var s := str(n)
	var out := ""
	while s.length() > 3:
		out = "," + s.right(3) + out
		s = s.left(s.length() - 3)
	return s + out

## Largest font <= fs_max whose text fits box_w, so a row's
## amount is sized once for its plate and never reflows.
func _fit_font(text: String, fs_max: int, box_w: float) -> int:
	var fs := fs_max
	while fs > 12 and _font.get_string_size(text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > box_w:
		fs -= 1
	return fs

## Lay one card's contents out in card-local coordinates from
## the frame fractions. Identical for every card; the outer
## Control's scale makes side cards smaller without touching
## a single label.
func _layout_card_contents(i: int, cw: float, ch: float) -> void:
	var u := cw / 560.0 # text scale from the card, never fixed px
	var inner: Control = _inners[i]
	inner.size = Vector2(cw, ch)
	inner.pivot_offset = Vector2(cw, ch) * 0.5
	var scene: TextureRect = _scenes[i]
	scene.position = Vector2(cw * 0.125, ch * 0.077)
	scene.size = Vector2(cw * 0.75, ch * 0.369)
	var frame: TextureRect = inner.get_child(1)
	frame.position = Vector2.ZERO
	frame.size = Vector2(cw, ch)
	# Ribbon: stage name, centred on the ribbon.
	var name_l: Label = _name_labels[i]
	name_l.position = Vector2(cw * 0.18, ch * 0.468 - 32 * u)
	name_l.size = Vector2(cw * 0.64, 64 * u)
	name_l.add_theme_font_size_override("font_size",
		_fit_font(name_l.text, int(40 * u), cw * 0.62))
	# Amount rows: icon INSIDE the row plate at its left, text
	# in the fixed box beside it — same box on all three rows,
	# so ENTRY / TOTAL POT / WINNER GETS line up as one column.
	for r in range(3):
		var cy: float = ch * float(ROW_Y[r])
		var icon: TextureRect = _row_icons[i][r]
		var iw := cw * 0.095
		icon.size = Vector2(iw, iw * 0.85)
		icon.position = Vector2(cw * 0.215, cy) - icon.size * 0.5
		var l: Label = _row_labels[i][r]
		l.position = Vector2(cw * 0.27, cy - 30 * u)
		l.size = Vector2(cw * 0.57, 60 * u)
		l.add_theme_font_size_override("font_size",
			_fit_font(l.text, int(34 * u), cw * 0.55))
	# Gold plate: mode + ENTER (or the honest block), text
	# centred inside the plate's own bounds.
	var entry := int(_data[i][2])
	var enough := Stakes.stage_can_enter(entry, Save.coins)
	var plate: Label = _plate_labels[i]
	plate.text = ("%d PLAYERS • ENTER" % int(_data[i][3])) if enough \
		else "NOT ENOUGH COINS"
	plate.add_theme_color_override("font_color",
		Color(0.30, 0.15, 0.0) if enough else Color(0.55, 0.05, 0.0))
	plate.position = Vector2(cw * 0.22, ch * 0.863 - 28 * u)
	plate.size = Vector2(cw * 0.56, 56 * u)
	plate.add_theme_font_size_override("font_size",
		_fit_font(plate.text, int(27 * u), cw * 0.54))
	var btn: Button = _card_buttons[i]
	btn.position = Vector2.ZERO
	btn.size = Vector2(cw, ch)

func _layout(animate: bool) -> void:
	var s := get_viewport_rect().size
	if s.x <= 0.0:
		s = Vector2(720, 1640)
	# Card fits width AND height at any phone size (frame is 2:3).
	var cw := minf(s.x * 0.80, s.y * 0.74 / 1.5)
	var ch := cw * 1.5
	# Dec 16 (user): the stage card sits in the exact CENTRE of
	# the screen (was 52% down, leaving a big empty bottom).
	var cy := s.y * 0.5
	for tw in _slide_tweens:
		if is_instance_valid(tw):
			tw.kill()
	_slide_tweens.clear()
	for i in range(_data.size()):
		var off := i - index
		var k := 1.0 if off == 0 else 0.82
		var centre := Vector2(s.x * 0.5 + off * s.x * 0.74, cy)
		var card: Control = _cards[i]
		card.size = Vector2(cw, ch)
		card.pivot_offset = Vector2(cw, ch) * 0.5
		_layout_card_contents(i, cw, ch)
		# Visible through the slide (off +/-2 is entering/leaving
		# at the edge); settled layout keeps centre +/-1 only.
		card.visible = abs(off) <= (2 if animate else 1)
		card.z_index = 10 - abs(off)
		var target_pos := centre - Vector2(cw, ch) * 0.5
		var target_mod := Color.WHITE if off == 0 else Color(0.55, 0.55, 0.6)
		if animate and card.visible:
			var tw := card.create_tween().set_parallel(true)
			tw.tween_property(card, "position", target_pos, 0.28) \
				.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			tw.tween_property(card, "scale", Vector2(k, k), 0.28) \
				.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			tw.tween_property(card, "modulate", target_mod, 0.28)
			_slide_tweens.append(tw)
		else:
			card.position = target_pos
			card.scale = Vector2(k, k)
			card.modulate = target_mod
		var scene: TextureRect = _scenes[i]
		if abs(off) <= 1:
			if scene.texture == null:
				# Dec 22: REUSE, not IGNORE — IGNORE re-decoded
				# the card art on every slide back; the resource
				# cache is weak, so far cards still free when
				# their texture is nulled below.
				scene.texture = ResourceLoader.load(
					ART + String(_data[i][4]) + ".jpg", "",
					ResourceLoader.CACHE_MODE_REUSE)
		elif scene.texture != null and not animate:
			scene.texture = null
	if animate:
		# Settle: hide the far cards and free their scenes once
		# the slide lands (freeze-safe centre +/-1 textures).
		var settle := create_tween()
		settle.tween_interval(0.30)
		settle.tween_callback(func() -> void:
			for i in range(_data.size()):
				if abs(i - index) > 1:
					_cards[i].visible = false
					_scenes[i].texture = null)
		_slide_tweens.append(settle)
	# Glow + sparkles track the centre card. The glow rect is
	# INSET inside the card so its soft shadow only peeks a few
	# px past the frame — no yellow box bleeding across the
	# screen or over a popup (6431).
	if _card_glow != null:
		var inset := cw * 0.035
		_card_glow.set_rect(Rect2(s.x * 0.5 - cw * 0.5 + inset,
			cy - ch * 0.5 + inset, cw - inset * 2.0, ch - inset * 2.0))
	if _card_sparkles != null:
		_card_sparkles.set_rect(Rect2(
			s.x * 0.5 - cw * 0.375, cy - ch * 0.5 + ch * 0.077,
			cw * 0.75, ch * 0.369))
	var u := cw / 560.0
	var top := cy - ch * 0.5
	_balance.text = "◉ " + fmt(Save.coins)
	_balance.add_theme_font_size_override("font_size", int(34 * u))
	_balance.position = Vector2(0, top - 58 * u)
	_balance.size = Vector2(s.x, 48 * u)
	_dots.text = ""
	for i in range(_data.size()):
		_dots.text += "●" if i == index else "○"
	for c in get_children():
		if c.has_meta("arrow"):
			var side: int = c.get_meta("arrow")
			c.size = Vector2(90, 120)
			c.position = Vector2(2 if side < 0 else s.x - 92, cy - 60)
			c.z_index = 40
	_dots.position = Vector2(0, cy + ch * 0.5 + 26)
	_dots.size = Vector2(s.x, 50)
