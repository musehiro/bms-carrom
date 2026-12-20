class_name HomeLogoBoard
extends Control

## Small code-drawn carrom board for the home screen logo (v7, user
## request — the 'BMS CARROM' name sat in empty space). The board sits
## BEHIND the PlayLogo (home.gd adds this first, the logo second), so
## the crown + BMS + ribbon read on top of it. Our own art, drawn here
## in code — nothing copied from any other game's APK.
## Same style and proportions as the match board (BoardView._draw_static):
## rosewood frame, honey-beech surface, centre circles, ICF base lanes
## with 8 base circles, diagonal lines, 4 pockets with red rims. It
## always uses the "classic" board palette (ShopData) — it is a logo,
## not the player's equipped board, so it never changes colour.
## Drawn in a 680-unit local space (the match board's full size incl.
## frame) scaled to fit this control; the board itself is the square
## min(size.x, size.y), centred. Never eats taps.

## Local coord space: the match board is 680 units square (612 surface
## + 2x34 frame), centre (340, 340).
const BOARD_UNITS := 680.0
const BOARD_CENTER := Vector2(340, 340)
const SURFACE_HALF := 306.0
const FRAME := 34.0
const POCKET_R := 23.0 # Dec 19 ICF ratio, same as CarromPhysics
const POCKET_OFF := 282.0 # 306 - 24, same as CarromPhysics
const CENTRE_OUTER_R := 70.0
const CENTRE_RING_R := 62.0
const CENTRE_INNER_R := 54.0
const CENTRE_SPOT_R := 13.0
const BASE_O1 := 222.0 # outer base line: 306 - 84 (ICF, BoardView)
const BASE_O2 := 195.7 # inner base line: o1 - 26.3
const BASE_OC := 208.85 # lane centreline
const BASE_END_OFF := 182.7 # base-circle centre along the lane
const BASE_HALF_LEN := 194.0
const BASE_CIRCLE_R := 13.0

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

## The classic board palette, shared with the match board.
static func palette() -> Dictionary:
	return ShopData.board_by_id("classic")

## The square rect the board occupies inside a control of `rect_size`.
static func board_rect_for(rect_size: Vector2) -> Rect2:
	var side := minf(rect_size.x, rect_size.y)
	return Rect2((rect_size - Vector2(side, side)) * 0.5, Vector2(side, side))

## This control's board rect (square, centred).
func board_rect() -> Rect2:
	return board_rect_for(size)

## The 4 pocket centres, in control coords, for a control of `rect_size`.
static func pocket_centers_for(rect_size: Vector2) -> Array:
	var rect := board_rect_for(rect_size)
	var k := rect.size.x / BOARD_UNITS
	var c := rect.get_center()
	var o := POCKET_OFF * k
	return [
		c + Vector2(-o, -o), c + Vector2(o, -o),
		c + Vector2(-o, o), c + Vector2(o, o),
	]

## The 8 base-circle centres, in control coords, for a control of
## `rect_size` — same ICF layout as BoardView.base_circle_centers:
## 2 per corner, centred on each lane's centreline.
static func base_circle_centers_for(rect_size: Vector2) -> Array:
	var rect := board_rect_for(rect_size)
	var k := rect.size.x / BOARD_UNITS
	var c := rect.get_center()
	var out: Array = []
	for side in range(4):
		var rot: float = [0.0, PI, PI / 2.0, -PI / 2.0][side]
		var xform := Transform2D(rot, c)
		for px in [-BASE_END_OFF * k, BASE_END_OFF * k]:
			out.append(xform * Vector2(px, BASE_OC * k))
	return out

func _draw() -> void:
	var side := minf(size.x, size.y)
	if side <= 0.0:
		return
	var k := side / BOARD_UNITS
	var origin := size * 0.5 - BOARD_CENTER * k
	draw_set_transform(origin, 0.0, Vector2(k, k))
	_draw_board()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

