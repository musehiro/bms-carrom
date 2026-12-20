extends Node
## Dec 17 07:51 (user): powers are CONSUMABLE. Every purchase pays
## the price once for exactly ONE charge, usable in ONE match;
## using it spends the charge, at zero it is gone (price pill
## back, selection cleared) and must be bought again. Buying more
## stacks xN. Equipped-but-unused stays. Restart keeps counts.
## Modes: <outdir> [phase1|phase2] (phase2 = fresh process restart)
var OUT := "/tmp/powers-consumable"
var _pass := 0
var _fail := 0
var _eq: EquipmentDec12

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
	await _frames(25)
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + "/" + nm)
	print("SHOT: ", nm, " ", img.get_size())

func _find_button(root: Node, text: String) -> Button:
	if root is Button and (root as Button).text == text and not root.is_queued_for_deletion():
		return root
	for c in root.get_children():
		var r := _find_button(c, text)
		if r != null:
			return r
	return null

## Powers rows in order: [pills, buy-more buttons (or null), descs]
func _power_rows() -> Array:
	var pills: Array = []
	var mores: Array = []
	var descs: Array = []
	var stack: Array = [_eq]
	var holders: Array = []
	while not stack.is_empty():
		var nd: Node = stack.pop_back()
		if nd is VBoxContainer and not nd.is_queued_for_deletion():
			for h in nd.get_children():
				if h is Control and h.custom_minimum_size.y == 168:
					holders.append(h)
		for c in nd.get_children():
			stack.append(c)
	holders.sort_custom(func(a, b): return a.global_position.y < b.global_position.y)
	for h in holders:
		var btns: Array = []
		for c in h.get_children():
			if c is Button:
				btns.append(c)
			if c is Label and String(c.text).contains("One use"):
				descs.append(c)
		btns.sort_custom(func(a, b): return a.global_position.y < b.global_position.y)
		pills.append(btns[0] if btns.size() > 0 else null)
		mores.append(btns[1] if btns.size() > 1 else null)
	return [pills, mores, descs]

func _pill_texts() -> Array:
	var out: Array = []
	for b in _power_rows()[0]:
		out.append(b.text if b else "?")
	return out

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		OUT = args[0]
	var phase := String(args[1]) if args.size() >= 2 else "phase1"
	DirAccess.make_dir_recursive_absolute(OUT)
	if phase == "phase2":
		await _phase2()
	else:
		await _phase1()
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)

func _new_match(power: String) -> MatchScreen:
	Save.equipped_power = power
	Save.save_now()
	var m := MatchScreen.new()
	m.setup("solo", 0, 0, "BOT", 1, null, 0, 0, 0, true, false, "classic")
	add_child(m)
	await _frames(15)
	m.set_process(false)
	m.rules_state["turn"] = m.local_seat
	m.phase = "place"
	m.is_break = false
	m._update_hud()
	return m

func _wait_place(m: MatchScreen) -> void:
	for i in range(900):
		if m.phase == "place":
			return
		await get_tree().physics_frame
	print("WARN: settle timeout phase=", m.phase)

func _buy_row(i: int) -> void:
	_power_rows()[0][i].pressed.emit()
	await _frames(8)
	var buy := _find_button(_eq, "BUY")
	if buy:
		buy.pressed.emit()
	await _frames(10)

