class_name CarromPhysics
extends RefCounted

## Custom circle-collision physics for carrom (design doc 6.7).
## Deterministic fixed-step solver: circles + walls + pockets.
## Striker is heavier (mass 2.9) than coins (mass 1.0) —
## ICF ratio, supplied by the user Dec 19 (see below).

const BOARD_CENTER := Vector2(360, 590)
const SURFACE_HALF := 306.0 # half of the 612px playing surface
const FRAME := 34.0
# Dec 18 (user screenshot 6475, 720x1640): measured on his phone
# screenshot the board is ~706 px wide (near edge-to-edge), a carrom
# man ~37 px across and the disc ~40 px — clearly readable pieces,
# not small dots on a big board. Ours were 27 px / 36 px on a 712 px
# board. Pieces and disc are now sized to that proportion as far as
# the full 19-piece ICF cluster allows (the screenshot game carries
# only 9 pieces, so its exact coin size would overlap our cluster):
# coin diameter 32 design px (~34 on his screen), striker 39
# (~41 on screen). Dec 19 (user order): the disc must be a bit
# bigger than the pieces, CLEARLY — striker diameter 44 design
# px (~46 on his screen), 1.375x the coin, coin size unchanged
# (he approved it Dec 19 morning). These are the REAL physics
# radii, not a visual
# overlay — what the player sees is exactly what collides, pockets
# and rebounds; rules/scoring are unchanged.
const COIN_R := 16.0
const STRIKER_R := 22.0
# Dec 19 (ICF ratios supplied by the user himself that
# afternoon: surface 74cm, pocket 4.45cm, striker 4.13cm,
# coin 3.1cm, striker mass 2.8-3.0x coin): applied as
# RATIOS on the approved coin size, not absolute px —
# coin d32 (approved, cluster needs it), striker d44
# (1.375x coin, ICF 1.33, clearly bigger not abnormal),
# pocket d46 (1.44x coin = ICF exactly, 1.05x striker,
# ICF 1.08). POCKET_R was 19 — a code-drawn hole SMALLER
# than the striker; now 23. The board art's visible holes
# measure ~48-68 design px across all 20 boards (bigger
# than ICF, mobile-easy), and capture below (28 coin /
# 31 striker centre radius) already matches that art, so
# what the player sees over a hole is what falls in.
# Bought boards share these constants — same proportions
# on every set, only the art changes.
const POCKET_R := 23.0
const STRIKER_MASS := 2.9 # ICF 2.8-3.0 vs coin 1.0
# Dec 18 (user screenshot 6460): a white coin sat RESTING over the
# bottom-left hole, most of the disc covering the black pocket,
# and never fell in. Measured from the screenshot: coin centre
# 22px from the pocket centre — just outside the old 21px capture
# radius, while the board art's visible hole is ~27px radius, so
# the player sees a piece over the hole that physics keeps alive.
# Capture now matches what the player sees: centre within 28px
# (over the visible hole) = pocketed, swept along the travelled
# segment, at rest, and after positional correction alike. The
# bigger striker gets a proportionally bigger radius (31px).
# A slow/resting piece overlapping the rim beyond capture
# tips in under RIM_PULL instead of resting on the pocket; a
# fast piece clipping the rim at that distance keeps rolling —
# only the swept capture zone takes it.
# Dec 19 (user screenshot 6567, board10): a cream coin rested
# overlapping the bottom-left hole, centre ~32px out — inside
# the old rim zone (POCKET_R 23 + coin 16 = 39) yet it never
# fell, because the shot can settle (all_stopped) in the same
# step positional correction pushes a piece over the rim, and
# physics only steps while phase == "shooting". Two fixes, all
# 4 pockets identical (one shared centre offset, capture and
# rim zone — visual hole ~28-30px radius on the board art):
# (1) rim zone = capture radius + piece radius (coin 44,
# striker 53): any slow/resting disc overlapping the visible
# hole tips in, matching what the player sees;
# (2) all_stopped() is false while a piece hangs in the rim
# zone, so the settle gate can never strand it over the hole.
const POCKET_CAPTURE := 28.0 # coin centre within this of a pocket centre = pocketed
const RIM_PULL_ACCEL := 900.0 # px/s^2 toward the pocket for a slow piece hanging over the rim
const RIM_PULL_MAX_SPEED := 160.0 # faster than this, a rim clip is a clip, not a fall
const RIM_PULL_MIN_SPEED := 70.0 # floor so friction/stop-threshold can never hold it on the rim
const BASELINE_OFFSET := 97.0 # striker centre line from the surface edge
# v5: 97 centres the striker on the corrected base lane (ICF: lane
# centreline 208.85 px from the surface centre; 306 - 208.85 = 97.15).
const BASELINE_HALF_LEN := 194.0
# Dec 17 (user Godot physics spec, adapted to this custom solver —
# pieces are dictionaries, not RigidBody2D, so each spec item maps
# to the equivalent here; rules and online determinism unchanged:
# every value below is a pure function of the piece state, no
# randomness, no wall-clock, so both phones replay a shot identically).
# - Solver steps at fixed 120 Hz: FIXED_DT here; project ticks at
#   60/s (v14.24 Gemini RAM/power) and match.gd's accumulator runs
#   2 solver steps per tick, so shots replay identically.
# - Solver iterations 8-12: SOLVER_ITERATIONS pair-resolution passes
#   per substep (early-out when nothing overlaps).
# - Interpolation: prev_pos snapshot per step; BoardView lerps
#   prev_pos -> pos for rendering only (physics state untouched).
# - CCD / no tunnelling: a step is split into substeps so no piece
#   moves more than CCD_MAX_MOVE px per substep, and pocket capture
#   tests the swept segment, not just the end point.
# - Friction 0.05-0.15: FRICTION_MU 0.10, mapped to board units as
#   a linear decel (mu * 3000 px/s^2). Bounce 0.75-0.9: coin 0.90,
#   cushion 0.85.
# - Damp 1.35 / 1.5: striker / coin exponential damping. Taken
#   literally (per second) it would kill a full-power shot inside
#   one board length and break the AI/power calibration, so it is
#   scaled to board units (DAMP_SCALE): combined with the friction
#   decel above, stopping distance stays close to the old solver
#   (full power ~same, slow coins glide a little longer — smoother),
#   verified in tests/dec17_physics_smooth_verify.
# - Max-speed clamp: HARD_MAX_SPEED caps every piece every step
#   (1210 base x 1.15 best Force stat x 1.20 Force power = 1670
#   striker speed; a struck coin can reach ~1.41x that, so the
#   2100 hard cap stays as the safety ceiling).
# - Clean stop: below MIN_SPEED a piece is set exactly to rest.
const FRICTION_MU := 0.10
const FRICTION := 300.0 # px/s^2 linear decel = FRICTION_MU * 3000
const REST_COIN := 0.90
const REST_WALL := 0.85
const DAMP_STRIKER := 1.35
const DAMP_COIN := 1.5
const DAMP_SCALE := 0.10
const MIN_SPEED := 10.0
# Dec 19 ICF mass: striker mass 1.5 -> 2.9 makes a head-on
# coin leave at 1.41x striker speed instead of 1.14x (+24%).
# MAX_SPEED 1500 -> 1210 (x0.807 = 1.14/1.41) compensates, so
# the same pull sends the coin at the same speed as the
# approved feel; the heavier disc itself follows through
# more after contact (real carrom), which the bot's pocket-
# risk penalty and the player's pull both see honestly.
const MAX_SPEED := 1210.0 # at Force 100; scaled by striker Force stat
const HARD_MAX_SPEED := 2100.0
# Dec 21 (user): SPIN stat in gameplay. The striker piece carries
# "spin" (ShopData.spin_factor: white starter 0.80, bought discs
# 1.03..1.57, 1.00 neutral). Spin works where real spin shows:
# cushion rebound (normal bounce + tangential kick along the
# cushion) and coin contact (striker keeps more sideways speed,
# throws the coin a little sideways). Pure function of piece
# state + the carried spin value, so online replay is identical
# on both phones; spin 1.00 reproduces the old solver exactly.
const SPIN_WALL_NORMAL := 0.35 # rebound restitution scale per spin point over/under 1.0
const SPIN_WALL_TANGENT := 0.20 # tangential kick along the cushion
const SPIN_COIN_TANGENT := 0.30 # striker sideways speed kept after coin contact
const SPIN_COIN_THROW := 0.06 # sideways throw given to a struck coin