## The whole board in 680-unit local coords, centre (340, 340) —
## mirrors BoardView._draw_static (same frame, surface, centre,
## base lanes, diagonals, pockets), minus the wood grain (invisible
## at this size) and the animated pocket glow (the logo never moves).
func _draw_board() -> void:
	var pal: Dictionary = palette()
	var c := BOARD_CENTER
	var half := SURFACE_HALF
	var frame := FRAME
	var surf: Color = pal["surface"]
	var surf2: Color = pal["surface2"]
	var frame_c: Color = pal["frame"]
	var line_c: Color = pal["line"]
	var accent: Color = pal["accent"]
	# Frame (rosewood) with a soft drop shadow under the whole board.
	var frame_rect := Rect2(c - Vector2(half + frame, half + frame), Vector2(2.0 * (half + frame), 2.0 * (half + frame)))
	var shadow_far := frame_rect.grow(16.0)
	shadow_far.position += Vector2(7, 10)
	draw_rect(shadow_far, Color(0, 0, 0, 0.16))
	var shadow_near := frame_rect.grow(8.0)
	shadow_near.position += Vector2(5, 7)
	draw_rect(shadow_near, Color(0, 0, 0, 0.30))
	draw_rect(frame_rect, frame_c)
	# Polished rosewood: a warm lighter band toward the inner edge.
	var inner_band := Rect2(frame_rect.position + Vector2(6, 6), frame_rect.size - Vector2(12, 12))
	draw_rect(inner_band, Color(frame_c.r * 1.25, frame_c.g * 1.22, frame_c.b * 1.18, 0.55))
	# Crisp highlight/shadow pair on the frame edge (light top-left,
	# shadow bottom-right) + the strong gold inner trim.
	var tl := frame_rect.position
	var tr := frame_rect.position + Vector2(frame_rect.size.x, 0)
	var br := frame_rect.position + frame_rect.size
	var bl := frame_rect.position + Vector2(0, frame_rect.size.y)
	draw_line(tl, tr, Color(1.0, 0.88, 0.62, 0.55), 2.0, true)
	draw_line(tl, bl, Color(1.0, 0.88, 0.62, 0.55), 2.0, true)
	draw_line(tr, br, Color(0, 0, 0, 0.35), 2.0, true)
	draw_line(bl, br, Color(0, 0, 0, 0.35), 2.0, true)
	draw_rect(frame_rect, Color(0.45, 0.28, 0.08, 0.65), false, 5.5)
	draw_rect(frame_rect, Color(0.95, 0.78, 0.32), false, 4.0)
	# Playing surface: honey beech, 6 vertical planks alternating tone.
	var surf_rect := Rect2(c - Vector2(half, half), Vector2(2.0 * half, 2.0 * half))
	draw_rect(surf_rect, surf)
	var tones := [1.0, 0.90, 1.08, 0.94, 1.06, 0.88]
	for i in range(6):
		var x0 := c.x - half + float(i) * (2.0 * half / 6.0)
		var base_col: Color = surf2 if i % 2 == 0 else surf
		var t: float = tones[i]
		draw_rect(Rect2(x0, c.y - half, 2.0 * half / 6.0, 2.0 * half), Color(base_col.r * t, base_col.g * t, base_col.b * t))
		if i > 0:
			draw_line(Vector2(x0, c.y - half), Vector2(x0, c.y + half), Color(0, 0, 0, 0.14), 1.5, true)
	# Warm centre glow (faint, even) + one broad diagonal sheen band.
	draw_circle(c, 300.0, Color(1.0, 0.88, 0.62, 0.02), true, -1.0, true)
	draw_circle(c, 210.0, Color(1.0, 0.88, 0.62, 0.02), true, -1.0, true)
	draw_circle(c, 120.0, Color(1.0, 0.88, 0.62, 0.02), true, -1.0, true)
	var sheen := PackedVector2Array([
		Vector2(c.x - half + 60.0, c.y - half), Vector2(c.x + half, c.y - half),
		Vector2(c.x + half - 60.0, c.y + half), Vector2(c.x - half, c.y + half)])
	draw_colored_polygon(sheen, Color(1, 1, 1, 0.012))
	# Surface border shadow + thin gold inner line.
	draw_rect(surf_rect, Color(0, 0, 0, 0.10), false, 3.0)
	draw_rect(surf_rect.grow(3.0), Color(0.85, 0.68, 0.25, 0.8), false, 1.5)
	# Centre: two concentric circles with the red ring between them +
	# a solid red centre spot.
	draw_arc(c, CENTRE_OUTER_R, 0, TAU, 64, accent, 3.0, true)
	draw_arc(c, CENTRE_RING_R, 0, TAU, 64, Color(accent, 0.45), 14.0, true)
	draw_arc(c, CENTRE_INNER_R, 0, TAU, 64, accent, 3.0, true)
	draw_circle(c, CENTRE_SPOT_R, accent, true, -1.0, true)
	draw_arc(c, CENTRE_SPOT_R, 0, TAU, 32, Color(0.95, 0.93, 0.88, 0.9), 2.0, true)
	# Base lines + base circles + diagonal arrows (all four sides).
	for side in range(4):
		_draw_side_markings(c, line_c, accent, side)
	# Thin diagonal lines from the centre toward each pocket.
	var pockets := pocket_centers_for(Vector2(BOARD_UNITS, BOARD_UNITS))
	for pi in range(pockets.size()):
		var pp: Vector2 = pockets[pi]
		var pdir := (pp - c).normalized()
		draw_line(c + pdir * 78.0, pp - pdir * 36.0, Color(line_c, 0.8), 2.5, true)
	# Pockets: glossy near-black with a thin red rim + highlight.
	for i in range(pockets.size()):
		var p: Vector2 = pockets[i]
		draw_circle(p, POCKET_R + 4.0, Color(0, 0, 0, 0.45), true, -1.0, true)
		draw_circle(p, POCKET_R, Color(0.02, 0.02, 0.02), true, -1.0, true)
		draw_circle(p, POCKET_R - 6.0, Color(0, 0, 0, 0.65), true, -1.0, true)
		draw_arc(p, POCKET_R + 3.5, 0, TAU, 28, Color(0, 0, 0, 0.5), 1.5, true)
		draw_arc(p, POCKET_R + 2.0, 0, TAU, 28, Color(0.85, 0.16, 0.14, 0.95), 2.5, true)
		draw_arc(p, POCKET_R - 2.0, 0, TAU, 24, Color(0.5, 0.4, 0.2, 0.6), 2.0, true)
		draw_arc(p, POCKET_R - 1.0, PI * 1.2, PI * 1.8, 16, Color(1, 1, 1, 0.8), 3.0, true)
		draw_circle(p + Vector2(-6, -7), 3.5, Color(1, 1, 1, 0.9), true, -1.0, true)

