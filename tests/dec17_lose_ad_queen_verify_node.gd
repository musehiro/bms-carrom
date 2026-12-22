extends Node
## Dec 17 evening (user v13.0 phone faults): lose page waits 1 s,
## WATCH AD amount integrated into the button, ad click/X never
## stuck (guest refusal settles, watchdog, X unblocked), bot can
## never win on pieces alone without covering the red queen.
## xvfb-run godot --resolution 720x1640 --path . res://tests/dec17_lose_ad_queen_verify.tscn -- <outdir>
const SAVE_PATH := "user://bms_carrom_save.cfg"
var OUT := "/tmp/loseadqueen"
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
func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		OUT = args[0]
	DirAccess.make_dir_recursive_absolute(OUT)
	_had_save = FileAccess.file_exists(SAVE_PATH)
	if _had_save:
		_saved_cfg = FileAccess.get_file_as_string(SAVE_PATH)
	_run()

func _state(pocketed: Array, queen: String, owner: int, required: int, turn: int) -> Dictionary:
	var st := CarromRules.fresh_state(0, 2, "classic")
	st["pocketed"] = pocketed.duplicate()
	st["queen"] = queen
	st["queen_owner"] = owner
	st["queen_cover_required_team"] = required
	st["turn"] = turn
	return st

