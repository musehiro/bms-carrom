extends Node
## Dec 17 avatars (user): cartoon icons ONLY, 80 total — cute 20
## FREE for anyone, epic 60 unlocking ONE every 10 levels
## (epic_01 Lv10 ... epic_60/fiercest Lv600, never batches),
## locked picker shows the exact required level, his supplied
## frame wraps the icon, select pop/sound + save + restart,
## Google/uploaded photos kept, face pool removed, matchmaking
## bot wears an icon unlocked at its level (random name+flag,
## XP equal/+10/+12/+20, name only, normal rewards, one claimed
## identity one match), direct BOT stays BOT. NO APK.
## xvfb-run godot --resolution 720x1640 --path . \
##   res://tests/dec17_avatars_verify.tscn -- <outdir>
var OUT := "/tmp/avatars"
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

func _all(root: Node, out: Array) -> void:
	out.append(root)
	for c in root.get_children():
		if not c.is_queued_for_deletion():
			_all(c, out)

func _shot(nm: String) -> void:
	await _frames(25)
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + "/" + nm)
	print("SHOT: ", nm, " ", img.get_size())

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		OUT = args[0]
	DirAccess.make_dir_recursive_absolute(OUT)
	_run()

func _run() -> void:
	var had_save := FileAccess.file_exists(Save.SAVE_PATH)
	var saved := PackedByteArray()
	if had_save:
		saved = FileAccess.get_file_as_bytes(Save.SAVE_PATH)
	var had_google_cache := FileAccess.file_exists(Save.GOOGLE_AVATAR_CACHE)
	var google_cache := PackedByteArray()
	if had_google_cache:
		google_cache = FileAccess.get_file_as_bytes(Save.GOOGLE_AVATAR_CACHE)
	print("VIEWPORT: ", get_viewport().get_visible_rect().size)

	# ---- 1 catalog + unlock rule boundaries
	_check("80 icons, 20 cute + 60 epic, 80 names",
		AvatarCatalog.COUNT == 80 and AvatarCatalog.CUTE_COUNT == 20
		and AvatarCatalog.EPIC_COUNT == 60 and AvatarCatalog.NAMES.size() == 80)
	_check("ids in picker order cute_01..20 then epic_01..60",
		AvatarCatalog.id_at(0) == "cute_01" and AvatarCatalog.id_at(19) == "cute_20"
		and AvatarCatalog.id_at(20) == "epic_01" and AvatarCatalog.id_at(79) == "epic_60"
		and AvatarCatalog.index_of("epic_60") == 79
		and AvatarCatalog.index_of("google") == -1)
	_check("unlock levels: cute free, epic one per 10 levels to Lv600",
		AvatarCatalog.unlock_level_of("cute_20") == 0
		and AvatarCatalog.unlock_level_of("epic_01") == 10
		and AvatarCatalog.unlock_level_of("epic_02") == 20
		and AvatarCatalog.unlock_level_of("epic_03") == 30
		and AvatarCatalog.unlock_level_of("epic_40") == 400
		and AvatarCatalog.unlock_level_of("epic_41") == 410
		and AvatarCatalog.unlock_level_of("epic_60") == 600)
	_check("Lv9: 20 free only, epic_01 locked",
		AvatarCatalog.unlocked_count(9) == 20
		and not AvatarCatalog.is_unlocked("epic_01", 9)
		and AvatarCatalog.is_unlocked("cute_20", 9))
	_check("Lv10: exactly one epic (21), epic_02 still locked",
		AvatarCatalog.unlocked_count(10) == 21
		and AvatarCatalog.is_unlocked("epic_01", 10)
		and not AvatarCatalog.is_unlocked("epic_02", 10))
	_check("Lv19: still 21 (no batch), Lv20: 22",
		AvatarCatalog.unlocked_count(19) == 21
		and AvatarCatalog.unlocked_count(20) == 22)
	_check("Lv599: 79, fiercest locked; Lv600: all 80",
		AvatarCatalog.unlocked_count(599) == 79
		and not AvatarCatalog.is_unlocked("epic_60", 599)
		and AvatarCatalog.unlocked_count(600) == 80
		and AvatarCatalog.is_unlocked("epic_60", 600)
		and AvatarCatalog.unlocked_count(5000) == 80)
	var tex_ok := true
	var alpha_ok := true
	for i in range(80):
		var tex := AvatarCatalog.texture_at(i)
		if tex == null:
			tex_ok = false
			continue
		var img := tex.get_image()
		# transparent corners (circular/spiked art, no white box)
		if img.get_pixel(2, 2).a > 0.05 or img.get_pixel(img.get_width() - 3, 2).a > 0.05:
			alpha_ok = false
	_check("all 80 icon textures load", tex_ok)
	_check("all 80 transparent corners (no white box)", alpha_ok)
	_check("face pool removed from the game",
		not DirAccess.dir_exists_absolute("res://art/bot_faces")
		and not DirAccess.dir_exists_absolute("res://art/bot_avatars"))
	_check("peer locked epic refused, unlocked accepted",
		AvatarCatalog.validated_peer_id("epic_60", 10) == ""
		and AvatarCatalog.validated_peer_id("epic_01", 10) == "epic_01"
		and AvatarCatalog.validated_peer_id("junk", 600) == "")

	# ---- 2 save / select / restart / google+uploaded kept
	Save.player_name = "Bm"
	Save.world_rank = 0
	Save.avatar_url = ""
	Save.avatar_upload_path = ""
	Save.avatar_id = ""
	Save.xp = 8 * 500 # Lv9
	Save.save_now()
	_check("Lv9 auto avatar = free cute_01, locked epic refused",
		Save.effective_avatar_id() == "cute_01"
		and not Save.set_avatar_id("epic_01")
		and Save.avatar_id == "")
	_check("Lv9 free cute selectable + persists over reload",
		Save.set_avatar_id("cute_07") and Save.effective_avatar_id() == "cute_07")
	Save.load_save()
	_check("choice survives restart (reload)", Save.avatar_id == "cute_07")
	Save.xp = 9 * 500 # Lv10
	_check("Lv10 epic_01 selectable, epic_02 refused",
		Save.set_avatar_id("epic_01") and not Save.set_avatar_id("epic_02")
		and Save.avatar_id == "epic_01")
	# Google photo kept: url + cached picture, pickable after icons
	var png := FileAccess.get_file_as_bytes("res://art/avatars_dec17/avatar_02.png")
	var gf := FileAccess.open(Save.GOOGLE_AVATAR_CACHE, FileAccess.WRITE)
	gf.store_buffer(png)
	gf.close()
	Save.avatar_url = "https://example.invalid/google-photo.png"
	Save.save_now()
	_check("google photo pickable + texture from cache",
		Save.set_avatar_id("google")
		and RoyalUi.avatar_texture("google") != null)
	_check("choosing an icon keeps the google photo pickable",
		Save.set_avatar_id("cute_03") and Save.avatar_url != ""
		and Save.set_avatar_id("google"))
	# Uploaded photo kept the same way
	var up_path := "user://uploaded_avatar_test.png"
	var uf := FileAccess.open(up_path, FileAccess.WRITE)
	uf.store_buffer(png)
	uf.close()
	Save.avatar_upload_path = up_path
	Save.save_now()
	_check("uploaded photo pickable + kept after icon choice",
		Save.set_avatar_id("uploaded")
		and RoyalUi.avatar_texture("uploaded") != null
		and Save.set_avatar_id("cute_05")
		and Save.set_avatar_id("uploaded"))
	Save.load_save()
	_check("google url + uploaded path + choice survive restart",
		Save.avatar_url != "" and Save.avatar_upload_path == up_path
		and Save.avatar_id == "uploaded")
	_check("shared avatar for opponents is cartoon only",
		Save.shared_avatar_id() == "cute_01")
	DirAccess.remove_absolute(up_path)
	Save.avatar_upload_path = ""
	Save.avatar_url = ""
	Save.avatar_id = "cute_01"
	Save.xp = 24 * 500 # Lv25 for picker shots: epic_01/02 open, rest locked
	Save.save_now()

	# ---- 3 picker UI: 80 cells, locked levels shown, select works
	var prof = preload("res://scripts/profile_screen.gd").new()
	add_child(prof)
	await _frames(15)
	await _shot("profile-header.png")
	prof.call("_set_tab", "avatars")
	await _frames(20)
	var nodes: Array = []
	_all(prof, nodes)
	var cells := 0
	var locked_labels := 0
	var free_labels := 0
	var using_labels := 0
	for n in nodes:
		if n is Button and String(n.name).begins_with("AvatarCell_"):
			cells += 1
		if n is Label:
			if (n as Label).text.begins_with("LOCKED · Lv "):
				locked_labels += 1
			elif (n as Label).text == "FREE":
				free_labels += 1
			elif (n as Label).text == "USING":
				using_labels += 1
	_check("picker shows all 80 cartoon cells in order",
		cells == 80, "cells=%d" % cells)
	_check("Lv25 picker: 19 FREE + 1 USING + 58 locked with exact levels",
		free_labels == 19 and using_labels == 1 and locked_labels == 58,
		"free=%d using=%d locked=%d" % [free_labels, using_labels, locked_labels])
	await _shot("picker-top-free.png")
	var scroll: ScrollContainer = null
	for n in nodes:
		if n is ScrollContainer:
			scroll = n
	_check("picker scrolls inside the frame", scroll != null)
	if scroll != null:
		scroll.scroll_vertical = 1400
		await _frames(15)
		await _shot("picker-epic-locked.png")
		scroll.scroll_vertical = 100000
		await _frames(15)
		await _shot("picker-bottom-lv600.png")
		scroll.scroll_vertical = 0
		await _frames(10)
	var epic2: Button = prof.get_node_or_null("AvatarCell_epic_02") as Button
	if epic2 == null:
		for n in nodes:
			if n is Button and String(n.name) == "AvatarCell_epic_02":
				epic2 = n
	_check("epic_02 cell exists at Lv25", epic2 != null)
	if epic2 != null:
		epic2.pressed.emit()
		await _frames(15)
		_check("tap unlocked epic equips + saves",
			Save.avatar_id == "epic_02" and Save.effective_avatar_id() == "epic_02")
		await _shot("picker-selected-epic02.png")
	var epic60: Button = null
	for n in nodes:
		if is_instance_valid(n) and n is Button and String(n.name) == "AvatarCell_epic_60":
			epic60 = n
	if epic60 != null:
		epic60.pressed.emit()
		await _frames(10)
		_check("tap locked Lv600 icon does not equip",
			Save.avatar_id == "epic_02")
	prof.queue_free()
	await _frames(5)

	# ---- 4 home shows the chosen icon
	var home = preload("res://scripts/home_dec11.gd").new()
	add_child(home)
	await _frames(20)
	var home_pic: TextureRect = home.get("_home_avatar_pic")
	_check("home plate shows chosen epic_02 icon in frame",
		home_pic != null and home_pic.visible and home_pic.texture != null)
	await _shot("home-avatar.png")
	home.queue_free()
	await _frames(5)

	# ---- 5 matchmaking bot identity rules
	var BotId = preload("res://scripts/bot_identity.gd")
	var bot_ok := true
	var xp_ok := true
	for trial in range(60):
		var ident: Dictionary = BotId.make_with_index(trial % 40, 25, 24 * 500)
		if not AvatarCatalog.is_unlocked(String(ident["avatar_id"]), int(ident["level"])):
			bot_ok = false
		if String(ident["name"]).contains("BOT") or ident.has("face_path"):
			bot_ok = false
		if not int(ident["xp"]) - 24 * 500 in [0, 10, 12, 20]:
			xp_ok = false
		if String(ident["flag_kind"]) not in ["india", "usa"]:
			bot_ok = false
	_check("bot icon unlocked at bot level, name+flag, no face/BOT label", bot_ok)
	_check("bot XP equal/+10/+12/+20 only", xp_ok)
	var low: Dictionary = BotId.make_with_index(3, 9, 8 * 500)
	_check("Lv9 bot wears a free cute icon only",
		String(low["avatar_id"]).begins_with("cute_"), String(low["avatar_id"]))
	var high_ok := true
	for trial in range(40):
		var hi: Dictionary = BotId.make_with_index(trial, 600, 599 * 500)
		if not AvatarCatalog.is_unlocked(String(hi["avatar_id"]), int(hi["level"])):
			high_ok = false
	_check("Lv600 bot icon within all 80 unlocked", high_ok)

	# ---- 6 VS + match screens
	Save.xp = 24 * 500
	Save.avatar_id = "epic_02"
	Save.save_now()
	var ident2: Dictionary = BotId.make_with_index(25, Save.level(), Save.xp)
	ident2["is_matchmaking_bot"] = true
	var vs := VsPairingScreen.new()
	vs.set_anchors_preset(Control.PRESET_FULL_RECT)
	vs.setup_search(Save.player_name, Save.level(), 2, 0, "classic", 0)
	add_child(vs)
	await _frames(20)
	await _shot("vs-searching-cartoon.png")
	vs.show_found({"mode": "2p", "opponent": ident2["name"],
		"opp_level": ident2["level"], "you_break": true, "opp_stake": 100,
		"players": [
			{"id": "me", "name": Save.player_name, "level": Save.level(),
				"stake": 100, "seat": 0},
			{"id": "opp", "name": ident2["name"], "level": ident2["level"],
				"stake": 100, "seat": 1, "avatar_id": ident2["avatar_id"],
				"flag_kind": ident2["flag_kind"],
				"flag_stripes": ident2["flag_stripes"],
				"flag_vertical": ident2["flag_vertical"]}]})
	await _frames(20)
	_check("VS opponent name only (no BOT), cartoon icon shown",
		not String(ident2["name"]).contains("BOT")
		and String(vs._right_cards[0]["view"].avatar_id) == String(ident2["avatar_id"])
		and String(vs._left_cards[0]["view"].avatar_id) == "epic_02",
		"mine=%s opp=%s" % [vs._left_cards[0]["view"].avatar_id,
			vs._right_cards[0]["view"].avatar_id])
	await _shot("vs-found-bot-cartoon.png")
	vs.queue_free()
	await _frames(5)

	var m := MatchScreen.new()
	m.setup("tour", int(ident2["difficulty"]), 0, String(ident2["name"]),
		int(ident2["level"]), null, -1, 100, 100, false, false, "classic", ident2)
	add_child(m)
	await _frames(25)
	_check("matchmaking bot match: name only, normal-rewards path",
		m.opponent_is_matchmaking_bot and m._shows_as_online()
		and m._opp_avatar_pic != null and m._opp_avatar_pic.visible
		and m._my_avatar_pic != null and m._my_avatar_pic.visible)
	await _shot("match-bot-cartoon.png")
	m.queue_free()
	await _frames(5)

	var m2 := MatchScreen.new()
	m2.setup("solo", 1, 0, "BOT", 2, null, -1, 0, 0, true, false, "classic")
	add_child(m2)
	await _frames(25)
	_check("direct BOT: label BOT only, cartoon icon, no online rewards",
		m2.opponent_name == "BOT" and not m2.opponent_is_matchmaking_bot
		and not m2._shows_as_online()
		and AvatarCatalog.is_unlocked(
			String(m2.opponent_identity.get("avatar_id", "")), 2))
	await _shot("match-direct-bot.png")
	m2.queue_free()
	await _frames(5)

	# restore real save + google cache byte-for-byte
	if had_save:
		var f := FileAccess.open(Save.SAVE_PATH, FileAccess.WRITE)
		f.store_buffer(saved)
		f.close()
	elif FileAccess.file_exists(Save.SAVE_PATH):
		DirAccess.remove_absolute(Save.SAVE_PATH)
	if had_google_cache:
		var gf2 := FileAccess.open(Save.GOOGLE_AVATAR_CACHE, FileAccess.WRITE)
		gf2.store_buffer(google_cache)
		gf2.close()
	elif FileAccess.file_exists(Save.GOOGLE_AVATAR_CACHE):
		DirAccess.remove_absolute(Save.GOOGLE_AVATAR_CACHE)
	Save.load_save()
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
