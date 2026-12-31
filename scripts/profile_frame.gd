class_name ProfileFrame
extends RefCounted

## Dec 16 (user, 12:12 + 14:13): HIS supplied frames are the
## profile frames now — exact art, level number stamped on each
## frame, split transparent (centre hole too) into
## art/frames_dec16/. A real player's frame falls by their
## actual level/XP (Save.level() = xp/500 + 1): LV1-9 have
## their OWN exact frame each (6372-6379 = LV.1/2/3/4/6/7/8/9,
## LV.5 from sheet 6363), then the highest supplied tier at or
## below their level (Lv10-14 -> LV.10, ... Lv50-59 -> LV.50,
## Lv100+ -> LV.100).
## The stamped number is the TIER, never fake-edited to the exact
## level; screens that already show the exact level as text keep
## showing it. Duplicate designs on the sheets (LV.5/30/60/80/90
## twice): ONE chosen design per tier, used everywhere; the other
## design is kept as lvXX_alt.png for his swap check.
## Chosen: LV.5 gold/red (the sheet's second LV.5 — it matches
## his LV.4/LV.6 sequence; bronze kept as lv5.png for a swap),
## LV.30 first gold, LV.60 gold/blue, LV.80 gold winged,
## LV.90 gold crown-wing.
##
## WORLD RANK beats level for the top 3 (his rule Dec 16 08:26):
##   world #1  supplied WORLD #1 frame (6366), exact
##   world #2  silver frame + number 2
##   world #3  platinum frame + number 3
## #2/#3 use his supplied unlabelled gold frame (6366)
## recoloured silver/platinum (world2/world3.png, red gems
## kept) — the old royal frame stood out (white
## corner pockets, different style) next to the supplied set,
## replaced Dec 16. Same art family as WORLD #1, transparent
## centre, number medallion says 2 / 3.
## Everyone else (rank 0 / 4+ / unknown) gets the level frame.
## Real world ranks are not live yet, so callers pass world_rank
## only when they truly have it — nobody gets a fake rank frame.
## The unlabelled supplied gold frame is the VS searching
## placeholder (no person yet, so no level stamped on it).
## RANK 1 / WORLD #10 / WORLD #100 / TOP FRIEND frames are split
## and kept in art/frames_dec16/ but not wired to anyone.
##
## Sparkle/glow grows with tier; the frame art itself is never
## tinted or stretched. Photo sits centred in each frame's real
## hole (measured per frame below), nothing cut.
## Freeze-safe: overlay redraws at ~20 fps.

# [tier level, texture, hole centre x, hole centre y, hole width]
# (fractions of the square frame, measured from the split art)
const TIERS := [
	[1, "res://art/frames_dec16/lv1.png", 0.500, 0.475, 0.723],
	[2, "res://art/frames_dec16/lv2.png", 0.498, 0.473, 0.719],
	[3, "res://art/frames_dec16/lv3.png", 0.500, 0.479, 0.711],
	[4, "res://art/frames_dec16/lv4.png", 0.501, 0.485, 0.670],
	[5, "res://art/frames_dec16/lv5_alt.png", 0.502, 0.495, 0.649],
	[6, "res://art/frames_dec16/lv6.png", 0.501, 0.485, 0.670],
	[7, "res://art/frames_dec16/lv7.png", 0.500, 0.488, 0.676],
	[8, "res://art/frames_dec16/lv8.png", 0.500, 0.483, 0.668],
	[9, "res://art/frames_dec16/lv9.png", 0.500, 0.482, 0.668],
	[10, "res://art/frames_dec16/lv10.png", 0.493, 0.486, 0.660],
	[15, "res://art/frames_dec16/lv15.png", 0.498, 0.485, 0.661],
	[20, "res://art/frames_dec16/lv20.png", 0.498, 0.483, 0.648],
	[25, "res://art/frames_dec16/lv25.png", 0.498, 0.487, 0.643],
	[30, "res://art/frames_dec16/lv30.png", 0.500, 0.493, 0.659],
	[35, "res://art/frames_dec16/lv35.png", 0.497, 0.489, 0.622],
	[40, "res://art/frames_dec16/lv40.png", 0.498, 0.493, 0.622],
	[45, "res://art/frames_dec16/lv45.png", 0.495, 0.489, 0.593],
	[50, "res://art/frames_dec16/lv50.png", 0.492, 0.494, 0.566],
	[60, "res://art/frames_dec16/lv60.png", 0.495, 0.498, 0.631],
	[70, "res://art/frames_dec16/lv70.png", 0.498, 0.502, 0.630],
	[80, "res://art/frames_dec16/lv80.png", 0.497, 0.507, 0.632],
	[90, "res://art/frames_dec16/lv90.png", 0.498, 0.513, 0.608],
	[100, "res://art/frames_dec16/lv100.png", 0.506, 0.525, 0.565],
]

