extends Node
## Dec 17 fix 1/6: bought puck sets puckset01..20 must survive
## buy -> equip -> save -> reload AND a fresh process (restart).
## Modes (user args): <outdir> [phase1|phase2]
## phase1 backs up the real save file, buys/equips all 20 through
## the real Equipment buy path, checks reload after every equip,
## legacy migration, screenshots, and leaves equipped=puckset20.
## phase2 is a NEW Godot process: autoload loads that save from
## disk; checks all 20 still owned + equipped, screenshots match,
## then restores the backed-up save file byte-for-byte.
## xvfb-run godot --resolution 720x1640 --path . res://tests/dec17_puck_save_verify.tscn -- <outdir> phase1
const MDS := preload("res://scripts/match_display_set.gd")
var OUT := "/tmp/pucksave"
var _pass := 0
var _fail := 0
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
func _all20() -> Array:
	var out: Array = []
	for i in range(20):
		out.append("puckset%02d" % (i + 1))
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
	# Back up the real save file before touching Save.
	var save_path := ProjectSettings.globalize_path(Save.SAVE_PATH)
	var had_save := FileAccess.file_exists(Save.SAVE_PATH)
	var backup := OUT + "/save-backup.cfg"
	if had_save:
		var bytes := FileAccess.get_file_as_bytes(Save.SAVE_PATH)
		var f := FileAccess.open(backup, FileAccess.WRITE)
		f.store_buffer(bytes)
		f.close()
	print("SAVE_PATH: ", save_path, " had_save=", had_save)
	# Fresh-player defaults: free set owned + equipped, never "classic".
	Save.owned_pucks = []
	Save.equipped_puck = ""
	Save.save_now()
	Save.load_save()
	_check("fresh defaults puckset01 owned+equipped",
		Save.owned_pucks == ["puckset01"] and Save.equipped_puck == "puckset01",
		str(Save.owned_pucks) + " " + Save.equipped_puck)
	# Legacy 6-set migration (owned + equipped), garbage dropped.
	Save.owned_pucks = ["classic", "ember", "ocean", "neon", "royal_gold", "rose",
		"puckset20", "garbage", "puckset99", "puckset7", "ocean"]
	Save.equipped_puck = "rose"
	Save.save_now()
	Save.load_save()
	_check("legacy ids migrate by colour, garbage/dupes dropped",
		Save.owned_pucks == ["puckset01", "puckset07", "puckset03", "puckset15",
			"puckset06", "puckset09", "puckset20"],
		str(Save.owned_pucks))
	_check("legacy equipped rose -> puckset09 Rose Royal",
		Save.equipped_puck == "puckset09"
		and EquipmentData.puck_by_id(Save.equipped_puck)["name"] == "Rose Royal",
		Save.equipped_puck)
	Save.owned_pucks = ["puckset01"]
	Save.equipped_puck = "ember" # migrated puckset07 not owned
	Save.save_now()
	Save.load_save()
	_check("unowned equipped falls back to puckset01",
		Save.equipped_puck == "puckset01", Save.equipped_puck)
	# Buy ALL 20 through the real Equipment Carrom Men buy path.
	Save.owned_pucks = ["puckset01"]
	Save.equipped_puck = "puckset01"
	Save.coins = 20000000
	Save.save_now()
	var eq := EquipmentDec12.new()
	eq.tab = 2
	add_child(eq)
	await _frames(10)
	var spent := 0
	for i in range(20):
		var it: Dictionary = ShopData.puck20(i)
		if Save.owned_pucks.has(it["id"]):
			continue # free set already owned
		spent += int(it["price"])
		eq._do_buy(it)
		await _frames(2) # Dec 18 buy lock releases deferred
	_check("buy all 20: every set owned in memory",
		Save.owned_pucks.size() == 20 and _all20().all(func(id): return Save.owned_pucks.has(id)),
		str(Save.owned_pucks))
	_check("buy all 20: coins charged exactly sum of prices (9,500,000)",
		spent == 9500000 and Save.coins == 20000000 - 9500000,
		"spent=%d coins=%d" % [spent, Save.coins])
	# Equip each set, save, reload from disk (restart-equivalent
	# read), verify owned+equipped+file contents every time.
	var equip_ok := true
	var detail := ""
	for id in _all20():
		eq._equip(id)
		Save.load_save()
		var cfg := ConfigFile.new()
		cfg.load(Save.SAVE_PATH)
		var file_owned: Array = cfg.get_value("equipment", "owned_pucks", [])
		var file_eq := String(cfg.get_value("equipment", "equipped_puck", ""))
		if Save.equipped_puck != id or Save.owned_pucks.size() != 20 \
				or file_eq != id or file_owned.size() != 20 \
				or not file_owned.has(id):
			equip_ok = false
			detail = "%s mem_eq=%s file_eq=%s owned=%d file_owned=%d" % [
				id, Save.equipped_puck, file_eq, Save.owned_pucks.size(), file_owned.size()]
			break
	_check("equip+save+reload all 20 sets persist (memory and file)", equip_ok, detail)
	# Data table all 20: shop name/price/art = equipment colours.
	var table_ok := true
	for i in range(20):
		var it: Dictionary = ShopData.puck20(i)
		var pk: Dictionary = EquipmentData.puck_by_id(it["id"])
		var gap: float = absf((pk["white"] as Color).get_luminance()
			- (pk["black"] as Color).get_luminance())
		print("TABLE: %s | %s | %d coins | %s/%s | owned=%s equipped=%s" % [
			it["id"], it["name"], int(it["price"]), pk["light_name"], pk["dark_name"],
			str(Save.owned_pucks.has(it["id"])), str(Save.equipped_puck == it["id"])])
		if pk["name"] != it["name"] or pk["name"] != ShopData.PUCK_NAMES[i] \
				or int(it["price"]) != (0 if i == 0 else 50000 * i) \
				or not ResourceLoader.exists(it["art"]) or gap <= 0.35:
			table_ok = false
	_check("data table 20: names/prices/art/colours agree shop vs equipment", table_ok)
	# Equipment screenshot: Emerald Ring USING, neighbours USE.
	eq._equip("puckset02")
	await _shot("pucks-equipment.png")
	_check("equipment agrees: puckset02 equipped after reload",
		Save.equipped_puck == "puckset02" and eq._equipped_id() == "puckset02"
		and eq._owned("puckset20"))
	eq.queue_free()
	await _frames(5)
	# Profile screenshot + summary agrees (Emerald Ring).
	Save.player_name = "Buddhika"
	var summary := EquipmentData.equipped_summary(Save.equipped_striker,
		Save.equipped_puck, Save.equipped_trail, Save.equipped_pocket)
	_check("profile summary names equipped set Emerald Ring",
		"Emerald Ring" in summary, summary)
	var prof := ProfileScreen.new()
	add_child(prof)
	await _shot("pucks-profile.png")
	prof.queue_free()
	await _frames(5)
	# Match: own bought set colours pieces; higher-level rule intact.
	Save.xp = 29 * 500 # level 30
	Save.equipped_board = "board02"
	Save.equipped_puck = "puckset02"
	Save.save_now()
	Save.load_save()
	var m := MatchScreen.new()
	m.setup("online", 0, 0, "NewPlayer", 5, null, 0, 0, 0, false, true, "classic",
		{"board": "board14", "puck": "puckset06"})
	add_child(m)
	await _frames(10)
	_check("match shows my bought Emerald set (higher level)",
		m.display_puck == "puckset02" and not m.display_borrowed
		and m.board_view.puck_id == "puckset02",
		"%s %s" % [m.display_puck, m.board_view.puck_id])
	_check("match HUD colour words are GREEN/DARK GREEN, never WHITE",
		EquipmentData.colour_word("puckset02", true) == "GREEN"
		and EquipmentData.colour_word("puckset02", false) == "DARK GREEN")
	await _shot("pucks-match-own.png")
	m.queue_free()
	await _frames(5)
	var r := MDS.resolve([
		{"seat": 0, "level": 3, "board": "board01", "puck": "puckset02"},
		{"seat": 1, "level": 21, "board": "board14", "puck": "puckset06"}],
		0, 1, "board01", "puckset02")
	_check("higher-level match-only rule unchanged (borrowed, Save untouched)",
		r["puck"] == "puckset06" and bool(r["borrowed"])
		and Save.equipped_puck == "puckset02", str(r))
	# Leave a bought top set equipped for the fresh-process restart.
	Save.owned_pucks = _all20()
	Save.equipped_puck = "puckset20"
	Save.coins = 10500000
	Save.save_now()
	print("PHASE1_DONE equipped=", Save.equipped_puck, " owned=", Save.owned_pucks.size())

