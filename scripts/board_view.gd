class_name BoardView
extends Node2D

## Draws the whole carrom board: wood, markings, pockets, coins, striker,
## aim guide and pocketing puffs. All procedural — no image assets.

var pieces: Array = []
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
## burns — fire aura + fire trail + impact flash. The free Golden Sun
## (price 0) stays plain. The expensive ones also get the trajectory
## preview in the aim guide. Prices are post-x100 (see save_data).
const FIRE_TRAJECTORY_MIN_PRICE := 1500000 # Golden Striker and above (Dec 12 prices)
var _fire_trail: Array = [] # {pos, life, max} — fading fire trail
var _fire_flash: Array = [] # {pos, life, max} — impact bursts

## v10.8 premium striker tiers. Fire = any striker bought with coins
## (price > 0). Trajectory = the expensive ones (Golden Striker and
## above, price >= 500000). The free Golden Sun gets neither.
func _striker_price() -> int:
	return int(ShopData.striker_by_id(striker_id).get("price", 0))

func striker_has_fire() -> bool:
	return _striker_price() > 0

func striker_has_trajectory() -> bool:
	return _striker_price() >= FIRE_TRAJECTORY_MIN_PRICE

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
var pocket_glow := -1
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

var _grain: Array = []
var _puffs: Array = []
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
	puck_id = EquipmentData.puck_by_id(p_puck_id)["id"]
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

func _ready() -> void:
	_font = ThemeDB.fallback_font
	quality_low = _is_low_end_gpu()
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	var grain_count := GRAIN_LOW if quality_low else GRAIN_HIGH
	for i in range(grain_count):
		var x := CarromPhysics.BOARD_CENTER.x - CarromPhysics.SURFACE_HALF + rng.randf() * 2.0 * CarromPhysics.SURFACE_HALF
		_grain.append({"x": x, "amp": rng.randf_range(2.0, 7.0), "phase": rng.randf() * TAU, "dark": rng.randf_range(0.03, 0.07)})
	if not _is_static_painter:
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
	_static_painter.board_id = board_id
	_static_painter.pocket_id = pocket_id
	_static_painter.puck_id = puck_id
	_static_painter.draw_backdrop = false
	_static_painter.show_labels = false
	_static_painter.position = -rect.position
	_static_vp.add_child(_static_painter)
	_static_dirty = false

func spawn_puff(pos: Vector2, color: Color) -> void:
	_puffs.append({"pos": pos, "life": 0.35, "max": 0.35, "color": color})

