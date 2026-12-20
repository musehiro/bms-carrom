extends Node
## Dec 17 fix 1b (user 06:33): puck USE button exact.
## After buying a puck set its button says USE; clicking USE makes
## exactly that set the one used (USING, only one). Owned ~10 sets,
## click USE in sequence, save/restart, profile + match agree,
## higher-level match-only borrowed set never changes own choice.
## Modes: <outdir> [phase1|phase2] (phase2 = fresh process restart)
## xvfb-run godot --resolution 720x1640 --path . res://tests/dec17_puck_use_verify.tscn -- <outdir> phase1
const MDS := preload("res://scripts/match_display_set.gd")
var OUT := "/tmp/puckuse"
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

func _id(n: int) -> String:
	return "puckset%02d" % n

## Card buttons in grid order: index 0..19 = puckset01..20.
func _card_buttons() -> Array:
	var grid: GridContainer = null
	var stack: Array = [_eq]
	while not stack.is_empty():
		var nd: Node = stack.pop_back()
		if nd is GridContainer and not nd.is_queued_for_deletion():
			grid = nd
		for c in nd.get_children():
			stack.append(c)
	var out: Array = []
	if grid == null:
		return out
	for holder in grid.get_children():
		if holder.is_queued_for_deletion():
			continue
		for c in holder.get_children():
			if c is Button:
				out.append(c)
	return out

func _texts() -> Array:
	var out: Array = []
	for b in _card_buttons():
		out.append(b.text)
	return out

func _using_at() -> Array:
	var out: Array = []
	var t := _texts()
	for i in range(t.size()):
		if "USING" in String(t[i]):
			out.append(i + 1)
	return out

func _file_equipped() -> String:
	var cfg := ConfigFile.new()
	cfg.load(Save.SAVE_PATH)
	return String(cfg.get_value("equipment", "equipped_puck", ""))

func _find_button(root: Node, text: String) -> Button:
	if root is Button and (root as Button).text == text \
			and not root.is_queued_for_deletion():
		return root
	for c in root.get_children():
		var r := _find_button(c, text)
		if r != null:
			return r
	return null

func _all_label_text(root: Node) -> String:
	var out := ""
	if root is Label:
		out += (root as Label).text + "\n"
	for c in root.get_children():
		out += _all_label_text(c)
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

