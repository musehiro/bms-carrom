class_name VsPairingScreen
extends Control

## VS pairing screen (2026-11-28) — the random-match flow, replacing the
## FINDING OPPONENT popup + its 15 s bot fallback entirely.
##
## Flow (from the earlier frame-by-frame study — recreated with OUR
## OWN original art/code in our premium wooden/gold style; nothing of
## theirs is copied: no green felt, no SYDNEY banner, no faces):
##   SEARCHING — own card left, gold VS centre, opponent slot right
##     cycling our own grey placeholder silhouette ~1.2 s (slot-machine
##     style). Only control: a big labelled BACK button, bottom-left
##     (cancels the search). No timer, no seconds counter, no stake
##     shown yet, no bot offer.
##   FOUND — on Net.match_found: the right slot snaps to the real
##     opponent (name + level); both cards hold still ~0.3 s. No
##     "found!" text, no accept button. The BACK button STAYS visible
##     through FOUND and the coin-drop (BURST/RAIN/PILE) until the
##     board opens: cancelling after the match is found must still
##     escape cleanly (2026-12-01: the button used to hide here and
##     the player had to force-kill the app + log in again).
##   BURST (~1.4 s) — ~20 gold coins (our own code-drawn coin art)
##     erupt from BOTH avatar frames, outward/upward, spinning, plus
##     gold sparkles; the pooled-total label fades in at bottom centre.
##   RAIN (~1.0 s) — coins converge into a centre column falling to
##     bottom centre; on landing a horizontal glow flash + upward light
##     rays, forming a static pile (~9 coins).
##   PILE (~0.4 s hold) — static pile + total; Main hard-cuts to the
##     board when Net.matched fires (mesh up). If the mesh fails,
##     Main closes this screen with a toast instead — no silent stall.
## 4P random: same screen with 4 cards — our team (me + partner) on
## the left, their team on the right; the pot is the sum of all four
## stakes.
##
## The screen is a pure state machine driven by _process(delta), so
## headless tests can drive it deterministically by calling _process
## with fixed deltas. Main owns the Net wiring (match_found ->
## show_found, matched -> cut to board, queue_failed -> close+toast).

signal back_pressed
## v9 theme (2v2): an empty partner slot's Invite button was tapped —
## Main wires this to the friend search/invite box opener, so the
## button is never dead. `seat` is the empty seat (my team's partner).
signal invite_slot_chosen(seat: int)

## v10 launch: our brand helper (preload, no class_name — no
## --import refresh needed).
const BmsBrand := preload("res://scripts/bms_brand.gd")

enum State { SEARCHING, FOUND, BURST, RAIN, PILE }

const SLOT_SCROLL_S := 0.7 # one slot face scrolls past every ~0.7 s (measured, round 3)
const SPARKLE_PERIOD_S := 2.1 # VS sparkle flash every ~2.1 s (measured, round 3)
const SPARKLE_FLASH_S := 0.3 # flash length within the period
const FOUND_HOLD_S := 0.3 # both cards hold still after the reveal
const BURST_S := 1.4 # Phase A: coins erupt from both cards
const RAIN_S := 1.0 # Phase B: coins rain into the pile
const PILE_HOLD_S := 0.4 # pot at rest before the board cut
const BURST_COINS := 20 # ~20 coins at peak spread (study: 15-25)
const PILE_COINS := 9 # static pile: two low stacks + loose coins

## Our own table/arena names for the stake bands (study item 1: our
## identity, not their "SYDNEY"). Band 0 <250, 1 <1000, 2 >=1000.
const TABLE_NAMES := ["BRONZE TABLE", "SILVER TABLE", "GOLD TABLE"]

var state: int = State.SEARCHING
var state_t := 0.0 # seconds in the current state
var debug_frozen := false # screenshot mode only: freeze the state machine
var placeholder_index := 0 # which grey placeholder is showing
var pot_total := 0 # pooled stakes (sum of all players' stakes)
var player_count := 2
var game_mode := "classic" # v10 Disc Pool: "classic" | "discpool" — shown in the mode label + tip line
var my_name := "Player"
var my_level := 1
var my_seat := 0
var table_name := TABLE_NAMES[1]
# v10-tourpass: a World Tour stage name for the badge ("" = the table
# name, as before). Set by Main before the board opens for a staged
# tour match; set_stage_name updates the badge live if built.
var stage_name := ""
var _stage_badge: StageBadge = null

## v10-tourpass: show a stage name on the VS badge instead of the
## table name. Safe before or after _ready() — the badge is updated
## when it exists, and _build() reads stage_name when it builds.
func set_stage_name(p_stage_name: String) -> void:
	stage_name = p_stage_name
	if _stage_badge != null:
		_stage_badge.set_stage_name(p_stage_name)

var _slot_phase := 0.0 # 0..1 scroll phase of the opponent slot (round 3)
var _built := false
var _left_cards: Array = [] # AvatarView, seat-ordered (my team)
var _right_cards: Array = [] # AvatarView, seat-ordered (their team)
var _left_team_header: Label = null # v10.1 look pass: "YOUR TEAM" (4p only)
var _right_team_header: Label = null # v10.1 look pass: "OPPONENTS" (4p only)
var _my_team_seats: Array = []
var _opp_team_seats: Array = []
var _pot_label: Label = null
var _colour_label: Label = null # v8.4: "You break — YOU ARE WHITE"
	# / "<name> breaks — YOU ARE BLACK", set in show_found