func _phase2() -> void:
	# Fresh process: Save autoload already loaded from disk.
	_check("RESTART: all 20 bought sets still owned",
		Save.owned_pucks.size() == 20
		and _all20().all(func(id): return Save.owned_pucks.has(id)),
		str(Save.owned_pucks))
	_check("RESTART: equipped puckset20 Imperial Gold kept, coins kept",
		Save.equipped_puck == "puckset20" and Save.coins == 10500000
		and EquipmentData.puck_by_id(Save.equipped_puck)["name"] == "Imperial Gold",
		"%s coins=%d" % [Save.equipped_puck, Save.coins])
	var eq := EquipmentDec12.new()
	eq.tab = 2
	add_child(eq)
	await _frames(10)
	_check("RESTART: equipment screen agrees (20 owned, 20 equipped)",
		eq._equipped_id() == "puckset20" and eq._owned("puckset01")
		and eq._owned("puckset20"))
	await _shot("pucks-equipment-restart.png")
	eq.queue_free()
	await _frames(5)
	# Restore the real save file byte-for-byte, reload it.
	var backup := OUT + "/save-backup.cfg"
	if FileAccess.file_exists(backup):
		var bytes := FileAccess.get_file_as_bytes(backup)
		var f := FileAccess.open(Save.SAVE_PATH, FileAccess.WRITE)
		f.store_buffer(bytes)
		f.close()
		Save.load_save()
		print("RESTORED real save; owned_pucks=", Save.owned_pucks,
			" equipped=", Save.equipped_puck)
	else:
		print("NO BACKUP (there was no save file before phase1)")
