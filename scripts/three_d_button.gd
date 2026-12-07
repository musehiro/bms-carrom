class_name ThreeDButton
extends Button

## Chunky 3D button — Nana's LingoLand recipe rebuilt in Godot (v11).
##
## The web recipe (theme.css, shared by Nana 2026-11-23 — see
## docs/verification.md v10 for the full Godot translation):
##   (1) two-tone diagonal gradient, bright top-left -> dark bottom-right
##   (2) a solid darker "lip" under the button, 5-7 px tall
##   (3) a soft blurred drop shadow below the lip
##   (4) a white highlight along the top inside edge + a diagonal white sheen
##   (5) big rounded corners (22-26 px; pills fully round)
##   (6) on press, the button sinks 4-5 px and the lip shrinks to 1-2 px
##       in ~0.08 s. Font Baloo 2 Bold, white labels with a real font
##       outline (gold buttons keep dark text: white on bright gold
##       reads badly).
##
## v11 rebuild (P1-1 + P1-2, 2026-11-24): the v10 face was a hand-built
## 8x8-quad mesh with 6-segment corner arcs — on a ~1000 px tile each
## quad was ~125 px wide, so the face showed diagonal facets and the
## 2 px outline followed the same coarse arcs (torn/wavy edges on the
## player's phone). The label was drawn THREE times (shadow + label +
## label again 1 px over "for a bolder look"), which read as doubled
## letters, in Godot's default font (no display font was bundled).
## The face is now built from native pieces instead:
##   * shadow layers + lip + border are StyleBoxFlat, drawn with
##     draw_style_box() — native GPU-rounded corners, no faceting;
##   * the gradient face is a GradientTexture2D (diagonal fill, exactly
##     the old (fx+fy)/2 gradient) sampled through a 32-segment
##     rounded-rect polygon via draw_polygon() UVs — sub-pixel arcs,
##     GPU-smooth gradient, no mesh at all;
##   * the label is drawn ONCE in bundled Baloo 2 Bold
##     (res://art/Baloo2-Bold.ttf, OFL 1.1) with a real outline via
##     draw_string_outline() — no fake-bold double-draw anywhere.
## It IS a Button — `is Button`, `.text`, `.pressed` and `.disabled`
## all work exactly as before, so every test that finds buttons by text
## keeps working. Public API: same exported properties, same
## set_colors(), same static helpers (gradient_mesh() and friends
## are kept as pure helpers for the tests, but _draw() no longer uses
## the mesh) — plus v9-home's `sub_text` (empty = no sub-label, a
## smaller gold/yellow descriptor under the main label).

## Bundled display font: Baloo 2 Bold, static wght=700 instance of the
## OFL-1.1 variable font from https://github.com/google/fonts
## (ofl/baloo2/Baloo2[wght].ttf), instantiated with fontTools
## varLib.instancer (wght=700) + name-table Bold fix. art/ is the
## repo's bundled-assets dir. There is no
## project-wide Theme resource in this codebase (project.godot sets
## no gui/theme; every screen builds its UI in code), so the font is
## applied as a theme override on each button — every UiKit button
## and every direct ThreeDButton.new() gets it in _ready().
const DISPLAY_FONT = preload("res://art/Baloo2-Bold.ttf")

## Corner-arc segments for the face polygon: chord error at r=50 px is
## ~0.004 px, i.e. invisible (v10 used 6 — visibly faceted).
const FACE_ARC_SEG := 32

const LIP_HEIGHT := 9.0 # px, at rest (tile-poster: 7 px; chunky: 6 px; v10.4 ChatGPT: 9 px for the arcade lip)
const LIP_HEIGHT_PRESSED := 3.0 # px, sunk (v10.4 ChatGPT: 3 px)
const SINK_PX := 4.0 # px the face drops on press
const SINK_TIME := 0.08 # seconds, matches the CSS transition
## Icon size for a Button `icon` drawn left of the label (v10.4 shop
## tabs, boss's page image 5400): 24 px + an 8 px gap. Only used
## when `icon != null` — every other button draws as before.
const ICON_SIZE := 24.0
const ICON_GAP := 8.0
# NEON ROYAL (2026-12-03): the reference shadows are deep navy /
# black, not warm brown — a brown shadow under a neon button reads
# muddy. Main #030610, soft #0B1428.
const SHADOW_COLOR := Color(0.012, 0.024, 0.063) # #030610
const SHADOW_COLOR_SOFT := Color(0.043, 0.078, 0.157) # #0B1428