var _back_button: Button = null
var _vs_label: Label = null
var _sparkle_label: Label = null
var _coin_layer: CoinLayer = null
var _row: HBoxContainer = null
var _tip_label: Label = null # v9 theme: tip line at the bottom
var _sub_label: Label = null # v10-tourpass: "RANDOM MATCH" line under the badge
# v10-tourpass: the line under the badge ("RANDOM MATCH" for random
# matchmaking; a staged tour match says "WORLD TOUR").
var vs_subtitle := "RANDOM MATCH"

## v10-tourpass: change the line under the badge. Safe before or
## after _ready() — the label is updated when it exists, and _build()
## reads vs_subtitle when it builds.
func set_subtitle(text: String) -> void:
	vs_subtitle = text
	if _sub_label != null:
		_sub_label.text = text
var _mode_label: Label = null # v9 theme: "1 VS 1" / "2 VS 2 — DOUBLES"
var invite_slots := false # v9 theme: 2v2 Invite buttons on empty partner slots

## v9 theme — our own tips for the VS screen bottom line (own wording).
const VS_TIPS := [
	"Tip: Win matches to win chests",
	"Tip: Cover the queen on the very next shot",
	"Tip: Drag the striker along the baseline to aim",
]

## v10 Disc Pool: the tip for a Disc Pool search — the whole rule in
## one line, own wording, no queen mention (there is no queen).
const DISCPOOL_TIP := "Tip: Pot all your pucks to win the match"

## v10 Disc Pool: set the game mode and refresh the labels. Safe to
## call before or after add_child; the labels refresh when built.
func set_game_mode(p_game_mode: String) -> void:
	game_mode = "discpool" if p_game_mode == "discpool" else "classic"
	_refresh_mode_labels()

## v10 Disc Pool: mode label + tip line for the current game mode.
## Classic keeps the v9 text ("1 VS 1" / "2 VS 2 — DOUBLES"); Disc
## Pool names the mode ("DISC POOL — 1 VS 1" / "DISC POOL — 2 VS 2")
## and teaches its rule instead of the queen tip.
func _refresh_mode_labels() -> void:
	if _mode_label != null:
		if game_mode == "discpool":
			_mode_label.text = "DISC POOL — 2 VS 2" if player_count == 4 else "DISC POOL — 1 VS 1"
		else:
			_mode_label.text = "2 VS 2 — DOUBLES" if player_count == 4 else "1 VS 1"
	if _tip_label != null and game_mode == "discpool":
		_tip_label.text = DISCPOOL_TIP

## v10.4 NEON — our OWN generic stage badge: a code-drawn shield
## (gold border, deep-navy fill, cyan inner line) with the stage name
## as plain text. No landmark art of any kind — no arches, no towers,
## no pagodas — just the shield shape + the name. (The old deep-red
## fill is gone with the wood/red theme.)
class StageBadge:
	extends Control
	var _name_label: Label = null

	func _init(stage_name: String) -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(440, 150)
		_name_label = UiKit.gold_title(stage_name, 30)
		_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UiKit.full_rect(_name_label)
		add_child(_name_label)

	func set_stage_name(stage_name: String) -> void:
		if _name_label != null:
			_name_label.text = stage_name

	func _draw() -> void:
		var w := size.x
		var h := size.y
		# Shield outline: flat top, straight sides, point at the bottom.
		var pts := PackedVector2Array([
			Vector2(6, 8), Vector2(w - 6, 8),
			Vector2(w - 6, h * 0.55), Vector2(w * 0.5, h - 6),
			Vector2(6, h * 0.55)])
		draw_colored_polygon(pts, Color(0.063, 0.094, 0.169, 0.96)) # #10182B navy
		draw_polyline(pts + PackedVector2Array([pts[0]]), UiKit.GOLD, 4.0)
		var inner := PackedVector2Array([
			Vector2(14, 15), Vector2(w - 14, 15),
			Vector2(w - 14, h * 0.55), Vector2(w * 0.5, h - 14),
			Vector2(14, h * 0.55)])
		draw_polyline(inner + PackedVector2Array([inner[0]]), Color(0.0, 0.898, 1.0, 0.55), 1.5) # cyan #00E5FF