func _phase1() -> void:
	var had_save := FileAccess.file_exists(Save.SAVE_PATH)
	if had_save:
		var f := FileAccess.open(OUT + "/save-backup.cfg", FileAccess.WRITE)
		f.store_buffer(FileAccess.get_file_as_bytes(Save.SAVE_PATH))
		f.close()
	print("SAVE_PATH: ", ProjectSettings.globalize_path(Save.SAVE_PATH), " had_save=", had_save)
	# Legacy migration units first.
	_check("legacy owned -> one charge each, garbage dropped",
		ShopData.normalize_power_charges(null, ["freeze", "magnet", "bogus", "freeze"]) == {"freeze": 1, "magnet": 1})
	_check("empty charges dict stays empty (no resurrection)",
		ShopData.normalize_power_charges({}, ["freeze"]).is_empty())
	Save.power_charges = {}
	Save.equipped_power = ""
	Save.coins = 3000000
	Save.player_name = "Buddhika"
	Save.save_now()
	_eq = EquipmentDec12.new()
	_eq.tab = 3
	add_child(_eq)
	await _frames(15)
	_check("6 powers, prices on pills at zero",
		_pill_texts() == ["50,000", "100,000", "150,000", "200,000", "250,000", "300,000"], str(_pill_texts()))
	_check("descriptions say one use / buy again", _power_rows()[2].size() == 6, str(_power_rows()[2].size()))
	await _shot("consumable-page-prices.png")
	# Buy Freeze: exactly 50,000 once, exactly one charge, USE x1.
	await _buy_row(0)
	_check("freeze bought: USE x1, -50,000, not auto-using",
		_pill_texts()[0] == "USE x1" and Save.coins == 2950000 and Save.power_count("freeze") == 1 and Save.equipped_power == "",
		str(_pill_texts()) + " coins=" + str(Save.coins))
	# Double-tap the confirm BUY: still one purchase.
	var more: Button = _power_rows()[1][0]
	_check("BUY +1 shown with price", more != null and more.text == "BUY +1  50,000", more.text if more else "null")
	more.pressed.emit()
	await _frames(8)
	var buy := _find_button(_eq, "BUY")
	buy.pressed.emit()
	buy.pressed.emit() # double-tap
	await _frames(10)
	_check("double-tap BUY +1 buys exactly once: USE x2, -50,000",
		_pill_texts()[0] == "USE x2" and Save.coins == 2900000 and Save.power_count("freeze") == 2,
		str(_pill_texts()) + " coins=" + str(Save.coins))
	# USE -> USING x2 only.
	_power_rows()[0][0].pressed.emit()
	await _frames(10)
	_check("USE freeze -> USING x2, selection saved",
		_pill_texts()[0] == "USING x2" and Save.equipped_power == "freeze", str(_pill_texts()))
	await _shot("consumable-page-using-x2.png")
	# Buy the other five, one charge each.
	var ids := ["freeze", "force", "precision", "time", "shield", "magnet"]
	for i in range(1, 6):
		await _buy_row(i)
	_check("other 5 bought x1 each, coins exact",
		Save.coins == 2900000 - 1000000 and Save.power_count("magnet") == 1 and _pill_texts()[5] == "USE x1",
		str(_pill_texts()) + " coins=" + str(Save.coins))
	# Insufficient coins: no charge, BUY disabled.
	Save.coins = 1000
	Save.save_now()
	_power_rows()[1][5].pressed.emit()
	await _frames(8)
	buy = _find_button(_eq, "BUY")
	_check("insufficient coins: BUY disabled", buy != null and buy.disabled)
	buy.pressed.emit()
	await _frames(8)
	_check("insufficient coins: no charge, no coins taken",
		Save.power_count("magnet") == 1 and Save.coins == 1000)
	var cancel := _find_button(_eq, "CANCEL")
	if cancel:
		cancel.pressed.emit()
	await _frames(8)
	Save.coins = 1900000
	Save.save_now()
	_eq.queue_free()
	await _frames(5)
	# Match: Freeze x2 -> use spends ONE, x1 left, still selected.
	var m := await _new_match("freeze")
	_check("match button FREEZE x2", m._power_button.text == "⚡ FREEZE ×2", m._power_button.text)
	m._power_button.pressed.emit()
	m._on_power_pressed() # double-tap
	_check("use spends exactly one: x1 left, still equipped",
		Save.power_count("freeze") == 1 and Save.equipped_power == "freeze" and m._power_armed)
	await _shot("consumable-match-freeze-armed.png")
	m._shoot(Vector2(0, -1), 0.4, true)
	await _wait_place(m)
	_check("after shot: USED x1 shown", m._power_button.text == "FREEZE USED · x1", m._power_button.text)
	m.queue_free()
	await _frames(5)
	# Next match: last charge -> gone, selection clears.
	m = await _new_match("freeze")
	_check("next match button FREEZE x1", m._power_button.text == "⚡ FREEZE ×1", m._power_button.text)
	m._power_button.pressed.emit()
	_check("last charge spent: gone + selection cleared",
		Save.power_count("freeze") == 0 and Save.equipped_power == "" and not Save.owned_powers.has("freeze"))
	m._shoot(Vector2(0, -1), 0.4, true)
	await _wait_place(m)
	_check("button says USED - GONE", m._power_button.text == "FREEZE USED — GONE", m._power_button.text)
	await _shot("consumable-match-freeze-gone.png")
	m.queue_free()
	await _frames(5)
	# Match with nothing equipped: no power button.
	m = await _new_match("")
	_check("no charge = no power button in match", not m._power_button.visible)
	m.queue_free()
	await _frames(5)
	# Every other power: one press = charge gone.
	for id in ["force", "precision", "shield", "magnet"]:
		m = await _new_match(id)
		m._power_button.pressed.emit()
		_check(id + " use spends its only charge", Save.power_count(id) == 0 and Save.equipped_power == "" and m._power_armed)
		m.queue_free()
		await _frames(5)
	# Time: +10s and charge gone; double press cannot re-spend.
	m = await _new_match("time")
	m.turn_time_left = 12.0
	m.turn_time_max = 20.0
	m._power_button.pressed.emit()
	m._on_power_pressed()
	_check("time +10s once, charge gone",
		absf(m.turn_time_left - 22.0) < 0.01 and Save.power_count("time") == 0, str(m.turn_time_left))
	m.queue_free()
	await _frames(5)
	# Equipped but unused remains (buy time again, enter, leave).
	Save.add_power_charge("time")
	m = await _new_match("time")
	_check("re-bought time x1 in match", m._power_button.text == "⚡ TIME ×1", m._power_button.text)
	m.queue_free()
	await _frames(5)
	_check("unused charge remains after match", Save.power_count("time") == 1 and Save.equipped_power == "time")
	# Page again: freeze price pill back (gone), time USING x1.
	_eq = EquipmentDec12.new()
	_eq.tab = 3
	add_child(_eq)
	await _frames(15)
	_check("gone freeze shows price again, time USING x1",
		_pill_texts()[0] == "50,000" and _pill_texts()[3] == "USING x1", str(_pill_texts()))
	await _shot("consumable-page-after-use.png")
	_eq.queue_free()
	await _frames(5)
	# Leave known state for restart phase.
	Save.power_charges = {"freeze": 2, "magnet": 1}
	Save.equipped_power = "freeze"
	Save.coins = 1900000
	Save.save_now()
	var cfg := ConfigFile.new()
	cfg.load(Save.SAVE_PATH)
	_check("save file holds charges dict",
		cfg.get_value("equipment", "power_charges", {}) == {"freeze": 2, "magnet": 1},
		str(cfg.get_value("equipment", "power_charges", {})))

