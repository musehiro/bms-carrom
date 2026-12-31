class_name RoyalUi
extends RefCounted

## Dec 15 v124: shared royal page kit built from the user's OWN
## supplied separate elements (Dec 14) — palace background, ornate
## gold card frame, tall ornate panel, red title banner, red banner
## button and gold price button. No plain code-drawn cards/buttons
## where he supplied an element. Cinzel everywhere, his back button
## identical on every page, text styled into the buttons.

const FONT := preload("res://art/royal/Cinzel-Bold.ttf")
## Dec 17 page/button lag (user evening: pages freeze, buttons
## answer late): Cinzel has NO glyph for the symbols the UI
## uses everywhere (◉ coin on nearly every price label, ●○
## dots, ▶◀ arrows, ★ ✓ ✕ ◆). Every such label therefore
## fell through to the OS system-font fallback at shaping
## time — measured 483 ms for 40 coin labels on desktop,
## vs 5.5 ms with this bundled subset attached (4.6 KB,
## DejaVu Sans Bold symbols only, license beside it). It is
## attached to the shared Cinzel resource once, so every
## load()/preload() of Cinzel (theme custom_font included)
## shapes symbols from the bundle, never the OS.
const SYMBOL_FONT := preload("res://art/royal/SymbolFallback.ttf")
static var _symbol_fallback_attached := false

static func ensure_symbol_fallback() -> void:
	if _symbol_fallback_attached:
		return
	_symbol_fallback_attached = true
	var ff := FONT as FontFile
	if ff != null and not ff.fallbacks.has(SYMBOL_FONT):
		var fbs: Array[Font] = []
		fbs.assign(ff.fallbacks)
		fbs.append(SYMBOL_FONT)
		ff.fallbacks = fbs
const BACK_TEX := preload("res://art/royal/back_btn.png")
const FRAME_TEX := preload("res://art/royal/profile_frame.png")
const BG_TEX := preload("res://art/royal/gameplay_bg.jpg")
const PALACE_TEX := preload("res://art/royal/palace_bg.jpg")
const CARD_FRAME_TEX := preload("res://art/royal/card_frame.png")
const PANEL_TALL_TEX := preload("res://art/royal/panel_tall.png")
const PRICE_GOLD_TEX := preload("res://art/royal/price_gold.png")
# Dec 17 fix5: emerald twin of his gold price button (same ornate
# shape/gold trim/diamonds, deep-green plate) for the USING state.
const PRICE_GREEN_TEX := preload("res://art/royal/price_green.png")
const TITLE_RED_TEX := preload("res://art/royal/title_red.png")
const BANNER_RED_TEX := preload("res://art/royal/banner_red.png")

## Dec 15 v126 (user, three times): EVERY page's top content sits
## a little BELOW the phone status bar (time/signal area) — never
## pulled up into it, nothing cut at the top. All shared top
## elements (back button, title banner, coin pill) add SAFE_TOP.
const SAFE_TOP := 46.0

## Dec 17 UI manager: live safe top for a page — the designed
## 46 floor, or the real device inset (notch/status bar) when
## that is taller, in canvas units. Shared top elements use
## this; older pages adding the SAFE_TOP const keep the floor.
static func safe_top(parent: Control = null) -> float:
	return UiManager.safe_top(parent)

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
	bg.texture_filter = UiManager.HUD_FILTER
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
## Dec 17 UI manager: NinePatch frame — gold corners/crest keep
## their shape at any phone height, only the burgundy centre
## stretches (full-stretch squashed the crest on short phones
## and stretched it on tall ones). Patch margins = the frame's
## border in source px (sides ~36, crest ~56, foot ~50).
static func ornate_panel(parent: Control, rect: Rect2) -> NinePatchRect:
	var p := UiManager.nine_patch_frame(parent, PANEL_TALL_TEX,
		rect, 36.0, 50.0)
	p.patch_margin_top = 56
	p.patch_margin_bottom = 50
	return p

