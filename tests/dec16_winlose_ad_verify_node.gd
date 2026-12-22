extends Node
## Dec 16 night (user): Win/Lose ad flow. Win middle/WATCH AD =
## extra, Lose WATCH AD = small amount, credited once + button
## disabled, return to same window; X/HOME/CONTINUE always long
## interstitial first, exit only after it finishes, even after the
## optional ad. Old purple MATCH RESULT never appears after Bot.
## xvfb-run godot --resolution 720x1640 --path . res://tests/dec16_winlose_ad_verify.tscn -- <outdir>
const SAVE_PATH := "user://bms_carrom_save.cfg"
var OUT := "/tmp/winlosead"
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
func _shot(nm: String) -> Image:
	await _frames(30)
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + "/" + nm)
	print("SHOT: ", nm, " ", img.get_size())
	return img
func _find_text(root: Node, t: String) -> bool:
	for n in root.get_children():
		if n is Label and (n as Label).text.contains(t):
			return true
		if _find_text(n, t):
			return true
	return false
func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		OUT = args[0]
	DirAccess.make_dir_recursive_absolute(OUT)
	_had_save = FileAccess.file_exists(SAVE_PATH)
	if _had_save:
		_saved_cfg = FileAccess.get_file_as_string(SAVE_PATH)
	_run()
func _make(won: bool, pot: int, entry: int) -> WinLoseFlow:
	var f := WinLoseFlow.new()
	f.won = won
	f.win_coins = pot
	f.coins_claimable = pot if won else 0
	f.bonus_base = pot
	f.win_gems = WinLoseFlow.gems_for_pot(pot) if won else 0
	f.chest_awarded = won
	f.entry_fee = entry
	f.player_name = "Buddhika"
	f.opponent_name = "BOT (HARD)"
	f.result_info = "XP +175  •  Board score 5"
	add_child(f)
	return f