const WORLD1_TEX := "res://art/frames_dec16/world1.png"
const PLAIN_GOLD_TEX := "res://art/frames_dec16/gold_plain.png"
# World #2/#3: his supplied unlabelled gold frame recoloured
# silver/platinum (old royal frame stood out — replaced).
const WORLD2_TEX := "res://art/frames_dec16/world2.png"
const WORLD3_TEX := "res://art/frames_dec16/world3.png"

# [name, tint, glow colour, sparkles] for world ranks 1..3.
const RANK_FRAMES := [
	["WORLD #1", Color.WHITE, Color(1.0, 0.80, 0.22), 22],
	["World #2 Silver", Color.WHITE, Color(0.85, 0.90, 1.0), 20],
	["World #3 Platinum", Color.WHITE, Color(0.62, 0.85, 1.0), 18],
]

## Index of the supplied tier a real level falls to.
static func tier_for_level(level: int) -> int:
	var tier := 0
	for i in range(TIERS.size()):
		if level >= int(TIERS[i][0]):
			tier = i
	return tier

## The stamped tier number for a real level (5, 10, ... 100).
static func tier_level(level: int) -> int:
	return int(TIERS[tier_for_level(level)][0])

static func is_rank_frame(world_rank: int) -> bool:
	return world_rank >= 1 and world_rank <= 3

static func tier_name(level: int) -> String:
	return "LV.%d" % tier_level(level)

## Frame name for this person: world top-3 name, else LV tier.
static func frame_name(level: int, world_rank: int = 0) -> String:
	if is_rank_frame(world_rank):
		return String(RANK_FRAMES[world_rank - 1][0])
	return tier_name(level)

## Exact supplied art is never tinted (world2/world3 are
## recoloured files, not a runtime tint).
static func tint_for(level: int, world_rank: int = 0) -> Color:
	if is_rank_frame(world_rank):
		return RANK_FRAMES[world_rank - 1][1]
	return Color.WHITE

static func tint_for_level(_level: int) -> Color:
	return Color.WHITE

## Dec 20 (user: only what is shown runs): frame textures are
## loaded on demand and cached (max a few resident), not 27 const
## preloads decoded the first time home touches ProfileFrame and
## pinned all session including in match.
static var _tex_cache := {}

static func _tex(path: String) -> Texture2D:
	if not _tex_cache.has(path):
		if _tex_cache.size() >= 6:
			_tex_cache.clear()
		_tex_cache[path] = load(path) as Texture2D
	return _tex_cache[path]

## The exact frame texture for this person.
static func texture_for(level: int, world_rank: int = 0) -> Texture2D:
	if world_rank == 1:
		return _tex(WORLD1_TEX)
	if world_rank == 2:
		return _tex(WORLD2_TEX)
	if world_rank == 3:
		return _tex(WORLD3_TEX)
	return _tex(String(TIERS[tier_for_level(level)][1]))

## VS searching placeholder: supplied unlabelled gold frame.
static func placeholder_texture() -> Texture2D:
	return _tex(PLAIN_GOLD_TEX)

## Sparkle grows with tier: LV.1 = 2 ... LV.100 = 16, world
## top-3 shine most (18/20/22).
static func sparkle_count(level: int, world_rank: int = 0) -> int:
	if is_rank_frame(world_rank):
		return int(RANK_FRAMES[world_rank - 1][3])
	return mini(16, 2 + tier_level(level) / 7)