## Code-drawn avatar card: gold frame + initial (real player) or grey
## silhouette (searching placeholder). No photo, no copied face — a
## player with no avatar image gets their initial in our frame.
class AvatarView:
	extends Control
	var person_name := ""
	var level := 1
	var seat := -1
	var is_placeholder := true
	var placeholder_idx := 0
	var slot_phase := 0.0 # 0..1 continuous scroll phase, set per frame (round 3)
	var _initial: Label = null

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_initial = Label.new()
		_initial.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_initial.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_initial.add_theme_font_size_override("font_size", 64)
		_initial.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
		_initial.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UiKit.full_rect(_initial)
		add_child(_initial)

	func set_person(p_name: String, p_level: int, p_seat: int) -> void:
		person_name = p_name
		level = p_level
		seat = p_seat
		is_placeholder = false
		_initial.text = p_name.substr(0, 1).to_upper() if p_name != "" else "?"
		_initial.visible = true
		queue_redraw()

	func set_placeholder(idx: int, p_seat: int) -> void:
		person_name = ""
		seat = p_seat
		is_placeholder = true
		placeholder_idx = idx
		_initial.visible = false
		queue_redraw()

	## Gold star badge with the level number, straddling the frame's
	## top-right corner (study item 5). Drawn, not a Label: a Label
	## here rendered dark-on-dark and clipped at the frame edge.
	func _draw_star_badge() -> void:
		var c := Vector2(size.x - 4.0, 4.0)
		var pts := PackedVector2Array()
		for i in range(10):
			var r := 24.0 if i % 2 == 0 else 10.0
			var a := -PI / 2.0 + float(i) * PI / 5.0
			pts.append(c + Vector2(cos(a), sin(a)) * r)
		draw_colored_polygon(pts, UiKit.GOLD)
		draw_polyline(PackedVector2Array(pts) + PackedVector2Array([pts[0]]),
			Color(0.45, 0.32, 0.05), 2.0)
		var font := ThemeDB.fallback_font
		var txt := str(level)
		var ts := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 20)
		draw_string(font, c + Vector2(-ts.x * 0.5, ts.y * 0.35), txt,
			HORIZONTAL_ALIGNMENT_LEFT, -1.0, 20, Color(0.10, 0.08, 0.05))

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var frame := StyleBoxFlat.new()
		# Look pass (v10.1): the avatar fill was near-black, so the
		# VS row read as two dark holes with letters in them — the
		# reference's avatars sit on a bright blue silhouette tile.
		# Blue fill + gold initial, same frame, no photo anywhere.
		# Dec 14: burgundy disc inside the user's gold profile frame.
		frame.bg_color = Color(0.35, 0.06, 0.10, 0.98)
		frame.set_corner_radius_all(int(size.x * 0.5))
		draw_style_box(frame, r.grow(-size.x * 0.14))
		draw_texture_rect(preload("res://art/royal/profile_frame.png"), r, false)
		if is_placeholder:
			# Grey silhouette, sliding down continuously with the
			# slot-machine scroll (slot_phase 0..1 per face, ~0.7 s)
			# and snapping back as the next face arrives; tint cycles
			# with the face index. (Round 3: the slot never sits still.)
			var tint := 0.42 + 0.10 * float(placeholder_idx % 3)
			var grey := Color(tint, tint, tint + 0.04)
			var c := size * 0.5 + Vector2(0, (slot_phase - 0.5) * size.y * 0.45)
			draw_circle(c + Vector2(0, -size.y * 0.10), size.x * 0.17, grey)
			# Shoulders: a wide arc under the head.
			draw_arc(c + Vector2(0, size.y * 0.42), size.x * 0.30,
				PI * 1.15, PI * 1.85, 24, grey, size.x * 0.16)
		else:
			_draw_star_badge()

## Coin / sparkle / pile / flash layer. All art is code-drawn (gold
## discs with a rim + lighter face, spinning by squashing the x axis),
## so no asset is needed and nothing is copied from anywhere.
class CoinLayer:
	extends Control
	var coins: Array = [] # {pos, vel, rot, rot_speed, r}
	var pile: Array = [] # Vector2 pile-coin centres
	var sparkles: Array = [] # {pos, phase}
	var flash := 0.0 # landing glow flash, 1 -> 0
	var rays := 0.0 # upward light rays, 1 -> 0
	var pile_point := Vector2.ZERO

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw_coin(pos: Vector2, r: float, rot: float) -> void:
		# Spin fake: squash x by |cos(rot)| — face-on disc to thin
		# edge-on sliver and back, as the study frames show.
		var squash := absf(cos(rot))
		draw_set_transform(pos, 0.0, Vector2(maxf(squash, 0.12), 1.0))
		draw_circle(Vector2.ZERO, r, Color(0.72, 0.52, 0.10))
		draw_circle(Vector2.ZERO, r * 0.78, Color(0.98, 0.80, 0.30))
		draw_circle(Vector2.ZERO, r * 0.45, Color(0.91, 0.72, 0.22))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	func _draw() -> void:
		if rays > 0.01 and pile_point != Vector2.ZERO:
			# Faint light rays fanning upward from the landing spot.
			for i in range(5):
				var ang := -PI / 2.0 + (float(i) - 2.0) * 0.35
				var end := pile_point + Vector2(cos(ang), sin(ang)) * 260.0
				draw_line(pile_point, end, Color(1.0, 0.85, 0.35, rays * 0.35), 6.0)
		if flash > 0.01 and pile_point != Vector2.ZERO:
			# Horizontal glow flash on landing — two nested bands so
			# the edges fall off instead of a hard rectangle.
			var outer := Rect2(pile_point + Vector2(-170, -30), Vector2(340, 60))
			draw_rect(outer, Color(1.0, 0.85, 0.35, flash * 0.16))
			var inner := Rect2(pile_point + Vector2(-110, -16), Vector2(220, 32))
			draw_rect(inner, Color(1.0, 0.88, 0.45, flash * 0.30))
		for p in pile:
			_draw_coin(p, 17.0, 0.4)
		for c in coins:
			_draw_coin(c["pos"], float(c["r"]), float(c["rot"]))
		for s in sparkles:
			var p: Vector2 = s["pos"]
			var a := 0.5 + 0.5 * sin(float(s["phase"]))
			var col := Color(1.0, 0.9, 0.45, 0.35 + 0.55 * a)
			draw_line(p + Vector2(-9, 0), p + Vector2(9, 0), col, 2.5)
			draw_line(p + Vector2(0, -9), p + Vector2(0, 9), col, 2.5)