var top_color := Color(0.22, 0.71, 1.0)
var bottom_color := Color(0.12, 0.44, 0.85)
var lip_color := Color(0.08, 0.35, 0.67)
var text_color := Color.WHITE
var pill := true # fully round (btn-chunky: radius 9999px); false = tile
var corner_radius := 24.0 # px, tiles only (game-tiles: 22, tile-poster: 26)
## v101-home: the video's chunky buttons carry a GOLD frame + gold
## corner brackets, not the plain white edge. `edge_color` is the
## frame drawn by _border_sb (default the old 18% white — the v9
## home-redesign suite pins the mode buttons' edge alpha <= 0.2, so
## mode buttons keep a FAINT gold edge here and get their gold from
## `corner_accent` below; the tile row, which that suite does not
## pin, uses a strong gold edge). `corner_accent` draws four gold
## L-brackets just inside the face corners — the reference home's
## signature detail — on the mode buttons.
var edge_color := Color(1, 1, 1, 0.18)
var edge_width := 3.5 # v10.4 ChatGPT: 3.5 px gold frame, not 2 px
var corner_accent := false
const CORNER_ACCENT_COLOR := Color(1.0, 0.85, 0.30)
const CORNER_ACCENT_LEN := 26.0
const CORNER_ACCENT_INSET := 10.0
## v9 theme + v9-home (merged): optional smaller gold/yellow sub-label
## drawn centred below the main label (main label + smaller sub-label
## shape; reference chunky buttons: main name + smaller yellow
## descriptor underneath, e.g. "Carrom" / "1 vs 1 — online"). Empty =
## no sub-label, and the button draws exactly as before. The home
## worker applies it to the mode tiles with `b.sub_text = "..."`.
var sub_text := "":
	set(v):
		sub_text = v
		# (No update_minimum_size here: ThreeDButton._get_minimum_size
		# is dead code for layout — Button's C++ minimum wins — and
		# the home mode tiles carry their height explicitly
		# (custom_minimum_size 96). The 96 px face fits the two-line
		# block with room.)
		queue_redraw()
## Sub-label colour: pale gold by default — it reads on every dark
## and coloured face with its dark outline. A WHITE-faced button
## (the entry screen's Google button) needs a darker amber instead:
## pale gold on white is barely readable even with the outline.
## Look pass (v10.1).
var sub_color := Color(1.0, 0.85, 0.30)

var _sink := 0.0 # 0 = up, 1 = sunk
var _sink_target := 0.0
var _hover := false

# Native rounded-corner pieces, built once in _ready() and recoloured
# per draw (cheap property sets; no allocation in _draw()).
var _shadow_sb1: StyleBoxFlat
var _shadow_sb2: StyleBoxFlat
var _lip_sb: StyleBoxFlat
var _border_sb: StyleBoxFlat
# Diagonal gradient source for the face. Colours are pushed in only
# when they change (tracked below), so the press animation — which
# redraws every frame for ~0.08 s — costs nothing extra.
var _grad_tex: GradientTexture2D
var _grad_top := Color(-1, -1, -1, -1) # sentinel: "not built yet"
var _grad_bottom := Color(-1, -1, -1, -1)

func _ready() -> void:
	_build_styleboxes()
	# Baloo 2 Bold is this button's font (see DISPLAY_FONT above).
	add_theme_font_override("font", DISPLAY_FONT)
	# The face is drawn in _draw(); the theme must draw nothing.
	var empty := StyleBoxEmpty.new()
	add_theme_stylebox_override("normal", empty)
	add_theme_stylebox_override("hover", empty)
	add_theme_stylebox_override("pressed", empty)
	add_theme_stylebox_override("disabled", empty)
	add_theme_stylebox_override("focus", empty)
	# Native text is invisible — the label is drawn in _draw() (it
	# needs multi-line centring + the press sink + a real outline,
	# which the native single-line label cannot do). The .text
	# property itself stays set, for tests + a11y.
	var clear := Color(0, 0, 0, 0)
	add_theme_color_override("font_color", clear)
	add_theme_color_override("font_hover_color", clear)
	add_theme_color_override("font_pressed_color", clear)
	add_theme_color_override("font_disabled_color", clear)
	add_theme_color_override("font_focus_color", clear)
	button_down.connect(func() -> void:
		_sink_target = 1.0
		queue_redraw())
	button_up.connect(func() -> void:
		_sink_target = 0.0
		queue_redraw())
	mouse_entered.connect(func() -> void:
		_hover = true
		queue_redraw())
	mouse_exited.connect(func() -> void:
		_hover = false
		queue_redraw())
	resized.connect(queue_redraw)

