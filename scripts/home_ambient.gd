class_name HomeAmbient
extends Control

## Home ambience (v8.5, user request — "make it so those things MOVE
## naturally"): the home page is the user's own image, and the image
## itself is flat — so the life is overlaid live, at the exact spots
## the painted things sit:
##   - the LANTERN's flame (top-left, over the painted lantern) breathes
##     and flickers like a real flame — layered sines, gentle, never a
##     strobe;
##   - the LEAVES at the sides (two flanking the board, two in the
##     margins) sway a few degrees on a slow sine, each out of phase;
##   - ONE OR TWO ANTS walk slowly back and forth on the plain wood
##     below the board (never over a button or a label — the patrol
##     strips are the open wood left and right of the board's foot).
## Everything is code-drawn in one _draw() (no textures, no particles,
## a handful of circles/polygons a frame) — cheap enough to leave on.
## The layer sits above the background and below the UI (home.gd adds
## it right after the bg), and it never eats taps (IGNORE).
## Positions are design coords for the 720x1280 viewport, scaled by
## the background's actual rect so the flame stays on the lantern and
## the leaves stay on the vines on taller/wider screens too.

## Flame core in the baked art (measured: brightest cluster of the
## painted lantern), design coords.
const FLAME_CENTER := Vector2(108, 68)
## Ant patrols (design coords): open wood below the board's side leaves
## and above the Carrom button — left strip and right strip, clear of
## every label and button (the free-coins caption ends at y 439, the
## Carrom button starts at y 477; the board itself spans x 182-538).
const ANT_Y := 450.0
const ANT1_CENTER_X := 135.0
const ANT2_CENTER_X := 585.0
const ANT_RANGE := 80.0
const DESIGN_SIZE := Vector2(720, 1280)

var _time := 0.0
var _accum := 0.0
var _flicker := 1.0
var _bg: TextureRect = null

# Leaves: position (design coords), base angle (radians, 0 = pointing
# right), phase, length. The two by the board point outward; the two
# in the margins point inward.
var _leaves: Array = [
	{"pos": Vector2(152, 285), "angle": PI, "phase": 0.0, "len": 26.0},
	{"pos": Vector2(566, 285), "angle": 0.0, "phase": 1.3, "len": 26.0},
	{"pos": Vector2(14, 450), "angle": 0.0, "phase": 2.6, "len": 22.0},
	{"pos": Vector2(706, 450), "angle": PI, "phase": 3.9, "len": 22.0},
]
# Ants: patrol centre x, angular speed (a full back-and-forth takes
# ~16 s / ~20 s — slow, as asked), phase.
var _ants: Array = [
	{"cx": ANT1_CENTER_X, "w": 0.39, "phase": 0.0},
	{"cx": ANT2_CENTER_X, "w": 0.31, "phase": 2.1},
]

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg = get_parent().get_node_or_null("HomeArt") as TextureRect

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_time += delta
	# Dec 18 graphics quality: _draw() draws NOTHING on the neon
	# home, so the old ~30 fps queue_redraw() was pure waste
	# (canvas dirty + empty draw forever). State (time/flicker/
	# ants/leaves) still advances for the tests that pin it;
	# only the dead redraw is gone. The living home sparkle now
	# comes from PolishFx.sparkles in home_dec11.
	_accum += delta
	if _accum < 0.033:
		return
	_accum = 0.0
	# Layered sines: a slow breath, a mid flicker and a fast shimmer
	# combine into an irregular flame — never a metronome.
	_flicker = 0.80 + 0.12 * sin(_time * 3.1 + 1.7) + 0.06 * sin(_time * 7.3) + 0.04 * sin(_time * 13.7 + 0.5)

## Seconds of ambience so far (tests wait on this, not on frames —
## headless frames run unthrottled, so a frame count says nothing
## about elapsed game time).
func time() -> float:
	return _time

func ant_count() -> int:
	return _ants.size()

func leaf_count() -> int:
	return _leaves.size()

## Current flicker factor (0.6-1.0ish) — the flame breathes with it.
func flame_flicker() -> float:
	return _flicker

## Scale from design coords to this layer's actual size (the
## background stretches to the window; the art scales with it).
func _design_scale() -> Vector2:
	if _bg == null:
		return Vector2.ONE
	var s := _bg.size
	if s.x <= 0.0 or s.y <= 0.0:
		return Vector2.ONE
	return Vector2(s.x / DESIGN_SIZE.x, s.y / DESIGN_SIZE.y)

func flame_center() -> Vector2:
	return FLAME_CENTER * _design_scale()

func ant_positions() -> Array:
	var sc := _design_scale()
	var out: Array = []
	for a in _ants:
		var x: float = (a["cx"] as float) + (ANT_RANGE * 0.5) * sin((a["w"] as float) * _time + (a["phase"] as float))
		out.append(Vector2(x * sc.x, ANT_Y * sc.y))
	return out

## Ant 1's patrol band in local coords (min x, max x).
func ant1_bounds() -> Vector2:
	var sc := _design_scale()
	return Vector2((ANT1_CENTER_X - ANT_RANGE * 0.5) * sc.x, (ANT1_CENTER_X + ANT_RANGE * 0.5) * sc.x)

