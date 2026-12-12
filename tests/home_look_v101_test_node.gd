extends Node

## v101-home tests: the home page restyle to the reference video's
## home (screen-video-study §1 01:10 + key frame k_70), with OUR art,
## OUR names and OUR branding — look changed, function unchanged.
##   * Every mode button is present with its target unchanged
##     (mode_flow map + press emits its signal, same as before).
##   * Video style: chunky 3-D tiles (ThreeDButton, lip + gloss),
##     colour-coded by meaning (DISC POOL blue / Carrom green /
##     Freestyle gold / Friends blue / 2v2 teal / World Tour orange /
##     local modes wood — the pinned palette), main label + smaller
##     yellow sub-label, gold corner brackets + faint gold frame,
##     heroes stacked single-column (blue first) with a tilted mini
##     board on each hero's right end.
##   * Tile row: brown/gold tiles with icons, real values, live
##     countdowns ticking (Free Rewards + Lucky Shot).
##   * Top bar: mail button (opens the real invite box) + coins
##     pill + gear; right edge: SPIN wheel (Lucky Shot) + victory
##     chest (chests screen, real ready count).
##   * Bottom nav: 5 tabs, Home in solid gold, Friends badge, and
##     the nav is a FIXED footer (not scrolled content).
##   * Background: the user's own home art, fully visible, no blur
##     overlay anywhere; no fakes (gems show the real Save.gems
##     balance, no CHEST text, no level-gated mode).
## Run headless: godot --headless --path . res://tests/home_look_v101_test.tscn
## Exit 0 = all pass, 1 = any fail.

const SAVE_PATH := "user://bms_carrom_save.cfg"

var _passed := 0
var _failed := 0
var _done := false
var _wait := 0.0
var _orig := {}
var _saved_cfg := ""
var _had_save := false

func _ready() -> void:
	_had_save = FileAccess.file_exists(SAVE_PATH)
	if _had_save:
		_saved_cfg = FileAccess.get_file_as_string(SAVE_PATH)
	_orig = {
		"name": Save.player_name, "coins": Save.coins, "xp": Save.xp,
		"gmail": Save.account_gmail, "verified": Save.account_verified,
		"configured": Supabase.configured,
		"streak": Save.daily_streak, "last_daily": Save.last_daily_claim,
		"ad_count": Save.ad_count_today, "ad_coins": Save.ad_coins_today,
		"ad_prog": Save.ad_tier_progress, "ad_prog_tier": Save.ad_progress_tier,
		"ad_date": Save.ad_date,
		"played": Save.matches_played, "won": Save.matches_won,
		"win_streak": Save.win_streak, "points": Save.match_points,
		"chest_slots": Save.chest_slots.duplicate(),
		"last_spin": Save.last_lucky_spin_at,
		"incoming": Friends.incoming.duplicate(), "outgoing": Friends.outgoing.duplicate(),
	}
	Save.player_name = "Test Player"
	Save.coins = 5432
	Save.xp = 1200
	Save.account_gmail = "test.player@gmail.com"
	Save.account_verified = true
	Supabase.configured = false
	Save.daily_streak = 1
	Save.last_daily_claim = ""
	Save.ad_count_today = 0
	Save.ad_coins_today = 0
	Save.ad_tier_progress = 0
	Save.ad_progress_tier = 0
	Save.ad_date = ""
	Save.matches_played = 10
	Save.matches_won = 6
	Save.win_streak = 2
	Save.match_points = 42
	Save.chest_slots = []
	Save.last_lucky_spin_at = 0
	Friends.incoming = []
	Friends.outgoing = []
	_run()

func _process(delta: float) -> void:
	if _done:
		return
	_wait += delta
	if _wait > 60.0:
		print("[HomeLookV101Test] TIMEOUT")
		_finish()

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame

func _check(test_name: String, cond: bool, detail: String = "") -> void:
	if cond:
		_passed += 1
		print("PASS: ", test_name)
	else:
		_failed += 1
		print("FAIL: ", test_name, (" — " + detail if detail != "" else ""))