func _phase2() -> void:
	print("RESTART charges=", Save.power_charges, " equipped=", Save.equipped_power)
	_check("restart: counts + selection preserved",
		Save.power_count("freeze") == 2 and Save.power_count("magnet") == 1 and Save.equipped_power == "freeze")
	_eq = EquipmentDec12.new()
	_eq.tab = 3
	add_child(_eq)
	await _frames(15)
	_check("restart page: USING x2 / USE x1 / prices elsewhere",
		_pill_texts() == ["USING x2", "100,000", "150,000", "200,000", "250,000", "USE x1"], str(_pill_texts()))
	await _shot("consumable-page-restart.png")
	_eq.queue_free()
	await _frames(5)
	var m := await _new_match("freeze")
	_check("restart match button FREEZE x2", m._power_button.text == "⚡ FREEZE ×2", m._power_button.text)
	m._power_button.pressed.emit()
	_check("restart use spends one (x1 left)", Save.power_count("freeze") == 1)
	m.queue_free()
	await _frames(5)
	# Restore the real save byte-for-byte.
	if FileAccess.file_exists(OUT + "/save-backup.cfg"):
		var f := FileAccess.open(Save.SAVE_PATH, FileAccess.WRITE)
		f.store_buffer(FileAccess.get_file_as_bytes(OUT + "/save-backup.cfg"))
		f.close()
		print("REAL SAVE RESTORED")
