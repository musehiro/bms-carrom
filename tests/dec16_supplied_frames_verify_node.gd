extends Node
## Dec 16 verify (user 12:12 + 14:13): supplied frames exact by
## real level/XP — LV1-9 own exact frame each (6372-6379 +
## sheet LV.5), then highest supplied tier at/below the level,
## stamped number is the tier (never fake-edited), one chosen
## design per duplicate tier, supplied WORLD #1 for rank 1,
## silver-2/platinum-3 supplied-style frames (old royal frame
## stood out, replaced), transparent centre everywhere,
## top-3 shots are labelled
## SAMPLES (real ranks not live, no fake ranks in game),
## matchmaking bot name only, frame everywhere a profile pic
## shows, photo centred in the hole, sparkle grows with tier.
## Screenshots, NO APK.
## xvfb-run godot --resolution 720x1640 --path . \
##   res://tests/dec16_supplied_frames_verify.tscn -- <outdir>
var OUT := "/tmp/suppliedframes"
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

func _find(root: Node, nm: String) -> Node:
	if root.name == nm:
		return root
	for c in root.get_children():
		var hit := _find(c, nm)
		if hit != null:
			return hit
	return null

func _all_text(root: Node) -> String:
	var out := ""
	if root is Label:
		out += (root as Label).text + "\n"
	elif root is Button:
		out += (root as Button).text + "\n"
	for c in root.get_children():
		out += _all_text(c)
	return out

