extends Node

## v101 launch-centre tests: the launch logo block is EXACTLY centred
## — vertically AND horizontally — on every screen size.
##   A: the 2.5 s intro ENDS with the logo block centred (720x1280,
##      the taller 720x1640 of the user's phone, 1080x1920), and the
##      block stays centred mid-clip too (the scale-in grows around
##      the viewport centre, it never drifts).
##   B: the loading screen that follows keeps the same centred logo
##      block at the same three sizes, with the mini board above it
##      and the title + bar + status + tip below it, neither
##      overlapping the block.
##   C: the intro is still 2.5 s and still skippable.
## Run headless:
## godot --headless --path . res://tests/v101_launch_centre_test.tscn
## Exit 0 = all pass, 1 = any fail.
## Centre is measured on the UNION of the logo box's children's
## global rects — the pixels the player actually sees — not the
## box's own rect: a VBox can be centred while its top-aligned
## content floats high inside it. That is what the user's
## screenshot proved wrong: the old fixed 560x460 box was centred,
## but its ~310 px of content sat ~70 px above the middle, because
## a VBox top-aligns its children and the slack pooled at the
## bottom of the box. The union must match the viewport centre
## within 3 px.

const LaunchIntroScript := preload("res://scripts/launch_intro.gd")
const BmsBrand := preload("res://scripts/bms_brand.gd")

const TOL_PX := 3.0 # centre must match within a few px

var _passed := 0
var _failed := 0
var _failures: Array = []
var _done := false
var _wait := 0.0
var _finished_flag := false

func _ready() -> void:
	_run()

func _process(delta: float) -> void:
	if _done:
		return
	_wait += delta
	if _wait > 120.0:
		print("[V101CentreTest] TIMEOUT")
		_finish()

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame

func _check(test_name: String, cond: bool, detail: String = "") -> void:
	if cond:
		_passed += 1
		print("PASS: ", test_name)
	else:
		_failed += 1
		_failures.append(test_name + (" — " + detail if detail != "" else ""))
		print("FAIL: ", test_name, (" — " + detail if detail != "" else ""))

## Set the (virtual) window size and wait for layout to settle.
## Returns the viewport size the tree actually reports.
func _set_viewport(size: Vector2) -> Vector2:
	get_tree().root.size = Vector2i(int(size.x), int(size.y))
	await _frames(4)
	return get_viewport().get_visible_rect().size

## How far the centre of `box`'s VISIBLE content sits from the
## viewport centre, in px. 0,0 = exactly centred. Measured on the
## UNION of the children's global rects — the pixels the player
## actually sees — NOT the box's own rect: a VBox can be centred
## while its top-aligned content floats high inside it (that was
## the bug: the old 460 px box was centred, its ~310 px of content
## sat ~75 px above the middle). The union is also scale-aware, so
## mid-clip frames measure the scaled logo, not the unscaled box.
func _content_centre_offset(box: Control) -> Vector2:
	var union := Rect2()
	var first := true
	for c in box.get_children():
		if not (c is Control):
			continue
		var r := (c as Control).get_global_rect()
		if r.size.x <= 0.0 or r.size.y <= 0.0:
			continue
		if first:
			union = r
			first = false
		else:
			union = union.merge(r)
	if first:
		return Vector2(9999, 9999)
	var vp := get_viewport().get_visible_rect().size
	return union.get_center() - vp * 0.5

## The visible-content rect of `box` (union of its children).
func _content_rect(box: Control) -> Rect2:
	var union := Rect2()
	var first := true
	for c in box.get_children():
		if not (c is Control):
			continue
		var r := (c as Control).get_global_rect()
		if r.size.x <= 0.0 or r.size.y <= 0.0:
			continue
		if first:
			union = r
			first = false
		else:
			union = union.merge(r)
	return union

func _run() -> void:
	print("=== BMS Carrom v101 launch-centre tests ===")
	await _test_intro_centre()
	await _test_loading_centre()
	_test_intro_still_skippable()
	# Leave the window at the standard size for whatever runs next.
	get_tree().root.size = Vector2i(720, 1280)
	await _frames(2)
	_finish()

# --- A: the intro, frozen at a time `t`, at three sizes ---
func _intro_at(size: Vector2, t: float) -> Control:
	var vp := await _set_viewport(size)
	var intro = LaunchIntroScript.new()
	add_child(intro)
	intro.frozen = true
	intro.snap_to(t)
	await _frames(3)
	if not get_viewport().get_visible_rect().size.is_equal_approx(vp):
		print("NOTE: viewport is ", get_viewport().get_visible_rect().size, " not ", vp)
	return intro