## The user's back button, identical on every page (top-left).
static func back_button(parent: Control, cb: Callable) -> TextureButton:
	var b := TextureButton.new()
	b.name = "BackButton" # Sfx global hook plays the back sound for it
	b.texture_normal = BACK_TEX
	b.texture_filter = UiManager.HUD_FILTER
	b.ignore_texture_size = true
	b.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	b.position = Vector2(14, 14 + safe_top(parent))
	b.size = Vector2(92, 92)
	b.focus_mode = Control.FOCUS_NONE
	b.z_index = 60
	b.pressed.connect(cb)
	b.button_down.connect(func() -> void:
		b.pivot_offset = b.size * 0.5
		b.create_tween().tween_property(b, "scale", Vector2(0.92, 0.92), 0.08))
	b.button_up.connect(func() -> void:
		b.create_tween().tween_property(b, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT))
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
	banner.texture_filter = UiManager.HUD_FILTER
	banner.position = Vector2(avail_x + (avail_w - banner_w) * 0.5, y - 18.0 + safe_top(parent))
	banner.size = Vector2(banner_w, banner_h)
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(banner)
	var l := label(text, fs, GOLD_LIGHT)
	l.position = Vector2(avail_x, y - 18.0 + safe_top(parent))
	l.size = Vector2(avail_w, banner_h)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	parent.add_child(l)
	return l

static func label(text: String, fs: int, col: Color = CREAM) -> Label:
	ensure_symbol_fallback()
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", FONT)
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0.12, 0.02, 0.03, 0.9))
	l.add_theme_constant_override("outline_size", clampi(fs / 7, 3, 7))
	# 3D royal depth (user Dec 15 16:25): dark drop shadow under
	# the Cinzel letters on every label, not flat text.
	l.add_theme_color_override("font_shadow_color", Color(0.05, 0.01, 0.02, 0.8))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 3)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

## Style from one of his element images. Default full-stretch:
## nine-slice collapsed the centre on small buttons in Godot 4.3
## (verified by screenshot Dec 15) because the destination is
## smaller than the corner margins. Pass nine_patch=true only
## for destinations UiManager.nine_patch_fits() approves (big
## frames/panels), where corners must not distort.
static func tex_style(tex: Texture2D, margin_x: float, margin_y: float,
		content: float = 20.0, nine_patch: bool = false) -> StyleBoxTexture:
	if nine_patch:
		return UiManager.nine_patch_style(tex, margin_x, margin_y,
			content)
	var sb := StyleBoxTexture.new()
	sb.texture = tex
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
	# Dec 16 polish: soft drop shadow (flat cards only; his texture
	# elements carry their own depth and StyleBoxTexture has no
	# shadow in 4.3).
	sb.shadow_color = Color(0, 0, 0, 0.4)
	sb.shadow_size = 7
	sb.shadow_offset = Vector2(0, 4)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 14
	sb.content_margin_bottom = 14
	return sb

## Dec 17 fix5 (user): the USING button is his ornate price
## button in emerald + gold trim — same shape/quality as the gold
## USE button, never a plain flat green rectangle.
static func using_style() -> StyleBoxTexture:
	return tex_style(PRICE_GREEN_TEX, 150.0, 90.0, 22.0)

static func card(parent: Control, rect: Rect2, bg: Color = CARD_BG) -> Panel:
	var p := Panel.new()
	# Tall rect = his tall ornate panel; otherwise his card frame.
	# Dec 17 UI manager: nine-patch when the rect is big enough
	# for the corners (frame never distorts); small cards keep
	# the eye-approved full-stretch.
	if rect.size.y > rect.size.x * 1.25:
		var np := UiManager.nine_patch_fits(rect.size, 36.0, 56.0)
		p.add_theme_stylebox_override("panel",
			tex_style(PANEL_TALL_TEX, 36.0, 56.0, 30.0, np))
	elif (bg == CARD_BG or bg == CARD_BG2) \
			and UiManager.nine_patch_fits(rect.size, 110.0, 110.0):
		p.add_theme_stylebox_override("panel",
			tex_style(CARD_FRAME_TEX, 110.0, 110.0, 30.0, true))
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
	if gold_btn:
		# Dark letters on gold: light emboss shadow = carved 3D.
		b.add_theme_color_override("font_shadow_color", Color(1.0, 0.96, 0.80, 0.65))
		b.add_theme_constant_override("outline_size", 0)
	else:
		b.add_theme_color_override("font_outline_color", Color(0.12, 0.02, 0.03, 0.9))
		b.add_theme_constant_override("outline_size", 5)
		b.add_theme_color_override("font_shadow_color", Color(0.05, 0.01, 0.02, 0.85))
	b.add_theme_constant_override("shadow_offset_x", 2)
	b.add_theme_constant_override("shadow_offset_y", 2)
	var sb := card_style(bg, 22, 3)
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb)
	b.add_theme_stylebox_override("pressed", sb)
	b.add_theme_stylebox_override("disabled", sb)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	# Dec 15 (user): every button pops as its own element; the
	# text rides inside it, so text and image move together.
	b.resized.connect(func() -> void: b.pivot_offset = b.size * 0.5)
	b.button_down.connect(func() -> void:
		b.pivot_offset = b.size * 0.5
		b.create_tween().tween_property(b, "scale", Vector2(0.94, 0.94), 0.08))
	b.button_up.connect(func() -> void:
		var tw := b.create_tween()
		tw.tween_property(b, "scale", Vector2(1.04, 1.04), 0.09)
		tw.tween_property(b, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT))
	return b