func _ready() -> void:
	UiKit.full_rect(self)
	_build()

func _build() -> void:
	if _built:
		return
	_built = true
	# v9 theme: deep-red gradient background (UiKit's own values) with
	# a faint deep-red tint over it so the gold cards read. The old
	# wood photo + black dim are gone from this screen.
	add_child(UiKit.red_gradient_background())
	var dim := ColorRect.new()
	dim.color = Color(0.12, 0.02, 0.03, 0.30)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiKit.full_rect(dim)
	add_child(dim)
	# Stage badge (v9 theme): our own shield + the table name as plain
	# text — the arena banner, without any landmark art.
	# v10-tourpass: a stage name overrides the table name here.
	# Look pass (v10.1): the badge was a small 420x92 pennant pinned
	# to the very top, leaving a ~270 px void above the VS row — the
	# reference's badge is big (~260x170 at our scale) and sits in
	# the upper-middle of the screen. Ours is now 440x150, centred
	# around y 225, with the subtitle + mode lines under it.
	var badge := StageBadge.new(stage_name if stage_name != "" else table_name)
	badge.name = "ArenaBanner"
	_stage_badge = badge
	badge.set_anchors_preset(Control.PRESET_CENTER_TOP)
	badge.offset_left = -220
	badge.offset_right = 220
	badge.offset_top = 150
	badge.offset_bottom = 300
	add_child(badge)
	var sub := UiKit.muted_label(vs_subtitle, 20)
	sub.name = "VsSubtitle"
	_sub_label = sub
	sub.set_anchors_preset(Control.PRESET_CENTER_TOP)
	sub.offset_left = -360
	sub.offset_right = 360
	sub.offset_top = 306
	sub.offset_bottom = 336
	add_child(sub)
	# Mode label (v9 theme): what kind of match this is, under the banner.
	_mode_label = UiKit.muted_label("2 VS 2 — DOUBLES" if player_count == 4 else "1 VS 1", 22)
	_mode_label.name = "ModeLabel"
	_mode_label.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	_mode_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_mode_label.offset_left = -360
	_mode_label.offset_right = 360
	_mode_label.offset_top = 342
	_mode_label.offset_bottom = 372
	add_child(_mode_label)
	_refresh_mode_labels()
	# VS row: left team | VS | right team, vertically centred.
	_row = HBoxContainer.new()
	_row.add_theme_constant_override("separation", 28)
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_row)
	var left_col := VBoxContainer.new()
	left_col.name = "LeftTeam"
	left_col.add_theme_constant_override("separation", 18)
	left_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Look pass (v10.1): the video's 2v2 VS names the sides —
	# "Your Team" left, "Opponents" right — above the panels.
	# 4p only (the 1v1 VS has no team headers); visibility is set
	# in _refresh_cards, which runs after every setup/show_found.
	_left_team_header = Label.new()
	_left_team_header.name = "LeftTeamHeader"
	_left_team_header.text = "YOUR TEAM"
	_left_team_header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_left_team_header.add_theme_font_size_override("font_size", 20)
	_left_team_header.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	_left_team_header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_left_team_header.visible = false
	left_col.add_child(_left_team_header)
	_row.add_child(left_col)
	_vs_label = UiKit.gold_title("VS", 88)
	_vs_label.name = "VsLabel"
	_vs_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vs_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_row.add_child(_vs_label)
	_sparkle_label = Label.new()
	_sparkle_label.text = "✦"
	_sparkle_label.add_theme_font_size_override("font_size", 30)
	_sparkle_label.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	_sparkle_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.add_child(_sparkle_label)
	var right_col := VBoxContainer.new()
	right_col.name = "RightTeam"
	right_col.add_theme_constant_override("separation", 18)
	right_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_right_team_header = Label.new()
	_right_team_header.name = "RightTeamHeader"
	_right_team_header.text = "OPPONENTS"
	_right_team_header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_right_team_header.add_theme_font_size_override("font_size", 20)
	_right_team_header.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	_right_team_header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_right_team_header.visible = false
	right_col.add_child(_right_team_header)
	_row.add_child(right_col)
	# Cards: my team left, their team right. 4p stacks two per side.
	_left_cards.clear()
	_right_cards.clear()
	for seat in _my_team_seats:
		_left_cards.append(_make_card(left_col, int(seat)))
	for seat in _opp_team_seats:
		_right_cards.append(_make_card(right_col, int(seat)))
	# Tip line (v9 theme): our own tip, bottom centre above the colour
	# announcement — above the pot label, clear of the BACK button.
	_tip_label = UiKit.muted_label(VS_TIPS[0], 20)
	_tip_label.name = "TipLabel"
	_tip_label.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	_tip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_tip_label.offset_left = -360
	_tip_label.offset_right = 360
	_tip_label.offset_top = -262
	_tip_label.offset_bottom = -214
	add_child(_tip_label)
	# v10 launch: our name on the VS screen — small, bottom-right,
	# clear of the BACK button (bottom-left) and the pot label.
	var brand := BmsBrand.brand_label(18)
	brand.name = "BrandLabel"
	brand.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	brand.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	brand.offset_left = -264
	brand.offset_right = -24
	brand.offset_top = -64
	brand.offset_bottom = -24
	add_child(brand)
	# Pooled-total label, bottom centre — invisible until the burst
	# fades it in (study: "5,000" fades in during the burst).
	_pot_label = Label.new()
	_pot_label.name = "PotLabel"
	_pot_label.text = ""
	_pot_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pot_label.add_theme_font_size_override("font_size", 42)
	_pot_label.add_theme_color_override("font_color", Color(1, 1, 1))
	_pot_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	_pot_label.add_theme_constant_override("shadow_offset_x", 2)
	_pot_label.add_theme_constant_override("shadow_offset_y", 2)
	_pot_label.modulate.a = 0.0
	_pot_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pot_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_pot_label.offset_left = -360
	_pot_label.offset_right = 360
	_pot_label.offset_top = -150
	_pot_label.offset_bottom = -96
	add_child(_pot_label)
	# v8.4: colour announcement line, above the pot total — the
	# player learns their colour BEFORE the board opens, not from
	# an unlabeled turn pill mid-game.
	_colour_label = Label.new()
	_colour_label.name = "ColourLabel"
	_colour_label.text = ""
	_colour_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_colour_label.add_theme_font_size_override("font_size", 26)
	_colour_label.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	_colour_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_colour_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_colour_label.offset_left = -360
	_colour_label.offset_right = 360
	_colour_label.offset_top = -208
	_colour_label.offset_bottom = -160
	add_child(_colour_label)
	# BACK button — the ONLY control on this screen, in BOTH states
	# (searching AND match-found, through the coin-drop, until the
	# board opens). A big labelled gold pill, bottom-left: the old
	# 72 px "←" arrow was easy to miss, and it hid once the match
	# was found, leaving no escape at all. Position: bottom-left,
	# below the pot label (pot sits at vp.y-150..vp.y-96, this at
	# vp.y-96..vp.y-24) and clear of the VS row (ends ~vp.y*0.355+340)
	# and the coin pile (vp.y*0.74); the home ad banner is hidden
	# while this screen is up (Main._clear), so nothing sits under it.
	_back_button = UiKit.gold_button("← BACK", 28)
	_back_button.name = "BackButton"
	_back_button.custom_minimum_size = Vector2(220, 72)
	_back_button.position = Vector2(24, 0) # y set in _layout()
	_back_button.pressed.connect(func() -> void: back_pressed.emit())
	add_child(_back_button)
	# Coin layer on top of everything (coins fly over the cards).
	_coin_layer = CoinLayer.new()
	UiKit.full_rect(_coin_layer)
	add_child(_coin_layer)
	_layout()
	_refresh_cards()
	# v10 Disc Pool: refresh AFTER every label exists — the tip label
	# is built above, so an earlier refresh (at the mode label) would
	# have found _tip_label still null and left the Classic tip.
	_refresh_mode_labels()

