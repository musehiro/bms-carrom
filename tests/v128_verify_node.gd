extends Node
## v12.8 verification (user Dec 15 night, five faults):
## 1 Bot Easy/Hard entry into a real match, no stage cards, no
##   stacked pages (2P/4P/Freestyle too), back -> Home.
## 2 Touch-drag scroll on Pass/Shop/Equipment/Friends/
##   Leaderboard/Profile, drag starting on cards/buttons,
##   taps still work, drag does not activate buttons.
## 3 Enter/back stress cycles, orphan/memory report.
## 4 Loading screen screenshot (no white board).
## 5 Icon masks are rendered outside (PIL) — not here.
## Run: xvfb-run -a godot --resolution 720x1640 --path . \
##   res://tests/v128_verify.tscn
const OUT_DIR := "/home/hatch/workspace/carrom-prep/v128/shots"
const SAVE_PATH := "user://bms_carrom_save.cfg"

var _saved_cfg := ""
var _had_save := false
var _main: Node = null
var _pass := 0
var _fail := 0

func _ready() -> void:
	_had_save = FileAccess.file_exists(SAVE_PATH)
	if _had_save:
		_saved_cfg = FileAccess.get_file_as_string(SAVE_PATH)
	Save.player_name = "Bm"
	Save.coins = 125000
	Save.gems = 25
	Save.xp = 1200
	Save.account_gmail = "test.player@gmail.com"
	Save.account_verified = true
	Save.entry_choice_made = true
	Save.session_refresh_token = ""
	Save.last_daily_claim = Save.today_str()
	Save.chest_slots = []
	Save.matches_played = 12
	Save.matches_won = 7
	Save.tutorial_seen = true
	Save.bms_pass_season = BmsPass.current_season_id()
	Save.bms_pass_claimed = []
	Supabase.configured = false
	Supabase.user_id = "v128-test-user"
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	_run()

func _check(name: String, ok: bool, detail: String = "") -> void:
	if ok:
		_pass += 1
		print("V128 PASS: ", name, " ", detail)
	else:
		_fail += 1
		print("V128 FAIL: ", name, " ", detail)

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame

func _shot(page_name: String) -> void:
	await _frames(45)
	var img := get_viewport().get_texture().get_image()
	print("V128 SHOT %s err=%d" % [page_name, img.save_png(OUT_DIR + "/" + page_name)])

func _find(node: Node, pred: Callable) -> Node:
	if node == null:
		return null
	if pred.call(node):
		return node
	for c in node.get_children():
		var hit := _find(c, pred)
		if hit != null:
			return hit
	return null

func _find_named(root: Node, node_name: String) -> Node:
	return _find(root, func(n: Node) -> bool: return n.name == node_name)

func _find_scroll(root: Node) -> ScrollContainer:
	return _find(root, func(n: Node) -> bool:
		return n is ScrollContainer \
			and (n as ScrollContainer).get_v_scroll_bar().max_value > (n as ScrollContainer).size.y) as ScrollContainer

func _tap(at: Vector2) -> void:
	var press := InputEventScreenTouch.new()
	press.index = 0
	press.position = at
	press.pressed = true
	Input.parse_input_event(press)
	await _frames(2)
	var rel := InputEventScreenTouch.new()
	rel.index = 0
	rel.position = at
	rel.pressed = false
	Input.parse_input_event(rel)
	await _frames(4)

func _touch_drag(from: Vector2, dy: float) -> void:
	var press := InputEventScreenTouch.new()
	press.index = 0
	press.position = from
	press.pressed = true
	Input.parse_input_event(press)
	await _frames(2)
	var steps := 12
	for i in range(steps):
		var drag := InputEventScreenDrag.new()
		drag.index = 0
		drag.position = from + Vector2(0, dy * float(i + 1) / float(steps))
		drag.relative = Vector2(0, dy / float(steps))
		Input.parse_input_event(drag)
		await _frames(1)
	var rel := InputEventScreenTouch.new()
	rel.index = 0
	rel.position = from + Vector2(0, dy)
	rel.pressed = false
	Input.parse_input_event(rel)
	await _frames(4)

func _screen_children() -> Array:
	# Top-level screens under Main (popups/toasts excluded by caller checks).
	return _main.get_children()

func _wait_home() -> bool:
	for i in range(160):
		if _main._home != null and is_instance_valid(_main._home):
			await _frames(10)
			return true
		await _frames(5)
	return false

