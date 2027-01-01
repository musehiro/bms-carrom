class_name VsPairingScreen
extends Control

## VS pairing screen (2026-11-28) — the random-match flow, replacing the
## FINDING OPPONENT popup + its 15 s bot fallback entirely.
##
## Dec 15 (user, 09:30): this page is HIS supplied VS design
## (6134_1_79di.jpg) built from his separate elements — ornate top
## banner, two big round profile frames, gold VS emblem centre,
## ornate name plates, carrom board + bottom banner — NOT the
## palace-hall page shown before. Dec 15 14:44 (user): the ad
## window is EVEN BIGGER, using the space below — reserved slot
## now fits a 300x250 MEDIUM_RECTANGLE (600x500 design px on tall
## phones, scaled on short ones), board strip shrunk, BMS CARROM
## footer kept. LIMITATION: the Poing plugin only anchors native
## ads to 9 fixed positions (no custom offset), so the native
## view cannot sit exactly in this lower slot yet — see
## Ads.show_vs_banner.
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

const SLOT_SCROLL_S := 0.18 # Dec 16 (user): profile switches FAST while searching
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
var my_world_rank := 0 # Dec 16: my real world rank (0 = level frame)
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
var _search_faces: Array = [] # shuffled supplied-face paths, cycled while searching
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
var _back_button: TextureButton = null
var _vs_label: Label = null # hidden text twin of the emblem (tests)
var _emblem: TextureRect = null
var _board_strip: TextureRect = null
var _ad_slot: PanelContainer = null
var _bottom_label: Label = null
var _left_col: VBoxContainer = null
var _right_col: VBoxContainer = null
var _sparkle_label: Label = null
var _coin_layer: CoinLayer = null
# Dec 15 12:38 (user): his chest (6031_0_rceh, white bg removed)
# under the pot line — lid opens, coins collect/fall INTO it.
var _chest: Control = null
var _chest_lid: TextureRect = null
var _chest_body: TextureRect = null
var _chest_glow: ChestGlow = null
var _lid_open := 0.0 # 0 closed -> 1 open
var _chest_pop := 0.0 # scale-in when the burst starts
const CHEST_SEAM := 0.4305 # lid/body split in vs_chest.png (701x583)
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
	game_mode = p_game_mode if p_game_mode in ["discpool", "freestyle"] else "classic"
	_refresh_mode_labels()

## v10 Disc Pool: mode label + tip line for the current game mode.
## Classic keeps the v9 text ("1 VS 1" / "2 VS 2 — DOUBLES"); Disc
## Pool names the mode ("DISC POOL — 1 VS 1" / "DISC POOL — 2 VS 2")
## and teaches its rule instead of the queen tip.
func _refresh_mode_labels() -> void:
	if _mode_label != null:
		if game_mode == "freestyle":
			_mode_label.text = "FREESTYLE — 2 VS 2" if player_count == 4 else "FREESTYLE — 1 VS 1"
		elif game_mode == "discpool":
			_mode_label.text = "DISC POOL — 2 VS 2" if player_count == 4 else "DISC POOL — 1 VS 1"
		else:
			_mode_label.text = "2 VS 2 — DOUBLES" if player_count == 4 else "1 VS 1"
	if _tip_label != null and game_mode == "discpool":
		_tip_label.text = DISCPOOL_TIP
	if _tip_label != null and game_mode == "freestyle":
		_tip_label.text = "Tip: Pocket ANY piece — most pieces when the board clears wins"

## Dec 15 (user): the top banner is HIS ornate red/gold banner
## element with the table/stage name inside it — the top plate of
## his supplied VS design. (Replaces the code-drawn navy shield.)
class StageBadge:
	extends Control
	var _name_label: Label = null
	var _tex: TextureRect = null

	func _init(stage_name: String) -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(540, 110)
		_tex = TextureRect.new()
		_tex.texture = preload("res://art/royal/banner_red.png")
		_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_tex.stretch_mode = TextureRect.STRETCH_SCALE
		_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UiKit.full_rect(_tex)
		add_child(_tex)
		_name_label = UiKit.gold_title(stage_name, 34)
		_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UiKit.full_rect(_name_label)
		add_child(_name_label)

	func set_stage_name(stage_name: String) -> void:
		if _name_label != null:
			_name_label.text = stage_name

