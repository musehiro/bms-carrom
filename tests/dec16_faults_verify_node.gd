extends Node
## Dec 16 morning faults verify + screenshots (720x1640 xvfb).
const OUT_DIR := "/home/hatch/workspace/carrom-prep/dec16-faults/shots"
var _pass := 0
var _fail := 0
func _check(n: String, ok: bool, d: String = "") -> void:
	if ok:
		_pass += 1
		print("DEC16 PASS: ", n, " ", d)
	else:
		_fail += 1
		print("DEC16 FAIL: ", n, " ", d)
func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame
func _shot(n: String) -> void:
	await _frames(60)
	var img := get_viewport().get_texture().get_image()
	print("SHOT: %s err=%d" % [n, img.save_png(OUT_DIR + "/" + n)])
func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	Save.player_name = "Bm"
	Save.coins = 18400
	Save.xp = 1200
	_run()
func _run() -> void:
	# Purple audit: ribbon is red, not purple.
	_check("ribbon not purple", UiKit.RIBBON_TOP.r > UiKit.RIBBON_TOP.b and UiKit.RIBBON_TOP.b < 0.3, str(UiKit.RIBBON_TOP))
	_check("tile not purple", UiKit.TILE_PURPLE["top"].r > UiKit.TILE_PURPLE["top"].b)
	# Refund cycle: every 10..100 shows, no 90<->100 oscillation.
	var flow := WinLoseFlow.new()
	flow.won = false
	flow.entry_fee = 15000
	flow.player_name = "Bm"
	flow.opponent_name = "BOT"
	add_child(flow)
	await _frames(3)
	flow.show_coin_rewards()
	var seen := {}
	for i in range(40):
		flow._t = 1.0
		flow._process(0.2)
		seen[flow._pct] = true
	_check("refund all 10-100", seen.size() == 10, str(seen.keys()))
	await _shot("01-refund.png")
	# X path: ad requested (close), no bonus frozen, and the flow
	# CLOSES right after that ad (Dec 16 audit — no chest detour).
	var kinds: Array = []
	flow.ad_requested.connect(func(k: String) -> void: kinds.append(k))
	flow._bonus_amount = -1
	var finished := [false]
	flow.finished.connect(func(_w, _c) -> void: finished[0] = true)
	flow.show_ads_break("close")
	_check("X shows ad first", kinds == ["close"] and flow._bonus_amount == -1, str(kinds))
	flow.ad_finished()
	_check("X closes after ad, old Winner removed", finished[0])
	flow.show_chest()
	await _shot("02-support-chest.png")
	flow.queue_free()
	await _frames(5)
	# YOU LOST window (red banner + his gold/red buttons).
	var pop: Dictionary = UiKit.popup_window("YOU LOST", Vector2(560, 420))
	add_child(pop["dim"])
	var box: VBoxContainer = pop["box"]
	var lost_body := UiKit.body_label("Your stake 15,000\nXP: +100\nBoard score: 7", 24)
	lost_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(lost_body)
	var again := UiKit.gold_button("FIND REMATCH", 28)
	again.custom_minimum_size = Vector2(420, 96)
	again.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(again)
	var home := UiKit.dark_button("HOME", 26)
	home.custom_minimum_size = Vector2(420, 96)
	home.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(home)
	await _shot("03-you-lost.png")
	pop["dim"].queue_free()
	await _frames(5)
	# HowTo board visible.
	var host := Control.new()
	UiKit.full_rect(host)
	add_child(host)
	var how := HowToScreen.show_on(host)
	await _shot("04-howto.png")
	host.queue_free()
	await _frames(5)
	# Striker modal honest %.
	var eq := EquipmentDec12.new()
	add_child(eq)
	await _frames(10)
	eq._striker_modal(ShopData.striker20(0))
	eq._striker_modal(ShopData.striker20(1)) # guard: must not stack
	await _shot("05-striker.png")
	var labels: Array = []
	_collect_labels(eq, labels)
	_check("striker % labels", "84%" in labels and "57%" in labels and "25s" in labels and "64%" in labels, str(labels))
	eq.queue_free()
	await _frames(5)
	# VS searching: fast switch, ad slot bottom, footer above ad centred.
	var vs := VsPairingScreen.new()
	vs.setup_search("Bm", 2, 2, 1, "classic")
	add_child(vs)
	await _frames(10)
	_check("vs fast switch", VsPairingScreen.SLOT_SCROLL_S <= 0.2, str(VsPairingScreen.SLOT_SCROLL_S))
	var vp := get_viewport().get_visible_rect().size
	_check("vs ad at bottom", vs._ad_slot.position.y > vp.y * 0.7, str(vs._ad_slot.position))
	_check("vs footer above ad centred", vs._bottom_label.position.y + vs._bottom_label.size.y <= vs._ad_slot.position.y + 2.0 and absf(vs._bottom_label.position.x + vs._bottom_label.size.x * 0.5 - vp.x * 0.5) < 2.0, str(vs._bottom_label.position))
	# Dec 16 audit: BMS CARROM centred inside the board strip banner
	# frame — label centre well above the strip's bottom edge.
	var strip_bottom: float = vs._board_strip.position.y + vs._board_strip.size.y
	var label_centre: float = vs._bottom_label.position.y + vs._bottom_label.size.y * 0.5
	_check("vs footer inside banner", label_centre < strip_bottom - 20.0 and label_centre > strip_bottom - 90.0, "centre=%f strip_bottom=%f" % [label_centre, strip_bottom])
	# Striker % honest for ALL 20 (bar max = best striker's stat).
	var all_ok := true
	for i in range(20):
		var st: Dictionary = ShopData.striker20(i)
		if int(st["force"]) > 119 or int(st["aim"]) > 176 or int(st["spin"]) > 157 or int(st["time"]) > 29:
			all_ok = false
	var best: Dictionary = ShopData.striker20(19)
	all_ok = all_ok and int(best["force"]) == 119 and int(best["aim"]) == 176 and int(best["spin"]) == 157 and int(best["time"]) == 29
	_check("striker % all 20 within bar max", all_ok)
	await _shot("06-vs.png")
	vs.queue_free()
	await _frames(5)
	# Bot choice direct.
	var bc := BotChoiceScreen.new()
	add_child(bc)
	await _shot("07-bot-choice.png")
	bc.queue_free()
	print("DEC16_RESULT pass=%d fail=%d" % [_pass, _fail])
	get_tree().quit(0 if _fail == 0 else 1)
func _collect_labels(n: Node, out: Array) -> void:
	if n is Label:
		out.append((n as Label).text)
	for c in n.get_children():
		_collect_labels(c, out)
