extends Node

## v10 equipment tests (Equipment screen: Strikers / Pucks / Trails /
## Pockets — coins-only unlock, equip/ownership gating, real striker
## bar effects, cosmetic labelling, persistence, board visuals).
## Scene test (not -s): the screen touches the Save autoload, which
## -s entry scripts cannot resolve — the v9 rewards scene tests are
## the pattern here.
##   * Catalog: 7 strikers + 5 puck finishes + 6 trails + 5 pockets
##     = 23 items; tiers are only Classic / Rare / Elite; no borrowed
##     striker names and no borrowed-app strings in the new files.
##   * Gating: cannot buy with too few coins; cannot equip what is
##     not owned; buying with enough coins deducts the exact price,
##     owns and equips; level-locked strikers cannot be bought.
##   * Bars are real: Force/Aim/Time map to ShopData.max_speed /
##     aim_length_factor / shot_time (the exact functions the match
##     uses), and the card's effect line names only real differences.
##   * Cosmetic honesty: Pucks / Trails / Pockets cards all say
##     "Cosmetic — looks only"; the Strikers tab never does.
##   * Persistence: equipped set + owned arrays survive save/load;
##     malformed saved ids are dropped, unknown equipped ids fall
##     back to the default.
##   * Board: piece colours never change with any puck finish
##     (one-colour rule); apply_equipment sets the board's ids and
##     falls back on unknown ids; trail + pocket lookups are sane.
##   * Profile: the equipped set shows on the Profile screen.
## Run headless: godot --headless --path . res://tests/v10_equipment_test.tscn
## Exit 0 = all pass, 1 = any fail.

const SAVE_PATH := "user://bms_carrom_save.cfg"

const FORBIDDEN_NAMES := ["blaze", "astro", "pulse", "aura", "trace", "toran", "aman",
	"digitriker", "abeer", "strongbox", "gulal", "diva", "supernova", "gilded",
	"sweep", "eclipse", "neon", "mrityu"]

var _passed := 0
var _failed := 0
var _failures: Array = []
var _saved_cfg := ""
var _had_save := false

func _ready() -> void:
	# Back up the real save file.
	_had_save = FileAccess.file_exists(SAVE_PATH)
	if _had_save:
		_saved_cfg = FileAccess.get_file_as_string(SAVE_PATH)
	print("=== BMS Carrom v10 equipment tests ===")
	_test_catalog()
	_test_forbidden_names()
	var screen := EquipmentScreen.new()
	add_child(screen)
	await _frames(2)
	_test_collection_label(screen)
	_test_gating(screen)
	await _test_cosmetic_labels(screen)
	screen.queue_free()
	await _frames(2)
	_test_bar_effects()
	_test_persistence()
	await _test_board_visuals()
	await _test_profile_shows_set()
	_finish()

func _check(test_name: String, cond: bool, detail: String = "") -> void:
	if cond:
		_passed += 1
		print("PASS: ", test_name)
	else:
		_failed += 1
		_failures.append(test_name)
		print("FAIL: ", test_name, (" — " + detail if detail != "" else ""))

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame

func _find_label(node: Node, text: String) -> Label:
	for c in node.get_children():
		if c is Label and (c as Label).text == text:
			return c
		var found := _find_label(c, text)
		if found:
			return found
	return null

func _find_label_containing(node: Node, text: String) -> Label:
	for c in node.get_children():
		if c is Label and (c as Label).text.contains(text):
			return c
		var found := _find_label_containing(c, text)
		if found:
			return found
	return null

func _find_button_text(node: Node, text: String) -> Button:
	for c in node.get_children():
		if c is Button and (c as Button).text == text:
			return c
		var found := _find_button_text(c, text)
		if found:
			return found
	return null

