extends Node

## Popup-flow test: drives the REAL Main scene and taps through the
## home flows with REAL touch events (Input.parse_input_event, the
## same path a phone uses).
## v12 flow (2026-11-30 home redesign, user): the PLAY button step is
## GONE — the home's five big mode buttons go straight into their
## flows (Carrom = 2P auto-connect, Freestyle = bot, Friends = invite
## box, 2v2 = 4P auto-connect, Arena = World Tour). The three-button
## Play menu still exists via Main._open_mode_choice (VS-back
## fallback) with PLAY WITH A BOT, 2 PLAYERS — 1 VS 1, 4 PLAYERS —
## DOUBLES and SEARCH FRIEND. The old SOLO / ONLINE tiles and the
## home stake-picker entry are gone; the stake-picker lobby still
## lives behind Main._show_online_stake (legacy path, L3).
## Verifies:
##   F1: the home shows the five mode buttons; the legacy Play menu
##      still opens (BOT + 2 PLAYERS + 4 PLAYERS + SEARCH FRIEND)
##   F1b: real tap on BACK returns to the home screen
##   F2: real tap on PLAY WITH A BOT shows the loading screen (no difficulty popup)
##   F3: after the loading screen a solo match starts vs a random bot
##   F4: real tap on the home Carrom button opens the stake picker
##      first (v8.5 fault 5), then 100 + FIND OPPONENT starts the VS
##      pairing screen at stake 100 with NO bot fallback after 12 s;
##      the VS back arrow cancels back to the home screen
##   F5: real tap on the home 2v2 button opens the stake picker
##      first, then 100 + FIND OPPONENT starts the 4p VS screen
##      (2 cards per side), and the back arrow leaves the search
##   L3: the stake-picker lobby (legacy path) still opens the stake
##      picker and the 2P/4P choice.
## Diagnostics: prints button rects, mouse_filters, the control under the
## touch point (gui_get_hovered_control), and the popup subtree.
## Run headless: godot --headless --path . res://tests/popup_flow_test.tscn
## Exit 0 = all pass, 1 = any fail.

var _passed := 0
var _failed := 0
var _main = null
var _done := false
var _wait := 0.0
var _input_scale := 1.0

func _ready() -> void:
	_input_scale = get_viewport().get_visible_rect().size.x / maxf(1.0, float(get_viewport().size.x))
	print("INFO: input scale factor=", _input_scale)
	# v8.2: Main opens the auth screen without an account — seed a
	# test account so the test reaches the home screen. Clear any
	# session tokens an earlier suite left (or the v8.2 launch takes
	# the restore path -> auth screen), and stub an identity + claimed
	# name so the online entries in F4/F5/L3 pass the v8.2 name gate
	# (the gate itself is covered by name_sheet_test / entry_flow_test).
	Save.account_gmail = "test.player@gmail.com"
	Save.account_id = "test-account-id"
	Save.account_verified = true
	Save.player_name = "Test Player"
	Save.coins = 10000
	Save.session_access_token = ""
	Save.session_refresh_token = ""
	Save.session_saved_at = 0
	Supabase.user_id = "popup-flow-test-uid"
	Save.save()
	var main_scene: PackedScene = load("res://scenes/main.tscn")
	_main = main_scene.instantiate()
	add_child(_main)
	_run()

func _process(delta: float) -> void:
	if _done:
		return
	_wait += delta
	if _wait > 90.0:
		print("[PopupFlowTest] TIMEOUT")
		_done = true
		get_tree().quit(1)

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

func _ev(pos: Vector2) -> Vector2:
	return pos / _input_scale

func _tap(pos: Vector2) -> void:
	var p := InputEventScreenTouch.new()
	p.position = _ev(pos)
	p.pressed = true
	p.index = 0
	Input.parse_input_event(p)
	await _frames(2)
	var r := InputEventScreenTouch.new()
	r.position = _ev(pos)
	r.pressed = false
	r.index = 0
	Input.parse_input_event(r)
	await _frames(3)

