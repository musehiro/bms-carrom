extends Node

## Board-features renders (manual eyes-on verification, NOT part of
## the test runner): one PNG per board, the in-game BoardView with
## the starting pieces, under Xvfb at 720x1280, to
## ~/workspace/carrom-prep/v101-renders/boards/ :
##   board-classic.png / board-mahogany.png / board-midnight.png /
##   board-emerald.png / board-neon.png / board-palace.png /
##   board-signature.png
## Verifies the per-board features in _draw_board_features
## (ChatGPT board specs, 2026-12-06) against each board's PNG art.
## Run: xvfb-run -a godot --resolution 720x1280 --path .
##      res://tests/board_features_shot.tscn
## Exit 0 when all seven PNGs are written. The real save file is
## never written — board ids are set in memory only.

const OUT_DIR := "/home/hatch/workspace/carrom-prep/v101-renders/boards"
const BOARDS := ["classic", "mahogany", "midnight", "emerald", "neon", "palace", "signature"]

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	Save.owned_strikers = ["classic"]
	Save.equipped_striker = "classic"
	Save.owned_pucks = ["classic"]
	Save.equipped_puck = "classic"
	Save.owned_trails = ["none"]
	Save.equipped_trail = "none"
	Save.owned_pockets = ["classic"]
	Save.equipped_pocket = "classic"
	for bid in BOARDS:
		var view := BoardView.new()
		view.board_id = bid
		view.striker_id = "classic"
		view.apply_equipment("classic", "none", "classic")
		view.pieces = CarromPhysics.setup_pieces()
		add_child(view)
		await _frames(10)
		_shot("board-%s.png" % bid)
		view.queue_free()
		await _frames(2)
	# Second pass, no pieces: the centre emblems (crown, compass
	# star, clover, energy core, medallion, BMS crest) are covered
	# by the starting coins above, so verify them bare.
	for bid in BOARDS:
		var view := BoardView.new()
		view.board_id = bid
		view.striker_id = "classic"
		view.apply_equipment("classic", "none", "classic")
		view.pieces = []
		add_child(view)
		await _frames(10)
		_shot("board-%s-empty.png" % bid)
		view.queue_free()
		await _frames(2)
	print("BOARD SHOTS DONE")
	get_tree().quit(0)

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame

func _shot(name: String) -> void:
	var img := get_viewport().get_texture().get_image()
	var path := OUT_DIR + "/" + name
	var err := img.save_png(path)
	print("SHOT: %s err=%d size=%s" % [path, err, str(img.get_size())])