## Cushion restitution for a piece with this spin factor.
static func wall_restitution(spin: float) -> float:
	return clampf(REST_WALL * (1.0 + (spin - 1.0) * SPIN_WALL_NORMAL), 0.60, 0.97)

## Tangential multiplier on a cushion hit / coin contact.
static func spin_tangent_factor(spin: float, per_point: float) -> float:
	return clampf(1.0 + (spin - 1.0) * per_point, 0.85, 1.25)
const TICKS_PER_SECOND := 120
const FIXED_DT := 1.0 / 120.0
const SOLVER_ITERATIONS := 10
const CCD_MAX_MOVE := 6.0 # px per substep (< coin radius 16)
const CCD_MAX_SUBSTEPS := 8

# Dec 19 lag fix: pocket centres are constants — the old code
# allocated a fresh Array of Vector2 on EVERY call, and the
# solver/all_stopped/hanging checks call this per piece per
# substep (hundreds of allocations a second during a break).
# Callers only read the centres, never mutate the array.
# Dec 21 (user photo 6783, refined that night): centres sit
# 30 px inside each surface corner, aligned with the visible
# board hole, and capture/rim use these same centres — a piece
# over the hole falls in, all 4 pockets identical. NO ring or
# cup is drawn over the painted pocket (v14.15 drew one; the
# user rejected it and the yellow aim ring with it — the 20
# paintings differ slightly, so no drawn ring can sit exactly
# balanced on every painted hole; board_view draws neither).
const POCKET_CENTERS := [
	Vector2(84, 314), Vector2(636, 314),
	Vector2(84, 866), Vector2(636, 866),
]