## One card column entry: avatar frame + name label underneath, plus
## (v9 theme, 2v2 only) a hidden "+ INVITE" button for an empty partner
## slot — shown by _sync_invite_buttons when invite_slots is on.
func _make_card(col: VBoxContainer, seat: int) -> Dictionary:
	var wrap := VBoxContainer.new()
	wrap.add_theme_constant_override("separation", 6)
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(wrap)
	var av := AvatarView.new()
	av.custom_minimum_size = Vector2(150, 150)
	av.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	wrap.add_child(av)
	var nm := Label.new()
	nm.name = "CardName"
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nm.add_theme_font_size_override("font_size", 22)
	nm.add_theme_color_override("font_color", UiKit.TEXT)
	nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(nm)
	var inv := UiKit.gold_button("+ INVITE", 20)
	inv.name = "InviteButton"
	inv.custom_minimum_size = Vector2(150, 56)
	inv.visible = false
	var inv_seat: int = seat
	inv.pressed.connect(func() -> void: invite_slot_chosen.emit(inv_seat))
	wrap.add_child(inv)
	return {"view": av, "name_label": nm, "seat": seat, "invite_button": inv}

func _layout() -> void:
	if _row == null:
		return
	var vp := size
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		return
	# VS row centred: card columns ~150 px wide each side, VS ~130 px.
	# Look pass (v10.1): 0.355, not 0.38 — the bigger stage badge
	# above fills the old void, so the row rides 32 px higher and
	# the screen balances top-to-bottom.
	var row_w := 150.0 * 2.0 + 130.0 + 28.0 * 2.0 + 30.0
	_row.position = Vector2((vp.x - row_w) * 0.5, vp.y * 0.355)
	_row.size = Vector2(row_w, 340.0)
	if _back_button != null:
		_back_button.position = Vector2(24, vp.y - 96)
		# Explicit size: the old arrow never set one, so its rect
		# came out as whatever the Button minimum worked out to
		# ((72,118) headless — 22 px past the bottom edge on a 1280
		# screen) instead of the intended 72x72. Pin the rect here so
		# the button is exactly where the test asserts it.
		# The max() keeps the ThreeDButton minimum (font 28 -> 84 px
		# tall) instead of squeezing the label into 72 px.
		_back_button.size = Vector2(220, 72).max(_back_button.get_combined_minimum_size())
	if _coin_layer != null:
		_coin_layer.pile_point = Vector2(vp.x * 0.5, vp.y * 0.74)

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout()

