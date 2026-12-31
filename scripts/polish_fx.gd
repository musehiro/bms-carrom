class_name PolishFx
extends RefCounted

## Dec 16 graphics/animation polish (user: best graphics, glow,
## sparkle, smooth tweens, shadows, ALL pages) — freeze-safe.
##
## FREEZE GUARD (his repeated phone fault): best-looking must not
## mean heaviest. Everything here is bounded:
##   - NO new textures/art: sparkles/glow are code-drawn, bursts
##     reuse the same texture-less CPUParticles2D the game already
##     uses (RoyalUi.sparkle / win confetti).
##   - Hard particle caps in code: burst <= MAX_BURST one-shot,
##     ambient sparkle layer <= MAX_AMBIENT stars, redraw throttled
##     to ~30 fps, and _process stops entirely while hidden.
##   - No per-frame allocations: star points / glow styleboxes are
##     built once and reused; only transforms/alphas change.
##   - Tweens are killed before a new one starts and on tree exit,
##     so rapid enter/back tapping can never stack live tweens.
##   - Nothing here decodes textures or touches navigation; the
##     nav-lock / ETC2 / size-cap fixes are untouched.
## His supplied pages are NOT restyled: this only adds motion and
## light on top of animated/moving things.

## One-shot celebration burst cap (coin rewards, chest open).
const MAX_BURST := 28
## Ambient twinkling stars per layer cap.
const MAX_AMBIENT := 14
## Press squash for plain buttons (ThreeDButton sinks already, so
## it gets the gentler depth).
const PRESS_SCALE := 0.94
const PRESS_SCALE_3D := 0.965
const GOLD := Color(1.0, 0.85, 0.30)

# ------------------------------------------------- soft particles
## Dec 18 graphics quality: every CPUParticles2D in the game was
## texture-less — hard square points that pop in/out at lifetime
## ends. ONE shared code-generated 64x64 radial-gradient texture
## (white core fading to transparent edge, tinted per system by
## p.color) + a white alpha envelope ramp (0 -> 1 -> 0) + a
## grow-then-shrink scale curve turn the same capped counts into
## soft glowing gold dust. Built once, shared by burst / RoyalUi
## sparkle / win sparkles; no new art file, no count increase.
static var _soft_tex: ImageTexture = null
static var _soft_ramp: Gradient = null
static var _soft_curve: Curve = null

static func soft_texture() -> ImageTexture:
	if _soft_tex == null:
		# NOTE: GradientTexture2D FILL_RADIAL wraps the gradient
		# past fill_to (eye-verified Dec 18: opaque square border,
		# hollow centre — the exact defect this fixes). A tiny
		# code-generated Image with a true radial falloff cannot
		# wrap: alpha 1 at centre -> 0 at the rim, corners clear.
		var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
		for y in range(64):
			for x in range(64):
				var d := Vector2(x - 31.5, y - 31.5).length() / 31.5
				var a := clampf(1.0 - d, 0.0, 1.0)
				a = a * a * (3.0 - 2.0 * a) # smoothstep falloff
				img.set_pixel(x, y, Color(1, 1, 1, a))
		_soft_tex = ImageTexture.create_from_image(img)
	return _soft_tex

static func soft_ramp() -> Gradient:
	if _soft_ramp == null:
		_soft_ramp = Gradient.new()
		_soft_ramp.set_color(0, Color(1, 1, 1, 0))
		_soft_ramp.add_point(0.25, Color(1, 1, 1, 1))
		_soft_ramp.add_point(0.65, Color(1, 1, 1, 1))
		_soft_ramp.set_color(1, Color(1, 1, 1, 0))
	return _soft_ramp

static func soft_curve() -> Curve:
	if _soft_curve == null:
		_soft_curve = Curve.new()
		_soft_curve.add_point(Vector2(0.0, 0.35))
		_soft_curve.add_point(Vector2(0.35, 1.0))
		_soft_curve.add_point(Vector2(1.0, 0.25))
	return _soft_curve

## Dress a CPUParticles2D with the soft texture/ramp/curve.
## `px_min`/`px_max` are the desired on-screen mote diameters in
## px (the 64 px texture is scaled to match), replacing the old
## texture-less scale_amount values. Count/lifetime untouched.
static func apply_soft(p: CPUParticles2D, px_min: float,
		px_max: float) -> void:
	p.texture = soft_texture()
	p.color_ramp = soft_ramp()
	p.scale_amount_curve = soft_curve()
	p.scale_amount_min = px_min / 64.0
	p.scale_amount_max = px_max / 64.0

