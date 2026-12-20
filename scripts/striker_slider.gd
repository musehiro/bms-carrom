class_name StrikerSlider
extends Control

## Striker-position slider (user 2026-11-30): a long horizontal wooden
## track directly under the board with a circular handle on it — the
## look of a 4-player screen, recreated with our own art (never
## their assets). Dec 18 (user screenshot 6475): this slider is the
## ONLY side-to-side positioning control — the disc sits on the
## board and must not be dragged on the board itself. The drag is
## RELATIVE and exact: pressing anywhere on the strip never jumps
## the disc to the finger; from the press point the handle (and the
## disc, through value_changed) follows the finger's movement 1:1,
## smooth, no jumps or jitter. The match screen syncs the handle
## back whenever the striker moves another way (turn placement).
##
## Geometry (720x1280 design size, board coords == screen coords):
## the track spans x 130..590, centred on the board (360), at y 1043
## — in the free band between the board frame bottom (~930, shadow
## to ~967) and the power bar top (1126), so it never overlaps the
## board, the power bar, the control row, or the ad bar at the
## bottom. Handle is 60 px across, the same presence as the pause
## and AIM buttons. The control itself is a full-width strip
## (0, 968)-(720, 1118) — 150 px tall, more than three times the
## visible track, so the touch target is forgiving: a finger that
## lands anywhere near the track grabs it. And once a drag starts,
## _input keeps it captured even if the finger drifts off the strip
## vertically (v8.5 — _gui_input alone stops delivering once the
## pointer leaves the control rect, which is what made the drag
## STICK). Local x == screen x (the strip is full-width at x 0).

signal value_changed(v: float)

const TRACK_LEFT := 130.0
const TRACK_RIGHT := 590.0
const TRACK_Y := 1067.0 # Dec 14: slider much lower at the bottom
const TRACK_HALF_H := 22.0
const HANDLE_R := 30.0
## v10.1 (user 2026-12-03: the strip is too thin): the track is
## 44 px tall (was 26) with a 60 px handle (was 44), and the strip
## is the whole free band between the board shadow (~967) and the
## power bar top (1126) — 150 px tall (was 110), so a finger
## anywhere near the line grabs it, and _input (below) keeps a
## started drag alive off the strip.
const STRIP_TOP := TRACK_Y - 75.0
const STRIP_BOTTOM := TRACK_Y + 75.0
## Local y of the track centre inside the strip: the strip is
## STRIP_TOP..STRIP_BOTTOM, so its middle is 75 px from its top.
## Drawing uses this, never position — the strip is full-width at
## x 0, so local x == screen x.
const TRACK_Y_LOCAL := 75.0
## v10.4 (user 2026-12-07: the slider sits too close to the board
## on his tall phone — move it much further down): the strip no
## longer sits at a fixed design Y. match.gd places it from this
## helper: on a 1280 screen it stays EXACTLY at the design Y
## (968 — the L5 layout test pins it), and on a taller phone the
## extra height is pushed mostly below the strip, so on a 1640
## phone it drops 270 px (top 1238, track 1313) into the empty
## wood — 2026-12-07 the boss asked a second time, it was still
## too close to the board, so the share rose from 0.5 to 0.75.
## The constants above are the DESIGN strip — the tests pin them —
## and the runtime strip is the same 150 px tall, just lower on
## tall screens, never overlapping the board, the power bar, the
## control row, or the ad bar.
static func strip_top_for_viewport(viewport_h: float) -> float:
	return STRIP_TOP + maxf(0.0, (viewport_h - 1280.0) * 0.92) # Dec 14: hug the bottom on tall phones

## Dec 17 fix 4: the strip must clear the REAL board bottom and the
## power bar, not the old design board. The Dec 16 edge-to-edge
## board (scaled, dropped 64) ends at y 1010 on a 720-wide phone,
## so the old 150 px strip (992..1142 at 1280 tall) overlapped the
## board frame by 18 px and the power bar (1126) by 16 px — taps
## on the board's bottom frame slid the striker instead. The track
## itself never moved: this layout keeps the track centre exactly
## where strip_top_for_viewport puts it and shrinks the invisible
## touch strip to the free band between board bottom + 6 and the
## power bar top - 6. On tall phones the band is roomy and the
## strip stays the full 150 px. Pure — pinned in test_runner.
static func strip_layout(viewport: Vector2, board_bottom: float) -> Dictionary:
	var desired_top := strip_top_for_viewport(viewport.y)
	var track_y := desired_top + TRACK_Y_LOCAL
	var top := maxf(desired_top, board_bottom + 6.0)
	var bottom_limit := viewport.y - 160.0 # power bar top is h-154
	var height := clampf(bottom_limit - top, 72.0, STRIP_BOTTOM - STRIP_TOP)
	var local := clampf(track_y - top, HANDLE_R + 4.0, height - HANDLE_R - 4.0)
	return {"top": top, "height": height, "track_y_local": local}