## Search setup. `table` is the Stakes band (0/1/2). Call before or
## after add_child — _ready() builds from the stored fields.
## v10 Disc Pool: `p_game_mode` ("classic" | "discpool") sets the
## mode label + tip line for this search.
func setup_search(p_my_name: String, p_my_level: int, p_player_count: int, p_table: int, p_game_mode: String = "classic") -> void:
	my_name = p_my_name if p_my_name != "" else "Player"
	my_level = maxi(1, p_my_level)
	player_count = 4 if p_player_count == 4 else 2
	game_mode = "discpool" if p_game_mode == "discpool" else "classic"
	my_seat = 0
	table_name = TABLE_NAMES[clampf(p_table, 0, 2)]
	# Seats: my team = my seat + the opposite seat (4p); theirs = rest.
	_my_team_seats = [0]
	_opp_team_seats = [1]
	if player_count == 4:
		_my_team_seats = [0, 2]
		_opp_team_seats = [1, 3]
	state = State.SEARCHING
	state_t = 0.0
	_slot_phase = 0.0
	placeholder_index = 0
	pot_total = 0
	# Gold-check round 3 (D4): opening sting when the search starts.
	var sfx0 := get_node_or_null("/root/Sfx")
	if sfx0 != null and sfx0.has_method("vs_opening_sting"):
		sfx0.vs_opening_sting()
	if _built:
		_refresh_cards()
		_refresh_mode_labels()
		_layout()

## (Re)render the cards for the current state: my card is always real;
## opponent slots are placeholders while searching.
func _refresh_cards() -> void:
	if _left_cards.is_empty():
		return
	# Look pass (v10.1): team headers show on the 2v2 VS only.
	if _left_team_header != null:
		_left_team_header.visible = player_count == 4
	if _right_team_header != null:
		_right_team_header.visible = player_count == 4
	for card in _left_cards:
		var av: AvatarView = card["view"]
		var nm: Label = card["name_label"]
		if int(card["seat"]) == my_seat:
			av.set_person(my_name, my_level, my_seat)
			nm.text = my_name
		else:
			av.set_placeholder(placeholder_index, int(card["seat"]))
			# v9 theme: an empty partner slot with invites on reads as
			# an invitation, not a search — "Invite a friend".
			nm.text = "Invite a friend" if _is_invite_slot(card) else "Searching"
	for card in _right_cards:
		var av2: AvatarView = card["view"]
		var nm2: Label = card["name_label"]
		av2.set_placeholder(placeholder_index, int(card["seat"]))
		nm2.text = "Searching"
	_sync_invite_buttons()
	if _back_button != null:
		# The BACK button never hides while this screen is up — the
		# player can cancel in SEARCHING and after the match is
		# found alike (see the header: hiding it stranded the player).
		_back_button.visible = true

## v9 theme (2v2): turn the empty-partner Invite slots on or off.
## Off by default — a random 4p search fills the partner seat from
## matchmaking, so the slots only appear when the caller (an invite
## flow) enables them. Safe to call before or after add_child.
func set_invite_slots_enabled(enabled: bool) -> void:
	invite_slots = enabled
	if _built:
		_refresh_cards()

## True when this card is an empty partner slot that should offer an
## Invite button: 4 players, MY team, not my own seat, still a
## placeholder, and the caller enabled invite slots. Opponent seats
## are never invite slots — they are filled by matchmaking.
func _is_invite_slot(card: Dictionary) -> bool:
	if not invite_slots or player_count != 4:
		return false
	if not _left_cards.has(card):
		return false
	if int(card["seat"]) == my_seat:
		return false
	return (card["view"] as AvatarView).is_placeholder

## Show the Invite button exactly on the empty partner slot(s) and
## nowhere else (opponents are matched, never invited; a filled seat
## loses its button the moment its player arrives).
func _sync_invite_buttons() -> void:
	for card in _left_cards:
		var inv: Button = card.get("invite_button")
		if inv != null:
			inv.visible = _is_invite_slot(card)
	for card in _right_cards:
		var inv2: Button = card.get("invite_button")
		if inv2 != null:
			inv2.visible = false

