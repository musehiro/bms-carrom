extends Node
## Dec 17 (user, screenshot 6416): the in-match corner buttons
## (chat bottom-left, menu bottom-right) must NOT show on any
## Win/Lose result picture — every variant (online, matchmaking
## bot, direct Bot, World Tour, practice/freestyle, opponent
## didn't join). They stay during live play. No invisible tap
## targets: hidden + disabled + mouse_filter IGNORE, and an open
## quick-chat panel closes with the result.
## xvfb-run godot --resolution 720x1640 --path . \
##   res://tests/dec17_winlose_no_corner_buttons_verify.tscn -- <outdir>
const SAVE_PATH := "user://bms_carrom_save.cfg"
var OUT := "/tmp/nocorner"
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

func _buttons_gone(m: MatchScreen) -> bool:
	for b in [m._chat_button, m._menu_button]:
		if b == null or b.visible or not b.disabled \
				or b.mouse_filter != Control.MOUSE_FILTER_IGNORE \
				or b.is_visible_in_tree():
			return false
	return true

func _buttons_live(m: MatchScreen) -> bool:
	for b in [m._chat_button, m._menu_button]:
		if b == null or not b.visible or b.disabled \
				or b.mouse_filter == Control.MOUSE_FILTER_IGNORE:
			return false
	return true

## Build a match, check buttons live during play, force the
## result, check buttons gone. Returns the match.
func _play(p_mode: String, opp: String, identity: Dictionary,
		winner: int, stake: int, practice: bool,
		open_chat: bool = false) -> MatchScreen:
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
	_check("%s vs %s: chat+menu live during play" % [p_mode, opp],
		_buttons_live(m))
	if open_chat:
		m._on_chat_pressed()
		await _frames(5)
		_check("%s vs %s: quick-chat opens during play" % [p_mode, opp],
			m._quick_chat_is_open())
	m.rules_state["winner"] = winner
	m.rules_state["pocketed"] = [9, 3] if winner == 0 else [3, 9]
	m._my_coins_pocketed = 9 if winner == 0 else 3
	m._any_real_shot = true
	m._show_result()
	await _frames(10)
	_check("%s vs %s %s: chat+menu gone on result" % [p_mode, opp,
		"WIN" if winner == 0 else "LOSE"], _buttons_gone(m))
	if open_chat:
		_check("%s vs %s: quick-chat closed by result" % [p_mode, opp],
			not m._quick_chat_is_open() and not m._quick_chat.visible)
	return m

## Render the real Win/Lose window over the match, as Main does.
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

	# --- online WIN (chat panel open at the whistle) + screenshot ---
	var m := await _play("online", "RealPlayer", {}, 0, 5000, false, true)
	var f := _flow(m, true, 10000, 5000)
	await _frames(10)
	_check("online WIN window: buttons still gone under flow",
		_buttons_gone(m))
	await _shot("win-online-no-buttons.png")
	f.queue_free()
	m.queue_free()
	await _frames(5)

	# --- online LOSE + screenshot ---
	m = await _play("online", "RealPlayer", {}, 1, 5000, false)
	f = _flow(m, false, 0, 5000)
	await _frames(10)
	_check("online LOSE window: buttons still gone under flow",
		_buttons_gone(m))
	await _shot("lose-online-no-buttons.png")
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

	# --- opponent didn't join (cancel screen, no result) ---
	Save.player_name = "Buddhika"
	Save.coins = 500000
	Save.pending_stake = 0
	m = MatchScreen.new()
	m.setup("online", 3, 0, "RealPlayer", 25, null, 0, 5000, 5000,
		false, true, "classic", {})
	add_child(m)
	await _frames(15)
	_check("cancel: chat+menu live before cancel", _buttons_live(m))
	m._cancel_unstarted_match()
	await _frames(10)
	_check("cancel: chat+menu gone on didn't-join screen",
		_buttons_gone(m))
	m.queue_free()
	await _frames(5)

	if _had_save:
		var fh := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		fh.store_string(_saved_cfg)
		fh.close()
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