func _run() -> void:
	# --- Queen: bot (team 1, black) clears pieces, user covered red
	var st := _state([3, 8], "covered", 0, 1, 1)
	CarromRules.resolve_shot(st, ["black"], false)
	_check("queen: bot pieces-only (user covered) LOSES",
		bool(st["over"]) and int(st["winner"]) == 0
		and String(st["lose_reason"]) == "pieces_only_no_queen_cover", str(st))
	_check("queen: pieces-only board score lose-by-3",
		CarromRules.board_score(st, 0) == 3, str(CarromRules.board_score(st, 0)))
	# Bot covers red itself then clears -> wins
	st = _state([3, 8], "covered", 1, 1, 1)
	CarromRules.resolve_shot(st, ["black"], false)
	_check("queen: bot covered red + clears WINS",
		bool(st["over"]) and int(st["winner"]) == 1, str(st))
	# Bot clears with red still on board -> loses (already ICF)
	st = _state([3, 8], "board", -1, 1, 1)
	CarromRules.resolve_shot(st, ["black"], false)
	_check("queen: bot clears, red on board LOSES",
		bool(st["over"]) and int(st["winner"]) == 0
		and String(st["lose_reason"]) == "last_coin_queen_on_board", str(st))
	# Human/online (no requirement): clearing after opp covered wins (ICF)
	st = _state([8, 3], "covered", 1, -1, 0)
	CarromRules.resolve_shot(st, ["white"], false)
	_check("queen: human ICF clear-after-opp-cover still wins",
		bool(st["over"]) and int(st["winner"]) == 0, str(st))
	# User clearing pieces while bot covered red: user is not required team
	st = _state([8, 3], "covered", 1, 1, 0)
	CarromRules.resolve_shot(st, ["white"], false)
	_check("queen: requirement binds bot team only",
		bool(st["over"]) and int(st["winner"]) == 0, str(st))
	# AI guard: at 8 with user-covered red, bot must not aim at own last coin
	var pieces: Array = []
	for i in range(9):
		pieces.append({"kind": "black", "active": i == 0,
			"pos": Vector2(360, 300 + i * 10)})
	pieces.append({"kind": "queen", "active": true, "pos": Vector2(360, 360)})
	pieces.append({"kind": "white", "active": true, "pos": Vector2(300, 360)})
	var ai_state := _state([3, 8], "covered", 0, 1, 1)
	seed(7)
	var shot := CarromAI.choose_shot(pieces, "black", 2, ai_state, false, 1)
	_check("queen: AI last-coin guard holds vs user-covered red (soft nudge)",
		float(shot.get("power", 1.0)) <= 0.35, str(shot))

	# --- Dec 18: guest tap PLAYS the ad (simulated here), never a
	# sign-in refusal; it earns after completion.
	Save.account_gmail = ""
	var failed_reasons: Array = []
	var earned_reasons: Array = []
	var on_failed := func(r: String) -> void: failed_reasons.append(r)
	var on_earned := func(r: String, _s: bool) -> void: earned_reasons.append(r)
	Ads.rewarded_failed.connect(on_failed)
	Ads.rewarded_earned.connect(on_earned)
	Ads._last_rewarded_msec = 0
	Ads.show_rewarded("winlose_small")
	var waited := 0.0
	while earned_reasons.is_empty() and waited < 5.0:
		await get_tree().create_timer(0.1).timeout
		waited += 0.1
	Ads.rewarded_failed.disconnect(on_failed)
	Ads.rewarded_earned.disconnect(on_earned)
	_check("ad: guest ad plays and earns (no refusal)",
		earned_reasons == ["winlose_small"] and failed_reasons.is_empty(),
		str(earned_reasons) + str(failed_reasons))
	# Double-tap guard also settles
	failed_reasons.clear()
	Ads.rewarded_failed.connect(on_failed)
	Ads._last_rewarded_msec = Time.get_ticks_msec() # inside 1.5 s guard window
	Ads.show_rewarded("winlose_small")
	await _frames(5)
	Ads.rewarded_failed.disconnect(on_failed)
	_check("ad: double-tap guard emits failed deferred",
		failed_reasons == ["winlose_small"], str(failed_reasons))

	# --- Flow: stuck optional ad never kills X; failed restores button
	Save.coins = 500000
	var f := WinLoseFlow.new()
	f.won = false
	f.entry_fee = 100000
	f.player_name = "Buddhika"
	f.opponent_name = "BOT"
	f.result_info = "Mode: Practice  •  XP +0"
	add_child(f)
	await _frames(3)
	f.show_banner()
	await _frames(90)
	var lose_img := await _shot("lose.png")
	var r := Rect2i(f._ad_button.position - Vector2(14, 14),
		f._ad_button.size + Vector2(28, 28)).intersection(
		Rect2i(Vector2i.ZERO, lose_img.get_size()))
	lose_img.get_region(r).save_png(OUT + "/button-closeup-lose.png")
	print("SHOT: button-closeup-lose.png ", r.size)
	# Amount integrated: gradient shader face + emboldened font
	var amt: Label = null
	for n in f._ad_button.get_children():
		if n is Label and n.name == "WatchAdAmount":
			amt = n
	_check("amount: gradient gold face material", amt != null and amt.material is ShaderMaterial)
	var fv := amt.get_theme_font("font")
	_check("amount: chunky Baloo gold (Dec 18 v2 plaque)",
		fv != null and fv.resource_path.ends_with("Baloo2-Bold.ttf"),
		fv.resource_path if fv != null else "no font")
	_check("amount: exact +10,000 inside plaque", amt.text == "+10,000", amt.text)
	var kinds: Array = []
	f.ad_requested.connect(func(k: String) -> void: kinds.append(k))
	f._ad_button.pressed.emit()
	_check("flow: WATCH AD requests small once", kinds == ["small"] and f._ad_busy, str(kinds))
	# Simulate a real failure landing (Main's handler path)
	f.on_optional_ad_failed()
	_check("flow: failed ad restores button + honest label",
		not f._ad_busy and not f._ad_button.disabled
		and "no reward" in f._ad_label.text, f._ad_label.text)
	_check("flow: failed ad credits nothing", Save.coins == 500000, str(Save.coins))
	# Stuck busy (no start ever): HOME still exits via long-ad request
	f._ad_button.pressed.emit()
	_check("flow: retry requests again", kinds == ["small", "small"], str(kinds))
	f._exit_buttons[0].pressed.emit()
	_check("flow: HOME works while optional ad stuck busy",
		kinds == ["small", "small", "exit"] and f._exit_busy, str(kinds))
	f.exit_after_interstitial(true)
	f.queue_free()
	await _frames(3)

	# --- Lose delay: board holds ~1 s before result exits to flow
	var m = load("res://scripts/match.gd").new()
	add_child(m)
	await _frames(5)
	m.setup("solo", 0, 0, "BOT", 1, null, 0, 0, 0)
	await _frames(5)
	_check("queen: bot match stamps cover-required team",
		int(m.rules_state.get("queen_cover_required_team", -1)) == 1,
		str(m.rules_state.get("queen_cover_required_team", -9)))
	var exited: Array = []
	m.exit_to_home.connect(func() -> void: exited.append(Time.get_ticks_msec()))
	m.rules_state["winner"] = 1
	m.rules_state["over"] = true
	var t0 := Time.get_ticks_msec()
	m._show_result()
	await _frames(10)
	_check("lose delay: no result page in first frames", exited.is_empty(), str(exited))
	await get_tree().create_timer(1.35).timeout
	_check("lose delay: result after ~1 s hold",
		exited.size() == 1 and int(exited[0]) - t0 >= 950,
		"dt=%d" % (int(exited[0]) - t0 if exited.size() == 1 else -1))
	m.queue_free()
	await _frames(3)
	_restore()
	print("LOSE_AD_QUEEN_DONE pass=%d fail=%d" % [_pass, _fail])
	get_tree().quit(0 if _fail == 0 else 1)

func _restore() -> void:
	if _had_save:
		var fh := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		if fh:
			fh.store_string(_saved_cfg)
			fh.close()
	elif FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(SAVE_PATH)