# ------------------------------------------------------------- install
## Wire the global press pop: every BaseButton that enters the
## tree WITHOUT its own button_down handler gets a smooth squash/
## overshoot tween. Buttons that already pop (RoyalUi.button, back
## button, play menu, win buttons, home overlay squash, stage
## cards) are detected by their existing button_down connection
## and left exactly as they are. ThreeDButton is the one exception:
## its own handler only sinks the face in _draw, so a gentle scale
## pop rides on top of the sink. Call once from Main._ready.
static func install(root: Node) -> void:
	if root.has_meta("polish_installed"):
		return
	root.set_meta("polish_installed", true)
	root.get_tree().node_added.connect(_on_node_added)

static func _on_node_added(node: Node) -> void:
	if node is BaseButton:
		# Deferred: builders often connect button_down AFTER
		# add_child; by end of frame the real wiring is visible.
		_maybe_press.call_deferred(node)

static func _maybe_press(btn: BaseButton) -> void:
	if not is_instance_valid(btn) or not btn.is_inside_tree():
		return
	if btn.has_meta("polish_press") or btn.has_meta("no_polish_press"):
		return
	if btn.button_down.get_connections().size() > 0 \
			and not (btn is ThreeDButton):
		return # already has its own press motion — never double it
	press_feedback(btn, PRESS_SCALE_3D if btn is ThreeDButton else PRESS_SCALE)

## Smooth press squash + overshoot release on `btn` (scaling
## `target`, default the button itself — overlay buttons can pass
## the art holder). Idempotent per button.
static func press_feedback(btn: BaseButton, depth: float = PRESS_SCALE,
		target: Control = null) -> void:
	if btn.has_meta("polish_press"):
		return
	btn.set_meta("polish_press", true)
	var tgt: Control = target if target != null else btn
	btn.button_down.connect(func() -> void:
		if btn.disabled or not is_instance_valid(tgt):
			return
		_kill_tween(btn)
		tgt.pivot_offset = tgt.size * 0.5
		var tw := tgt.create_tween()
		btn.set_meta("polish_tween", tw)
		tw.tween_property(tgt, "scale", Vector2(depth, depth), 0.07) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT))
	btn.button_up.connect(func() -> void:
		if not is_instance_valid(tgt):
			return
		_kill_tween(btn)
		tgt.pivot_offset = tgt.size * 0.5
		var tw := tgt.create_tween()
		btn.set_meta("polish_tween", tw)
		tw.tween_property(tgt, "scale", Vector2(1.03, 1.03), 0.08) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(tgt, "scale", Vector2.ONE, 0.14) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT))
	btn.tree_exiting.connect(func() -> void:
		_kill_tween(btn)
		if is_instance_valid(tgt):
			tgt.scale = Vector2.ONE)

static func _kill_tween(owner: Node) -> void:
	if owner.has_meta("polish_tween"):
		var old = owner.get_meta("polish_tween")
		if old is Tween and (old as Tween).is_valid():
			(old as Tween).kill()
		owner.remove_meta("polish_tween")

# ------------------------------------------------------------- fade
## Gentle modal/page fade-in (modulate only — no geometry change,
## input never blocked). Safe before the node enters the tree.
## Skips nodes already mid-animation (alpha < 0.99).
static func fade_in(c: Control, dur: float = 0.18) -> void:
	if QualityManager.tier == "minimal":
		return # Dec31: no full-screen modulate fade on 1 GB
	if c.modulate.a < 0.99 or c.has_meta("polish_fade"):
		return
	c.set_meta("polish_fade", true)
	if not c.is_inside_tree():
		c.tree_entered.connect(func() -> void: _fade_now(c, dur),
			CONNECT_ONE_SHOT)
	else:
		_fade_now(c, dur)

static func _fade_now(c: Control, dur: float) -> void:
	if not is_instance_valid(c):
		return
	c.modulate.a = 0.0
	var tw := c.create_tween().bind_node(c)
	tw.tween_property(c, "modulate:a", 1.0, dur) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

