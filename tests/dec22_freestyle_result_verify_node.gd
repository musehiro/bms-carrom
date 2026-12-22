extends Node
## Dec 22 (user screenshot 6844, 12:46): Freestyle ended with 3
## pieces still on the board, opponent wins. Root cause: match.gd
## passes every pocketed kind INCLUDING "striker" to resolve_shot,
## and Freestyle counted pocketed_kinds.size() — every disc foul
## inflated the count by 1 while a real piece returned, so the
## count hit 19 with pieces remaining. Fix: striker never counts.
## Freestyle ends ONLY at board clear (19); most pieces/points
## (10 pts a piece) wins — pocketing the last piece with fewer
## pieces/points still loses. All modes checked.
## Result page (same screenshot): NO X, NO CONTINUE — only HOME,
## centred. HOME = two long ads back-to-back, then home.
## WATCH AD kept: two ads, reward once.
## xvfb-run godot --resolution 720x1640 --path . \
##   res://tests/dec22_freestyle_result_verify.tscn -- <outdir>
const SAVE_PATH := "user://bms_carrom_save.cfg"
var OUT := "/tmp/dec22freestyle"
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
	await _frames(45)
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + "/" + nm)
	print("SHOT: ", nm, " ", img.get_size())

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		OUT = args[0]
	DirAccess.make_dir_recursive_absolute(OUT)
	_had_save = FileAccess.file_exists(SAVE_PATH)
	if _had_save:
		_saved_cfg = FileAccess.get_file_as_string(SAVE_PATH)
	_run()

func _buttons(root: Node, out: Array) -> void:
	for n in root.get_children():
		if n is Button:
			out.append(n)
		_buttons(n, out)

