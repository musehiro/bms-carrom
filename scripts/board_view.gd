class_name BoardView
extends Node2D

## Draws the whole carrom board: wood, markings, pockets, coins, striker,
## aim guide and pocketing puffs. All procedural — no image assets.

var pieces: Array = []
# Dec 17 (user physics spec) + Dec 18 smoothness: render
# interpolation. Physics runs at a fixed 120 Hz and snapshots
# prev_pos each step; drawing lerps prev_pos -> pos by the
# engine's own physics interpolation fraction, so motion is
# smooth on any refresh rate (60/90/120 Hz) even on a full-power
# shot. The old alpha was wall-clock time since the last step:
# physics steps arrive in bursts at the start of a render frame,
# so that alpha jumped around frame to frame and a fast piece
# visibly stuttered/backtracked by up to a whole step (~17 px at
# hard max speed). Engine.get_physics_interpolation_fraction()
# (verified present in Godot 4.3) is the fraction the engine
# itself uses between the last two physics states — monotonic in
# real time, never backwards. Render-only: physics state, rules
# and online replay never read the interpolated position.
# interp_active is set by Match only while a shot is rolling
# (placement/drag draws the exact pos).
var interp_active := false
# Test seam: >= 0 pins the interpolation fraction (deterministic
# verify); -1 = the engine's live fraction.
var interp_fraction_override := -1.0

func render_pos(p: Dictionary) -> Vector2:
	var pos: Vector2 = p["pos"]
	if not interp_active or not p.has("prev_pos"):
		return pos
	var prev: Vector2 = p["prev_pos"]
	if prev.distance_squared_to(pos) > 1600.0:
		return pos # teleported (placement/resync): never smear
	var alpha := interp_fraction_override
	if alpha < 0.0:
		alpha = Engine.get_physics_interpolation_fraction()
	return prev.lerp(pos, clampf(alpha, 0.0, 1.0))
# F2: the static board (wood, frame, markings, grain, pockets) is
# rendered ONCE into a SubViewport texture and blitted each frame;
# only pieces, aim, puffs, the pocket glow and labels redraw. The
# setter re-renders the cache whenever the board theme changes.
var board_id := "classic":
	set(v):
		board_id = v
		_invalidate_static()
var striker_id := "classic"
# v10-equipment: the equipped puck finish (gloss only — the piece
# base colours NEVER change, one-colour rule), striker trail, and
# pocket rim. Set by the match controller from Save via
# apply_equipment(); defaults are the classic set. The pocket rim
# lives in the cached static board, so changing it re-renders the
# cache (apply_equipment calls _invalidate_static).
var puck_id := "classic"
var trail_id := "none"
var pocket_id := "classic"
var _trail: Array = [] # {pos, life, max, color} — fading striker trail
## v10.8 fire effects (boss, 2026-12-08): a striker bought with coins
## burns — fire aura + fire trail + impact flash. The free white starter
## (price 0) stays plain. The expensive ones also get the trajectory
## preview in the aim guide. Prices are post-x100 (see save_data).
const FIRE_TRAJECTORY_MIN_PRICE := 1500000 # Golden Striker and above (Dec 12 prices)
var _fire_trail: Array = [] # {pos, life, max} — fading fire trail
var _fire_flash: Array = [] # {pos, life, max} — impact bursts
var _disc_spin := 0.0 # Dec 15 v126: the disc spins as it travels
# Dec 18 (user 12:02-12:03): the disc effect is a TAIL, never a
# static ring/circle fixed around the disc. The tail streams
# BEHIND the disc, swaying as it curls/rotates smoothly around;
# at rest its anchor slowly rotates around the disc so it keeps
# swaying in place, moving it trails opposite the velocity, and
# on a hit the smoothed anchor swings round to the new heading
# instead of snapping. Angle/length/time advance on the render
# clock in _process (delta), never from wall-clock in _draw, so
# the sway is frame-rate independent and smooth at any refresh.
var _tail_time := 0.0
var _tail_angle := 0.0 # smoothed anchor direction (tail side)
var _tail_idle_angle := 0.0 # slowly rotating anchor at rest
var _tail_len := 0.0 # smoothed tail length
var _tail_ready := false

## v10.8 premium striker tiers. Fire = any striker bought with coins
## (price > 0). Trajectory = the expensive ones (Golden Striker and
## above, price >= 500000). The free white starter gets neither.
## Equipped puck set number (puckset01..20); 1 for classic/unknown.
func _puck_set_number() -> int:
	if puck_id.begins_with("puckset"):
		return maxi(1, int(puck_id.trim_prefix("puckset")))
	return 1

func _striker_price() -> int:
	return int(ShopData.striker_by_id(striker_id).get("price", 0))

## Dec 15 v126 (user): each disc's effect is its own — the fire
## disc (Crimson Flame) burns with flames; every other disc spins
## and sparkles in its own colour. (Supersedes "every paid striker
## burns": the trail now belongs to the disc, not the price.)
func striker_number() -> int:
	if striker_id.begins_with("striker") and striker_id.length() == 9:
		return int(striker_id.right(2))
	return 1

func striker_has_fire() -> bool:
	return striker_number() == 3 or striker_id == "crimson"

static func disc_colour(n: int) -> Color:
	var named := [Color(0.95, 0.92, 0.85), Color(1.0, 0.78, 0.25),
		Color(1.0, 0.42, 0.08), Color(0.92, 0.22, 0.30),
		Color(0.45, 0.55, 1.0), Color(1.0, 0.85, 0.35),
		Color(0.65, 0.90, 1.0), Color(1.0, 0.35, 0.45),
		Color(0.25, 0.95, 0.60), Color(0.30, 0.55, 1.0),
		Color(0.75, 0.45, 1.0), Color(1.0, 0.65, 0.55),
		Color(0.85, 0.88, 0.95), Color(1.0, 0.62, 0.20),
		Color(0.20, 0.90, 0.80), Color(0.95, 0.80, 0.40),
		Color(1.0, 0.70, 0.30), Color(1.0, 0.55, 0.75),
		Color(1.0, 0.80, 0.30), Color(0.95, 0.75, 0.85)]
	if n >= 1 and n <= named.size():
		return named[n - 1]
	return Color(1.0, 0.8, 0.3)

func striker_effect_colour() -> Color:
	return disc_colour(striker_number())

## Dec 17 night (user, screenshot 5917): every bought disc has
## its OWN aim — arrow style, head shape, shaft width, dot
## spacing/size/colour, a length bonus from its Aim stat, and
## angle features that grow with the disc: tier 1 coin-path
## angle, tier 2 + striker deflection angle, tier 3 + coin
## cushion-rebound angle, tier 4 + contact angle arc and the
## nearest-pocket direction tick. The free disc keeps the
## normal red->yellow arrow and white dots of screenshot 5917.
## Dec 18 (user): the beginner/free disc gets ~5 dots FIXED —
## levelling up never adds dots or arrow length. Paid discs
## gradually get MORE dots (+1 per disc, 6..24) on top of the
## growing angle features above, so a better disc is what
## lengthens the guide, never the player's level.
## Pure, so tests pin that all 20 profiles are distinct.
static func aim_profile(id: String) -> Dictionary:
	var idx := 0
	if id.begins_with("striker") and id.length() == 9:
		idx = clampi(int(id.right(2)) - 1, 0, 19)
	else:
		idx = int({"classic": 0, "ivory": 1, "crimson": 2,
			"golden": 5, "shadow": 4, "bms_gold": 16,
			"diamond": 19}.get(id, 0))
	var styles := ["normal", "sun", "flame", "ruby", "moon",
		"crown", "frost", "crystal", "emerald", "sapphire",
		"amethyst", "rose", "silver", "dragon", "peacock",
		"compass", "lion", "lotus", "amber", "fleur"]
	var aim_stat := float(ShopData.striker_by_id(id).get("aim", 100))
	var tier := 0
	if idx >= 15:
		tier = 4
	elif idx >= 10:
		tier = 3
	elif idx >= 5:
		tier = 2
	elif idx >= 1:
		tier = 1
	return {
		"index": idx, "style": styles[idx],
		"colour": disc_colour(idx + 1),
		"length_bonus": maxf(0.0, aim_stat - 100.0) * 0.35,
		"angle_tier": tier,
		"head_shape": idx % 4,
		"head_len": 16.0, # Dec 19 Gemini
		"head_half": 10.0 + float(idx % 4) * 1.3,
		"shaft_w": 6.2 + float(idx % 3) * 0.9,
		"dot_spacing": 14.0, # Dec 19 Gemini
		"dot_r": 3.2, # Dec 19 Gemini
		# Dec 19 night (user, arrow-pressure order): dot count
		# is the disc's own fixed count — free disc 5, paid
		# discs +1 each (6..24); level never adds dots. Dots
		# ride past the arrow tip over any piece in the way.
		"dot_count": 5 + idx,
		"coin_path_len": 80.0 + float(idx) * 9.0,
		"deflect_len": 60.0 + float(idx) * 7.0,
		"rebound_len": 50.0 + float(idx) * 6.0,
	}

func striker_has_trajectory() -> bool:
	return _striker_price() >= FIRE_TRAJECTORY_MIN_PRICE

## Dec 16 evening (user), effect reshaped Dec 18 (user): the
## disc effect has three states and is a swaying TAIL, never a
## static ring around the disc. Idle (placed, not aiming): the
## disc's own tail sways behind it, its anchor slowly rotating
## around the disc. Aiming (pulling): effect OFF completely —
## no tail, no ring, no aura (the power bar below the board
## shows the pull). Released / moving / hitting: the tail
## streams behind the disc opposite its travel, lengthening
## with speed and swinging smoothly round on every hit, drawn
## under the pieces so it never hides the disc or the coins.
## Pure, so tests pin the state rule; aim_visible is the aiming
## signal for local, bot and remote aiming alike, and it clears
## on release, cancel and turn reset, so the idle tail always
## comes back by itself.
static func disc_effect_state(aiming: bool, speed: float) -> String:
	if aiming:
		return "aiming"
	if speed > 60.0:
		return "moving"
	return "idle"

## A bought disc type (price > 0) wears its own richer tail;
## the free white starter keeps a short plain tail.
func disc_is_bought() -> bool:
	return _striker_price() > 0

## Dec 18 (user): every disc gets its OWN tail — its own style,
## colour pair, strand count, length, width, sway speed/depth,
## curl and idle rotation (direction alternates per disc). The
## free disc keeps a short plain gold tail; bought discs grow
## longer/richer tails. Pure, so tests pin all 20 distinct.
static func tail_profile(id: String) -> Dictionary:
	var idx := 0
	if id.begins_with("striker") and id.length() == 9:
		idx = clampi(int(id.right(2)) - 1, 0, 19)
	else:
		idx = int({"classic": 0, "ivory": 1, "crimson": 2,
			"golden": 5, "shadow": 4, "bms_gold": 16,
			"diamond": 19}.get(id, 0))
	var styles := ["pearl", "sun", "flame", "ruby", "moon",
		"crown", "frost", "crystal", "emerald", "sapphire",
		"amethyst", "rose", "silver", "dragon", "peacock",
		"compass", "lion", "lotus", "amber", "fleur"]
	var col := disc_colour(idx + 1)
	var col2 := col.lightened(0.45)
	if idx == 2: # Crimson Flame: orange root to yellow tip
		col = Color(1.0, 0.42, 0.08)
		col2 = Color(1.0, 0.85, 0.25)
	return {
		"index": idx, "style": styles[idx] + "-tail",
		"colour": col, "colour2": col2,
		"strands": 1 + (idx % 3) if idx > 0 else 1,
		"base_len": 44.0 + float(idx) * 2.6,
		"width": 9.0 + float(idx % 5) * 1.5,
		"sway_amp": 0.22 + float(idx % 6) * 0.04,
		"sway_freq": 3.4 + float(idx % 7) * 0.45,
		"wave": 4.2 + float(idx % 5) * 0.7,
		"curl": (0.34 + float(idx % 8) * 0.08) \
			* (1.0 if idx % 2 == 0 else -1.0),
		"idle_spin": (0.55 + float(idx) * 0.035) \
			* (1.0 if idx % 2 == 0 else -1.0),
		"sparkles": 2 + (idx % 4),
	}

## Tail length for a speed: short swaying tail at rest, longer
## the faster the disc travels (capped). Pure.
static func tail_target_length(profile: Dictionary,
		speed: float) -> float:
	return float(profile["base_len"]) \
		+ clampf(speed * 0.085, 0.0, 88.0)

## Smooth anchor swing: exponential approach along the shortest
## arc, so a hit that reverses the disc swings the tail round
## over ~0.3 s instead of flipping in one frame. Pure.
static func tail_smooth_angle(current: float, target: float,
		delta: float) -> float:
	var diff := wrapf(target - current, -PI, PI)
	# Per-frame cap too: on a slow frame the tail still swings
	# over several frames instead of jumping most of the way.
	var step := diff * (1.0 - exp(-7.0 * maxf(delta, 0.0)))
	return current + clampf(step, -0.45, 0.45)

## One strand's spine: points from just under the disc edge to
## the tip. The direction curls as it goes out (curl * s^2) and
## sways with a travelling sine (time * freq - s * wave), the
## sway growing toward the tip like a real tail — never a ring,
## never fixed: at any two moments the tip sits elsewhere.
## Pure, so tests pin behind/sway/curl.
static func tail_spine(center: Vector2, anchor_angle: float,
		length: float, time: float, profile: Dictionary,
		strand: int = 0, disc_r: float = 20.0) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var n := 18
	var phase := float(strand) * 2.1
	var spread := float(strand) - float(int(profile["strands"]) - 1) * 0.5
	for i in range(n):
		var t := float(i) / float(n - 1)
		var ang := anchor_angle + spread * 0.16 \
			+ float(profile["curl"]) * t * t \
			+ sin(time * float(profile["sway_freq"]) \
				- t * float(profile["wave"]) + phase) \
			* float(profile["sway_amp"]) * t
		var dist := disc_r * 0.45 + t * length
		pts.append(center + Vector2.from_angle(ang) * dist)
	return pts

## Ribbon half-width along the tail: full at the root, tapering
## to a point at the tip, with a soft bulge just behind the
## disc. Pure.
static func tail_half_width(t: float,
		profile: Dictionary) -> float:
	var taper := pow(clampf(1.0 - t, 0.0, 1.0), 0.75)
	var bulge := 0.75 + 0.45 * sin(PI * clampf(t * 1.2, 0.0, 1.0))
	return maxf(0.5, float(profile["width"]) * taper * bulge)