static func pocket_centers() -> Array:
	return POCKET_CENTERS

static func baseline_y(player: int) -> float:
	# player 0 = bottom (white/breaker side), player 1 = top.
	if player == 0:
		return BOARD_CENTER.y + SURFACE_HALF - BASELINE_OFFSET
	return BOARD_CENTER.y - SURFACE_HALF + BASELINE_OFFSET

## Which side of the board a seat shoots from. Dec 19 (user,
## screenshot 6569): in 4-player doubles the seats go ROUND the
## board — 0 bottom, 1 right, 2 top, 3 left — so partners (seat
## and seat+2) sit opposite each other and the turn (+1 each
## time, rules.gd) passes to the player on the right, then top,
## then left, round the board. The old mapping (1 top, 2 left,
## 3 right) put partners on adjacent sides and the turn jumped
## bottom -> top -> left -> right. Singles keep the old frame
## (0 bottom = me, 1 top = opponent on every phone).
static func seat_side(seat: int, player_count: int = 2) -> String:
	if player_count == 4:
		return ["bottom", "right", "top", "left"][int(seat) % 4]
	return ["bottom", "top", "left", "right"][int(seat) % 4]

## Striker start position for any seat, centred on their own
## baseline (see seat_side for which side that is).
static func baseline_pos(seat: int, player_count: int = 2) -> Vector2:
	match seat_side(seat, player_count):
		"bottom":
			return Vector2(BOARD_CENTER.x, BOARD_CENTER.y + SURFACE_HALF - BASELINE_OFFSET)
		"top":
			return Vector2(BOARD_CENTER.x, BOARD_CENTER.y - SURFACE_HALF + BASELINE_OFFSET)
		"left":
			return Vector2(BOARD_CENTER.x - SURFACE_HALF + BASELINE_OFFSET, BOARD_CENTER.y)
		_:
			return Vector2(BOARD_CENTER.x + SURFACE_HALF - BASELINE_OFFSET, BOARD_CENTER.y)

## Axis the striker slides along on this seat's baseline: "x" for
## the bottom/top seats, "y" for the left/right seats.
static func baseline_axis(seat: int, player_count: int = 2) -> String:
	return "y" if seat_side(seat, player_count) in ["left", "right"] else "x"