# ------------------------------------------------------------- shimmer
## Dec 17 UI manager: gold shimmer sweep over a host (modal ribbon
## title, hero gold element). One clipped gradient band tweening
## position + modulate ONLY (never size), a long rest between
## sweeps, no _process, killed with the host. Freeze-safe: one
## tween + one small gradient texture per host, idempotent.
static func gold_shimmer(host: Control, interval: float = 2.8) -> void:
	if QualityManager.tier == "minimal":
		return # Dec31: clip_contents sweep off on 1 GB
	if host.has_meta("gold_shimmer"):
		return
	host.set_meta("gold_shimmer", true)
	host.clip_contents = true
	var band := TextureRect.new()
	band.name = "GoldShimmer"
	var grad := Gradient.new()
	grad.set_color(0, Color(1.0, 0.85, 0.30, 0.0))
	grad.set_color(1, Color(1.0, 0.85, 0.30, 0.0))
	grad.add_point(0.5, Color(1.0, 0.90, 0.45, 0.30))
	var tex := GradientTexture2D.new()
	tex.width = 128
	tex.height = 2
	tex.fill_from = Vector2(0, 0)
	tex.fill_to = Vector2(1, 0)
	tex.gradient = grad
	band.texture = tex
	band.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	band.stretch_mode = TextureRect.STRETCH_SCALE
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	band.rotation = -0.30
	# Internal child: a container host (ribbon PanelContainer)
	# must not lay the band out to its full rect.
	host.add_child(band, false, Node.INTERNAL_MODE_BACK)
	var place := func() -> void:
		var w := maxf(host.size.x, 1.0)
		var h := maxf(host.size.y, 1.0)
		band.size = Vector2(w * 0.45, h * 2.2)
		band.pivot_offset = band.size * 0.5
		band.position = Vector2(-w * 0.65, -h * 0.6)
	place.call()
	host.resized.connect(place)
	var start := func() -> void:
		if not is_instance_valid(host) or not host.is_inside_tree():
			return
		var w := maxf(host.size.x, 1.0)
		var tw := band.create_tween().bind_node(band).set_loops()
		tw.tween_interval(interval)
		tw.tween_callback(func() -> void:
			band.modulate.a = 1.0
			band.position.x = -w * 0.65)
		tw.tween_property(band, "position:x", w * 1.05, 0.9) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tw.tween_callback(func() -> void: band.modulate.a = 0.0)
	if host.is_inside_tree():
		start.call()
	else:
		host.tree_entered.connect(start, CONNECT_ONE_SHOT)

# ------------------------------------------------------------- burst
## One-shot sparkle burst at `centre` (parent-local coords), hard
## capped at MAX_BURST particles, frees itself when done. Same
## texture-less CPUParticles2D as the existing sparkles/confetti.
static func burst(parent: Node, centre: Vector2, col: Color = GOLD,
		count: int = 20) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.name = "PolishBurst"
	p.position = centre
	p.amount = clampi(QualityManager.particle_amount(count), 1, MAX_BURST) # v14.24 tier scale
	p.lifetime = 0.9
	p.one_shot = true
	p.explosiveness = 0.85
	p.direction = Vector2(0, -1)
	p.spread = 180.0
	p.initial_velocity_min = 60.0
	p.initial_velocity_max = 190.0
	p.gravity = Vector2(0, 150)
	p.damping_min = 60.0
	p.damping_max = 120.0
	p.color = col
	apply_soft(p, 14.0, 26.0) # soft round motes, not square points
	parent.add_child(p)
	p.emitting = true
	p.finished.connect(p.queue_free)
	return p

# ------------------------------------------------------------- layers
## Ambient twinkling stars over `rect` (parent-local), capped at
## MAX_AMBIENT, code-drawn 4-point sparkles, ~30 fps redraw,
## stops processing while hidden. Returns the layer so callers
## can move it (stage carousel) via set_rect().
static func sparkles(parent: Node, rect: Rect2, col: Color = GOLD,
		count: int = 12, seed_value: int = 7) -> SparkleLayer:
	var layer := SparkleLayer.new()
	var cap := MAX_AMBIENT
	if QualityManager.tier == "minimal":
		cap = 4
	elif QualityManager.tier == "low":
		cap = 7
	layer.setup(rect, col, clampi(count, 1, cap), seed_value)
	parent.add_child(layer)
	return layer

