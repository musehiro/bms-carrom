extends Node

## F2 runtime proof (2026-11-28): the static board renders ONCE into a
## SubViewport texture and is NOT re-rendered every frame, and a theme
## change re-renders it exactly once. Run under Xvfb (needs real frames):
##   xvfb-run -a godot --path . res://tests/perf_fix_test.tscn
## Exit 0 = all pass, 1 = any fail.
## The pixel-identical board itself is proven by the screenshot
## comparison (before/after coin_distinction_shot + match shots).

var _passed := 0
var _failed := 0
var _done := false
var _board: BoardView = null

func _ready() -> void:
	_run()

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame

func _check(test_name: String, cond: bool, detail: String = "") -> void:
	if cond:
		_passed += 1
		print("PASS: ", test_name)
	else:
		_failed += 1
		print("FAIL: ", test_name, (" — " + detail if detail != "" else ""))

func _run() -> void:
	_board = BoardView.new()
	_board.pieces = CarromPhysics.setup_pieces()
	_board.draw_backdrop = true
	add_child(_board)
	await _frames(5)
	_check("perf2: static viewport exists", _board._static_vp != null)
	_check("perf2: static painter exists and is flagged static",
		_board._static_painter != null and _board._static_painter._is_static_painter)
	var tex: Texture2D = _board._static_vp.get_texture() if _board._static_vp != null else null
	_check("perf2: cache texture exists", tex != null)
	# Cache rect: frame rect 680x680 grown by STATIC_MARGIN 40 -> 760x760.
	_check("perf2: cache texture is 760x760", tex != null and Vector2(tex.get_size()) == Vector2(760, 760),
		str(tex.get_size()) if tex != null else "null")
	# The mode property stays UPDATE_ONCE in Godot 4.3 (the engine does
	# not flip the property back) — so the real proof is the painter's
	# draw counter: exactly 1 draw across 5 frames, never re-rendered.
	_check("perf2: cache is never set to always-update",
		_board._static_vp.render_target_update_mode != SubViewport.UPDATE_ALWAYS,
		str(_board._static_vp.render_target_update_mode))
	_check("perf2: painter drew exactly once in 5 frames",
		_board._static_painter._static_draws == 1,
		"draws=%d" % _board._static_painter._static_draws)
	# The cached texture really holds board pixels (centre of the
	# board in cache coords is (380, 380) — wood, opaque).
	var img := tex.get_image()
	_check("perf2: cached board pixels are opaque", img.get_pixel(380, 380).a > 0.9,
		str(img.get_pixel(380, 380)))
	# Pieces stay dynamic: the painter holds none of them.
	_check("perf2: painter holds no pieces (they stay dynamic)",
		_board._static_painter.pieces.is_empty())
	# Theme change re-renders exactly once.
	_board.board_id = "mahogany"
	_check("perf2: theme change re-arms the cache render",
		_board._static_vp.render_target_update_mode == SubViewport.UPDATE_ONCE,
		str(_board._static_vp.render_target_update_mode))
	_check("perf2: painter follows the theme",
		_board._static_painter.board_id == "mahogany")
	await _frames(3)
	_check("perf2: re-render drew exactly once more",
		_board._static_painter._static_draws == 2,
		"draws=%d" % _board._static_painter._static_draws)
	_finish()

func _finish() -> void:
	if _done:
		return
	_done = true
	print("=== perf fix test: %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