## Coin balance pill (top-right) on his red banner element,
## animated coin.
static func coin_pill(parent: Control) -> Label:
	var w := parent.get_viewport_rect().size.x
	var p := Panel.new()
	p.add_theme_stylebox_override("panel", tex_style(BANNER_RED_TEX, 150.0, 90.0, 16.0))
	p.position = Vector2(w - 252, 22 + safe_top(parent))
	p.size = Vector2(238, 72)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(p)
	var coin := TextureRect.new()
	coin.texture = load("res://art/shop_mine/coins_small.png")
	coin.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	coin.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	coin.texture_filter = UiManager.HUD_FILTER
	coin.position = Vector2(w - 240, 34 + safe_top(parent))
	coin.size = Vector2(48, 48)
	coin.pivot_offset = Vector2(24, 24)
	coin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(coin)
	# Dec 15 (user): the coin sparkles as it spins.
	sparkle(parent, Vector2(w - 216, 58 + safe_top(parent)), Vector2(34, 20), Color(1, 0.85, 0.3), 18)
	var tw := parent.create_tween().bind_node(coin).set_loops()
	tw.tween_property(coin, "scale:x", 0.15, 0.55).set_trans(Tween.TRANS_SINE)
	tw.tween_property(coin, "scale:x", 1.0, 0.55).set_trans(Tween.TRANS_SINE)
	tw.tween_interval(1.6)
	var l := label("", 32, GOLD_LIGHT)
	l.position = Vector2(w - 186, 36 + safe_top(parent))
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
## Dec 16 (user): the frame is the level tier of THAT person
## (ProfileFrame) — higher level, prettier frame + more sparkle.
## Dec 17 avatars: texture for a chosen picture — cartoon icon
## id, "google" (cached Google photo) or "uploaded" (kept
## uploaded photo). Null when that photo is not on the device
## yet (caller keeps the initial / free icon, never a blank).
## Dec 19 (user): the Gmail/Google (and uploaded) photo sat as a
## SQUARE inside the round frame — its opaque corners stuck out
## past the frame hole on VS/match/home, unlike the cartoon
## icons whose art is already transparent outside the circle.
## Real photos are centre-cropped square and circular-clipped
## HERE, the one texture every screen draws (VS, match HUD,
## home, profile, friends, leaderboard), so the photo is inside
## the frame like every other avatar, everywhere. Cached by
## path+mtime: HUD refreshes ask for it often and must not
## re-decode/re-mask the photo each time.
static var _photo_tex_cache := {}

