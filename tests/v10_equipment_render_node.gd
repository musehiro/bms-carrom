extends Node

## v10 equipment renders (manual eyes-on verification, NOT part of
## the test runner): boots the real screens under Xvfb at 720x1280
## and saves three PNGs under
## ~/workspace/carrom-prep/v10-renders/equipment/ :
##   equipment-strikers.png — Equipment screen, Strikers tab
##   match-board-equipped.png — board with the equipped set
##     (golden striker, ember puck set, gold trail mid-slide,
##     gold-rim pockets) + aim guide
##   profile-equipped-set.png — Profile screen, equipped set row
## Run: xvfb-run -a godot --resolution 720x1280 --path .
##      res://tests/v10_equipment_render.tscn
## Exit 0 when all three PNGs are written. The real save file is
## never written — the equipped set is set in memory only.

const OUT_DIR := "/home/hatch/workspace/carrom-prep/v10-renders/equipment"

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	# An owned, equipped set that shows every v10 visual at once.
	Save.coins = 5000
	Save.owned_strikers = ["classic", "golden"]
	Save.equipped_striker = "golden"
	Save.owned_pucks = ["classic", "ember"]
	Save.equipped_puck = "ember"
	Save.owned_trails = ["none", "gold"]
	Save.equipped_trail = "gold"
	Save.owned_pockets = ["classic", "gold"]
	Save.equipped_pocket = "gold"
	# 1 — Equipment screen, Strikers tab.
	var eq := EquipmentScreen.new()
	add_child(eq)
	await _frames(30)
	_shot("equipment-strikers.png")
	eq.queue_free()
	await _frames(2)
	# 2 — Match board with the equipped set. The striker slides
	# across the board (real physics steps) so the gold trail is
	# visible behind it; the aim guide shows the golden striker's
	# longer guide.
	var view := BoardView.new()
	view.board_id = Save.equipped_board
	view.striker_id = Save.equipped_striker
	view.apply_equipment(Save.equipped_puck, Save.equipped_trail, Save.equipped_pocket)
	view.pieces = CarromPhysics.setup_pieces()
	view.aim_visible = true
	view.aim_mode = "full"
	view.your_turn = true
	add_child(view)
	await _frames(5)
	var striker: Dictionary = _find_piece(view.pieces, "striker")
	striker["vel"] = Vector2(420, -260)
	striker["pos"] = Vector2(360, 880)
	var slide_from := Vector2(striker["pos"])
	for i in range(28):
		CarromPhysics.step(view.pieces, 1.0 / 60.0)
		view.aim_from = striker["pos"]
		view.aim_dir = Vector2(0.45, -0.89).normalized()
		await get_tree().process_frame
	# Render-only seeding: Xvfb frames run ~0.25 s apart, so the
	# real 0.45 s trail points recorded during the slide have already
	# expired by shot time (on a 60 fps phone they live ~27 frames).
	# Re-lay the same points fresh so the shot shows the trail the
	# player sees; the recording itself is covered by the test suite.
	print("TRAIL-SIZE before seeding: ", view._trail.size())
	var slide_to := Vector2(striker["pos"])
	for i in range(10):
		var tp: Vector2 = slide_from.lerp(slide_to, float(i) / 9.0)
		view._trail.append({"pos": tp, "life": 0.45, "max": 0.45,
			"color": EquipmentData.trail_by_id("gold")["color"]})
	await _frames(2)
	_shot("match-board-equipped.png")
	view.queue_free()
	await _frames(2)
	# 3 — Profile screen with the equipped set row.
	var profile := ProfileScreen.new()
	add_child(profile)
	await _frames(30)
	_shot("profile-equipped-set.png")
	print("RENDERS DONE")
	get_tree().quit(0)

func _find_piece(pieces: Array, kind: String) -> Dictionary:
	for p in pieces:
		if String(p["kind"]) == kind:
			return p
	return {}

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame

func _shot(name: String) -> void:
	var img := get_viewport().get_texture().get_image()
	var path := OUT_DIR + "/" + name
	var err := img.save_png(path)
	print("SHOT: %s err=%d size=%s" % [path, err, str(img.get_size())])
