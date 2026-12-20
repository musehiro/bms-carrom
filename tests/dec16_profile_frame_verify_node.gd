extends Node
## Dec 16 verify (user): stage card exact centre, matchmaking
## bot NAME ONLY with frame fitting its level, profile round
## frame tiers by level everywhere. Screenshots, NO APK.
## xvfb-run godot --resolution 720x1640 --path . \
##   res://tests/dec16_profile_frame_verify.tscn -- <outdir>
var OUT := "/tmp/profileframe"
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
	await _frames(45)
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + "/" + nm)
	print("SHOT: ", nm, " ", img.get_size())

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		OUT = args[0]
	DirAccess.make_dir_recursive_absolute(OUT)
	# --- tier table: boundaries + more sparkle every tier ---
	# Supplied tiers: LV1-9 exact each, then highest tier at/below.
	var bounds := [[1, 0], [9, 8], [10, 9], [14, 9], [15, 10], [24, 11],
		[25, 12], [49, 16], [50, 17], [59, 17], [99, 21], [100, 22]]
	for b in bounds:
		_check("Lv%d tier %d (%s)" % [b[0], b[1],
			ProfileFrame.tier_name(int(b[0]))],
			ProfileFrame.tier_for_level(int(b[0])) == int(b[1]))
	var prev := -1
	var mono := true
	for lv in [1, 15, 25, 40, 60, 100]:
		if ProfileFrame.sparkle_count(lv) <= prev:
			mono = false
		prev = ProfileFrame.sparkle_count(lv)
	_check("sparkle count grows every tier", mono)
	var texs := {}
	for lv in [1, 15, 25, 40, 60, 100]:
		texs[ProfileFrame.texture_for(lv).resource_path] = true
	_check("every tier supplied texture distinct, untinted",
		texs.size() == 6
		and ProfileFrame.tint_for_level(60) == Color.WHITE)
	# --- bot identity: name only, level fitting, frame fitting ---
	var BotId = preload("res://scripts/bot_identity.gd")
	var name_ok := true
	var level_ok := true
	for idx in range(40):
		for trial in range(10):
			var idn: Dictionary = BotId.make_with_index(idx, 25, 24 * 500)
			var nm := String(idn["name"])
			if nm.to_lower().contains("bot") or nm == "":
				name_ok = false
			if int(idn["level"]) < 25 or int(idn["level"]) > 26:
				level_ok = false
			if ProfileFrame.tier_for_level(int(idn["level"])) != 12:
				level_ok = false
	_check("matchmaking bot name only (400 identities, never Bot)", name_ok)
	_check("bot level fitting Lv25 player + LV.25 frame tier", level_ok)
	# --- stage card exact centre ---
	Save.coins = 125000
	var car := StageCarousel.new()
	car.players = 2
	car.index = 3
	add_child(car)
	await _frames(10)
	var vp := get_viewport().get_visible_rect().size
	var frame: TextureRect = car._frames[3]
	var centre := frame.position + frame.size * 0.5
	_check("stage card centre == screen centre",
		centre.distance_to(vp * 0.5) < 1.5,
		"centre %s vp %s" % [centre, vp])
	await _shot("stage-centre.png")
	car.queue_free()
	await _frames(5)
	# --- tiers sheet screenshot ---
	var sheet := Control.new()
	sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(sheet)
	RoyalUi.page_bg(sheet)
	var title := RoyalUi.label("PROFILE FRAME BY LEVEL", 40, RoyalUi.GOLD_LIGHT)
	title.position = Vector2(0, 70)
	title.size = Vector2(vp.x, 60)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sheet.add_child(title)
	var levels := [3, 15, 25, 40, 60, 100]
	for i in range(levels.size()):
		var lv: int = levels[i]
		var col := i % 2
		var row := i / 2
		var x := 70.0 + col * 330.0
		var y := 190.0 + row * 460.0
		var holder := Control.new()
		holder.position = Vector2(x, y)
		holder.size = Vector2(250, 250)
		sheet.add_child(holder)
		var pic := TextureRect.new()
		pic.name = "FramePhoto"
		pic.texture = AvatarCatalog.texture_at(i * 3)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_SCALE
		pic.position = Vector2(250, 250) * 0.16
		pic.size = Vector2(250, 250) * 0.68
		holder.add_child(pic)
		var fr := TextureRect.new()
		fr.texture = preload("res://art/royal/profile_frame.png")
		fr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		fr.stretch_mode = TextureRect.STRETCH_SCALE
		fr.set_anchors_preset(Control.PRESET_FULL_RECT)
		holder.add_child(fr)
		var ov := ProfileFrame.apply(fr, holder, lv)
		_check("sheet Lv%d overlay tier %d" % [lv,
			ProfileFrame.tier_for_level(lv)],
			int(ov.get_meta("tier")) == ProfileFrame.tier_for_level(lv))
		var cap := RoyalUi.label("Lv %d — %s" % [lv,
			ProfileFrame.tier_name(lv)], 32, RoyalUi.GOLD_LIGHT)
		cap.position = Vector2(x - 40, y + 262)
		cap.size = Vector2(330, 48)
		cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sheet.add_child(cap)
		var sub := RoyalUi.label("%d sparkles" % ProfileFrame.sparkle_count(lv),
			24, RoyalUi.CREAM)
		sub.position = Vector2(x - 40, y + 310)
		sub.size = Vector2(330, 40)
		sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sheet.add_child(sub)
	await _shot("frame-tiers.png")
	sheet.queue_free()
	await _frames(5)
	# --- VS found: bot name only + fitting frame, me Lv25 ---
	Save.player_name = "Buddhika"
	var identity: Dictionary = BotId.make_with_index(3, 25, 24 * 500)
	var vs := VsPairingScreen.new()
	vs.setup_search("Buddhika", 25, 2, 1, "classic")
	add_child(vs)
	await _frames(10)
	vs.show_found({"mode": "2p", "opponent": identity["name"],
		"opp_level": identity["level"], "you_break": true,
		"opp_stake": 5000, "players": [
			{"id": "me", "name": "Buddhika", "level": 25,
				"stake": 5000, "seat": 0},
			{"id": "opp", "name": identity["name"],
				"level": identity["level"], "stake": 5000, "seat": 1,
				"avatar_id": identity["avatar_id"],
				"flag_kind": identity["flag_kind"],
				"flag_stripes": identity["flag_stripes"],
				"flag_vertical": identity["flag_vertical"]}]})
	await _frames(10)
	var opp_card: Dictionary = vs._right_cards[0]
	var opp_av = opp_card["view"]
	var opp_nm: Label = opp_card["name_label"]
	_check("VS opponent shows name only", opp_nm.text == String(identity["name"])
		and not opp_nm.text.to_lower().contains("bot"), opp_nm.text)
	_check("VS bot avatar level fitting", opp_av.level == int(identity["level"]))
	var my_card: Dictionary = vs._left_cards[0]
	_check("VS my avatar level 25", my_card["view"].level == 25)
	await _shot("vs-bot-name-only.png")
	vs.queue_free()
	await _frames(5)
	# --- framed_avatar (friends/leaderboard) carries the tier ---
	var host := Control.new()
	host.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(host)
	var holder2 := RoyalUi.framed_avatar(host, Rect2(100, 100, 200, 200),
		"A", 64, 40)
	var found_ov = holder2.get_node_or_null("LevelFrameOverlay")
	_check("framed_avatar Lv40 overlay LV.40 tier",
		found_ov != null and int(found_ov.get_meta("tier")) == 15)
	host.queue_free()
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
