class_name UiManager
extends RefCounted

## Dec 17 UI manager (UI spec + Gemini guide): the one place for
## responsive UI rules so pages stop hand-rolling them —
##   * NinePatch frames (corners never distort; centre stretches)
##   * reusable modal + button (UiKit.popup_window / RoyalUi.button)
##   * safe area (real DisplayServer inset, never under the notch /
##     status bar / gesture bar; 46 canvas px top is the floor the
##     pages were designed with, RoyalUi.SAFE_TOP)
##   * MSDF Cinzel (art/royal/Cinzel-Bold.ttf.import: MSDF +
##     mipmaps, sharp at every size/scale tween)
##   * gold shimmer (PolishFx.gold_shimmer, bounded, tween-only)
##   * animation tweens scale/modulate ONLY — never size /
##     custom_minimum_size (size tweens relayout every frame and
##     were a freeze/jank source; press pop + modal entrance here
##     follow the rule, and the verify greps scripts/ for breaches)
##   * HUD textures lossless + mipmaps + anisotropic filter
##     (art/royal, art/frames_dec16, art/avatars_dec17, balance
##     icons; backgrounds/boards stay VRAM-compressed for size)
##
## His supplied elements are NOT redesigned: small ornate buttons
## keep full-stretch (nine-slice collapsed their centre in 4.3,
## verified by screenshot Dec 15 — destination is smaller than
## the corner margins). NinePatch is used where the destination
## is large enough for the corners: tall panels / big frames /
## modals built through here.

## Top floor in canvas px (status bar clearance pages assume).
const MIN_SAFE_TOP := 46.0
## Minimum touch target height for reusable buttons.
const MIN_TOUCH := 48.0
## HUD texture filter: linear + mipmaps + anisotropic.
const HUD_FILTER := CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

# ------------------------------------------------------------ safe area
## Pure safe-area math (testable without a device): insets in
## CANVAS units from the display safe rect (window pixels).
## Returns Vector4(left, top, right, bottom); top is floored at
## MIN_SAFE_TOP so designed pages never move up, and every inset
## is clamped so a bogus rect can never eat the whole canvas.
static func safe_insets(canvas: Vector2, window_px: Vector2,
		safe_px: Rect2) -> Vector4:
	var raw := Vector4(0.0, 0.0, 0.0, 0.0)
	if canvas.x > 0.0 and canvas.y > 0.0 \
			and window_px.x > 0.0 and window_px.y > 0.0 \
			and safe_px.size.x > 0.0 and safe_px.size.y > 0.0:
		var sx := canvas.x / window_px.x
		var sy := canvas.y / window_px.y
		raw = Vector4(
			maxf(0.0, safe_px.position.x * sx),
			maxf(0.0, safe_px.position.y * sy),
			maxf(0.0, (window_px.x - safe_px.end.x) * sx),
			maxf(0.0, (window_px.y - safe_px.end.y) * sy))
	raw.y = maxf(raw.y, MIN_SAFE_TOP)
	# Never let insets leave less than half the canvas usable.
	raw.x = minf(raw.x, canvas.x * 0.25)
	raw.z = minf(raw.z, canvas.x * 0.25)
	raw.y = minf(raw.y, canvas.y * 0.25)
	raw.w = minf(raw.w, canvas.y * 0.25)
	return raw

## Live insets for a control in the tree (desktop/headless: the
## safe rect is the whole window, so only the 46 top floor bites).
static func current_insets(c: Control = null) -> Vector4:
	var canvas := Vector2(720, 1280)
	if c != null and c.is_inside_tree():
		canvas = c.get_viewport_rect().size
	elif Engine.get_main_loop() is SceneTree:
		canvas = (Engine.get_main_loop() as SceneTree).root \
			.get_visible_rect().size
	var win := Vector2(DisplayServer.window_get_size())
	var safe := Rect2(DisplayServer.get_display_safe_area())
	if win.x <= 0.0 or win.y <= 0.0:
		win = canvas
		safe = Rect2(Vector2.ZERO, canvas)
	return safe_insets(canvas, win, safe)

static func safe_top(c: Control = null) -> float:
	return current_insets(c).y

## Pure modal clamp: requested size fitted inside canvas minus
## insets minus a 24 px breathing margin each side.
static func clamp_modal_size(requested: Vector2, canvas: Vector2,
		insets: Vector4) -> Vector2:
	var avail := Vector2(
		canvas.x - insets.x - insets.z - 48.0,
		canvas.y - insets.y - insets.w - 48.0)
	return Vector2(
		clampf(requested.x, 0.0, maxf(avail.x, 0.0)),
		clampf(requested.y, 0.0, maxf(avail.y, 0.0)))

## Centre of the safe area (modal centre: shifted away from a
## notch/gesture bar instead of the raw canvas centre).
static func safe_centre(canvas: Vector2, insets: Vector4) -> Vector2:
	return Vector2(
		(insets.x + canvas.x - insets.z) * 0.5,
		(insets.y + canvas.y - insets.w) * 0.5)