func _test_intro_centre() -> void:
	_check("v101 centre A: intro still lasts 2.5 s (inside 2–3 s)",
		LaunchIntroScript.DURATION_S >= 2.0 and LaunchIntroScript.DURATION_S <= 3.0,
		str(LaunchIntroScript.DURATION_S))
	# End state (t = 2.5): the frame the player last sees.
	var intro := await _intro_at(Vector2(720, 1280), 2.5)
	var off := _content_centre_offset(intro._logo_box)
	_check("v101 centre A: intro end-state centred at 720x1280",
		absf(off.x) <= TOL_PX and absf(off.y) <= TOL_PX, str(off))
	_check("v101 centre A: intro end-state is full size (scale 1.0)",
		intro._logo_box.scale.is_equal_approx(Vector2.ONE),
		str(intro._logo_box.scale))
	intro.queue_free()
	await _frames(2)
	# The user's phone: taller than 16:9 (720x1640) — where the
	# old fixed box floated the block high with empty space below.
	intro = await _intro_at(Vector2(720, 1640), 2.5)
	off = _content_centre_offset(intro._logo_box)
	_check("v101 centre A: intro end-state centred at 720x1640 (tall phone)",
		absf(off.x) <= TOL_PX and absf(off.y) <= TOL_PX, str(off))
	intro.queue_free()
	await _frames(2)
	intro = await _intro_at(Vector2(1080, 1920), 2.5)
	off = _content_centre_offset(intro._logo_box)
	_check("v101 centre A: intro end-state centred at 1080x1920",
		absf(off.x) <= TOL_PX and absf(off.y) <= TOL_PX, str(off))
	intro.queue_free()
	await _frames(2)
	# Mid-clip: the scale-in must grow around the centre, not drift.
	intro = await _intro_at(Vector2(720, 1280), 0.35)
	off = _content_centre_offset(intro._logo_box)
	_check("v101 centre A: intro mid-clip centred at 720x1280",
		absf(off.x) <= TOL_PX and absf(off.y) <= TOL_PX, str(off))
	intro.queue_free()
	await _frames(2)
	intro = await _intro_at(Vector2(720, 1640), 1.2)
	off = _content_centre_offset(intro._logo_box)
	_check("v101 centre A: intro mid-clip centred at 720x1640",
		absf(off.x) <= TOL_PX and absf(off.y) <= TOL_PX, str(off))
	intro.queue_free()
	await _frames(2)

# --- B: the loading screen, at the same three sizes ---
func _loading_at(size: Vector2):
	var vp := await _set_viewport(size)
	var MainScript: GDScript = load("res://scripts/main.gd")
	var ls = MainScript.LoadingScreen.new("LOADING GAME", "Starting…")
	add_child(ls)
	await _frames(3)
	ls.snap_progress(0.6)
	await _frames(2)
	if not get_viewport().get_visible_rect().size.is_equal_approx(vp):
		print("NOTE: viewport is ", get_viewport().get_visible_rect().size, " not ", vp)
	return ls

func _test_loading_centre() -> void:
	var ls = await _loading_at(Vector2(720, 1280))
	# The old loading screen has no centred logo block at all
	# (logo pinned to the top of a full-height column) — fail
	# cleanly instead of crashing on the missing member.
	if ls.get("_logo_box") == null:
		_check("v101 centre B: loading screen has a centred logo block", false,
			"no _logo_box — logo is top-pinned, not centred")
		ls.queue_free()
		await _frames(2)
		return
	var off := _content_centre_offset(ls._logo_box)
	_check("v101 centre B: loading logo centred at 720x1280",
		absf(off.x) <= TOL_PX and absf(off.y) <= TOL_PX, str(off))
	_check("v101 centre B: loading board sits above the logo at 720x1280",
		ls._board_holder.get_global_rect().end.y <= _content_rect(ls._logo_box).position.y + 1.0,
		"board bottom=%s logo top=%s" % [str(ls._board_holder.get_global_rect().end.y), str(_content_rect(ls._logo_box).position.y)])
	_check("v101 centre B: loading bar sits below the logo at 720x1280",
		ls._bottom.get_global_rect().position.y >= _content_rect(ls._logo_box).end.y - 1.0,
		"bar top=%s logo bottom=%s" % [str(ls._bottom.get_global_rect().position.y), str(_content_rect(ls._logo_box).end.y)])
	_check("v101 centre B: loading board is visible at 720x1280",
		ls._board_top.visible)
	_check("v101 centre B: loading screen shows the maker's name",
		BmsBrand.has_brand_text(ls))
	ls.queue_free()
	await _frames(2)
	ls = await _loading_at(Vector2(720, 1640))
	off = _content_centre_offset(ls._logo_box)
	_check("v101 centre B: loading logo centred at 720x1640 (tall phone)",
		absf(off.x) <= TOL_PX and absf(off.y) <= TOL_PX, str(off))
	_check("v101 centre B: loading board sits above the logo at 720x1640",
		ls._board_holder.get_global_rect().end.y <= _content_rect(ls._logo_box).position.y + 1.0,
		"board bottom=%s logo top=%s" % [str(ls._board_holder.get_global_rect().end.y), str(_content_rect(ls._logo_box).position.y)])
	_check("v101 centre B: loading bar sits below the logo at 720x1640",
		ls._bottom.get_global_rect().position.y >= _content_rect(ls._logo_box).end.y - 1.0,
		"bar top=%s logo bottom=%s" % [str(ls._bottom.get_global_rect().position.y), str(_content_rect(ls._logo_box).end.y)])
	ls.queue_free()
	await _frames(2)
	ls = await _loading_at(Vector2(1080, 1920))
	off = _content_centre_offset(ls._logo_box)
	_check("v101 centre B: loading logo centred at 1080x1920",
		absf(off.x) <= TOL_PX and absf(off.y) <= TOL_PX, str(off))
	ls.queue_free()
	await _frames(2)

# --- C: the intro is still skippable (behaviour, not position) ---
func _test_intro_still_skippable() -> void:
	var intro = LaunchIntroScript.new()
	add_child(intro)
	await _frames(2)
	_finished_flag = false
	intro.finished.connect(func() -> void: _finished_flag = true)
	intro.skip()
	await _frames(2)
	_check("v101 centre C: skip() still finishes the intro at once",
		_finished_flag and intro.is_finished())
	intro.queue_free()
	await _frames(2)

func _finish() -> void:
	_done = true
	print("=== %d passed, %d failed ===" % [_passed, _failed])
	for f in _failures:
		print("FAIL: ", f)
	get_tree().quit(0 if _failed == 0 else 1)