func _phase1() -> void:
	var had_save := FileAccess.file_exists(Save.SAVE_PATH)
	if had_save:
		var f := FileAccess.open(OUT + "/save-backup.cfg", FileAccess.WRITE)
		f.store_buffer(FileAccess.get_file_as_bytes(Save.SAVE_PATH))
		f.close()
	print("SAVE_PATH: ", ProjectSettings.globalize_path(Save.SAVE_PATH),
		" had_save=", had_save)
	# Own about 10 sets (01..10), Emerald Ring (02) in use.
	Save.owned_pucks = []
	for n in range(1, 11):
		Save.owned_pucks.append(_id(n))
	Save.equipped_puck = "puckset02"
	Save.coins = 5000000
	Save.player_name = "Buddhika"
	Save.xp = 29 * 500 # level 30
	Save.equipped_board = "board02"
	Save.save_now()
	_eq = EquipmentDec12.new()
	_eq.tab = 2
	add_child(_eq)
	await _frames(12)
	var t := _texts()
	print("BUTTONS: ", t)
	_check("20 cards, exactly one USING and it is puckset02",
		t.size() == 20 and _using_at() == [2], str(t))
	var states_ok := t.size() == 20
	for n in range(1, 21):
		var want := ""
		if n == 2:
			want = "USING"
		elif n <= 10:
			want = "USE"
		else:
			want = RoyalUi.fmt(int(ShopData.puck20(n - 1)["price"])) + " COINS"
		if t.size() == 20 and not (want in String(t[n - 1])):
			states_ok = false
			print("STATE MISMATCH ", _id(n), " want~", want, " got ", t[n - 1])
	_check("owned not selected=USE, selected=USING, unowned=price", states_ok)
	# USING must be clearly distinct from USE (not just the word).
	var btns := _card_buttons()
	var using_btn: Button = btns[1]
	var use_btn: Button = btns[2]
	var sb_using := using_btn.get_theme_stylebox("normal")
	var sb_use := use_btn.get_theme_stylebox("normal")
	var distinct := sb_using.get_class() != sb_use.get_class() \
		or using_btn.get_theme_color("font_color") != use_btn.get_theme_color("font_color")
	if sb_using is StyleBoxFlat and sb_use is StyleBoxFlat:
		distinct = distinct or (sb_using as StyleBoxFlat).bg_color \
			!= (sb_use as StyleBoxFlat).bg_color
	if sb_using is StyleBoxTexture and sb_use is StyleBoxTexture:
		distinct = distinct or (sb_using as StyleBoxTexture).texture \
			!= (sb_use as StyleBoxTexture).texture
	_check("USING button visually distinct from USE", distinct,
		"%s/%s" % [sb_using.get_class(), sb_use.get_class()])
	await _shot("use-before.png")
	# Click USE on Ocean Wave (03): USING moves, Emerald back to USE.
	_card_buttons()[2].pressed.emit()
	await _frames(12)
	t = _texts()
	_check("click USE puckset03: only 03 USING, 02 back to USE",
		_using_at() == [3] and t[1] == "USE" and Save.equipped_puck == "puckset03"
		and _file_equipped() == "puckset03", str(t) + " " + Save.equipped_puck)
	await _shot("use-after-ocean.png")
	# Sequence across owned sets: whichever USE clicked is the set used.
	var seq_ok := true
	var prev := 3
	for n in [5, 1, 10, 7, 4, 2]:
		_card_buttons()[n - 1].pressed.emit()
		await _frames(10)
		t = _texts()
		if _using_at() != [n] or t[prev - 1] != "USE" \
				or Save.equipped_puck != _id(n) or _file_equipped() != _id(n) \
				or Save.owned_pucks.size() != 10 or Save.coins != 5000000:
			seq_ok = false
			print("SEQ FAIL at ", n, " ", t, " eq=", Save.equipped_puck)
			break
		prev = n
	_check("USE sequence 05,01,10,07,04,02 switches exactly, prev returns USE, save file agrees", seq_ok)
	# Clicking USING itself changes nothing, still one USING.
	_card_buttons()[1].pressed.emit()
	await _frames(10)
	_check("click USING itself: stays puckset02, one USING",
		_using_at() == [2] and Save.equipped_puck == "puckset02")
	# Unowned price button opens buy confirm, never equips; cancel.
	_card_buttons()[10].pressed.emit() # puckset11 Pearl Royal 500k
	await _frames(10)
	var buy_btn := _find_button(_eq, "BUY")
	var cancel_btn := _find_button(_eq, "CANCEL")
	_check("unowned puckset11 price opens BUY confirm, selection untouched",
		buy_btn != null and cancel_btn != null
		and Save.equipped_puck == "puckset02" and not Save.owned_pucks.has("puckset11"))
	cancel_btn.pressed.emit()
	await _frames(10)
	_check("cancel buy: still price, not owned, puckset02 USING",
		_using_at() == [2] and not Save.owned_pucks.has("puckset11")
		and "COINS" in String(_texts()[10]))
	# Buy puckset11 for real: after buying its button must say USE
	# (not auto-used); puckset02 stays USING until USE is clicked.
	_card_buttons()[10].pressed.emit()
	await _frames(10)
	_find_button(_eq, "BUY").pressed.emit()
	await _frames(12)
	t = _texts()
	_check("after buying puckset11 button says USE, 02 still the one USING",
		Save.owned_pucks.has("puckset11") and Save.owned_pucks.size() == 11
		and t[10] == "USE" and _using_at() == [2]
		and Save.equipped_puck == "puckset02" and _file_equipped() == "puckset02"
		and Save.coins == 4500000,
		str(t) + " coins=%d" % Save.coins)
	# Scroll to the bought card for the screenshot, then click its USE.
	_eq._content.scroll_vertical = 1250
	await _shot("use-bought-pearl.png")
	_card_buttons()[10].pressed.emit()
	await _frames(12)
	t = _texts()
	_check("click USE on bought puckset11: it becomes the one USING, 02 back to USE",
		_using_at() == [11] and t[1] == "USE"
		and Save.equipped_puck == "puckset11" and _file_equipped() == "puckset11",
		str(t))
	_eq._content.scroll_vertical = 0
	await _shot("use-after-pearl-top.png")
	_eq.queue_free()
	await _frames(5)
	# Profile agrees: Pearl Royal.
	var summary := EquipmentData.equipped_summary(Save.equipped_striker,
		Save.equipped_puck, Save.equipped_trail, Save.equipped_pocket)
	var prof := ProfileScreen.new()
	add_child(prof)
	await _frames(12)
	var prof_text := _all_label_text(prof).to_upper()
	_check("profile agrees Pearl Royal is the puck set in use",
		"Pearl Royal" in summary and "PEARL" in prof_text, summary)
	await _shot("use-profile-pearl.png")
	prof.queue_free()
	await _frames(5)
	# Match (I am higher level): my Pearl set colours pieces + HUD.
	var m := MatchScreen.new()
	m.setup("online", 0, 0, "NewPlayer", 5, null, 0, 0, 0, false, true,
		"classic", {"board": "board14", "puck": "puckset06"})
	add_child(m)
	await _frames(12)
	var pk: Dictionary = EquipmentData.puck_by_id("puckset11")
	_check("match pieces+HUD agree Pearl Royal (display+board view+colour words)",
		m.display_puck == "puckset11" and not m.display_borrowed
		and m.board_view.puck_id == "puckset11"
		and m._colour_word("white") == String(pk["light_name"])
		and m._colour_word("black") == String(pk["dark_name"]),
		"%s %s %s/%s" % [m.display_puck, m.board_view.puck_id,
			m._colour_word("white"), m._colour_word("black")])
	await _shot("use-match-pearl.png")
	m.queue_free()
	await _frames(5)
	# Higher-level opponent: borrowed set in that match only; my own
	# selection (puckset11) unchanged after the match.
	Save.xp = 2 * 500 # level 3
	Save.save_now()
	var m2 := MatchScreen.new()
	m2.setup("online", 0, 0, "ProPlayer", 21, null, 1, 0, 0, false, true,
		"classic", {"board": "board14", "puck": "puckset06"})
	add_child(m2)
	await _frames(12)
	_check("higher-level match borrows Gold set for match only",
		m2.display_puck == "puckset06" and m2.display_borrowed
		and m2.board_view.puck_id == "puckset06",
		"%s borrowed=%s" % [m2.display_puck, str(m2.display_borrowed)])
	await _shot("use-match-borrowed.png")
	m2.queue_free()
	await _frames(5)
	Save.load_save()
	_check("own selection still puckset11 after borrowed match (memory+file)",
		Save.equipped_puck == "puckset11" and _file_equipped() == "puckset11"
		and Save.owned_pucks.size() == 11)
	print("PHASE1_DONE equipped=", Save.equipped_puck,
		" owned=", Save.owned_pucks.size(), " coins=", Save.coins)

