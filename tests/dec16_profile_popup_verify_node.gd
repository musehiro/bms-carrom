extends Node
## Dec 16 verify (user 10:00-10:03): tapping a profile pic
## opens the BIG profile panel exactly like his reference
## video (his elements: frame/pills/star/segments/coin/gem),
## the board sits edge-to-edge big, and the disc glow hugs
## the disc. Screenshots at 720x1640 and 360x640.
## Screenshots, NO APK.
## xvfb-run godot --resolution 720x1640 --path . \
##   res://tests/dec16_profile_popup_verify.tscn -- <outdir>
var OUT := "/tmp/profilepopup"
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

func _count_named(root: Node, nm: String) -> int:
	var n := 1 if root.name == nm else 0
	for c in root.get_children():
		n += _count_named(c, nm)
	return n

func _label(root: Node, nm: String) -> Label:
	return _find(root, nm) as Label

func _centred(l: Label) -> bool:
	return l != null and l.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		OUT = args[0]
	DirAccess.make_dir_recursive_absolute(OUT)
	# Snapshot the real save; every seeded field is restored below.
	var snap := {"player_name": Save.player_name, "xp": Save.xp,
		"coins": Save.coins, "matches_played": Save.matches_played,
		"matches_won": Save.matches_won,
		"queens_covered": Save.queens_covered,
		"win_streak": Save.win_streak,
		"best_win_streak": Save.best_win_streak,
		"total_coins_pocketed": Save.total_coins_pocketed,
		"tutorial_seen": Save.tutorial_seen,
		"pending_stake": Save.pending_stake,
		"total_match_winnings": Save.total_match_winnings,
		"gems": Save.gems, "equipped_striker": Save.equipped_striker,
		"equipped_puck": Save.equipped_puck}
	Save.player_name = "Buddhika"
	Save.xp = 24 * 500 + 240 # Lv 25, 240/500 into the level
	Save.coins = 125000
	Save.matches_played = 180
	Save.matches_won = 96
	Save.queens_covered = 21
	Save.win_streak = 2
	Save.best_win_streak = 6
	Save.total_coins_pocketed = 812
	Save.tutorial_seen = true
	Save.total_match_winnings = 4400
	Save.gems = 25
	Save.equipped_striker = "striker01"
	Save.equipped_puck = "puckset01"
	var BotId = preload("res://scripts/bot_identity.gd")
	var identity: Dictionary = BotId.make_with_index(3, 25, Save.xp)
	# Persona stats are stable and sane at every XP.
	var stable := true
	for xp in [0, 20, 500, 12240, 50000]:
		var a: Dictionary = MatchScreen.new()._persona_stats("Seed1", xp)
		var b: Dictionary = MatchScreen.new()._persona_stats("Seed1", xp)
		if a != b or int(a["wins"]) > int(a["matches"]) \
				or int(a["matches"]) < 1:
			stable = false
	_check("persona stats stable, wins <= matches", stable)
	# --- match vs matchmaking-bot persona, my break ---
	var m := MatchScreen.new()
	m.setup("tour", int(identity["difficulty"]), 1,
		String(identity["name"]), int(identity["level"]), null, 0,
		5000, 5000, false, false, "classic", identity)
	m.pot_from_pairing = 10000
	add_child(m)
	await _frames(20)
	var vp := get_viewport().get_visible_rect().size
	var panel_rect: Rect2 = m._opp_panel.get_global_rect()
	_check("match HUD panel centred", absf(panel_rect.get_center().x
		- vp.x * 0.5) < 2.0, str(panel_rect))
	var turn_rect: Rect2 = m._turn_pill.get_global_rect()
	_check("turn pill centred", absf(turn_rect.get_center().x
		- vp.x * 0.5) < 2.0, str(turn_rect))
	var tap_opp := _find(m, "ProfileTapOpp") as Button
	var tap_me := _find(m, "ProfileTapMe") as Button
	_check("both profile pics tappable", tap_opp != null and tap_me != null)
	# Board edge-to-edge big (Dec 16 10:02): image fills the
	# width with only a few px margin, centred, nothing cut.
	var board_img := _find(m, "BoardImage") as Control
	var brect := board_img.get_global_rect()
	_check("board close to both edges, centred",
		brect.position.x <= 6.0 and brect.end.x >= vp.x - 6.0
		and absf(brect.get_center().x - vp.x * 0.5) < 2.0
		and brect.size.x > 690.0, str(brect))
	# Dec 17 fix 4: compare against the REAL slider strip top (the
	# old <960 pin predated the Dec 16 edge-to-edge board + drop;
	# board bottom is 1010 and the strip now starts below it).
	var slider := _find(m, "StrikerSlider") as Control
	_check("board bottom clears slider strip",
		slider != null and brect.end.y < slider.get_global_rect().position.y,
		"board_end=%s strip_top=%s" % [str(brect.end.y),
			str(slider.get_global_rect().position.y) if slider != null else "?"])
	# Finger conversion round-trips through the shared inverse,
	# BOARD_DROP included (the old formula omitted it: off by 64).
	var probe := Vector2(123, 456)
	var back: Vector2 = m._to_screen_pos(m._to_board_pos(probe))
	_check("input conversion round-trips", back.distance_to(probe) < 0.01,
		str(back))
	# Disc glow tight to the disc (Dec 16 10:03).
	var gr := BoardView.striker_glow_radii(17.0)
	_check("glow never >4px past disc edge",
		float(gr["halo"]) <= 21.0 and float(gr["aura_max"]) <= 21.0
		and float(gr["rim"]) <= 18.5, str(gr))
	await _shot("match-board-edge.png")
	# --- opponent popup ---
	tap_opp.pressed.emit()
	await _frames(10)
	tap_opp.pressed.emit() # second tap must not stack a window
	await _frames(5)
	_check("one popup only, never stacked",
		_count_named(m, "ProfilePopup") == 1)
	var win := _find(m, "ProfileWindow") as Control
	var win_rect: Rect2 = win.get_global_rect()
	_check("popup window exact screen centre",
		win_rect.get_center().distance_to(vp * 0.5) < 2.0, str(win_rect))
	_check("popup is the big video panel, inside screen",
		win_rect.size.x >= vp.x - 40.0
		and win_rect.position.x >= 0.0 and win_rect.end.x <= vp.x
		and win_rect.position.y >= 0.0 and win_rect.end.y <= vp.y,
		str(win_rect))
	for nm2 in ["ProfileNoClub", "ProfileStrikerName",
			"ProfilePuckName", "ProfilePuckCluster",
			"ProfileWinnings", "ProfileScroll"]:
		_check("video panel has " + nm2, _find(m, nm2) != null)
	var nm := _label(m, "ProfileName")
	_check("opp popup name only, never Bot", nm != null
		and nm.text == String(identity["name"])
		and not nm.text.to_lower().contains("bot"), nm.text if nm else "?")
	var lv := _label(m, "ProfileLevel")
	_check("opp rank + level like video", lv != null
		and lv.text.begins_with("RANK: ")
		and lv.text.ends_with("LEVEL %d" % int(identity["level"])),
		lv.text if lv else "?")
	var xpl := _label(m, "ProfileXp")
	_check("opp XP bar numbers like video", xpl != null
		and xpl.text == "%d/500" % (int(identity["xp"]) % 500),
		xpl.text if xpl else "?")
	var mpl := _label(m, "ProfileMatches")
	var wl := _label(m, "ProfileWins")
	_check("opp games won + win rate numeric", mpl != null
		and wl != null and mpl.text.begins_with("GAMES WON: ")
		and not mpl.text.contains("—")
		and wl.text.begins_with("WIN RATE: ")
		and not wl.text.contains("—"),
		(mpl.text if mpl else "?") + " | " + (wl.text if wl else "?"))
	_check("opp total winnings numeric, no balance row",
		_label(m, "ProfileWinnings").text.begins_with(
			"TOTAL WINNINGS: ")
		and not _label(m, "ProfileWinnings").text.contains("—")
		and _find(m, "ProfileBalanceCoins") == null)
	var ach0 := _label(m, "ProfileAchievement0")
	var ach1 := _label(m, "ProfileAchievement1")
	_check("opp medals listed centred", _centred(
		_label(m, "ProfileAchievementsHead")) and _centred(ach0)
		and ach1 != null, ach0.text if ach0 else "?")
	var pic := _find(m, "ProfilePic") as Control
	_check("popup pic left in header like video", pic != null
		and pic.get_global_rect().position.x < win_rect.get_center().x
		and pic.get_global_rect().position.x >= win_rect.position.x)
	var close_btn := _find(m, "ProfileClose") as Button
	_check("CLOSE button present", close_btn != null
		and close_btn.text == "CLOSE")
	await _shot("popup-opponent.png")
	var sc := _find(m, "ProfileScroll") as ScrollContainer
	sc.scroll_vertical = 100000
	await _shot("popup-opponent-bottom.png")
	close_btn.pressed.emit()
	await _frames(5)
	_check("CLOSE button closes popup", _find(m, "ProfilePopup") == null)
	# --- my popup: the real Save numbers ---
	tap_me.pressed.emit()
	await _frames(10)
	_check("my popup name + level", _label(m, "ProfileName").text == "Buddhika"
		and _label(m, "ProfileLevel").text.ends_with("LEVEL 25"))
	_check("my XP real", _label(m, "ProfileXp").text == "240/500")
	_check("my games + win rate real", _label(m, "ProfileMatches").text
		== "GAMES WON: 96 OUT OF 180" and _label(m, "ProfileWins").text
		== "WIN RATE: 53%", _label(m, "ProfileWins").text)
	_check("my winnings + balance real, coin/gem centred rows",
		_label(m, "ProfileWinnings").text == "TOTAL WINNINGS: 4400"
		and int(_label(m, "ProfileBalanceCoins").text) > 0
		and _label(m, "ProfileBalanceGems").text == "25")
	_check("my striker + pucks cards real",
		_label(m, "ProfileStrikerName").text == "GOLDEN SUN"
		and _label(m, "ProfilePuckName").text == "CLASSIC ROYAL")
	var ach_text := ""
	for i in range(6):
		var al := _label(m, "ProfileAchievement%d" % i)
		if al != null:
			ach_text += al.text + " | "
			_check("my achievement line %d centred" % i, _centred(al))
	_check("my achievements from real counters",
		ach_text.contains("Hat-Trick") and ach_text.contains("Pocket the Queen")
		and ach_text.contains("First Win")
		and ach_text.contains("Sharpshooter"), ach_text)
	await _shot("popup-me.png")
	# Red X closes too.
	var red_x := _find(m, "ProfileRedX") as Button
	_check("red X present", red_x != null)
	red_x.pressed.emit()
	await _frames(5)
	_check("red X closes popup", _find(m, "ProfilePopup") == null)
	# --- BOT mode persona (fresh match, as the game builds it) ---
	m.queue_free()
	await _frames(5)
	m = MatchScreen.new()
	m.setup("solo", 3, 0, "BOT", 4, null, 0, 0, 0, true, false, "classic")
	add_child(m)
	await _frames(15)
	tap_opp = _find(m, "ProfileTapOpp") as Button
	tap_opp.pressed.emit()
	await _frames(10)
	_check("BOT popup reads BOT only, numeric details",
		_label(m, "ProfileName").text == "BOT"
		and not _label(m, "ProfileMatches").text.contains("—")
		and _label(m, "ProfileLevel").text.ends_with("LEVEL 4"))
	await _shot("popup-bot.png")
	# Tap outside the window closes it.
	var dim := _find(m, "ProfilePopup") as ColorRect
	var ev := InputEventMouseButton.new()
	ev.pressed = true
	ev.position = Vector2(8, 8)
	dim.emit_signal("gui_input", ev)
	await _frames(5)
	_check("tap outside closes popup", _find(m, "ProfilePopup") == null)
	# --- real online opponent: only name + level are shared ---
	m.mode = "online"
	m.opponent_name = "RealPlayer"
	m.opponent_level = 12
	tap_opp.pressed.emit()
	await _frames(10)
	_check("online opp honest unknown details",
		_label(m, "ProfileName").text == "RealPlayer"
		and _label(m, "ProfileLevel").text.ends_with("LEVEL 12")
		and _label(m, "ProfileXp").text == "—/500"
		and _label(m, "ProfileMatches").text == "GAMES WON: —"
		and _label(m, "ProfileWinnings").text
			== "TOTAL WINNINGS: —"
		and _label(m, "ProfileAchievement0").text
			== "DETAILS NOT SHARED YET")
	(_find(m, "ProfileClose") as Button).pressed.emit()
	await _frames(5)
	m.queue_free()
	await _frames(5)
	# --- 4p top pic tappable too ---
	var m4 := MatchScreen.new()
	m4.setup_4p([
		{"name": "Buddhika", "level": 25, "stake": 0, "seat": 0},
		{"name": "Amal", "level": 20, "stake": 0, "seat": 1},
		{"name": "Nimal", "level": 22, "stake": 0, "seat": 2},
		{"name": "Saman", "level": 18, "stake": 0, "seat": 3}],
		0, 0, null, true, "classic")
	add_child(m4)
	await _frames(15)
	var tap4 := _find(m4, "ProfileTap4_2") as Button # v14.13: 4P taps are per-slot ProfileTap4_<slot>
	_check("4p top profile pic tappable", tap4 != null)
	tap4.pressed.emit()
	await _frames(10)
	_check("4p popup shows that player", _label(m4, "ProfileName") != null
		and _label(m4, "ProfileName").text == "Amal"
		and _label(m4, "ProfileLevel").text.ends_with("LEVEL 20"))
	(_find(m4, "ProfileClose") as Button).pressed.emit()
	await _frames(5)
	await _shot("match-4p-board.png")
	await _frames(5)
	m4.queue_free()
	await _frames(5)
	# Restore the real save exactly.
	for k in snap:
		Save.set(k, snap[k])
	Save.save()
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