## Code-drawn avatar card: gold frame + initial (real player) or grey
## silhouette (searching placeholder). No photo, no copied face — a
## player with no avatar image gets their initial in our frame.
class AvatarView:
	extends Control
	var person_name := ""
	var level := 1
	var world_rank := 0 # Dec 16: 1/2/3 gold/silver/platinum frame
	var seat := -1
	var is_placeholder := true
	var placeholder_idx := 0
	# Dec 17: profile pic = cartoon icon (AvatarCatalog) +
	# country flag for a matched opponent who carries an
	# identity (matchmaking fallback bot). No face pictures.
	var avatar_id := ""
	var flag_stripes: Array = []
	var flag_vertical := false
	var flag_kind := ""
	var slot_phase := 0.0 # 0..1 continuous scroll phase, set per frame (round 3)
	var ring_angle := 0.0 # Dec 15 (user): profile rings rotate + sparkle
	var _initial: Label = null
	var _pic: TextureRect = null

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_pic = TextureRect.new()
		_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_pic.stretch_mode = TextureRect.STRETCH_SCALE
		_pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_pic.visible = false
		add_child(_pic)
		_initial = Label.new()
		_initial.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_initial.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_initial.add_theme_font_size_override("font_size", 64)
		_initial.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
		_initial.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UiKit.full_rect(_initial)
		add_child(_initial)

	func set_person(p_name: String, p_level: int, p_seat: int,
			p_world_rank: int = 0, p_avatar_id: String = "") -> void:
		person_name = p_name
		level = p_level
		world_rank = p_world_rank
		seat = p_seat
		is_placeholder = false
		avatar_id = p_avatar_id
		_initial.text = p_name.substr(0, 1).to_upper() if p_name != "" else "?"
		# Dec 17: chosen cartoon icon (or Google/uploaded photo
		# for my own card) inside the supplied frame; initial
		# only when this person's picture is not known.
		_pic.texture = RoyalUi.avatar_texture(p_avatar_id)
		_pic.visible = _pic.texture != null
		_initial.visible = not _pic.visible
		_layout_pic()
		queue_redraw()

	func set_identity(p_avatar_id: String, stripes: Array, vertical: bool,
			p_flag_kind: String = "") -> void:
		avatar_id = p_avatar_id
		flag_stripes = stripes
		flag_vertical = vertical
		flag_kind = p_flag_kind
		_initial.visible = false # a real profile pic, no initial over it
		# Dec 17: cartoon icon unlocked at this bot's level.
		_pic.texture = AvatarCatalog.texture_of(avatar_id)
		_pic.visible = _pic.texture != null
		_layout_pic()
		queue_redraw()

	func _layout_pic() -> void:
		if _pic != null and size.x > 0.0:
			# Face centred in the supplied frame's real hole.
			# Dec 15: gentle breathing scale (animated pic).
			var breathe := 1.0 + 0.018 * sin(ring_angle * 2.0)
			var pr := ProfileFrame.placeholder_photo_rect(size) \
				if is_placeholder else \
				ProfileFrame.photo_rect(level, world_rank, size)
			var pic_size := pr.size * breathe
			_pic.position = pr.get_center() - pic_size * 0.5
			_pic.size = pic_size

	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED:
			_layout_pic()

	func set_placeholder(idx: int, p_seat: int) -> void:
		person_name = ""
		seat = p_seat
		is_placeholder = true
		placeholder_idx = idx
		_initial.visible = false
		_pic.visible = false
		flag_stripes = []
		queue_redraw()

	## Dec 15 (user, reference video): while waiting for a real
	## player, profile pictures cycle inside the round frame on
	## the opponent side. Dec 17: cartoon icons, no name/flag yet —
	## the name lands only when a player (or the 10 s fallback)
	## is actually found.
	func set_searching_face(path: String) -> void:
		is_placeholder = true
		_initial.visible = false
		flag_stripes = []
		_pic.texture = load(path)
		_pic.visible = _pic.texture != null
		_layout_pic()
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
		var font := preload("res://art/royal/Cinzel-Bold.ttf")
		var txt := str(level)
		var ts := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 20)
		draw_string(font, c + Vector2(-ts.x * 0.5, ts.y * 0.35) + Vector2(1, 2), txt,
			HORIZONTAL_ALIGNMENT_LEFT, -1.0, 20, Color(1.0, 0.96, 0.80, 0.75))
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
		var hole_r := ProfileFrame.placeholder_photo_rect(size) \
			if is_placeholder else \
			ProfileFrame.photo_rect(level, world_rank, size)
		draw_style_box(frame, hole_r)
		# The profile pic is the _pic child, inside the gold frame.
		# Dec 16 (user): the round frame is the LEVEL tier of this
		# person (ProfileFrame) — tint + rotating ring + sparkle +
		# glow grow with level; a matchmaking bot wears the frame
		# fitting its own level, name only. While still SEARCHING
		# there is no person yet, so the frame stays plain gold;
		# the tier lands the moment a player is found.
		# Dec 16 (user): exact supplied frame for this person's
		# level/world rank; searching placeholder = his unlabelled
		# gold frame (no person, no stamped level yet).
		var frame_tint := Color.WHITE if is_placeholder \
			else ProfileFrame.tint_for(level, world_rank)
		var frame_tex := ProfileFrame.placeholder_texture() \
			if is_placeholder else \
			ProfileFrame.texture_for(level, world_rank)
		draw_texture_rect(frame_tex, r, false, frame_tint)
		if not is_placeholder:
			ProfileFrame.draw_tier(self, size, level, ring_angle / 0.9, world_rank)
		if not flag_stripes.is_empty() and not is_placeholder:
			# Small country flag at the profile pic's lower-left.
			var fr := Rect2(Vector2(4, size.y - 42), Vector2(58, 38))
			draw_rect(fr, Color(0.85, 0.65, 0.2), true)
			var inner := fr.grow(-2.0)
			var n := maxi(1, flag_stripes.size())
			for i in range(n):
				var col: Color = flag_stripes[i]
				if flag_vertical:
					var w := inner.size.x / float(n)
					draw_rect(Rect2(inner.position + Vector2(w * i, 0), Vector2(w + 1, inner.size.y)), col, true)
				else:
					var h := inner.size.y / float(n)
					draw_rect(Rect2(inner.position + Vector2(0, h * i), Vector2(inner.size.x, h + 1)), col, true)
			if flag_kind == "india":
				draw_circle(inner.get_center(), inner.size.y * 0.16, Color(0.05, 0.1, 0.55))
				draw_circle(inner.get_center(), inner.size.y * 0.07, Color(1, 1, 1))
			elif flag_kind == "usa":
				var canton := Rect2(inner.position, Vector2(inner.size.x * 0.42, inner.size.y * 0.54))
				draw_rect(canton, Color(0.1, 0.15, 0.5), true)
				for row_i in range(3):
					for c in range(4):
						draw_circle(canton.position + Vector2(
							canton.size.x * (0.14 + 0.24 * c),
							canton.size.y * (0.2 + 0.3 * row_i)), 1.4, Color(1, 1, 1))
		if is_placeholder and not _pic.visible:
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
		elif not is_placeholder:
			_draw_star_badge()