func _build_styleboxes() -> void:
	_shadow_sb1 = StyleBoxFlat.new()
	_shadow_sb1.draw_center = true
	_shadow_sb1.set_border_width_all(0)
	_shadow_sb2 = StyleBoxFlat.new()
	_shadow_sb2.draw_center = true
	_shadow_sb2.set_border_width_all(0)
	_lip_sb = StyleBoxFlat.new()
	_lip_sb.draw_center = true
	_lip_sb.set_border_width_all(0)
	# Border only: transparent centre, 2 px white edge, native arcs.
	# v4: the edge is 18% white, not 30% — the old edge washed the
	# deep home tiles out (user 2026-11-30: too much white).
	_border_sb = StyleBoxFlat.new()
	_border_sb.draw_center = false
	_border_sb.bg_color = Color(0, 0, 0, 0)
	_border_sb.border_color = Color(1, 1, 1, 0.18)
	_border_sb.set_border_width_all(2)
	var grad := Gradient.new()
	grad.set_color(0, top_color)
	grad.set_color(1, bottom_color)
	_grad_tex = GradientTexture2D.new()
	_grad_tex.width = 256
	_grad_tex.height = 256
	_grad_tex.fill_from = Vector2(0, 0)
	_grad_tex.fill_to = Vector2(1, 1)
	_grad_tex.gradient = grad
	_grad_top = top_color
	_grad_bottom = bottom_color

func _process(delta: float) -> void:
	if _sink != _sink_target:
		var step := delta / SINK_TIME
		_sink = move_toward(_sink, _sink_target, step)
		queue_redraw()

## Minimum size: the empty styleboxes carry no padding, so the face
## must guarantee BIG buttons itself (clean-UI rule — no tiny buttons).
## Height is the font size x2 + padding; width is the longest label
## line + padding. The layout takes the max of this and any
## custom_minimum_size the caller sets. Measured in Baloo 2 Bold
## (DISPLAY_FONT directly: _ready() may not have run yet when the
## layout first asks, e.g. in the headless tests).
## v9 theme: a set sub_text grows the minimum — its line height plus a
## gap — and the width covers the sub-label too when it is longer.
func _get_minimum_size() -> Vector2:
	var fsize := get_theme_font_size("font_size")
	var h := float(fsize) * 2.0 + 24.0
	var w := 0.0
	if text != "":
		var font: Font = DISPLAY_FONT
		var longest := 0.0
		for line in text.split("\n"):
			longest = maxf(longest, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x)
		w = longest + 32.0
	if sub_text != "":
		var sub_fsize := _sub_font_size(fsize)
		var font2: Font = DISPLAY_FONT
		# The sub-label counts toward the width (a short main label
		# with a long descriptor, e.g. "2v2" / "Doubles — online",
		# must not clip) and adds one smaller line to the height
		# (line height + the same 6 px gap the draw code uses).
		w = maxf(w, font2.get_string_size(sub_text, HORIZONTAL_ALIGNMENT_LEFT, -1, sub_fsize).x + 32.0)
		h += float(font2.get_height(sub_fsize)) + 6.0
	return Vector2(w, h)

## Sub-label font size: a little over half the main size, never tiny.
static func _sub_font_size(fsize: int) -> int:
	return maxi(14, int(roundf(float(fsize) * 0.55)))

func set_colors(top: Color, bottom: Color, lip: Color, label_color: Color = Color.WHITE) -> void:
	top_color = top
	bottom_color = bottom
	lip_color = lip
	text_color = label_color
	if _grad_tex != null:
		_push_gradient(top, bottom)
	queue_redraw()