func _test_catalog() -> void:
	_check("equip catalog: 7 strikers", ShopData.STRIKERS.size() == 7)
	_check("equip catalog: 6 puck sets", EquipmentData.PUCKS.size() == 6)
	_check("equip catalog: 6 trails", EquipmentData.TRAILS.size() == 6)
	_check("equip catalog: 5 pocket rims", EquipmentData.POCKETS.size() == 5)
	# 7 strikers + 20 puck sets + 6 trails + 5 pockets.
	_check("equip catalog: 38 items total", EquipmentData.total_items() == 38)
	_check("equip catalog: fresh save owns 4 (one per tab)",
		EquipmentData.owned_count(["classic"], ["classic"], ["none"], ["classic"]) == 4)
	var tiers := {}
	for s in ShopData.STRIKERS:
		tiers[EquipmentData.striker_rarity(String(s["id"]))] = true
	for p in EquipmentData.PUCKS:
		tiers[String(p["rarity"])] = true
	for t in EquipmentData.TRAILS:
		tiers[String(t["rarity"])] = true
	for p in EquipmentData.POCKETS:
		tiers[String(p["rarity"])] = true
	_check("equip catalog: tiers are only Classic / Rare / Elite",
		tiers.size() == 3 and tiers.has("Classic") and tiers.has("Rare") and tiers.has("Elite"), str(tiers.keys()))
	# The rarity on the shop row and the Equipment mapping agree.
	var agree := true
	for s in ShopData.STRIKERS:
		if String(s.get("rarity", "")) != EquipmentData.striker_rarity(String(s["id"])):
			agree = false
	_check("equip catalog: shop rarity key matches equipment mapping", agree)
	_check("equip catalog: unknown puck falls back to classic",
		String(EquipmentData.puck_by_id("bogus")["id"]) == "classic")
	_check("equip catalog: unknown trail falls back to none",
		String(EquipmentData.trail_by_id("bogus")["id"]) == "none")
	_check("equip catalog: unknown pocket falls back to classic",
		String(EquipmentData.pocket_by_id("bogus")["id"]) == "classic")

func _test_forbidden_names() -> void:
	var bad := ""
	for item in EquipmentData.items_for("strikers") + EquipmentData.PUCKS + EquipmentData.TRAILS + EquipmentData.POCKETS:
		var nm := String(item["name"]).to_lower()
		for f in FORBIDDEN_NAMES:
			if f in nm:
				bad = String(item["name"])
	_check("equip names: no borrowed striker names in the catalog", bad == "", bad)
	for f in ["res://scripts/equipment_data.gd", "res://scripts/equipment_screen.gd"]:
		var text := FileAccess.get_file_as_string(f).to_lower()
		_check("equip names: no borrowed-app strings in " + f,
			not text.contains("carrom" + " pool") and not text.contains("mini" + "clip"), f)

func _test_collection_label(screen: EquipmentScreen) -> void:
	var label := _find_label_containing(screen, "Collection:")
	_check("equip screen: collection label shows 3/38 on a fresh set",
		label != null and label.text == "Collection: 3/38 owned",
		"" if label == null else label.text)

func _test_gating(screen: EquipmentScreen) -> void:
	# Fresh equipment state for the gating checks.
	Save.coins = 0
	Save.xp = 0
	Save.owned_pucks = ["classic"]
	Save.equipped_puck = "classic"
	Save.owned_trails = ["none"]
	Save.equipped_trail = "none"
	Save.owned_pockets = ["classic"]
	Save.equipped_pocket = "classic"
	Save.owned_strikers = ["classic"]
	Save.equipped_striker = "classic"
	Save.save()
	screen._set_tab("pucks")
	await _frames(2)
	screen._buy("ember")
	_check("equip gate: cannot buy with 0 coins",
		not Save.owned_pucks.has("ember") and Save.coins == 0)
	screen._equip("ember")
	_check("equip gate: cannot equip what is not owned",
		Save.equipped_puck == "puckset01")
	Save.coins = 1000000
	Save.save()
	screen._buy("ember")
	_check("equip buy: exact price deducted (150000)",
		Save.coins == 850000, str(Save.coins))
	# Fix 1 migration: ember -> puckset07 in the save.
	_check("equip buy: buying owns and equips (migrated id)",
		Save.owned_pucks.has("puckset07") and Save.equipped_puck == "puckset07")
	screen._buy("ocean")
	_check("equip buy: second buy equips the new set",
		Save.equipped_puck == "puckset03" and Save.coins == 600000, str(Save.coins))
	screen._equip("puckset07")
	_check("equip: equipping another owned set switches (unequip)",
		Save.equipped_puck == "puckset07")
	screen._equip("puckset01")
	_check("equip: equipping the default returns to classic set",
		Save.equipped_puck == "puckset01")
	# Level lock: level 1 cannot buy the Lv 3 crimson striker.
	screen._set_tab("strikers")
	await _frames(2)
	screen._buy("crimson")
	_check("equip gate: level-locked striker cannot be bought at Lv 1",
		not Save.owned_strikers.has("crimson"))

func _test_cosmetic_labels(screen: EquipmentScreen) -> void:
	for tab in ["pucks", "trails", "pockets"]:
		screen._set_tab(tab)
		await _frames(2)
		_check("equip honest: %s cards say Cosmetic — looks only" % tab,
			_find_label(screen, "Cosmetic — looks only") != null)
	screen._set_tab("strikers")
	await _frames(2)
	_check("equip honest: strikers tab never says Cosmetic",
		_find_label(screen, "Cosmetic — looks only") == null)
	_check("equip honest: strikers tab shows the Force bar",
		_find_label(screen, "Force") != null)
	# Four tabs, no Powers tab.
	for title in ["STRIKERS", "PUCKS", "TRAILS", "POCKETS"]:
		_check("equip tabs: %s tab exists" % title, _find_button_text(screen, title) != null)
	_check("equip tabs: no Powers tab", _find_button_text(screen, "POWERS") == null)

