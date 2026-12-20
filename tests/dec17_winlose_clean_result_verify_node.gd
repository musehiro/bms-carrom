extends Node
## Dec 17 (user, screenshot 6418): after winning/losing, ALL
## leftover match HUD must be gone from the result page — top
## profile/name/level bar of both players, points/stake/pot bar,
## YOUR TURN banner, white/black/red count row, striker slider +
## power bar, AIM ON, pause, POINTS line, chat/menu. Only the
## result design shows. Every variant: online, matchmaking bot,
## direct Bot, World Tour, practice/freestyle, didn't-join.
## Live play keeps the full HUD. A late _update_hud after the
## whistle must not bring anything back.
## xvfb-run godot --resolution 720x1640 --path . \
##   res://tests/dec17_winlose_clean_result_verify.tscn -- <outdir>
const SAVE_PATH := "user://bms_carrom_save.cfg"
var OUT := "/tmp/cleanresult"
var _pass := 0
var _fail := 0
var _saved_cfg := ""
var _had_save := false

func _check(nm: String, ok: bool, detail: String = "") -> void:
	if ok:
		_pass += 1
		print("PASS: ", nm)
	else:
		_fail += 1
		print("FAIL: ", nm, " ", detail)

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame

func _shot(nm: String) -> void:
	await _frames(40)
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + "/" + nm)
	print("SHOT: ", nm, " ", img.get_size())

## Every named match-HUD piece on the match screen.
func _hud_pieces(m: MatchScreen) -> Array:
	return [m._hud_root, m._opp_panel, m._turn_pill, m._turn_banner,
		m._point_legend, m._msg_pill, m._assist_chip, m._power_bar,
		m._striker_slider, m._control_row, m._ad_bar, m._aim_toggle,
		m._points_label, m._chat_button, m._menu_button]

func _hud_gone(m: MatchScreen) -> String:
	for c in _hud_pieces(m):
		if c != null and c.is_visible_in_tree():
			return "still visible: " + str(c.name)
	if m._striker_slider != null and not m._striker_slider.slider_disabled:
		return "slider not disabled"
	if m._aim_toggle != null and not m._aim_toggle.disabled:
		return "aim toggle not disabled"
	if m._chat_button != null and not m._chat_button.disabled:
		return "chat not disabled"
	if m._menu_button != null and not m._menu_button.disabled:
		return "menu not disabled"
	if m.board_view != null and (m.board_view.aim_visible \
			or m.board_view.your_turn):
		return "board aim/halo left on"
	return ""

func _hud_live(m: MatchScreen) -> bool:
	return m._hud_root != null and m._hud_root.visible \
		and m._opp_panel.is_visible_in_tree() \
		and m._turn_pill.is_visible_in_tree() \
		and m._striker_slider.is_visible_in_tree() \
		and m._control_row.is_visible_in_tree() \
		and m._aim_toggle.is_visible_in_tree() \
		and not m._aim_toggle.disabled \
		and m._chat_button.is_visible_in_tree() \
		and m._menu_button.is_visible_in_tree()

func _play(p_mode: String, opp: String, identity: Dictionary,
		winner: int, stake: int, practice: bool) -> MatchScreen:
	Save.player_name = "Buddhika"
	Save.coins = 500000
	Save.pending_pot = 0
	Save.pending_stake = 0
	Save.tutorial_seen = true
	var m := MatchScreen.new()
	m.setup(p_mode, 3, 0, opp, 25, null, 0, stake, stake, practice,
		p_mode == "online", "classic", identity)
	add_child(m)
	await _frames(15)
	_check("%s vs %s: full HUD live during play" % [p_mode, opp],
		_hud_live(m))
	m.rules_state["winner"] = winner
	m.rules_state["pocketed"] = [9, 3] if winner == 0 else [3, 9]
	m._my_coins_pocketed = 9 if winner == 0 else 3
	m._any_real_shot = true
	m._show_result()
	await _frames(10)
	var why := _hud_gone(m)
	_check("%s vs %s %s: no match HUD on result" % [p_mode, opp,
		"WIN" if winner == 0 else "LOSE"], why == "", why)
	# Late state snapshot after the whistle refreshes the HUD —
	# nothing may come back onto the result page.
	m._update_hud()
	await _frames(5)
	why = _hud_gone(m)
	_check("%s vs %s %s: HUD stays gone after late _update_hud" % [
		p_mode, opp, "WIN" if winner == 0 else "LOSE"], why == "", why)
	return m

