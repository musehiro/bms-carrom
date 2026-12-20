extends Node
## Dec 15 14:20 VS bigger/lower ad slot renders (manual eyes-on,
## NOT part of the test runner). Run at each size:
##   xvfb-run -a godot --resolution 720x1640 --path . res://tests/vs_bigad_shot.tscn
##   xvfb-run -a godot --resolution 720x1280 --path . res://tests/vs_bigad_shot.tscn
const OUT_DIR := "/home/hatch/workspace/carrom-prep/dec15-vs-bigad/shots"
func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	var vs := VsPairingScreen.new()
	vs.setup_search("BM", 2, 2, 1, "classic")
	add_child(vs)
	await get_tree().process_frame
	await get_tree().process_frame
	vs.debug_freeze("rain", {"mode": "2p", "opponent": "VISHAN",
		"opp_level": 1, "you_break": true, "opp_stake": 68, "your_seat": 0,
		"players": [{"name": "BM", "level": 2, "stake": 68, "seat": 0},
			{"name": "VISHAN", "level": 1, "stake": 68, "seat": 1}]})
	for i in range(45):
		await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	var path := OUT_DIR + "/vs-bigad-%dx%d.png" % [img.get_width(), img.get_height()]
	var err := img.save_png(path)
	print("SHOT_SAVED %s err=%d size=%s ad_pos=%s ad_size=%s" % [path, err, str(img.get_size()), str(vs._ad_slot.position), str(vs._ad_slot.size)])
	get_tree().quit(0 if err == OK else 1)