static func _hole(level: int, world_rank: int) -> Array:
	# [centre x, centre y, hole width] as frame fractions.
	if world_rank == 1:
		return [0.504, 0.512, 0.462]
	if world_rank == 2 or world_rank == 3:
		return [0.503, 0.517, 0.586] # supplied gold frame hole
	var t: Array = TIERS[tier_for_level(level)]
	return [t[2], t[3], t[4]]

## Where the photo/disc sits inside a holder of `size`: centred
## in the frame's real hole, a touch larger so no gap shows
## between photo edge and ring.
static func photo_rect(level: int, world_rank: int, size: Vector2) -> Rect2:
	var hole := _hole(level, world_rank)
	var d := float(hole[2]) * 1.07 * minf(size.x, size.y)
	var c := Vector2(float(hole[0]) * size.x, float(hole[1]) * size.y)
	return Rect2(c - Vector2(d, d) * 0.5, Vector2(d, d))

static func placeholder_photo_rect(size: Vector2) -> Rect2:
	var d := 0.586 * 1.07 * minf(size.x, size.y)
	var c := Vector2(0.500 * size.x, 0.517 * size.y)
	return Rect2(c - Vector2(d, d) * 0.5, Vector2(d, d))

## Put this person's exact frame on frame_node + animated
## sparkle overlay over holder. Returns the overlay (set_level()
## re-tiers frame + photo when the level/rank becomes known).
static func apply(frame_node: CanvasItem, holder: Control, level: int,
		world_rank: int = 0) -> Overlay:
	return add_overlay(holder, level, world_rank, frame_node)

static func add_overlay(holder: Control, level: int,
		world_rank: int = 0, frame_node: CanvasItem = null) -> Overlay:
	var ov := Overlay.new()
	ov.name = "LevelFrameOverlay"
	ov.set_anchors_preset(Control.PRESET_FULL_RECT)
	ov.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ov.frame_node = frame_node
	holder.add_child(ov)
	ov.set_level(level, world_rank)
	return ov

## Sparkle + pulsing glow over the supplied frame (drawn by an
## Overlay, or directly from AvatarView._draw on the VS screen).
## The art itself never moves or tints; sparkles drift slowly
## around the frame and grow with tier.
static func draw_tier(item: CanvasItem, sz: Vector2, level: int, t: float,
		world_rank: int = 0) -> void:
	if sz.x <= 4.0:
		return
	var ranked := is_rank_frame(world_rank)
	var tier := tier_for_level(level)
	var sparkles := sparkle_count(level, world_rank)
	var base: Color = RANK_FRAMES[world_rank - 1][2] if ranked \
		else Color(1.0, 0.85, 0.40)
	# glow strength band by stamped tier (LV.100 = 14, as before)
	var shine := 6 if ranked else tier_level(level) * 14 / 100
	var hole := _hole(level, world_rank)
	var centre := Vector2(float(hole[0]) * sz.x, float(hole[1]) * sz.y)
	var ring_r := float(hole[2]) * 0.5 * minf(sz.x, sz.y)
	var unit := minf(sz.x, sz.y) / 128.0
	# Pulsing glow hugging the ring, stronger every tier.
	if shine >= 3:
		var pulse := 0.5 + 0.5 * sin(t * (2.0 + 0.15 * shine))
		for i in range(3, 0, -1):
			var gc := base
			gc.a = (0.020 + 0.011 * shine) * (0.6 + 0.4 * pulse) / float(i)
			item.draw_arc(centre, ring_r * 1.04, 0.0, TAU, 64, gc,
				(3.0 + 3.0 * i + 0.8 * shine) * unit, true)
	# Twinkling 4-point sparkles around the frame; more + bigger
	# every tier, drifting slowly so the frame feels alive.
	var drift := t * (0.10 + 0.02 * shine)
	for i in range(sparkles):
		var a := drift + float(i) * TAU / float(sparkles) + 0.35
		var pos := sz * 0.5 + Vector2(cos(a), sin(a)) \
			* minf(sz.x, sz.y) * 0.465
		var tw := 0.5 + 0.5 * sin(t * (2.4 + 0.25 * shine) + float(i) * 2.3)
		if tw < 0.25:
			continue
		var r := (2.6 + 4.0 * tw + shine * 0.55) * unit
		var col := Color(1.0, 0.96, 0.78, 0.35 + 0.65 * tw)
		var pts := PackedVector2Array()
		for k in range(8):
			var ang := float(k) * PI / 4.0
			var rad := r if k % 2 == 0 else r * 0.28
			pts.append(pos + Vector2(cos(ang), sin(ang)) * rad)
		item.draw_colored_polygon(pts, col)
	# World #2/#3 only: number medallion on the silver /
	# platinum frame. World #1's supplied art already says it.
	if world_rank == 2 or world_rank == 3:
		var med_r := minf(sz.x, sz.y) * 0.115
		var med_c := Vector2(sz.x * 0.5, sz.y * 0.875)
		var rim := base.darkened(0.35)
		item.draw_circle(med_c, med_r, rim)
		item.draw_circle(med_c, med_r * 0.84, base.lightened(0.25))
		item.draw_arc(med_c, med_r * 0.84, 0.0, TAU, 40,
			Color(1, 1, 1, 0.55), maxf(1.0, 1.2 * unit), true)
		var font := preload("res://art/royal/Cinzel-Bold.ttf")
		var txt := str(world_rank)
		var fs := int(med_r * 1.25)
		var ts := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		item.draw_string(font, med_c + Vector2(-ts.x * 0.5, ts.y * 0.35) + Vector2(1, 2),
			txt, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs,
			Color(1.0, 0.96, 0.80, 0.75))
		item.draw_string(font, med_c + Vector2(-ts.x * 0.5, ts.y * 0.35),
			txt, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs,
			Color(0.12, 0.09, 0.04))