func _process(delta: float) -> void:
	# F2: the static painter never re-renders on its own — it only
	# redraws when _invalidate_static() re-arms UPDATE_ONCE.
	if _is_static_painter:
		return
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
	queue_redraw()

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
	var clean_id2 := board_id if (board_id.begins_with("board") and board_id.length() == 7) else "board01"
	var btex2 := load("res://art/boards20c/%s.jpg" % clean_id2) as Texture2D if draw_board_image else null
	if btex2 != null:
		var fr2 := Rect2(c - Vector2(half + frame, half + frame), Vector2(2.0 * (half + frame), 2.0 * (half + frame)))
		draw_texture_rect(btex2, fr2, false)
		draw_rect(fr2, Color(0.95, 0.78, 0.32), false, 4.0)
		var rim_c3: Color = EquipmentData.pocket_by_id(pocket_id)["rim"]
		for pp3 in CarromPhysics.pocket_centers():
			draw_circle(pp3, CarromPhysics.POCKET_R + 4.0, Color(0, 0, 0, 0.45), true, -1.0, true)
			draw_circle(pp3, CarromPhysics.POCKET_R, Color(0.02, 0.02, 0.02), true, -1.0, true)
			draw_arc(pp3, CarromPhysics.POCKET_R + 2.0, 0, TAU, 28, Color(rim_c3, 0.95), 2.5, true)
			draw_circle(pp3 + Vector2(-6, -7), 3.5, Color(1, 1, 1, 0.9), true, -1.0, true)
	elif not draw_board_image:
		var rim_c4: Color = EquipmentData.pocket_by_id(pocket_id)["rim"]
		for pp4 in CarromPhysics.pocket_centers():
			draw_circle(pp4, CarromPhysics.POCKET_R + 4.0, Color(0, 0, 0, 0.45), true, -1.0, true)
			draw_circle(pp4, CarromPhysics.POCKET_R, Color(0.02, 0.02, 0.02), true, -1.0, true)
			draw_arc(pp4, CarromPhysics.POCKET_R + 2.0, 0, TAU, 28, Color(rim_c4, 0.95), 2.5, true)
			draw_circle(pp4 + Vector2(-6, -7), 3.5, Color(1, 1, 1, 0.9), true, -1.0, true)
	# Pocket glow (animated pulse — dynamic, never in the cache).
	if pocket_glow >= 0:
		var pockets := CarromPhysics.pocket_centers()
		var pp: Vector2 = pockets[pocket_glow]
		var t := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 150.0)
		draw_arc(pp, CarromPhysics.POCKET_R + 7.0, 0, TAU, 32, Color(1.0, 0.85, 0.3, 0.6 + 0.4 * t), 4.0, true)
	# v10-equipment: striker trail — record the striker's position
	# while it slides, and draw the fading trail under the pieces.
	if trail_id != "none":
		var tr: Dictionary = EquipmentData.trail_by_id(trail_id)
		var tcol: Color = tr["color"]
		for p in pieces:
			if String(p["kind"]) == "striker" and bool(p["active"]):
				var vel: Vector2 = p.get("vel", Vector2.ZERO)
				if vel.length() > 60.0:
					_trail.append({"pos": p["pos"], "life": 0.45, "max": 0.45, "color": tcol})
					if _trail.size() > 24:
						_trail.remove_at(0)
		for tp in _trail:
			var k := float(tp["life"]) / float(tp["max"])
			draw_circle(tp["pos"], 15.0, Color(tp["color"], 0.45 * k), true, -1.0, true)
	# v10.8 fire trail: a coin-bought striker burns as it slides —
	# flickering orange embers that fade behind it. Independent of
	# the equipped trail above (a premium striker burns even with
	# the "No Trail" trail equipped). Recorded only while moving.
	if striker_has_fire():
		for p in pieces:
			if String(p["kind"]) == "striker" and bool(p["active"]):
				var vel: Vector2 = p.get("vel", Vector2.ZERO)
				if vel.length() > 60.0:
					_fire_trail.append({"pos": p["pos"], "life": 0.4, "max": 0.4})
					if _fire_trail.size() > 28:
						_fire_trail.remove_at(0)
		for fp in _fire_trail:
			var fk := float(fp["life"]) / float(fp["max"])
			# Outer ember (orange, wide) + hot core (yellow, tight):
			# two circles per point read as flame, not a plain trail.
			draw_circle(fp["pos"], 16.0 * fk + 4.0, Color(1.0, 0.45, 0.08, 0.5 * fk), true, -1.0, true)
			draw_circle(fp["pos"], 8.0 * fk + 2.0, Color(1.0, 0.85, 0.25, 0.75 * fk), true, -1.0, true)
	# v10.8 impact flashes: expanding orange ring + white-hot core.
	for fl in _fire_flash:
		var flk := float(fl["life"]) / float(fl["max"])
		var fr := (1.0 - flk) * 46.0 + 10.0
		draw_circle(fl["pos"], fr, Color(1.0, 0.5, 0.1, 0.55 * flk), true, -1.0, true)
		draw_arc(fl["pos"], fr, 0, TAU, 32, Color(1.0, 0.85, 0.3, 0.9 * flk), 4.0, true)
		draw_circle(fl["pos"], fr * 0.45, Color(1.0, 0.95, 0.6, 0.8 * flk), true, -1.0, true)
	# Coins + striker (tutorial step 1 hides the coins — empty board).
	for p in pieces:
		if not p["active"]:
			continue
		if hide_coins and String(p["kind"]) != "striker":
			continue
		_draw_piece(p)
	# Aim guide on top.
	if aim_visible and aim_mode != "off":
		_draw_aim_guide()
	# Puffs.
	for puff in _puffs:
		var k := float(puff["life"]) / float(puff["max"])
		draw_circle(puff["pos"], (1.0 - k) * 26.0 + 6.0, Color(puff["color"], k * 0.7), true, -1.0, true)
		draw_circle(puff["pos"], (1.0 - k) * 14.0 + 3.0, Color(1, 1, 1, k * 0.5), true, -1.0, true)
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
	# art/boards20c) IS the board in play — frame + surface +
	# markings in one image, never the old code-drawn wooden
	# board. Any retired old board id falls back to board01.
	var clean_id := board_id if (board_id.begins_with("board") and board_id.length() == 7) else "board01"
	var btex := load("res://art/boards20c/%s.jpg" % clean_id) as Texture2D
	if btex != null:
		draw_texture_rect(btex, frame_rect, false)
		draw_rect(frame_rect, Color(0.95, 0.78, 0.32), false, 4.0)
		# Glossy pockets exactly on the physics pocket centres, so
		# a pocketed coin visibly falls into the hole it scored in.
		var rim_c2: Color = EquipmentData.pocket_by_id(pocket_id)["rim"]
		for pp2 in CarromPhysics.pocket_centers():
			draw_circle(pp2, CarromPhysics.POCKET_R + 4.0, Color(0, 0, 0, 0.45), true, -1.0, true)
			draw_circle(pp2, CarromPhysics.POCKET_R, Color(0.02, 0.02, 0.02), true, -1.0, true)
			draw_circle(pp2, CarromPhysics.POCKET_R - 6.0, Color(0, 0, 0, 0.65), true, -1.0, true)
			draw_arc(pp2, CarromPhysics.POCKET_R + 2.0, 0, TAU, 28, Color(rim_c2, 0.95), 2.5, true)
			draw_circle(pp2 + Vector2(-6, -7), 3.5, Color(1, 1, 1, 0.9), true, -1.0, true)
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
		return {"base": Color(0.97, 0.97, 0.95)}
	if kind == "black":
		return {"base": Color(0.05, 0.05, 0.06)}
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

