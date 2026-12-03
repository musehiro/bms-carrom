extends Node

## v9 theme render check: mounts the restyled VS screen (2v2 with Invite
## slots + the pile state), the loading screen with its tip line, and a
## sub-label button, and saves 720x1280 PNGs for eyeballing. Not a test —
## it just captures frames and quits.
## Run under Xvfb:
##   xvfb-run -a godot --path . --resolution 720x1280 \
##     res://tests/v9_theme_shot.tscn -- --shot-out-dir=<dir>

var _out_dir := "user://"

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot-out-dir="):
			_out_dir = a.trim_prefix("--shot-out-dir=")
	_run()

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame

func _shot(name: String) -> void:
	await _frames(5)
	var tex := get_viewport().get_texture()
	if tex == null:
		print("SHOT_SKIPPED headless has no viewport texture")
		return
	var img := tex.get_image()
	var path: String = _out_dir + "/" + name
	var err := img.save_png(path)
	print("SHOT_SAVED ", path, " err=", err, " size=", img.get_size())

func _payload_2p() -> Dictionary:
	return {"mode": "2p", "opponent": "vishan", "opp_level": 1,
		"you_break": true, "opp_stake": 100, "match_id": "match-shot-2p",
		"players": [{"id": "id-me", "name": "Bm", "level": 2, "stake": 100, "seat": 0},
			{"id": "id-opp", "name": "vishan", "level": 1, "stake": 100, "seat": 1}]}

func _run() -> void:
	# 1. VS 2v2, searching, invite slots on: gradient, shield badge,
	# gold VS, mode label, tip line, + INVITE on the partner slot.
	var vs4 := VsPairingScreen.new()
	vs4.setup_search("Bm", 2, 4, 2)
	add_child(vs4)
	vs4.set_invite_slots_enabled(true)
	await _shot("shot-vs-2v2-invite.png")
	vs4.queue_free()
	await _frames(2)
	# 2. VS 2p, pile state: found + coin pile + pooled pot.
	var vs := VsPairingScreen.new()
	vs.setup_search("Bm", 2, 2, 1)
	add_child(vs)
	await _frames(3)
	vs.debug_freeze("pile", _payload_2p())
	await _shot("shot-vs-pile.png")
	vs.queue_free()
	await _frames(2)
	# 3. Loading screen at 60% with the tip line under the bar.
	var MainScript: GDScript = load("res://scripts/main.gd")
	var ls = MainScript.LoadingScreen.new("LOADING GAME", "Starting…")
	add_child(ls)
	await _frames(3)
	ls.snap_progress(0.6)
	await _shot("shot-loading-tip.png")
	ls.queue_free()
	await _frames(2)
	# 4. Sub-label button next to a plain one, on the deep-red gradient.
	var root := Control.new()
	UiKit.full_rect(root)
	add_child(root)
	root.add_child(UiKit.red_gradient_background())
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 24)
	vb.set_anchors_preset(Control.PRESET_CENTER)
	vb.offset_left = -260
	vb.offset_right = 260
	vb.offset_top = -140
	vb.offset_bottom = 140
	root.add_child(vb)
	var with_sub := UiKit.gold_button("PLAY WITH FRIENDS", 28)
	with_sub.sub_text = "Play with your friends!"
	with_sub.custom_minimum_size = Vector2(0, 110)
	vb.add_child(with_sub)
	var plain := UiKit.gold_button("PLAY", 28)
	plain.custom_minimum_size = Vector2(0, 84)
	vb.add_child(plain)
	await _shot("shot-sublabel-button.png")
	get_tree().quit()