## Dec 22 (user screenshots 09:17-09:18, correcting v14.19):
## RED ONLY ON ACTUAL OVERLAP. The striker spot is BLOCKED
## (faint red ring, shooting disabled) only when the striker
## disc actually overlaps/cuts into a piece, even slightly:
## centre distance < striker radius + piece radius
## (22 + 16 = 38 px with the current sizes). A piece merely
## NEAR the striker with any clear visible gap — even 1 px —
## never shows red and never blocks the shot; the v14.19
## +6 px margin (blocked out to 44 px) is removed. Exactly
## touching (distance == 38, edges meeting, no overlap) is
## NOT blocked: only a real overlap blocks. Same rule for
## the player, bots and online replay, every side/mode —
## all of them gate on this one function.
static func placement_blocked(pieces: Array, striker_pos: Vector2) -> bool:
	for p in pieces:
		if not bool(p.get("active", false)) \
				or String(p.get("kind", "")) == "striker":
			continue
		var need := STRIKER_R + float(p.get("r", COIN_R))
		if striker_pos.distance_to(p["pos"]) < need:
			return true
	return false

## Nearest clear spot to `pos` sliding along `axis` ("x"/"y")
## inside the baseline span, searching outward in 2 px steps.
## Returns `pos` itself when already clear (or when the whole
## baseline is blocked, the least-bad end — callers still gate
## the shot on placement_blocked, so nothing fires from there).
static func nearest_clear_baseline_pos(pieces: Array,
		pos: Vector2, axis: String) -> Vector2:
	if not placement_blocked(pieces, pos):
		return pos
	var centre := BOARD_CENTER.x if axis == "x" else BOARD_CENTER.y
	for step in range(1, int(BASELINE_HALF_LEN) + 1, 2):
		for sign in [1.0, -1.0]:
			var cand := pos
			if axis == "x":
				cand.x = clampf(pos.x + sign * float(step),
					centre - BASELINE_HALF_LEN,
					centre + BASELINE_HALF_LEN)
			else:
				cand.y = clampf(pos.y + sign * float(step),
					centre - BASELINE_HALF_LEN,
					centre + BASELINE_HALF_LEN)
			if not placement_blocked(pieces, cand):
				return cand
	return pos

static func make_piece(kind: String, pos: Vector2) -> Dictionary:
	var r := COIN_R
	var mass := 1.0
	if kind == "striker":
		r = STRIKER_R
		mass = STRIKER_MASS
	return {"kind": kind, "pos": pos, "prev_pos": pos, "vel": Vector2.ZERO, "active": true, "r": r, "mass": mass, "spin": 1.0}

## Standard ICF setup (design doc 1.3): queen centre, alternating rings,
## whites forming a "Y" toward the breaker (bottom).
static func setup_pieces() -> Array:
	var pieces: Array = []
	pieces.append(make_piece("queen", BOARD_CENTER))
	# Inner ring: 6 coins, radius = one coin diameter + 1px.
	var inner_angles := [90.0, 30.0, 150.0, 210.0, 270.0, 330.0]
	var inner_colors := ["white", "black", "white", "black", "white", "black"]
	for i in range(6):
		var a := deg_to_rad(inner_angles[i])
		pieces.append(make_piece(inner_colors[i], BOARD_CENTER + Vector2(cos(a), sin(a)) * (COIN_R * 2.0 + 1.0)))
	# Outer ring: 12 coins at radius 54, alternating.
	for i in range(12):
		var a := deg_to_rad(float(i * 30))
		var color := "white" if i % 2 == 1 else "black"
		pieces.append(make_piece(color, BOARD_CENTER + Vector2(cos(a), sin(a)) * (COIN_R * 4.0 + 2.0)))
	# Striker starts on the bottom baseline, centred.
	pieces.append(make_piece("striker", Vector2(BOARD_CENTER.x, baseline_y(0))))
	return pieces