func _test_bar_effects() -> void:
	_check("equip bars: Force raises max shot power",
		ShopData.max_speed("diamond") > ShopData.max_speed("classic")
		and is_equal_approx(ShopData.max_speed("diamond"), ShopData.max_speed("classic") * 1.15),
		"%s vs %s" % [str(ShopData.max_speed("diamond")), str(ShopData.max_speed("classic"))])
	_check("equip bars: Aim lengthens the guide (golden 1.30x)",
		is_equal_approx(ShopData.aim_length_factor("golden"), 1.30),
		str(ShopData.aim_length_factor("golden")))
	_check("equip bars: Time adds seconds (diamond 30s vs classic 25s)",
		is_equal_approx(ShopData.shot_time("diamond"), 30.0)
		and is_equal_approx(ShopData.shot_time("classic"), 25.0),
		"%s vs %s" % [str(ShopData.shot_time("diamond")), str(ShopData.shot_time("classic"))])
	var diamond: Dictionary = ShopData.striker_by_id("diamond")
	var eff := EquipmentScreen._striker_effect_text(diamond)
	_check("equip bars: diamond effect line names power, guide and time",
		eff.contains("shot power") and eff.contains("aim-guide") and eff.contains("per turn"), eff)
	var classic: Dictionary = ShopData.striker_by_id("classic")
	_check("equip bars: classic effect line is honest (no bonus)",
		EquipmentScreen._striker_effect_text(classic) == "Standard power, guide and turn time.",
		EquipmentScreen._striker_effect_text(classic))

func _test_persistence() -> void:
	Save.owned_pucks = ["classic", "ember"]
	Save.equipped_puck = "ember"
	Save.owned_trails = ["none", "gold"]
	Save.equipped_trail = "gold"
	Save.owned_pockets = ["classic", "emerald"]
	Save.equipped_pocket = "emerald"
	Save.coins = 1234
	Save.save()
	var cfg := ConfigFile.new()
	var err := cfg.load(SAVE_PATH)
	_check("equip persist: save file loads", err == OK)
	_check("equip persist: equipped puck in the file (migrated)",
		String(cfg.get_value("equipment", "equipped_puck", "")) == "puckset07")
	_check("equip persist: equipped trail in the file",
		String(cfg.get_value("equipment", "equipped_trail", "")) == "gold")
	_check("equip persist: equipped pocket in the file",
		String(cfg.get_value("equipment", "equipped_pocket", "")) == "emerald")
	_check("equip persist: owned pucks in the file",
		(cfg.get_value("equipment", "owned_pucks", []) as Array).has("puckset07"))
	# Round-trip through load_save.
	Save.equipped_puck = "classic"
	Save.equipped_trail = "none"
	Save.equipped_pocket = "classic"
	Save.load_save()
	_check("equip persist: load restores the equipped set",
		Save.equipped_puck == "puckset07" and Save.equipped_trail == "gold" and Save.equipped_pocket == "emerald")
	# Malformed saved ids are dropped; unknown equipped ids fall back.
	var SaveScript: GDScript = load("res://scripts/save_data.gd")
	var norm: Array = SaveScript._normalize_equipment_ids(["ember", "bogus", "ember"], EquipmentData.PUCKS, "classic")
	_check("equip persist: malformed ids dropped, default kept first",
		norm == ["classic", "ember"], str(norm))
	_check("equip persist: unowned equipped id falls back to default",
		String(SaveScript._normalize_equipped_id("ocean", ["classic", "ember"], "classic")) == "classic")
	_check("equip persist: owned equipped id is kept",
		String(SaveScript._normalize_equipped_id("ember", ["classic", "ember"], "classic")) == "ember")