func _phase2() -> void:
	# Fresh process: Save autoload loaded from disk.
	_check("RESTART: selected puckset11 kept, 11 owned, coins kept",
		Save.equipped_puck == "puckset11" and Save.owned_pucks.size() == 11
		and Save.owned_pucks.has("puckset11") and Save.coins == 4500000,
		"%s owned=%d coins=%d" % [Save.equipped_puck,
			Save.owned_pucks.size(), Save.coins])
	_eq = EquipmentDec12.new()
	_eq.tab = 2
	add_child(_eq)
	await _frames(12)
	var t := _texts()
	_check("RESTART: one USING (puckset11), other owned USE, unowned price",
		_using_at() == [11] and t[1] == "USE" and t[10].contains("USING")
		and "COINS" in String(t[11]), str(t))
	_eq._content.scroll_vertical = 1250
	await _shot("use-restart-pearl.png")
	_eq.queue_free()
	await _frames(5)
	var backup := OUT + "/save-backup.cfg"
	if FileAccess.file_exists(backup):
		var f := FileAccess.open(Save.SAVE_PATH, FileAccess.WRITE)
		f.store_buffer(FileAccess.get_file_as_bytes(backup))
		f.close()
		Save.load_save()
		print("RESTORED real save; equipped=", Save.equipped_puck)
	else:
		print("NO BACKUP (no save file before phase1)")