## Dec 16 night (user videos ac8b + 71b7, watched frame by
## frame): pulling the disc back behaves like his video, in
## our own art. Idle: tight glow only (above). Small pull:
## just a yellow arrowhead at the disc + a white dotted line
## to the target, inside a small dotted-outline circle.
## Pulling more: the glow is OFF, a big faint shaded circle
## with a dotted outline grows around the disc, a red ->
## orange -> yellow arrow grows from the disc toward the
## target up to its normal fixed max (screenshot 5917 rule
## below), white dots march on past the arrowhead to the coin,
## and a short dark dotted line trails BEHIND the disc
## showing the pull. Release/cancel: all of it vanishes at
## once (aim_visible clears) and the wave trail takes over.
## This is NOT the banned red power ring: the circle is a
## faint shade + dotted outline, never red, never tight.
## Pure, so tests pin the growth rule.
## Dec 17 night (user, screenshot 5917 — supersedes the
## arrow-to-the-coin growth): the arrow has a NORMAL FIXED
## maximum length, like the screenshot. A near target makes
## it shorter, a far target longer, but it adjusts SLOWLY
## (damped curve vs distance, and the drawn length creeps
## toward a new target instead of jumping — aim_slow_adjust).
## Dec 18 (user, supersedes the dots-to-the-coin and the
## +1px/level rules): the beginner/free disc shows ~5 dots
## FIXED past the arrowhead and levelling up adds NOTHING —
## no extra dots, no extra arrow length, at any level. Paid
## discs gradually show more dots (aim_profile dot_count,
## +1 per disc up to 24) plus their angle features and a
## small arrow length bonus. Pull power is what lengthens
## the arrow: a small pull is arrowhead-only, a full pull
## reaches the fixed max, growing smoothly in between. The
## dots ride past the arrowhead, so the whole guide length
## grows with the pull; dots never pass the coin (a near
## coin simply fits fewer of them).
# Dec 19 Gemini aim (user order, video 6574, values from his
# Gemini exchange): native _draw only, no sprites.
const AIM_MAX_PULL := 110.0
const AIM_MAX_GUIDE := 260.0
const AIM_DOT_SPACING := 14.0
const AIM_DOT_R := 3.2
const AIM_ARROW_MIN := 26.0
const AIM_ARROW_MAX := 95.0
const AIM_ARROW_START := 18.0
const AIM_HEAD_LEN := 16.0
const AIM_BASE_MAX := AIM_ARROW_START + AIM_ARROW_MAX # tip dist, free disc

static func gemini_aim_spec() -> Dictionary:
	return {"max_pull_distance": AIM_MAX_PULL,
		"max_guide_length": AIM_MAX_GUIDE,
		"dot_spacing": AIM_DOT_SPACING, "dot_radius": AIM_DOT_R,
		"arrow_min": AIM_ARROW_MIN, "arrow_max": AIM_ARROW_MAX,
		"arrow_start": AIM_ARROW_START, "head_len": AIM_HEAD_LEN,
		"circle_fill_alpha": 0.18, "circle_arc_alpha": 0.35,
		"back_dot_start": 18.0, "back_dot_r": 2.5,
		"back_dot_spacing": 11.0, "back_dot_alpha": 0.7,
		"guide_dot_alpha": 0.95, "guide_start_past_tip": 10.0}

## Whole-arrow colour by power: yellow -> orange below 50%,
## orange -> red above 50% (Dec 19 Gemini).
static func aim_power_colour(power: float) -> Color:
	var pw := clampf(power, 0.0, 1.0)
	var yellow := Color(1.0, 0.85, 0.10)
	var orange := Color(1.0, 0.50, 0.05)
	var red := Color(1.0, 0.12, 0.05)
	if pw < 0.5:
		return yellow.lerp(orange, pw * 2.0)
	return orange.lerp(red, (pw - 0.5) * 2.0)

static func aim_max_len(level: int, id: String = "classic") -> float:
	# Level deliberately unused; paid disc length bonus kept as
	# a tier extra on top of the Gemini 95 max arrow.
	return AIM_BASE_MAX + float(aim_profile(id)["length_bonus"])

## One slow step of the drawn arrow max toward its new distance
## target (kept; paced by time, not frames).
static func aim_slow_adjust(prev: float, target: float, delta: float = 1.0 / 60.0) -> float:
	if prev <= 0.0:
		return target
	var d := clampf(delta, 0.0, 0.05)
	return prev + clampf((target - prev) * (1.0 - exp(-7.7 * d)), -240.0 * d, 240.0 * d)

## Dec 19 night (user, 23:11 arrow-pressure order): arrow and
## dot length depend ONLY on pull-back pressure (and the disc's
## own bonus/count) — NEVER on distance to the nearest piece.
## A piece right in front of the disc must not shorten the
## arrow: at full pull the tip reaches its full length drawn
## OVER that piece, so a close piece can still be aimed at.
## hit_dist is kept in the signature for callers/tests and for
## the angle features, but it no longer clamps tip or guide.
static func aim_pull_geometry(power: float, _hit_dist: float,
		level: int = 1, id: String = "classic",
		max_override: float = -1.0, assist: bool = false) -> Dictionary:
	var pw := clampf(power, 0.0, 1.0)
	var prof := aim_profile(id)
	var bonus := float(prof["length_bonus"])
	var arrow_len := AIM_ARROW_MIN + pw * (AIM_ARROW_MAX - AIM_ARROW_MIN + bonus)
	var tip := AIM_ARROW_START + arrow_len
	# White guide: the disc's fixed dot count (free 5, paid
	# 6..24, level adds nothing; aim-assist at least 10),
	# starting 10 past the tip, every 14, drawn over pieces.
	var dots_visible := int(prof["dot_count"])
	if assist:
		dots_visible = maxi(dots_visible, 10)
	var dot_start := tip + 10.0
	var guide_end := dot_start + float(dots_visible - 1) * AIM_DOT_SPACING
	var guide_len := guide_end
	return {
		"circle_r": AIM_MAX_PULL,
		"tip_dist": tip,
		"arrow_len": arrow_len,
		"arrow_start": AIM_ARROW_START,
		"head_len": AIM_HEAD_LEN,
		"dot_count": dots_visible,
		"dots_visible": dots_visible,
		"dot_spacing": AIM_DOT_SPACING,
		"dot_r": AIM_DOT_R,
		"dots_len": maxf(0.0, guide_len - tip),
		"guide_len": guide_len,
		"guide_end": guide_end,
		"back_len": pw * AIM_MAX_PULL,
		"max_len": aim_max_len(level, id),
		"desired_max": aim_max_len(level, id),
		"tip_max": aim_max_len(level, id),
		"max_pull": AIM_MAX_PULL,
		"max_guide": AIM_MAX_GUIDE,
		"power_colour": aim_power_colour(pw),
	}

## Impact burst for a premium striker's hit: an expanding orange
## flash + a white-hot core, drawn by _draw. Called by the match
## controller when a piece is first struck. No-op for the free striker.
func spawn_fire_flash(pos: Vector2) -> void:
	if not striker_has_fire():
		return
	_fire_flash.append({"pos": pos, "life": 0.4, "max": 0.4})
	if _fire_flash.size() > 6:
		_fire_flash.remove_at(0)
# Full-screen warm backdrop + glow behind the board (match only). The home
# mini board must NOT draw it: it is scaled/offset and would paint over the
# title and top bar drawn before it.
var draw_backdrop := true
# Dec 15: match screen draws the board image as a TextureRect
# (Node2D draw_texture_rect rendered it white in the cache/main
# draw); pockets still draw here on the physics centres.
var draw_board_image := true
# Optional photo backdrop (match screen only): when set, the wood-table
# photo replaces the procedural gradient + halo behind the board.
var backdrop_texture: Texture2D = null
## v9 theme — the in-game background is the same light wood everywhere:
## the match screen sets backdrop_texture to the light-wood photo, and
## the procedural fallback below uses these same light-wood tones, so
## no mode ever shows a dark backdrop behind the board.
const LIGHT_WOOD_TOP := Color(0.96, 0.93, 0.88) # pale ivory wood
const LIGHT_WOOD_BOTTOM := Color(0.83, 0.78, 0.69) # warm sand wood
# Labelled diagram (home only): English part names with leader lines so new
# players learn the board — Striker, White coin, Black coin, Queen, Pocket,
# Base line, Centre circle, Diagonal (Buddhika, 2026-11-22).
var show_labels := false
# Dec 16 (user): HowTo diagram — draw the board directly (the static
# cache texture rendered WHITE in the scaled HowTo window, so only
# labels showed on white). Diagram mode skips the cache + board image
# and code-draws surface/markings/pockets under the labels.
var diagram_mode := false

# Base-lane geometry (ICF Laws, 74 cm board, 612 px = 74 cm -> 8.2703 px/cm):
# outer line 10.15 cm from the frame edge; the two parallel lines 3.18 cm
# apart; base circles 3.18 cm diameter, centred between the lines, closing
# each lane end — exactly 2 per corner, 8 total, with a clear gap between
# the pair at a corner (~1.27 cm between the circles, ICF). v4 drew the
# circles at the line ends (±194 px) with the lines 34 px apart, so the
# pair nearly touched and looked cut in half; v5 uses the real geometry.
const BASE_LANE_OUTER_PX := 84.0 # 10.15 cm from the frame edge
const BASE_LANE_GAP_PX := 26.3 # 3.18 cm between the two parallel lines
const BASE_CIRCLE_R := 13.0 # 3.18 cm diameter -> 13.0 px radius
const BASE_LANE_HALF_LEN := 194.0 # half the 47 cm lane

## ICF base-lane geometry in board-local coords: o1 (outer line offset),
## o2 (inner line offset), oc (lane centreline), end_off (circle centre
## distance from the lane middle along the lane).
static func base_lane_geometry() -> Dictionary:
	var half := CarromPhysics.SURFACE_HALF
	var o1 := half - BASE_LANE_OUTER_PX
	var o2 := o1 - BASE_LANE_GAP_PX
	var oc := (o1 + o2) / 2.0
	var end_off := o2 - BASE_CIRCLE_R
	return {"o1": o1, "o2": o2, "oc": oc, "end_off": end_off}

## The 8 base-circle centres (board-local), 2 per corner — used by the
## geometry test (count + pair gap) and shared with the renderer so the
## test and the drawing can never drift apart.
static func base_circle_centers() -> Array:
	var c := CarromPhysics.BOARD_CENTER
	var g := base_lane_geometry()
	var oc: float = g["oc"]
	var end_off: float = g["end_off"]
	var out: Array = []
	for side in range(4):
		var rot: float = [0.0, PI, PI / 2.0, -PI / 2.0][side]
		var xform := Transform2D(rot, c)
		for px in [-end_off, end_off]:
			out.append(xform * Vector2(px, oc))
	return out

# Aim guide state (set by the match controller each frame while aiming).
var aim_visible := false
var aim_from := Vector2.ZERO
var aim_dir := Vector2.UP
var aim_power := 0.0
var aim_mode := "full" # full | basic | off
var aim_assist := false
var _aim_max_smooth := -1.0 # slow-adjust state (screenshot 5917)
var _aim_desired_max := -1.0 # distance target _draw last asked for
var pocket_glow := -1
# Dec 15 (user 10:50-10:51): pocketed pieces STAY VISIBLE inside
# the pocket they fell into — much smaller/thinner than board
# size, stacking one on another as more fall, queen included
# small among the other colours. [{kind, pocket}] in fall order.
var pocketed_stack: Array = []

func add_to_pocket(kind: String, pocket_idx: int) -> void:
	if kind == "striker":
		return # a pocketed striker is a foul, it never stays in
	pocketed_stack.append({"kind": kind, "pocket": clampi(pocket_idx, 0, 3)})
	queue_redraw()

func remove_from_pocket(kind: String) -> void:
	# A returned coin (foul/queen cover) leaves the pocket stack.
	for i in range(pocketed_stack.size() - 1, -1, -1):
		if String(pocketed_stack[i]["kind"]) == kind:
			pocketed_stack.remove_at(i)
			queue_redraw()
			return

func clear_pockets() -> void:
	pocketed_stack.clear()
	queue_redraw()

## Dec 21: the four visual pockets, drawn exactly on the
## physics centres (see _draw). A dark bronze cup (r38) covers
## the board painting's own hole wherever that painting put it;
## inside it the black hole is POCKET_R (d46, the ICF size the
## user set) with a fine gold rim, so the hole the player sees,
## the yellow aim ring and the capture centre/radius all agree.
## Pure geometry shared with the verify test.
static func pocket_visual_spec() -> Dictionary:
	return {"cup_r": 38.0, "hole_r": CarromPhysics.POCKET_R,
		"ring_r": CarromPhysics.POCKET_R + 4.0}

func _draw_aligned_pockets() -> void:
	var spec := pocket_visual_spec()
	var rim_c: Color = EquipmentData.pocket_by_id(pocket_id)["rim"]
	for c in CarromPhysics.pocket_centers():
		var p: Vector2 = c
		# Soft shadow, then the bronze cup over the painted hole.
		draw_circle(p + Vector2(2, 3), float(spec["cup_r"]) + 1.5, Color(0, 0, 0, 0.45), true, -1.0, true)
		draw_circle(p, float(spec["cup_r"]), Color(0.13, 0.08, 0.04), true, -1.0, true)
		draw_circle(p, float(spec["cup_r"]) - 4.0, Color(0.19, 0.12, 0.06), true, -1.0, true)
		draw_arc(p, float(spec["cup_r"]) - 1.0, 0, TAU, 40, Color(rim_c, 0.65), 1.5, true)
		# The hole itself: deep black, net shading inside.
		draw_circle(p, float(spec["hole_r"]), Color(0.01, 0.01, 0.01), true, -1.0, true)
		draw_arc(p, float(spec["hole_r"]) - 5.0, 0, TAU, 32, Color(1, 1, 1, 0.10), 1.5, true)
		draw_arc(p, float(spec["hole_r"]) - 11.0, 0, TAU, 28, Color(1, 1, 1, 0.07), 1.5, true)
		# Gold rim exactly on the hole edge + a light catch.
		draw_arc(p, float(spec["hole_r"]) + 1.0, 0, TAU, 40, Color(0.95, 0.76, 0.30, 0.95), 2.5, true)
		draw_arc(p, float(spec["hole_r"]) - 1.0, PI * 1.15, PI * 1.75, 16, Color(1, 1, 1, 0.55), 2.5, true)