func _flow(m: MatchScreen, won: bool, pot: int, entry: int) -> WinLoseFlow:
	var f := WinLoseFlow.new()
	f.won = won
	f.win_coins = pot
	f.coins_claimable = pot if won else 0
	f.bonus_base = pot
	f.win_gems = WinLoseFlow.gems_for_pot(pot) if won else 0
	f.chest_awarded = won
	f.entry_fee = entry
	f.player_name = Save.player_name
	f.opponent_name = m.opponent_name
	f.result_info = m.last_result_info
	add_child(f)
	f.show_banner()
	return f

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		OUT = args[0]
	DirAccess.make_dir_recursive_absolute(OUT)
	_had_save = FileAccess.file_exists(SAVE_PATH)
	if _had_save:
		_saved_cfg = FileAccess.get_file_as_string(SAVE_PATH)
	var BotId = preload("res://scripts/bot_identity.gd")
	var identity: Dictionary = BotId.make_with_index(3, 25, 1000)
	var bot_name := String(identity["name"])

	# --- online WIN + full-page screenshot ---
	var m := await _play("online", "RealPlayer", {}, 0, 5000, false)
	var f := _flow(m, true, 10000, 5000)
	await _frames(10)
	_check("online WIN window: HUD still gone under flow",
		_hud_gone(m) == "", _hud_gone(m))
	await _shot("win-online-clean.png")
	f.queue_free()
	m.queue_free()
	await _frames(5)

	# --- online LOSE + full-page screenshot ---
	m = await _play("online", "RealPlayer", {}, 1, 5000, false)
	f = _flow(m, false, 0, 5000)
	await _frames(10)
	_check("online LOSE window: HUD still gone under flow",
		_hud_gone(m) == "", _hud_gone(m))
	await _shot("lose-online-clean.png")
	f.queue_free()
	m.queue_free()
	await _frames(5)

	# --- matchmaking bot win + lose ---
	m = await _play("tour", bot_name, identity, 0, 5000, false)
	m.queue_free()
	await _frames(5)
	m = await _play("tour", bot_name, identity, 1, 5000, false)
	m.queue_free()
	await _frames(5)

	# --- direct Bot win + lose ---
	m = await _play("solo", "BOT", {}, 0, 0, false)
	m.queue_free()
	await _frames(5)
	m = await _play("solo", "BOT", {}, 1, 0, false)
	m.queue_free()
	await _frames(5)

	# --- World Tour win + lose ---
	m = await _play("tour", "Kasun (BOT)", {}, 0, 100, false)
	m.queue_free()
	await _frames(5)
	m = await _play("tour", "Kasun (BOT)", {}, 1, 100, false)
	m.queue_free()
	await _frames(5)

	# --- practice / freestyle win + lose ---
	m = await _play("solo", "BOT", {}, 0, 0, true)
	m.queue_free()
	await _frames(5)
	m = await _play("solo", "BOT", {}, 1, 0, true)
	m.queue_free()
	await _frames(5)

	# --- opponent didn't join (cancel screen) ---
	Save.player_name = "Buddhika"
	Save.coins = 500000
	Save.pending_stake = 0
	m = MatchScreen.new()
	m.setup("online", 3, 0, "RealPlayer", 25, null, 0, 5000, 5000,
		false, true, "classic", {})
	add_child(m)
	await _frames(15)
	_check("cancel: full HUD live before cancel", _hud_live(m))
	m._cancel_unstarted_match()
	await _frames(10)
	_check("cancel: no match HUD on didn't-join screen",
		_hud_gone(m) == "", _hud_gone(m))
	await _shot("cancel-clean.png")
	m.queue_free()
	await _frames(5)

	if _had_save:
		var fh := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		fh.store_string(_saved_cfg)
		fh.close()
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