## Disc Pool setup (v10): NO queen, and fewer coins — 4 per side in
## 1v1 (8 on the board), 9 per side in 2v2 (18: inner ring of 6 +
## outer ring of 12, equal whites/blacks). One tight centre cluster
## so the break plays like the reference mode: pot all your own
## pucks to win. Striker starts on the bottom baseline, as usual.
static func setup_pieces_discpool(player_count: int = 2) -> Array:
	var pieces: Array = []
	var per_side := 4 if int(player_count) != 4 else 9
	if per_side <= 4:
		# 1v1: a single ring of 8, alternating colours. Dec 18: the
		# ring radius fits the bigger coins — neighbours sit one
		# diameter + 1 apart (chord = 2*R*sin(22.5°)), so the
		# cluster starts touching, never overlapping/popping apart
		# on the first physics step.
		var ring_r := (COIN_R * 2.0 + 1.0) / (2.0 * sin(PI / 8.0))
		for i in range(8):
			var a := deg_to_rad(float(i * 45))
			var color := "white" if i % 2 == 0 else "black"
			pieces.append(make_piece(color, BOARD_CENTER + Vector2(cos(a), sin(a)) * ring_r))
	else:
		# 2v2: inner ring 6 (3 white / 3 black) + outer ring 12
		# (6 white / 6 black) — the classic rings minus the queen.
		var inner_colors := ["white", "black", "white", "black", "white", "black"]
		var inner_angles := [90.0, 30.0, 150.0, 210.0, 270.0, 330.0]
		for i in range(6):
			var a2 := deg_to_rad(inner_angles[i])
			pieces.append(make_piece(inner_colors[i], BOARD_CENTER + Vector2(cos(a2), sin(a2)) * (COIN_R * 2.0 + 1.0)))
		for i in range(12):
			var a3 := deg_to_rad(float(i * 30))
			var color3 := "white" if i % 2 == 1 else "black"
			pieces.append(make_piece(color3, BOARD_CENTER + Vector2(cos(a3), sin(a3)) * (COIN_R * 4.0 + 2.0)))
	pieces.append(make_piece("striker", Vector2(BOARD_CENTER.x, baseline_y(0))))
	return pieces

## Capture radius for one piece: POCKET_CAPTURE for a coin, scaled
## up for the bigger striker so "centre over the visible hole"
## means the same thing for every piece.
static func pocket_capture_radius(piece: Dictionary) -> float:
	return POCKET_CAPTURE + maxf(0.0, float(piece["r"]) - COIN_R) * 0.5

## Rim zone for one piece: centre within capture radius + piece
## radius means the disc overlaps the visible hole (capture 28
## ~ art hole radius). A slow/resting piece there tips in; it
## must never rest on the pocket (Dec 19, screenshot 6567).
static func pocket_rim_zone(piece: Dictionary) -> float:
	return pocket_capture_radius(piece) + float(piece["r"])

## Is this piece hanging over a pocket (in the rim zone)?
static func hanging_over_pocket(piece: Dictionary) -> bool:
	if not bool(piece["active"]):
		return false
	for c in pocket_centers():
		if (piece["pos"] as Vector2).distance_to(c) <= pocket_rim_zone(piece):
			return true
	return false

static func _pocket_hit(pos: Vector2, radius: float = POCKET_CAPTURE) -> int:
	var centers := pocket_centers()
	for i in range(centers.size()):
		if pos.distance_to(centers[i]) <= radius:
			return i
	return -1

## CCD pocket capture: the swept segment from->to passes within
## the piece's capture radius of a pocket centre (a fast piece
## cannot jump over the hole between two steps).
static func _pocket_hit_segment(from: Vector2, to: Vector2, radius: float = POCKET_CAPTURE) -> int:
	var centers := pocket_centers()
	var seg := to - from
	var len2 := seg.length_squared()
	for i in range(centers.size()):
		var t := 0.0
		if len2 > 0.0001:
			t = clampf((centers[i] - from).dot(seg) / len2, 0.0, 1.0)
		if (from + seg * t).distance_to(centers[i]) <= radius:
			return i
	return -1

static func clamp_speed(vel: Vector2) -> Vector2:
	var s := vel.length()
	if s > HARD_MAX_SPEED:
		return vel * (HARD_MAX_SPEED / s)
	return vel

## Substeps needed so the fastest piece moves <= CCD_MAX_MOVE px
## per substep. Pure function of state: deterministic on both phones.
static func ccd_substeps(pieces: Array, dt: float) -> int:
	var fastest := 0.0
	for p in pieces:
		if p["active"]:
			fastest = maxf(fastest, (p["vel"] as Vector2).length())
	if fastest <= 0.0:
		return 1
	return clampi(int(ceil(fastest * dt / CCD_MAX_MOVE)), 1, CCD_MAX_SUBSTEPS)