func _draw_piece(p: Dictionary) -> void:
	var pos: Vector2 = p["pos"]
	var r: float = p["r"]
	# Soft drop shadow, deeper than before but still soft: a faint wide
	# bloom plus a darker core, both offset down-right. A third, widest
	# faintest layer (skipped on low-end GPUs) softens the edge further.
	if not quality_low:
		draw_circle(pos + Vector2(3, 6), r + 5.0, Color(0, 0, 0, 0.08), true, -1.0, true)
	draw_circle(pos + Vector2(2, 4), r + 2.0, Color(0, 0, 0, 0.16), true, -1.0, true)
	draw_circle(pos + Vector2(2, 3), r, Color(0, 0, 0, 0.42), true, -1.0, true)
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
		var pset: Dictionary = EquipmentData.puck_by_id(puck_id)
		base = pset["white"] if kind == "white" else pset["black"]
	# v9-match: glowing ring around the ACTIVE striker on the
	# shooter's baseline — GOLD on my side, GREEN/TEAL on the
	# opponent's (frame k_1010: green ring on the top baseline).
	# It renders for whichever side's turn it is, never only mine.
	if kind == "striker":
		var glow: Color = striker_glow_color(your_turn)
		var pulse := 0.55 + 0.35 * sin(Time.get_ticks_msec() / 180.0)
		draw_circle(pos, r + 7.0, Color(glow, 0.10 + 0.08 * pulse), true, -1.0, true)
		draw_arc(pos, r + 7.0, 0, TAU, 40, Color(glow, 0.5 + 0.3 * pulse), 3.0, true)
		# Second, wider pulsing ring (skipped on low-end GPUs).
		if not quality_low:
			draw_circle(pos, r + 14.0, Color(glow, 0.05 + 0.04 * pulse), true, -1.0, true)
		# v10.8 fire aura: a coin-bought striker burns. Flickering
		# orange ember glow around the disc — gentle at rest, fierce
		# while sliding (the speed makes the flames lick higher).
		# Two sines at different rates so the flicker never looks
		# like a smooth pulse. Drawn under the art, over the ring.
		if striker_has_fire():
			var spd := 0.0
			for pp in pieces:
				if String(pp["kind"]) == "striker" and bool(pp["active"]):
					spd = (pp.get("vel", Vector2.ZERO) as Vector2).length()
			var moving := clampf(spd / 600.0, 0.0, 1.0)
			var t := Time.get_ticks_msec() / 1000.0
			var flick := 0.6 + 0.25 * sin(t * 11.0) + 0.15 * sin(t * 23.0 + 1.7)
			var aura_a := (0.10 + 0.10 * moving) * flick
			var aura_r := r + 10.0 + 8.0 * moving * flick
			draw_circle(pos, aura_r, Color(1.0, 0.45, 0.08, aura_a), true, -1.0, true)
			draw_arc(pos, aura_r, 0, TAU, 40, Color(1.0, 0.6, 0.15, aura_a * 2.2), 3.0, true)
			if not quality_low:
				draw_circle(pos, aura_r + 9.0, Color(1.0, 0.4, 0.05, aura_a * 0.5), true, -1.0, true)
		# Generated striker art (Flow 3D images, 2026-12-06): the equipped
		# striker's real texture replaces the drawn face + sun emblem, so
		# the striker on the board is exactly the one shown in the shop.
		# Glow rings above stay; gloss/emblem below are the art itself.
		var art := _striker_art_texture()
		if art != null:
			draw_texture_rect(art, Rect2(pos - Vector2(r, r), Vector2(2.0 * r, 2.0 * r)), false)
			return
	# The face: ONE solid circle of the piece's own colour, full radius.
	draw_circle(pos, r, base, true, -1.0, true)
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
		var fin: Dictionary = EquipmentData.puck_by_id(puck_id)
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