## Soft breathing glow behind `rect` (parent-local). Add it before
## the element it lights (or set z_index below it). Code-drawn
## stacked rounded rects, no texture, ~30 fps, hidden = idle.
static func glow(parent: Node, rect: Rect2, col: Color = GOLD) -> GlowLayer:
	var layer := GlowLayer.new()
	layer.setup(rect, col)
	if QualityManager.tier == "minimal":
		layer.frozen = true # Dec31: static halo, no blurred redraw loop on 1 GB
	parent.add_child(layer)
	return layer


class SparkleLayer:
	extends Control
	var _col := Color(1, 0.85, 0.3)
	var _stars: Array = [] # [pos01, phase, speed, size] built once
	var _t := 0.0
	var _accum := 0.0
	# Unit 4-point star, built once; drawn via transform only.
	var _pts := PackedVector2Array([
		Vector2(0, -1), Vector2(0.22, -0.22), Vector2(1, 0),
		Vector2(0.22, 0.22), Vector2(0, 1), Vector2(-0.22, 0.22),
		Vector2(-1, 0), Vector2(-0.22, -0.22)])

	func setup(rect: Rect2, col: Color, count: int, seed_value: int) -> void:
		_col = col
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value
		_stars.clear()
		for i in range(count):
			_stars.append([
				Vector2(rng.randf_range(0.04, 0.96),
					rng.randf_range(0.04, 0.96)),
				rng.randf() * TAU,
				rng.randf_range(1.6, 3.2),
				rng.randf_range(6.0, 14.0)])
		set_rect(rect)

	func set_rect(rect: Rect2) -> void:
		position = rect.position
		size = rect.size

	func star_count() -> int:
		return _stars.size()

	func _ready() -> void:
		visibility_changed.connect(_sync_process)
		_sync_process()

	func _sync_process() -> void:
		set_process(is_visible_in_tree())

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			set_process(false)
			return
		_t += delta
		_accum += delta
		if _accum < QualityManager.anim_step(): # tier step (Dec31)
			return
		_accum = 0.0
		queue_redraw()

	func _draw() -> void:
		for s in _stars:
			var k := maxf(0.0, sin(_t * float(s[2]) + float(s[1])))
			k *= k
			if k < 0.02:
				continue
			var pos := (s[0] as Vector2) * size
			var r := float(s[3]) * (0.5 + 0.5 * k)
			var col := Color(_col, 0.85 * k)
			draw_set_transform(pos, 0.0, Vector2(r, r))
			draw_colored_polygon(_pts, col)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			draw_circle(pos, r * 0.22, Color(1, 1, 1, 0.9 * k))


class GlowLayer:
	extends Control
	var frozen := false
	var _col := Color(1, 0.85, 0.3)
	var _t := 0.0
	var _accum := 0.0
	var _boxes: Array = [] # StyleBoxFlat x4, built once

	func setup(rect: Rect2, col: Color) -> void:
		_col = col
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		for i in range(4):
			var sb := StyleBoxFlat.new()
			sb.set_corner_radius_all(40)
			_boxes.append(sb)
		set_rect(rect)

	func set_rect(rect: Rect2) -> void:
		position = rect.position
		size = rect.size

	func _ready() -> void:
		visibility_changed.connect(_sync_process)
		_sync_process()

	func _sync_process() -> void:
		set_process(is_visible_in_tree() and not frozen)

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			set_process(false)
			return
		_t += delta
		_accum += delta
		if _accum < QualityManager.anim_step():
			return
		_accum = 0.0
		queue_redraw()

	func _draw() -> void:
		# Breathing halo: ONE rounded rect whose blurred stylebox
		# shadow (offset 0) is the glow — eye-checked Dec 16:
		# stacked alpha rects banded into a hard yellow box over
		# the palace bg; the blurred shadow does not. Dec 17
		# (user screenshot 6431): shadow 44-58 at alpha .30-.44
		# bled a big yellow rectangle far past the stage card
		# and over the name popup — now a soft rim that hugs
		# the rect (callers inset the rect inside the card).
		var breathe := 0.5 + 0.5 * sin(_t * 2.2)
		var sb: StyleBoxFlat = _boxes[0]
		sb.bg_color = Color(_col, 0.03 + 0.015 * breathe)
		sb.shadow_color = Color(_col, 0.16 + 0.06 * breathe)
		sb.shadow_size = int(20.0 + 6.0 * breathe)
		sb.shadow_offset = Vector2.ZERO
		draw_style_box(sb, Rect2(Vector2.ZERO, size))