## Coin / sparkle / pile / flash layer. All art is code-drawn (gold
## discs with a rim + lighter face, spinning by squashing the x axis),
## so no asset is needed and nothing is copied from anywhere.
## Warm glow spilling from the open chest mouth + dark mouth
## ellipse the coins fall into (Dec 15 12:38).
class ChestGlow:
	extends Control
	var open_amt := 0.0
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		if open_amt <= 0.01:
			return
		var c := Vector2(size.x * 0.5, size.y * 0.5)
		for i in range(6, 0, -1):
			var r := Vector2(size.x * 0.46 * float(i) / 6.0, size.y * 0.5 * float(i) / 6.0)
			draw_set_transform(c, 0.0, Vector2(1.0, r.y / maxf(r.x, 1.0)))
			draw_circle(Vector2.ZERO, r.x, Color(1.0, 0.78, 0.30, 0.05 * open_amt))
		draw_set_transform(c, 0.0, Vector2(1.0, 0.30))
		draw_circle(Vector2.ZERO, size.x * 0.33, Color(0.16, 0.05, 0.02, 0.88 * open_amt))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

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
		# Soft drop shadow under each coin (3D fall feel).
		draw_set_transform(pos + Vector2(3, r * 0.95), 0.0, Vector2(1.0, 0.32))
		draw_circle(Vector2.ZERO, r * 0.92, Color(0, 0, 0, 0.28))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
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
				var end := pile_point + Vector2(cos(ang), sin(ang)) * 170.0
				draw_line(pile_point, end, Color(1.0, 0.85, 0.35, rays * 0.35), 6.0)
		if flash > 0.01 and pile_point != Vector2.ZERO:
			# Horizontal glow flash on landing — two nested bands so
			# the edges fall off instead of a hard rectangle.
			var outer := Rect2(pile_point + Vector2(-120, -22), Vector2(240, 44))
			draw_rect(outer, Color(1.0, 0.85, 0.35, flash * 0.10))
			var inner := Rect2(pile_point + Vector2(-80, -12), Vector2(160, 24))
			draw_rect(inner, Color(1.0, 0.88, 0.45, flash * 0.30))
		for p in pile:
			_draw_coin(p, 13.5, 0.4)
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
	# Dec 15 14:20 (user): bigger, lower ad window on his VS page.
	# Until the native ad loads (or on no fill / headless) the
	# labelled placeholder stays. Hidden when this screen leaves.
	Ads.vs_banner_loaded.connect(_on_vs_banner_loaded)
	Ads.vs_banner_failed_to_load.connect(_on_vs_banner_failed)
	Ads.show_vs_banner()

func _exit_tree() -> void:
	Ads.hide_vs_banner()

func _on_vs_banner_loaded() -> void:
	if _ad_slot != null:
		_ad_slot.visible = false

func _on_vs_banner_failed() -> void:
	if _ad_slot != null:
		_ad_slot.visible = true

## Dec 15 (user): his VS design background — deep red with a warm
## glow behind the emblem, darker at the edges. Drawn, so the
## separate elements (banner, frames, emblem, plates, board)
## sit on it exactly like his page.
func _draw() -> void:
	var w := size.x
	var h := size.y
	if w <= 0.0 or h <= 0.0:
		return
	var top := Color(0.30, 0.03, 0.06)
	var mid := Color(0.42, 0.05, 0.08)
	var bot := Color(0.20, 0.02, 0.04)
	var bands := 48
	for i in range(bands):
		var t := float(i) / float(bands - 1)
		var col := top.lerp(mid, t * 2.0) if t < 0.5 else mid.lerp(bot, (t - 0.5) * 2.0)
		draw_rect(Rect2(0, h * float(i) / bands, w, h / bands + 1.0), col)
	# Warm glow behind the VS emblem / between the frames.
	var glow_c := Vector2(w * 0.5, h * 0.34)
	for i in range(10, 0, -1):
		var r := float(i) * 34.0
		draw_circle(glow_c, r, Color(1.0, 0.72, 0.28, 0.016))

