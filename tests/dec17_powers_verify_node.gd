extends Node
## Dec 17 fix 2/6: powers DO what the card says.
## Equip ONE (USE/USING like puck sets), use ONCE per match from the
## match button: Freeze rival 30% slower, Force +20%, Precision long
## aim, Time +10s, Shield extra queen-cover shot, Magnet own coins
## lean into pockets. Prices 50k..300k kept. Text clear of price pill.
## Modes: <outdir> [phase1|phase2] (phase2 = fresh process restart)
var OUT := "/tmp/powers"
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

## Powers rows in order: pill buttons + desc labels.
func _power_rows() -> Array:
	var pills: Array = []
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
		for c in h.get_children():
			if c is Button:
				pills.append(c)
			if c is Label and String(c.text).contains("Once per match"):
				descs.append(c)
	return [pills, descs]

func _pill_texts() -> Array:
	var out: Array = []
	for b in _power_rows()[0]:
		out.append(b.text)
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
	m.set_process(false) # no bot/timer interference; physics still runs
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

func _phase1() -> void:
	var had_save := FileAccess.file_exists(Save.SAVE_PATH)
	if had_save:
		var f := FileAccess.open(OUT + "/save-backup.cfg", FileAccess.WRITE)
		f.store_buffer(FileAccess.get_file_as_bytes(Save.SAVE_PATH))
		f.close()
	print("SAVE_PATH: ", ProjectSettings.globalize_path(Save.SAVE_PATH), " had_save=", had_save)
	Save.owned_powers = []
	Save.equipped_power = ""
	Save.coins = 2000000
	Save.player_name = "Buddhika"
	Save.save_now()
	_eq = EquipmentDec12.new()
	_eq.tab = 3
	add_child(_eq)
	await _frames(15)
	var rows := _power_rows()
	var pills: Array = rows[0]
	var descs: Array = rows[1]
	print("PILLS: ", _pill_texts(), " descs=", descs.size())
	_check("6 powers, prices 50k..300k on pills",
		_pill_texts() == ["50,000", "100,000", "150,000", "200,000", "250,000", "300,000"], str(_pill_texts()))
	var clear := descs.size() == 6 and pills.size() == 6
	for i in range(mini(descs.size(), pills.size())):
		var d: Label = descs[i]
		var p: Button = pills[i]
		if d.global_position.x + d.size.x > p.global_position.x + 1.0:
			clear = false
			print("OVERLAP row ", i, " desc_end=", d.global_position.x + d.size.x, " pill_x=", p.global_position.x)
	_check("description text ends before price pill (all 6)", clear)
	await _shot("powers-page-before.png")
	# Buy all six through the real confirm flow; bought = USE, never auto-USING.
	var ids := ["freeze", "force", "precision", "time", "shield", "magnet"]
	for i in range(6):
		_power_rows()[0][i].pressed.emit()
		await _frames(8)
		var buy := _find_button(_eq, "BUY")
		_check("buy confirm shows for " + ids[i], buy != null)
		if buy:
			buy.pressed.emit()
		await _frames(10)
		_check(ids[i] + " bought -> USE (not auto-using)", _pill_texts()[i] == "USE", str(_pill_texts()))
	_check("coins charged exactly 1,050,000", Save.coins == 950000, str(Save.coins))
	_check("nothing equipped by buying", Save.equipped_power == "")
	# USE sequence: exactly one USING, previous back to USE.
	for i in range(6):
		_power_rows()[0][i].pressed.emit()
		await _frames(10)
		var t := _pill_texts()
		var using := t.count("USING")
		_check("USE " + ids[i] + " -> only it USING", using == 1 and t[i] == "USING" and Save.equipped_power == ids[i], str(t))
	await _shot("powers-page-magnet-using.png")
	var cfg := ConfigFile.new()
	cfg.load(Save.SAVE_PATH)
	_check("save file equipped_power=magnet", String(cfg.get_value("equipment", "equipped_power", "")) == "magnet")
	# Garbage normalisation.
	Save.owned_powers = ["freeze", "freeze", "bogus", "magnet"]
	Save.equipped_power = "force" # not owned
	Save.save_now()
	_check("owned deduped/garbage dropped, unowned equipped cleared",
		Save.owned_powers == ["freeze", "magnet"] and Save.equipped_power == "", str(Save.owned_powers))
	Save.owned_powers = ids.duplicate()
	Save.save_now()
	_eq.queue_free()
	await _frames(5)

	# ---- FORCE: armed shot speed = power * max * 1.20
	var m := await _new_match("force")
	_check("force button ready ×1", m._power_button.text == "⚡ FORCE ×1", m._power_button.text)
	m._power_button.pressed.emit()
	_check("force armed", m._power_armed and m._power_button.text == "⚡ FORCE ARMED", m._power_button.text)
	await _shot("match-force-armed.png")
	var base := 0.5 * ShopData.max_speed(Save.equipped_striker)
	m._shoot(Vector2(0, -1), 0.5, true)
	# Dec 17 physics: impulse is queued, applied on the physics tick.
	var spd: float = m._pending_impulse.length()
	_check("force shot speed +20%", absf(spd - base * 1.20) < 1.0, "spd=%f want=%f" % [spd, base * 1.20])
	_check("force spent after shot", m._power_used and not m._power_armed)
	await _wait_place(m)
	m.queue_free()
	await _frames(5)

	# ---- FREEZE: rival next striker 30% slower, once
	m = await _new_match("freeze")
	m._power_button.pressed.emit()
	m._shoot(Vector2(0, -1), 0.4, true)
	await _wait_place(m)
	_check("freeze pending on rival seat", m._freeze_seat == 1, str(m._freeze_seat))
	m.rules_state["turn"] = 1
	m.phase = "place"
	m._place_striker_for_turn()
	m._shoot(Vector2(0, 1), 0.5, false)
	spd = m._pending_impulse.length()
	_check("frozen rival speed -30%", absf(spd - base * 0.70) < 1.0, "spd=%f want=%f" % [spd, base * 0.70])
	_check("freeze cleared after rival turn", m._freeze_seat == -1)
	await _wait_place(m)
	m.queue_free()
	await _frames(5)

	# ---- PRECISION: long aim assist while armed
	m = await _new_match("precision")
	m.board_view.aim_assist = false
	m._power_button.pressed.emit()
	_check("precision aim_assist on while armed", m.board_view.aim_assist)
	m.board_view.aim_visible = true
	m.board_view.aim_from = m._striker["pos"]
	m.board_view.aim_dir = Vector2(0, -1)
	m.board_view.aim_power = 0.7
	m.board_view.queue_redraw()
	await _shot("match-precision-aim.png")
	m.queue_free()
	await _frames(5)

	# ---- TIME: +10s once
	m = await _new_match("time")
	m.turn_time_left = 12.0
	m.turn_time_max = 20.0
	m._power_button.pressed.emit()
	_check("time +10s", absf(m.turn_time_left - 22.0) < 0.01, str(m.turn_time_left))
	m._on_power_pressed()
	_check("time cannot be used twice", absf(m.turn_time_left - 22.0) < 0.01 and m._power_button.text == "TIME USED", m._power_button.text)
	await _shot("match-time-used.png")
	m.queue_free()
	await _frames(5)

	# ---- SHIELD rules unit + match integration
	var st := CarromRules.fresh_state(0, 2, "classic")
	st["queen"] = "pending"
	st["queen_owner"] = 0
	st["pocketed"] = [3, 0]
	st["turn"] = 0
	var res := CarromRules.resolve_shot(st, [], false, false, true)
	var types: Array = []
	for e in res["events"]:
		types.append(e["type"])
	_check("shield: queen stays pending, turn kept", st["queen"] == "pending" and int(st["turn"]) == 0 and "queen_shielded" in types, str(types))
	res = CarromRules.resolve_shot(st, [CarromRules.own_color(st, 0)], false)
	_check("shield: next own coin covers queen", st["queen"] == "covered")
	var st2 := CarromRules.fresh_state(0, 2, "classic")
	st2["queen"] = "pending"
	st2["queen_owner"] = 0
	st2["pocketed"] = [3, 0]
	st2["turn"] = 0
	CarromRules.resolve_shot(st2, [], false)
	_check("no shield: missed cover returns queen (Laws unchanged)", st2["queen"] == "returned")

	m = await _new_match("shield")
	m.rules_state["queen"] = "pending"
	m.rules_state["queen_owner"] = m.local_seat
	m.rules_state["pocketed"] = [3, 0]
	m._my_queen_pending = true
	m._power_button.pressed.emit()
	_check("shield armed seat set", m._shield_seat == m.local_seat)
	await _shot("match-shield-armed.png")
	m._shoot(Vector2(1, 0), 0.35, true) # sideways, pocket nothing
	await _wait_place(m)
	_check("shield match: queen still pending + my turn again",
		String(m.rules_state["queen"]) == "pending" and int(m.rules_state["turn"]) == m.local_seat,
		str(m.rules_state["queen"]) + " turn=" + str(m.rules_state["turn"]))
	m.queue_free()
	await _frames(5)

	# ---- MAGNET: own coin near pocket leans in and drops
	m = await _new_match("magnet")
	var pocket: Vector2 = CarromPhysics.pocket_centers()[2] # bottom-left
	var own := CarromRules.own_color(m.rules_state, m.local_seat)
	var target = null
	for p in m.pieces:
		if p["kind"] == own and target == null:
			target = p
			p["pos"] = pocket + Vector2(62, -18)
			p["vel"] = Vector2.ZERO
			p["active"] = true
		elif p["kind"] != "striker":
			p["pos"] = CarromPhysics.BOARD_CENTER + Vector2(0, -160)
			p["vel"] = Vector2.ZERO
	m._power_button.pressed.emit()
	await _shot("match-magnet-armed.png")
	m._shoot(Vector2(1, 0), 0.3, true)
	for i in range(300):
		await get_tree().physics_frame
		if not bool(target["active"]):
			break
	_check("magnet: own coin pulled into pocket", not bool(target["active"]),
		"pos=" + str(target["pos"]) + " pocket=" + str(pocket))
	await _wait_place(m)
	m.queue_free()
	await _frames(5)

	# ---- Online sync pieces: snapshot seats, ptime adopt, peer freeze
	m = await _new_match("freeze")
	m._freeze_seat = 1
	m._shield_seat = 0
	var snap := m._serialize_state()
	_check("snapshot carries freeze/shield seats",
		int(snap.get("pwr_freeze_seat", -9)) == 1 and int(snap.get("pwr_shield_seat", -9)) == 0)
	m.mode = "online"
	m.rules_state["turn"] = 1
	m.phase = "place"
	m.turn_time_left = 5.0
	m._on_remote_aim({"sx": 360, "sy": 200, "dx": 0, "dy": 1, "power": 0.0, "aiming": false, "ptime": 27.0})
	_check("peer Time ptime adopted", absf(m.turn_time_left - 27.0) < 0.01, str(m.turn_time_left))
	m._freeze_seat = -1
	m._start_remote_shot({"dx": 0, "dy": 1, "power": 0.4, "spd": 400.0, "pwr": "freeze"}, m._striker["pos"])
	_check("peer freeze lands on my next turn", m._freeze_seat == m.local_seat, str(m._freeze_seat))
	await _wait_place(m)
	m.queue_free()
	await _frames(5)

	# Leave equipped=magnet for the restart phase.
	Save.owned_powers = ids.duplicate()
	Save.equipped_power = "magnet"
	Save.save_now()

func _phase2() -> void:
	print("RESTART owned=", Save.owned_powers, " equipped=", Save.equipped_power)
	_check("restart: 6 powers owned, magnet still equipped",
		Save.owned_powers.size() == 6 and Save.equipped_power == "magnet")
	_eq = EquipmentDec12.new()
	_eq.tab = 3
	add_child(_eq)
	await _frames(15)
	var t := _pill_texts()
	_check("restart: magnet USING, others USE",
		t == ["USE", "USE", "USE", "USE", "USE", "USING"], str(t))
	await _shot("powers-page-restart.png")
	var m := await _new_match("magnet")
	_check("restart: match button fresh charge", m._power_button.text == "⚡ MAGNET ×1", m._power_button.text)
	await _shot("match-magnet-restart.png")
