extends Control

## v10 launch: the animated intro — the FIRST thing a player sees.
## A short video-style clip, 2–3 seconds ONLY (DURATION_S = 2.5):
## our crown + BMS CARROM + BMS buddhika scale in with a gold shine
## sweep and sparkles, on the deep-red gradient. Built in-engine
## (code-animated, no video file). Skippable on tap — any tap ends
## it at once — and it always ends itself at DURATION_S, so launch
## can never stall on it. Main shows it before the loading screen;
## the loading screen then runs, then the entry screen when a fresh
## install needs one. No class_name on purpose (loaded via preload):
## a new global class would need a godot --import refresh + the
## clobbered-file restore dance, and this screen needs none of it.
##
## Deterministic animation: _apply_time(t) sets EVERYTHING from the
## clock, so tests and screenshot mode can freeze any frame with
## snap_to(t) and `frozen = true`.

signal finished

const DURATION_S := 2.5 # the whole clip: 2–3 s, never longer
const SHINE_START_S := 0.7 # the gold sweep starts once the logo lands
const SHINE_LEN_S := 1.3 # ...and crosses the screen in 1.3 s

var _elapsed := 0.0
var _finished := false
var frozen := false # screenshot mode: hold the frozen frame, never advance
var _logo_box: VBoxContainer
var _shine: ColorRect
var _sparkles: IntroSparkles
var _skip_hint: Label

## Code-drawn crown (own drawing, same gold + red-jewel family as
## the loading logo — a stylised echo, not a copy of any artwork).
class CrownIcon:
	extends Control
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(240, 150)
	func _draw() -> void:
		var gold := Color(0.91, 0.78, 0.40)
		var gold_dark := Color(0.62, 0.45, 0.10)
		var jewel := Color(0.85, 0.10, 0.15)
		var w := 240.0
		var pts := PackedVector2Array([
			Vector2(20, 140), Vector2(20, 95), Vector2(58, 28),
			Vector2(96, 92), Vector2(120, 12), Vector2(144, 92),
			Vector2(182, 28), Vector2(220, 95), Vector2(220, 140)])
		draw_colored_polygon(pts, gold)
		draw_polyline(pts, gold_dark, 3.0, true)
		draw_rect(Rect2(20, 118, 200, 24), gold_dark)
		draw_rect(Rect2(20, 118, 200, 18), gold)
		for jx in [58.0, 120.0, 182.0]:
			draw_circle(Vector2(jx, 62), 9.0, jewel)
			draw_arc(Vector2(jx, 62), 9.0, 0, TAU, 16, gold_dark, 2.0, true)
		for jx in [44.0, 90.0, 150.0, 196.0]:
			draw_circle(Vector2(jx, 127), 5.0, jewel)

## Gold sparkles: a few drawn glints that fade in and out around the
## logo while the clip plays. `time` is set by _apply_time; _draw
## places each glint from a fixed seed so frames are deterministic.
class IntroSparkles:
	extends Control
	var time := 0.0
	var _seeds: Array = []
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_seeds = [
			[0.16, 0.30, 0.0], [0.84, 0.28, 0.6], [0.10, 0.55, 1.1],
			[0.90, 0.58, 1.7], [0.24, 0.72, 2.2], [0.76, 0.74, 2.8],
			[0.50, 0.16, 3.3], [0.50, 0.86, 3.9]]
	func _draw() -> void:
		var vp := size
		if vp.x <= 0.0:
			vp = Vector2(720, 1280)
		for s in _seeds:
			var phase := fmod(time * 1.6 + float(s[2]), TAU)
			var a := 0.55 + 0.45 * sin(phase)
			if a <= 0.05:
				continue
			var p := Vector2(float(s[0]) * vp.x, float(s[1]) * vp.y)
			var r := 4.0 + 3.0 * sin(phase * 0.5)
			draw_circle(p, r, Color(1.0, 0.85, 0.40, a * 0.9))
			draw_line(p + Vector2(-r * 2.2, 0), p + Vector2(r * 2.2, 0),
				Color(1.0, 0.9, 0.55, a * 0.6), 1.5, true)
			draw_line(p + Vector2(0, -r * 2.2), p + Vector2(0, r * 2.2),
				Color(1.0, 0.9, 0.55, a * 0.6), 1.5, true)

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP # taps land here -> skip
	UiKit.full_rect(self)
	# Deep-red gradient background (UiKit's own menu colours).
	var grad := Gradient.new()
	grad.set_color(0, UiKit.DEEP_RED_TOP)
	grad.set_color(1, UiKit.DEEP_RED_BOTTOM)
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.width = 720
	gt.height = 1280
	gt.fill_from = Vector2(0.5, 0.0)
	gt.fill_to = Vector2(0.5, 1.0)
	var bg := TextureRect.new()
	bg.texture = gt
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiKit.full_rect(bg)
	add_child(bg)
	# Logo group, centred: crown + BMS CARROM + BMS buddhika.
	# v101: a full-rect CenterContainer holds the VBox, so the
	# block's centre IS the viewport centre on every screen. The
	# old fixed 560x460 box (offsets -280..280 / -230..230) held
	# the block ~60 px HIGH: a VBox top-aligns its children, and
	# the content (~341 px) is much shorter than the 460 px box,
	# so the slack pooled at the bottom of the box and the visible
	# block floated above the middle — worst on tall phones, where
	# the empty space below is biggest. No fixed offsets any more:
	# the container sizes the box to its content and centres it.
	var centre := CenterContainer.new()
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiKit.full_rect(centre)
	add_child(centre)
	_logo_box = VBoxContainer.new()
	_logo_box.add_theme_constant_override("separation", 6)
	_logo_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	centre.add_child(_logo_box)
	var crown := CrownIcon.new()
	crown.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_logo_box.add_child(crown)
	var title := UiKit.gold_title("BMS CARROM", 64)
	title.name = "IntroTitle"
	_logo_box.add_child(title)
	var brand := UiKit.muted_label("BMS buddhika", 30)
	brand.name = "IntroBrand"
	brand.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	brand.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	_logo_box.add_child(brand)
	var tag := UiKit.muted_label("PLAY & ENJOY", 20)
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_logo_box.add_child(tag)
	# Gold shine sweep: a translucent diagonal band that crosses the
	# screen once, left to right, while the logo is up. v101: tall
	# enough (2000) to cover taller-than-16:9 phones, and its end
	# point follows the real viewport width.
	_shine = ColorRect.new()
	_shine.color = Color(1.0, 0.88, 0.45, 0.22)
	_shine.size = Vector2(84, 2000)
	_shine.position = Vector2(-260, -180)
	_shine.rotation = 0.35
	_shine.pivot_offset = Vector2(42, 1000)
	_shine.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shine.modulate.a = 0.0
	add_child(_shine)
	# Sparkles over the logo.
	_sparkles = IntroSparkles.new()
	UiKit.full_rect(_sparkles)
	add_child(_sparkles)
	# Tap-to-skip hint, bottom centre.
	_skip_hint = UiKit.muted_label("TAP TO SKIP", 16)
	_skip_hint.name = "SkipHint"
	_skip_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_skip_hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_skip_hint.offset_left = -360
	_skip_hint.offset_right = 360
	_skip_hint.offset_top = -72
	_skip_hint.offset_bottom = -40
	_skip_hint.modulate.a = 0.0
	add_child(_skip_hint)
	_apply_time(0.0)