func _build() -> void:
	if _built:
		return
	_built = true
	# Board strip at the bottom (his design's board + bottom
	# banner), behind everything else. Positioned in _layout().
	_board_strip = TextureRect.new()
	_board_strip.name = "VsBoard"
	_board_strip.texture = preload("res://art/vs_user/vs_board.png")
	_board_strip.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_board_strip.stretch_mode = TextureRect.STRETCH_SCALE
	_board_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_board_strip)
	_bottom_label = UiKit.gold_title("BMS CARROM", 30)
	_bottom_label.name = "VsBottomLabel"
	_bottom_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bottom_label)
	# Top ornate banner with the table/stage name (his design).
	var badge := StageBadge.new(stage_name if stage_name != "" else table_name)
	badge.name = "ArenaBanner"
	_stage_badge = badge
	add_child(badge)
	var sub := UiKit.muted_label(vs_subtitle, 20)
	sub.name = "VsSubtitle"
	_sub_label = sub
	sub.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(sub)
	_mode_label = UiKit.muted_label("2 VS 2 — DOUBLES" if player_count == 4 else "1 VS 1", 20)
	_mode_label.name = "ModeLabel"
	_mode_label.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	_mode_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_mode_label)
	_refresh_mode_labels()
	# Gold VS emblem, centre (his design) — behind the name plates.
	_emblem = TextureRect.new()
	_emblem.name = "VsEmblem"
	_emblem.texture = preload("res://art/vs_user/vs_emblem.png")
	_emblem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_emblem.stretch_mode = TextureRect.STRETCH_SCALE
	_emblem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_emblem)
	# Hidden text twin of the emblem (state/tests read "VS").
	_vs_label = UiKit.gold_title("VS", 88)
	_vs_label.name = "VsLabel"
	_vs_label.visible = false
	_vs_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_vs_label)
	_sparkle_label = Label.new()
	_sparkle_label.text = "✦"
	_sparkle_label.add_theme_font_size_override("font_size", 30)
	_sparkle_label.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	_sparkle_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_sparkle_label)
	# Team headers (4p only).
	_left_team_header = Label.new()
	_left_team_header.name = "LeftTeamHeader"
	_left_team_header.text = "YOUR TEAM"
	_left_team_header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_left_team_header.add_theme_font_size_override("font_size", 20)
	_left_team_header.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	_left_team_header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_left_team_header.visible = false
	add_child(_left_team_header)
	_right_team_header = Label.new()
	_right_team_header.name = "RightTeamHeader"
	_right_team_header.text = "OPPONENTS"
	_right_team_header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_right_team_header.add_theme_font_size_override("font_size", 20)
	_right_team_header.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	_right_team_header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_right_team_header.visible = false
	add_child(_right_team_header)
	# Cards: my team left, their team right. 4p stacks two per side.
	_left_cards.clear()
	_right_cards.clear()
	for seat in _my_team_seats:
		_left_cards.append(_make_card(int(seat)))
	for seat in _opp_team_seats:
		_right_cards.append(_make_card(int(seat)))
	# Even bigger ad window (user Dec 15 14:44): labelled
	# placeholder for the 300x250 medium rectangle; hidden once the
	# native ad loads (anchor limitation in Ads.show_vs_banner).
	_ad_slot = PanelContainer.new()
	_ad_slot.name = "VsAdSlot"
	_ad_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ad_style := StyleBoxFlat.new()
	ad_style.bg_color = Color(0.06, 0.08, 0.16, 0.92)
	ad_style.border_color = UiKit.GOLD
	ad_style.set_border_width_all(2)
	ad_style.set_corner_radius_all(10)
	_ad_slot.add_theme_stylebox_override("panel", ad_style)
	var ad_box := VBoxContainer.new()
	ad_box.alignment = BoxContainer.ALIGNMENT_CENTER
	ad_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ad_slot.add_child(ad_box)
	var ad_t := Label.new()
	ad_t.text = "AD"
	ad_t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ad_t.add_theme_font_size_override("font_size", 38)
	ad_t.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	ad_t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ad_box.add_child(ad_t)
	var ad_s := Label.new()
	ad_s.text = "Sponsored"
	ad_s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ad_s.add_theme_font_size_override("font_size", 20)
	ad_s.add_theme_color_override("font_color", UiKit.MUTED)
	ad_s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ad_box.add_child(ad_s)
	add_child(_ad_slot)
	# Tip / colour / pot lines between the ad window and the board.
	_tip_label = UiKit.muted_label(VS_TIPS[0], 20)
	_tip_label.name = "TipLabel"
	_tip_label.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	_tip_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_tip_label.clip_text = true
	_tip_label.custom_minimum_size = Vector2(720, 30)
	_tip_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_tip_label)
	_colour_label = Label.new()
	_colour_label.name = "ColourLabel"
	_colour_label.text = ""
	_colour_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_colour_label.add_theme_font_size_override("font_size", 26)
	_colour_label.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	_colour_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_colour_label)
	_pot_label = Label.new()
	_pot_label.name = "PotLabel"
	_pot_label.text = ""
	_pot_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# Dec 15 12:38: coin number styled like the VS letters —
	# Cinzel Bold gold with dark outline + shadow, never plain.
	_pot_label.add_theme_font_override("font", RoyalUi.FONT)
	_pot_label.add_theme_font_size_override("font_size", 56)
	_pot_label.add_theme_color_override("font_color", Color(1.0, 0.83, 0.34))
	_pot_label.add_theme_color_override("font_outline_color", Color(0.30, 0.14, 0.02))
	_pot_label.add_theme_constant_override("outline_size", 10)
	_pot_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	_pot_label.add_theme_constant_override("shadow_offset_x", 3)
	_pot_label.add_theme_constant_override("shadow_offset_y", 4)
	_pot_label.modulate.a = 0.0
	_pot_label.z_index = 10 # number stays readable over falling coins
	_pot_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_pot_label)
	# BACK — his back-button element, top-left like every page.
	# Visible in BOTH states (searching AND found, through the
	# coin-drop) so cancelling always escapes cleanly.
	_back_button = TextureButton.new()
	_back_button.name = "BackButton"
	_back_button.texture_normal = preload("res://art/royal/back_btn.png")
	_back_button.ignore_texture_size = true
	_back_button.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	_back_button.focus_mode = Control.FOCUS_NONE
	_back_button.pressed.connect(func() -> void: back_pressed.emit())
	add_child(_back_button)
	# His chest (Dec 15 12:38): body + hinged lid sprites from
	# his exact image (white bg removed, art/royal/vs_chest.png),
	# glow/mouth between them. Hidden until the coin burst.
	_chest = Control.new()
	_chest.name = "VsChest"
	_chest.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chest.visible = false
	var chest_tex: Texture2D = preload("res://art/royal/vs_chest.png")
	var body_atlas := AtlasTexture.new()
	body_atlas.atlas = chest_tex
	body_atlas.region = Rect2(0, 251, 701, 332)
	_chest_body = TextureRect.new()
	_chest_body.name = "ChestBody"
	_chest_body.texture = body_atlas
	_chest_body.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_chest_body.stretch_mode = TextureRect.STRETCH_SCALE
	_chest_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chest.add_child(_chest_body)
	_chest_glow = ChestGlow.new()
	_chest_glow.name = "ChestGlow"
	_chest.add_child(_chest_glow)
	var lid_atlas := AtlasTexture.new()
	lid_atlas.atlas = chest_tex
	lid_atlas.region = Rect2(0, 0, 701, 251)
	_chest_lid = TextureRect.new()
	_chest_lid.name = "ChestLid"
	_chest_lid.texture = lid_atlas
	_chest_lid.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_chest_lid.stretch_mode = TextureRect.STRETCH_SCALE
	_chest_lid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chest.add_child(_chest_lid)
	add_child(_chest)
	# Coin layer on top of everything (coins fly over the cards).
	_coin_layer = CoinLayer.new()
	UiKit.full_rect(_coin_layer)
	add_child(_coin_layer)
	_layout()
	_refresh_cards()
	_refresh_mode_labels()
	RoyalUi.animate_in(self, 0.07)