## Small stacked pieces inside each pocket hole. Board coin r=16,
## pocket r=19 — these draw at r=6.5 (half board size, thin),
## each next piece offset up-left so the stack reads as pieces
## piled in the hole, newest on top.
func _draw_pocket_stacks() -> void:
	if pocketed_stack.is_empty():
		return
	var centers := CarromPhysics.pocket_centers()
	var per_pocket := [0, 0, 0, 0]
	for entry in pocketed_stack:
		var pi := int(entry["pocket"])
		var n := int(per_pocket[pi])
		per_pocket[pi] = n + 1
		var kind := String(entry["kind"])
		var base: Color = piece_palette(kind, striker_id)["base"]
		if kind == "white" or kind == "black":
			var pset: Dictionary = _puck_set()
			base = pset["white"] if kind == "white" else pset["black"]
		# Stack: spiral offsets inside the hole, rising slightly.
		var ang := float(n) * 2.4
		var rad := minf(1.5 + float(n) * 1.3, 6.5)
		# Dec 21: the drawn hole is exactly on the physics centre,
		# so the stack sits in that same hole, no inward shift.
		var pos: Vector2 = centers[pi] + Vector2(cos(ang), sin(ang)) * rad + Vector2(0, -float(n) * 0.7)
		var r := 8.0 # much smaller than board coin r=13, still readable in the hole
		draw_circle(pos + Vector2(1, 1.5), r, Color(0, 0, 0, 0.55), true, -1.0, true)
		draw_circle(pos, r, base, true, -1.0, true)
		draw_circle(pos + Vector2(-r * 0.32, -r * 0.32), r * 0.34, base.lightened(0.35), true, -1.0, true)
		draw_arc(pos, r, 0, TAU, 24, base.darkened(0.35), 1.2, true)
# True when it is the local player's turn: the striker gets a glowing
# orange halo (classic carrom look). Set by the match controller.
var your_turn := false
# v9-match: the first-match tutorial hides the coins (empty board) while
# it teaches slider positioning; the striker stays visible.
var hide_coins := false

## v9-match: the ACTIVE striker's glow-ring colour — GOLD on the local
## player's side, a clearly different GREEN/TEAL on the opponent's
## side (the ring renders for whichever side's turn it is, on that
## side's baseline). Pure function so tests can pin the two colours.
static func striker_glow_color(is_local_turn: bool) -> Color:
	return Color(1.0, 0.78, 0.20) if is_local_turn else Color(0.20, 0.85, 0.60)

## Dec 16 (user 10:03): the glow ring was a bit too big next
## to the disc, so players judged the disc size including the
## ring. The glow now comes FROM the disc itself, tight to
## its rim — a bright rim line + a whisper of halo, never an
## oversized separate ring — so the true disc size is clear
## for aiming. Sparkle/shine stay. Pure, so tests pin it:
## nothing glows more than 4 px past the disc edge.
static func striker_glow_radii(r: float) -> Dictionary:
	return {"rim": r + 1.0, "halo": r + 3.0, "aura_max": r + 4.0,
		"sparkle": r + 2.0}

## Dec 19 Gemini piece quality (user order): carved concentric
## grooves, soft fixed contact shadow, golden active-disc ring,
## board vignette. Pure specs so tests pin the exact values.
## Grooves are SAME-colour shading (one-colour-per-piece rule):
## a darker groove + lighter ridge of the face's own colour.
static func piece_groove_radii(r: float) -> Array:
	return [r * 0.80, r * 0.62, r * 0.42]

static func piece_shadow_spec(kind: String) -> Dictionary:
	return {"offset": Vector2(3.5, 4.5) if kind == "striker" else Vector2(3, 4),
		"scale": 1.05, "alpha": 0.38}

static func active_disc_glow_spec(t_sec: float) -> Dictionary:
	var pulse := sin(t_sec * 3.2)
	return {"color": Color(1.0, 0.722, 0.188), # #FFB830
		"scale": 1.0 + 0.06 * pulse, "alpha": 0.75 + 0.20 * pulse}

## Glow only while it is his turn and the disc is ready / being
## dragged / aimed (near-still); off while it travels (the tail
## is the moving effect) and off on the opponent's turn.
static func active_disc_glow_on(is_your_turn: bool, speed: float) -> bool:
	return is_your_turn and speed < 8.0

static func board_vignette_spec() -> Dictionary:
	return {"edge_alpha": 0.14, "centre_alpha": 0.05, "steps": 10}

var _grain: Array = []
var _puffs: Array = []
# Dec 19 (user): pocket flower/sparkle burst REMOVED - not
# quality. Pocket puff, stack, sound and capture stay.
var _font: Font

# F2 static-board cache: the painter is a second BoardView living
# inside _static_vp; it draws the static board once (UPDATE_ONCE)
# and the main view blits its texture. The cache rect is the frame
# rect grown by STATIC_MARGIN so the drop shadows (which spill up
# to ~37 px past the frame) are inside the texture, not clipped.
# _is_static_painter stops the painter building its own nested cache.
const STATIC_MARGIN := 40.0
var _is_static_painter := false
var _static_vp: SubViewport = null
var _static_painter: BoardView = null
var _static_dirty := true
# F2 proof counter: how many times the static painter actually drew.
# Must stay 1 across frames (2 after one theme change) — if it grew
# every frame the cache would be a re-render, not a cache.
var _static_draws := 0

## v10-equipment: apply the equipped set from Save. The pocket rim
## is baked into the static-board cache, so this re-renders it.
func apply_equipment(p_puck_id: String, p_trail_id: String, p_pocket_id: String) -> void:
	# Keep the 20-set ids (puckset01..20) as-is for the sparkle
	# rule; old named sets normalise through EquipmentData.
	puck_id = p_puck_id if p_puck_id.begins_with("puckset") else EquipmentData.puck_by_id(p_puck_id)["id"]
	trail_id = EquipmentData.trail_by_id(p_trail_id)["id"]
	pocket_id = EquipmentData.pocket_by_id(p_pocket_id)["id"]
	_trail.clear()
	_invalidate_static()

func _cache_rect() -> Rect2:
	var c := CarromPhysics.BOARD_CENTER
	var half := CarromPhysics.SURFACE_HALF
	var frame := CarromPhysics.FRAME
	return Rect2(c - Vector2(half + frame, half + frame), Vector2(2.0 * (half + frame), 2.0 * (half + frame))).grow(STATIC_MARGIN)

func _invalidate_static() -> void:
	_static_dirty = true
	if _static_painter != null:
		_static_painter.board_id = board_id
		# v10-equipment: the painter draws the pockets + pieces, so
		# it needs the same equipped rim / finish as the main view.
		_static_painter.pocket_id = pocket_id
		_static_painter.puck_id = puck_id
		# The painter never queue_redraw()s itself (its _process
		# early-returns by design) — mark its canvas dirty so the
		# one-shot viewport update has something new to draw.
		_static_painter.queue_redraw()
	if _static_vp != null:
		# Re-arm the one-shot render. The mode property stays
		# UPDATE_ONCE after the first render in Godot 4.3, and setting
		# it to the value it already has does NOT re-trigger — so flip
		# through DISABLED first to force the change.
		_static_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_static_vp.render_target_update_mode = SubViewport.UPDATE_ONCE

# Graphics-quality tier (Grok plan step 6, adapted to 2D): the extra
# glow/shadow/grain layers below are skipped on low-end GPUs so the
# board stays fast on cheap phones. Detected once, in _ready, from the
# GPU name — an empty name (headless/editor) means full quality.
var quality_low := false
const GRAIN_HIGH := 44
const GRAIN_LOW := 26
# Dec 19 lag fix (user phone freezes/lags in match): the GPU-name
# list above cannot know his phone, so quality also adapts from
# MEASURED frame time while pieces roll — sustained slow frames
# drop to the low tier (fewer shadow/groove/trail layers), very
# slow frames to minimal (no groove ridges/sparkles). One-way
# per match: never oscillates, look returns next match if the
# phone is actually fast. Pure render choice, physics untouched.
var quality_minimal := false
var _perf_accum := 0.0
var _perf_frames := 0
# Dec 19: per-frame lookup caches. _draw_piece called
# EquipmentData.puck_by_id() TWICE per piece per frame (string
# parsing + a fresh Dictionary for puckset ids) and the tail
# rebuilt its whole profile Dictionary every frame — pure
# allocation churn in the frame loop. Cached by id; the id
# compare is one string check per draw.
var _pset_cache: Dictionary = {}
var _pset_cache_id := "\u0001none"
var _tail_prof_cache: Dictionary = {}
var _tail_prof_cache_id := "\u0001none"

func _puck_set() -> Dictionary:
	if _pset_cache_id != puck_id:
		_pset_cache = EquipmentData.puck_by_id(puck_id)
		_pset_cache_id = puck_id
	return _pset_cache

func _tail_prof() -> Dictionary:
	if _tail_prof_cache_id != striker_id:
		_tail_prof_cache = tail_profile(striker_id)
		_tail_prof_cache_id = striker_id
	return _tail_prof_cache

# F12: widened low-end detection. Entry parts added: Adreno 710/720
# and Mali-G68/G78. Two fixes in one: (a) the old "Adreno 5"/"Adreno 6"
# tags never matched a real GL_RENDERER string, which reads
# "Adreno (TM) 540" — so the "(TM)" forms are listed too, and the old
# families finally match; (b) a bare "Adreno 7" substring would wrongly
# catch the Adreno 730/740 flagships (8 Gen 1/2), so the entry 71x/72x
# parts are listed explicitly and 730/740 stay full quality.
static func is_low_end_gpu_name(adapter: String) -> bool:
	if adapter == "":
		return false
	var low := ["Adreno 5", "Adreno 6", "Adreno (TM) 5", "Adreno (TM) 6", "Adreno (TM) 710", "Adreno (TM) 720", "Mali-G31", "Mali-G52", "Mali-G57", "Mali-G68", "Mali-G78", "Mali-T", "PowerVR GE8"]
	for tag in low:
		if tag in adapter:
			return true
	return false

func _is_low_end_gpu() -> bool:
	return is_low_end_gpu_name(RenderingServer.get_video_adapter_name())

## Dec 19 night crash-again: start on a tier the phone can
## actually hold. The GPU-name list cannot know his phone and
## the frame sampler only reacted AFTER slow frames; a low-RAM
## phone (Redmi A3 class, 3 GB) now starts low, 2 GB-class
## minimal, instead of freezing its way down. Pure function of
## physical RAM bytes (0 = unknown -> full, desktop/headless).
static func quality_tier_for_ram(physical_bytes: int) -> String:
	if physical_bytes <= 0:
		return "full"
	if physical_bytes <= 2600 * 1024 * 1024:
		return "minimal"
	if physical_bytes <= 3600 * 1024 * 1024:
		return "low"
	return "full"

func _ready() -> void:
	# Dec 16 night (board clear, no blur): anisotropic mipmap
	# filtering for the board image, striker art and every
	# code-drawn line/piece edge in this view.
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_font = preload("res://art/royal/Cinzel-Bold.ttf")
	quality_low = _is_low_end_gpu()
	var ram_tier := quality_tier_for_ram(int(OS.get_memory_info().get("physical", 0)))
	if ram_tier == "low" or ram_tier == "minimal":
		quality_low = true
	if ram_tier == "minimal":
		quality_minimal = true
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	var grain_count := GRAIN_LOW if quality_low else GRAIN_HIGH
	for i in range(grain_count):
		var x := CarromPhysics.BOARD_CENTER.x - CarromPhysics.SURFACE_HALF + rng.randf() * 2.0 * CarromPhysics.SURFACE_HALF
		_grain.append({"x": x, "amp": rng.randf_range(2.0, 7.0), "phase": rng.randf() * TAU, "dark": rng.randf_range(0.03, 0.07)})
	if not _is_static_painter and not diagram_mode:
		_build_static_cache()

## F2: build the off-screen static renderer. The painter draws the
## static board in board-local coords, shifted so the cache rect's
## top-left lands at the SubViewport origin; the main view then blits
## the texture back at the cache rect. Same seed => identical grain.
func _build_static_cache() -> void:
	var rect := _cache_rect()
	_static_vp = SubViewport.new()
	_static_vp.size = Vector2i(int(rect.size.x), int(rect.size.y))
	_static_vp.transparent_bg = true
	_static_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_static_vp)
	_static_painter = BoardView.new()
	_static_painter._is_static_painter = true
	# Dec 16 night (board clear, no blur): when the match shows
	# the hi-res board as its own TextureRect (draw_board_image
	# false), the cache must NOT paint its own board — the
	# 760px cache blit over the hi-res image was a blur layer.
	# The painter then caches only the soft drop shadows + the
	# gold frame edge.
	_static_painter.draw_board_image = draw_board_image
	_static_painter.board_id = board_id
	_static_painter.pocket_id = pocket_id
	_static_painter.puck_id = puck_id
	_static_painter.draw_backdrop = false
	_static_painter.show_labels = false
	_static_painter.position = -rect.position
	_static_vp.add_child(_static_painter)
	_static_dirty = false

func spawn_puff(pos: Vector2, color: Color, _kind: String = "") -> void:
	# Only the soft pocket puff. Dec 19: no flower-like
	# sparkle-mote burst / rim flash when a piece drops in.
	_puffs.append({"pos": pos, "life": 0.35, "max": 0.35, "color": color})

