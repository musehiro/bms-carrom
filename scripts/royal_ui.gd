class_name RoyalUi
extends RefCounted

## Dec 15 v124: shared royal page kit built from the user's OWN
## supplied separate elements (Dec 14) — palace background, ornate
## gold card frame, tall ornate panel, red title banner, red banner
## button and gold price button. No plain code-drawn cards/buttons
## where he supplied an element. Cinzel everywhere, his back button
## identical on every page, text styled into the buttons.

const FONT := preload("res://art/royal/Cinzel-Bold.ttf")
const BACK_TEX := preload("res://art/royal/back_btn.png")
const FRAME_TEX := preload("res://art/royal/profile_frame.png")
const BG_TEX := preload("res://art/royal/gameplay_bg.jpg")
const PALACE_TEX := preload("res://art/royal/palace_bg.jpg")
const CARD_FRAME_TEX := preload("res://art/royal/card_frame.png")
const PANEL_TALL_TEX := preload("res://art/royal/panel_tall.png")
const PRICE_GOLD_TEX := preload("res://art/royal/price_gold.png")
const TITLE_RED_TEX := preload("res://art/royal/title_red.png")
const BANNER_RED_TEX := preload("res://art/royal/banner_red.png")

const GOLD := Color(0.92, 0.76, 0.38)
const GOLD_LIGHT := Color(1.0, 0.90, 0.58)
const CREAM := Color(0.98, 0.94, 0.86)
const CARD_BG := Color(0.23, 0.05, 0.09, 0.96)
const CARD_BG2 := Color(0.30, 0.07, 0.11, 0.96)
const DEEP_RED := Color(0.42, 0.06, 0.10)
const GREEN := Color(0.10, 0.45, 0.18)
const DARK_TEXT := Color(0.28, 0.12, 0.02)

## Palace background (his design background) with a soft dark-red
## veil so the ornate panel and cards stand out, palace columns
## still visible at the sides like his page designs.
static func page_bg(parent: Control) -> TextureRect:
	var bg := TextureRect.new()
	bg.texture = PALACE_TEX
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(bg)
	var veil := ColorRect.new()
	veil.color = Color(0.14, 0.01, 0.03, 0.42)
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(veil)
	return bg

## The big ornate gold panel from his design, behind a page's
## content (equipment grid etc.).
static func ornate_panel(parent: Control, rect: Rect2) -> TextureRect:
	var p := TextureRect.new()
	p.texture = PANEL_TALL_TEX
	p.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	p.stretch_mode = TextureRect.STRETCH_SCALE
	p.position = rect.position
	p.size = rect.size
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(p)
	return p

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

## Title inside his red ornate title banner (like STRIKERS / BOARDS
## in his designs), centred in the free area between the back
## button and whatever sits on the right.
static func title(parent: Control, text: String, y: float = 34.0, fs: int = 52,
		right_reserve: float = 110.0) -> Label:
	var w := parent.get_viewport_rect().size.x
	var avail_x := 110.0
	var avail_w := w - 110.0 - right_reserve
	var banner_w := minf(avail_w, maxf(300.0, float(text.length()) * float(fs) * 0.72 + 130.0))
	var banner_h := 96.0
	var banner := TextureRect.new()
	banner.texture = TITLE_RED_TEX
	banner.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	banner.stretch_mode = TextureRect.STRETCH_SCALE
	banner.position = Vector2(avail_x + (avail_w - banner_w) * 0.5, y - 18.0)
	banner.size = Vector2(banner_w, banner_h)
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(banner)
	var l := label(text, fs, GOLD_LIGHT)
	l.position = Vector2(avail_x, y - 18.0)
	l.size = Vector2(avail_w, banner_h)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	parent.add_child(l)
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

## Nine-patch style from one of his element images.
static func tex_style(tex: Texture2D, margin_x: float, margin_y: float,
		content: float = 20.0) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = tex
	# Full-stretch his element (nine-slice collapsed the centre
	# on small buttons in Godot 4.3 — verified by screenshot).
	sb.texture_margin_left = 0.0
	sb.texture_margin_right = 0.0
	sb.texture_margin_top = 0.0
	sb.texture_margin_bottom = 0.0
	sb.content_margin_left = content
	sb.content_margin_right = content
	sb.content_margin_top = content * 0.5
	sb.content_margin_bottom = content * 0.5
	return sb

## Card/button style: his ornate elements, never a plain box.
## GREEN (selected tab / buy / free) = his gold price button,
## DEEP_RED = his red banner button, card colours = his ornate
## gold card frame. Any other colour (stat-bar track, coin pill)
## stays a simple flat style.
static func card_style(bg: Color = CARD_BG, radius: int = 26, border_w: int = 3) -> StyleBox:
	if bg == GREEN:
		return tex_style(PRICE_GOLD_TEX, 150.0, 90.0, 22.0)
	if bg == DEEP_RED:
		return tex_style(BANNER_RED_TEX, 150.0, 90.0, 22.0)
	if bg == CARD_BG or bg == CARD_BG2:
		return tex_style(CARD_FRAME_TEX, 110.0, 110.0, 30.0)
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
	# Tall rect = his tall ornate panel; otherwise his card frame.
	if rect.size.y > rect.size.x * 1.25:
		p.add_theme_stylebox_override("panel", tex_style(PANEL_TALL_TEX, 80.0, 90.0, 30.0))
	else:
		p.add_theme_stylebox_override("panel", card_style(bg))
	p.position = rect.position
	p.size = rect.size
	parent.add_child(p)
	return p

## His button elements with the text styled in: gold price button
## (dark text) for buy/free/selected, red banner button (gold
## text) otherwise. Never plain white overlay text.
static func button(text: String, fs: int = 30, bg: Color = DEEP_RED) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", FONT)
	b.add_theme_font_size_override("font_size", fs)
	var gold_btn := bg == GREEN
	var fg := DARK_TEXT if gold_btn else GOLD_LIGHT
	b.add_theme_color_override("font_color", fg)
	b.add_theme_color_override("font_hover_color", fg)
	b.add_theme_color_override("font_pressed_color", fg)
	b.add_theme_color_override("font_disabled_color", fg)
	if not gold_btn:
		b.add_theme_color_override("font_outline_color", Color(0.12, 0.02, 0.03, 0.9))
		b.add_theme_constant_override("outline_size", 5)
	var sb := card_style(bg, 22, 3)
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb)
	b.add_theme_stylebox_override("pressed", sb)
	b.add_theme_stylebox_override("disabled", sb)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return b

## Coin balance pill (top-right) on his red banner element,
## animated coin.
static func coin_pill(parent: Control) -> Label:
	var w := parent.get_viewport_rect().size.x
	var p := Panel.new()
	p.add_theme_stylebox_override("panel", tex_style(BANNER_RED_TEX, 150.0, 90.0, 16.0))
	p.position = Vector2(w - 252, 22)
	p.size = Vector2(238, 72)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(p)
	var coin := TextureRect.new()
	coin.texture = load("res://art/shop_mine/coins_small.png")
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
	l.position = Vector2(w - 186, 36)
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