func _run() -> void:
	# Pure amounts
	_check("win extra = +100% pot", WinLoseFlow.optional_ad_amount(true, 60000, 30000, 20000) == [60000, false])
	_check("practice win extra = ladder", WinLoseFlow.optional_ad_amount(true, 0, 0, 20000) == [20000, true])
	_check("lose small = 10% entry", WinLoseFlow.optional_ad_amount(false, 0, 30000, 20000) == [3000, false])
	_check("no-stake lose small = ladder", WinLoseFlow.optional_ad_amount(false, 0, 0, 20000) == [20000, true])
	# Stars asset: no white leftovers (near-white opaque px ~0)
	var simg := Image.load_from_file("res://art/win_user/stars.png")
	# White LEFTOVERS sit at the cut edge (next to transparency);
	# the stars' own interior sparkles are part of his design.
	var white_px := 0
	for y in range(2, simg.get_height() - 2):
		for x in range(2, simg.get_width() - 2):
			var c := simg.get_pixel(x, y)
			if c.a > 0.9 and c.r > 0.96 and c.g > 0.94 and c.b > 0.88:
				if simg.get_pixel(x - 2, y).a < 0.1 or simg.get_pixel(x + 2, y).a < 0.1 or simg.get_pixel(x, y - 2).a < 0.1 or simg.get_pixel(x, y + 2).a < 0.1:
					white_px += 1
	_check("clean stars: no white leftovers at cut edge", white_px < 40, "white_px=%d" % white_px)
	var aimg := Image.load_from_file("res://art/win_user/watch_ad.png")
	_check("watch ad cutout: transparent corners", aimg.get_pixel(2, 2).a < 0.05 and aimg.get_pixel(aimg.get_width() - 3, 2).a < 0.05)
	# WIN watch path
	Save.coins = 500000
	Save.gems = 10
	Save.pending_pot = 60000
	var kinds: Array = []
	var finished: Array = []
	var f := _make(true, 60000, 30000)
	f.ad_requested.connect(func(k: String) -> void: kinds.append(k))
	f.finished.connect(func(w: bool, c: int) -> void: finished.append([w, c]))
	await _frames(3)
	f.show_banner()
	await _frames(90)
	var win_img := await _shot("win.png")
	_check("win: WATCH AD button present + enabled", f._ad_button != null and not f._ad_button.disabled)
	_check("win: no X, HOME only (Dec 22)", f._x_button == null and f._exit_buttons.size() == 1)
	_check("win: extra amount frozen 60000", f._ad_amount == 60000, str(f._ad_amount))
	# ad button close-up + stars close-up from the live render
	if f._ad_button != null:
		var r := Rect2i(f._ad_button.position - Vector2(10, 10), f._ad_button.size + Vector2(20, 20))
		win_img.get_region(r).save_png(OUT + "/ad-button-closeup.png")
	win_img.get_region(Rect2i(40, 30, 640, 340)).save_png(OUT + "/stars-closeup.png")
	f._ped_buttons[0].pressed.emit() # claim winning amount
	_check("win: winning amount credited", Save.coins == 560000, str(Save.coins))
	f._ped_buttons[1].pressed.emit() # v14.13: middle gems pedestal claims gems, never an ad
	f._ped_buttons[1].pressed.emit() # double-tap guard
	_check("win: middle tap claims gems, no ad (v14.13)", kinds == [], str(kinds))
	f._ad_button.pressed.emit()
	f.on_optional_ad_started() # ad really on screen now
	f._exit_buttons[0].pressed.emit() # HOME during a PLAYING ad must not exit
	# Dec 17: X blocked only while an ad is really playing; a
	# stuck-busy request (nothing started) must never kill X.
	_check("win: HOME blocked during playing optional ad", kinds == ["extra"] and finished.is_empty())
	var paid := f.on_optional_ad_earned()
	_check("win: extra credited exactly once", paid == 60000 and Save.coins == 620000 and f.on_optional_ad_earned() == 0 and Save.coins == 620000)
	_check("win: ad button disabled after credit", f._ad_button.disabled)
	await _shot("win-after-ad.png")
	f._exit_buttons[0].pressed.emit()
	f._exit_buttons[0].pressed.emit()
	_check("win: HOME after ad still two ads first", kinds == ["extra", "exit"] and finished.is_empty(), str(kinds))
	f.exit_after_interstitial()
	f.exit_after_interstitial()
	_check("win: exit only after interstitial, once", finished.size() == 1 and finished[0][0] == true, str(finished))
	f.queue_free()
	await _frames(3)
	# WIN no-watch X path
	Save.coins = 500000
	Save.pending_pot = 200
	kinds = []
	finished = []
	var f2 := _make(true, 200, 100)
	f2.ad_requested.connect(func(k: String) -> void: kinds.append(k))
	f2.finished.connect(func(w: bool, c: int) -> void: finished.append([w, c]))
	await _frames(3)
	f2.show_banner()
	await _frames(10)
	f2._exit_buttons[0].pressed.emit()
	_check("win no-watch: HOME ads first, no free close", kinds == ["exit"] and finished.is_empty())
	_check("win no-watch: unclaimed pot claimed on exit path", Save.coins == 500200, str(Save.coins))
	f2.exit_after_interstitial(true) # ad failed: must not trap
	_check("win no-watch: ad fail still exits", finished.size() == 1)
	f2.queue_free()
	await _frames(3)
	# LOSE watch path (fail then retry then credit)
	Save.coins = 500000
	kinds = []
	finished = []
	var f3 := _make(false, 0, 30000)
	f3.ad_requested.connect(func(k: String) -> void: kinds.append(k))
	f3.finished.connect(func(w: bool, c: int) -> void: finished.append([w, c]))
	await _frames(3)
	f3.show_banner()
	await _frames(90)
	await _shot("lose.png")
	_check("lose: small amount frozen 3000, no winning amount", f3._ad_amount == 3000 and f3.win_coins == 0)
	f3._ad_button.pressed.emit()
	f3._ad_button.pressed.emit()
	_check("lose: WATCH AD requests small ad once", kinds == ["small"], str(kinds))
	f3.on_optional_ad_failed()
	_check("lose: ad fail = no credit, button live again", Save.coins == 500000 and not f3._ad_button.disabled)
	f3._ad_button.pressed.emit()
	var paid3 := f3.on_optional_ad_earned()
	_check("lose: small credited exactly once, same window", paid3 == 3000 and Save.coins == 503000 and f3.on_optional_ad_earned() == 0)
	_check("lose: ad button disabled after credit", f3._ad_button.disabled)
	await _shot("lose-after-ad.png")
	f3._exit_buttons[0].pressed.emit()
	_check("lose: HOME after ad still two ads first", kinds == ["small", "small", "exit"] and finished.is_empty(), str(kinds))
	f3.exit_after_interstitial()
	_check("lose: exit only after interstitial", finished.size() == 1 and finished[0][0] == false)
	f3.queue_free()
	await _frames(3)
	# LOSE no-watch HOME path
	kinds = []
	finished = []
	var f4 := _make(false, 0, 100)
	f4.ad_requested.connect(func(k: String) -> void: kinds.append(k))
	f4.finished.connect(func(w: bool, c: int) -> void: finished.append([w, c]))
	await _frames(3)
	f4.show_banner()
	await _frames(10)
	f4._banner_home()
	_check("lose no-watch: HOME interstitial first", kinds == ["exit"] and finished.is_empty())
	f4.exit_after_interstitial()
	_check("lose no-watch: exits after interstitial", finished.size() == 1)
	f4.queue_free()
	await _frames(3)
	# POST-BOT: result routes straight out, purple window never built
	var ms := MatchScreen.new()
	ms.setup("solo", 1, 0, "BOT (HARD)", 2, null, 0, 0, 0, false, false, "classic")
	add_child(ms)
	await _frames(5)
	var exited := [false]
	ms.exit_to_home.connect(func() -> void: exited[0] = true)
	ms.rules_state["winner"] = 0
	ms.rules_state["pocketed"] = [9, 0]
	ms._my_coins_pocketed = 9
	ms._any_real_shot = true
	ms._show_result()
	await _frames(5)
	_check("post-Bot: routes straight to Win/Lose flow", exited[0] and ms.last_result_won)
	_check("post-Bot: no purple MATCH RESULT anywhere", not _find_text(ms, "MATCH RESULT"))
	_check("post-Bot: result info carried over", ms.last_result_info.contains("XP"), ms.last_result_info)
	ms.queue_free()
	await _frames(3)
	# post-Bot Win window as the player sees it
	var f5 := _make(true, 0, 0)
	f5.result_info = "XP +175  •  Board score 5"
	await _frames(3)
	f5.show_banner()
	await _frames(90)
	await _shot("post-bot-win.png")
	f5.queue_free()
	_restore()
	print("WINLOSE_AD_DONE pass=%d fail=%d" % [_pass, _fail])
	get_tree().quit(0 if _fail == 0 else 1)
func _restore() -> void:
	if _had_save:
		var fh := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		if fh:
			fh.store_string(_saved_cfg)
			fh.close()
	elif FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(SAVE_PATH)