func _find_button(root: Node, prefix: String) -> Button:
	for n in root.get_children():
		if n is Button and String((n as Button).text).begins_with(prefix):
			return n
		var found := _find_button(n, prefix)
		if found:
			return found
	return null

func _find_all_buttons(root: Node, prefix: String, out: Array) -> void:
	for n in root.get_children():
		if n is Button and String((n as Button).text).begins_with(prefix):
			out.append(n)
		_find_all_buttons(n, prefix, out)

func _hover_at(pos: Vector2) -> void:
	var m := InputEventMouseMotion.new()
	m.position = _ev(pos)
	Input.parse_input_event(m)
	await _frames(2)
	var h := get_viewport().gui_get_hovered_control()
	if h:
		print("INFO: hover at ", pos, " -> ", h, " class=", h.get_class(), " rect=", (h as Control).get_global_rect(), " mouse_filter=", (h as Control).mouse_filter)
	else:
		print("INFO: hover at ", pos, " -> null")

func _dump(node: Node, indent: String) -> void:
	if node is Control:
		var c := node as Control
		print(indent, c.name, " [", c.get_class(), "] rect=", c.get_global_rect(), " mf=", c.mouse_filter, " vis=", c.visible)
	else:
		print(indent, node.name, " [", node.get_class(), "]")
	for ch in node.get_children():
		_dump(ch, indent + "  ")

func _center(b: Button) -> Vector2:
	return (b as Control).get_global_rect().get_center()

## Main's loading screen fills over a 1.5 s minimum pace + 0.15 s hold
## before _show_home() — a fixed frame count is NOT enough in headless
## (frames run far faster than wall time), so poll on the wall clock.
## Baseline note: with only `await _frames(5)` this test died at the
## "home shown" check (0 passed, 1 failed) on pristine d362806.
func _wait_for_home() -> Control:
	var deadline := Time.get_ticks_msec() + 6000
	while _main._home == null and Time.get_ticks_msec() < deadline:
		await _frames(5)
	return _main._home