static func avatar_texture(avatar_id: String) -> Texture2D:
	if AvatarCatalog.is_icon_id(avatar_id):
		return AvatarCatalog.texture_of(avatar_id)
	var path := ""
	if avatar_id == "google":
		path = Save.GOOGLE_AVATAR_CACHE
	elif avatar_id == "uploaded":
		path = Save.avatar_upload_path
	if path == "" or not FileAccess.file_exists(path):
		return null
	var fa := FileAccess.open(path, FileAccess.READ)
	var key := path + "@" + str(FileAccess.get_modified_time(path)) \
		+ ":" + str(fa.get_length() if fa != null else 0)
	if _photo_tex_cache.has(key):
		return _photo_tex_cache[key]
	# Sniff the real format (Google photos arrive as JPG/PNG/
	# WebP whatever the cache file is called).
	var bytes := FileAccess.get_file_as_bytes(path)
	var img := Image.new()
	if img.load_png_from_buffer(bytes) != OK \
			and img.load_jpg_from_buffer(bytes) != OK \
			and img.load_webp_from_buffer(bytes) != OK:
		return null
	if img.is_empty():
		return null
	var tex := ImageTexture.create_from_image(_circular_photo(img))
	_photo_tex_cache.clear() # one photo at a time, no stale pile
	_photo_tex_cache[key] = tex
	return tex

## Centre-crop to a square (face stays centred, aspect never
## stretched), cap at 256 (largest framed draw is ~200 px), then
## fade alpha to 0 outside the inscribed circle with a ~1.5 px
## antialiased rim so the edge is smooth at every draw size.
static func _circular_photo(img: Image) -> Image:
	var side := mini(img.get_width(), img.get_height())
	var x0 := (img.get_width() - side) / 2
	var y0 := (img.get_height() - side) / 2
	var out := img.get_region(Rect2i(x0, y0, side, side))
	if out.get_format() != Image.FORMAT_RGBA8:
		out.convert(Image.FORMAT_RGBA8)
	if side > 256:
		out.resize(256, 256, Image.INTERPOLATE_LANCZOS)
		side = 256
	var c := (float(side) - 1.0) * 0.5
	var r := float(side) * 0.5
	for y in range(side):
		for x in range(side):
			var d := Vector2(float(x) - c, float(y) - c).length()
			if d > r - 1.5:
				var px := out.get_pixel(x, y)
				px.a *= clampf((r - d) / 1.5, 0.0, 1.0)
				out.set_pixel(x, y, px)
	return out

static func framed_avatar(parent: Control, rect: Rect2, initial: String, fs: int = 40, level: int = 1, world_rank: int = 0, avatar_id: String = "") -> Control:
	var holder := Control.new()
	holder.position = rect.position
	holder.size = rect.size
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(holder)
	var disc := Panel.new()
	disc.name = "FramePhoto" # centred in the frame hole by overlay
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.35, 0.06, 0.10)
	sb.set_corner_radius_all(int(rect.size.x * 0.5))
	disc.add_theme_stylebox_override("panel", sb)
	var pr := ProfileFrame.photo_rect(level, world_rank, rect.size)
	disc.position = pr.position
	disc.size = pr.size
	holder.add_child(disc)
	# Dec 17: the chosen cartoon icon / Google / uploaded photo
	# sits in the frame hole; the initial only remains when no
	# picture is known for this person (other players whose
	# avatar the server does not share yet).
	var pic_tex := avatar_texture(avatar_id)
	if pic_tex != null:
		var pic := TextureRect.new()
		pic.name = "FramePhoto"
		pic.texture = pic_tex
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		pic.texture_filter = UiManager.HUD_FILTER
		pic.position = pr.position
		pic.size = pr.size
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(pic)
	else:
		var l := label(initial, fs, GOLD_LIGHT)
		l.set_anchors_preset(Control.PRESET_FULL_RECT)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		holder.add_child(l)
	var frame := TextureRect.new()
	frame.texture = ProfileFrame.texture_for(level, world_rank)
	frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	frame.stretch_mode = TextureRect.STRETCH_SCALE
	frame.texture_filter = UiManager.HUD_FILTER
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(frame)
	ProfileFrame.apply(frame, holder, level, world_rank)
	return holder