## Slider fraction 0..1: 0 = one end of the baseline, 1 = the other.
var value := 0.5
## Track centre inside the strip. 75 in the full-height strip;
## match.gd squeezes it (strip_layout) when the free band between
## the board and the power bar is shorter than 150 px, so drawing,
## the handle and the tutorial finger all read this, never the
## design constant.
var track_y_local := TRACK_Y_LOCAL
## When true the slider ignores input and draws dimmed (not your turn).
var slider_disabled := false:
	set(v):
		slider_disabled = v
		modulate = Color(1, 1, 1, 0.45) if v else Color(1, 1, 1, 1)
		queue_redraw()

var _dragging := false
var _drag_start_x := 0.0 # press x: the relative drag measures from here
var _drag_start_value := 0.5 # value at press: no jump on touch-down
var _track_style: StyleBoxFlat
var _disc_cache := {}

## Selected striker texture, cached; same id->path rule as
## BoardView._striker_art_texture so the two never disagree.
func _selected_striker_texture() -> Texture2D:
	var sv = get_node_or_null("/root/Save")
	var sid := String(sv.equipped_striker) if sv != null else "striker01"
	if _disc_cache.has(sid):
		return _disc_cache[sid]
	var spath := "res://art/strikers20c/%s.png" % sid if sid.begins_with("striker") and sid.length() == 9 else "res://art/striker_%s.png" % sid
	var tex: Texture2D = load(spath) as Texture2D if ResourceLoader.exists(spath) else load("res://art/strikers20c/striker01.png") as Texture2D
	_disc_cache[sid] = tex
	return tex

## Baseline coordinate (px from the board centre, along the seat's
## slide axis) for a slider fraction. Pure — the match screen's one
## positioning path reads it, and the logic runner pins it.
static func fraction_to_coord(t: float) -> float:
	return -CarromPhysics.BASELINE_HALF_LEN + clampf(t, 0.0, 1.0) * 2.0 * CarromPhysics.BASELINE_HALF_LEN

## Inverse of fraction_to_coord: slider fraction for a baseline coord.
static func coord_to_fraction(coord: float) -> float:
	return clampf((coord + CarromPhysics.BASELINE_HALF_LEN) / (2.0 * CarromPhysics.BASELINE_HALF_LEN), 0.0, 1.0)

func _ready() -> void:
	_track_style = StyleBoxFlat.new()
	_track_style.bg_color = Color(0.35, 0.05, 0.08) # deep royal red track, gold border
	_track_style.border_color = UiKit.GOLD
	_track_style.set_border_width_all(3)
	_track_style.set_corner_radius_all(int(TRACK_HALF_H))
	_track_style.anti_aliasing = true

func _handle_center() -> Vector2:
	return Vector2(TRACK_LEFT + value * (TRACK_RIGHT - TRACK_LEFT), track_y_local)

func _value_at_x(x: float) -> float:
	return clampf((x - TRACK_LEFT) / (TRACK_RIGHT - TRACK_LEFT), 0.0, 1.0)

## Set the value without emitting (match screen syncing the handle
## to the striker's placed position — must not echo back).
func set_value_no_signal(v: float) -> void:
	value = clampf(v, 0.0, 1.0)
	queue_redraw()

func _set_from_x(x: float) -> void:
	var v := _value_at_x(x)
	if v != value:
		value = v
		queue_redraw()
		value_changed.emit(v)

## Relative drag (Dec 18): value moves by exactly the finger's
## travel since touch-down, mapped through the track width — the
## disc follows the slider movement 1:1 and never teleports to a
## tap point elsewhere on the track.
func _drag_to_x(x: float) -> void:
	var v := clampf(_drag_start_value + (x - _drag_start_x) / (TRACK_RIGHT - TRACK_LEFT), 0.0, 1.0)
	if v != value:
		value = v
		queue_redraw()
		value_changed.emit(v)