## Push new end colours into the shared gradient texture (no-op
## unless they actually changed).
func _push_gradient(top: Color, bottom: Color) -> void:
	if _grad_tex == null:
		return
	if top.is_equal_approx(_grad_top) and bottom.is_equal_approx(_grad_bottom):
		return
	_grad_tex.gradient.set_color(0, top)
	_grad_tex.gradient.set_color(1, bottom)
	_grad_top = top
	_grad_bottom = bottom

## Radius actually used: pills are fully round, tiles use corner_radius.
func _radius_for(rect_size: Vector2) -> float:
	if pill:
		return rect_size.y * 0.5
	return minf(corner_radius, minf(rect_size.x, rect_size.y) * 0.5)

func _draw() -> void:
	if _shadow_sb1 == null:
		_build_styleboxes()
	var rect := Rect2(Vector2.ZERO, size)
	if rect.size.x < 8.0 or rect.size.y < 8.0:
		return
	var radius := _radius_for(rect.size)
	var top := top_color
	var bottom := bottom_color
	var lip := lip_color
	var label := text_color
	if disabled:
		var grey := Color(0.55, 0.55, 0.55)
		top = top.lerp(grey, 0.55)
		bottom = bottom.lerp(grey, 0.55)
		lip = lip.lerp(grey, 0.55)
		label = label.lerp(grey, 0.5)
	elif _hover:
		top = top.lerp(Color.WHITE, 0.07)
		bottom = bottom.lerp(Color.WHITE, 0.05)
	_push_gradient(top, bottom)
	# (1) soft blurred drop shadow below the lip — two expanding
	# layers, native StyleBoxFlat rounded corners (no faceting).
	# v10.4: deeper than v4 (0.10/0.06) — the reference buttons sit
	# proud of the wood, and a stronger shadow sells the lift.
	_shadow_sb1.bg_color = Color(SHADOW_COLOR, 0.13)
	_shadow_sb1.set_corner_radius_all(int(radius + 3.0))
	_shadow_sb2.bg_color = Color(SHADOW_COLOR_SOFT, 0.08)
	_shadow_sb2.set_corner_radius_all(int(radius + 6.0))
	draw_style_box(_shadow_sb1, Rect2(rect.position + Vector2(0, 4), rect.size).grow(3.0))
	draw_style_box(_shadow_sb2, Rect2(rect.position + Vector2(0, 8), rect.size).grow(6.0))
	# (2) the solid darker lip — the full face in lip colour; the body
	# covers all but the bottom strip. Native rounded corners.
	_lip_sb.bg_color = lip
	_lip_sb.set_corner_radius_all(int(radius))
	draw_style_box(_lip_sb, rect)
	# (3) the gradient body, sunk by _sink. Its bottom edge sits at
	# size.y - LIP_HEIGHT at rest (6 px of lip showing) and at
	# size.y - LIP_HEIGHT_PRESSED when sunk (2 px showing).
	# The face is the GradientTexture2D sampled through a 32-segment
	# rounded-rect polygon: UV (0,0)->(1,1) over the body rect makes
	# the texture's diagonal fill exactly the old (fx+fy)/2 gradient,
	# GPU-smooth, with sub-pixel corner arcs — no mesh, no facets.
	var sink_px := SINK_PX * _sink
	var body := Rect2(Vector2(0, sink_px), Vector2(rect.size.x, rect.size.y - LIP_HEIGHT))
	var pts := rounded_rect_points(body, radius, FACE_ARC_SEG)
	var uvs := PackedVector2Array()
	uvs.resize(pts.size())
	var white := PackedColorArray()
	white.resize(pts.size())
	for i in range(pts.size()):
		uvs[i] = (pts[i] - body.position) / body.size
		white[i] = Color.WHITE
	draw_polygon(pts, white, uvs, _grad_tex)
	# (4a) the frame edge (v101-home: `edge_color`, default the old
	# 18% white; the home tiles use a strong gold edge, the mode
	# buttons a faint gold one — see the property comment), native
	# StyleBoxFlat arcs instead of a coarse polyline.
	_border_sb.border_color = edge_color
	_border_sb.set_border_width_all(int(edge_width))
	_border_sb.set_corner_radius_all(int(radius))
	draw_style_box(_border_sb, body)
	# (4a2) v101-home: gold corner brackets — four L-shaped gold
	# strokes just inside the face corners, the reference home's
	# signature detail. Drawn over the face (under the label), so
	# they read on every palette colour.
	if corner_accent:
		var inset := CORNER_ACCENT_INSET
		var clen := CORNER_ACCENT_LEN
		var cc := CORNER_ACCENT_COLOR
		var cw := 3.5
		var x0 := body.position.x + inset
		var x1 := body.end.x - inset
		var y0 := body.position.y + inset
		var y1 := body.end.y - inset
		# Top-left, top-right, bottom-left, bottom-right.
		draw_polyline(PackedVector2Array([Vector2(x0, y0 + clen), Vector2(x0, y0), Vector2(x0 + clen, y0)]), cc, cw, true)
		draw_polyline(PackedVector2Array([Vector2(x1 - clen, y0), Vector2(x1, y0), Vector2(x1, y0 + clen)]), cc, cw, true)
		draw_polyline(PackedVector2Array([Vector2(x0, y1 - clen), Vector2(x0, y1), Vector2(x0 + clen, y1)]), cc, cw, true)
		draw_polyline(PackedVector2Array([Vector2(x1 - clen, y1), Vector2(x1, y1), Vector2(x1, y1 - clen)]), cc, cw, true)
	# (4b) white highlight along the top inside edge (v10.4: 45%,
	# 3 px — the reference buttons carry a broad bright gloss band
	# across the top, and the v4 25% / 2 px line read flat and dull
	# next to it; the stronger line + sheen below are what make the
	# buttons look raised and popping).
	var hx0 := radius * 0.8
	var hx1 := rect.size.x - radius * 0.8
	if hx1 > hx0:
		draw_line(Vector2(hx0, sink_px + 3.0), Vector2(hx1, sink_px + 3.0), Color(1, 1, 1, 0.45), 3.0)
	# (4c) diagonal white sheen, fading down-right (the gloss::after;
	# v10.4: 30% peak — the reference gloss is a wide soft band over
	# the top third, not a faint tint; the v4 16% peak was invisible
	# against the vivid palette).
	var sheen := PackedVector2Array([
		clamp_point_to_rounded_rect(body.position + Vector2(body.size.x * 0.06, body.size.y * 0.04), body, radius),
		clamp_point_to_rounded_rect(body.position + Vector2(body.size.x * 0.58, body.size.y * 0.02), body, radius),
		clamp_point_to_rounded_rect(body.position + Vector2(body.size.x * 0.30, body.size.y * 0.72), body, radius),
		clamp_point_to_rounded_rect(body.position + Vector2(body.size.x * 0.02, body.size.y * 0.55), body, radius),
	])
	draw_polygon(sheen, PackedColorArray([
		Color(1, 1, 1, 0.30), Color(1, 1, 1, 0.30),
		Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.0)]))
	# (4d) v10.4: broad top gloss band — the reference buttons carry
	# a wide soft white reflection across the whole top third, on top
	# of the diagonal sheen; without it the face reads flat even with
	# the strong highlight line. 20% peak so the vivid colours are
	# not washed out (ChatGPT's warning), fading to nothing a third
	# of the way down.
	var gh := body.size.y * 0.32
	var gloss := PackedVector2Array([
		clamp_point_to_rounded_rect(body.position, body, radius),
		clamp_point_to_rounded_rect(body.position + Vector2(body.size.x, 0), body, radius),
		clamp_point_to_rounded_rect(body.position + Vector2(body.size.x, gh), body, radius),
		clamp_point_to_rounded_rect(body.position + Vector2(0, gh), body, radius),
	])
	draw_polygon(gloss, PackedColorArray([
		Color(1, 1, 1, 0.20), Color(1, 1, 1, 0.20),
		Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.0)]))
	# (5) the label, drawn ONCE in Baloo 2 Bold with a real outline
	# (draw_string_outline) — the v10 triple-draw (shadow + label +
	# label again 1 px over "for a bolder look") read as doubled
	# letters on the phone, so it is gone. The outline gives the
	# contrast the old offset shadow was for: dark around light
	# labels, light around dark (gold-button) labels. Multi-line
	# text ("SOLO\nvs AI") is centred as a block, exactly as before.
	# v9-home: an optional sub_text renders below the main block,
	# smaller and gold/yellow (reference button style) — the block
	# (main + sub) is centred as one unit, so the main label sits
	# a touch high when a sub-label is present, exactly like the
	# reference.
	if text != "":
		var font: Font = DISPLAY_FONT
		var fsize := get_theme_font_size("font_size")
		var lines := text.split("\n")
		var line_h := font.get_height(fsize)
		var main_h := line_h * lines.size()
		# Longest main line: the text column width (the icon block
		# centres on this, so multi-line labels stay aligned).
		var longest_w := 0.0
		for line in lines:
			longest_w = maxf(longest_w, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x)
		# v9 theme: the sub-label sits below the main label as one
		# centred block — the block (main + gap + sub) is centred in
		# the body, so a button with a sub-label keeps its main label
		# visually centred with the sub underneath it.
		# Baseline trap (v9-home render): the sub-label's baseline is
		# block_top + main_h + gap + sub ascent — i.e. one gap below
		# the last main line's descenders. NOT y + sub ascent: y has
		# already advanced a full main line-height past the last
		# baseline, which would push the descriptor a whole main
		# ascent too low and clip it at the tile edge.
		var sub_fsize := 0
		var sub_h := 0.0
		var sub_gap := 0.0
		if sub_text != "":
			sub_fsize = _sub_font_size(fsize)
			sub_h = font.get_height(sub_fsize)
			sub_gap = 6.0
		var total_h := main_h + sub_gap + sub_h
		var block_top := sink_px + (body.size.y - total_h) * 0.5
		# v10.4 shop tabs: a Button `icon` is drawn left of the
		# label, tinted with the label colour (dark on a gold face,
		# white on a blue face), the (icon + gap + text) block
		# centred as one unit. Buttons without an icon draw
		# exactly as before.
		var text_x0 := (rect.size.x - longest_w) * 0.5
		if icon != null:
			var block_w := longest_w + ICON_SIZE + ICON_GAP
			text_x0 = (rect.size.x - block_w) * 0.5 + ICON_SIZE + ICON_GAP
			var icon_pos := Vector2((rect.size.x - block_w) * 0.5,
				block_top + main_h * 0.5 - ICON_SIZE * 0.5)
			draw_texture_rect(icon, Rect2(icon_pos, Vector2(ICON_SIZE, ICON_SIZE)), false, label)
		var y := block_top + font.get_ascent(fsize)
		var outline_px := maxi(2, int(roundf(float(fsize) / 12.0)))
		var outline_col := Color(0, 0, 0, 0.45) if label.get_luminance() > 0.5 else Color(1, 1, 1, 0.35)
		for line in lines:
			var w := font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x
			var x := text_x0 + (longest_w - w) * 0.5
			var pos := Vector2(x, y)
			draw_string_outline(font, pos, line, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fsize, outline_px, outline_col)
			draw_string(font, pos, line, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fsize, label)
			y += line_h
		if sub_text != "":
			# Gold/yellow sub-label, kept pale so it also reads on the
			# dark mode tiles — with a STRONG dark outline, which is
			# what makes it legible on the bright gold face too (a pale
			# yellow with a faint outline washed out on gold, seen on
			# the first render; a deep amber would vanish on dark teal).
			var sub_col := sub_color
			if disabled:
				sub_col = sub_col.lerp(Color(0.55, 0.55, 0.55), 0.5)
			elif _hover:
				sub_col = sub_col.lerp(Color.WHITE, 0.10)
			var sub_outline_px := maxi(3, int(roundf(float(sub_fsize) / 8.0)))
			var sub_outline_col := Color(0.10, 0.06, 0.02, 0.85)
			var sw := font.get_string_size(sub_text, HORIZONTAL_ALIGNMENT_LEFT, -1, sub_fsize).x
			var spos := Vector2((rect.size.x - sw) * 0.5,
				block_top + main_h + sub_gap + font.get_ascent(sub_fsize))
			draw_string_outline(font, spos, sub_text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, sub_fsize, sub_outline_px, sub_outline_col)
			draw_string(font, spos, sub_text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, sub_fsize, sub_col)

