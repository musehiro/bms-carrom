extends Node

## Home redesign test (2026-11-30, user request): the home screen
## matches the earlier home look — wooden background, top bar
## (avatar + level, coins + shop, settings gear), five big chunky
## mode buttons right on the home (no separate Play step), bottom
## nav (Friends / Leaderboard / Home / Equipment / Store). Our own
## original art only; coins + gems (real balances), no chests.
## Run headless: godot --headless --path . res://tests/home_redesign_test.tscn
## Exit 0 = all pass, 1 = any fail.

var _passed := 0
var _failed := 0
var _done := false
var _wait := 0.0

var _orig_name := ""
var _orig_coins := 0
var _orig_xp := 0
var _orig_gmail := ""
var _orig_verified := false

func _ready() -> void:
	_orig_name = Save.player_name
	_orig_coins = Save.coins
	_orig_xp = Save.xp
	_orig_gmail = Save.account_gmail
	_orig_verified = Save.account_verified
	Save.player_name = "Test Player"
	Save.coins = 5432
	Save.xp = 1200
	# v8.1: t6 runs WITH an account (the state its sign-out checks
	# were written for) — the footer pill is account-gated now, so
	# the account state must be explicit, not leftover save state.
	Save.account_gmail = "test.player@gmail.com"
	Save.account_verified = true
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

## Colour distance (Color has no length()/distance_to()): summed
## absolute channel differences, 0..3.
func _col_dist(a: Color, b: Color) -> float:
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b)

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

## The premium crown logo: the code-drawn PlayLogo, or (v8.5) the
## baked crown board in the home art background.
func _has_logo(node: Node) -> bool:
	for n in node.get_children():
		if n is PlayLogo:
			return true
		if n is TextureRect and n.name == "HomeArt":
			var t := (n as TextureRect).texture
			if t != null and t.resource_path == "res://art/bg_home_user.jpg":
				return true
		if _has_logo(n):
			return true
	return false

## The home art background (v8.5): the TextureRect named HomeArt.
func _find_home_art(node: Node) -> TextureRect:
	for n in node.get_children():
		if n is TextureRect and n.name == "HomeArt":
			return n as TextureRect
		var found := _find_home_art(n)
		if found != null:
			return found
	return null

## The ambience layer (v8.5): the HomeAmbient overlay.
func _find_ambient(node: Node) -> HomeAmbient:
	for n in node.get_children():
		if n is HomeAmbient:
			return n as HomeAmbient
		var found := _find_ambient(n)
		if found != null:
			return found
	return null

