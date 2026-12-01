class_name GoldCheckPointLegend
extends Control

## Point legend row for the board screen (Carrom Gold look-study, round 3).
##
## Their board shows a legend row above the board before the first shot —
## red coin 50 / white coin 20 / black coin 10 (mini piece icons Ø ~40,
## numbers ~36 px, row ~330 px wide) — so the player learns the scoring
## without opening rules. Our scoring is different (MatchPoints: 10 pts
## per own coin, +25 for a covered queen, +50 win bonus), so the legend
## shows OUR values, never theirs: white 10 / black 10 / queen +25.
## There is no X/160 target in our game (we win by clearing pieces +
## queen, not first-to-160), so no target number is shown — the legend
## is the per-piece points only.
##
## Values are read from MatchPoints (the single source of truth), never
## hard-coded numbers that could drift from the scoring code. The parent
## (MatchScreen, see goldcheck-patches.md P1) creates this row, sizes it
## 360x48, and places it in the free band between the timer bar and the
## board top; it shows in online matches only (solo/tour pay no points).
## Mini pieces use our own single-colour shading (flat face + gloss +
## bottom shadow, same as board_view) — no second-colour rim/ring.

const LEGEND_W := 360.0
const LEGEND_H := 48.0
const COIN_R := 17.0
const NUM_FONT := 30

const WHITE_FACE := Color(0.97, 0.96, 0.93)
const BLACK_FACE := Color(0.08, 0.08, 0.10)
const QUEEN_FACE := Color(0.85, 0.10, 0.12)

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(LEGEND_W, LEGEND_H)
	size = Vector2(LEGEND_W, LEGEND_H)

## The data the row renders — the testable seam. Values come from
## MatchPoints so the legend can never disagree with scoring.
static func legend_items() -> Array:
	return [
		{"kind": "white", "points": MatchPoints.COIN_POINTS, "label": str(MatchPoints.COIN_POINTS)},
		{"kind": "black", "points": MatchPoints.COIN_POINTS, "label": str(MatchPoints.COIN_POINTS)},
		{"kind": "queen", "points": MatchPoints.QUEEN_BONUS, "label": "+" + str(MatchPoints.QUEEN_BONUS)},
	]

static func points_text(kind: String) -> String:
	for item in legend_items():
		if str(item["kind"]) == kind:
			return str(item["label"])
	return ""

static func face_color(kind: String) -> Color:
	match kind:
		"white":
			return WHITE_FACE
		"black":
			return BLACK_FACE
		"queen":
			return QUEEN_FACE
	return WHITE_FACE

func _draw() -> void:
	var items := legend_items()
	var group_w := LEGEND_W / 3.0
	for i in range(items.size()):
		var item: Dictionary = items[i]
		var cx := group_w * (float(i) + 0.5)
		var cy := LEGEND_H * 0.5
		var kind := str(item["kind"])
		var base: Color = face_color(kind)
		# Mini piece: one solid colour, same-colour shading only.
		draw_circle(Vector2(cx - 28.0, cy), COIN_R, base)
		draw_circle(Vector2(cx - 28.0 - COIN_R * 0.22, cy - COIN_R * 0.25), COIN_R * 0.30, Color(base.lightened(0.25), 0.5))
		draw_arc(Vector2(cx - 28.0, cy), COIN_R - 3.0, PI * 0.15, PI * 0.85, 12, Color(base.darkened(0.25), 0.45), 2.0)
		var font := ThemeDB.fallback_font
		var txt := str(item["label"])
		var ts := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, NUM_FONT)
		draw_string(font, Vector2(cx + 2.0, cy + ts.y * 0.35), txt,
			HORIZONTAL_ALIGNMENT_LEFT, -1.0, NUM_FONT, UiKit.TEXT)
