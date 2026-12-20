class_name HomeMiniBoard
extends Control

## v101-home: the small tilted board illustration on the right of
## each hero mode button — the reference home's signature detail
## (a mini board leaning on the button's right end). Code-drawn,
## our own board geometry (same family as HomeLogoBoard / the match
## board — wooden rounded square, dark frame, 4 black pockets,
## centre circle + red dot, pucks per variant):
##   "discpool"  — 4 small pucks + one big red + one big green piece
##   "carrom"    — 8 pucks in a ring around the red queen
##   "freestyle" — two numbered tiles (green 8, red 2) + 2 pucks
## The whole board is tilted `tilt_deg` (default -12). The pure
## helpers (pocket_centers / puck_layout) are unit-tested; _draw
## consumes them. No image assets, no copied art.
## mouse_filter is IGNORE so taps pass to the parent button.

const DISPLAY_FONT = preload("res://art/royal/Cinzel-Bold.ttf")

const WOOD_FACE := Color(0.88, 0.70, 0.44)
const WOOD_FRAME := Color(0.42, 0.26, 0.11)
const WOOD_LINE := Color(0.55, 0.35, 0.16)
const POCKET := Color(0.05, 0.04, 0.03)
const QUEEN_RED := Color(0.85, 0.12, 0.15)
const PUCK_WHITE := Color(0.96, 0.94, 0.88)
const PUCK_BLACK := Color(0.12, 0.11, 0.10)
const PIECE_RED := Color(0.90, 0.20, 0.18)
const PIECE_GREEN := Color(0.15, 0.65, 0.25)

var variant: String = "discpool":
	set(v):
		variant = v
		queue_redraw()
var tilt_deg := -12.0:
	set(v):
		tilt_deg = v
		queue_redraw()

var _rr_sb: StyleBoxFlat = null

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _ready() -> void:
	_rr_sb = StyleBoxFlat.new()
	_rr_sb.draw_center = true
	_rr_sb.set_border_width_all(0)
	resized.connect(queue_redraw)

func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAW and _rr_sb == null:
		_rr_sb = StyleBoxFlat.new()
		_rr_sb.draw_center = true
		_rr_sb.set_border_width_all(0)

## The board is a square of this side for a control of `size`
## (4% margin so the tilted corners stay inside the control).
static func board_side_for(control_size: Vector2) -> float:
	return minf(control_size.x, control_size.y) * 0.96

## Pocket centres in board-local coords (origin = board centre,
## units = px at the given side): the four corners, inset 15%.
static func pocket_centers(side: float) -> Array:
	var d := side * 0.35
	return [
		Vector2(-d, -d), Vector2(d, -d),
		Vector2(-d, d), Vector2(d, d),
	]

## Pucks / pieces for a variant, in board-local coords (origin =
## board centre, units = px at the given side). Each entry:
## {"pos": Vector2, "r": float, "color": Color, "label": String}
## (label "" = plain puck; otherwise a numbered tile).
static func puck_layout(variant_name: String, side: float) -> Array:
	var u := side # unit scale
	match variant_name:
		"carrom":
			var ring: Array = []
			var rr := u * 0.16
			for k in range(8):
				var a := TAU * float(k) / 8.0 - PI * 0.5
				ring.append({"pos": Vector2(cos(a), sin(a)) * rr,
					"r": u * 0.045,
					"color": PUCK_WHITE if k % 2 == 0 else PUCK_BLACK,
					"label": ""})
			ring.append({"pos": Vector2.ZERO, "r": u * 0.05,
				"color": QUEEN_RED, "label": ""})
			return ring
		"freestyle":
			return [
				{"pos": Vector2(-u * 0.14, -u * 0.12), "r": u * 0.085,
					"color": PIECE_GREEN, "label": "8"},
				{"pos": Vector2(u * 0.16, -u * 0.10), "r": u * 0.085,
					"color": PIECE_RED, "label": "2"},
				{"pos": Vector2(-u * 0.10, u * 0.16), "r": u * 0.05,
					"color": PUCK_WHITE, "label": ""},
				{"pos": Vector2(u * 0.12, u * 0.15), "r": u * 0.05,
					"color": PUCK_BLACK, "label": ""},
			]
		_: # "discpool" (default)
			return [
				{"pos": Vector2(-u * 0.18, -u * 0.14), "r": u * 0.05,
					"color": PUCK_WHITE, "label": ""},
				{"pos": Vector2(u * 0.05, -u * 0.20), "r": u * 0.05,
					"color": PUCK_BLACK, "label": ""},
				{"pos": Vector2(-u * 0.05, u * 0.10), "r": u * 0.05,
					"color": PUCK_WHITE, "label": ""},
				{"pos": Vector2(u * 0.18, u * 0.12), "r": u * 0.05,
					"color": PUCK_BLACK, "label": ""},
				{"pos": Vector2(u * 0.16, -u * 0.05), "r": u * 0.085,
					"color": PIECE_RED, "label": ""},
				{"pos": Vector2(-u * 0.16, u * 0.02), "r": u * 0.085,
					"color": PIECE_GREEN, "label": ""},
			]

func _rr(rect: Rect2, radius: float, col: Color) -> void:
	_rr_sb.bg_color = col
	_rr_sb.set_corner_radius_all(int(radius))
	draw_style_box(_rr_sb, rect)

func _draw() -> void:
	if _rr_sb == null:
		_rr_sb = StyleBoxFlat.new()
		_rr_sb.draw_center = true
		_rr_sb.set_border_width_all(0)
	var side := board_side_for(size)
	if side < 8.0:
		return
	var half := side * 0.5
	var centre := size * 0.5
	# Tilt the whole board around its centre; everything below is
	# drawn in board-local coords (origin = centre).
	draw_set_transform(centre, deg_to_rad(tilt_deg), Vector2.ONE)
	# Dark frame, then the wooden face.
	_rr(Rect2(-half - 5, -half - 5, side + 10, side + 10), 12.0, WOOD_FRAME)
	_rr(Rect2(-half, -half, side, side), 9.0, WOOD_FACE)
	# Centre circle + red dot.
	draw_arc(Vector2.ZERO, side * 0.20, 0.0, TAU, 32, WOOD_LINE, 2.0, true)
	draw_circle(Vector2.ZERO, side * 0.045, QUEEN_RED)
	# Corner pockets (black, with a gloss dot).
	for p in pocket_centers(side):
		draw_circle(p, side * 0.065, POCKET)
		draw_circle(p + Vector2(-side * 0.02, -side * 0.02), side * 0.018, Color(1, 1, 1, 0.55))
	# Pucks / pieces.
	for entry in puck_layout(variant, side):
		var pos: Vector2 = entry["pos"]
		var r: float = entry["r"]
		var col: Color = entry["color"]
		var label: String = String(entry.get("label", ""))
		if label != "":
			_rr(Rect2(pos - Vector2(r, r), Vector2(r * 2.0, r * 2.0)), r * 0.3, col)
			var fs := int(r * 1.15)
			var tw := DISPLAY_FONT.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			draw_string_outline(DISPLAY_FONT, pos + Vector2(-tw * 0.5, DISPLAY_FONT.get_ascent(fs) * 0.5),
				label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, maxi(2, fs / 6), Color(0.14, 0.04, 0.01, 0.92))
			draw_string(DISPLAY_FONT, pos + Vector2(-tw * 0.5, DISPLAY_FONT.get_ascent(fs) * 0.5),
				label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, Color.WHITE)
		else:
			draw_circle(pos, r, col)
			draw_circle(pos + Vector2(-r * 0.3, -r * 0.3), r * 0.28, Color(1, 1, 1, 0.6))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