func _draw_aim_guide() -> void:
	var from := aim_from
	var dir := aim_dir
	var max_len := 340.0 * ShopData.aim_length_factor(striker_id)
	# Dec 12 (boss): new players get a SHORT dotted line (~5 dots);
	# it grows a little every match, reaching today's full length at
	# 50 matches. Aim-Assist still gives the full long guide.
	if not aim_assist:
		var played := 0
		var sv = get_node_or_null("/root/Save")
		if sv != null:
			played = int(sv.get("matches_played"))
		var growth := clampf(float(played) / 50.0, 0.0, 1.0)
		max_len = lerpf(60.0, max_len, growth)
	if aim_assist:
		max_len = 900.0
	var pred := predict_hit(from, dir, pieces, max_len)
	var hit_pos: Vector2 = pred["hit_pos"]
	var hit_coin = pred["hit_coin"]
	var wall_t: float = pred["wall_t"]
	# Dotted guide line (our look: dots, not dashes). Each dot
	# gets a dark halo + bright core so it reads on pale beech wood
	# AND on dark boards, over a faint dark underlay line.
	_draw_dotted(from, hit_pos, Color(1, 1, 1, 1.0))
	# Bold red-orange arrow with a dark edge right at the striker, so it
	# reads on light wood. Shaft length unchanged (44 px).
	var arrow_start := from + dir * (CarromPhysics.STRIKER_R + 4.0)
	var arrow_end := arrow_start + dir * 90.0
	var arrow_dark := Color(0.25, 0.1, 0.0, 0.85)
	var arrow_col := Color(1.0, 0.42, 0.08)
	draw_line(arrow_start, arrow_end, arrow_dark, 11.0, true)
	draw_line(arrow_end, arrow_end - dir.rotated(0.45) * 20.0, arrow_dark, 11.0, true)
	draw_line(arrow_end, arrow_end - dir.rotated(-0.45) * 20.0, arrow_dark, 11.0, true)
	draw_line(arrow_start, arrow_end, arrow_col, 7.0, true)
	draw_line(arrow_end, arrow_end - dir.rotated(0.45) * 20.0, arrow_col, 7.0, true)
	draw_line(arrow_end, arrow_end - dir.rotated(-0.45) * 20.0, arrow_col, 7.0, true)
	# Large faint translucent circle around the striker area.
	draw_circle(from, 64.0, Color(1, 1, 1, 0.07), true, -1.0, true)
	draw_arc(from, 64.0, 0, TAU, 48, Color(1, 1, 1, 0.28), 2.5, true)
	# Aim-assist: one cushion bounce.
	if aim_assist and hit_coin == null and wall_t >= 0.0 and wall_t < max_len:
		var n := _wall_normal(hit_pos)
		var bounce_dir := dir - 2.0 * dir.dot(n) * n
		var bounce_end := hit_pos + bounce_dir * 260.0
		_draw_dashed(hit_pos, bounce_end, Color(1, 0.9, 0.4, 0.7), 4.0)
	# Hit prediction — v10.8 premium trajectory: the struck coin's
	# outgoing path and the striker's deflection show ONLY for the
	# expensive strikers (Golden Striker and above) or while Aim-Assist
	# is active (a bought consumable). A free/basic striker shows just
	# the dotted line + arrow, so the big-money strikers are visibly
	# special — that is the point of buying them (boss, 2026-12-08).
	# Premium trajectory is longer and brighter, and the coin's path
	# bends off the cushion once (the reference guide rebounds, G19).
	if hit_coin != null and (striker_has_trajectory() or aim_assist):
		var coin_pos: Vector2 = hit_coin["pos"]
		var coin_dir: Vector2 = pred["coin_dir"]
		var contact := hit_pos + coin_dir * CarromPhysics.STRIKER_R
		# Premium / assist length (300): the block only runs for a
		# premium striker or an active Aim-Assist, so this is the
		# long trajectory in both cases.
		var defl_len := 300.0
		_draw_dashed(contact, contact + coin_dir * defl_len, Color(1.0, 0.85, 0.3, 0.95), 4.5)
		draw_arc(coin_pos, CarromPhysics.COIN_R + 4.0, 0, TAU, 24, Color(1.0, 0.85, 0.3, 0.95), 3.5, true)
		# Premium rebound: the coin's path off the cushion, one bounce.
		if striker_has_trajectory():
			var cwall := _ray_wall(contact, coin_dir)
			if cwall >= 0.0 and cwall < defl_len:
				var c_hit := contact + coin_dir * cwall
				var cn := _wall_normal(c_hit)
				var c_bounce := coin_dir - 2.0 * coin_dir.dot(cn) * cn
				_draw_dashed(c_hit, c_hit + c_bounce * 180.0, Color(1.0, 0.85, 0.3, 0.7), 4.0)
		var sdir: Vector2 = pred["striker_dir"]
		if sdir.length() > 0.05:
			var tlen := 200.0
			_draw_dashed(hit_pos, hit_pos + sdir.normalized() * tlen, Color(1, 1, 1, 0.8), 4.0)
	# Power hint: striker ring fills with power. Dark underlay arc
	# first so the coloured ring reads on pale wood.
	var power_col := Color(0.3, 0.9, 0.4).lerp(Color(0.95, 0.2, 0.15), aim_power)
	draw_arc(from, CarromPhysics.STRIKER_R + 8.0, 0, TAU, 32, Color(0, 0, 0, 0.35), 8.0, true)
	draw_arc(from, CarromPhysics.STRIKER_R + 8.0, -PI / 2.0, -PI / 2.0 + TAU * aim_power, 32, power_col, 6.0, true)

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