func _process(delta: float) -> void:
	# F2: the static painter never re-renders on its own — it only
	# redraws when _invalidate_static() re-arms UPDATE_ONCE.
	if _is_static_painter:
		return
	# Dec 19 adaptive quality (see quality_minimal): sample frame
	# time in blocks of 45; a slow block drops one tier.
	# Dec 19 night crash-again: sample in EVERY phase, not only
	# while a shot rolls — his freeze was already there at board
	# entry / aiming, where the old sampler never looked, so the
	# tier never dropped. Delta clamped so one backgrounding
	# hitch cannot fake a slow block. A fast phone (16 ms
	# blocks) keeps the full look exactly as before.
	if not quality_minimal:
		_perf_accum += minf(delta, 0.1)
		_perf_frames += 1
		if _perf_frames >= 45:
			var avg := _perf_accum / float(_perf_frames)
			_perf_accum = 0.0
			_perf_frames = 0
			if avg > 0.034:
				quality_low = true
				quality_minimal = true
			elif avg > 0.024:
				quality_low = true
	for i in range(_puffs.size() - 1, -1, -1):
		_puffs[i]["life"] -= delta
		if _puffs[i]["life"] <= 0.0:
			_puffs.remove_at(i)
	# v10-equipment: fade the striker trail.
	for i in range(_trail.size() - 1, -1, -1):
		_trail[i]["life"] -= delta
		if _trail[i]["life"] <= 0.0:
			_trail.remove_at(i)
	# v10.8 fire: fade the fire trail and the impact flashes.
	for i in range(_fire_trail.size() - 1, -1, -1):
		_fire_trail[i]["life"] -= delta
		if _fire_trail[i]["life"] <= 0.0:
			_fire_trail.remove_at(i)
	for i in range(_fire_flash.size() - 1, -1, -1):
		_fire_flash[i]["life"] -= delta
		if _fire_flash[i]["life"] <= 0.0:
			_fire_flash.remove_at(i)
	# The disc spins while it slides (reference video), faster the
	# faster it travels; it settles when the disc stops.
	for p in pieces:
		if String(p["kind"]) == "striker" and bool(p["active"]):
			var spd := (p.get("vel", Vector2.ZERO) as Vector2).length()
			if spd > 30.0:
				_disc_spin += delta * spd / 26.0
			# Dec 18 tail: advance sway clock, anchor and length
			# on the render clock. Moving/hitting: anchor target
			# is directly behind the velocity; the smoothed
			# anchor swings round on a hit, never snaps. Idle:
			# the anchor slowly rotates around the disc (each
			# disc its own speed/direction) so the tail keeps
			# swaying around it, never fixed in one place.
			var tprof := _tail_prof()
			_tail_time += delta * (1.0 + clampf(spd / 550.0, 0.0, 1.6))
			_tail_idle_angle += delta * float(tprof["idle_spin"])
			var target_angle := _tail_idle_angle
			if spd > 60.0:
				target_angle = (p.get("vel", Vector2.ZERO) as Vector2).angle() + PI
			if not _tail_ready:
				_tail_angle = target_angle
				_tail_len = tail_target_length(tprof, spd)
				_tail_ready = true
			else:
				_tail_angle = tail_smooth_angle(_tail_angle, target_angle, delta)
				_tail_len = lerpf(_tail_len,
					tail_target_length(tprof, spd),
					1.0 - exp(-6.0 * delta))
			# Dec 18 smoothness: trail points spawn HERE, paced by
			# distance travelled (one per ~10 px at the interpolated
			# render position), not inside _draw — _draw ran at
			# whatever rate redraws landed, so a fast shot's trail
			# bunched/stretched with the frame rate and sat ahead of
			# the interpolated disc. Distance pacing is identical
			# at every refresh rate and speed.
			if spd > 60.0:
				var rp := render_pos(p)
				if _trail.is_empty() or rp.distance_to(_trail[_trail.size() - 1]["pos"]) >= 15.0:
					var ecol := striker_effect_colour()
					if trail_id != "none":
						ecol = EquipmentData.trail_by_id(trail_id)["color"]
					_trail.append({"pos": rp, "life": 0.6, "max": 0.6,
						"color": ecol, "seed": randf() * TAU})
					if _trail.size() > 26:
						_trail.remove_at(0)
	# Dec 18: aim-length focus adjustment advances on the render
	# clock (delta), never inside _draw (frame-rate dependent).
	if aim_visible and _aim_desired_max > 0.0:
		_aim_max_smooth = aim_slow_adjust(_aim_max_smooth, _aim_desired_max, delta)
	# Dec 17 page/button lag: the dynamic layer (backdrop +
	# static blit + board image + every piece) redrew at full
	# refresh even while the board sat idle waiting for a turn,
	# heating the GPU and stealing frame time from taps. Full
	# rate only while something actually moves or the player
	# aims. Dec 19 night: idle is only the disc glow pulse
	# (~0.5 Hz), so ~12 fps is visibly identical and gives a
	# low-end GPU most of its frame back while waiting.
	if _needs_full_rate_redraw():
		_idle_redraw_accum = 0.0
		queue_redraw()
	else:
		_idle_redraw_accum += delta
		if _idle_redraw_accum >= IDLE_REDRAW_SECONDS:
			_idle_redraw_accum = 0.0
			queue_redraw()

var _idle_redraw_accum := 0.0
const IDLE_REDRAW_SECONDS := 0.083 # ~12 fps idle glow pulse

## True while a redraw every frame is visible: pieces rolling,
## aim guide up (marching dots + drag), pocket glow, or any
## fading effect alive. Pure read of current state.
func _needs_full_rate_redraw() -> bool:
	if aim_visible and aim_mode != "off":
		return true
	if pocket_glow >= 0:
		return true
	if not _puffs.is_empty() or not _trail.is_empty() \
			or not _fire_trail.is_empty() or not _fire_flash.is_empty():
		return true
	for p in pieces:
		if bool(p.get("active", false)) \
				and (p.get("vel", Vector2.ZERO) as Vector2).length_squared() > 1.0:
			return true
	return false

var _board_tex_cache := {}
## Dec 16: board texture cached per id — _draw runs every frame
## and must never load()/format paths in the frame loop.
## Dec 16 night (user: board clear, no blur, like his videos):
## in-play board is art/boards20h — the same boards_clean2 art
## at 1440px, lossless + mipmaps. The 720px boards20c texture
## was upscaled ~1.4x on a 1080p phone (bilinear blur) and its
## ETC2 VRAM compression smeared the thin lines. boards20c
## stays for shop thumbnails only, so just ONE hi-res board is
## ever resident (freeze-safe).
func _board_texture() -> Texture2D:
	var clean_id := board_id if (board_id.begins_with("board") and board_id.length() == 7) else "board01"
	if not _board_tex_cache.has(clean_id):
		_board_tex_cache[clean_id] = load("res://art/boards20h/%s.jpg" % clean_id) as Texture2D
	return _board_tex_cache[clean_id]

func _draw() -> void:
	# F2: the static painter draws the board once off-screen; this
	# view blits the cached texture and draws only the moving parts.
	if _is_static_painter:
		_static_draws += 1
		_draw_static()
		return
	var c := CarromPhysics.BOARD_CENTER
	var half := CarromPhysics.SURFACE_HALF
	var frame := CarromPhysics.FRAME
	# (surf/frame/line/accent live in _draw_static now.)

	# Full-screen backdrop (v11 lighting: calm warm-neutral ivory ->
	# sand, NOT vivid teal — the wood board is the hero now; the
	# interior stays bright, just without garish competing colour).
	if draw_backdrop:
		var bg_rect := Rect2(Vector2(-200, -200), Vector2(1120, 2100))
		if backdrop_texture != null:
			# Photo backdrop (match screen): the wood table carries the
			# light, so the gradient + halo are skipped entirely.
			draw_texture_rect(backdrop_texture, bg_rect, false)
		else:
			var top_col := LIGHT_WOOD_TOP
			var bot_col := LIGHT_WOOD_BOTTOM
			var strips := 28
			for i in range(strips):
				var t := float(i) / float(strips - 1)
				var strip := Rect2(bg_rect.position + Vector2(0, bg_rect.size.y * float(i) / strips), Vector2(bg_rect.size.x, bg_rect.size.y / strips + 1.0))
				draw_rect(strip, top_col.lerp(bot_col, t))
			# Soft warm halo behind the board (one warm tone only, very
			# faint — replaces the old magenta + blue + gold glow rings).
			for i in range(3):
				draw_circle(c, half + frame + 180.0 - float(i) * 35.0, Color(1.0, 0.88, 0.62, 0.03), true, -1.0, true)
			# Wider, even fainter halo so the board sits in a pool of warm
			# light (skipped on low-end GPUs).
			if not quality_low:
				draw_circle(c, half + frame + 250.0, Color(1.0, 0.88, 0.62, 0.02), true, -1.0, true)
	# Static board: one blit of the cached render (F2). Fallback:
	# no cache yet (not in the tree) — draw it directly, old behaviour.
	if _static_vp != null:
		draw_texture_rect(_static_vp.get_texture(), _cache_rect(), false)
		_static_dirty = false
	else:
		_draw_static()
	# Dec 15: draw the selected clean board image here in the main
	# draw too — inside the one-shot static cache it rendered
	# white (texture not ready on the cache's single render).
	var btex2 := _board_texture() if (draw_board_image and not diagram_mode) else null
	if btex2 != null:
		var fr2 := Rect2(c - Vector2(half + frame, half + frame), Vector2(2.0 * (half + frame), 2.0 * (half + frame)))
		draw_texture_rect(btex2, fr2, false)
		draw_rect(fr2, Color(0.95, 0.78, 0.32), false, 4.0)
	# Dec 19 Gemini: subtle board vignette over the playing
	# surface (darker edges, lighter centre), board art untouched.
	# Draw order: board < vignette < glow/aim < shadows < pieces.
	if not diagram_mode:
		_draw_board_vignette(c, half)
	# Dec 21 (user photo 6783): the board paintings put their
	# holes at a slightly different place on every board, so the
	# yellow ring sat offset/cut against the painted hole and a
	# piece over the painting did not fall. The visual hole is
	# now drawn here, exactly on the physics centre at POCKET_R
	# (d46), its cup covering the painted hole; the yellow aim
	# ring is concentric with it. Hole, ring and capture centre
	# are one and the same point at all 4 pockets.
	_draw_aligned_pockets()
	# Pocket glow (animated pulse — dynamic, never in the cache).
	if pocket_glow >= 0:
		var pockets := CarromPhysics.pocket_centers()
		var pp: Vector2 = pockets[pocket_glow]
		var t := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 150.0)
		draw_arc(pp, CarromPhysics.POCKET_R + 4.0, 0, TAU, 40, Color(1.0, 0.85, 0.3, 0.55 + 0.45 * t), 3.0, true)
	# Dec 15 v126 (user, reference videos): the disc leaves a trail
	# effect around it while playing — flames for the fire disc,
	# colour motes for every other disc, each in its own colour.
	# An equipped trail colour still tints it when one is chosen.
	# Trail points spawn in _process (distance-paced, Dec 18).
	for tp in _trail:
		var k := float(tp["life"]) / float(tp["max"])
		var tpos: Vector2 = tp["pos"]
		# Dec 18 (user): NO rings anywhere in the disc effect —
		# the old expanding wave rings are gone. What remains
		# behind the shot is the swaying tail (drawn below,
		# under the pieces) plus these fading ember/sparkle
		# motes along the path the disc just travelled.
		if striker_has_fire():
			# Flame: outer ember + hot core + a licking tongue.
			draw_circle(tpos, 16.0 * k + 4.0, Color(1.0, 0.45, 0.08, 0.5 * k), true, -1.0, true)
			draw_circle(tpos, 8.0 * k + 2.0, Color(1.0, 0.85, 0.25, 0.75 * k), true, -1.0, true)
			var fa := float(tp.get("seed", 0.0)) + Time.get_ticks_msec() / 90.0
			var tip := tpos + Vector2(cos(fa), sin(fa) - 0.7) * (14.0 * k + 4.0)
			draw_line(tpos, tip, Color(1.0, 0.55, 0.1, 0.6 * k), 5.0, true)
		else:
			# Sparkle trail in the disc's own colour: soft glow dot
			# plus a twinkling 4-point star.
			draw_circle(tpos, 11.0 * k + 3.0, Color(tp["color"], 0.30 * k), true, -1.0, true)
			var tw := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 70.0 + float(tp.get("seed", 0.0)) * 3.0)
			var sr := (4.0 + 7.0 * tw) * k
			var scol := Color(tp["color"], 0.85 * k)
			draw_line(tpos + Vector2(-sr, 0), tpos + Vector2(sr, 0), scol, 2.5, true)
			draw_line(tpos + Vector2(0, -sr), tpos + Vector2(0, sr), scol, 2.5, true)
			draw_circle(tpos, 2.2 * k, Color(1, 1, 1, 0.8 * k), true, -1.0, true)
	# v10.8 impact flashes: expanding orange ring + white-hot core.
	for fl in _fire_flash:
		var flk := float(fl["life"]) / float(fl["max"])
		var fr := (1.0 - flk) * 46.0 + 10.0
		draw_circle(fl["pos"], fr, Color(1.0, 0.5, 0.1, 0.40 * flk), true, -1.0, true)
		# Dec 18: burst spokes, never a ring.
		for si in range(8):
			var sa := TAU * float(si) / 8.0 + fr * 0.02
			draw_line(fl["pos"] + Vector2.from_angle(sa) * fr * 0.35,
				fl["pos"] + Vector2.from_angle(sa) * fr,
				Color(1.0, 0.85, 0.3, 0.9 * flk), 3.5, true)
		draw_circle(fl["pos"], fr * 0.45, Color(1.0, 0.95, 0.6, 0.8 * flk), true, -1.0, true)
	# Dec 18 (user): the disc's swaying tail, under the pieces.
	_draw_disc_tail()
	# Pocketed pieces visible small + stacked in the holes.
	_draw_pocket_stacks()
	# Dec 16 night (user video 71b7): the faint pull circle +
	# dotted outline + behind-disc pull dots sit UNDER the
	# pieces, exactly like the video; arrow + white dots are
	# drawn on top in _draw_aim_guide.
	if not aim_visible:
		_aim_max_smooth = -1.0
		_aim_desired_max = -1.0
	if aim_visible and aim_mode != "off":
		_draw_pull_circle()
	# Coins + striker (tutorial step 1 hides the coins — empty board).
	# Dec 19 draw order: glow/aim, then ALL contact shadows, then
	# faces — a shadow never paints over a neighbouring piece.
	var visible: Array = []
	for p in pieces:
		if not p["active"]:
			continue
		if hide_coins and String(p["kind"]) != "striker":
			continue
		visible.append(p)
	_draw_active_disc_glow(visible)
	for p in visible:
		_draw_piece_shadow(p)
	for p in visible:
		_draw_piece(p)
	# Dec 15 (user): puck sets 3-20 sparkle in play, colour-matched
	# to the set; sets 1-2 stay plain. Twinkling 4-point stars ride
	# each coin, phase-shifted per piece so they never blink together.
	var set_no := _puck_set_number()
	if set_no >= 3 and not hide_coins and not quality_minimal:
		var scol := Color.from_hsv(fmod(0.08 + float(set_no) * 0.055, 1.0), 0.55, 1.0)
		var tt := Time.get_ticks_msec() / 1000.0
		var idx := 0
		for p in pieces:
			idx += 1
			if not p["active"] or String(p["kind"]) == "striker":
				continue
			var ph := tt * 2.6 + float(idx) * 1.37
			var tw := 0.5 + 0.5 * sin(ph)
			if tw < 0.35:
				continue
			var sp: Vector2 = render_pos(p) + Vector2(cos(ph * 0.7), sin(ph * 0.7)) * 13.0
			var r := 3.0 + 5.0 * tw
			var a := 0.75 * tw
			draw_line(sp + Vector2(-r, 0), sp + Vector2(r, 0), Color(scol, a), 2.0, true)
			draw_line(sp + Vector2(0, -r), sp + Vector2(0, r), Color(scol, a), 2.0, true)
			draw_circle(sp, 1.8, Color(1, 1, 1, a), true, -1.0, true)
	# Puffs.
	for puff in _puffs:
		var k := float(puff["life"]) / float(puff["max"])
		draw_circle(puff["pos"], (1.0 - k) * 26.0 + 6.0, Color(puff["color"], k * 0.7), true, -1.0, true)
		draw_circle(puff["pos"], (1.0 - k) * 14.0 + 3.0, Color(1, 1, 1, k * 0.5), true, -1.0, true)
	# Dec 18 (user): arrow + dots draw LAST, over the pieces
	# (striker, coins, sparkles, puffs) — never hidden behind
	# a coin the guide crosses. Only diagram labels sit above.
	if aim_visible and aim_mode != "off":
		_draw_aim_guide()
	# Labelled diagram (home only, drawn last so pills sit on top).
	if show_labels:
		_draw_labels()