func _draw_side_markings(c: Vector2, line_c: Color, accent: Color, side: int) -> void:
	# side: 0 bottom, 1 top, 2 left, 3 right — same ICF geometry as
	# BoardView._draw_side_markings, in 680-unit local coords.
	var len2 := BASE_HALF_LEN
	var o1 := BASE_O1
	var o2 := BASE_O2
	var oc := BASE_OC
	var end_off := BASE_END_OFF
	var rot: float = [0.0, PI, PI / 2.0, -PI / 2.0][side]
	var xform := Transform2D(rot, c)
	var p1a: Vector2 = xform * Vector2(-len2, o1)
	var p1b: Vector2 = xform * Vector2(len2, o1)
	var p2a: Vector2 = xform * Vector2(-len2, o2)
	var p2b: Vector2 = xform * Vector2(len2, o2)
	draw_line(p1a, p1b, Color(0.35, 0.18, 0.10, 0.22), 6.0, true)
	draw_line(p1a, p1b, line_c, 3.5, true)
	draw_line(p2a, p2b, Color(0.35, 0.18, 0.10, 0.22), 6.0, true)
	draw_line(p2a, p2b, line_c, 3.5, true)
	for px in [-end_off, end_off]:
		var p: Vector2 = xform * Vector2(px, oc)
		draw_circle(p, BASE_CIRCLE_R, accent, true, -1.0, true)
		draw_arc(p, BASE_CIRCLE_R + 1.0, 0, TAU, 24, Color(0.45, 0.08, 0.08, 0.6), 1.5, true)
		draw_arc(p, BASE_CIRCLE_R, 0, TAU, 24, Color(0.96, 0.94, 0.88, 0.95), 2.5, true)
	# Diagonal arrow from this side's base circle toward the NEAREST
	# pocket (one per corner): side 0 -> BL, 1 -> TR, 2 -> TL, 3 -> BR.
	var pockets := pocket_centers_for(Vector2(BOARD_UNITS, BOARD_UNITS))
	var target: Vector2 = pockets[2] if side == 0 else (pockets[1] if side == 1 else (pockets[0] if side == 2 else pockets[3]))
	var base_c: Vector2 = xform * Vector2(-end_off, oc)
	var dir := (target - base_c).normalized()
	var start := base_c + dir * 16.0
	var arrow_len := base_c.distance_to(target) - 40.0
	var end := start + dir * arrow_len
	draw_line(start, end, Color(0.35, 0.18, 0.10, 0.22), 7.0, true)
	draw_line(start, end, accent, 5.0, true)
	draw_line(end, end - dir.rotated(0.5) * 18.0, accent, 5.0, true)
	draw_line(end, end - dir.rotated(-0.5) * 18.0, accent, 5.0, true)