## One card: big round profile frame + ornate name plate under it
## (his design), plus (2v2 only) a hidden "+ INVITE" button for an
## empty partner slot. Positioned absolutely in _layout().
func _make_card(seat: int) -> Dictionary:
	var wrap := VBoxContainer.new()
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(wrap)
	var av := AvatarView.new()
	av.custom_minimum_size = Vector2(260, 260)
	av.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	wrap.add_child(av)
	var plate := Control.new()
	plate.name = "NamePlate"
	plate.custom_minimum_size = Vector2(300, 84)
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var plate_tex := TextureRect.new()
	plate_tex.texture = preload("res://art/royal/banner_red.png")
	plate_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	plate_tex.stretch_mode = TextureRect.STRETCH_SCALE
	plate_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiKit.full_rect(plate_tex)
	plate.add_child(plate_tex)
	var nm := Label.new()
	nm.name = "CardName"
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nm.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	nm.add_theme_font_size_override("font_size", 26)
	nm.add_theme_color_override("font_color", UiKit.TEXT)
	nm.clip_text = true
	nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiKit.full_rect(nm)
	plate.add_child(nm)
	wrap.add_child(plate)
	var inv := UiKit.gold_button("+ INVITE", 20)
	inv.name = "InviteButton"
	inv.custom_minimum_size = Vector2(180, 52)
	inv.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	inv.visible = false
	wrap.add_child(inv)
	var card := {"view": av, "name_label": nm, "seat": seat,
		"invite_button": inv, "wrap": wrap, "plate": plate}
	# Dec 17 (user): show_found may re-seat a card (self always
	# LEFT), so the invite emits the card's CURRENT seat.
	inv.pressed.connect(func() -> void: invite_slot_chosen.emit(int(card["seat"])))
	return card