# ------------------------------------------------------------ pure helpers
# (unit-tested in tests/test_runner.gd — no drawing needed to check them.
# gradient_mesh() is no longer used by _draw() — the face is a textured
# polygon now — but it stays as a tested pure helper.)

## Diagonal gradient colour: t = 0 is the bright top-left, t = 1 the
## dark bottom-right. t is the average of the x and y fractions.
static func gradient_color_at(t: float, top: Color, bottom: Color) -> Color:
	return top.lerp(bottom, clampf(t, 0.0, 1.0))

## The lip is a darker shade of the tile's dark colour (the CSS mixes
## the lip colour toward deep navy; darkening 45% is the same idea).
static func lip_for(bottom: Color) -> Color:
	return bottom.darkened(0.45)

## Outline points of a rounded rect, clockwise from the top-left arc.
## `seg` points per corner arc.
static func rounded_rect_points(rect: Rect2, radius: float, seg: int = 6) -> PackedVector2Array:
	var r := minf(radius, minf(rect.size.x, rect.size.y) * 0.5)
	var out := PackedVector2Array()
	var centers := [
		rect.position + Vector2(r, r),
		rect.position + Vector2(rect.size.x - r, r),
		rect.position + Vector2(rect.size.x - r, rect.size.y - r),
		rect.position + Vector2(r, rect.size.y - r),
	]
	var starts := [PI, PI * 1.5, 0.0, PI * 0.5]
	for k in range(4):
		for i in range(seg + 1):
			var a: float = starts[k] + (PI * 0.5) * float(i) / float(seg)
			out.append(centers[k] + Vector2(cos(a), sin(a)) * r)
	return out