## One fixed physics step. Returns array of pocketed piece dicts this step.
## Dec 15 (user): optional `events` collects real collision/wall
## hits ({type, force}) so the match screen can play the actual
## piece-hit / cushion sounds at the moment they happen. The
## solver itself is unchanged — events are read-only observation.
## Dec 17: prev_pos snapshot for render interpolation, CCD
## substeps, solver iterations, damping, speed clamp, clean stop.
static func step(pieces: Array, dt: float, events: Array = []) -> Array:
	var pocketed: Array = []
	for p in pieces:
		p["prev_pos"] = p["pos"]
		if p["active"]:
			p["vel"] = clamp_speed(p["vel"])
	var substeps := ccd_substeps(pieces, dt)
	var sub_dt := dt / float(substeps)
	for s in range(substeps):
		_substep(pieces, sub_dt, events, pocketed)
	# Clean stop + final clamp: nothing creeps, nothing exceeds
	# the hard speed cap after impulses.
	for p in pieces:
		if not p["active"]:
			continue
		var v: Vector2 = clamp_speed(p["vel"])
		if v.length() < MIN_SPEED:
			v = Vector2.ZERO
		p["vel"] = v
	return pocketed

static func _substep(pieces: Array, dt: float, events: Array, pocketed: Array) -> void:
	var left := BOARD_CENTER.x - SURFACE_HALF
	var right := BOARD_CENTER.x + SURFACE_HALF
	var top := BOARD_CENTER.y - SURFACE_HALF
	var bottom := BOARD_CENTER.y + SURFACE_HALF
	# Rim tip-in (Dec 18, screenshot 6460; widened Dec 19,
	# screenshot 6567): a slow or resting piece whose disc still
	# hangs over a hole (centre within pocket_rim_zone) but
	# outside capture radius is
	# pulled toward the pocket centre until the swept capture
	# takes it — no piece ever rests on a pocket. Fast pieces are
	# untouched: clipping the rim at speed is not a fall. Pure
	# function of state, so online replay stays bit-identical.
	var centers := pocket_centers()
	for p in pieces:
		if not p["active"]:
			continue
		var vel0: Vector2 = p["vel"]
		if vel0.length() > RIM_PULL_MAX_SPEED:
			continue
		var pos0: Vector2 = p["pos"]
		var rim_zone := pocket_rim_zone(p)
		for c in centers:
			var to_pocket: Vector2 = c - pos0
			var dist := to_pocket.length()
			if dist > pocket_capture_radius(p) and dist <= rim_zone:
				var dir := to_pocket / dist
				var nv: Vector2 = vel0 + dir * RIM_PULL_ACCEL * dt
				if nv.length() < RIM_PULL_MIN_SPEED:
					nv = dir * RIM_PULL_MIN_SPEED
				p["vel"] = nv
				break
	# Integrate: damping + friction first (semi-implicit), then move.
	for p in pieces:
		if not p["active"]:
			continue
		var vel: Vector2 = p["vel"]
		if vel.length() < 0.001:
			continue
		var damp := DAMP_STRIKER if String(p["kind"]) == "striker" else DAMP_COIN
		vel *= exp(-damp * DAMP_SCALE * dt)
		var speed := vel.length()
		var ns := maxf(0.0, speed - FRICTION * dt)
		if ns < MIN_SPEED:
			p["vel"] = Vector2.ZERO
			continue
		vel = vel.normalized() * ns
		p["vel"] = vel
		var from: Vector2 = p["pos"]
		var pos: Vector2 = from + vel * dt
		p["pos"] = pos
		# Pocket capture first (pockets are holes in the corners — no
		# bounce), swept along the segment this substep travelled.
		var pocket_idx := _pocket_hit_segment(from, pos, pocket_capture_radius(p))
		if pocket_idx >= 0:
			p["pocket_idx"] = pocket_idx
			p["active"] = false
			p["vel"] = Vector2.ZERO
			pocketed.append(p)
			continue
		# Walls.
		var r: float = p["r"]
		var v: Vector2 = p["vel"]
		var hit_wall := 0.0
		# Dec 21 SPIN: only the striker carries spin; coins bounce
		# exactly as before (spin 1.0 = old solver).
		var spin_f := float(p.get("spin", 1.0)) if String(p["kind"]) == "striker" else 1.0
		var rest_w := wall_restitution(spin_f)
		var tang_w := spin_tangent_factor(spin_f, SPIN_WALL_TANGENT)
		if pos.x - r < left:
			pos.x = left + r
			hit_wall = absf(v.x)
			v.x = -v.x * rest_w
			v.y *= tang_w
		elif pos.x + r > right:
			pos.x = right - r
			hit_wall = absf(v.x)
			v.x = -v.x * rest_w
			v.y *= tang_w
		if pos.y - r < top:
			pos.y = top + r
			hit_wall = maxf(hit_wall, absf(v.y))
			v.y = -v.y * rest_w
			v.x *= tang_w
		elif pos.y + r > bottom:
			pos.y = bottom - r
			hit_wall = maxf(hit_wall, absf(v.y))
			v.y = -v.y * rest_w
			v.x *= tang_w
		if hit_wall > 40.0:
			events.append({"type": "wall", "force": hit_wall,
				"kind": String(p["kind"]), "x": pos.x})
		p["pos"] = pos
		p["vel"] = v
	# Coin-coin collisions (impulse + positional correction),
	# SOLVER_ITERATIONS passes so a tight cluster fully separates
	# instead of jittering; early-out once nothing overlaps.
	# Dec 19 lag fix (user phone: pieces stutter when hit at the
	# start): the pair loop ran on piece DICTIONARIES — every
	# a["pos"]/a["vel"]/a["r"] is a hash lookup, 171 pairs x up to
	# 10 iterations x CCD substeps x 120 ticks on the main thread.
	# The solver now runs on flat local arrays extracted once per
	# substep and written back after; pair order and every
	# arithmetic operation are IDENTICAL to the dictionary version
	# (online replay determinism preserved), and non-overlapping
	# pairs skip on squared distance without a sqrt.
	var np := pieces.size()
	var spos := PackedVector2Array()
	var svel := PackedVector2Array()
	var sr := PackedFloat32Array()
	var smass := PackedFloat32Array()
	var sactive := PackedByteArray()
	var sstriker := PackedByteArray()
	var sspin := PackedFloat32Array()
	spos.resize(np); svel.resize(np); sr.resize(np)
	smass.resize(np); sactive.resize(np); sstriker.resize(np)
	sspin.resize(np)
	for i in range(np):
		var pd: Dictionary = pieces[i]
		spos[i] = pd["pos"]
		svel[i] = pd["vel"]
		sr[i] = pd["r"]
		smass[i] = pd["mass"]
		sactive[i] = 1 if pd["active"] else 0
		sstriker[i] = 1 if String(pd["kind"]) == "striker" else 0
		sspin[i] = float(pd.get("spin", 1.0)) if sstriker[i] == 1 else 1.0
	for iteration in range(SOLVER_ITERATIONS):
		var any_overlap := false
		for i in range(np):
			if sactive[i] == 0:
				continue
			for j in range(i + 1, np):
				if sactive[j] == 0:
					continue
				var delta: Vector2 = spos[j] - spos[i]
				var min_dist: float = sr[i] + sr[j]
				if delta.length_squared() >= min_dist * min_dist:
					continue
				var dist := delta.length()
				any_overlap = true
				# Dec 16 night (Law 65/68 audit): an exactly stacked pair
				# (dist ~ 0) used to be skipped forever, freezing two
				# coins merged as one. Separate along a fixed axis.
				var n := delta / dist if dist >= 0.001 else Vector2(1, 0)
				var overlap := min_dist - dist
				var total_mass: float = smass[i] + smass[j]
				spos[i] = spos[i] - n * overlap * (smass[j] / total_mass)
				spos[j] = spos[j] + n * overlap * (smass[i] / total_mass)
				var rel: Vector2 = svel[j] - svel[i]
				var vn := rel.dot(n)
				if vn < 0.0:
					if -vn > 25.0:
						events.append({"type": "collision", "force": -vn,
							"striker": sstriker[i] == 1 or sstriker[j] == 1,
							"x": (spos[i].x + spos[j].x) * 0.5})
					var ma: float = smass[i]
					var mb: float = smass[j]
					var impulse := -(1.0 + REST_COIN) * vn / (1.0 / ma + 1.0 / mb)
					svel[i] = svel[i] - n * (impulse / ma)
					svel[j] = svel[j] + n * (impulse / mb)
					# Dec 21 SPIN on coin contact: the striker keeps
					# more (bought disc) or less (white starter) of
					# its sideways speed, and throws the coin a
					# little sideways in the striker's travel
					# direction. Spin 1.0 changes nothing.
					if sstriker[i] == 1 or sstriker[j] == 1:
						var si := i if sstriker[i] == 1 else j
						var ci := j if si == i else i
						var sp := sspin[si]
						if sp != 1.0:
							var tang := Vector2(-n.y, n.x)
							var sv_t := svel[si].dot(tang)
							svel[si] = svel[si] + tang * sv_t * (spin_tangent_factor(sp, SPIN_COIN_TANGENT) - 1.0)
							svel[ci] = svel[ci] + tang * sv_t * (sp - 1.0) * SPIN_COIN_THROW
		# Dec 16 night (Law 65 overboard audit): positional correction
		# above can push a piece into/through a wall. A coin can never
		# leave the playing surface in the app (no overboard placing
		# step exists), so clamp every active piece back inside.
		for i in range(np):
			if sactive[i] == 0:
				continue
			var pos: Vector2 = spos[i]
			var r: float = sr[i]
			pos.x = clampf(pos.x, left + r, right - r)
			pos.y = clampf(pos.y, top + r, bottom - r)
			spos[i] = pos
		if not any_overlap:
			break
	for i in range(np):
		pieces[i]["pos"] = spos[i]
		pieces[i]["vel"] = svel[i]
	# A piece pushed into a pocket by positional correction (even at
	# rest) has still fallen in — capture it now, not next shot.
	# This loop also sweeps every resting piece each substep, so a
	# piece left over a hole by any path (correction, placement,
	# resync) can never sit there into the next turn.
	for p in pieces:
		if not p["active"]:
			continue
		var pocket_idx := _pocket_hit(p["pos"], pocket_capture_radius(p))
		if pocket_idx >= 0:
			p["pocket_idx"] = pocket_idx
			p["active"] = false
			p["vel"] = Vector2.ZERO
			pocketed.append(p)