func _layout() -> void:
	var vp := size
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		return
	queue_redraw()
	# Scale from the 720x1640 design height; shorter phones
	# shrink every element together so nothing overlaps.
	var s := clampf(vp.y / 1640.0, 0.72, 1.0)
	var cx := vp.x * 0.5
	if _stage_badge != null:
		_stage_badge.position = Vector2(cx - 270, 52)
		_stage_badge.size = Vector2(540, 110.0 * s)
	if _back_button != null:
		_back_button.position = Vector2(14, 58)
		_back_button.size = Vector2(88, 88) * s
	var sub_y := 52.0 + 110.0 * s + 4.0
	if _sub_label != null:
		_sub_label.position = Vector2(cx - 360, sub_y)
		_sub_label.size = Vector2(360, 26)
	if _mode_label != null:
		_mode_label.position = Vector2(cx, sub_y)
		_mode_label.size = Vector2(360, 26)
	# Profile frames + name plates (his design proportions).
	var dia := (150.0 if player_count == 4 else 260.0) * s
	var plate_h := (62.0 if player_count == 4 else 84.0) * s
	var card_top := sub_y + 34.0
	# Dec 15 (user 11:27): VS bigger + a little lower, names a
	# little lower with it (bigger gap under the frames).
	var plate_gap := (10.0 if player_count == 4 else (96.0 if vp.y < 1400.0 else 132.0)) * s # tighter: chest + the even bigger MREC ad keep room below
	if _left_team_header != null:
		_left_team_header.position = Vector2(30, card_top - 30)
		_left_team_header.size = Vector2(300, 26)
	if _right_team_header != null:
		_right_team_header.position = Vector2(vp.x - 330, card_top - 30)
		_right_team_header.size = Vector2(300, 26)
	var sides := [[_left_cards, 30.0], [_right_cards, vp.x - 330.0]]
	for side in sides:
		var cards: Array = side[0]
		var x: float = side[1]
		for i in range(cards.size()):
			var card: Dictionary = cards[i]
			var wrap: VBoxContainer = card["wrap"]
			var av: AvatarView = card["view"]
			var plate: Control = card["plate"]
			av.custom_minimum_size = Vector2(dia, dia)
			plate.custom_minimum_size = Vector2(300, plate_h)
			wrap.add_theme_constant_override("separation", int(plate_gap))
			wrap.position = Vector2(x, card_top + float(i) * (dia + plate_gap + plate_h + 14.0 * s))
			wrap.size = Vector2(300, dia + plate_gap + plate_h + 60.0)
	# VS emblem between/below the frames, behind the plates.
	if _emblem != null:
		# Bigger than before (300 -> 364, not huge) and lower.
		var ew := 364.0 * s
		var eh := ew * 296.0 / 393.0
		_emblem.position = Vector2(cx - ew * 0.5, card_top + dia * 0.74)
		_emblem.size = Vector2(ew, eh)
		_emblem.pivot_offset = _emblem.size * 0.5
	if _sparkle_label != null:
		_sparkle_label.position = Vector2(cx + 150.0 * s, card_top + dia * 0.78)
		_sparkle_label.size = Vector2(40, 40)
	# Dec 15 (user 11:27, arrowed image): the small image ad
	# sits in the big empty space he arrowed — the empty band
	# above the board — not up in the middle. Tip / colour /
	# pot lines sit between the name plates and the ad.
	var names_bottom := card_top + dia + plate_gap + plate_h
	if player_count == 4:
		names_bottom = card_top + 2.0 * (dia + plate_gap + plate_h + 14.0 * s)
	var line_s := 0.82 if vp.y < 1400.0 else 1.0 # short phones: lines tighter, chest bigger
	if _tip_label != null:
		_tip_label.position = Vector2(cx - 360, names_bottom + 16.0 * s * line_s)
		_tip_label.size = Vector2(720, 30)
	if _colour_label != null:
		_colour_label.position = Vector2(cx - 360, names_bottom + 48.0 * s * line_s)
		_colour_label.size = Vector2(720, 36)
	if _pot_label != null:
		_pot_label.position = Vector2(cx - 360, names_bottom + 84.0 * s * line_s)
		_pot_label.size = Vector2(720, 54)
	# Dec 15 14:44 (user): ad EVEN BIGGER, using the space below
	# — reserved slot now fits a 300x250 MEDIUM_RECTANGLE:
	# 600x500 design px on tall phones (1640: y950-1450), scaled
	# by s on short phones (1280: 468x390, y742-1132). Board
	# strip shrunk (410 -> 300*s) so the slot overlaps only its
	# top edge; BMS CARROM footer stays fully visible below.
	# Dec 16 (user): the ad sits DOWN at the very bottom (native view
	# anchored BOTTOM in Ads.show_vs_banner), never over the names.
	# Reserve the bottom band for it; BMS CARROM footer centred just
	# ABOVE the ad (never cut), board strip above the footer.
	var ad_reserve := clampf(vp.y * 0.235, 300.0, 390.0)
	var ad_w := minf(600.0, vp.x - 64.0)
	var ad_h := ad_reserve - 14.0
	var ad_y := vp.y - ad_reserve + 7.0
	if _ad_slot != null:
		_ad_slot.position = Vector2(cx - ad_w * 0.5, ad_y)
		_ad_slot.size = Vector2(ad_w, ad_h)
	var footer_h := 64.0 * s
	var footer_y := vp.y - ad_reserve - footer_h - 6.0
	if _bottom_label != null:
		# Dec 16 audit: text centred INSIDE the board strip's banner
		# frame (was sitting below/over its bottom border).
		_bottom_label.position = Vector2(cx - 270, footer_y - 34.0 * s)
		_bottom_label.size = Vector2(540, footer_h)
		_bottom_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_bottom_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if _board_strip != null:
		var bh := 190.0 * s
		_board_strip.position = Vector2(0, footer_y - bh + 26.0 * s)
		_board_strip.size = Vector2(vp.x, bh)
	# Chest in the empty band between the pot line and the ad.
	var pot_bottom := names_bottom + 84.0 * s * line_s + 62.0
	var chest_top := pot_bottom + 2.0
	var chest_h := clampf(ad_y - 8.0 - chest_top, 72.0, 150.0)
	var chest_w := chest_h * 701.0 / 583.0
	if _chest != null:
		_chest.position = Vector2(cx - chest_w * 0.5, chest_top)
		_chest.size = Vector2(chest_w, chest_h)
		_chest.pivot_offset = Vector2(chest_w * 0.5, chest_h)
		if _chest_body != null:
			_chest_body.position = Vector2(0, chest_h * CHEST_SEAM)
			_chest_body.size = Vector2(chest_w, chest_h * (1.0 - CHEST_SEAM))
		if _chest_glow != null:
			_chest_glow.position = Vector2(0, chest_h * CHEST_SEAM - chest_h * 0.13)
			_chest_glow.size = Vector2(chest_w, chest_h * 0.26)
		if _chest_lid != null:
			_chest_lid.position = Vector2.ZERO
			_chest_lid.size = Vector2(chest_w, chest_h * CHEST_SEAM)
			# Hinge at the back-right of the lid seam.
			_chest_lid.pivot_offset = Vector2(chest_w * 0.84, chest_h * CHEST_SEAM * 0.94)
		_apply_chest()
	if _coin_layer != null:
		# Coins collect into the chest mouth.
		_coin_layer.pile_point = Vector2(cx, chest_top + chest_h * CHEST_SEAM + 6.0)

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout()


