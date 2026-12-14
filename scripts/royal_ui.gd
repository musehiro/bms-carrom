class_name RoyalUi
extends RefCounted

## Dec 14 night: shared royal page kit — Cinzel everywhere, the
## user's own back button on every page, burgundy + gold cards in
## the approved Dec 14 render style. Separate elements only: no
## highlight boxes or shadows behind buttons, text styled into the
## buttons (gold Cinzel on deep red), everything centred.

const FONT := preload("res://art/royal/Cinzel-Bold.ttf")
const BACK_TEX := preload("res://art/royal/back_btn.png")
const FRAME_TEX := preload("res://art/royal/profile_frame.png")
const BG_TEX := preload("res://art/royal/gameplay_bg.jpg")

const GOLD := Color(0.92, 0.76, 0.38)
const GOLD_LIGHT := Color(1.0, 0.90, 0.58)
const CREAM := Color(0.98, 0.94, 0.86)
const CARD_BG := Color(0.23, 0.05, 0.09, 0.96)
const CARD_BG2 := Color(0.30, 0.07, 0.11, 0.96)
const DEEP_RED := Color(0.42, 0.06, 0.10)
const GREEN := Color(0.10, 0.45, 0.18)

static func page_bg(parent: Control) -> TextureRect:
	var bg := TextureRect.new()
	bg.texture = BG_TEX
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(bg)
	return bg

## The user's back button, identical on every page (top-left).
static func back_button(parent: Control, cb: Callable) -> TextureButton:
	var b := TextureButton.new()
	b.texture_normal = BACK_TEX
	b.ignore_texture_size = true
	b.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	b.position = Vector2(14, 14)
	b.size = Vector2(92, 92)
	b.focus_mode = Control.FOCUS_NONE
	b.z_index = 60
	b.pressed.connect(cb)
	parent.add_child(b)
	return b

## Centred royal title with a gold rule under it.
static func title(parent: Control, text: String, y: float = 34.0, fs: int = 52,
		right_reserve: float = 110.0) -> Label:
	var w := parent.get_viewport_rect().size.x
	var l := label(text, fs, GOLD_LIGHT)
	l.position = Vector2(110, y)
	l.size = Vector2(w - 110 - right_reserve, 72)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(l)
	var rule := ColorRect.new()
	rule.color = Color(GOLD, 0.75)
	rule.position = Vector2(110 + (w - 110 - right_reserve) * 0.5 - 130, y + 76)
	rule.size = Vector2(260, 3)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(rule)
	return l

static func label(text: String, fs: int, col: Color = CREAM) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", FONT)
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0.12, 0.02, 0.03, 0.9))
	l.add_theme_constant_override("outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

static func card_style(bg: Color = CARD_BG, radius: int = 26, border_w: int = 3) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = GOLD
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 14
	sb.content_margin_bottom = 14
	return sb

static func card(parent: Control, rect: Rect2, bg: Color = CARD_BG) -> Panel:
	var p := Panel.new()
	p.add_theme_stylebox_override("panel", card_style(bg))
	p.position = rect.position
	p.size = rect.size
	parent.add_child(p)
	return p

## Gold-on-deep-red royal button, text styled in (never plain white).
static func button(text: String, fs: int = 30, bg: Color = DEEP_RED) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", FONT)
	b.add_theme_font_size_override("font_size", fs)
	b.add_theme_color_override("font_color", GOLD_LIGHT)
	b.add_theme_color_override("font_hover_color", GOLD_LIGHT)
	b.add_theme_color_override("font_pressed_color", GOLD_LIGHT)
	b.add_theme_color_override("font_outline_color", Color(0.12, 0.02, 0.03, 0.9))
	b.add_theme_constant_override("outline_size", 5)
	var sb := card_style(bg, 22, 3)
	var sbp := card_style(bg.lightened(0.18), 22, 3)
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb)
	b.add_theme_stylebox_override("pressed", sbp)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return b

## Coin balance pill (top-right), animated coin.
static func coin_pill(parent: Control) -> Label:
	var w := parent.get_viewport_rect().size.x
	var p := Panel.new()
	p.add_theme_stylebox_override("panel", card_style(Color(0.16, 0.03, 0.06, 0.95), 30, 3))
	p.position = Vector2(w - 252, 26)
	p.size = Vector2(238, 64)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(p)
	var coin := TextureRect.new()
	coin.texture = load("res://art/balance_coin.png")
	coin.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	coin.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	coin.position = Vector2(w - 240, 34)
	coin.size = Vector2(48, 48)
	coin.pivot_offset = Vector2(24, 24)
	coin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(coin)
	var tw := parent.create_tween().bind_node(coin).set_loops()
	tw.tween_property(coin, "scale:x", 0.15, 0.55).set_trans(Tween.TRANS_SINE)
	tw.tween_property(coin, "scale:x", 1.0, 0.55).set_trans(Tween.TRANS_SINE)
	tw.tween_interval(1.6)
	var l := label("", 32, GOLD_LIGHT)
	l.position = Vector2(w - 186, 38)
	l.size = Vector2(168, 44)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(l)
	return l

static func fmt(n: int) -> String:
	if n >= 1000000:
		var v := float(n) / 1000000.0
		return (str(int(v)) if v == int(v) else str(snappedf(v, 0.1))) + "M"
	if n >= 1000:
		var v := float(n) / 1000.0
		return (str(int(v)) if v == int(v) else str(snappedf(v, 0.1))) + "k"
	return str(n)

static func fmt_full(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.right(3) + out
		s = s.left(s.length() - 3)
	return ("-" if n < 0 else "") + s + out

## Profile photo inside the user's gold frame (used everywhere a
## profile photo shows). Initial letter sits in the frame centre.
static func framed_avatar(parent: Control, rect: Rect2, initial: String, fs: int = 40) -> Control:
	var holder := Control.new()
	holder.position = rect.position
	holder.size = rect.size
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(holder)
	var disc := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.35, 0.06, 0.10)
	sb.set_corner_radius_all(int(rect.size.x * 0.5))
	disc.add_theme_stylebox_override("panel", sb)
	disc.position = rect.size * 0.14
	disc.size = rect.size * 0.72
	holder.add_child(disc)
	var l := label(initial, fs, GOLD_LIGHT)
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	holder.add_child(l)
	var frame := TextureRect.new()
	frame.texture = FRAME_TEX
	frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	frame.stretch_mode = TextureRect.STRETCH_SCALE
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(frame)
	return holder