func _cell(sheet: Control, cx: float, cy: float, pic: float,
		level: int, world_rank: int, caption: String, face_i: int,
		tex_override: Texture2D = null) -> void:
	var cell := Control.new()
	cell.position = Vector2(cx - pic * 0.5, cy - pic * 0.5)
	cell.size = Vector2(pic, pic)
	sheet.add_child(cell)
	var face := TextureRect.new()
	face.name = "FramePhoto"
	face.texture = AvatarCatalog.texture_at(face_i % 20)
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_SCALE
	cell.add_child(face)
	var fr := TextureRect.new()
	fr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fr.stretch_mode = TextureRect.STRETCH_SCALE
	fr.set_anchors_preset(Control.PRESET_FULL_RECT)
	cell.add_child(fr)
	ProfileFrame.apply(fr, cell, level, world_rank)
	if tex_override != null:
		fr.texture = tex_override # duplicate-alt comparison only
	var cap := RoyalUi.label(caption, 20, RoyalUi.GOLD_LIGHT)
	cap.position = Vector2(cx - pic * 0.75, cy + pic * 0.52)
	cap.size = Vector2(pic * 1.5, 30)
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sheet.add_child(cap)

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		OUT = args[0]
	DirAccess.make_dir_recursive_absolute(OUT)
	var snap := {}
	for k in ["player_name", "xp", "coins", "tutorial_seen",
			"world_rank", "matches_played"]:
		snap[k] = Save.get(k)
	Save.player_name = "Buddhika"
	Save.xp = 56 * 500 + 100 # Lv 57 -> LV.50 frame
	Save.coins = 125000
	Save.tutorial_seen = true
	Save.world_rank = 0 # real rank not live yet

	# --- tier mapping: highest supplied tier at/below level ---
	var expect := {1: 1, 2: 2, 3: 3, 4: 4, 5: 5, 6: 6, 7: 7,
		8: 8, 9: 9, 10: 10, 14: 10, 15: 15,
		19: 15, 20: 20, 24: 20, 25: 25, 29: 25, 30: 30, 34: 30,
		35: 35, 39: 35, 40: 40, 44: 40, 45: 45, 49: 45, 50: 50,
		57: 50, 59: 50, 60: 60, 69: 60, 70: 70, 79: 70, 80: 80,
		89: 80, 90: 90, 99: 90, 100: 100, 150: 100}
	var map_ok := true
	for lv in expect:
		if ProfileFrame.tier_level(lv) != expect[lv]:
			map_ok = false
	_check("real level -> highest supplied tier at/below", map_ok)
	# One chosen design per tier, exact texture (LV.5 = sheet's
	# gold/red design matching the LV.4/LV.6 sequence).
	var tex_ok := true
	var seen := {}
	for lv in [1, 2, 3, 4, 6, 7, 8, 9, 10, 15, 20, 25, 30, 35,
			40, 45, 50, 60, 70, 80, 90, 100]:
		var p := ProfileFrame.texture_for(lv).resource_path
		if p != "res://art/frames_dec16/lv%d.png" % lv or seen.has(p):
			tex_ok = false
		seen[p] = true
	if ProfileFrame.texture_for(5).resource_path \
			!= "res://art/frames_dec16/lv5_alt.png":
		tex_ok = false
	_check("LV1-9 exact + chosen tier textures, no mix", tex_ok)
	_check("missing tiers keep stamped tier, exact level text kept",
		ProfileFrame.frame_name(57) == "LV.50"
		and ProfileFrame.frame_name(7) == "LV.7")
	# Real XP decides: level = xp/500 + 1, frame follows exactly.
	var xp_ok := true
	for pair in [[0, 1], [499, 1], [500, 2], [1999, 4], [2000, 5],
			[4000, 9], [4499, 9], [4500, 10]]:
		Save.xp = pair[0]
		if Save.level() != pair[1] or ProfileFrame.tier_level(
				Save.level()) != pair[1]:
			xp_ok = false
	Save.xp = 56 * 500 + 100
	_check("real XP -> exact LV1-9 frame (500 XP/level)", xp_ok)
	# Transparent centre on every LV1-9 frame + world #2/#3 base.
	var alpha_ok := true
	for lv in range(1, 10):
		var im := ProfileFrame.texture_for(lv).get_image()
		if im.get_pixel(im.get_width() / 2,
				im.get_height() / 2).a > 0.01:
			alpha_ok = false
	var rim := ProfileFrame.texture_for(40, 2).get_image()
	if rim.get_pixel(rim.get_width() / 2, rim.get_height() / 2).a > 0.01:
		alpha_ok = false
	_check("transparent centre LV1-9 + world 2/3", alpha_ok)
	# --- world ranks ---
	_check("rank 1 = supplied WORLD #1 exact, untinted",
		ProfileFrame.texture_for(40, 1).resource_path
			== "res://art/frames_dec16/world1.png"
		and ProfileFrame.tint_for(40, 1) == Color.WHITE)
	_check("rank 2 silver / 3 platinum supplied-style frames",
		ProfileFrame.texture_for(40, 2).resource_path
			== "res://art/frames_dec16/world2.png"
		and ProfileFrame.texture_for(40, 3).resource_path
			== "res://art/frames_dec16/world3.png"
		and ProfileFrame.tint_for(40, 2) == Color.WHITE
		and ProfileFrame.tint_for(40, 3) == Color.WHITE)
	_check("rank 4+/0 = level frame, no fake rank",
		ProfileFrame.texture_for(40, 4) == ProfileFrame.texture_for(40, 0)
		and ProfileFrame.frame_name(40, 100) == "LV.40")
	_check("searching placeholder = unlabelled supplied gold",
		ProfileFrame.placeholder_texture().resource_path
			== "res://art/frames_dec16/gold_plain.png")
	# --- sparkle grows with tier, ranks most ---
	var mono := true
	var prev := -1
	for lv in [1, 5, 9, 10, 20, 30, 50, 70, 90, 100]:
		if ProfileFrame.sparkle_count(lv) < prev:
			mono = false
		prev = ProfileFrame.sparkle_count(lv)
	_check("sparkle grows with tier, world top-3 most", mono
		and ProfileFrame.sparkle_count(100)
			> ProfileFrame.sparkle_count(1)
		and ProfileFrame.sparkle_count(40, 3) > ProfileFrame.sparkle_count(100)
		and ProfileFrame.sparkle_count(40, 1) > ProfileFrame.sparkle_count(40, 2)
		and ProfileFrame.sparkle_count(40, 2) > ProfileFrame.sparkle_count(40, 3))
	# --- photo centred in each frame's hole, inside holder ---
	var hole_ok := true
	for lv in [5, 25, 50, 80, 100]:
		var r := ProfileFrame.photo_rect(lv, 0, Vector2(200, 200))
		if absf(r.get_center().x - 100.0) > 3.0 \
				or r.position.x < 20.0 or r.end.x > 180.0:
			hole_ok = false
	_check("photo centred in hole, nothing cut", hole_ok)
	# --- bot name only + frame by its level ---
	var BotId = preload("res://scripts/bot_identity.gd")
	var identity: Dictionary = BotId.make_with_index(3, 57, Save.xp)
	var bot_name := String(identity["name"])
	_check("matchmaking bot name only, level fitting",
		not bot_name.to_lower().contains("bot")
		and int(identity["level"]) >= 57 and int(identity["level"]) <= 58)

	var vp := get_viewport().get_visible_rect().size
	# --- chosen tier sheet: all 15 + world top-3 SAMPLES ---
	var sheet := Control.new()
	sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(sheet)
	RoyalUi.page_bg(sheet)
	var title := RoyalUi.label("YOUR FRAMES BY LEVEL", 38, RoyalUi.GOLD_LIGHT)
	title.position = Vector2(0, 30)
	title.size = Vector2(vp.x, 52)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sheet.add_child(title)
	var levels := [1, 2, 3, 4, 5, 6, 7, 8, 9, 12, 27, 57, 85, 100, 100]
	var cols := 3
	var cell_w := vp.x / float(cols)
	var rows := 6
	var cell_h := (vp.y - 110.0) / float(rows)
	var pic := minf(cell_w, cell_h) * 0.78
	for i in range(levels.size()):
		var lv: int = levels[i]
		_cell(sheet, cell_w * (float(i % cols) + 0.5),
			100.0 + cell_h * (float(i / cols) + 0.44), pic, lv, 0,
			"Lv %d player" % lv, i)
	for j in range(3):
		_cell(sheet, cell_w * (float(j) + 0.5),
			100.0 + cell_h * (5.44), pic, 40, j + 1,
			"WORLD #%d sample" % (j + 1), 15 + j)
	await _shot("tiers-chosen.png")
	sheet.queue_free()
	await _frames(3)
	# --- duplicates: chosen (left) vs other design (right) ---
	sheet = Control.new()
	sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(sheet)
	RoyalUi.page_bg(sheet)
	title = RoyalUi.label("CHOSEN  |  OTHER DESIGN", 34, RoyalUi.GOLD_LIGHT)
	title.position = Vector2(0, 30)
	title.size = Vector2(vp.x, 52)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sheet.add_child(title)
	var dups := [5, 30, 60, 80, 90]
	cell_h = (vp.y - 110.0) / 5.0
	pic = minf(vp.x / 2.0, cell_h) * 0.80
	for i in range(dups.size()):
		var lv: int = dups[i]
		var cy := 100.0 + cell_h * (float(i) + 0.44)
		_cell(sheet, vp.x * 0.25, cy, pic, lv, 0,
			"LV.%d chosen" % lv, i)
		_cell(sheet, vp.x * 0.75, cy, pic, lv, 0,
			"LV.%d other" % lv, i,
			load("res://art/frames_dec16/lv5.png") if lv == 5
			else load("res://art/frames_dec16/lv%d_alt.png" % lv))
	await _shot("duplicates-chosen-vs-other.png")
	sheet.queue_free()
	await _frames(3)
	# --- home plate frame (Lv57 -> LV.50) ---
	var home := HomeDec11.new()
	add_child(home)
	await _frames(10)
	home.refresh()
	await _frames(5)
	var hov = _find(home, "HomeLevelFrame")
	_check("home plate LV.50 frame at Lv57, exact LV text kept",
		hov != null and String(hov.get_meta("tier_name")) == "LV.50"
		and _all_text(home).contains("LV 57"), _all_text(home))
	await _shot("home-frame.png")
	home.queue_free()
	await _frames(3)
	# --- profile page frame ---
	var prof := ProfileScreen.new()
	add_child(prof)
	await _frames(12)
	var pov = _find(prof, "LevelFrameOverlay")
	_check("profile page LV.50 frame at Lv57",
		pov != null and String(pov.get_meta("tier_name")) == "LV.50")
	await _shot("profile-frame.png")
	prof.queue_free()
	await _frames(3)
	# --- VS: me Lv57, bot name only with its level frame ---
	var vs := VsPairingScreen.new()
	vs.setup_search("Buddhika", 57, 2, 1, "classic", Save.world_rank)
	add_child(vs)
	await _frames(10)
	vs.show_found({"mode": "2p", "opponent": bot_name,
		"opp_level": identity["level"], "you_break": true,
		"opp_stake": 5000, "players": [
			{"id": "me", "name": "Buddhika", "level": 57,
				"stake": 5000, "seat": 0},
			{"id": "opp", "name": bot_name,
				"level": identity["level"], "stake": 5000, "seat": 1,
				"avatar_id": identity["avatar_id"],
				"flag_kind": identity["flag_kind"],
				"flag_stripes": identity["flag_stripes"],
				"flag_vertical": identity["flag_vertical"]}]})
	await _frames(10)
	var t := _all_text(vs).to_lower()
	_check("VS bot name only, no BOT/World Tour text",
		vs._right_cards[0]["name_label"].text == bot_name
		and not t.contains("bot") and not t.contains("world tour"))
	_check("VS frames by real level (me 57, bot own level)",
		vs._left_cards[0]["view"].level == 57
		and vs._right_cards[0]["view"].level == int(identity["level"])
		and vs._right_cards[0]["view"].world_rank == 0)
	await _shot("vs-frames.png")
	vs.queue_free()
	await _frames(3)
	# --- match HUD frames + popup ---
	var m := MatchScreen.new()
	m.setup("tour", int(identity["difficulty"]), 1, bot_name,
		int(identity["level"]), null, 0, 5000, 5000, false, false,
		"classic", identity)
	m.pot_from_pairing = 10000
	add_child(m)
	await _frames(20)
	_check("HUD bot name only, frames by level",
		(_find(m, "OppName") as Label).text == bot_name
		and m._opp_frame_overlay != null
		and int(m._opp_frame_overlay.get_meta("level"))
			== int(identity["level"])
		and String(m._my_frame_overlay.get_meta("tier_name")) == "LV.50")
	await _shot("match-hud-frames.png")
	(_find(m, "ProfileTapOpp") as Button).pressed.emit()
	await _frames(10)
	_check("popup bot name only, exact level text",
		(_find(m, "ProfileName") as Label).text == bot_name
		and _all_text(m).contains("LEVEL %d" % int(identity["level"])))
	await _shot("popup-frame.png")
	m.queue_free()
	await _frames(3)
	# --- leaderboard rows: top-3 SAMPLE frames + unranked level ---
	var lb := LeaderboardDec13.new()
	add_child(lb)
	await _frames(8)
	var host := Control.new()
	host.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(host)
	RoyalUi.page_bg(host)
	var lt := RoyalUi.label("LEADERBOARD (top-3 samples)", 32,
		RoyalUi.GOLD_LIGHT)
	lt.position = Vector2(0, 40)
	lt.size = Vector2(vp.x, 48)
	lt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	host.add_child(lt)
	var row_data := [["1", "SampleOne", 85], ["2", "SampleTwo", 80],
		["3", "SampleThree", 75], ["—", "Buddhika", 57]]
	for i in range(row_data.size()):
		var row: Control = lb._row(row_data[i][0], row_data[i][1],
			row_data[i][2], 9000 - i * 1000, i == 3, vp.x - 80.0)
		row.position = Vector2(40, 130 + i * 170)
		host.add_child(row)
	await _frames(5)
	var rov = _find(host, "LevelFrameOverlay")
	_check("leaderboard #1 row WORLD #1 frame (sample)",
		rov != null and String(rov.get_meta("tier_name")) == "WORLD #1")
	await _shot("leaderboard-frames-sample.png")
	host.queue_free()
	lb.queue_free()
	await _frames(3)

	for k in snap:
		Save.set(k, snap[k])
	Save.save()
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