## Search setup. `table` is the Stakes band (0/1/2). Call before or
## after add_child — _ready() builds from the stored fields.
## v10 Disc Pool: `p_game_mode` ("classic" | "discpool") sets the
## mode label + tip line for this search.
func setup_search(p_my_name: String, p_my_level: int, p_player_count: int, p_table: int, p_game_mode: String = "classic", p_my_world_rank: int = 0) -> void:
	my_name = p_my_name if p_my_name != "" else "Player"
	my_level = maxi(1, p_my_level)
	my_world_rank = p_my_world_rank
	player_count = 4 if p_player_count == 4 else 2
	game_mode = p_game_mode if p_game_mode in ["discpool", "freestyle"] else "classic"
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
	# Shuffled cycle of cartoon icons for the waiting slot —
	# the ones unlocked at my level, like the real opponent
	# (similar level) could be wearing. No face pictures.
	_search_faces.clear()
	for i in range(AvatarCatalog.unlocked_count(my_level)):
		_search_faces.append(AvatarCatalog.path_at(i))
	_search_faces.shuffle()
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
			av.set_person(my_name, my_level, my_seat, my_world_rank, Save.effective_avatar_id())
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
		if not _search_faces.is_empty():
			av2.set_searching_face(String(_search_faces[placeholder_index % _search_faces.size()]))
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
		var pgm := String(payload.get("game_mode", "classic"))
		game_mode = pgm if pgm in ["discpool", "freestyle"] else "classic"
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
			"level": int(payload.get("opp_level", 1)),
			"world_rank": int(payload.get("opp_world_rank", 0)), "stake": int(payload.get("opp_stake", 0)), "seat": 1}}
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
	# Dec 17 (user): on my own phone I am ALWAYS on the LEFT and
	# the opponent on the RIGHT, whatever seat/breaker the match
	# gave me — re-seat the cards before filling them (the match
	# HUD follows the same rule, so VS and match agree).
	var my_team_seats: Array = [my_seat] if player_count == 2 else [my_seat, (my_seat + 2) % 4]
	var opp_team_seats: Array = [1 - my_seat] if player_count == 2 else [(my_seat + 1) % 4, (my_seat + 3) % 4]
	for i in range(mini(_left_cards.size(), my_team_seats.size())):
		_left_cards[i]["seat"] = int(my_team_seats[i])
	for i in range(mini(_right_cards.size(), opp_team_seats.size())):
		_right_cards[i]["seat"] = int(opp_team_seats[i])
	for card in _left_cards + _right_cards:
		var av: AvatarView = card["view"]
		var nm: Label = card["name_label"]
		var seat := int(card["seat"])
		if seat == my_seat:
			av.set_person(my_name, my_level, seat, my_world_rank, Save.effective_avatar_id())
			nm.text = my_name
		elif by_seat.has(seat):
			var op: Dictionary = by_seat[seat]
			var op_level := int(op.get("level", 1))
			av.set_person(String(op.get("name", "Player")), op_level, seat,
				int(op.get("world_rank", payload.get("opp_world_rank", 0))),
				AvatarCatalog.validated_peer_id(
					String(op.get("avatar_id", "")), op_level))
			if op.has("flag_stripes"):
				av.set_identity(av.avatar_id,
					op.get("flag_stripes", []), bool(op.get("flag_vertical", false)),
					String(op.get("flag_kind", "")))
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

var _anim_t := 0.0
var _ring_accum := 0.0

func _process(delta: float) -> void:
	if debug_frozen:
		return
	state_t += delta
	# Dec 15 (user 11:27): rings rotate + sparkle, pics breathe,
	# VS emblem shines (pulse + sparkle flash) in every state.
	_anim_t += delta
	# Dec 16 freeze fix: ring redraws at ~30 fps, not every frame.
	_ring_accum += delta
	if _ring_accum >= QualityManager.anim_step():
		_ring_accum = 0.0
		for card in _left_cards + _right_cards:
			var av: AvatarView = card["view"]
			av.ring_angle = _anim_t * 0.9
			av._layout_pic()
			av.queue_redraw()
	if _emblem != null:
		var pulse := 1.0 + 0.035 * sin(_anim_t * 3.2)
		_emblem.scale = Vector2(pulse, pulse)
		var shine := 0.92 + 0.14 * (0.5 + 0.5 * sin(_anim_t * 4.6))
		_emblem.modulate = Color(shine, shine, shine * 0.96)
	if _sparkle_label != null and state != State.SEARCHING:
		var ph2 := fmod(_anim_t, SPARKLE_PERIOD_S)
		_sparkle_label.modulate.a = 1.0 if ph2 < SPARKLE_FLASH_S else 0.25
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
				# Tick on every picture change (user Dec 15).
				var sfx_tick := get_node_or_null("/root/Sfx")
				if sfx_tick != null and sfx_tick.has_method("ui_tick"):
					sfx_tick.ui_tick()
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
			_chest_pop = clampf(state_t / 0.45, 0.0, 1.0)
			_lid_open = clampf(state_t / (BURST_S * 0.8), 0.0, 1.0)
			_apply_chest()
			_set_pot_count(0.4 * clampf(state_t / BURST_S, 0.0, 1.0))
			if state_t >= BURST_S:
				_start_rain()
		State.RAIN:
			_step_rain(delta)
			_lid_open = 1.0
			_chest_pop = 1.0
			_apply_chest()
			_set_pot_count(0.4 + 0.6 * clampf(state_t / RAIN_S, 0.0, 1.0))
			if state_t >= RAIN_S:
				_form_pile()
		State.PILE:
			_lid_open = 1.0
			_chest_pop = 1.0
			_apply_chest()
			if _coin_layer != null:
				_coin_layer.flash = maxf(0.0, 1.0 - state_t * 2.0)
				_coin_layer.rays = maxf(0.0, 1.0 - state_t * 1.5)
				_coin_layer.queue_redraw()