## Dec 15 (user): EVERY element animates separately, each with
## its own fitting entrance — staggered pop-in, one element at a
## time, slight overshoot. Backgrounds/veils (full-rect images)
## stay still. Call at the end of a page build; safe on rebuilds
## (nodes already at full scale just re-pop briefly).
static func animate_in(parent: Control, stagger: float = 0.045) -> void:
	apply_cinzel(parent)
	var i := 0
	for child in parent.get_children():
		if not (child is Control):
			continue
		var c := child as Control
		if not c.visible:
			continue
		# Skip full-screen backgrounds and veils.
		if (c is TextureRect or c is ColorRect) and c.size.x >= parent.size.x * 0.95 and c.size.y >= parent.size.y * 0.95:
			continue
		c.pivot_offset = c.size * 0.5
		var delay := float(i) * stagger
		i += 1
		# Dec 18 graphics quality: hide/shrink IMMEDIATELY. The old
		# code set scale/alpha inside the post-delay callback, so
		# each child sat fully visible for its stagger delay, then
		# snapped invisible and popped in (flash-then-pop).
		c.scale = Vector2(0.86, 0.86)
		c.modulate.a = 0.0
		var tw := c.create_tween()
		tw.tween_interval(delay)
		tw.tween_callback(func() -> void:
			c.pivot_offset = c.size * 0.5)
		tw.tween_property(c, "scale", Vector2.ONE, 0.34).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(c, "modulate:a", 1.0, 0.22)