func _finish() -> void:
	if _done:
		return
	_done = true
	Save.player_name = _orig["name"]
	Save.coins = _orig["coins"]
	Save.xp = _orig["xp"]
	Save.account_gmail = _orig["gmail"]
	Save.account_verified = _orig["verified"]
	Supabase.configured = _orig["configured"]
	Save.daily_streak = _orig["streak"]
	Save.last_daily_claim = _orig["last_daily"]
	Save.ad_count_today = _orig["ad_count"]
	Save.ad_coins_today = _orig["ad_coins"]
	Save.ad_tier_progress = _orig["ad_prog"]
	Save.ad_progress_tier = _orig["ad_prog_tier"]
	Save.ad_date = _orig["ad_date"]
	Save.matches_played = _orig["played"]
	Save.matches_won = _orig["won"]
	Save.win_streak = _orig["win_streak"]
	Save.match_points = _orig["points"]
	Save.chest_slots = _orig["chest_slots"]
	Save.last_lucky_spin_at = _orig["last_spin"]
	Friends.incoming = _orig["incoming"]
	Friends.outgoing = _orig["outgoing"]
	if _had_save:
		var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		if f != null:
			f.store_string(_saved_cfg)
	print("=== %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)

func _all(node: Node) -> Array:
	var out: Array = [node]
	for c in node.get_children():
		out.append_array(_all(c))
	return out

func _find_button(home: Control, text: String) -> Button:
	for n in _all(home):
		if n is Button and (n as Button).text == text:
			return n as Button
	return null

func _find_tile_button(home: Control, title: String) -> Button:
	for n in _all(home):
		if n is Button:
			for c in _all(n):
				if c is Label and (c as Label).text == title:
					return n as Button
	return null

func _find_button_with_icon_kind(home: Control, kind: String) -> Button:
	for n in _all(home):
		if n is Button:
			for c in _all(n):
				if c is PlayIcon and (c as PlayIcon).kind == kind:
					return n as Button
	return null

func _find_button_with_chest_icon(home: Control) -> Button:
	for n in _all(home):
		if n is Button:
			for c in _all(n):
				if c is Chests.ChestIcon:
					return n as Button
	return null

func _find_label(home: Control, text: String) -> Label:
	for n in _all(home):
		if n is Label and (n as Label).text == text:
			return n as Label
	return null

func _new_home() -> HomeScreen:
	var home := HomeScreen.new()
	add_child(home)
	return home

func _drop(node: Node) -> void:
	node.queue_free()

func _run() -> void:
	_test_mini_board_pure()
	await _test_modes_present_and_wired()
	await _test_video_style()
	await _test_tile_row()
	await _test_top_bar_and_rail()
	await _test_nav_fixed()
	await _test_background_no_blur()
	_finish()

# ------------------------------------------------------- mini board pure
func _test_mini_board_pure() -> void:
	_check("miniboard: side is 96% of the smaller control edge",
		is_equal_approx(HomeMiniBoard.board_side_for(Vector2(128, 96)), 92.16),
		str(HomeMiniBoard.board_side_for(Vector2(128, 96))))
	var pockets := HomeMiniBoard.pocket_centers(100.0)
	_check("miniboard: 4 pockets", pockets.size() == 4, str(pockets.size()))
	var symmetric := true
	for p in pockets:
		if not (pockets.has(Vector2(-p.x, p.y)) and pockets.has(Vector2(p.x, -p.y))):
			symmetric = false
	_check("miniboard: pockets symmetric about the centre", symmetric)
	var disc := HomeMiniBoard.puck_layout("discpool", 100.0)
	_check("miniboard: discpool has 6 pieces", disc.size() == 6, str(disc.size()))
	var carrom := HomeMiniBoard.puck_layout("carrom", 100.0)
	_check("miniboard: carrom has 8 pucks + the red queen", carrom.size() == 9, str(carrom.size()))
	var free := HomeMiniBoard.puck_layout("freestyle", 100.0)
	_check("miniboard: freestyle has 2 numbered tiles + 2 pucks", free.size() == 4, str(free.size()))
	var labels: Array = []
	for entry in free:
		if String(entry.get("label", "")) != "":
			labels.append(String(entry["label"]))
	_check("miniboard: freestyle tiles are 8 and 2", labels.has("8") and labels.has("2"), str(labels))
	_check("miniboard: unknown variant falls back to discpool",
		HomeMiniBoard.puck_layout("nope", 100.0).size() == 6)
	var probe := HomeMiniBoard.new()
	_check("miniboard: default tilt is -12 degrees", is_equal_approx(probe.tilt_deg, -12.0))
	probe.queue_free()

# ------------------------------------------- modes present + targets kept
func _test_modes_present_and_wired() -> void:
	var home := _new_home()
	await _frames(3)
	var flows := {
		"carrom": "2p", "discpool": "discpool", "freestyle": "bot",
		"friends": "friends", "doubles": "4p", "arena": "tour",
		"same2p": "same2p", "nearby": "nearby",
	}
	for button_id in flows.keys():
		_check("modes: %s still maps to %s" % [button_id, flows[button_id]],
			home.mode_flow(button_id) == flows[button_id], home.mode_flow(button_id))
	var seen := {"carrom": false, "discpool": false, "freestyle": false,
		"friends": false, "doubles": false, "arena": false,
		"same2p": false, "nearby": false}
	home.carrom_chosen.connect(func() -> void: seen["carrom"] = true)
	home.discpool_chosen.connect(func() -> void: seen["discpool"] = true)
	home.freestyle_chosen.connect(func() -> void: seen["freestyle"] = true)
	home.friends_chosen.connect(func() -> void: seen["friends"] = true)
	home.doubles_chosen.connect(func() -> void: seen["doubles"] = true)
	home.arena_chosen.connect(func() -> void: seen["arena"] = true)
	home.same_level_chosen.connect(func() -> void: seen["same2p"] = true)
	home.nearby_chosen.connect(func() -> void: seen["nearby"] = true)
	for needle in ["Carrom", "DISC POOL", "Freestyle", "Friends", "2v2",
			"WORLD TOUR", "SAME 2 PLAYER", "NEARBY"]:
		var btn := _find_button(home, needle)
		_check("modes: %s button present" % needle, btn != null)
		if btn != null:
			btn.pressed.emit()
	for key in seen.keys():
		_check("modes: pressing %s still emits its signal" % key, bool(seen[key]))
	_drop(home)
	await _frames(2)

# ------------------------------------------------------------- video style
func _test_video_style() -> void:
	var home := _new_home()
	await _frames(3)
	# Colour-coded by meaning — the NEON palette (2026-12-03).
	var palette := {
		"DISC POOL": UiKit.TILE_BLUE, "Carrom": UiKit.TILE_GREEN,
		"Freestyle": UiKit.TILE_PURPLE, "Friends": UiKit.TILE_TEAL,
		"2v2": UiKit.TILE_RED, "WORLD TOUR": UiKit.TILE_WOOD,
		"SAME 2 PLAYER": UiKit.TILE_WOOD, "NEARBY": UiKit.TILE_WOOD,
	}
	var subs := {
		"DISC POOL": "Pick all your pucks", "Carrom": "1 vs 1 — online",
		"Freestyle": "Play with a bot", "Friends": "Invite & play",
		"2v2": "Doubles — online", "WORLD TOUR": "Press to play now",
		"SAME 2 PLAYER": "Same level only", "NEARBY": "Play nearby",
	}
	for needle in palette.keys():
		var btn := _find_button(home, needle)
		if btn == null:
			_check("style: %s button found" % needle, false)
			continue
		var pair: Dictionary = palette[needle]
		_check("style: %s top is its deep palette colour" % needle,
			(btn.get("top_color") as Color).is_equal_approx(pair["top"]),
			str(btn.get("top_color")))
		_check("style: %s bottom is its deep palette colour" % needle,
			(btn.get("bottom_color") as Color).is_equal_approx(pair["bottom"]),
			str(btn.get("bottom_color")))
		# NEON: WORLD TOUR's title is GOLD on the dark glass (the
		# reference's black+gold); every other mode label is white.
		var want_label: Color = UiKit.GOLD if needle == "WORLD TOUR" else Color.WHITE
		_check("style: %s label is %s" % [needle, "gold" if needle == "WORLD TOUR" else "white"],
			(btn.get("text_color") as Color).is_equal_approx(want_label))
		_check("style: %s carries its yellow sub-label" % needle,
			String(btn.get("sub_text")) == String(subs[needle]),
			String(btn.get("sub_text")))
		_check("style: %s is a chunky 3-D tile, not a pill" % needle,
			btn is ThreeDButton and not (btn as ThreeDButton).pill)
		_check("style: %s has the 3-D lip (own lip colour, 9 px)" % needle,
			not (btn.get("lip_color") as Color).is_equal_approx(btn.get("bottom_color") as Color)
			and is_equal_approx(ThreeDButton.LIP_HEIGHT, 9.0))
		# v10.4: NO corner brackets — the user says they read as stray
		# line pieces on the phone ("ඉරි කෑලි වගේ"), so the mode
		# buttons carry the strong gold frame only.
		_check("style: %s has no corner brackets" % needle, not bool(btn.get("corner_accent")))
		var edge: Color = btn.get("edge_color")
		# v10.4: the reference frame is a thick bright gold border
		# (alpha 0.85), not the old faint 0.2 — the user wants the
		# buttons popping, and the faint frame read flat.
		_check("style: %s frame is strong gold (alpha >= 0.8, warm)" % needle,
			edge.a >= 0.8 and edge.r > edge.g and edge.g > edge.b, str(edge))
	# Heroes: stacked single-column, blue first, tall, mini boards.
	var disc := _find_button(home, "DISC POOL")
	var carrom := _find_button(home, "Carrom")
	var free := _find_button(home, "Freestyle")
	if disc != null and carrom != null and free != null:
		_check("style: heroes stack blue, then green, then purple",
			disc.get_global_rect().position.y < carrom.get_global_rect().position.y
			and carrom.get_global_rect().position.y < free.get_global_rect().position.y)
		_check("style: heroes are tall chunky buttons (>= 100 px)",
			disc.size.y >= 100.0 and carrom.size.y >= 100.0 and free.size.y >= 100.0,
			"%s / %s / %s" % [str(disc.size), str(carrom.size), str(free.size)])
		_check("style: heroes are wide (full-width column, > 400 px)",
			disc.size.x > 400.0, str(disc.size))
		var boards := {"DISC POOL": "discpool", "Carrom": "carrom", "Freestyle": "freestyle"}
		for needle in boards.keys():
			var b := _find_button(home, needle)
			var found: HomeMiniBoard = null
			for c in _all(b):
				if c is HomeMiniBoard:
					found = c as HomeMiniBoard
			_check("style: %s carries its tilted mini board" % needle,
				found != null and found.variant == String(boards[needle])
				and is_equal_approx(found.tilt_deg, -12.0),
				"" if found == null else "%s tilt=%s" % [found.variant, str(found.tilt_deg)])
	_drop(home)
	await _frames(2)

# -------------------------------------------------------------- tile row
func _test_tile_row() -> void:
	var home := _new_home()
	await _frames(3)
	for title in ["Free Rewards", "Free Coins", "Leaderboards", "Lucky Shot"]:
		var tile := _find_tile_button(home, title)
		_check("tiles: %s tile present" % title, tile != null)
		if tile != null:
			_check("tiles: %s is a dark glass neon tile" % title,
				(tile.get("top_color") as Color).is_equal_approx(UiKit.TILE_WOOD["top"]),
				str(tile.get("top_color")))
			var edge: Color = tile.get("edge_color")
			_check("tiles: %s has the strong gold frame" % title,
				edge.a > 0.5 and edge.r > edge.g and edge.g > edge.b, str(edge))
	_check("tiles: rewards value is the real daily bonus",
		(home._tile_value_labels["rewards"] as Label).text == "Collect now! +20000",
		(home._tile_value_labels["rewards"] as Label).text)
	_check("tiles: coins value is the real ladder tier + ads left",
		(home._tile_value_labels["coins"] as Label).text == "+15000 · 2 ads left",
		(home._tile_value_labels["coins"] as Label).text)
	_check("tiles: leader value is the real match-points total",
		(home._tile_value_labels["leader"] as Label).text == "Match Points: 42",
		(home._tile_value_labels["leader"] as Label).text)
	_check("tiles: lucky value says the free shot is ready",
		(home._tile_value_labels["lucky"] as Label).text == "Free Shot Ready",
		(home._tile_value_labels["lucky"] as Label).text)
	# No clipping: every tile label fits inside its tile (the first
	# v101 render clipped "Free Rewards" / "Lucky Shot" — the icon
	# beside the text overflowed the 159 px tile — so the icon now
	# sits above the title and the tile is 84 px tall).
	for title in ["Free Rewards", "Free Coins", "Leaderboards", "Lucky Shot"]:
		var tile := _find_tile_button(home, title)
		if tile != null:
			for c in _all(tile):
				if c is Label:
					_check("tiles: %s label fits its tile" % title,
						(c as Label).get_minimum_size().x <= tile.size.x - 8.0,
						"%s min=%s tile=%s" % [title, str((c as Label).get_minimum_size()), str(tile.size)])
	Save.last_daily_claim = Save.today_str()
	home.refresh()
	await _frames(2)
	var rewards_text := (home._tile_value_labels["rewards"] as Label).text
	_check("tiles: claimed daily shows a live countdown",
		rewards_text.begins_with("Next in ") and rewards_text.length() == len("Next in 00:00:00"),
		rewards_text)
	# Lucky Shot cooling -> its tile ticks the same way.
	Save.last_daily_claim = ""
	Save.last_lucky_spin_at = int(Time.get_unix_time_from_system())
	home.refresh()
	await _frames(2)
	var lucky_text := (home._tile_value_labels["lucky"] as Label).text
	_check("tiles: cooling lucky shot shows a live countdown",
		lucky_text.begins_with("Next in ") and lucky_text.length() == len("Next in 00:00:00"),
		lucky_text)
	Save.last_lucky_spin_at = 0
	# BMS Pass banner still fits the new home (purple, live value).
	var pass_tile := _find_tile_button(home, "BMS PASS — FREE rewards")
	_check("tiles: BMS Pass banner present", pass_tile != null)
	if pass_tile != null:
		_check("tiles: pass banner value is live, never empty",
			(home._tile_value_labels["pass"] as Label).text != "",
			(home._tile_value_labels["pass"] as Label).text)
		var pass_seen := {"fired": false}
		home.pass_requested.connect(func() -> void: pass_seen["fired"] = true)
		pass_tile.pressed.emit()
		_check("tiles: pass banner still opens the pass screen", bool(pass_seen["fired"]))
	_drop(home)
	await _frames(2)

# -------------------------------------------------- top bar + right rail
func _test_top_bar_and_rail() -> void:
	var home := _new_home()
	await _frames(3)
	# v10.4: tapping the NAME (not just the avatar) opens the
	# profile — the name + level labels ignore the mouse, so the tap
	# falls through to the id_box and fires profile_requested.
	var prof_seen := {"fired": false}
	home.profile_requested.connect(func() -> void: prof_seen["fired"] = true)
	var name_lbl := _find_label(home, Save.player_name)
	_check("topbar: player name label present", name_lbl != null)
	if name_lbl != null:
		var id_box := name_lbl.get_parent() as Control
		_check("topbar: name sits in the id box", id_box != null)
		if id_box != null:
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.pressed = false
			id_box.gui_input.emit(click)
			_check("topbar: tapping the name opens the profile", bool(prof_seen["fired"]))
	# Mail button: opens the invite box, closes it again.
	var mail_btn := _find_button_with_icon_kind(home, "mail")
	_check("topbar: mail button present", mail_btn != null)
	if mail_btn != null:
		mail_btn.pressed.emit()
		_check("topbar: mail opens the invite box", home._invite_panel != null)
		mail_btn.pressed.emit()
		_check("topbar: mail closes the invite box again", home._invite_panel == null)
	# Two pending invites: the mail badge + the Friends tab badge
	# both show the real count.
	Friends.incoming = [
		{"id": "inv1", "from_name": "A", "mode": "2p", "stake": 100, "status": "pending", "created_at": ""},
		{"id": "inv2", "from_name": "B", "mode": "2p", "stake": 100, "status": "pending", "created_at": ""},
	]
	home.refresh()
	await _frames(2)
	_check("topbar: mail badge shows the real pending count",
		home._mail_badge.visible and home._mail_badge.text == "2",
		home._mail_badge.text)
	_check("topbar: friends badge still shows the real pending count",
		home._nav_friends_badge.visible and home._nav_friends_badge.text == "2",
		home._nav_friends_badge.text)
	Friends.incoming = []
	home.refresh()
	await _frames(2)
	_check("topbar: mail badge hides at zero", not home._mail_badge.visible)
	# SPIN wheel: the label is there, the button opens Lucky Shot.
	_check("rail: SPIN label present", _find_label(home, "SPIN") != null)
	var spin_btn := _find_button_with_icon_kind(home, "wheel")
	_check("rail: spin wheel button present", spin_btn != null)
	if spin_btn != null:
		var lucky_seen := {"fired": false}
		home.lucky_shot_chosen.connect(func() -> void: lucky_seen["fired"] = true)
		spin_btn.pressed.emit()
		_check("rail: spin wheel opens the Lucky Shot spin", bool(lucky_seen["fired"]))
	# Victory chest: opens the chests screen, badged with the real
	# ready count (1 while a ready chest sits in a slot, hidden at 0).
	var chest_btn := _find_button_with_chest_icon(home)
	_check("rail: chest button present", chest_btn != null)
	if chest_btn != null:
		var chest_seen := {"fired": false}
		home.chests_chosen.connect(func() -> void: chest_seen["fired"] = true)
		chest_btn.pressed.emit()
		_check("rail: chest opens the chests screen", bool(chest_seen["fired"]))
	Save.chest_slots = [{"tier": "Bronze", "state": "ready", "unlock_at": 0}]
	home.refresh()
	await _frames(2)
	_check("rail: chest badge shows the real ready count",
		home._chest_badge.visible and home._chest_badge.text == "1",
		home._chest_badge.text)
	_check("rail: ready chests count is 1", HomeScreen.chests_ready_count() == 1)
	Save.chest_slots = []
	home.refresh()
	await _frames(2)
	_check("rail: chest badge hides at zero", not home._chest_badge.visible)
	_check("rail: ready chests count is 0 with empty slots", HomeScreen.chests_ready_count() == 0)
	_drop(home)
	await _frames(2)

# --------------------------------------------------- fixed bottom nav
func _test_nav_fixed() -> void:
	var home := _new_home()
	await _frames(3)
	var tabs: Array = []
	var tabs_ok := true
	for tab_id in ["friends", "leaderboard", "home", "equipment", "store"]:
		var t: Button = home._nav_buttons.get(tab_id)
		tabs.append(t)
		if t == null:
			tabs_ok = false
	_check("nav: all 5 tabs present", tabs_ok, str(tabs))
	var seen := {"friends": false, "leaderboard": false, "home": false,
		"equipment": false, "store": false}
	home.nav_friends.connect(func() -> void: seen["friends"] = true)
	home.nav_leaderboard.connect(func() -> void: seen["leaderboard"] = true)
	home.nav_home.connect(func() -> void: seen["home"] = true)
	home.nav_equipment.connect(func() -> void: seen["equipment"] = true)
	home.nav_store.connect(func() -> void: seen["store"] = true)
	for tab_id in ["friends", "leaderboard", "home", "equipment", "store"]:
		var b: Button = home._nav_buttons.get(tab_id)
		if b != null:
			b.pressed.emit()
	for key in seen.keys():
		_check("nav: %s tab still emits its signal" % key, bool(seen[key]))
	# Home tab is solid gold (the reference nav's active tab).
	var home_tab: Button = home._nav_buttons.get("home")
	if home_tab != null:
		var sb := home_tab.get_theme_stylebox("normal") as StyleBoxFlat
		_check("nav: Home tab is solid gold",
			sb != null and sb.bg_color.is_equal_approx(Color(1.0, 0.75, 0.13)),
			"" if sb == null else str(sb.bg_color))
		# Fixed footer: the nav is NOT inside the scrolling content.
		var node: Node = home_tab
		var inside_scroll := false
		while node != null:
			if node is ScrollContainer:
				inside_scroll = true
			node = node.get_parent()
		_check("nav: Home tab is outside the scroll content", not inside_scroll)
		var in_root := false
		for n in _all(home._root):
			if n == home_tab:
				in_root = true
		_check("nav: Home tab is not in the scrolling VBox", not in_root)
	_drop(home)
	await _frames(2)

# ------------------------------------------- background art, no blur
func _test_background_no_blur() -> void:
	var home := _new_home()
	await _frames(3)
	var first := home.get_child(0)
	_check("bg: the home art is the first (bottom) child",
		first != null and first.name == "HomeArt", "" if first == null else first.name)
	var art: TextureRect = null
	for n in _all(home):
		if n is TextureRect and n.name == "HomeArt":
			art = n as TextureRect
	_check("bg: home art texture present", art != null and art.texture != null)
	if art != null and art.texture != null:
		_check("bg: home art is the user's own home image",
			String(art.texture.resource_path).contains("bg_home_user.jpg"),
			art.texture.resource_path)
	# No full-screen dim/blur overlay between the art and the
	# content at startup: every visible ColorRect covers at most
	# half the viewport (popups/dims are built on demand, not here).
	var vp := get_viewport().get_visible_rect().size
	var worst := 0.0
	for n in _all(home):
		if n is ColorRect and (n as Control).is_visible_in_tree():
			var r := (n as Control).get_global_rect()
			var frac := (r.size.x * r.size.y) / maxf(1.0, vp.x * vp.y)
			var a := (n as ColorRect).color.a
			if a > 0.05:
				worst = maxf(worst, frac)
	_check("bg: no large dim/blur overlay at startup (worst %.2f)" % worst,
		worst <= 0.5, str(worst))
	# No fakes on the home screen (the v9 pins, kept).
	var texts: Array = []
	for n in _all(home):
		if n is Button:
			texts.append((n as Button).text)
		if n is Label:
			texts.append((n as Label).text)
	var joined := " | ".join(texts)
	# v10.4: gems are a REAL currency now (user 2026-12-05, like the
	# reference video) — the pin flips: the gem pill must show the
	# real Save.gems balance, never an invented number.
	_check("bg: gem pill shows the real Save.gems balance",
		home._gems_label.text == home._fmt(Save.gems), home._gems_label.text)
	_check("bg: no chest text anywhere", not joined.contains("CHEST"), joined)
	_check("bg: no level-gated mode anywhere",
		not joined.contains("Locked: Lvl") and not joined.contains("Reach level"), joined)
	_drop(home)
	await _frames(2)
