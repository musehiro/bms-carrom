extends Node
## Dec 15 night verify: World Tour redesign (his 6285 design) +
## Victory Chests banner fix. Shots + interaction checks.
## Run: xvfb-run -a godot --resolution 720x1640 --path . \
##   res://tests/dec15_wt_chests_verify.tscn -- <out_dir> <tag>

var _out := "/tmp/wt-shots"
var _tag := "720x1640"
var _stage: Control = null
var _pass := 0
var _fail := 0
var _saved_cfg := ""
var _had_save := false
const SAVE_PATH := "user://bms_carrom_save.cfg"

func _check(name: String, ok: bool, extra: String = "") -> void:
	if ok:
		_pass += 1
		print("PASS: ", name)
	else:
		_fail += 1
		print("FAIL: ", name, " ", extra)

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame

func _shot(page_name: String) -> void:
	await _frames(70)
	var img := get_viewport().get_texture().get_image()
	var path := _out + "/" + _tag + "-" + page_name
	img.save_png(path)
	print("SHOT: %s size=%s" % [path, str(img.get_size())])
	await _frames(2)

func _clear() -> void:
	for c in _stage.get_children():
		c.queue_free()
	await _frames(5)

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		_out = args[0]
	if args.size() >= 2:
		_tag = args[1]
	DirAccess.make_dir_recursive_absolute(_out)
	_had_save = FileAccess.file_exists(SAVE_PATH)
	if _had_save:
		_saved_cfg = FileAccess.get_file_as_string(SAVE_PATH)
	Save.player_name = "Bm"
	Save.coins = 125000
	Save.gems = 25
	Save.xp = 1200
	Save.tutorial_seen = true
	Save.tour_wins = 0
	Save.tour_wins_by_stage = {}
	Save.chest_slots = []
	Supabase.configured = false
	_stage = Control.new()
	UiKit.full_rect(_stage)
	add_child(_stage)
	_run()

func _run() -> void:
	# World Tour as a new player (0 wins): sunset open, rest locked.
	var wt := TourStageSelectScreen.new()
	_stage.add_child(wt)
	await _shot("world-tour.png")
	_check("wt: 4 stage cards", wt._stage_buttons.size() == 4)
	_check("wt: harbour lock 0/3", wt.lock_text_for("harbour-lights").contains("(0/3)"),
		wt.lock_text_for("harbour-lights"))
	_check("wt: palm lock 0/8", wt.lock_text_for("palm-garden").contains("(0/8)"),
		wt.lock_text_for("palm-garden"))
	_check("wt: mountain lock 0/15 + level", wt.lock_text_for("mountain-lodge").contains("(0/15)")
		and wt.lock_text_for("mountain-lodge").contains("LEVEL 5"),
		wt.lock_text_for("mountain-lodge"))
	_check("wt: sunset win line", wt.lock_text_for("sunset-court").contains("30000"),
		wt.lock_text_for("sunset-court"))
	# Locked tap -> notice, no start.
	var chosen: Array = []
	wt.stage_chosen.connect(func(s: Dictionary) -> void: chosen.append(s))
	(wt._stage_buttons[1]["button"] as Button).pressed.emit()
	await _frames(3)
	_check("wt: locked tap refused with reason", chosen.is_empty()
		and wt.notice_text().contains("LOCKED"), wt.notice_text())
	await _shot("world-tour-locked-tap.png")
	# Unlocked tap -> stage_chosen.
	(wt._stage_buttons[0]["button"] as Button).pressed.emit()
	await _frames(3)
	_check("wt: unlocked tap enters stage", chosen.size() == 1
		and String(chosen[0].get("id", "")) == "sunset-court", str(chosen))
	# Back.
	var backed := [false]
	wt.go_back.connect(func() -> void: backed[0] = true)
	for n in wt.get_children():
		if n is TextureButton and n.name == "BackButton":
			(n as TextureButton).pressed.emit()
	_check("wt: back button fires", backed[0])
	await _clear()

	# Victory Chests: empty slots.
	var ch := Chests.new()
	_stage.add_child(ch)
	ch.setup(false)
	await _shot("victory-chests-empty.png")
	_check("chests: 4 slots", ch._slot_boxes.size() == 4)
	await _clear()
	# One locked chest -> start unlocking -> ready -> open.
	Save.chest_slots = [{"tier": "Bronze", "state": "locked", "unlock_at": 0}]
	var coins_before := Save.coins
	var ch2 := Chests.new()
	_stage.add_child(ch2)
	ch2.setup(true)
	await _shot("victory-chests-locked.png")
	var action0: Button = ch2._slot_boxes[0]["action"]
	_check("chests: locked offers Start Unlocking", action0.text == "Start Unlocking", action0.text)
	action0.pressed.emit()
	await _frames(3)
	_check("chests: unlocking started",
		String(Save.chest_slots[0].get("state", "")) == "unlocking")
	Save.chest_slots[0]["unlock_at"] = int(Time.get_unix_time_from_system()) - 1
	ch2._refresh()
	await _frames(3)
	# Dec 19 chest ad gate: ready offers WATCH AD; tap grants
	# nothing until the ad completes, then +50 and slot clears.
	_check("chests: ready offers WATCH AD", action0.text.begins_with("WATCH AD"), action0.text)
	await _shot("victory-chests-ready.png")
	action0.pressed.emit()
	await _frames(3)
	_check("chests: tap grants nothing before ad",
		Save.coins == coins_before and Save.chest_slots.size() == 1,
		"coins %d slots %d" % [Save.coins, Save.chest_slots.size()])
	var waited := 0.0
	while Save.coins != coins_before + 50 and waited < 5.0:
		await get_tree().create_timer(0.1).timeout
		waited += 0.1
	_check("chests: ad complete pays +50 and clears slot",
		Save.coins == coins_before + 50 and Save.chest_slots.is_empty(),
		"coins %d -> %d slots %d" % [coins_before, Save.coins, Save.chest_slots.size()])
	# Close.
	var closed := [false]
	ch2.closed.connect(func() -> void: closed[0] = true)
	for n in ch2.get_children():
		_find_close(n, closed)
	_check("chests: close fires", closed[0])
	await _clear()

	_restore()
	print("WT_CHESTS_VERIFY pass=%d fail=%d" % [_pass, _fail])
	get_tree().quit(0 if _fail == 0 else 1)

func _find_close(node: Node, closed: Array) -> void:
	if node is Button and (node as Button).text == "CLOSE":
		(node as Button).pressed.emit()
		return
	for c in node.get_children():
		_find_close(c, closed)

func _restore() -> void:
	if _had_save:
		var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		if f:
			f.store_string(_saved_cfg)
			f.close()
		Save.load_save()
	elif FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(SAVE_PATH)
		Save.load_save()