# ------------------------------------------------------------ nine-patch
## Nine-slice stylebox from a frame texture: corners keep their
## shape at any destination size, edges/centre stretch. Margins
## are source-texture px, clamped so the centre never inverts.
## Only use when the destination is bigger than both margins
## together (see header: small buttons stay full-stretch).
static func nine_patch_style(tex: Texture2D, margin_x: float,
		margin_y: float, content: float = 20.0) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = tex
	var ts := tex.get_size() if tex != null else Vector2(2, 2)
	var mx := clampf(margin_x, 0.0, maxf(0.0, ts.x * 0.5 - 1.0))
	var my := clampf(margin_y, 0.0, maxf(0.0, ts.y * 0.5 - 1.0))
	sb.texture_margin_left = mx
	sb.texture_margin_right = mx
	sb.texture_margin_top = my
	sb.texture_margin_bottom = my
	sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	sb.draw_center = true
	sb.content_margin_left = content
	sb.content_margin_right = content
	sb.content_margin_top = content * 0.5
	sb.content_margin_bottom = content * 0.5
	return sb

## NinePatchRect frame at `rect` (mouse-transparent decoration).
static func nine_patch_frame(parent: Control, tex: Texture2D,
		rect: Rect2, margin_x: float, margin_y: float) -> NinePatchRect:
	var f := NinePatchRect.new()
	f.texture = tex
	var ts := tex.get_size() if tex != null else Vector2(2, 2)
	var mx := int(clampf(margin_x, 0.0, maxf(0.0, ts.x * 0.5 - 1.0)))
	var my := int(clampf(margin_y, 0.0, maxf(0.0, ts.y * 0.5 - 1.0)))
	f.patch_margin_left = mx
	f.patch_margin_right = mx
	f.patch_margin_top = my
	f.patch_margin_bottom = my
	f.axis_stretch_horizontal = NinePatchRect.AXIS_STRETCH_MODE_STRETCH
	f.axis_stretch_vertical = NinePatchRect.AXIS_STRETCH_MODE_STRETCH
	f.texture_filter = HUD_FILTER
	f.position = rect.position
	f.size = rect.size
	f.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(f)
	return f

## True when a destination can carry nine-patch corners without
## the centre collapsing (the Dec 15 small-button failure).
static func nine_patch_fits(dest: Vector2, margin_x: float,
		margin_y: float) -> bool:
	return dest.x > margin_x * 2.0 + 40.0 \
		and dest.y > margin_y * 2.0 + 40.0

# ------------------------------------------------------------ modal/button
## Reusable modal: safe-area clamped, z-100 dim, ribbon title
## with gold shimmer, scale/modulate entrance, scroll-contained
## content that can never widen the panel (UiKit.popup_window).
## Returns {dim, win, box, close}; caller fills box, adds dim.
static func modal(title: String, size: Vector2,
		dim_color: Color = Color(0, 0, 0, 0.6)) -> Dictionary:
	return UiKit.popup_window(title, size, dim_color)

## Reusable button: his ornate gold (kind "gold") / red banner
## ("red") element, Cinzel styled in, press pop tweening scale
## only, touch target at least MIN_TOUCH tall.
static func button(text: String, kind: String = "red",
		font_size: int = 30) -> Button:
	var b: Button
	if kind == "gold":
		b = UiKit.gold_button(text, font_size)
	else:
		b = UiKit.dark_button(text, font_size)
	if b.custom_minimum_size.y < MIN_TOUCH:
		b.custom_minimum_size.y = MIN_TOUCH
	return b

## Press feedback for any button (scale/modulate tween only).
static func press_pop(btn: BaseButton) -> void:
	PolishFx.press_feedback(btn)

## Gold shimmer sweep over a host control (bounded, tween-only).
static func gold_shimmer(host: Control) -> void:
	PolishFx.gold_shimmer(host)

# ------------------------------------------------------------ textures
## Anisotropic mipmap filter on every texture control under
## `node` (HUD icons/frames/avatars stay crisp when scaled).
static func apply_texture_filter(node: Node) -> void:
	if node is TextureRect or node is TextureButton \
			or node is NinePatchRect:
		(node as CanvasItem).texture_filter = HUD_FILTER
	for child in node.get_children():
		apply_texture_filter(child)

# ------------------------------------------------------------ audit
## Responsive audit: every visible control inside the canvas
## (scroll content may run below its scroll box, never wider).
## Returns violation strings; empty = page fits this size.
static func audit_responsive(root: Node, canvas: Vector2) -> Array:
	var bad: Array = []
	var nodes: Array = []
	_collect(root, nodes)
	for n in nodes:
		if not (n is Control):
			continue
		var c := n as Control
		if not c.is_visible_in_tree() or c.size.x <= 0.0:
			continue
		var r := c.get_global_rect()
		var scroll := _scroll_ancestor(c)
		if scroll != null:
			var sr := scroll.get_global_rect()
			if r.position.x < sr.position.x - 2.0 \
					or r.end.x > sr.end.x + 2.0:
				bad.append("%s %s wider than scroll %s"
					% [c.name, r, sr])
		elif r.position.x < -2.0 or r.position.y < -2.0 \
				or r.end.x > canvas.x + 2.0 \
				or r.end.y > canvas.y + 2.0:
			bad.append("%s %s outside canvas %s" % [c.name, r, canvas])
	return bad

static func _collect(root: Node, out: Array) -> void:
	out.append(root)
	for c in root.get_children():
		if not c.is_queued_for_deletion():
			_collect(c, out)

static func _scroll_ancestor(c: Control) -> ScrollContainer:
	var p := c.get_parent()
	while p != null:
		if p is ScrollContainer:
			return p as ScrollContainer
		p = p.get_parent()
	return null