## F2: everything that never moves — frame, wood, grain, markings,
## centre, pockets (without the animated glow). Drawn once by the
## static painter into the cache texture; identical pixels to the
## old every-frame _draw, because it IS the old _draw code, moved.
func _draw_static() -> void:
	var board: Dictionary = ShopData.board_by_id(board_id)
	var c := CarromPhysics.BOARD_CENTER
	var half := CarromPhysics.SURFACE_HALF
	var frame := CarromPhysics.FRAME
	var surf: Color = board["surface"]
	var surf2: Color = board["surface2"]
	var frame_c: Color = board["frame"]
	var line_c: Color = board["line"]
	var accent: Color = board["accent"]
	# Frame (rosewood) with a soft drop shadow under the whole board.
	var frame_rect := Rect2(c - Vector2(half + frame, half + frame), Vector2(2.0 * (half + frame), 2.0 * (half + frame)))
	# Dec 16 night: match mode (draw_board_image false) — the
	# hi-res TextureRect under this view IS the board; the
	# static cache must never paint over it (neither a low-res
	# board blit nor the shadow fills, which used to hide under
	# the board image inside the cache and would darken the
	# whole board). Only the shadow spill OUTSIDE the frame
	# (four strips per layer) + the gold frame edge are cached.
	if not draw_board_image and not diagram_mode:
		var layers: Array = [[8.0, Vector2(5, 7), 0.30], [16.0, Vector2(7, 10), 0.16]]
		if not quality_low:
			layers.append([24.0, Vector2(9, 13), 0.08])
		for layer in layers:
			var outer: Rect2 = frame_rect.grow(float(layer[0]))
			outer.position += layer[1]
			var col := Color(0, 0, 0, float(layer[2]))
			# Strips of `outer` that lie outside frame_rect.
			draw_rect(Rect2(outer.position, Vector2(outer.size.x, frame_rect.position.y - outer.position.y)), col)
			draw_rect(Rect2(Vector2(outer.position.x, frame_rect.end.y), Vector2(outer.size.x, outer.end.y - frame_rect.end.y)), col)
			draw_rect(Rect2(Vector2(outer.position.x, frame_rect.position.y), Vector2(frame_rect.position.x - outer.position.x, frame_rect.size.y)), col)
			draw_rect(Rect2(Vector2(frame_rect.end.x, frame_rect.position.y), Vector2(outer.end.x - frame_rect.end.x, frame_rect.size.y)), col)
		draw_rect(frame_rect, Color(0.95, 0.78, 0.32), false, 4.0)
		return
	# Soft drop shadow under the whole board: three layers, farthest
	# faintest, so the edge falls off gently instead of a hard step.
	if not quality_low:
		var shadow_far2 := frame_rect.grow(24.0)
		shadow_far2.position += Vector2(9, 13)
		draw_rect(shadow_far2, Color(0, 0, 0, 0.08))
	var shadow_far := frame_rect.grow(16.0)
	shadow_far.position += Vector2(7, 10)
	draw_rect(shadow_far, Color(0, 0, 0, 0.16))
	var shadow_near := frame_rect.grow(8.0)
	shadow_near.position += Vector2(5, 7)
	draw_rect(shadow_near, Color(0, 0, 0, 0.30))
	# Dec 14/15: the selected NEW clean board (boards_clean2 set,
	# hi-res art/boards20h since Dec 16 night) IS the board in
	# play — frame + surface + markings in one image, never the
	# old code-drawn wooden board. Any retired old board id
	# falls back to board01.
	var btex := null if diagram_mode else _board_texture()
	if btex != null:
		draw_texture_rect(btex, frame_rect, false)
		draw_rect(frame_rect, Color(0.95, 0.78, 0.32), false, 4.0)
		# Dec 15 (user): NO code-drawn pocket circles over his
		# board image — only the board's own pockets show. The
		# old black/red overlays sat offset from the real holes.
		return
	draw_rect(frame_rect, frame_c)
	# Polished rosewood: a warm lighter band toward the inner edge, so the
	# frame reads as varnished wood instead of a flat brown border.
	var inner_band := Rect2(frame_rect.position + Vector2(6, 6), frame_rect.size - Vector2(12, 12))
	draw_rect(inner_band, Color(frame_c.r * 1.25, frame_c.g * 1.22, frame_c.b * 1.18, 0.55))
	# Crisp highlight/shadow pair on the frame edge: light catches the top
	# and left, shadow falls on the bottom and right (polished bevel).
	var tl := frame_rect.position
	var tr := frame_rect.position + Vector2(frame_rect.size.x, 0)
	var br := frame_rect.position + frame_rect.size
	var bl := frame_rect.position + Vector2(0, frame_rect.size.y)
	draw_line(tl, tr, Color(1.0, 0.88, 0.62, 0.55), 2.0, true)
	draw_line(tl, bl, Color(1.0, 0.88, 0.62, 0.55), 2.0, true)
	draw_line(tr, br, Color(0, 0, 0, 0.35), 2.0, true)
	draw_line(bl, br, Color(0, 0, 0, 0.35), 2.0, true)
	# Strong gold inner trim: dark gold underlay for a crisp edge, then the
	# bright gold line (4 px, up from 3).
	draw_rect(frame_rect, Color(0.45, 0.28, 0.08, 0.65), false, 5.5)
	draw_rect(frame_rect, Color(0.95, 0.78, 0.32), false, 4.0)
	var surf_rect := Rect2(c - Vector2(half, half), Vector2(2.0 * half, 2.0 * half))
	draw_rect(surf_rect, surf)
	# Richer wood: each plank gets its own tone (deterministic variation).
	var tones := [1.0, 0.90, 1.08, 0.94, 1.06, 0.88]
	for i in range(6):
		var x0 := c.x - half + float(i) * (2.0 * half / 6.0)
		var base_col: Color = surf2 if i % 2 == 0 else surf
		var t: float = tones[i]
		draw_rect(Rect2(x0, c.y - half, 2.0 * half / 6.0, 2.0 * half), Color(base_col.r * t, base_col.g * t, base_col.b * t))
		# Thin separator between planks (v5 polish: reads as real boards).
		if i > 0:
			draw_line(Vector2(x0, c.y - half), Vector2(x0, c.y + half), Color(0, 0, 0, 0.14), 1.5, true)
	# Warm centre glow, kept EVEN: three wide, faint, equal-alpha
	# circles (r300 reaches almost to the board edges) so there is no
	# hot spot in the middle and no dark corners — centre ~0.06
	# combined, mid ~0.04, edge ~0.02, instead of the old 0.10 centre.
	# One wider, fainter circle (r360) on top so the glow reaches the
	# board edges (skipped on low-end GPUs).
	if not quality_low:
		draw_circle(c, 360.0, Color(1.0, 0.88, 0.62, 0.012), true, -1.0, true)
	draw_circle(c, 300.0, Color(1.0, 0.88, 0.62, 0.02), true, -1.0, true)
	draw_circle(c, 210.0, Color(1.0, 0.88, 0.62, 0.02), true, -1.0, true)
	draw_circle(c, 120.0, Color(1.0, 0.88, 0.62, 0.02), true, -1.0, true)
	# Polished sheen: ONE broad, very faint diagonal band only (the old
	# narrow bright band is gone; alpha 0.05/0.035 -> 0.012) so the
	# wood is never washed out.
	var sheen := PackedVector2Array([
		Vector2(c.x - half + 60.0, c.y - half), Vector2(c.x + half, c.y - half),
		Vector2(c.x + half - 60.0, c.y + half), Vector2(c.x - half, c.y + half)])
	draw_colored_polygon(sheen, Color(1, 1, 1, 0.012))
	# Lacquer clearcoat, second band: another broad, even fainter
	# diagonal band, offset from the first, so the varnish reads as
	# depth rather than one flat highlight (skipped on low-end GPUs).
	if not quality_low:
		var sheen2 := PackedVector2Array([
			Vector2(c.x - half + 260.0, c.y - half), Vector2(c.x + half, c.y - half),
			Vector2(c.x + half - 260.0, c.y + half), Vector2(c.x - half, c.y + half)])
		draw_colored_polygon(sheen2, Color(1, 1, 1, 0.008))
	# Directional light pool: a large, very faint warm-white pool
	# centred up-left of the board centre, so the light has a
	# direction (top-left) instead of sitting dead-centre.
	draw_circle(c + Vector2(-90, -110), 340.0, Color(1.0, 0.96, 0.86, 0.02), true, -1.0, true)
	# Wood grain (fine vertical wavy lines, matching the vertical planks):
	# thin dark pore + a faint light ridge beside it, so it reads as wood
	# without muddying the surface.
	for g in _grain:
		var pts := PackedVector2Array()
		for y in range(0, 25):
			var py := c.y - half + float(y) * (2.0 * half / 24.0)
			pts.append(Vector2(g["x"] + sin(float(y) * 0.5 + g["phase"]) * g["amp"], py))
		draw_polyline(pts, Color(0.0, 0.0, 0.0, g["dark"] * 0.7), 1.0, true)
		var pts2 := PackedVector2Array()
		for pt in pts:
			pts2.append(pt + Vector2(2.5, 0))
		draw_polyline(pts2, Color(1.0, 0.9, 0.7, g["dark"] * 0.4), 1.0, true)
	# Surface border shadow + inner gold line. Shadow kept light
	# (alpha 0.25 -> 0.10, width 4.0 -> 3.0) so the board edges no
	# longer go dark; the thin gold inner line is unchanged and crisp.
	draw_rect(surf_rect, Color(0, 0, 0, 0.10), false, 3.0)
	draw_rect(surf_rect.grow(3.0), Color(0.85, 0.68, 0.25, 0.8), false, 1.5)

	# Centre: two concentric circles with the red ring between them (ICF:
	# outer circle 17 cm diameter, centre spot 3.18 cm) + a solid red
	# centre spot where the queen starts.
	draw_arc(c, 70.0, 0, TAU, 64, accent, 3.0, true)
	draw_arc(c, 62.0, 0, TAU, 64, Color(accent, 0.45), 14.0, true)
	draw_arc(c, 54.0, 0, TAU, 64, accent, 3.0, true)
	# Centre sunburst (earlier look-study round 2/3): 12 pale
	# triangles radiating inside the centre circle, our own wood-tone
	# shading at low alpha — no asset, no second colour. Drawn before
	# the red centre spot so the spot covers the triangle tips.
	for ti in range(12):
		var a0 := float(ti) * TAU / 12.0
		var a1 := a0 + TAU / 24.0
		draw_colored_polygon(PackedVector2Array([c, c + Vector2(cos(a0), sin(a0)) * 52.0, c + Vector2(cos(a1), sin(a1)) * 52.0]), Color(1.0, 0.95, 0.80, 0.10))
	draw_circle(c, 13.0, accent, true, -1.0, true)
	draw_arc(c, 13.0, 0, TAU, 32, Color(0.95, 0.93, 0.88, 0.9), 2.0, true)
	# Per-board features (ChatGPT board specs, 2026-12-06): the
	# code-drawn in-game board carries the same motifs as the
	# board's PNG art — the shop card shows the art, the game
	# shows these. Drawn after the centre, before the markings.
	_draw_board_features(c, half, board)
	# Base lines + base circles + diagonal arrows (all four sides).
	_draw_side_markings(c, half, line_c, accent, 0)
	_draw_side_markings(c, half, line_c, accent, 1)
	_draw_side_markings(c, half, line_c, accent, 2)
	_draw_side_markings(c, half, line_c, accent, 3)
	# Thin diagonal lines from the centre toward each pocket (classic
	# carrom motif) — muted, never heavy; they stop short of the pocket rim.
	var pockets := CarromPhysics.pocket_centers()
	for pi in range(pockets.size()):
		var pp: Vector2 = pockets[pi]
		var pdir := (pp - c).normalized()
		draw_line(c + pdir * 78.0, pp - pdir * 36.0, Color(line_c, 0.8), 2.5, true)

	# Pockets: large, glossy, near-black with a small white highlight at
	# the top and a thin rim in the equipped colour (v10-equipment:
	# classic red by default).
	var rim_c: Color = EquipmentData.pocket_by_id(pocket_id)["rim"]
	for i in range(pockets.size()):
		var p: Vector2 = pockets[i]
		draw_circle(p, CarromPhysics.POCKET_R + 4.0, Color(0, 0, 0, 0.45), true, -1.0, true)
		draw_circle(p, CarromPhysics.POCKET_R, Color(0.02, 0.02, 0.02), true, -1.0, true)
		draw_circle(p, CarromPhysics.POCKET_R - 6.0, Color(0, 0, 0, 0.65), true, -1.0, true)
		# Crisp dark edge where the pocket meets the wood, then the rim.
		draw_arc(p, CarromPhysics.POCKET_R + 3.5, 0, TAU, 28, Color(0, 0, 0, 0.5), 1.5, true)
		draw_arc(p, CarromPhysics.POCKET_R + 2.0, 0, TAU, 28, Color(rim_c, 0.95), 2.5, true)
		draw_arc(p, CarromPhysics.POCKET_R - 2.0, 0, TAU, 24, Color(0.5, 0.4, 0.2, 0.6), 2.0, true)
		draw_arc(p, CarromPhysics.POCKET_R - 1.0, PI * 1.2, PI * 1.8, 16, Color(1, 1, 1, 0.8), 3.0, true)
		draw_circle(p + Vector2(-6, -7), 3.5, Color(1, 1, 1, 0.9), true, -1.0, true)

func _draw_side_markings(c: Vector2, half: float, line_c: Color, accent: Color, side: int) -> void:
	# side: 0 bottom, 1 top, 2 left, 3 right. ICF geometry from
	# base_lane_geometry(): outer line 10.15 cm from the edge, inner line
	# 3.18 cm above it, circles centred on the lane centreline at each
	# lane end — exactly 2 per corner with a clear gap between the pair.
	var g := base_lane_geometry()
	var len2 := BASE_LANE_HALF_LEN
	var o1: float = g["o1"]
	var o2: float = g["o2"]
	var oc: float = g["oc"]
	var end_off: float = g["end_off"]
	var rot: float = [0.0, PI, PI / 2.0, -PI / 2.0][side]
	var xform := Transform2D(rot, c)
	var p1a: Vector2 = xform * Vector2(-len2, o1)
	var p1b: Vector2 = xform * Vector2(len2, o1)
	var p2a: Vector2 = xform * Vector2(-len2, o2)
	var p2b: Vector2 = xform * Vector2(len2, o2)
	# Base lines: a soft warm underlay then the thin muted line on top —
	# thin, muted dark-red/brown, NEVER heavy black (classic carrom look).
	# ICF: 47 cm long, outer line 10.15 cm from the frame, lines 3.18 cm
	# apart — the striker touches both.
	draw_line(p1a, p1b, Color(0.35, 0.18, 0.10, 0.22), 6.0, true)
	draw_line(p1a, p1b, line_c, 3.5, true)
	draw_line(p2a, p2b, Color(0.35, 0.18, 0.10, 0.22), 6.0, true)
	draw_line(p2a, p2b, line_c, 3.5, true)
	# Red base circles: ONE per lane end, centred on the lane centreline
	# (ICF: 3.18 cm diameter) — exactly 2 per corner, 8 total, with a
	# clear gap between the pair at each corner. (v3 drew one at the end
	# of EACH line = 4 per side, so 3 clustered at each corner; v4 moved
	# them to the centreline but kept the wrong line spacing, so the pair
	# still nearly touched; v5 uses the real ICF spacing.)
	for px in [-end_off, end_off]:
		var p: Vector2 = xform * Vector2(px, oc)
		draw_circle(p, BASE_CIRCLE_R, accent, true, -1.0, true)
		draw_arc(p, BASE_CIRCLE_R + 1.0, 0, TAU, 24, Color(0.45, 0.08, 0.08, 0.6), 1.5, true)
		draw_arc(p, BASE_CIRCLE_R, 0, TAU, 24, Color(0.96, 0.94, 0.88, 0.95), 2.5, true)
	# Diagonal arrow from this side's base circle toward the NEAREST pocket
	# (one per corner, like a real board). v2 pointed sides 1 and 3 at the
	# far pocket; fixed here (side 0 -> BL, 1 -> TR, 2 -> TL, 3 -> BR).
	var pockets := CarromPhysics.pocket_centers()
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