## Opponent found — snap the right slot(s) to the real player(s).
## `payload` is the Net.match_found payload: 2p {opponent, opp_level,
## players} / 4p {players, your_seat, ...}; players is seat-ordered
## [{id, name, level, stake, seat}]. The pot is the sum of all stakes.
func show_found(payload: Dictionary) -> void:
	# v10 Disc Pool: a matched payload may name the game mode — the
	# label + tip follow it. (Main also sets it from the search
	# itself; the payload wins when present.)
	if payload.has("game_mode"):
		game_mode = "discpool" if String(payload.get("game_mode", "classic")) == "discpool" else "classic"
		_refresh_mode_labels()
	if payload.has("your_seat"):
		my_seat = int(payload.get("your_seat", 0))
	if String(payload.get("mode", "2p")) == "4p":
		player_count = 4
	var players: Array = payload.get("players", [])
	pot_total = 0
	var by_seat := {}
	for p in players:
		if p is Dictionary:
			by_seat[int(p.get("seat", 0))] = p
			pot_total += int(p.get("stake", 0))
	# 2p legacy shape: no players array — fall back to the flat fields.
	if players.is_empty():
		pot_total = int(payload.get("opp_stake", 0)) + _my_stake_fallback()
		by_seat = {1: {"name": String(payload.get("opponent", "Player")),
			"level": int(payload.get("opp_level", 1)), "stake": int(payload.get("opp_stake", 0)), "seat": 1}}
	# v8.4: colour announcement — the breaker seat comes from the
	# payload (2p: you_break; 4p: breaker_seat) and the line names
	# YOUR colour before play starts.
	var breaker_seat := 0
	var breaker_name := my_name
	if player_count == 4:
		breaker_seat = int(payload.get("breaker_seat", 0))
	else:
		breaker_seat = my_seat if bool(payload.get("you_break", true)) else 1 - my_seat
	if breaker_seat == my_seat:
		breaker_name = my_name
	elif by_seat.has(breaker_seat):
		breaker_name = String((by_seat[breaker_seat] as Dictionary).get("name", breaker_name))
	if _colour_label != null:
		_colour_label.text = CarromRules.announce_line(my_seat, breaker_seat, breaker_name, player_count)
		# Look pass (v10.1): the 4p line names the team too
		# ("Arjun breaks — their team plays WHITE — YOU ARE WHITE",
		# ~50 chars, pinned by the v8.4 tests) and at 26 px it runs
		# ~760 px — past the 720 px label, clipped at both edges.
		# Shrink to 22 px for long lines only; the 2p line stays 26.
		_colour_label.add_theme_font_size_override("font_size", 22 if _colour_label.text.length() > 40 else 26)
	for card in _left_cards + _right_cards:
		var av: AvatarView = card["view"]
		var nm: Label = card["name_label"]
		var seat := int(card["seat"])
		if seat == my_seat:
			av.set_person(my_name, my_level, seat)
			nm.text = my_name
		elif by_seat.has(seat):
			var op: Dictionary = by_seat[seat]
			av.set_person(String(op.get("name", "Player")), int(op.get("level", 1)), seat)
			nm.text = String(op.get("name", "Player"))
		else:
			av.set_placeholder(placeholder_index, seat)
			# v9 theme: a still-empty partner slot keeps its invite wording.
			nm.text = "Invite a friend" if _is_invite_slot(card) else "Searching"
	if _pot_label != null:
		_pot_label.text = "◉ %s" % fmt_coins(pot_total)
		_pot_label.modulate.a = 0.0
	_sync_invite_buttons()
	state = State.FOUND
	state_t = 0.0
	if _back_button != null:
		# Stays visible: cancelling after the match is found is
		# exactly the escape the 2026-12-01 report was missing.
		_back_button.visible = true
	queue_redraw()

## My own stake when the payload carries no players array (legacy
## 2p shape): Main passes it via _search stake — here it is 0 unless
## a test sets it through `my_stake`. Kept as a plain var so tests can
## set it without a Main.
var my_stake := 0

func _my_stake_fallback() -> int:
	return my_stake

