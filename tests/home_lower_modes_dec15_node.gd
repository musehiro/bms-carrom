extends Node
## Dec 15 16:28 (user): duplicate Play page removed; WORLD TOUR /
## NEARBY / SEARCH FRIEND on home's lower empty space, SAME LEVEL
## reachable under them. Headless check + screenshot:
##   xvfb-run -a godot --resolution 720x1640 --path . \
##     res://tests/home_lower_modes_dec15.tscn -- /tmp/home-1640.png
## Checks: the four named buttons exist, sit inside the viewport,
## below the mode row and above the bottom bar, labels present,
## and each press emits exactly its own signal.

var _seen: Array = []
var _fails := 0

func _check(name: String, ok: bool, extra: String = "") -> void:
	print(("PASS: " if ok else "FAIL: ") + name +
		((" | " + extra) if extra != "" else ""))
	if not ok:
		_fails += 1

func _ready() -> void:
	Save.player_name = "Bm"
	Save.coins = 125000
	Save.gems = 25
	Save.xp = 1200
	Supabase.configured = false
	_run()

func _run() -> void:
	var stage := Control.new()
	UiKit.full_rect(stage)
	add_child(stage)
	var home = preload("res://scripts/home_dec11.gd").new()
	stage.add_child(home)
	for i in range(10):
		await get_tree().process_frame
	var vp := get_viewport().get_visible_rect().size
	# Design-space anchors in px: modes end y=1060, bottom bar
	# starts y=1660 (events) in the 841x1870 design space.
	var modes_bottom := 1060.0 / 1870.0 * vp.y
	var bar_top := 1660.0 / 1870.0 * vp.y
	var want := {
		"WorldTourButton": "arena",
		"NearbyButton": "nearby",
		"SearchFriendButton": "search_friend",
		"SameLevelButton": "same_level",
	}
	home.arena_chosen.connect(func() -> void: _seen.append("arena"))
	home.nearby_chosen.connect(func() -> void: _seen.append("nearby"))
	home.search_friend_chosen.connect(
		func() -> void: _seen.append("search_friend"))
	home.same_level_chosen.connect(
		func() -> void: _seen.append("same_level"))
	var labels: Array = []
	var stack: Array = [home]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Label:
			labels.append((n as Label).text)
		for c in n.get_children():
			stack.append(c)
	for title in ["WORLD TOUR", "NEARBY", "SEARCH FRIEND", "SAME LEVEL"]:
		_check("label present: " + title, labels.has(title), str(labels))
	for btn_name in want.keys():
		var b := home.find_child(btn_name, true, false) as Button
		_check("button exists: " + btn_name, b != null)
		if b == null:
			continue
		var r := Rect2(b.global_position, b.size)
		_check(btn_name + " inside viewport",
			r.position.x >= 0.0 and r.position.y >= 0.0 and
			r.end.x <= vp.x + 1.0 and r.end.y <= vp.y + 1.0, str(r))
		_check(btn_name + " below modes, above bottom bar",
			r.position.y >= modes_bottom - 1.0 and r.end.y <= bar_top + 1.0,
			"y %.0f..%.0f modes_bottom %.0f bar_top %.0f" %
			[r.position.y, r.end.y, modes_bottom, bar_top])
		_seen.clear()
		b.pressed.emit()
		_check(btn_name + " emits " + String(want[btn_name]),
			_seen == [want[btn_name]], str(_seen))
	for i in range(50):
		await get_tree().process_frame
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		var img := get_viewport().get_texture().get_image()
		var err := img.save_png(String(args[0]))
		print("SHOT: %s err=%d size=%s" %
			[String(args[0]), err, str(img.get_size())])
	print("HOME_LOWER_MODES_DONE fails=%d" % _fails)
	get_tree().quit(1 if _fails > 0 else 0)