static func all_stopped(pieces: Array) -> bool:
	for p in pieces:
		if not p["active"]:
			continue
		if (p["vel"] as Vector2).length() >= MIN_SPEED:
			return false
		# Dec 19 (screenshot 6567): a resting piece hanging over
		# a pocket is NOT settled — rim pull tips it in on the
		# next step, so the shot must keep simulating until it
		# falls. Without this, positional correction could push
		# a coin over the rim in the very step everything stops,
		# stranding it on the hole into the next turn.
		if hanging_over_pocket(p):
			return false
	return true

## Simulate a shot to rest. Returns {"pocketed": [kinds], "striker_pocketed": bool}.
## Used by tests (and AI evaluation). Max 8 simulated seconds.
static func simulate(pieces: Array, max_seconds: float = 8.0) -> Dictionary:
	var pocketed_kinds: Array = []
	var striker_pocketed := false
	var steps := int(max_seconds / FIXED_DT)
	for i in range(steps):
		var hit := step(pieces, FIXED_DT)
		for p in hit:
			if p["kind"] == "striker":
				striker_pocketed = true
			else:
				pocketed_kinds.append(p["kind"])
		if all_stopped(pieces):
			break
	return {"pocketed": pocketed_kinds, "striker_pocketed": striker_pocketed}