## Labelled diagram (home only): dark pill + gold border + white text, with
## a thin gold leader line to the part. Pill positions are board-local and
## tuned for the home diagram pieces (queen centre, one white coin, one
## black coin, striker on the bottom baseline); they are drawn on top of
## the empty board areas so they never cover a labelled piece.
func _draw_labels() -> void:
	if _font == null:
		return
	var pill_style := StyleBoxFlat.new()
	pill_style.bg_color = Color(0.06, 0.07, 0.10, 0.92)
	pill_style.border_color = Color(0.83, 0.69, 0.22)
	pill_style.set_border_width_all(2)
	pill_style.set_corner_radius_all(14)
	pill_style.content_margin_left = 12
	pill_style.content_margin_right = 12
	pill_style.content_margin_top = 5
	pill_style.content_margin_bottom = 5
	# [text, pill top-left, leader target]
	var labels := [
		["Pocket", Vector2(468, 288), Vector2(628, 306)],
		["Base line", Vector2(498, 856), Vector2(556, 800)],
		["Diagonal", Vector2(148, 688), Vector2(205, 742)],
		["Centre circle", Vector2(498, 476), Vector2(428, 560)],
		["Queen", Vector2(148, 554), Vector2(344, 584)],
		["White coin", Vector2(108, 396), Vector2(224, 444)],
		["Black coin", Vector2(556, 738), Vector2(498, 726)],
		["Striker", Vector2(148, 866), Vector2(338, 800)],
	]
	for entry in labels:
		var text: String = entry[0]
		var pill_pos: Vector2 = entry[1]
		var target: Vector2 = entry[2]
		var tw := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
		var rect := Rect2(pill_pos, Vector2(tw + 24, 30))
		# Leader first (under the pill), then the pill, then the text.
		draw_line(rect.get_center(), target, Color(0.83, 0.69, 0.22, 0.9), 2.0, true)
		draw_circle(target, 4.0, Color(0.83, 0.69, 0.22), true, -1.0, true)
		draw_style_box(pill_style, rect)
		draw_string_outline(_font, rect.position + Vector2(12, 22), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 4, Color(0.14, 0.04, 0.01, 0.92))
		draw_string(_font, rect.position + Vector2(12, 22), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.96, 0.95, 0.92))

## Literal coin colours (2026-11-27): a piece must read as its NAME
## at a glance. The CLASSIC set: White = a white face, black = a
## black face — only a thin accent band and a small centre dot tell
## them apart; the face itself is never blue or gold (the old
## blue-centre white / gold-ring black read as yellow and blue on
## the board). Queen stays red with a gold star. Puck SETS recolour
## the faces (see _draw_piece's override) — each piece stays one
## solid colour, and the queen stays red whatever the set.
## Returns {base, rim, outline, dot}. Pure — the coin tests pin
## these values so the colours can never drift again.
## One colour per piece (2026-11-27, Buddhika's rule: "white means
## white, black means black — a piece can't have two kinds of
## colours"). The thin accent band and the centre dot are GONE: the
## white piece had black around it and the black piece had brown
## (gold) around it, so coins and the queen carry ONLY their base
## colour now. Depth comes from same-colour shading in _draw_piece
## and the soft drop shadow beneath — never a second colour on the
## piece. The striker is NOT a coin: it keeps its shop ring/emblem.
static func piece_palette(kind: String, striker_id: String) -> Dictionary:
	if kind == "white":
		return {"base": Color(0.98, 0.96, 0.91)} # warm ivory, not pure white (Dec 19 Gemini)
	if kind == "black":
		return {"base": Color(0.09, 0.09, 0.10)} # charcoal, not flat black (Dec 19 Gemini)
	if kind == "queen":
		return {"base": Color(0.78, 0.12, 0.16)}
	var s: Dictionary = ShopData.striker_by_id(striker_id)
	var base: Color = s.get("color", Color(0.95, 0.78, 0.28))
	var lum := 0.2126 * base.r + 0.7152 * base.g + 0.0722 * base.b
	return {"base": base, "rim": s.get("ring", Color(0.85, 0.55, 0.15)),
		"outline": Color(0.12, 0.12, 0.14) if lum > 0.45 else Color(0.96, 0.93, 0.82),
		"dot": Color(0.9, 0.35, 0.12)}

## Generated striker art (Flow 3D images, 2026-12-06), cached per id.
## Missing file -> null -> the drawn face + sun emblem (old behaviour).
var _striker_art_cache := {}
func _striker_art_texture() -> Texture2D:
	if _striker_art_cache.has(striker_id):
		return _striker_art_cache[striker_id]
	var path := "res://art/strikers20c/%s.png" % striker_id if striker_id.begins_with("striker") and striker_id.length() == 9 else "res://art/striker_%s.png" % striker_id
	var tex := load(path) as Texture2D
	_striker_art_cache[striker_id] = tex
	return tex

## Per-board features (ChatGPT board specs, 2026-12-06 — see
## ~/workspace/carrom-prep/v104-board-designs-chatgpt-2026-12-06.md):
## the in-game board is code-drawn from the same specs as its PNG
## art, as closely as code gets. The shop card shows the art; the
## game shows these motifs. Called from _draw_static after the
## centre circles/sunburst, before the side markings.
func _draw_board_features(c: Vector2, half: float, board: Dictionary) -> void:
	var accent: Color = board["accent"]
	var gold := Color(1.0, 0.80, 0.30)
	var silver := Color(0.85, 0.88, 0.92)
	match board_id:
		"classic":
			# Four-petal floral ornament around the centre (red +
			# brown rings) + a thin red pinstripe inset on the frame.
			for k in range(4):
				var a := float(k) * TAU / 4.0
				var p := c + Vector2(cos(a), sin(a)) * 88.0
				draw_circle(p, 7.0, Color(accent, 0.55), true, -1.0, true)
			draw_rect(Rect2(c - Vector2(half - 14, half - 14), Vector2(2.0 * (half - 14), 2.0 * (half - 14))), Color(accent, 0.7), false, 2.0, true)
		"mahogany":
			# Gold diamond inlays between the centre and each pocket
			# + a small gold crown emblem at the centre + a second
			# gold frame line.
			for k in range(4):
				var a := PI / 4.0 + float(k) * TAU / 4.0
				var p := c + Vector2(cos(a), sin(a)) * 170.0
				draw_colored_polygon(_diamond_points(p, 16.0), Color(gold, 0.85))
			_draw_crown(c + Vector2(0, -6), 44.0, 26.0, gold)
			draw_rect(Rect2(c - Vector2(half - 26, half - 26), Vector2(2.0 * (half - 26), 2.0 * (half - 26))), Color(gold, 0.6), false, 2.0, true)
		"midnight":
			# Eight-point silver compass star at the centre + silver
			# corner markers on the diagonals.
			draw_colored_polygon(_star_points(c, 52.0, 18.0, 8), Color(silver, 0.9))
			for k in range(4):
				var a := PI / 4.0 + float(k) * TAU / 4.0
				var p := c + Vector2(cos(a), sin(a)) * (half - 30.0)
				draw_colored_polygon(_diamond_points(p, 10.0), Color(silver, 0.8))
		"emerald":
			# Gold four-leaf clover medallion at the centre + small
			# clovers near the diagonal routes + a gold pinstripe.
			_draw_clover(c, 30.0, gold)
			for k in range(4):
				var a := PI / 4.0 + float(k) * TAU / 4.0
				var p := c + Vector2(cos(a), sin(a)) * 190.0
				_draw_clover(p, 12.0, Color(gold, 0.8))
			draw_rect(Rect2(c - Vector2(half - 14, half - 14), Vector2(2.0 * (half - 14), 2.0 * (half - 14))), Color(gold, 0.7), false, 2.0, true)
		"neon":
			# Cyber-grid: cyan circuit lines across the surface +
			# purple corner panels + a cyan energy core at the centre.
			var grid_c := Color(0.0, 0.9, 1.0, 0.10)
			var step := 80.0
			var x := c.x - half + step
			while x < c.x + half:
				draw_line(Vector2(x, c.y - half), Vector2(x, c.y + half), grid_c, 1.5, true)
				x += step
			var y := c.y - half + step
			while y < c.y + half:
				draw_line(Vector2(c.x - half, y), Vector2(c.x + half, y), grid_c, 1.5, true)
				y += step
			var pc := Color(0.55, 0.20, 0.95, 0.35)
			var ps := 90.0
			for sx in [-1.0, 1.0]:
				for sy in [-1.0, 1.0]:
					var corner := c + Vector2(sx * (half - ps / 2.0), sy * (half - ps / 2.0))
					draw_rect(Rect2(corner - Vector2(ps / 2.0, ps / 2.0), Vector2(ps, ps)), pc)
			draw_circle(c, 20.0, Color(0.0, 0.9, 1.0, 0.9), true, -1.0, true)
			draw_arc(c, 28.0, 0, TAU, 48, Color(0.65, 0.30, 1.0, 0.9), 3.0, true)
		"palace":
			# Large gold eight-point medallion + diamond centre +
			# triple gold pinstripes + corner flourishes.
			draw_colored_polygon(_star_points(c, 58.0, 24.0, 8), Color(gold, 0.9))
			draw_colored_polygon(_diamond_points(c, 12.0), Color(1.0, 0.95, 0.80, 0.95))
			for off in [14.0, 22.0, 30.0]:
				draw_rect(Rect2(c - Vector2(half - off, half - off), Vector2(2.0 * (half - off), 2.0 * (half - off))), Color(gold, 0.55), false, 1.5, true)
			for k in range(4):
				var a := PI / 4.0 + float(k) * TAU / 4.0
				var p := c + Vector2(cos(a), sin(a)) * (half - 34.0)
				draw_arc(p, 12.0, 0, TAU, 24, Color(gold, 0.7), 2.0, true)
		"signature":
			# LARGE bold BMS in a gold circular crest — the main
			# focal point, readable at gameplay size — + triple
			# gold borders + corner crest diamonds.
			draw_arc(c, 62.0, 0, TAU, 64, Color(gold, 0.95), 4.0, true)
			draw_string_outline(_font, c + Vector2(-49, 23), "BMS", HORIZONTAL_ALIGNMENT_LEFT, -1, 56, 8, Color(0.20, 0.08, 0.01, 0.9))
			draw_string(_font, c + Vector2(-52, 20), "BMS", HORIZONTAL_ALIGNMENT_LEFT, -1, 56, Color(1.0, 0.84, 0.30))
			for off in [18.0, 28.0, 38.0]:
				draw_rect(Rect2(c - Vector2(half - off, half - off), Vector2(2.0 * (half - off), 2.0 * (half - off))), Color(gold, 0.5), false, 1.5, true)
			for k in range(4):
				var a := PI / 4.0 + float(k) * TAU / 4.0
				var p := c + Vector2(cos(a), sin(a)) * (half - 40.0)
				draw_colored_polygon(_diamond_points(p, 9.0), Color(gold, 0.8))