## Pull a point inside a rounded rect: points in a corner square but
## outside the corner arc are projected onto the arc; everything else
## passes through unchanged.
static func clamp_point_to_rounded_rect(p: Vector2, rect: Rect2, radius: float) -> Vector2:
	var r := minf(radius, minf(rect.size.x, rect.size.y) * 0.5)
	var q := Vector2(clampf(p.x, rect.position.x, rect.end.x), clampf(p.y, rect.position.y, rect.end.y))
	var centre := rect.get_center()
	var corners: Array[Vector2] = [
		rect.position + Vector2(r, r),
		rect.position + Vector2(rect.size.x - r, r),
		rect.position + Vector2(rect.size.x - r, rect.size.y - r),
		rect.position + Vector2(r, rect.size.y - r),
	]
	for c in corners:
		# Only the corner whose quadrant the point sits in can claim
		# it (same side of the centre on both axes). A point in the
		# middle band belongs to no corner and passes through.
		if signf(q.x - centre.x) != signf(c.x - centre.x):
			continue
		if signf(q.y - centre.y) != signf(c.y - centre.y):
			continue
		var d := q - c
		if d.length() > r:
			q = c + d.normalized() * r
	return q

## The diagonal-gradient mesh for a rounded rect: a cols x rows grid of
## quads, each vertex coloured by its diagonal position and clamped to
## the rounded shape. Returns {"tris": PackedVector2Array, "colors":
## PackedColorArray} — two triangles per quad, three vertices each.
## LEGACY: _draw() no longer builds the face from this mesh (v11
## textured-polygon face, above) — kept because tests/test_runner.gd
## asserts its geometry, and it is still a correct pure helper.
static func gradient_mesh(rect: Rect2, radius: float, top: Color, bottom: Color, cols: int = 8, rows: int = 8) -> Dictionary:
	var pts: Array = []
	var cols_arr: Array = []
	for j in range(rows + 1):
		for i in range(cols + 1):
			var fx := float(i) / float(cols)
			var fy := float(j) / float(rows)
			var p := Vector2(rect.position.x + rect.size.x * fx, rect.position.y + rect.size.y * fy)
			pts.append(clamp_point_to_rounded_rect(p, rect, radius))
			cols_arr.append(gradient_color_at((fx + fy) * 0.5, top, bottom))
	var tris := PackedVector2Array()
	var colors := PackedColorArray()
	for j in range(rows):
		for i in range(cols):
			var a: int = j * (cols + 1) + i
			var b: int = a + 1
			var c: int = a + cols + 1
			var d: int = c + 1
			for idx in [a, b, d, a, d, c]:
				tris.append(pts[idx])
				colors.append(cols_arr[idx])
	return {"tris": tris, "colors": colors}