static func fmt_coins(n: int) -> String:
	var s := str(maxi(0, n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3, 3) + out
		s = s.substr(0, s.length() - 3)
	return s + out

static func table_name_for_band(band: int) -> String:
	return TABLE_NAMES[clampf(band, 0, 2)]

func state_name() -> String:
	match state:
		State.SEARCHING:
			return "searching"
		State.FOUND:
			return "found"
		State.BURST:
			return "burst"
		State.RAIN:
			return "rain"
		State.PILE:
			return "pile"
	return "?"

## Opponent-slot names as currently shown (tests read this, not the
## node tree).
func opponent_names() -> Array:
	var out: Array = []
	for card in _right_cards:
		out.append(String((card["name_label"] as Label).text))
	return out

func my_team_names() -> Array:
	var out: Array = []
	for card in _left_cards:
		out.append(String((card["name_label"] as Label).text))
	return out

func _process(delta: float) -> void:
	if debug_frozen:
		return
	state_t += delta
	match state:
		State.SEARCHING:
			# Slot-machine scroll (round 3): the opponent slot scrolls
			# CONTINUOUSLY — a face passes every ~0.7 s (measured) —
			# not a discrete swap every 1.2 s. The VS sparkle is a sharp
			# flash every ~2.1 s, not a 1.57 s sine pulse.
			_slot_phase += delta / SLOT_SCROLL_S
			if _slot_phase >= 1.0:
				_slot_phase -= 1.0
				placeholder_index += 1
				_refresh_cards()
			for card in _left_cards + _right_cards:
				var av: AvatarView = card["view"]
				if av.is_placeholder:
					av.slot_phase = _slot_phase
					av.queue_redraw()
			if _sparkle_label != null:
				var ph := fmod(state_t, SPARKLE_PERIOD_S)
				_sparkle_label.modulate.a = 1.0 if ph < SPARKLE_FLASH_S else 0.25
		State.FOUND:
			if state_t >= FOUND_HOLD_S:
				_start_burst()
		State.BURST:
			_step_burst(delta)
			if _pot_label != null:
				_pot_label.modulate.a = clampf(state_t / BURST_S, 0.0, 1.0)
			if state_t >= BURST_S:
				_start_rain()
		State.RAIN:
			_step_rain(delta)
			if state_t >= RAIN_S:
				_form_pile()
		State.PILE:
			if _coin_layer != null:
				_coin_layer.flash = maxf(0.0, 1.0 - state_t * 2.0)
				_coin_layer.rays = maxf(0.0, 1.0 - state_t * 1.5)
				_coin_layer.queue_redraw()

func _avatar_centre(av: AvatarView) -> Vector2:
	var global_c := av.get_global_rect().get_center()
	if _coin_layer == null:
		return global_c
	return _coin_layer.get_global_transform().affine_inverse() * global_c

func _start_burst() -> void:
	state = State.BURST
	state_t = 0.0
	# Gold-check round 3 (D4): the 2.4 s burst->rain audio arc starts here
	# (loudest at the landing); it replaces the pile-time sting.
	var sfx := get_node_or_null("/root/Sfx")
	if sfx != null and sfx.has_method("coin_arc"):
		sfx.coin_arc()
	if _coin_layer == null:
		return
	_coin_layer.coins.clear()
	_coin_layer.sparkles.clear()
	# Coins erupt from BOTH avatar frames (left + right team leaders).
	var sources: Array = []
	if not _left_cards.is_empty():
		sources.append(_left_cards[0]["view"])
	if not _right_cards.is_empty():
		sources.append(_right_cards[0]["view"])
	for src in sources:
		var c: Vector2 = _avatar_centre(src)
		for i in range(BURST_COINS / 2):
			# Outward + upward with random spread; some reach the
			# screen edges, as in the study frames.
			var ang := randf_range(-PI * 0.92, -PI * 0.08)
			var speed := randf_range(320.0, 680.0)
			_coin_layer.coins.append({
				"pos": c + Vector2(randf_range(-24, 24), randf_range(-24, 24)),
				"vel": Vector2(cos(ang), sin(ang)) * speed,
				"rot": randf() * TAU,
				"rot_speed": randf_range(-9.0, 9.0),
				"r": randf_range(13.0, 19.0)})
		for i in range(6):
			_coin_layer.sparkles.append({
				"pos": c + Vector2(randf_range(-90, 90), randf_range(-90, 90)),
				"phase": randf() * TAU})
	_coin_layer.queue_redraw()

func _step_burst(delta: float) -> void:
	if _coin_layer == null:
		return
	for c in _coin_layer.coins:
		c["vel"] = (c["vel"] as Vector2) + Vector2(0, 320.0) * delta
		c["pos"] = (c["pos"] as Vector2) + (c["vel"] as Vector2) * delta
		c["rot"] = float(c["rot"]) + float(c["rot_speed"]) * delta
	for s in _coin_layer.sparkles:
		s["phase"] = float(s["phase"]) + delta * 6.0
	_coin_layer.queue_redraw()

func _start_rain() -> void:
	state = State.RAIN
	state_t = 0.0
	if _coin_layer == null:
		return
	# Steer every coin into a centre column (small x spread) falling
	# to the pile point; the burst scatter is over.
	for c in _coin_layer.coins:
		c["vel"] = Vector2.ZERO
		c["pos"] = Vector2(
			_coin_layer.pile_point.x + randf_range(-46.0, 46.0),
			randf_range(size.y * 0.30, size.y * 0.45))
	_coin_layer.queue_redraw()

func _step_rain(delta: float) -> void:
	if _coin_layer == null:
		return
	for c in _coin_layer.coins:
		var p: Vector2 = c["pos"]
		# Fall fast toward the pile; x eases into the column.
		var target_x: float = _coin_layer.pile_point.x + (p.x - _coin_layer.pile_point.x) * 0.15
		p = Vector2(target_x, p.y + 880.0 * delta)
		c["pos"] = p
		c["rot"] = float(c["rot"]) + float(c["rot_speed"]) * delta
	_coin_layer.queue_redraw()

func _form_pile() -> void:
	state = State.PILE
	state_t = 0.0
	if _coin_layer == null:
		return
	# Static pile: two low stacks + loose coins (~9 visible), centred
	# on the pile point just above the pooled-total label.
	var pp: Vector2 = _coin_layer.pile_point
	_coin_layer.pile.clear()
	var rows := [[-34, 0], [-11, 0], [12, 0], [35, 0], [-22, -26], [0, -26], [22, -26], [-11, -50], [11, -50]]
	for off in rows:
		_coin_layer.pile.append(pp + Vector2(float(off[0]), float(off[1])))
	_coin_layer.coins.clear()
	_coin_layer.sparkles.clear() # burst sparkles end with the burst
	_coin_layer.flash = 1.0
	_coin_layer.rays = 1.0
	if _pot_label != null:
		_pot_label.modulate.a = 1.0
	_coin_layer.queue_redraw()
	# (Gold-check round 3: no sting here any more — the burst->rain arc
	# started in _start_burst covers burst, rain and landing.)

## Screenshot helper: jump straight to a named state with canned
## content (shot mode only — never used by the game itself).
## `payload` is the found payload for found/burst/pile states.
func debug_freeze(state_name_want: String, payload: Dictionary = {}) -> void:
	debug_frozen = true
	match state_name_want:
		"search":
			state = State.SEARCHING
			state_t = 0.0
		"found":
			if not payload.is_empty():
				show_found(payload)
			state = State.FOUND
			state_t = 0.15
		"burst":
			if not payload.is_empty():
				show_found(payload)
			_start_burst()
			for i in range(7):
				_step_burst(0.1)
			state_t = 0.7
			if _pot_label != null:
				_pot_label.modulate.a = 0.5
		"pile":
			if not payload.is_empty():
				show_found(payload)
			_start_burst()
			_start_rain()
			_form_pile()
			state_t = 0.1
		_:
			state = State.SEARCHING
			state_t = 0.0
	if _coin_layer != null:
		_coin_layer.queue_redraw()