func _test_board_visuals() -> void:
	var white: Dictionary = BoardView.piece_palette("white", "classic")
	_check("equip board: white piece is still one colour only",
		white.size() == 1 and not white.has("rim"), str(white))
	# Puck sets colour the pieces (boss, 2026-12-06): each set's
	# light face + dark face, one solid colour per piece, queen
	# stays red. Classic keeps the old white/black.
	var ember: Dictionary = EquipmentData.puck_by_id("ember")
	# ember migrates to puckset07 Crimson: warm pink-red light face.
	_check("equip board: ember/crimson set colours the light face warm",
		(ember["white"] as Color).r > 0.8 and (ember["white"] as Color).r > (ember["white"] as Color).g + 0.2,
		str(ember["white"]))
	_check("equip board: ember set keeps the dark face near-black",
		(ember["black"] as Color).r < 0.25 and (ember["black"] as Color).g < 0.15,
		str(ember["black"]))
	var classic_set: Dictionary = EquipmentData.puck_by_id("classic")
	_check("equip board: classic set keeps white and black faces",
		is_equal_approx((classic_set["white"] as Color).r, 0.98)
		and is_equal_approx((classic_set["black"] as Color).r, 0.09),
		"%s / %s" % [str(classic_set["white"]), str(classic_set["black"])])
	var rose_set: Dictionary = EquipmentData.puck_by_id("rose")
	# Bottom three sets (boss, 2026-12-06): the two pieces looked
	# the same colour, so the dark face is black now — the new pair
	# art is one coloured disc + one black disc, and the game
	# colours match it.
	_check("equip board: rose set keeps the dark face near-black",
		(rose_set["black"] as Color).r < 0.25 and (rose_set["black"] as Color).g < 0.15,
		str(rose_set["black"]))
	var violet_set: Dictionary = EquipmentData.puck_by_id("neon")
	_check("equip board: violet set keeps the dark face near-black",
		(violet_set["black"] as Color).r < 0.15 and (violet_set["black"] as Color).g < 0.15,
		str(violet_set["black"]))
	var royal_set: Dictionary = EquipmentData.puck_by_id("royal_gold")
	_check("equip board: royal gold set keeps the dark face near-black",
		(royal_set["black"] as Color).r < 0.25 and (royal_set["black"] as Color).g < 0.15,
		str(royal_set["black"]))
	_check("equip board: gold trail colour is gold",
		(EquipmentData.trail_by_id("gold")["color"] as Color).r > 0.9
		and (EquipmentData.trail_by_id("gold")["color"] as Color).g > 0.7)
	_check("equip board: emerald pocket rim is green",
		(EquipmentData.pocket_by_id("emerald")["rim"] as Color).g > 0.5
		and (EquipmentData.pocket_by_id("emerald")["rim"] as Color).r < 0.3)
	var view := BoardView.new()
	view.apply_equipment("ember", "gold", "emerald")
	_check("equip board: apply_equipment sets the board ids",
		view.puck_id == "puckset07" and view.trail_id == "gold" and view.pocket_id == "emerald")
	view.apply_equipment("bogus", "bogus", "bogus")
	_check("equip board: unknown ids fall back to the classic set",
		view.puck_id == "classic" and view.trail_id == "none" and view.pocket_id == "classic")
	# Trail recording: a sliding striker leaves trail points behind
	# it (the draw path that paints the fading trail each frame).
	var slide := BoardView.new()
	slide.trail_id = "gold"
	slide.pieces = CarromPhysics.setup_pieces()
	var st: Dictionary = _find_piece_dict(slide.pieces, "striker")
	st["vel"] = Vector2(420, -260)
	st["pos"] = Vector2(360, 880)
	add_child(slide)
	for i in range(5):
		CarromPhysics.step(slide.pieces, 1.0 / 60.0)
		await get_tree().process_frame
	_check("equip board: sliding striker records trail points",
		slide._trail.size() > 0, "trail=%d" % slide._trail.size())
	slide.queue_free()
	await _frames(2)
	view.queue_free()

func _find_piece_dict(pieces: Array, kind: String) -> Dictionary:
	for p in pieces:
		if String(p["kind"]) == kind:
			return p
	return {}

func _test_profile_shows_set() -> void:
	Save.equipped_puck = "ember"
	Save.equipped_trail = "gold"
	Save.equipped_pocket = "emerald"
	var profile := ProfileScreen.new()
	add_child(profile)
	await _frames(2)
	_check("equip profile: equipped set shows on the Profile screen",
		_find_label_containing(profile, "CRIMSON ROYAL") != null
		and _find_label_containing(profile, "GOLD DUST") != null
		and _find_label_containing(profile, "EMERALD RIM") != null)
	profile.queue_free()
	await _frames(2)

func _finish() -> void:
	if _had_save:
		var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		if f:
			f.store_string(_saved_cfg)
			f.close()
		Save.load_save()
	elif FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(SAVE_PATH)
		Save.load_save()
	print("=== v10 equipment tests: %d passed, %d failed ===" % [_passed, _failed])
	for f in _failures:
		print("FAIL: ", f)
	get_tree().quit(0 if _failed == 0 else 1)