func _run() -> void:
	var home = await _wait_for_home()
	_check("home shown", home != null)
	if home == null:
		_finish()
		return
	# --- F1: the home shows the five mode buttons; the legacy Play
	# menu still opens (direct call — it is the VS-back fallback now,
	# no PLAY button leads to it any more) ---
	for mode_id in ["Carrom", "Freestyle", "Friends", "2v2", "WORLD TOUR"]:
		_check("F1: home mode button %s exists" % mode_id, _find_button(home, mode_id) != null)
	_main._open_mode_choice()
	await _frames(3)
	# v11: the menu names its three big buttons (BotButton /
	# TwoPlayersButton / FourPlayersButton) — use them directly
	# instead of label prefixes.
	var bot_btn: Button = _main._mode.bot_button if _main._mode != null else null
	var two_btn: Button = _main._mode.two_players_button if _main._mode != null else null
	var four_btn: Button = _main._mode.four_players_button if _main._mode != null else null
	var search_btn: Button = _main._mode.search_friend_button if _main._mode != null else null
	print("INFO: after _open_mode_choice: bot=", bot_btn, " two_players=", two_btn, " four_players=", four_btn, " search_friend=", search_btn, " mode_screen=", _main._mode, " searching_active=", _main._searching_active)
	_check("F1: menu has PLAY WITH A BOT", bot_btn != null)
	_check("F1: menu has 2 PLAYERS — 1 VS 1", two_btn != null)
	_check("F1: menu has 4 PLAYERS — DOUBLES", four_btn != null)
	_check("F1: menu has SEARCH FRIEND", search_btn != null)
	if bot_btn == null:
		print("INFO: main subtree after _open_mode_choice:")
		_dump(_main, "")
		_finish()
		return
	print("INFO: BOT rect=", bot_btn.get_global_rect(), " mf=", bot_btn.mouse_filter)
	print("INFO: 2P rect=", two_btn.get_global_rect(), " mf=", two_btn.mouse_filter)
	print("INFO: mode screen subtree:")
	_dump(bot_btn.get_parent().get_parent(), "")
	# What control does the viewport think is under the BOT button?
	await _hover_at(_center(bot_btn))
	# --- F1b: real tap on BACK returns to the home screen ---
	var back_btn := _find_button(_main, "←")
	_check("F1b: mode screen has BACK", back_btn != null)
	if back_btn != null:
		await _tap(_center(back_btn))
		_check("F1b: BACK returns to home", _main._home != null and _main._mode == null)
		home = _main._home
		await _frames(3)
		_main._open_mode_choice()
		await _frames(3)
		bot_btn = _main._mode.bot_button if _main._mode != null else null
		two_btn = _main._mode.two_players_button if _main._mode != null else null
		_check("F1b: menu reopens", bot_btn != null and two_btn != null)
		if bot_btn == null:
			_finish()
			return
	# --- F2 (v10, v11): real tap on PLAY WITH A BOT shows the loading
	# screen — NO difficulty popup, no bot choice. Straight to the board. ---
	await _tap(_center(bot_btn))
	var easy_btn := _find_button(_main, "EASY")
	var med_btn := _find_button(_main, "MEDIUM")
	print("INFO: after BOT tap: loading=", _main._loading, " easy=", easy_btn, " medium=", med_btn, " mode screen still there=", _main._mode != null)
	_check("F2: PLAY WITH A BOT shows the loading screen", _main._loading != null and is_instance_valid(_main._loading) and _main._loading.visible)
	_check("F2: no difficulty popup (EASY gone)", easy_btn == null)
	_check("F2: no difficulty popup (MEDIUM gone)", med_btn == null)
	if _main._loading == null:
		print("INFO: main subtree after SOLO tap:")
		_dump(_main, "")
		_finish()
		return
	# --- F3 (v10): after the loading screen a solo match starts ---
	# The loading bar pace is 1.5 s of WALL time — poll on the wall
	# clock, not a fixed frame count (headless frames run far faster
	# than wall time, so 120 frames can elapse before the bar fills).
	var f3_deadline := Time.get_ticks_msec() + 5000
	while _main._match == null and Time.get_ticks_msec() < f3_deadline:
		await _frames(3)
	print("INFO: after loading: match=", _main._match)
	_check("F3: loading finishes and a solo match starts", _main._match != null)
	if _main._match != null:
		_check("F3: solo match is free (no stake)", _main._match.your_stake == 0 and _main._match.mode == "solo")
	# --- F4 (v12 + v8.5 fault 5): the home Carrom button opens the
	# stake picker FIRST — choose 100, FIND OPPONENT, and the VS
	# pairing screen opens at stake 100 (the FINDING OPPONENT popup
	# + 12 s BOT fallback are gone) ---
	_main._show_home()
	await _frames(5)
	home = _main._home
	var carrom_btn := _find_button(home, "Carrom")
	_check("F4: home Carrom button exists", carrom_btn != null)
	if carrom_btn == null:
		_finish()
		return
	Net.queue_failed.disconnect(_main._on_queue_failed)
	await _tap(_center(carrom_btn))
	var picker_btn := _find_button(_main, "100")
	print("INFO: after Carrom tap: vs=", _main._vs, " active=", _main._vs_active, " stake=", _main._search_stake, " picker100=", picker_btn)
	_check("F4: Carrom opens the stake picker (100 quick button)", picker_btn != null)
	if picker_btn != null:
		await _tap(_center(picker_btn))
		var find_btn := _find_button(_main, "FIND OPPONENT")
		_check("F4: stake picker has FIND OPPONENT", find_btn != null)
		if find_btn != null:
			await _tap(_center(find_btn))
	_check("F4: Carrom starts the VS pairing screen", _main._vs != null and _main._vs_active)
	_check("F4: search stake is 100", _main._search_stake == 100)
	if _main._vs != null:
		_main._search_elapsed = 11.9
		await _frames(30)
		var bot_visible: bool = _main._search_bot_button != null and is_instance_valid(_main._search_bot_button) and _main._search_bot_button.visible
		print("INFO: bot fallback visible after 12 s: ", bot_visible)
		_check("F4: NO bot fallback after 12 s", not bot_visible)
		_check("F4: VS screen still searching after 12 s", _main._vs.state_name() == "searching")
		# Tap the VS back arrow -> cancel returns to the home screen
		# (the search started from home, not from the mode menu).
		var vs_back: Button = _main._vs._back_button
		_check("F4: VS screen has a back arrow", vs_back != null and vs_back.visible)
		if vs_back != null:
			await _tap(_center(vs_back))
			print("INFO: after VS back tap: vs=", _main._vs, " home=", _main._home)
			_check("F4: VS back arrow cancels the search", _main._vs == null and not _main._searching_active)
			_check("F4: VS back arrow returns to home", _main._home != null)
	# --- F5 (v12 + v8.5 fault 5): the home 2v2 button opens the stake
	# picker FIRST — choose 100, FIND OPPONENT, and the 4p VS screen
	# opens (2 cards per side); the back arrow leaves it ---
	_main._show_home()
	await _frames(5)
	home = _main._home
	var doubles_btn := _find_button(home, "2v2")
	_check("F5: home 2v2 button exists", doubles_btn != null)
	if doubles_btn == null:
		_finish()
		return
	if Net.queue_failed.is_connected(_main._on_queue_failed):
		Net.queue_failed.disconnect(_main._on_queue_failed)
	await _tap(_center(doubles_btn))
	print("INFO: after 4 PLAYERS tap: vs=", _main._vs, " active=", _main._vs_active, " stake=", _main._search_stake)
	var picker_btn5 := _find_button(_main, "100")
	_check("F5: 4 PLAYERS opens the stake picker (100 quick button)", picker_btn5 != null)
	if picker_btn5 != null:
		await _tap(_center(picker_btn5))
		var find_btn5 := _find_button(_main, "FIND OPPONENT")
		if find_btn5 != null:
			await _tap(_center(find_btn5))
	_check("F5: 4 PLAYERS starts the VS pairing screen", _main._vs != null and _main._vs_active)
	_check("F5: search stake is 100", _main._search_stake == 100)
	_check("F5: 4p VS screen has two cards per side",
		_main._vs != null and _main._vs.my_team_names().size() == 2 and _main._vs.opponent_names().size() == 2)
	var vs_back5: Button = _main._vs._back_button if _main._vs != null else null
	_check("F5: VS screen has a back arrow", vs_back5 != null)
	if vs_back5 != null:
		await _tap(_center(vs_back5))
		_check("F5: VS back arrow closes the search", _main._vs == null and not _main._searching_active)
	# --- L3: the stake-picker lobby (legacy path, no home entry any
	# more — the home buttons ARE the 2P/4P choice now): open it
	# directly, pick a stake, FIND OPPONENT, choose 2 PLAYERS ---
	_main._show_online_stake()
	await _frames(3)
	var quick100b := _find_button(_main, "100")
	_check("L3: stake picker opens (100)", quick100b != null)
	if quick100b != null:
		await _tap(_center(quick100b))
		var find_btn2 := _find_button(_main, "FIND OPPONENT")
		_check("L3: stake picker has FIND OPPONENT", find_btn2 != null)
		if find_btn2 != null:
			await _tap(_center(find_btn2))
			var two_btn2 := _find_button(_main, "2 PLAYERS")
			var four_btn2 := _find_button(_main, "4 PLAYERS")
			_check("L3: lobby offers the 2P/4P choice", two_btn2 != null and four_btn2 != null)
			if two_btn2 != null:
				await _tap(_center(two_btn2))
				_check("L3: 2 PLAYERS from the lobby starts the VS pairing screen", _main._vs != null and _main._vs_active)
				_check("L3: search stake is 100", _main._search_stake == 100)
	_finish()

func _finish() -> void:
	_done = true
	print("=== popup flow test: %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