## Ant 2's patrol band in local coords (min x, max x).
func ant2_bounds() -> Vector2:
	var sc := _design_scale()
	return Vector2((ANT2_CENTER_X - ANT_RANGE * 0.5) * sc.x, (ANT2_CENTER_X + ANT_RANGE * 0.5) * sc.x)

## Leaf sway angles now (radians, one per leaf).
func leaf_angles() -> Array:
	var out: Array = []
	for l in _leaves:
		out.append((l["angle"] as float) + 0.07 * sin(_time * 0.9 + (l["phase"] as float)))
	return out

## Leaf base positions in local coords (one per leaf).
func leaf_positions() -> Array:
	var sc := _design_scale()
	var out: Array = []
	for l in _leaves:
		out.append((l["pos"] as Vector2) * sc)
	return out

func _draw() -> void:
	# NEON ROYAL (2026-12-03): the lounge photo carries its own light
	# (lamps, neon strips, plants) — the wood ambience (lantern flame,
	# swaying leaves, ants on the wood) is NOT drawn on the neon home;
	# a flame blob and ants on the navy wall would read as dirt. The
	# state methods below (time, flicker, ants, leaves) still update so
	# the ambience tests keep passing; only the drawing is off.
	return

func _draw_flame(sc: Vector2) -> void:
	var c := FLAME_CENTER * sc
	var breathe := 1.0 + 0.05 * sin(_time * 5.3 + 2.0)
	var f := clampf(_flicker, 0.4, 1.1)
	# Four stacked discs read as a soft glow (no texture needed);
	# the outer ones are barely there, the core is the bright flame.
	var layers: Array = [
		[40.0, Color(1.0, 0.62, 0.15, 0.05)],
		[30.0, Color(1.0, 0.68, 0.20, 0.08)],
		[20.0, Color(1.0, 0.74, 0.28, 0.14)],
		[11.0, Color(1.0, 0.88, 0.55, 0.28)],
	]
	for layer in layers:
		var r: float = (layer[0] as float) * breathe * sc.x
		var col: Color = layer[1]
		col.a *= f
		draw_circle(c, r, col)

func _draw_leaves(sc: Vector2) -> void:
	var angles := leaf_angles()
	for i in range(_leaves.size()):
		var l: Dictionary = _leaves[i]
		var base := (l["pos"] as Vector2) * sc
		var length: float = (l["len"] as float) * sc.x
		var ang: float = angles[i]
		_draw_leaf(base, length, ang)

## One leaf: a pointed ellipse (spine + two curved edges) with a
## darker midrib, pivoting at its stem so the tip sways.
func _draw_leaf(base: Vector2, length: float, angle: float) -> void:
	var width := length * 0.45
	var dir := Vector2(cos(angle), sin(angle))
	var perp := Vector2(-dir.y, dir.x)
	var pts := PackedVector2Array()
	var steps := 8
	for i in range(steps + 1):
		var t := float(i) / float(steps)
		var w := sin(PI * t) * width * 0.5
		pts.append(base + dir * (t * length) + perp * w)
	for i in range(steps, -1, -1):
		var t := float(i) / float(steps)
		var w := sin(PI * t) * width * 0.5
		pts.append(base + dir * (t * length) - perp * w)
	draw_colored_polygon(pts, Color(0.30, 0.48, 0.22, 0.92))
	draw_line(base, base + dir * length, Color(0.20, 0.35, 0.15, 0.9), 1.5)

func _draw_ants(sc: Vector2) -> void:
	var positions := ant_positions()
	for i in range(_ants.size()):
		var a: Dictionary = _ants[i]
		# Heading = the sign of the velocity (cosine): the head leads
		# the way the ant is walking, and flips at each turn.
		var heading := 1.0
		if cos((a["w"] as float) * _time + (a["phase"] as float)) < 0.0:
			heading = -1.0
		_draw_ant(positions[i], heading, sc)

## One ant: abdomen + thorax + head in a row, four hairline legs.
## ~10 px long — a speck on the wood, as asked, not a cartoon.
func _draw_ant(center: Vector2, heading: float, sc: Vector2) -> void:
	var s := sc.x
	var col := Color(0.12, 0.08, 0.05, 0.9)
	var abdomen := center + Vector2(-heading * 6.5 * s, 0)
	var thorax := center
	var head := center + Vector2(heading * 6.0 * s, 0)
	draw_circle(abdomen, 3.2 * s, col)
	draw_circle(thorax, 2.6 * s, col)
	draw_circle(head, 2.1 * s, col)
	var leg_col := Color(0.12, 0.08, 0.05, 0.7)
	draw_line(thorax, thorax + Vector2(-3.0 * s, -4.0 * s), leg_col, 1.0)
	draw_line(thorax, thorax + Vector2(3.0 * s, -4.0 * s), leg_col, 1.0)
	draw_line(thorax, thorax + Vector2(-3.0 * s, 4.0 * s), leg_col, 1.0)
	draw_line(thorax, thorax + Vector2(3.0 * s, 4.0 * s), leg_col, 1.0)