func _restore() -> void:
	Save.player_name = _orig_name
	Save.coins = _orig_coins
	Save.xp = _orig_xp
	Save.account_gmail = _orig_gmail
	Save.account_verified = _orig_verified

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
	for mode_id in ["Carrom", "Freestyle", "Friends", "2v2", "WORLD TOUR"]:
		_check("t2: mode button %s exists" % mode_id, bjoined.contains(mode_id), bjoined)
	_check("t2: SAME 2 PLAYER reachable from home", bjoined.contains("SAME 2 PLAYER"), bjoined)
	_check("t2: NEARBY reachable from home", bjoined.contains("NEARBY"), bjoined)
	_check("t2: no standalone PLAY button step", not _has_exact_button(home, "PLAY") and not _has_exact_button(home, "▶  PLAY"), bjoined)
	# v10.4: gems are a REAL currency now (user 2026-12-05, like the
	# reference video) — the pin flips: the gem pill must show the
	# real Save.gems balance, never an invented number.
	_check("t2: gem pill shows the real Save.gems balance",
		home._gems_label.text == home._fmt(Save.gems), home._gems_label.text)
	_check("t2: no chest slots anywhere", not alljoined.contains("CHEST"), alljoined)
	# ---- T3: bottom nav ----
	for tab in ["Friends", "Leaderboard", "Home", "Equipment", "Store"]:
		_check("t3: bottom nav tab %s exists" % tab, ljoined.contains(tab), ljoined)
	# ---- T6: SIGN OUT regression guard (mock test's contract) ----
	# With an account (set in _ready): SIGN OUT is present, visible,
	# and pressing it emits sign_out_requested.
	_check("t6: SIGN OUT button still present", bjoined.contains("SIGN OUT"), bjoined)
	_check("t6: sign-out button is visible", home._sign_out_button.visible)
	_check("t6: SIGN IN hidden while signed in", not home._sign_in_button.visible)
	var signout_seen := {"fired": false}
	home.sign_out_requested.connect(func() -> void: signout_seen["fired"] = true)
	home._sign_out_button.pressed.emit()
	_check("t6: pressing SIGN OUT emits sign_out_requested", bool(signout_seen["fired"]))
	# ---- T6b (v8.2): with NO account the footer pill flips — the
	# anonymous guest sees SIGN IN, never SIGN OUT (the way back for
	# a returning Google player).
	Save.account_gmail = ""
	Save.account_verified = false
	home.refresh()
	await _frames(2)
	_check("t6b: SIGN IN pill visible with no account", home._sign_in_button.visible and home._sign_in_button.text == "SIGN IN", home._sign_in_button.text)
	_check("t6b: SIGN OUT hidden with no account", not home._sign_out_button.visible)
	var reg_seen := {"fired": false}
	home.sign_in_requested.connect(func() -> void: reg_seen["fired"] = true)
	home._sign_in_button.pressed.emit()
	_check("t6b: pressing SIGN IN emits sign_in_requested", bool(reg_seen["fired"]))
	# Back to an account so the rest of the test runs as written.
	Save.account_gmail = "test.player@gmail.com"
	Save.account_verified = true
	home.refresh()
	await _frames(2)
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
		var press_map := {"Carrom": "carrom", "Freestyle": "freestyle", "Friends": "friends", "2v2": "doubles", "WORLD TOUR": "arena", "SAME 2 PLAYER": "same2p", "NEARBY": "nearby"}
		for needle in press_map.keys():
			var btn := _find_button(home, needle)
			if btn != null:
				btn.pressed.emit()
		for key in seen.keys():
			_check("t4: pressing the %s button emits its signal" % key, bool(seen[key]))
	else:
		_check("t4: home has the carrom_chosen signal", false)
	# ---- T8: rich button colours (NEON, 2026-12-03 — supersedes the
	# v4 deep palette) ----
	# Every mode button carries its neon palette colour (read off the
	# ThreeDButton's own top/bottom colours) — emerald Carrom, PURPLE
	# Freestyle, Friends blue, RUBY RED 2v2, black+gold WORLD TOUR,
	# dark glass for the second row — and NO button is cream/white:
	# each top colour sits far from the old cream. Labels stay white
	# on the deep colours (readable) — except WORLD TOUR, whose title
	# is GOLD on the dark glass (the reference's black+gold) — and
	# the white gloss edge is reduced so it cannot wash the colours out.
	var palette := {
		"Carrom": UiKit.TILE_GREEN, "Freestyle": UiKit.TILE_PURPLE,
		"Friends": UiKit.TILE_TEAL, "2v2": UiKit.TILE_RED,
		"WORLD TOUR": UiKit.TILE_WOOD,
		"SAME 2 PLAYER": UiKit.TILE_WOOD, "NEARBY": UiKit.TILE_WOOD,
	}
	var cream_top: Color = UiKit.TILE_CREAM["top"]
	for needle in palette.keys():
		var cbtn := _find_button(home, needle)
		var pair: Dictionary = palette[needle]
		if cbtn == null:
			_check("t8: %s button found for its colour check" % needle, false)
			continue
		var top: Color = cbtn.get("top_color")
		var bottom: Color = cbtn.get("bottom_color")
		_check("t8: %s top is its deep palette colour" % needle, top.is_equal_approx(pair["top"]), str(top))
		_check("t8: %s bottom is its deep palette colour" % needle, bottom.is_equal_approx(pair["bottom"]), str(bottom))
		_check("t8: %s is not cream (top far from the old cream)" % needle, _col_dist(top, cream_top) > 0.3, str(top))
		var want_label: Color = UiKit.GOLD if needle == "WORLD TOUR" else Color.WHITE
		_check("t8: %s label is %s on the deep colour" % [needle, "gold" if needle == "WORLD TOUR" else "white"], (cbtn.get("text_color") as Color).is_equal_approx(want_label), str(cbtn.get("text_color")))
		var border_sb = cbtn.get("_border_sb")
		if border_sb != null:
			# v10.4: the frame is the STRONG gold border (alpha 0.85),
			# not the old faint 0.18 white gloss — the user wants the
			# buttons popping. The check pins the gold frame itself.
			_check("t8: %s has the strong gold frame" % needle, (border_sb as StyleBoxFlat).border_color.a >= 0.8 and (border_sb as StyleBoxFlat).border_color.r > (border_sb as StyleBoxFlat).border_color.g and (border_sb as StyleBoxFlat).border_color.g > (border_sb as StyleBoxFlat).border_color.b, str((border_sb as StyleBoxFlat).border_color))
	# The palette itself: the second-row glass is dark, and the five
	# mode colours are five distinct hues (no two tiles alike).
	_check("t8: second-row glass tile is dark", (UiKit.TILE_WOOD["top"] as Color).get_luminance() < 0.45, str(UiKit.TILE_WOOD["top"]))
	var tops: Array = []
	for pair2 in [UiKit.TILE_GREEN, UiKit.TILE_PURPLE, UiKit.TILE_BLUE, UiKit.TILE_RED, UiKit.TILE_WOOD]:
		tops.append(pair2["top"])
	var distinct := true
	for i in range(tops.size()):
		for j in range(i + 1, tops.size()):
			if _col_dist(tops[i] as Color, tops[j] as Color) < 0.2:
				distinct = false
	_check("t8: the five mode colours are distinct", distinct)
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
	# ---- T9: home ambience (v8.5, user request) — the lantern flame
	# flickers, the side leaves sway, two ants walk the wood. All
	# code-drawn over the baked art, below the live UI, never eating
	# taps. Motion is measured over 2 s of ambient time, not frames
	# (headless frames run unthrottled, so a frame count says nothing
	# about elapsed game time).
	var ambient := _find_ambient(home)
	_check("t9: ambient layer present on the home", ambient != null)
	var art := _find_home_art(home)
	_check("t9: home art background present", art != null and art.texture != null and art.texture.resource_path == "res://art/bg_home_user.jpg", art.texture.resource_path if art != null and art.texture != null else "no art")
	if ambient != null:
		_check("t9: ambient never eats taps", ambient.mouse_filter == Control.MOUSE_FILTER_IGNORE)
		_check("t9: two ants", ambient.ant_count() == 2)
		_check("t9: four leaves", ambient.leaf_count() == 4)
		if art != null:
			var expected := HomeAmbient.FLAME_CENTER * Vector2(art.size.x / 720.0, art.size.y / 1280.0)
			_check("t9: flame sits on the painted lantern", ambient.flame_center().distance_to(expected) < 2.0, str(ambient.flame_center()))
		var p0: Array = ambient.ant_positions()
		var f0 := ambient.flame_flicker()
		var a0: Array = ambient.leaf_angles()
		var t0 := ambient.time()
		var guard := 0
		while ambient.time() - t0 < 2.0 and guard < 3000:
			await _frames(1)
			guard += 1
		var p1: Array = ambient.ant_positions()
		var f1 := ambient.flame_flicker()
		var a1: Array = ambient.leaf_angles()
		var moved := 0.0
		for i in range(p0.size()):
			moved = maxf(moved, absf((p1[i] as Vector2).x - (p0[i] as Vector2).x))
		_check("t9: ants walk (position changes over 2 s)", moved > 1.0, str(moved))
		var bounds: Vector2 = ambient.ant1_bounds()
		_check("t9: ant 1 stays in its patrol band", (p1[0] as Vector2).x >= bounds.x - 0.5 and (p1[0] as Vector2).x <= bounds.y + 0.5, str(p1[0]))
		_check("t9: flame flickers (flicker factor changes)", absf(f1 - f0) > 0.01, str(f1 - f0))
		var sway := 0.0
		for i in range(a0.size()):
			sway = maxf(sway, absf(float(a1[i]) - float(a0[i])))
		_check("t9: leaves sway (angle changes over 2 s)", sway > 0.01, str(sway))
	else:
		_check("t9: ambient layer found for its checks", false)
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