## Lid hinge-open + mouth glow + chest pop-in (Dec 15 12:38).
func _apply_chest() -> void:
	if _chest == null:
		return
	var pop := 0.82 + 0.18 * clampf(_chest_pop, 0.0, 1.0)
	_chest.scale = Vector2(pop, pop)
	if _chest_lid != null:
		var e := _lid_open * _lid_open * (3.0 - 2.0 * _lid_open) # smoothstep
		_chest_lid.rotation = -0.22 * e
		_chest_lid.scale = Vector2(1.0, 1.0 - 0.16 * e)
		_chest_lid.position = Vector2(-10.0 * e, -16.0 * e)
	if _chest_glow != null:
		_chest_glow.open_amt = _lid_open
		_chest_glow.queue_redraw()

## Pot number counts/collects as coins fall in (gold Cinzel).
func _set_pot_count(frac: float) -> void:
	if _pot_label == null:
		return
	var shown := int(round(float(pot_total) * clampf(frac, 0.0, 1.0)))
	_pot_label.text = "◉ %s" % fmt_coins(shown)
	_pot_label.modulate.a = clampf(0.25 + frac, 0.0, 1.0)

func _avatar_centre(av: AvatarView) -> Vector2:
	var global_c := av.get_global_rect().get_center()
	if _coin_layer == null:
		return global_c
	return _coin_layer.get_global_transform().affine_inverse() * global_c

func _start_burst() -> void:
	state = State.BURST
	state_t = 0.0
	_lid_open = 0.0
	_chest_pop = 0.0
	if _chest != null:
		_chest.visible = true
	_apply_chest()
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
	# Steer every coin into a centre column falling INTO the
	# open chest mouth (pile_point); the burst scatter is over.
	for c in _coin_layer.coins:
		c["vel"] = Vector2.ZERO
		c["lane"] = randf_range(-64.0, 64.0)
		c["pos"] = Vector2(
			_coin_layer.pile_point.x + float(c["lane"]),
			_coin_layer.pile_point.y - randf_range(200.0, 500.0))
	_coin_layer.queue_redraw()

func _step_rain(delta: float) -> void:
	if _coin_layer == null:
		return
	for c in _coin_layer.coins:
		var p: Vector2 = c["pos"]
		# Fall fast into the chest mouth; x converges to centre,
		# coin shrinks with depth as it drops in, then a fresh
		# coin starts at the top of the column (collecting).
		var lane: float = float(c.get("lane", 0.0))
		var depth := clampf((_coin_layer.pile_point.y - p.y) / 320.0, 0.15, 1.0)
		var target_x: float = _coin_layer.pile_point.x + lane * depth
		p = Vector2(lerpf(p.x, target_x, clampf(delta * 5.0, 0.0, 1.0)), p.y + 700.0 * delta)
		if p.y >= _coin_layer.pile_point.y + 4.0:
			c["lane"] = randf_range(-64.0, 64.0)
			p = Vector2(_coin_layer.pile_point.x + float(c["lane"]),
				_coin_layer.pile_point.y - randf_range(280.0, 460.0))
			c["r"] = randf_range(13.0, 19.0)
		elif p.y > _coin_layer.pile_point.y - 70.0:
			c["r"] = maxf(7.0, float(c["r"]) - 26.0 * delta)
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
	var rows := [[-40, 2], [-20, 4], [0, 5], [20, 4], [40, 2], [-28, -12], [0, -15], [29, -12], [0, -28]]
	for off in rows:
		_coin_layer.pile.append(pp + Vector2(float(off[0]), float(off[1])))
	_coin_layer.coins.clear()
	_coin_layer.sparkles.clear() # burst sparkles end with the burst
	_coin_layer.flash = 1.0
	_coin_layer.rays = 1.0
	_set_pot_count(1.0)
	_lid_open = 1.0
	_chest_pop = 1.0
	if _chest != null:
		_chest.visible = true
	_apply_chest()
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
			_chest_pop = 1.0
			_lid_open = 0.55
			_apply_chest()
			_set_pot_count(0.2)
		"rain":
			if not payload.is_empty():
				show_found(payload)
			_start_burst()
			_start_rain()
			for i in range(5):
				_step_rain(0.09)
			state_t = 0.45
			_chest_pop = 1.0
			_lid_open = 1.0
			_apply_chest()
			_set_pot_count(0.68)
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