func _ready() -> void:
	_sparkles.size = get_viewport_rect().size

## Ease-out-back: scale overshoots slightly, then settles at 1.
static func _ease_out_back(x: float) -> float:
	var c1 := 1.70158
	var c3 := c1 + 1.0
	return 1.0 + c3 * pow(x - 1.0, 3.0) + c1 * pow(x - 1.0, 2.0)

## Set every animated element from clock time `t` (seconds into
## the 2.5 s clip). Deterministic: same t, same frame.
func _apply_time(t: float) -> void:
	var p := clampf(t / DURATION_S, 0.0, 1.0)
	# v101: pivot on the content's own centre, so the scale-in
	# grows around the viewport centre (the CenterContainer sizes
	# the box to its content; the pivot follows that live size).
	if _logo_box.size.x > 0.0 and _logo_box.size.y > 0.0:
		_logo_box.pivot_offset = _logo_box.size * 0.5
	# Logo scales in over the first 0.7 s (0.6 -> 1.0, slight
	# overshoot), fading in over the first 0.4 s.
	var grow := clampf(t / 0.7, 0.0, 1.0)
	var s := 0.6 + 0.4 * _ease_out_back(grow)
	_logo_box.scale = Vector2(s, s)
	_logo_box.modulate.a = clampf(t / 0.4, 0.0, 1.0)
	# Shine: crosses left -> right between SHINE_START_S and
	# SHINE_START_S + SHINE_LEN_S, fading in and out at the ends.
	# The far end follows the real viewport width, so the sweep
	# crosses the whole screen on wider displays too.
	var vw := get_viewport_rect().size.x
	if vw <= 0.0:
		vw = 720.0
	var sp := clampf((t - SHINE_START_S) / SHINE_LEN_S, 0.0, 1.0)
	_shine.position.x = lerpf(-260.0, vw + 20.0, sp)
	_shine.modulate.a = sin(sp * PI) if sp > 0.0 and sp < 1.0 else 0.0
	# Sparkles + skip hint follow the clock.
	_sparkles.time = t
	_sparkles.queue_redraw()
	if t < 0.5:
		_skip_hint.modulate.a = 0.0
	else:
		_skip_hint.modulate.a = 0.55 + 0.25 * sin(t * 3.0)

func _process(delta: float) -> void:
	if _finished or frozen:
		return
	_elapsed += delta
	_apply_time(_elapsed)
	if _elapsed >= DURATION_S:
		finish()

func _gui_input(event: InputEvent) -> void:
	if _finished:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			finish()
	elif event is InputEventScreenTouch:
		if (event as InputEventScreenTouch).pressed:
			finish()

## Freeze the clip at `t` seconds in (screenshot mode / tests).
## When not frozen, reaching the end finishes the intro.
func snap_to(t: float) -> void:
	_elapsed = clampf(t, 0.0, DURATION_S)
	_apply_time(_elapsed)
	if _elapsed >= DURATION_S and not frozen:
		finish()

## End the intro now (tap, or the clip's own end). Emits once.
func finish() -> void:
	if _finished:
		return
	_finished = true
	finished.emit()

## Test seam: skip == finish, by any name.
func skip() -> void:
	finish()

func is_finished() -> bool:
	return _finished

func elapsed() -> float:
	return _elapsed