## N-point star polygon: alternating outer/inner radius vertices.
static func _star_points(c: Vector2, r_outer: float, r_inner: float, points: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(points * 2):
		var r := r_outer if i % 2 == 0 else r_inner
		var a := float(i) * TAU / float(points * 2) - PI / 2.0
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	return pts

## Diamond (rhombus) polygon: N/E/S/W vertices at radius r.
static func _diamond_points(c: Vector2, r: float) -> PackedVector2Array:
	return PackedVector2Array([
		c + Vector2(0, -r), c + Vector2(r, 0),
		c + Vector2(0, r), c + Vector2(-r, 0)])

## Four-leaf clover: 4 circles at N/E/S/W + a centre dot.
func _draw_clover(c: Vector2, r: float, col: Color) -> void:
	for k in range(4):
		var a := float(k) * TAU / 4.0
		var p := c + Vector2(cos(a), sin(a)) * (r * 0.5)
		draw_circle(p, r * 0.5, col, true, -1.0, true)
	draw_circle(c, r * 0.28, col, true, -1.0, true)

## Small crown: a band + 3 points (middle tallest), centred on c.
func _draw_crown(c: Vector2, w: float, h: float, col: Color) -> void:
	var hw := w / 2.0
	var pts := PackedVector2Array([
		c + Vector2(-hw, h * 0.5), c + Vector2(-hw, -h * 0.2),
		c + Vector2(-hw * 0.5, h * 0.1), c + Vector2(0, -h * 0.5),
		c + Vector2(hw * 0.5, h * 0.1), c + Vector2(hw, -h * 0.2),
		c + Vector2(hw, h * 0.5)])
	draw_colored_polygon(pts, col)
	draw_rect(Rect2(c + Vector2(-hw, h * 0.32), Vector2(w, h * 0.18)), col)

## Dec 18 (user 12:02-12:03): draw the disc's tail — a tapered
## ribbon (1-3 strands by disc) streaming behind the disc,
## swaying and curling as it rotates smoothly around, in the
## disc's own colours. NEVER a static ring/circle around the
## disc: the old halo/rim/aura/orbit-sparkle ring stack is
## gone. Aiming: no tail at all (Dec 16 effect-off rule).
## Drawn under the pieces, over the board, so it reads as a
## tail behind the disc and never hides a coin it is hitting.
func _draw_disc_tail() -> void:
	if aim_visible:
		return
	for p in pieces:
		if String(p["kind"]) != "striker" or not bool(p["active"]):
			continue
		var pos: Vector2 = render_pos(p)
		var r: float = p["r"]
		var prof := _tail_prof()
		var col: Color = prof["colour"]
		var col2: Color = prof["colour2"]
		if trail_id != "none":
			col = EquipmentData.trail_by_id(trail_id)["color"]
			col2 = col.lightened(0.45)
		var length := _tail_len if _tail_ready else float(prof["base_len"])
		for strand in range(int(prof["strands"])):
			var spine := tail_spine(pos, _tail_angle, length,
				_tail_time, prof, strand, r)
			var n := spine.size()
			# Soft glow underlay along the spine.
			for i in range(0, n, 2):
				var t := float(i) / float(n - 1)
				draw_circle(spine[i],
					tail_half_width(t, prof) * 1.9,
					Color(col, 0.10 * (1.0 - t) + 0.02),
					true, -1.0, true)
			# Tapered ribbon with a root->tip colour/alpha fade.
			var poly := PackedVector2Array()
			var cols := PackedColorArray()
			for i in range(n):
				var t := float(i) / float(n - 1)
				var dirv: Vector2 = (spine[mini(i + 1, n - 1)]
					- spine[maxi(i - 1, 0)])
				var perp := Vector2(-dirv.y, dirv.x).normalized()
				poly.append(spine[i] + perp * tail_half_width(t, prof))
				cols.append(Color(col.lerp(col2, t),
					0.88 * pow(1.0 - t, 0.8) + 0.05))
			for i in range(n - 1, -1, -1):
				var t := float(i) / float(n - 1)
				var dirv: Vector2 = (spine[mini(i + 1, n - 1)]
					- spine[maxi(i - 1, 0)])
				var perp := Vector2(-dirv.y, dirv.x).normalized()
				poly.append(spine[i] - perp * tail_half_width(t, prof))
				cols.append(Color(col.lerp(col2, t),
					0.88 * pow(1.0 - t, 0.8) + 0.05))
			draw_polygon(poly, cols)
			# Bright core line down the middle of the strand.
			for i in range(n - 1):
				var t := float(i) / float(n - 1)
				draw_line(spine[i], spine[i + 1],
					Color(col2, 0.55 * (1.0 - t)),
					maxf(1.2, tail_half_width(t, prof) * 0.45), true)
			# Sparkle motes riding the tail, phase-shifted per
			# disc/strand so no two tails twinkle alike.
			for si in range(int(prof["sparkles"])):
				var tt := fmod(0.18 + float(si) * 0.27
					+ _tail_time * 0.07, 0.95)
				var fi := tt * float(n - 1)
				var i0 := int(fi)
				var sp: Vector2 = spine[i0].lerp(
					spine[mini(i0 + 1, n - 1)], fi - float(i0))
				var tw := 0.5 + 0.5 * sin(_tail_time * 6.0
					+ float(si) * 2.3 + float(strand) * 1.7)
				var sr := (2.0 + 3.5 * tw) * (1.0 - tt * 0.6)
				var scol := Color(col2, 0.35 + 0.55 * tw)
				draw_line(sp + Vector2(-sr, 0), sp + Vector2(sr, 0), scol, 2.0, true)
				draw_line(sp + Vector2(0, -sr), sp + Vector2(0, sr), scol, 2.0, true)
		# Small turn-tint root glow where the tail meets the disc
		# (gold my turn / teal opponent's) — a soft dot under the
		# disc edge, never a ring around it.
		var glow: Color = striker_glow_color(your_turn)
		draw_circle(pos, r * 0.92, Color(glow, 0.20), true, -1.0, true)
		return

## Dec 19 Gemini: soft radial contact shadow, bottom-right,
## fixed WORLD offset — drawn in its own pass before any spin
## transform, so it never rotates with a spinning piece/disc.
## Layered circles approximate the radial gradient (core alpha
## ~0.38 at scale 1.05, feathering out); lightweight, no lights.
func _draw_piece_shadow(p: Dictionary) -> void:
	var pos: Vector2 = render_pos(p)
	var r: float = p["r"]
	var spec := piece_shadow_spec(String(p["kind"]))
	var off: Vector2 = spec["offset"]
	# Dec 19 lag fix: two layers at every tier (was four), no
	# antialiasing — a soft alpha shadow gains nothing from AA
	# and 19 pieces x 4 AA circles was real GPU/CPU cost. Same
	# combined darkness (core ~0.38, feathered rim).
	draw_circle(pos + off, r * 1.16, Color(0, 0, 0, 0.10), true, -1.0, false)
	draw_circle(pos + off, r * float(spec["scale"]), Color(0, 0, 0, 0.30), true, -1.0, false)

## Dec 19 Gemini: golden/orange glow ring (#FFB830) around the
## ACTIVE disc only — his turn, ready/dragged/aimed — gentle
## pulse (scale 1.0+-0.06, alpha 0.75+-0.2), off otherwise.
## Tight to the rim (nothing >4px past the disc edge, Dec 16
## rule); aiming effect stays off apart from this ring + guide,
## no red ring, disc tail unchanged while travelling.
func _draw_active_disc_glow(visible: Array) -> void:
	for p in visible:
		if String(p["kind"]) != "striker":
			continue
		var speed := (p.get("vel", Vector2.ZERO) as Vector2).length()
		if not active_disc_glow_on(your_turn, speed):
			return
		var pos: Vector2 = render_pos(p)
		var r: float = p["r"]
		var spec := active_disc_glow_spec(Time.get_ticks_msec() / 1000.0)
		var col: Color = spec["color"]
		var rr := r * float(spec["scale"])
		var a := float(spec["alpha"])
		draw_arc(pos, rr + 1.0, 0, TAU, 48, Color(col, a * 0.35), 5.0, true)
		draw_arc(pos, rr, 0, TAU, 48, Color(col, a), 2.5, true)
		return

## Dec 19 Gemini: board depth — darker edges, lighter centre
## over the playing surface only; board art is never replaced.
func _draw_board_vignette(c: Vector2, half: float) -> void:
	var spec := board_vignette_spec()
	# Dec 19 lag fix: 5 wide bands instead of 10 thin ones (same
	# total darkening, half the full-board alpha rects per frame).
	var steps := 5
	var band := half * 0.42 / float(steps)
	for i in range(steps):
		var inset := float(i) * band
		var rect := Rect2(c - Vector2(half - inset, half - inset),
			Vector2(2.0 * (half - inset), 2.0 * (half - inset)))
		var t := 1.0 - float(i) / float(steps)
		draw_rect(rect, Color(0.10, 0.05, 0.02,
			float(spec["edge_alpha"]) * t * t / float(steps) * 2.2),
			false, band + 1.0)
	draw_circle(c, half * 0.62, Color(1.0, 0.96, 0.86,
		float(spec["centre_alpha"]) * 0.5), true, -1.0, false)
	draw_circle(c, half * 0.38, Color(1.0, 0.96, 0.86,
		float(spec["centre_alpha"]) * 0.5), true, -1.0, false)

## Carved concentric grooves + fixed top-left specular, in the
## face's own colour family. Light never rotates with the piece.
func _draw_piece_grooves(pos: Vector2, r: float, base: Color, alpha_scale := 1.0) -> void:
	var lum := base.get_luminance()
	var groove := base.darkened(0.38) if lum > 0.16 else base.lightened(0.30)
	var ridge := base.lightened(0.30) if lum > 0.16 else base.lightened(0.55)
	# Dec 19 lag fix: 24-point arcs (a 32px coin cannot show
	# 40-gon smoothness) and the ridge pass drops on the minimal
	# tier — the carved look stays, the vertex count halves.
	for gr in piece_groove_radii(r):
		draw_arc(pos, float(gr), 0, TAU, 24,
			Color(groove, 0.55 * alpha_scale), 1.6, true)
		if not quality_minimal:
			draw_arc(pos, float(gr) - 1.7, 0, TAU, 24,
				Color(ridge, 0.35 * alpha_scale), 1.1, true)
	draw_circle(pos, r * 0.17, Color(groove, 0.35 * alpha_scale), true, -1.0, true)
	draw_circle(pos + Vector2(-r * 0.05, -r * 0.06), r * 0.07,
		Color(1, 1, 1, 0.55 * alpha_scale), true, -1.0, true)

func _draw_piece(p: Dictionary) -> void:
	var pos: Vector2 = render_pos(p)
	var r: float = p["r"]
	var kind: String = p["kind"]
	# One colour per piece (2026-11-27): white = solid white, black =
	# solid black, queen = solid red. No rim, no ring, no dot, no
	# star. The old thin accent band read as black around the white
	# piece and brown (gold) around the black piece — both are gone,
	# and the queen's gold star and gold glow ring go with them.
	# Depth comes only from same-colour shading: a lighter shade of
	# the piece's own colour for the gloss, a darker shade for the
	# bottom inner shadow. The striker keeps its shop look (not a coin).
	var pal: Dictionary = piece_palette(kind, striker_id)
	var base: Color = pal["base"]
	# Puck SETS (boss, 2026-12-06): the equipped set colours both
	# pieces — the "white" piece takes the set's light face, the
	# "black" piece the set's dark face (EquipmentData.PUCKS). The
	# queen stays red and the striker keeps its shop look; Classic
	# is the old white/black, so piece_palette stays the Classic
	# palette (the coin tests pin it) and the override lives here.
	if kind == "white" or kind == "black":
		var pset: Dictionary = _puck_set()
		base = pset["white"] if kind == "white" else pset["black"]
	# Dec 18 (user 12:02-12:03): NO static ring/circle around
	# the disc — the old gold/teal glow ring, halo, aura ring
	# and orbiting sparkles are all gone. The effect is the
	# swaying tail drawn under the pieces in _draw_disc_tail()
	# (each disc its own style/colour, smooth while moving and
	# hitting); aiming still shows no effect at all. The disc
	# art below is the whole of the disc itself.
	# Dec 19 (user 07:00, screenshot 6530): the striker-art block
	# MUST stay behind this guard — the Dec 18 tail edit removed
	# it, leaving the art inside the white/black branch above, so
	# EVERY coin drew the gold striker art and both players'
	# pieces were one colour. Coins draw their own face below:
	# light side vs dark side, queen red, size unchanged.
	if kind == "striker":
		# Generated striker art (Flow 3D images, 2026-12-06): the equipped
		# striker's real texture replaces the drawn face + sun emblem, so
		# the striker on the board is exactly the one shown in the shop.
		# Tail is under the pieces; gloss/emblem below are the art itself.
		var art := _striker_art_texture()
		if art != null:
			# Dec 15 v126: the disc spins as it travels.
			draw_set_transform(pos, _disc_spin, Vector2.ONE)
			draw_texture_rect(art, Rect2(Vector2(-r, -r), Vector2(2.0 * r, 2.0 * r)), false)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			# Dec 19 Gemini overlay (fixed light, never spins):
			# brass/gold rim, carved grooves, glossy top-left
			# specular — the art keeps its shop look underneath.
			draw_arc(pos, r - 1.0, 0, TAU, 48, Color(0.85, 0.62, 0.22, 0.85), 2.0, true)
			_draw_piece_grooves(pos, r, base, 0.55)
			draw_circle(pos + Vector2(-r * 0.34, -r * 0.38), r * 0.20,
				Color(1, 1, 1, 0.28), true, -1.0, true)
			draw_circle(pos + Vector2(-r * 0.42, -r * 0.46), r * 0.09,
				Color(1, 1, 1, 0.75), true, -1.0, true)
			return
	# The face: ONE solid circle of the piece's own colour, full radius.
	draw_circle(pos, r, base, true, -1.0, true)
	# Dec 19 Gemini: carved concentric rings/grooves (same-colour
	# shading) so every coin/disc reads carved, never flat.
	_draw_piece_grooves(pos, r, base)
	# Same-colour shading only: gloss = a lighter shade of the face,
	# specular = the face colour itself at high alpha, bottom inner
	# shadow = a darker shade of the face. Nothing here is a second
	# colour — a white piece is white through and through, a black
	# piece black, a red queen red.
	var gloss := base.lightened(0.18)
	var spec := base.lightened(0.35)
	var shade := base.darkened(0.25)
	# The named shades below are tuned for the CLASSIC faces only.
	# A coloured set's faces use the generic lightened/darkened
	# shades above, so a red/blue/gold face shades in its own
	# colour family instead of going grey.
	if kind == "white" and puck_id == "classic":
		# lightened() on a 0.97 face is already ~1.0, so name the
		# shades explicitly: a slightly darker white for the gloss
		# patch, white for the specular, darker white for the shadow.
		gloss = Color(0.88, 0.88, 0.86)
		spec = Color(1, 1, 1)
		shade = Color(0.80, 0.80, 0.78)
	elif kind == "black" and puck_id == "classic":
		gloss = Color(0.22, 0.22, 0.24)
		spec = Color(0.38, 0.38, 0.42)
		shade = Color(0.02, 0.02, 0.03)
	elif kind == "queen":
		gloss = Color(0.92, 0.28, 0.32)
		spec = Color(1.0, 0.5, 0.55)
		shade = Color(0.55, 0.08, 0.12)
	# Gloss highlight + bright specular dot (coins look glossy, not flat).
	# Kept inside the face so the white gloss never washes out the edge.
	# On black the gloss is smaller and fainter, so the face stays black.
	var gloss_a := 0.5
	var gloss_r := r * 0.30
	var dot_a := 0.85
	if kind == "black":
		gloss_a = 0.35
		gloss_r = r * 0.22
		dot_a = 0.5
	# Puck sets: the equipped set scales the SHINE the same way on
	# coins (never the striker); the set's colours come from
	# _draw_piece's face override above, never from here.
	if kind != "striker":
		var fin: Dictionary = _puck_set()
		gloss_a = clampf(gloss_a * float(fin["gloss_mult"]), 0.0, 1.0)
		gloss_r *= clampf(float(fin["gloss_rad_mult"]), 0.4, 1.5)
		dot_a = clampf(dot_a * float(fin["spec_mult"]), 0.0, 1.0)
	draw_circle(pos + Vector2(-r * 0.22, -r * 0.25), gloss_r, Color(gloss, gloss_a), true, -1.0, true)
	draw_circle(pos + Vector2(-r * 0.30, -r * 0.34), r * 0.14, Color(spec, dot_a), true, -1.0, true)
	# Bottom inner shadow for depth, hugging the face edge — same
	# colour family as the face.
	draw_arc(pos, r - 3.0, PI * 0.15, PI * 0.85, 16, Color(shade, 0.45), 2.0, true)
	if kind == "striker":
		# Sun emblem: red-orange face + rays (our gold striker).
		var rim2: Color = pal["rim"]
		var sun := Color(0.9, 0.35, 0.12)
		draw_circle(pos, r * 0.3, sun, true, -1.0, true)
		for k in range(8):
			var a := TAU * float(k) / 8.0
			var d := Vector2(cos(a), sin(a))
			draw_line(pos + d * (r * 0.36), pos + d * (r * 0.52), sun, 2.0, true)
		draw_arc(pos, r * 0.62, 0, TAU, 32, rim2, 2.0, true)

## Dec 16 night (user video 71b7): while pulling, a faint
## shaded circle with a dotted outline grows around the
## disc (small at a small pull, big at full pull), and a
## short dark dotted line trails behind the disc opposite
## the shot. Drawn under the pieces. Never red, never a
## tight ring — the banned power ring stays banned.
func _draw_pull_circle() -> void:
	# Dec 19 Gemini: black alpha 0.18 fill, dotted arc alpha
	# 0.35 at max pull distance 110 - faint shade + dotted
	# outline, never a tight red power ring.
	var geo := aim_pull_geometry(aim_power, 0.0)
	var r := float(geo["circle_r"])
	draw_circle(aim_from, r, Color(0, 0, 0, 0.18), true, -1.0, true)
	var dots := maxi(24, int(TAU * r / 15.0))
	for i in range(dots):
		var a := TAU * float(i) / float(dots)
		draw_circle(aim_from + Vector2(cos(a), sin(a)) * r, 2.7,
			Color(0, 0, 0, 0.35), true, -1.0, true)
	# Backward black dots toward finger: start 18, r2.5,
	# every 11, alpha 0.7, out to the pull distance.
	var back := -aim_dir
	var d := 18.0
	while d <= float(geo["back_len"]):
		draw_circle(aim_from + back * d, 2.5,
			Color(0, 0, 0, 0.7), true, -1.0, true)
		d += 11.0

func _draw_aim_guide() -> void:
	var from := aim_from
	var dir := aim_dir
	# Dec 19 night (user): arrow/dot length is pull-back
	# pressure ONLY — a nearby piece never shortens it, the
	# arrow lengthens over the piece. Beginner 5 dots fixed,
	# level adds nothing, paid discs gradually more dots.
	var lvl := 1
	var sv = get_node_or_null("/root/Save")
	if sv != null:
		lvl = maxi(1, int(sv.level()))
	var prof := aim_profile(striker_id)
	var pred := predict_hit(from, dir, pieces, 900.0)
	var hit_pos: Vector2 = pred["hit_pos"]
	var hit_coin = pred["hit_coin"]
	var wall_t: float = pred["wall_t"]
	var hit_dist := from.distance_to(hit_pos)
	var tsec := Time.get_ticks_msec() / 1000.0
	# Slow adjustment: the drawn max creeps toward the new
	# distance target (aim_slow_adjust), never jumps when
	# the aim swings from a near coin to a far one.
	var geo0 := aim_pull_geometry(aim_power, hit_dist, lvl,
		striker_id, -1.0, aim_assist)
	_aim_desired_max = float(geo0["desired_max"])
	if _aim_max_smooth <= 0.0:
		_aim_max_smooth = _aim_desired_max
	var geo := aim_pull_geometry(aim_power, hit_dist, lvl,
		striker_id, _aim_max_smooth, aim_assist)
	var tip := from + dir * float(geo["tip_dist"])
	var bought := int(prof["index"]) > 0 or disc_is_bought()
	var disc_col: Color = prof["colour"]
	# Dec 19 night (user): white forward guide starts 10 past
	# the arrow tip, dark shadow slightly larger, white alpha
	# 0.95, r3.2 every 14, disc's fixed dot count, drawn OVER
	# any piece in the way — never stopped/shortened by a
	# nearby coin. predict_hit now only feeds angle features.
	var d := float(geo["tip_dist"]) + 10.0
	while d <= float(geo["guide_end"]) + 0.01:
		var ppos := from + dir * d
		draw_circle(ppos, AIM_DOT_R + 1.6, Color(0, 0, 0, 0.55), true, -1.0, true)
		draw_circle(ppos, AIM_DOT_R, Color(1, 1, 1, 0.95), true, -1.0, true)
		d += AIM_DOT_SPACING
	var head_len := AIM_HEAD_LEN
	var head_half := float(prof["head_half"])
	# Arrow starts 18 from striker, dark outline under the
	# power-coloured shaft, triangular head 16 (paid discs
	# keep their head shape as a tier extra).
	var shaft_start := from + dir * AIM_ARROW_START
	var shaft_end := tip - dir * head_len
	var arrow_dark := Color(0, 0, 0, 0.85)
	var power_col: Color = geo["power_colour"]
	if shaft_end.distance_to(shaft_start) > 2.0 and dir.dot(shaft_end - shaft_start) > 0.0:
		draw_line(shaft_start, shaft_end, arrow_dark,
			float(prof["shaft_w"]) + 3.5, true)
		draw_line(shaft_start, shaft_end, power_col,
			float(prof["shaft_w"]), true)
	var perp := Vector2(-dir.y, dir.x)
	var head_base := tip - dir * head_len
	var head_pts := PackedVector2Array()
	var head_shape := int(prof["head_shape"]) if bought else 0
	match head_shape:
		1:
			head_pts = PackedVector2Array([tip,
				head_base + perp * head_half * 0.62,
				head_base + dir * head_len * 0.25,
				head_base - perp * head_half * 0.62])
		2:
			head_pts = PackedVector2Array([tip,
				head_base + perp * head_half,
				head_base + dir * head_len * 0.45,
				head_base - perp * head_half])
		3:
			var mid := tip - dir * head_len * 0.5
			head_pts = PackedVector2Array([tip,
				mid + perp * head_half, head_base,
				mid - perp * head_half])
		_:
			head_pts = PackedVector2Array([tip,
				head_base + perp * head_half,
				head_base - perp * head_half])
	# Dark outline under head too: slightly larger dark copy.
	var centre := (head_pts[0] + head_base) * 0.5
	var outline := PackedVector2Array()
	for pt in head_pts:
		outline.append(centre + (pt - centre) * 1.18)
	draw_colored_polygon(outline, arrow_dark)
	draw_colored_polygon(head_pts, power_col)
	# Angle features (bought discs, growing by tier; aim
	# assist shows all): coin-path angle, striker deflection
	# angle, coin cushion-rebound angle, contact angle arc +
	# nearest-pocket tick. Lengths are the disc's own.
	var tier := int(prof["angle_tier"])
	if aim_assist:
		tier = 4
	if hit_coin != null and tier >= 1:
		var coin_pos: Vector2 = hit_coin["pos"]
		var coin_dir: Vector2 = pred["coin_dir"]
		var contact := hit_pos + coin_dir * CarromPhysics.STRIKER_R
		var coin_len := float(prof["coin_path_len"])
		if aim_assist:
			coin_len = maxf(coin_len, 300.0)
		_draw_marching_dots(contact, contact + coin_dir * coin_len,
			tsec, Color(1.0, 0.85, 0.30) if not bought else disc_col.lightened(0.3),
			float(prof["dot_spacing"]), float(prof["dot_r"]))
		draw_arc(coin_pos, CarromPhysics.COIN_R + 5.0, 0, TAU, 28,
			Color(1.0, 0.85, 0.3, 0.95) if not bought else Color(disc_col, 0.95), 3.0, true)
		if tier >= 2:
			var sdir: Vector2 = pred["striker_dir"]
			if sdir.length() > 0.05:
				_draw_dashed(hit_pos, hit_pos + sdir.normalized()
					* float(prof["deflect_len"]),
					Color(1, 1, 1, 0.8), 4.0)
		if tier >= 3:
			var cwall := _ray_wall(contact, coin_dir)
			if cwall >= 0.0 and cwall < coin_len:
				var c_hit := contact + coin_dir * cwall
				var cn := _wall_normal(c_hit)
				var c_bounce := coin_dir - 2.0 * coin_dir.dot(cn) * cn
				_draw_dashed(c_hit, c_hit + c_bounce
					* float(prof["rebound_len"]),
					Color(1.0, 0.85, 0.3, 0.7), 4.0)
		if tier >= 4:
			# Contact angle arc between the incoming line and
			# the coin's outgoing line, at the contact point.
			var a0 := (-dir).angle()
			var a1 := coin_dir.angle()
			var sweep := wrapf(a1 - a0, -PI, PI)
			draw_arc(contact, 30.0, a0, a0 + sweep, 24,
				Color(disc_col.lightened(0.4), 0.9), 3.0, true)
			# Nearest-pocket direction tick from the coin.
			var best_p := Vector2.ZERO
			var best_d := 1e9
			for pk in CarromPhysics.pocket_centers():
				var pd: float = coin_pos.distance_to(pk)
				if pd < best_d:
					best_d = pd
					best_p = pk
			var pdir := (best_p - coin_pos).normalized()
			draw_line(coin_pos + pdir * (CarromPhysics.COIN_R + 8.0),
				coin_pos + pdir * (CarromPhysics.COIN_R + 34.0),
				Color(disc_col.lightened(0.4), 0.9), 4.0, true)
	# Aim-assist: one cushion bounce for the striker itself.
	if aim_assist and hit_coin == null and wall_t >= 0.0 and wall_t < 900.0:
		var n := _wall_normal(hit_pos)
		var bounce_dir := dir - 2.0 * dir.dot(n) * n
		_draw_dashed(hit_pos, hit_pos + bounce_dir * 260.0, Color(1, 0.9, 0.4, 0.7), 4.0)
	# (Power ring removed Dec 16 evening — never red, never tight.)

## Dots that march from `from` toward `to` (phase by time), each
## with a dark halo so they read on light and dark boards alike.
func _draw_marching_dots(from: Vector2, to: Vector2, tsec: float,
		color: Color = Color(1, 1, 1), spacing: float = 15.0,
		dot_r: float = 3.9, max_count: int = -1) -> void:
	var total := from.distance_to(to)
	if total < 8.0:
		return
	var dir := (to - from).normalized()
	var phase := fmod(tsec * 95.0, spacing)
	var d := phase
	var drawn := 0
	while d < total and (max_count < 0 or drawn < max_count):
		var p := from + dir * d
		# Dec 18 v13.2 check: fade floor 0.78 made the last
		# dots sink into dark boards (beginner saw 2-3 of 5);
		# keep every dot clearly visible.
		var fade := clampf(1.0 - d / (total + 60.0), 0.92, 1.0)
		draw_circle(p, dot_r + 2.1, Color(0, 0, 0, 0.55 * fade), true, -1.0, true)
		draw_circle(p, dot_r, Color(color, fade), true, -1.0, true)
		d += spacing
		drawn += 1

func _draw_dashed(from: Vector2, to: Vector2, color: Color, width: float) -> void:
	var total := from.distance_to(to)
	var dash := 12.0
	var gap := 8.0
	var dir := (to - from).normalized()
	var d := 0.0
	while d < total:
		var a := from + dir * d
		var b := from + dir * minf(d + dash, total)
		# Dark underlay first so the dash reads on any board colour,
		# then the coloured dash on top.
		draw_line(a, b, Color(0, 0, 0, 0.55), width + 3.0, true)
		draw_line(a, b, color, width, true)
		d += dash + gap

func _draw_dotted(from: Vector2, to: Vector2, color: Color) -> void:
	var total := from.distance_to(to)
	if total <= 0.0:
		return
	var dir := (to - from).normalized()
	# Faint dark underlay line beneath the dots (keeps the dotted
	# classic carrom feel while giving the dots something to sit on).
	draw_line(from, to, Color(0, 0, 0, 0.30), 7.0, true)
	var d := 0.0
	while d < total:
		var p := from + dir * d
		# Dark halo ring + bright core: reads on pale wood and dark boards.
		draw_circle(p, 5.5, Color(0, 0, 0, 0.55), true, -1.0, true)
		draw_circle(p, 3.5, color, true, -1.0, true)
		d += 12.0

## Pure hit prediction for the aim guide (also used by the aim test):
## given the striker centre and aim direction, find the first thing the
## striker would hit (coin or wall) within max_len.
## Returns {hit_pos, hit_coin, wall_t, coin_dir, striker_dir}:
##   hit_pos     — striker centre at first contact (or from + dir*max_len)
##   hit_coin    — the first coin hit, or null (wall / nothing)
##   wall_t      — distance to the wall along dir, or -1
##   coin_dir    — struck coin's outgoing direction: the line joining the
##                 striker centre to the coin centre at impact
##   striker_dir — striker's deflected direction (tangent to that line),
##                 or ZERO when head-on (striker stops dead) / no coin hit.
static func predict_hit(from: Vector2, dir: Vector2, pieces: Array, max_len: float) -> Dictionary:
	dir = dir.normalized()
	var best_t := max_len
	var hit_coin = null
	for p in pieces:
		if not p["active"] or p["kind"] == "striker":
			continue
		var t := CarromPhysics.ray_circle(from, dir, p["pos"], p["r"] + CarromPhysics.STRIKER_R)
		if t >= 0.0 and t < best_t:
			best_t = t
			hit_coin = p
	var wall_t := _ray_wall(from, dir)
	if wall_t >= 0.0 and wall_t < best_t:
		best_t = wall_t
		hit_coin = null
	var hit_pos := from + dir * best_t
	var coin_dir := Vector2.ZERO
	var striker_dir := Vector2.ZERO
	if hit_coin != null:
		var coin_pos: Vector2 = hit_coin["pos"]
		coin_dir = (coin_pos - hit_pos).normalized()
		# Tangent component of the incoming direction.
		striker_dir = dir - coin_dir * dir.dot(coin_dir)
	return {"hit_pos": hit_pos, "hit_coin": hit_coin, "wall_t": wall_t, "coin_dir": coin_dir, "striker_dir": striker_dir}

static func _ray_wall(from: Vector2, dir: Vector2) -> float:
	var c := CarromPhysics.BOARD_CENTER
	var half := CarromPhysics.SURFACE_HALF
	var best := -1.0
	if dir.x > 0.001:
		var t := (c.x + half - CarromPhysics.STRIKER_R - from.x) / dir.x
		if t >= 0.0 and (best < 0.0 or t < best):
			best = t
	elif dir.x < -0.001:
		var t := (c.x - half + CarromPhysics.STRIKER_R - from.x) / dir.x
		if t >= 0.0 and (best < 0.0 or t < best):
			best = t
	if dir.y > 0.001:
		var t := (c.y + half - CarromPhysics.STRIKER_R - from.y) / dir.y
		if t >= 0.0 and (best < 0.0 or t < best):
			best = t
	elif dir.y < -0.001:
		var t := (c.y - half + CarromPhysics.STRIKER_R - from.y) / dir.y
		if t >= 0.0 and (best < 0.0 or t < best):
			best = t
	return best

static func _wall_normal(pos: Vector2) -> Vector2:
	var c := CarromPhysics.BOARD_CENTER
	var half := CarromPhysics.SURFACE_HALF
	var dx := minf(absf(pos.x - (c.x - half)), absf(pos.x - (c.x + half)))
	var dy := minf(absf(pos.y - (c.y - half)), absf(pos.y - (c.y + half)))
	if dx < dy:
		return Vector2(-1, 0) if pos.x < c.x else Vector2(1, 0)
	return Vector2(0, -1) if pos.y < c.y else Vector2(0, 1)