func _gui_input(event: InputEvent) -> void:
	if slider_disabled:
		return
	var pos := Vector2.ZERO
	var pressed := false
	var released := false
	var dragged := false
	if event is InputEventScreenTouch:
		pos = event.position
		pressed = event.pressed
		released = not event.pressed
	elif event is InputEventScreenDrag:
		pos = event.position
		dragged = true
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		pos = event.position
		pressed = event.pressed
		released = not event.pressed
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		pos = event.position
		dragged = true
	if pressed:
		# Grab anywhere on the strip: record the start and move
		# NOTHING yet — a tap never jumps the disc (Dec 18 smooth
		# slider); the drag that follows is relative and exact.
		_dragging = true
		_drag_start_x = pos.x
		_drag_start_value = value
		accept_event()
	elif dragged and _dragging:
		_drag_to_x(pos.x)
		accept_event()
	elif released and _dragging:
		_dragging = false
		# Deliberately NOT accepted: a release that started as a
		# board drag (finger slid down onto the track mid-aim) must
		# still reach the match screen so the shot fires.

## v8.5 (user 2026-12-02: the slider drag STUCK when the finger
## drifted off the line): _gui_input only delivers while the pointer
## is inside this control's rect, so a finger that wanders above or
## below the strip stops the drag dead. _input sees EVERY input event
## anywhere on screen, so once a drag started on the track it keeps
## following the finger's x — however far off the line it drifts —
## until the finger lifts. It never STARTS a drag (only _gui_input
## does, on a press inside the strip), so a board drag passing over
## the strip can never hijack the slider; and nothing here is ever
## accepted, so releases still reach the match screen (see above).
## Viewport x == local x (the strip is full-width at x 0).
func _input(event: InputEvent) -> void:
	if not _dragging or slider_disabled:
		return
	var pos := Vector2.ZERO
	var dragged := false
	var released := false
	if event is InputEventScreenDrag:
		pos = event.position
		dragged = true
	elif event is InputEventScreenTouch and not event.pressed:
		pos = event.position
		released = true
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		pos = event.position
		dragged = true
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		pos = event.position
		released = true
	if dragged:
		_drag_to_x(pos.x)
	elif released:
		_dragging = false

func _draw() -> void:
	var cy := track_y_local
	var track_rect := Rect2(TRACK_LEFT, cy - TRACK_HALF_H, TRACK_RIGHT - TRACK_LEFT, 2.0 * TRACK_HALF_H)
	# Wooden track: light-wood bar with a gold border, and a darker
	# groove line down the middle for the handle to sit in.
	if _track_style != null:
		draw_style_box(_track_style, track_rect)
	draw_line(Vector2(TRACK_LEFT + 8.0, cy), Vector2(TRACK_RIGHT - 8.0, cy), Color(0, 0, 0, 0.25), 3.0, true)
	# Circular handle: gold like our striker, with the same sun
	# emblem the board draws on the striker, so it reads as the
	# striker at a glance. Dark outline + gloss dot for depth.
	var hc := _handle_center()
	draw_circle(hc + Vector2(2, 3), HANDLE_R + 1.0, Color(0, 0, 0, 0.35), true, -1.0, true)
	# Handle = the SELECTED striker's own art, drawn as a true
	# ROUND disc (Dec 16): a circle polygon UV-mapped with the
	# striker texture, so no square corners ever show, and the
	# path rule is BoardView's exact rule (incl. the "golden"
	# trial striker) so slider disc and board striker always
	# match. Texture cached per id — _draw runs every drag frame
	# and must never load() (freeze hardening).
	var stex := _selected_striker_texture()
	if stex != null:
		var pts := PackedVector2Array()
		var uvs := PackedVector2Array()
		for k in range(48):
			var a := TAU * float(k) / 48.0
			var d := Vector2(cos(a), sin(a))
			pts.append(hc + d * HANDLE_R)
			uvs.append(Vector2(0.5, 0.5) + d * 0.5)
		draw_colored_polygon(pts, Color.WHITE, uvs, stex)
		draw_arc(hc, HANDLE_R - 1.0, 0, TAU, 48, Color(0.45, 0.28, 0.08, 0.65), 2.0, true)
		return
	draw_circle(hc, HANDLE_R, Color(0.95, 0.78, 0.32), true, -1.0, true)
	draw_arc(hc, HANDLE_R - 1.0, 0, TAU, 32, Color(0.45, 0.28, 0.08), 2.5, true)
	var sun := Color(0.9, 0.35, 0.12)
	draw_circle(hc, HANDLE_R * 0.3, sun, true, -1.0, true)
	for k in range(8):
		var a := TAU * float(k) / 8.0
		var d := Vector2(cos(a), sin(a))
		draw_line(hc + d * (HANDLE_R * 0.36), hc + d * (HANDLE_R * 0.52), sun, 2.0, true)
	draw_circle(hc + Vector2(-HANDLE_R * 0.25, -HANDLE_R * 0.28), HANDLE_R * 0.16, Color(1, 1, 1, 0.8), true, -1.0, true)