## Gentle endless bob for one element (chests, trophies, icons) —
## each element gets its own phase so nothing moves in lockstep.
static func bob(node: Control, amp: float = 5.0, period: float = 1.6) -> void:
	var base_y := node.position.y
	var tw := node.create_tween().set_loops()
	tw.tween_interval(randf() * 0.8)
	tw.tween_property(node, "position:y", base_y - amp, period * 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(node, "position:y", base_y, period * 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

## Twinkling sparkle particles over an element (coins/gems/gold).
static func sparkle(parent: Node, centre: Vector2, spread: Vector2, col: Color = Color(1, 0.85, 0.3), amount: int = 26) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.position = centre
	p.amount = mini(QualityManager.particle_amount(amount), 24) # Dec 16 cap 24, v14.24 tier scale
	p.lifetime = 1.4
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = spread
	p.direction = Vector2(0, -1)
	p.spread = 50.0
	p.initial_velocity_min = 14.0
	p.initial_velocity_max = 46.0
	p.gravity = Vector2(0, -26)
	p.color = col
	if QualityManager.tier != "full":
		p.fixed_fps = 15 # Dec31: CPU particles at 15 Hz on weak phones
	PolishFx.apply_soft(p, 10.0, 20.0) # soft round motes (Dec 18)
	parent.add_child(p)
	p.emitting = true
	return p


## Dec 15 v126 (user): scroll INSIDE the ornate frame. The panel
## image is opaque in the middle, so it cannot be drawn over the
## content; instead the ScrollContainer viewport is clipped to the
## frame's inner area (inset past the gold border on every side),
## so scrolling content can never spill outside/below the frame.
## Returns the ScrollContainer; caller adds its content child.
static func framed_scroll(parent: Control, panel_rect: Rect2) -> ScrollContainer:
	ornate_panel(parent, panel_rect)
	var scroll := ScrollContainer.new()
	# Inner opening of panel_tall.png at this size: gold border is
	# ~34 px at the sides, crest ~52 px at top, ~46 px at bottom.
	scroll.position = panel_rect.position + Vector2(40, 74)
	scroll.size = panel_rect.size - Vector2(80, 158)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# Dec 17 fix5: no grey scrollbar ever — drag scrolling stays.
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	scroll.clip_contents = true
	parent.add_child(scroll)
	make_drag_scrollable(scroll)
	return scroll

## v12.8 (user Dec 15 night): touch-drag scrolling. A
## ScrollContainer only receives the drag if its descendants do
## not swallow it — rows/cards are plain Controls and buttons are
## MOUSE_FILTER_STOP by default, so dragging up on the BMS Pass
## (and every framed list) did nothing at all. Setting every
## descendant to MOUSE_FILTER_PASS lets the drag reach the
## ScrollContainer while taps still land on the buttons/cards
## themselves. child_entered_tree keeps it true for content
## rebuilt later (shop/equipment tab switches). Verified by
## synthetic touch drags in tests/v128_verify_node.gd.
static func make_drag_scrollable(scroll: ScrollContainer) -> void:
	if scroll.has_meta("drag_scrollable"):
		return
	scroll.set_meta("drag_scrollable", true)
	var helper := DragScrollHelper.new()
	helper.scroll = scroll
	# Internal child: the container must not treat it as content.
	scroll.add_child(helper, false, Node.INTERNAL_MODE_BACK)
	# Content the caller adds in the same frame (before/after this
	# call) is covered by a deferred sweep of the whole subtree.
	_sweep_pass.call_deferred(scroll)

static func _sweep_pass(node: Node) -> void:
	if not is_instance_valid(node):
		return
	for c in node.get_children():
		if c is Control:
			(c as Control).mouse_filter = Control.MOUSE_FILTER_PASS
		_sweep_pass(c)

## Lives as a child of its ScrollContainer (dies with it, so the
## tree-wide node_added hook never outlives the page): every
## Control added anywhere under the scroll — including tab-switch
## rebuilds — becomes MOUSE_FILTER_PASS so drags reach the scroll.
##
## It also fixes the two emulation side-effects (v12.8):
## emulate_mouse_from_touch must stay ON or no button tap lands
## at all, but then ScrollContainer applies BOTH the touch drag
## and the emulated mouse drag (double-speed scrolling), and a
## drag that starts on a button can fire that button on release.
## So while a touch is down inside the scroll, emulated mouse
## motion is swallowed here (_input runs before GUI), and if the
## drag travelled, the release is swallowed too and any pressed
## button's scale is reset — a scroll drag never activates.
class DragScrollHelper:
	extends Node
	var scroll: ScrollContainer
	var _touch_down := false
	var _press_pos := Vector2.ZERO
	var _dragged := false
	var _scroll_frac := 0.0
	func _ready() -> void:
		get_tree().node_added.connect(_on_node_added)
	func _on_node_added(node: Node) -> void:
		if node is Control and scroll != null and is_instance_valid(scroll) \
				and node != scroll and scroll.is_ancestor_of(node):
			(node as Control).mouse_filter = Control.MOUSE_FILTER_PASS
	func _inside(pos: Vector2) -> bool:
		return scroll != null and is_instance_valid(scroll) \
			and scroll.is_visible_in_tree() \
			and scroll.get_global_rect().has_point(pos)
	func _input(event: InputEvent) -> void:
		if scroll == null or not is_instance_valid(scroll):
			return
		if event is InputEventScreenTouch:
			var t := event as InputEventScreenTouch
			if t.pressed and _inside(t.position):
				_touch_down = true
				_press_pos = t.position
				_dragged = false
			elif not t.pressed:
				_touch_down = false
		elif event is InputEventScreenDrag:
			var drag := event as InputEventScreenDrag
			if _touch_down:
				if drag.position.distance_to(_press_pos) > 28.0:
					_dragged = true
				# ScrollContainer drag-scroll is driven by the
				# emulated mouse motion, not the touch drag
				# (verified: swallowing the motion alone left
				# scroll_vertical at 0). Apply the touch drag
				# here at finger speed instead.
				_scroll_frac -= drag.relative.y
				var whole := int(_scroll_frac)
				if whole != 0:
					scroll.scroll_vertical += whole
					_scroll_frac -= float(whole)
		elif event is InputEventMouseMotion:
			if _touch_down:
				# Emulated from the touch — the ScrollContainer
				# already gets the real touch drag; swallowing
				# this keeps scrolling at finger speed, not 2x.
				get_viewport().set_input_as_handled()
			elif (event as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT \
					and _inside((event as InputEventMouseMotion).position) \
					and (event as InputEventMouseMotion).position.distance_to(_press_pos) > 28.0:
				_dragged = true
		elif event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index != MOUSE_BUTTON_LEFT:
				return
			if mb.pressed:
				if not _touch_down and _inside(mb.position):
					_press_pos = mb.position
					_dragged = false
			elif _dragged and _inside(_press_pos):
				# It was a scroll drag, not a tap: the button
				# under the finger must not fire on release.
				get_viewport().set_input_as_handled()
				_dragged = false
				_reset_pressed_buttons(scroll)
	func _reset_pressed_buttons(node: Node) -> void:
		for c in node.get_children():
			if c is BaseButton and (c as BaseButton).get_draw_mode() == BaseButton.DRAW_PRESSED:
				(c as Control).scale = Vector2.ONE
			_reset_pressed_buttons(c)

## Small country flag badge (Dec 15 v126, user): drawn from the
## country's stripe colours, sits beside/around a profile pic.
class FlagBadge:
	extends Control
	var stripes: Array = [Color(0.8, 0.1, 0.15), Color(1, 1, 1), Color(0.1, 0.2, 0.6)]
	var vertical := false
	var kind := "" # "india" chakra dot / "usa" blue canton (user Dec 15)
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		# Gold rim + dark backing so the flag reads on any art.
		draw_rect(r, Color(0.85, 0.65, 0.2), true)
		var inner := r.grow(-2.0)
		if stripes.is_empty():
			return # no flag known (e.g. BOT) — rim only, never crash
		var n := stripes.size()
		for i in range(n):
			var col: Color = stripes[i]
			if vertical:
				var w := inner.size.x / float(n)
				draw_rect(Rect2(inner.position + Vector2(w * i, 0), Vector2(w + 1, inner.size.y)), col, true)
			else:
				var h := inner.size.y / float(n)
				draw_rect(Rect2(inner.position + Vector2(0, h * i), Vector2(inner.size.x, h + 1)), col, true)
		if kind == "india":
			# Navy Ashoka Chakra dot in the white band's centre.
			draw_circle(inner.get_center(), inner.size.y * 0.16, Color(0.05, 0.1, 0.55))
			draw_circle(inner.get_center(), inner.size.y * 0.07, Color(1, 1, 1))
		elif kind == "usa":
			# Blue canton top-left with tiny white stars.
			var canton := Rect2(inner.position, Vector2(inner.size.x * 0.42, inner.size.y * 0.54))
			draw_rect(canton, Color(0.1, 0.15, 0.5), true)
			for row_i in range(3):
				for c in range(4):
					draw_circle(canton.position + Vector2(
						canton.size.x * (0.14 + 0.24 * c),
						canton.size.y * (0.2 + 0.3 * row_i)), 1.1, Color(1, 1, 1))

static func flag_badge(parent: Control, rect: Rect2, stripes: Array, vertical: bool = false, kind: String = "") -> FlagBadge:
	var f := FlagBadge.new()
	f.stripes = stripes
	f.vertical = vertical
	f.kind = kind
	f.position = rect.position
	f.size = rect.size
	f.z_index = 65
	parent.add_child(f)
	return f

## Dec 15 v126 (user, reference videos): a disc in equipment glows
## with rotating rays + a pulsing aura in its OWN colour (fire disc
## = flames). Drawn behind the disc image; animates itself.
class DiscAura:
	extends Control
	var col := Color(1.0, 0.8, 0.3)
	var flame := false
	var _t := 0.0
	var _accum := 0.0
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _process(delta: float) -> void:
		# Dec 16 freeze fix: 20 equipment auras redrawing at 60 fps
		# (antialiased circles + rays) froze low-RAM phones. Redraw
		# at ~15 fps and never while scrolled off-screen.
		_t += delta
		_accum += delta
		if _accum < 0.066:
			return
		_accum = 0.0
		if not is_visible_in_tree():
			return
		var vp := get_viewport_rect()
		if not get_global_rect().intersects(vp):
			return
		queue_redraw()
	func _draw() -> void:
		var c := size * 0.5
		var base_r := minf(size.x, size.y) * 0.5
		var pulse := 0.5 + 0.5 * sin(_t * 2.6)
		# Soft aura, breathing.
		for i in range(3):
			var rr := base_r * (0.72 + 0.13 * float(i)) * (0.96 + 0.07 * pulse)
			draw_circle(c, rr, Color(col, 0.16 - 0.045 * float(i)), true, -1.0, true)
		if flame:
			# Flame tongues licking around the disc, flickering.
			for k in range(14):
				var a := TAU * float(k) / 14.0 + sin(_t * 3.0 + float(k)) * 0.08
				var flick := 0.65 + 0.35 * sin(_t * 11.0 + float(k) * 2.3)
				var inner := c + Vector2(cos(a), sin(a)) * base_r * 0.52
				var outer := c + Vector2(cos(a), sin(a)) * base_r * (0.78 + 0.22 * flick)
				var side := Vector2(-sin(a), cos(a)) * base_r * 0.10
				var pts := PackedVector2Array([inner - side, outer, inner + side])
				draw_colored_polygon(pts, Color(1.0, 0.42, 0.06, 0.55))
				draw_colored_polygon(PackedVector2Array([inner - side * 0.5,
					c + Vector2(cos(a), sin(a)) * base_r * (0.68 + 0.14 * flick),
					inner + side * 0.5]), Color(1.0, 0.82, 0.25, 0.7))
		else:
			# Rotating rays, like the reference equipment discs.
			for k in range(12):
				var a := _t * 0.55 + TAU * float(k) / 12.0
				var dir := Vector2(cos(a), sin(a))
				var side := Vector2(-dir.y, dir.x)
				var inner := c + dir * base_r * 0.46
				var outer := c + dir * base_r * (0.92 + 0.08 * pulse)
				var wdt := base_r * 0.055
				draw_colored_polygon(PackedVector2Array(
					[inner - side * wdt, outer, inner + side * wdt]),
					Color(col, 0.34 + 0.18 * pulse))
		# Twinkling sparkles riding the rim.
		for k in range(6):
			var a := _t * 0.9 + TAU * float(k) / 6.0
			var sp := c + Vector2(cos(a), sin(a)) * base_r * 0.82
			var tw := 0.5 + 0.5 * sin(_t * 3.4 + float(k) * 1.9)
			var r := 2.0 + 4.0 * tw
			var scol := Color(col.lerp(Color.WHITE, 0.6), 0.3 + 0.5 * tw)
			draw_line(sp + Vector2(-r, 0), sp + Vector2(r, 0), scol, 2.0, true)
			draw_line(sp + Vector2(0, -r), sp + Vector2(0, r), scol, 2.0, true)

static func disc_aura(parent: Control, rect: Rect2, col: Color, flame: bool = false) -> DiscAura:
	var a := DiscAura.new()
	a.col = col
	a.flame = flame
	a.position = rect.position
	a.size = rect.size
	parent.add_child(a)
	return a

## Dec 15+16 (user): royal Cinzel for EVERY letter and number,
## with the supplied-letters quality everywhere: gold-bevel feel =
## dark carved outline + drop shadow on light/gold letters, light
## emboss shadow on dark letters (gold/cream buttons). No plain
## flat text anywhere in the game.
static func style_text_node(node: Node) -> void:
	if not (node is Label or node is Button or node is LineEdit):
		return
	ensure_symbol_fallback()
	var c := node as Control
	var col: Color = c.get_theme_color("font_color")
	var fs := c.get_theme_font_size("font_size")
	# Dec 17 page lag: this runs on node_added AND again via
	# apply_cinzel/animate_in over the whole page — each repeat
	# re-applied 6 theme overrides and reshaped every label.
	# Same colour+size as last time = already styled, skip.
	# A builder that changes colour/size after add_child gets
	# a different signature, so the correction still lands.
	var sig := "%s|%d" % [col.to_html(), fs]
	if String(c.get_meta("royal_style_sig", "")) == sig:
		return
	c.set_meta("royal_style_sig", sig)
	c.add_theme_font_override("font", FONT)
	if col.a < 0.05:
		return # invisible native text (element/ThreeD buttons draw their own)
	if col.get_luminance() < 0.35:
		# Dark letters on gold/cream: carved light emboss, no dark outline.
		c.add_theme_constant_override("outline_size", 0)
		c.add_theme_color_override("font_shadow_color", Color(1.0, 0.96, 0.80, 0.7))
	else:
		c.add_theme_color_override("font_outline_color", Color(0.14, 0.04, 0.01, 0.92))
		c.add_theme_constant_override("outline_size", clampi(fs / 8, 2, 6))
		c.add_theme_color_override("font_shadow_color", Color(0.05, 0.01, 0.02, 0.85))
	c.add_theme_constant_override("shadow_offset_x", 1 if fs < 24 else 2)
	c.add_theme_constant_override("shadow_offset_y", 2 if fs < 24 else 3)

static func apply_cinzel(node: Node) -> void:
	style_text_node(node)
	for child in node.get_children():
		apply_cinzel(child)