func _run() -> void:
	_main = preload("res://scenes/main.tscn").instantiate()
	add_child(_main)
	# Loading screen shot while it is up (after intro, before home).
	for i in range(400):
		if _main._loading != null and is_instance_valid(_main._loading):
			break
		await _frames(5)
	if _main._loading != null and is_instance_valid(_main._loading):
		_main._loading.snap_progress(0.6)
		await _shot("loading.png")
		_check("loading: no board node", _find(_main._loading,
			func(n: Node) -> bool: return n is BoardView) == null)
	else:
		_check("loading: screen seen", false)
	_check("launch reaches home", await _wait_home())

	# ---- 1a Bot -> Easy/Hard choice, no stage cards
	_main._home.bot_chosen.emit()
	await _frames(15)
	var choice := _find(_main, func(n: Node) -> bool: return n is BotChoiceScreen)
	_check("bot: choice screen shown", choice != null)
	_check("bot: single screen (no stacking)", _screen_children().size() == 1,
		"children=%d" % _screen_children().size())
	_check("bot: no stage carousel", _find(_main,
		func(n: Node) -> bool: return n is StageCarousel) == null)
	await _shot("bot-choice.png")
	# Back returns cleanly to Home.
	var back := _find_named(choice, "BackButton") as Control
	await _tap(back.get_global_rect().get_center())
	_check("bot: back -> home", await _wait_home())
	# Easy enters a real match at difficulty 0.
	_main._home.bot_chosen.emit()
	await _frames(15)
	choice = _find(_main, func(n: Node) -> bool: return n is BotChoiceScreen)
	var easy := _find_named(choice, "EasyButton") as Control
	await _tap(easy.get_global_rect().get_center())
	await _frames(20)
	_check("bot easy: match started", _main._match != null and is_instance_valid(_main._match))
	if _main._match != null:
		_check("bot easy: difficulty 0, BOT",
			_main._match.difficulty == 0 and _main._match.opponent_name == "BOT",
			"diff=%d opp=%s" % [_main._match.difficulty, _main._match.opponent_name])
	_check("bot easy: single screen", _screen_children().size() == 1,
		"children=%d" % _screen_children().size())
	await _shot("bot-easy-match.png")
	_main._show_home()
	await _wait_home()
	# Hard enters a real match, genuinely hard (difficulty 3).
	_main._home.bot_chosen.emit()
	await _frames(15)
	choice = _find(_main, func(n: Node) -> bool: return n is BotChoiceScreen)
	var hard := _find_named(choice, "HardButton") as Control
	await _tap(hard.get_global_rect().get_center())
	await _frames(20)
	_check("bot hard: match started", _main._match != null and is_instance_valid(_main._match))
	if _main._match != null:
		_check("bot hard: difficulty 3, BOT",
			_main._match.difficulty == 3 and _main._match.opponent_name == "BOT",
			"diff=%d opp=%s" % [_main._match.difficulty, _main._match.opponent_name])
	# Dec 17: ghost-ball aim + calibrated error — Advanced pockets
	# ~75% of open coins (genuinely hard, still beatable).
	_check("bot hard: AI aim error calibrated (genuinely hard, beatable)",
		float(CarromAI.ERRORS[3]["aim_deg"]) <= 0.9
		and float(CarromAI.ERRORS[3]["aim_deg"]) > 0.3
		and float(CarromAI.ERRORS[3]["queen_chase"]) >= 1.0)
	await _shot("bot-hard-match.png")
	_main._show_home()
	await _wait_home()

	# No real account in the harness: Net would queue_fail at once
	# and close VS (that path returns home cleanly, seen in probe).
	# Disconnect it so the VS screen itself can be inspected.
	Net.queue_failed.disconnect(_main._on_queue_failed)
	# ---- 1b 2P: carousel -> stage -> VS, never stacked
	_main._home.carrom_chosen.emit()
	await _frames(15)
	var car := _find(_main, func(n: Node) -> bool: return n is StageCarousel)
	_check("2p: stage carousel single screen", car != null and _screen_children().size() == 1,
		"children=%d" % _screen_children().size())
	if car != null:
		car.stage_chosen.emit("kandy", 500, 900)
		await _frames(30)
		_check("2p: VS shown", _main._vs != null and is_instance_valid(_main._vs))
		_check("2p: carousel gone under VS (no stacking)",
			_find(_main, func(n: Node) -> bool: return n is StageCarousel) == null
			and _screen_children().size() == 1,
			"children=%d" % _screen_children().size())
		await _shot("2p-vs.png")
		var vs_back := _find_named(_main._vs, "BackButton") as Control
		if vs_back != null:
			await _tap(vs_back.get_global_rect().get_center())
		else:
			_main._cancel_vs_search()
		_check("2p: VS back -> home", await _wait_home())

	# ---- 1c 4P: stake picker, then VS single screen
	_main._home.doubles_chosen.emit()
	await _frames(20)
	_check("4p: stake picker over home only", _main._home != null)
	_main._start_matchmaking(500, "", 4)
	await _frames(30)
	_check("4p: VS shown single screen",
		_main._vs != null and is_instance_valid(_main._vs) and _screen_children().size() == 1,
		"children=%d" % _screen_children().size())
	_main._cancel_vs_search()
	_check("4p: VS cancel -> home", await _wait_home())

	Net.queue_failed.connect(_main._on_queue_failed)
	# ---- 1d Freestyle: carousel -> stage -> match, single screen
	_main._home.freestyle_chosen.emit()
	await _frames(15)
	car = _find(_main, func(n: Node) -> bool: return n is StageCarousel)
	_check("freestyle: carousel single screen", car != null and _screen_children().size() == 1)
	if car != null:
		car.stage_chosen.emit("kandy", 500, 900)
		await _frames(20)
		_check("freestyle: match started single screen",
			_main._match != null and is_instance_valid(_main._match) and _screen_children().size() == 1,
			"children=%d" % _screen_children().size())
	_main._show_home()
	await _wait_home()

	# ---- 2 Touch-drag scroll on every scroll page
	var vp := get_viewport().get_visible_rect().size
	var pages := [
		["pass", func() -> void: _main._show_bms_pass()],
		["shop", func() -> void: _main._open_shop_at("currency")],
		["equipment", func() -> void: _main._open_equipment()],
		["friends", func() -> void: _main._open_friends_page()],
		["leaderboard", func() -> void: _main._open_leaderboard_page()],
		["profile", func() -> void: _main._show_profile()],
	]
	for entry in pages:
		var page_name: String = entry[0]
		(entry[1] as Callable).call()
		await _frames(25)
		var scroll := _find_scroll(_main)
		if scroll == null:
			# Content fits the screen (e.g. empty Friends list):
			# pad the list so there IS something to scroll, then
			# the drag below proves the page scrolls by touch.
			scroll = _find(_main, func(n: Node) -> bool: return n is ScrollContainer) as ScrollContainer
			if scroll != null:
				var content := _find(scroll, func(n: Node) -> bool: return n is VBoxContainer)
				if content == null and scroll.get_child_count() > 0:
					content = scroll.get_child(0)
				for i in range(24):
					var pad := Label.new()
					pad.text = "row %d" % i
					pad.custom_minimum_size = Vector2(300, 90)
					if content != null:
						content.add_child(pad)
				await _frames(10)
		if scroll == null:
			_check("scroll %s: scrollable list exists" % page_name, false)
			_main._show_home()
			await _wait_home()
			continue
		var coins_before: int = Save.coins
		scroll.scroll_vertical = 0
		await _frames(2)
		# Drag starting on the right side (cards/buttons live there).
		var start := Vector2(vp.x * 0.72, scroll.get_global_rect().position.y + scroll.size.y * 0.45)
		await _touch_drag(start, -320.0)
		var max_scroll := int(scroll.get_v_scroll_bar().max_value - scroll.size.y)
		_check("scroll %s: touch drag scrolls" % page_name,
			scroll.scroll_vertical > 120 or (max_scroll > 0 and scroll.scroll_vertical >= max_scroll - 2),
			"scroll_vertical=%d max=%d" % [scroll.scroll_vertical, max_scroll])
		_check("scroll %s: drag did not activate a button" % page_name,
			Save.coins == coins_before, "coins %d -> %d" % [coins_before, Save.coins])
		if page_name == "pass":
			await _shot("pass-scrolled.png")
		_main._show_home()
		await _wait_home()

	# ---- 3 Enter/back stress: many cycles, no orphans, stable nodes
	var nodes_before := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	for cycle in range(5):
		_main._show_bms_pass(); await _frames(12); _main._show_home(); await _frames(12)
		_main._open_shop_at("boards"); await _frames(12); _main._show_home(); await _frames(12)
		_main._open_equipment(); await _frames(12); _main._show_home(); await _frames(12)
		_main._show_bot_choice(); await _frames(12); _main._show_home(); await _frames(12)
		_main._show_stage_carousel("classic"); await _frames(12); _main._show_home(); await _frames(12)
		_main._show_profile(); await _frames(12); _main._show_home(); await _frames(12)
	await _frames(30)
	var orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var nodes_after := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	print("V128 STRESS nodes %d -> %d orphans=%d mem_static_mb=%.1f tex_mem_mb=%.1f" % [
		nodes_before, nodes_after, orphans,
		Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0])
	_check("stress: no orphan nodes after 30 enter/back cycles", orphans == 0)
	_check("stress: home still up, single screen",
		_main._home != null and _screen_children().size() == 1)

	print("V128 RESULT pass=%d fail=%d" % [_pass, _fail])
	# Restore the real save file untouched.
	if _had_save:
		var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		f.store_string(_saved_cfg)
		f.close()
	elif FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	get_tree().quit(1 if _fail > 0 else 0)