## Animated overlay Control: holds level/rank, keeps the frame
## texture + photo placement matched to them, throttles redraws.
class Overlay:
	extends Control
	var level := 1
	var world_rank := 0 # 1/2/3 = world frame, else level frame
	var frame_node: CanvasItem = null
	var _t := 0.0
	var _accum := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_t = randf() * 10.0 # frames never sparkle in lockstep

	## p_world_rank -1 keeps the rank already set (HUD refreshes
	## call set_level(level) every frame and must not clear it).
	func set_level(p_level: int, p_world_rank: int = -1) -> void:
		level = maxi(1, p_level)
		if p_world_rank >= 0:
			world_rank = p_world_rank
		set_meta("level", level)
		set_meta("world_rank", world_rank)
		set_meta("tier", ProfileFrame.tier_for_level(level))
		set_meta("tier_name", ProfileFrame.frame_name(level, world_rank))
		_sync_frame()
		set_process(true)
		queue_redraw()

	func _sync_frame() -> void:
		if frame_node is TextureRect:
			var fr := frame_node as TextureRect
			var tex := ProfileFrame.texture_for(level, world_rank)
			if fr.texture != tex:
				fr.texture = tex
			fr.modulate = ProfileFrame.tint_for(level, world_rank)
		# Photo/disc siblings tagged FramePhoto stay centred in
		# this frame's real hole when the tier changes.
		var parent := get_parent() as Control
		if parent == null or parent.size.x <= 0.0:
			return
		var rect := ProfileFrame.photo_rect(level, world_rank, parent.size)
		for sib in parent.get_children():
			if sib.name == "FramePhoto" and sib is Control:
				(sib as Control).position = rect.position
				(sib as Control).size = rect.size

	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED:
			_sync_frame()

	func _process(delta: float) -> void:
		# Dec 20: no redraw work when hidden or scrolled off-screen
		# (friends/leaderboard lists carry many framed avatars).
		if not is_visible_in_tree():
			return
		if not get_global_rect().intersects(get_viewport_rect()):
			return
		_t += delta
		_accum += delta
		if _accum >= maxf(0.05, QualityManager.anim_step()): # tier step, freeze-safe
			_accum = 0.0
			queue_redraw()

	func _draw() -> void:
		ProfileFrame.draw_tier(self, size, level, _t, world_rank)