## Ray vs circle: returns distance t along ray or -1. Used by the aim guide
## and the AI to test whether a path is clear.
static func ray_circle(origin: Vector2, dir: Vector2, centre: Vector2, radius: float) -> float:
	var oc := centre - origin
	var t := oc.dot(dir)
	if t < 0.0:
		return -1.0
	var d2 := oc.length_squared() - t * t
	var r2 := radius * radius
	if d2 > r2:
		return -1.0
	return t - sqrt(r2 - d2)

## Is the segment from->to clear of all pieces (except `ignore`
## and the striker itself — the shooter is never its own blocker)?
## Dec 17: segment-distance check, not ray entry — a coin sitting
## within clearance of the segment START (entry distance negative)
## used to read as "clear", so the bot aimed straight through a
## fence coin 25 px from its striker.
static func path_clear(pieces: Array, from: Vector2, to: Vector2, ignore: Dictionary = {}) -> bool:
	var dir := to - from
	var length := dir.length()
	if length < 1.0:
		return true
	dir = dir / length
	for p in pieces:
		if not p["active"] or p == ignore or p["kind"] == "striker":
			continue
		var rel: Vector2 = p["pos"] - from
		var t := clampf(rel.dot(dir), 0.0, length)
		var closest: Vector2 = from + dir * t
		if closest.distance_to(p["pos"]) < float(p["r"]) + COIN_R + 1.0:
			return false
	return true