func _run() -> void:
	# ---------- Freestyle striker-foul counting (the bug) ----------
	# Disc alone, pieces banked: exactly one returns (count -1).
	var st := CarromRules.fresh_state(0, 2, "freestyle")
	st["pocketed"] = [5, 4]
	CarromRules.resolve_shot(st, ["striker"], true)
	_check("freestyle disc alone: count 5->4, turn passes, not over",
		int(st["pocketed"][0]) == 4 and int(st["pocketed"][1]) == 4
		and int(st["turn"]) == 1 and not bool(st["over"]), str(st["pocketed"]))
	# Disc + piece together: the piece returns, net zero.
	st = CarromRules.fresh_state(0, 2, "freestyle")
	st["pocketed"] = [5, 4]
	CarromRules.resolve_shot(st, ["black", "striker"], true)
	_check("freestyle disc+piece: net zero, piece back, not over",
		int(st["pocketed"][0]) == 5 and not bool(st["over"]), str(st["pocketed"]))
	# Disc + queen together: net zero.
	st = CarromRules.fresh_state(0, 2, "freestyle")
	st["pocketed"] = [5, 4]
	CarromRules.resolve_shot(st, ["queen", "striker"], true)
	_check("freestyle disc+queen: net zero, not over",
		int(st["pocketed"][0]) == 5 and not bool(st["over"]), str(st["pocketed"]))
	# Disc alone, nothing banked: one due owed, count stays 0.
	st = CarromRules.fresh_state(0, 2, "freestyle")
	CarromRules.resolve_shot(st, ["striker"], true)
	_check("freestyle disc alone at 0: due owed, count 0",
		int(st["pocketed"][0]) == 0 and int(st["due"][0]) == 1, str(st["pocketed"]))
	# Screenshot replay: 16 pocketed, 3 on board, three disc fouls
	# across the match must NEVER end it — count only ever falls.
	st = CarromRules.fresh_state(0, 2, "freestyle")
	st["pocketed"] = [8, 8]
	for i in range(3):
		CarromRules.resolve_shot(st, ["striker"], true)
	_check("3 remaining + disc fouls: never over, count fell",
		not bool(st["over"]) and int(st["pocketed"][0]) + int(st["pocketed"][1]) == 13,
		str(st["pocketed"]))
	# Near-clear disc+piece: 18 pocketed, last piece + disc in =
	# piece returns, 18 still, play continues.
	st = CarromRules.fresh_state(0, 2, "freestyle")
	st["pocketed"] = [10, 8]
	CarromRules.resolve_shot(st, ["white", "striker"], true)
	_check("last piece + disc: no win, piece back (18/19)",
		not bool(st["over"]) and int(st["pocketed"][0]) == 10, str(st["pocketed"]))
	# Board clear only; most pieces/points wins. Last pocket with
	# fewer pieces (90 pts vs 100) loses.
	st = CarromRules.fresh_state(0, 2, "freestyle")
	st["pocketed"] = [8, 10]
	CarromRules.resolve_shot(st, ["white"], false)
	_check("clear, last pocket low points (90<100): higher points win",
		bool(st["over"]) and int(st["winner"]) == 1, str(st["pocketed"]))
	st = CarromRules.fresh_state(0, 2, "freestyle")
	st["pocketed"] = [10, 8]
	CarromRules.resolve_shot(st, ["queen"], false)
	_check("clear, most pieces wins (110>80)",
		bool(st["over"]) and int(st["winner"]) == 0, str(st["pocketed"]))
	# 4P freestyle disc foul: team count falls, never early-over.
	st = CarromRules.fresh_state(2, 4, "freestyle")
	st["pocketed"] = [9, 7]
	CarromRules.resolve_shot(st, ["striker"], true)
	_check("4p freestyle disc foul: team0 9->8, not over",
		int(st["pocketed"][0]) == 8 and not bool(st["over"]), str(st["pocketed"]))
	# ---------- Other modes unchanged ----------
	st = CarromRules.fresh_state(0, 2, "classic")
	st["pocketed"] = [5, 4]
	CarromRules.resolve_shot(st, ["white", "striker"], true)
	_check("classic disc+own: net zero (unchanged)",
		int(st["pocketed"][0]) == 5 and not bool(st["over"]), str(st["pocketed"]))
	st = CarromRules.fresh_state(0, 2, "discpool")
	st["pocketed"] = [2, 1]
	CarromRules.resolve_shot(st, ["white", "striker"], true)
	_check("discpool disc+own: net zero (unchanged)",
		int(st["pocketed"][0]) == 2 and not bool(st["over"]), str(st["pocketed"]))

	# ---------- Result page: HOME only ----------
	Save.player_name = "BMS"
	Save.coins = 500000
	for won in [false, true]:
		var tag := "win" if won else "lose"
		var f := WinLoseFlow.new()
		f.won = won
		f.win_coins = 2000 if won else 0
		f.coins_claimable = 2000 if won else 0
		f.bonus_base = 2000
		f.win_gems = 0
		f.chest_awarded = won
		f.entry_fee = 1000
		f.player_name = "BMS"
		f.opponent_name = "CHLOE27"
		f.result_info = ""
		add_child(f)
		f.show_banner()
		await _frames(10)
		var btns: Array = []
		_buttons(f, btns)
		var texts: Array = []
		var home: Button = null
		for b in btns:
			if String(b.text) != "":
				texts.append(String(b.text))
			if String(b.text) == "HOME":
				home = b
		_check(tag + ": no CONTINUE, no X button",
			not texts.has("CONTINUE") and not texts.has("✕"), str(texts))
		_check(tag + ": HOME present", home != null, str(texts))
		if home != null:
			var vp: Vector2 = get_viewport().get_visible_rect().size
			var cx := home.position.x + home.size.x * 0.5
			_check(tag + ": HOME centred + fully inside viewport",
				absf(cx - vp.x * 0.5) < 2.0 and home.position.x >= 0.0
				and home.position.x + home.size.x <= vp.x
				and home.position.y + home.size.y <= vp.y,
				"cx=%f vp=%s rect=%s" % [cx, str(vp), str(Rect2(home.position, home.size))])
		_check(tag + ": WATCH AD kept", f._ad_button != null)
		await _shot(tag + "-home-only.png")
		# HOME click -> exactly one "exit" ad request.
		var kinds: Array = []
		f.ad_requested.connect(func(k: String) -> void: kinds.append(k))
		if home != null:
			home.pressed.emit()
		await _frames(3)
		_check(tag + ": HOME emits exit once", kinds == ["exit"], str(kinds))
		f.queue_free()
		await _frames(5)

	# ---------- WATCH AD: reward once ----------
	var f2 := WinLoseFlow.new()
	f2.won = false
	f2.entry_fee = 1000
	f2.player_name = "BMS"
	f2.opponent_name = "CHLOE27"
	add_child(f2)
	f2.show_banner()
	await _frames(10)
	var before := int(Save.coins)
	var credited := f2.on_optional_ad_earned()
	var credited2 := f2.on_optional_ad_earned()
	_check("watch ad reward credited once (+100 on 1000 entry)",
		credited == 100 and credited2 == 0 and int(Save.coins) == before + 100,
		"%d %d coins %d->%d" % [credited, credited2, before, int(Save.coins)])
	f2.queue_free()
	await _frames(5)

	# ---------- HOME two long ads back-to-back ----------
	var started := [0]
	var closed := [0]
	Ads.interstitial_started.connect(func() -> void: started[0] += 1)
	Ads.interstitial_closed.connect(func() -> void: closed[0] += 1)
	Ads.show_interstitial_always(2)
	# Simulated forced interstitial = 3s a slot; two slots ~6s.
	var waited := 0.0
	while closed[0] == 0 and waited < 12.0:
		await get_tree().create_timer(0.25).timeout
		waited += 0.25
	_check("HOME exit: two long ads played, closed once after both",
		started[0] == 2 and closed[0] == 1,
		"started=%d closed=%d waited=%.2f" % [started[0], closed[0], waited])

	if _had_save:
		var fh := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		fh.store_string(_saved_cfg)
		fh.close()
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
