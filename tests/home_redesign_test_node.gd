extends Node

## Home redesign test (2026-11-30, user request): the home screen
## matches the Carrom Gold home look — wooden background, top bar
## (avatar + level, coins + shop, settings gear), five big chunky
## mode buttons right on the home (no separate Play step), bottom
## nav (Friends / Leaderboard / Home / Equipment / Store). Our own
## original art only; coins only (no gems), no chests.
## Run headless: godot --headless --path . res://tests/home_redesign_test.tscn
## Exit 0 = all pass, 1 = any fail.

var _passed := 0
var _failed := 0
var _done := false
var _wait := 0.0

var _orig_name := ""
var _orig_coins := 0
var _orig_xp := 0

func _ready() -> void:
	_orig_name = Save.player_name
	_orig_coins = Save.coins
	_orig_xp = Save.xp
	Save.player_name = "Test Player"
	Save.coins = 5432
	Save.xp = 1200
	_run()

func _process(delta: float) -> void:
	if _done:
		return
	_wait += delta
	if _wait > 30.0:
		print("[HomeRedesignTest] TIMEOUT")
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
		print("FAIL: ", test_name, (" — " + detail if detail != "" else ""))

func _finish() -> void:
	if _done:
		return
	_done = true
	print("=== %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)

func _collect_texts(node: Node, buttons: Array, labels: Array) -> void:
	for n in node.get_children():
		if n is Button:
			buttons.append((n as Button).text)
		if n is Label:
			labels.append((n as Label).text)
		_collect_texts(n, buttons, labels)

func _find_button(node: Node, needle: String) -> Button:
	for n in node.get_children():
		if n is Button and String((n as Button).text).contains(needle):
			return n as Button
		var found := _find_button(n, needle)
		if found != null:
			return found
	return null

func _has_exact_button(node: Node, exact: String) -> bool:
	for n in node.get_children():
		if n is Button and String((n as Button).text) == exact:
			return true
		if _has_exact_button(n, exact):
			return true
	return false

## A bottom-nav tab: a Button whose descendant Label says `label`.
func _find_nav_button(node: Node, label: String) -> Button:
	for n in node.get_children():
		if n is Button:
			var labels: Array = []
			var buttons: Array = []
			_collect_texts(n, buttons, labels)
			if label in labels:
				return n as Button
		var found := _find_nav_button(n, label)
		if found != null:
			return found
	return null

## A button carrying a code-drawn icon of `kind` (e.g. the gear).
func _find_icon_button(node: Node, kind: String) -> Button:
	for n in node.get_children():
		if n is PlayIcon and (n as PlayIcon).kind == kind:
			var p := n.get_parent()
			if p is Button:
				return p as Button
		var found := _find_icon_button(n, kind)
		if found != null:
			return found
	return null

func _has_icon_kind(node: Node, kind: String) -> bool:
	for n in node.get_children():
		if n is PlayIcon and (n as PlayIcon).kind == kind:
			return true
		if _has_icon_kind(n, kind):
			return true
	return false

func _has_logo(node: Node) -> bool:
	for n in node.get_children():
		if n is PlayLogo:
			return true
		if _has_logo(n):
			return true
	return false

func _restore() -> void:
	Save.player_name = _orig_name
	Save.coins = _orig_coins
	Save.xp = _orig_xp

func _run() -> void:
	# ---- Build the real home ----
	var home := HomeScreen.new()
	add_child(home)
	await _frames(3)
	var buttons: Array = []
	var labels: Array = []
	_collect_texts(home, buttons, labels)
	var bjoined := " | ".join(buttons)
	var ljoined := " | ".join(labels)
	var alljoined := bjoined + " || " + ljoined
	# ---- T1: top bar, real data ----
	_check("t1: name label shows the real player name", ljoined.contains("Test Player"), ljoined)
	_check("t1: coins label shows the real coins", ljoined.contains("5,432"), ljoined)
	_check("t1: level label shows the real level", ljoined.contains("Lv 3"), ljoined)
	_check("t1: coins + button exists", _has_exact_button(home, "+"), bjoined)
	_check("t1: settings gear icon exists", _has_icon_kind(home, "gear"))
	_check("t1: premium crown logo on the home", _has_logo(home))
	# ---- T2: five big mode buttons, no Play step ----
	for mode_id in ["Carrom", "Freestyle", "Friends", "2v2", "Arena"]:
		_check("t2: mode button %s exists" % mode_id, bjoined.contains(mode_id), bjoined)
	_check("t2: SAME 2 PLAYER reachable from home", bjoined.contains("SAME 2 PLAYER"), bjoined)
	_check("t2: NEARBY reachable from home", bjoined.contains("NEARBY"), bjoined)
	_check("t2: no standalone PLAY button step", not _has_exact_button(home, "PLAY") and not _has_exact_button(home, "▶  PLAY"), bjoined)
	_check("t2: no gems currency anywhere", not alljoined.contains("GEM") and not alljoined.contains("💎"), alljoined)
	_check("t2: no chest slots anywhere", not alljoined.contains("CHEST"), alljoined)
	# ---- T3: bottom nav ----
	for tab in ["Friends", "Leaderboard", "Home", "Equipment", "Store"]:
		_check("t3: bottom nav tab %s exists" % tab, ljoined.contains(tab), ljoined)
	# ---- T6: SIGN OUT regression guard (mock test's contract) ----
	_check("t6: SIGN OUT button still present", bjoined.contains("SIGN OUT"), bjoined)
	_check("t6: sign-out button is visible", home._sign_out_button.visible)
	var signout_seen := {"fired": false}
	home.sign_out_requested.connect(func() -> void: signout_seen["fired"] = true)
	home._sign_out_button.pressed.emit()
	_check("t6: pressing SIGN OUT emits sign_out_requested", bool(signout_seen["fired"]))
	# ---- T4: mode buttons emit their signals ----
	if home.has_signal("carrom_chosen"):
		var seen := {"carrom": false, "freestyle": false, "friends": false, "doubles": false, "arena": false, "same2p": false, "nearby": false}
		home.carrom_chosen.connect(func() -> void: seen["carrom"] = true)
		home.freestyle_chosen.connect(func() -> void: seen["freestyle"] = true)
		home.friends_chosen.connect(func() -> void: seen["friends"] = true)
		home.doubles_chosen.connect(func() -> void: seen["doubles"] = true)
		home.arena_chosen.connect(func() -> void: seen["arena"] = true)
		home.same_level_chosen.connect(func() -> void: seen["same2p"] = true)
		home.nearby_chosen.connect(func() -> void: seen["nearby"] = true)
		var press_map := {"Carrom": "carrom", "Freestyle": "freestyle", "Friends": "friends", "2v2": "doubles", "Arena": "arena", "SAME 2 PLAYER": "same2p", "NEARBY": "nearby"}
		for needle in press_map.keys():
			var btn := _find_button(home, needle)
			if btn != null:
				btn.pressed.emit()
		for key in seen.keys():
			_check("t4: pressing the %s button emits its signal" % key, bool(seen[key]))
	else:
		_check("t4: home has the carrom_chosen signal", false)
	# ---- T5: nav tabs emit their signals ----
	if home.has_signal("nav_friends"):
		var nav_seen := {"friends": false, "leaderboard": false, "home": false, "equipment": false, "store": false}
		home.nav_friends.connect(func() -> void: nav_seen["friends"] = true)
		home.nav_leaderboard.connect(func() -> void: nav_seen["leaderboard"] = true)
		home.nav_home.connect(func() -> void: nav_seen["home"] = true)
		home.nav_equipment.connect(func() -> void: nav_seen["equipment"] = true)
		home.nav_store.connect(func() -> void: nav_seen["store"] = true)
		for tab in ["Friends", "Leaderboard", "Home", "Equipment", "Store"]:
			var btn := _find_nav_button(home, tab)
			if btn != null:
				btn.pressed.emit()
		for key in nav_seen.keys():
			_check("t5: tapping the %s nav tab emits its signal" % key, bool(nav_seen[key]))
	else:
		_check("t5: home has the nav_friends signal", false)
	# ---- T0: the mode map is the single source of truth ----
	var probe := HomeScreen.new()
	var has_map := probe.has_method("mode_flow")
	_check("t0: HomeScreen has the mode map", has_map)
	if has_map:
		_check("t0: map carrom -> 2p", probe.mode_flow("carrom") == "2p", probe.mode_flow("carrom"))
		_check("t0: map freestyle -> bot", probe.mode_flow("freestyle") == "bot", probe.mode_flow("freestyle"))
		_check("t0: map friends -> friends", probe.mode_flow("friends") == "friends", probe.mode_flow("friends"))
		_check("t0: map doubles -> 4p", probe.mode_flow("doubles") == "4p", probe.mode_flow("doubles"))
		_check("t0: map arena -> tour", probe.mode_flow("arena") == "tour", probe.mode_flow("arena"))
		_check("t0: map same2p -> same2p", probe.mode_flow("same2p") == "same2p", probe.mode_flow("same2p"))
		_check("t0: map nearby -> nearby", probe.mode_flow("nearby") == "nearby", probe.mode_flow("nearby"))
		_check("t0: unknown button maps to empty", probe.mode_flow("nope") == "", probe.mode_flow("nope"))
	probe.queue_free()
	# ---- T7: settings popup (gear), last so the popup stays open ----
	var gear := _find_icon_button(home, "gear")
	if gear != null:
		gear.pressed.emit()
		await _frames(2)
		var b2: Array = []
		var l2: Array = []
		_collect_texts(home, b2, l2)
		var lj2 := " | ".join(l2)
		var bj2 := " | ".join(b2)
		_check("t7: gear opens the SETTINGS popup", lj2.contains("SETTINGS"), lj2)
		_check("t7: settings has a SOUND toggle", bj2.contains("SOUND"), bj2)
		_check("t7: settings has HOW TO PLAY", bj2.contains("HOW TO PLAY"), bj2)
		_check("t7: settings has ACHIEVEMENTS", bj2.contains("ACHIEVEMENTS"), bj2)
	else:
		_check("t7: gear button found to open settings", false)
	home.queue_free()
	_restore()
	_finish()
