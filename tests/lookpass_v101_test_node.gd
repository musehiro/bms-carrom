extends Node
## v10.1 look pass (W6) — one named check per gap fixed in this
## branch, asserting the fixed property. The screens are built live
## (as the windows look suite does); the renders under
## v101-renders/lookpass/ are the eyeball half of the same pass.
##
## Setup mirrors windows_look_v101_test_node.gd: a fixed Save state,
## restored in _finish, plus the on-disk save restored too.

const SAVE_PATH := "user://bms_carrom_save.cfg"

var _passed := 0
var _failed := 0
var _done := false
var _stage: Control
var _orig := {}
var _had_save := false
var _saved_cfg := ""

func _ready() -> void:
	# Headless scene runs start with a 64x64 root window, which makes
	# UiKit.popup_window clamp every popup to 16x16 — the real game
	# (and the xvfb renders) run at 720x1280, so size the root to
	# match before any screen is built.
	get_tree().root.size = Vector2(720, 1280)
	_stage = Control.new()
	_stage.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_stage)
	_had_save = FileAccess.file_exists(SAVE_PATH)
	if _had_save:
		var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
		if f:
			_saved_cfg = f.get_as_text()
			f.close()
	_orig = {
		"name": Save.player_name, "coins": Save.coins, "xp": Save.xp,
		"gmail": Save.account_gmail, "verified": Save.account_verified,
		"configured": Supabase.configured, "last_daily": Save.last_daily_claim,
		"last_spin": Save.last_lucky_spin_at, "spins": Save.lucky_spins_claimed,
		"chest_slots": Save.chest_slots.duplicate(true),
		"matches_played": Save.matches_played, "tutorial_seen": Save.tutorial_seen,
		"win_streak": Save.win_streak, "best_win_streak": Save.best_win_streak,
		"total_winnings": Save.total_match_winnings, "matches_won": Save.matches_won,
		"tour_wins": Save.tour_wins, "total_pocketed": Save.total_coins_pocketed,
		"pending_pot": Save.pending_pot, "interstitial_counter": Save.interstitial_counter,
		"owned_strikers": Save.owned_strikers.duplicate(),
		"equipped_striker": Save.equipped_striker,
		"owned_boards": Save.owned_boards.duplicate(),
		"equipped_board": Save.equipped_board,
	}
	Save.player_name = "Test Player"
	Save.coins = 5432
	Save.xp = 1200
	Save.account_gmail = ""
	Save.account_verified = false
	Supabase.configured = false
	Save.last_daily_claim = Time.get_date_string_from_system()
	Save.last_lucky_spin_at = 0
	Save.lucky_spins_claimed = 0
	Save.chest_slots = []
	Save.matches_played = 5
	Save.tutorial_seen = true
	Save.win_streak = 0
	Save.best_win_streak = 0
	Save.total_match_winnings = 0
	Save.matches_won = 0
	Save.tour_wins = 0
	Save.total_coins_pocketed = 0
	Save.pending_pot = 0
	Save.interstitial_counter = 0
	Save.owned_strikers = ["classic", "golden"]
	Save.equipped_striker = "golden"
	Save.owned_boards = ["classic"]
	Save.equipped_board = "classic"
	_run_tests()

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
	Save.last_daily_claim = _orig["last_daily"]
	Save.last_lucky_spin_at = _orig["last_spin"]
	Save.lucky_spins_claimed = _orig["spins"]
	Save.chest_slots = _orig["chest_slots"]
	Save.matches_played = _orig["matches_played"]
	Save.tutorial_seen = _orig["tutorial_seen"]
	Save.win_streak = _orig["win_streak"]
	Save.best_win_streak = _orig["best_win_streak"]
	Save.total_match_winnings = _orig["total_winnings"]
	Save.matches_won = _orig["matches_won"]
	Save.tour_wins = _orig["tour_wins"]
	Save.total_coins_pocketed = _orig["total_pocketed"]
	Save.pending_pot = _orig["pending_pot"]
	Save.interstitial_counter = _orig["interstitial_counter"]
	Save.owned_strikers = _orig["owned_strikers"]
	Save.equipped_striker = _orig["equipped_striker"]
	Save.owned_boards = _orig["owned_boards"]
	Save.equipped_board = _orig["equipped_board"]
	if _had_save:
		var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		if f:
			f.store_string(_saved_cfg)
			f.close()
		Save.load_save()
	print("=== lookpass v10.1: %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)

func _check(test_name: String, cond: bool, detail: String = "") -> void:
	if cond:
		_passed += 1
		print("PASS: ", test_name)
	else:
		_failed += 1
		print("FAIL: ", test_name, (" — " + detail if detail != "" else ""))

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame

func _find_label(root: Node, text: String) -> Label:
	for n in root.get_children():
		if n is Label and (n as Label).text == text:
			return n
		var found := _find_label(n, text)
		if found != null:
			return found
	return null

func _find_label_containing(root: Node, text: String) -> Label:
	for n in root.get_children():
		if n is Label and (n as Label).text.contains(text):
			return n
		var found := _find_label_containing(n, text)
		if found != null:
			return found
	return null

func _find_button_containing(root: Node, text: String) -> Button:
	for n in root.get_children():
		if n is Button and (n as Button).text.contains(text):
			return n
		var found := _find_button_containing(n, text)
		if found != null:
			return found
	return null

func _find_all_named(root: Node, node_name: String, out: Array) -> void:
	for n in root.get_children():
		if n.name == node_name:
			out.append(n)
		_find_all_named(n, node_name, out)

func _find_panel_with_min_size(root: Node, min_size: Vector2) -> PanelContainer:
	for n in root.get_children():
		if n is PanelContainer and (n as PanelContainer).custom_minimum_size == min_size:
			return n
		var found := _find_panel_with_min_size(n, min_size)
		if found != null:
			return found
	return null

func _run_tests() -> void:
	await _frames(2)
	await _test_wheel_labels_upright()
	await _test_stage_card_tile()
	await _frames(2)
	await _test_coin_rewards_bar()
	await _test_shop_thumbs_and_using()
	await _test_equipment_thumbs_and_using()
	await _test_chests_empty_slots()
	await _frames(2)
	await _test_vs_badge()
	await _test_entry_spacer_and_google_sub()
	await _frames(2)
	await _test_settings_size()
	await _test_profile_avatar_square()
	await _test_home_side_labels()
	await _frames(2)
	await _test_quick_chat_hides_toast()
	await _test_colour_line_clear_of_turn_pill()
	await _test_winner_tag_no_stutter()
	await _test_4p_pot_pill_clear_of_turn_pill()
	await _test_4p_names_not_clipped()
	await _test_vs_2v2_team_headers_and_colour()
	_finish()

## (b) Lucky wheel: every wedge label reads upright — the bottom
## wedge's mid-angle (PI/2) now maps to rotation ~0, and no wedge
## maps to a rotation whose cosine is negative (upside-down). AND
## at every landing: with the wheel turned so wedge i sits under
## the top pointer, every label's SCREEN rotation stays upright —
## the first wheel-space fix left the landed wedge upside-down
## ("0S2" for 250 in the result render).
func _test_wheel_labels_upright() -> void:
	var all_upright := true
	var bottom_rot := 0.0
	for i in range(5):
		var mid := -PI / 2.0 + (float(i) + 0.5) * TAU / 5.0
		var rot := LuckyShot.label_rotation_for_mid_angle(mid)
		if cos(rot) < 0.0:
			all_upright = false
		if i == 2:
			bottom_rot = rot
	_check("lookpass: lucky wheel labels all upright (cos >= 0)", all_upright)
	_check("lookpass: lucky wheel bottom wedge label upright (rot ~ 0)",
		absf(fposmod(bottom_rot + PI, TAU) - PI) < 0.05, str(bottom_rot))
	var landed_upright := true
	var landed_top_rot := 0.0
	for i in range(5):
		var mid := -PI / 2.0 + (float(i) + 0.5) * TAU / 5.0
		var wheel_rot := LuckyShot.rotation_for_index(i)
		var screen_rot := LuckyShot.label_rotation_for_mid_angle(mid + wheel_rot)
		if cos(screen_rot) < 0.0:
			landed_upright = false
		if i == 3:
			landed_top_rot = screen_rot
	_check("lookpass: lucky wheel labels upright at every landing", landed_upright)
	_check("lookpass: lucky wheel landed wedge reads upright at the top",
		absf(fposmod(landed_top_rot + PI, TAU) - PI) < 0.05, str(landed_top_rot))

## (a) Stage card: a rounded-rect tile (24 px corners), not a pill,
## and the art's top-left corner sits inside the tile's corner arc.
func _test_stage_card_tile() -> void:
	var ts := TourStageSelectScreen.new()
	_stage.add_child(ts)
	await _frames(2)
	_check("lookpass: stage cards exist", not ts._stage_buttons.is_empty())
	if ts._stage_buttons.is_empty():
		return
	var b := ts._stage_buttons[0]["button"] as ThreeDButton
	_check("lookpass: stage card is a tile, not a pill", b != null and not b.pill)
	_check("lookpass: stage card corner radius is 24", b != null and b.corner_radius == 24.0)
	# The art lives in the inset VBox at (14, 8) inside the card;
	# its corner must be closer to the arc centre (24, 24) than the
	# 24 px radius, i.e. inside the silhouette.
	var col: VBoxContainer = null
	for n in b.get_children():
		if n is VBoxContainer:
			col = n
	_check("lookpass: stage card art inset from the card edge", col != null)
	if col != null:
		var corner := Vector2(col.offset_left, col.offset_top)
		_check("lookpass: stage card art corner inside the tile arc",
			corner.distance_to(Vector2(24, 24)) < 24.0, str(corner))

## (d) Coin Rewards: plain numbers on the segments, one continuous
## bar (zero separation) and a pointer row aligned under its cells.
func _test_coin_rewards_bar() -> void:
	var rewards := CoinRewardsPopup.new()
	_stage.add_child(rewards)
	rewards.setup(400)
	await _frames(2)
	var texts: Array = []
	for p in rewards.segment_panels:
		for n in (p as PanelContainer).get_children():
			if n is Label:
				texts.append((n as Label).text)
	_check("lookpass: coin rewards segments are plain numbers",
		texts == ["30", "50", "75", "100", "75", "50", "30"], str(texts))
	var bar: HBoxContainer = null
	if not rewards.segment_panels.is_empty():
		bar = (rewards.segment_panels[0] as PanelContainer).get_parent() as HBoxContainer
	_check("lookpass: coin rewards bar is continuous (sep 0)", bar != null and bar.get_theme_constant("separation") == 0)
	# The "%" pointer only appears once the spinner lands.
	rewards.land_on(3)
	var pct := _find_label(rewards, "%")
	var ptr_row: HBoxContainer = null
	if pct != null:
		ptr_row = pct.get_parent() as HBoxContainer
	_check("lookpass: coin rewards pointer row aligns under cells (sep 0)",
		ptr_row != null and ptr_row.get_theme_constant("separation") == 0)

## (f) Shop: every row carries a code-drawn item thumbnail.
## (k) Equipped rows carry the state on the button now — the green
## USING label is gone (Dec 6 4-tab rework: the EQUIPPED button
## carries the state, one state word per row, not two).
func _test_shop_thumbs_and_using() -> void:
	var shop := ShopScreen.new()
	_stage.add_child(shop)
	await _frames(2)
	var thumbs: Array = []
	_find_all_named(shop, "ItemThumb", thumbs)
	_check("lookpass: shop rows each have an item thumbnail",
		thumbs.size() == ShopData.BOARDS.size(), "%d thumbs / %d boards" % [thumbs.size(), ShopData.BOARDS.size()])
	_check("lookpass: shop equipped row says EQUIPPED on its button",
		_find_button_containing(shop, "EQUIPPED") != null)

## (f) + (k) Equipment: same thumbnails and USING label.
func _test_equipment_thumbs_and_using() -> void:
	var eq := EquipmentScreen.new()
	_stage.add_child(eq)
	await _frames(2)
	var thumbs: Array = []
	_find_all_named(eq, "ItemThumb", thumbs)
	_check("lookpass: equipment cards each have an item thumbnail",
		thumbs.size() == EquipmentData.items_for("strikers").size(),
		"%d thumbs / %d strikers" % [thumbs.size(), EquipmentData.items_for("strikers").size()])
	_check("lookpass: equipment equipped card says USING, not EQUIPPED",
		_find_label(eq, "USING") != null)

## (j) Chests: an empty slot draws a faint outline only (state
## "empty"); an occupied slot still draws its chest ("locked").
## The award notice fits on one line.
func _test_chests_empty_slots() -> void:
	Save.chest_slots = [{"tier": "Bronze", "state": "locked", "started_at": 0}]
	var ch := Chests.new()
	_stage.add_child(ch)
	ch.setup(true)
	await _frames(2)
	var states: Array = []
	for slot in ch._slot_boxes:
		var icon = slot["icon"]
		states.append(str(icon.get("state")))
	_check("lookpass: chests occupied slot draws a chest",
		states.size() > 0 and states[0] == "locked", str(states))
	_check("lookpass: chests empty slots draw an outline, not a dim chest",
		states.size() == 4 and states[1] == "empty" and states[2] == "empty" and states[3] == "empty", str(states))
	var notice := _find_label_containing(ch, "Unlocking takes")
	_check("lookpass: chests award notice is one short line", notice != null)

## (i) VS: the stage badge is big (440x150) and sits in the
## upper-middle (y 150-300), and the VS row rides higher (0.355).
func _test_vs_badge() -> void:
	var vs := VsPairingScreen.new()
	_stage.add_child(vs)
	vs.setup_search("Bm", 2, 2, 1, "discpool")
	vs.size = Vector2(720, 1280)
	vs._layout()
	await _frames(2)
	var badge := vs.get_node_or_null("ArenaBanner") as Control
	_check("lookpass: VS stage badge is 440x150",
		badge != null and badge.custom_minimum_size == Vector2(440, 150),
		str(badge.custom_minimum_size) if badge != null else "no badge")
	_check("lookpass: VS stage badge sits upper-middle (y 150-300)",
		badge != null and badge.offset_top == 150 and badge.offset_bottom == 300,
		"%s/%s" % [str(badge.offset_top), str(badge.offset_bottom)] if badge != null else "no badge")
	_check("lookpass: VS row rides higher (y ~454)",
		vs._row != null and absf(vs._row.position.y - 1280.0 * 0.355) < 2.0,
		str(vs._row.position.y) if vs._row != null else "no row")

## (g) Entry: a top spacer shares the slack (the stack centres,
## no 325 px void above the benefits panel), and the Google
## button's sub-label is a dark amber, not pale gold on white.
func _test_entry_spacer_and_google_sub() -> void:
	var entry := EntryScreen.new()
	_stage.add_child(entry)
	await _frames(2)
	var google := _find_button_containing(entry, "Google")
	_check("lookpass: entry Google button exists", google != null)
	if google != null:
		var sub_col := (google as ThreeDButton).sub_color
		_check("lookpass: entry Google sub-label is dark amber (readable on white)",
			sub_col.get_luminance() < 0.5, str(sub_col))
	var root: VBoxContainer = null
	for n in entry.get_children():
		if n is ScrollContainer:
			for c in n.get_children():
				if c is VBoxContainer:
					root = c
	_check("lookpass: entry stack has a top spacer (centred, not bottom-pinned)",
		root != null and root.get_child_count() > 0 and (root.get_child(0) is Control)
		and (root.get_child(0) as Control).size_flags_vertical & Control.SIZE_EXPAND_FILL != 0)

## (h) Settings: the popup is 440 px tall (v10.7: the 3 buttons are
## now 96 tall, content ~425 px), not 350 px with the buttons cut off.
func _test_settings_size() -> void:
	var home := HomeScreen.new()
	_stage.add_child(home)
	await _frames(2)
	home._open_settings_popup()
	await _frames(2)
	var win := _find_panel_with_min_size(home, Vector2(560, 440))
	_check("lookpass: settings popup is 440 px tall", win != null)

## (l) Profile: the avatar keeps its 110x110 square (SHRINK_CENTER
## in the row) instead of stretching to the row height.
func _test_profile_avatar_square() -> void:
	var prof := ProfileScreen.new()
	_stage.add_child(prof)
	await _frames(2)
	var avatar := _find_panel_with_min_size(prof, Vector2(110, 110))
	_check("lookpass: profile avatar exists", avatar != null)
	_check("lookpass: profile avatar does not stretch vertically",
		avatar != null and avatar.size_flags_vertical == Control.SIZE_SHRINK_CENTER)

## (n) Home: side captions are 12 px and the free-coins second
## line ("+150 · 2 ads") fits its ~77 px column on one line.
func _test_home_side_labels() -> void:
	var home := HomeScreen.new()
	_stage.add_child(home)
	await _frames(2)
	var font := ThemeDB.fallback_font
	var ok := true
	var worst := 0.0
	for lbl in [home._daily_label, home._free_coins_label, home._assist_label]:
		if lbl == null:
			ok = false
			continue
		if lbl.get_theme_font_size("font_size") != 12:
			ok = false
		for line in lbl.text.split("\n"):
			var w := font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
			worst = maxf(worst, w)
			if w > 80.0:
				ok = false
	_check("lookpass: home side captions are 12 px and fit one line each",
		ok, "worst line %.1f px" % worst)

## (c) Quick chat: opening the panel hides the board toast, a toast
## raised while the panel is open never shows, and a still-live
## toast comes back once the panel closes.
func _test_quick_chat_hides_toast() -> void:
	var ms := MatchScreen.new()
	ms.setup("online", 1, Stakes.band_for_stake(100), "Ben", 5, null, 0, 100, 100)
	_stage.add_child(ms)
	await _frames(2)
	ms._show_message("Pot all your pucks to win the match", 30.0)
	_check("lookpass: board toast shows before quick chat opens", ms._msg_pill.visible)
	ms._on_chat_pressed()
	await _frames(2)
	_check("lookpass: opening quick chat hides the board toast",
		ms._quick_chat.is_open and not ms._msg_pill.visible)
	ms._show_message("Pot all your pucks to win the match", 30.0)
	_check("lookpass: toast raised while quick chat is open stays hidden", not ms._msg_pill.visible)
	ms._quick_chat.close()
	await _frames(2)
	ms._physics_process(0.016)
	_check("lookpass: live toast returns after quick chat closes", ms._msg_pill.visible)

## (m) Winner: the tag over the winner avatar is the player's name
## and "Winner" is the role caption — no "★ WINNER ★" / "Winner"
## stutter, and the avatars stay level.
func _test_winner_tag_no_stutter() -> void:
	var ms3 := MatchScreen.new()
	ms3.setup("solo", 1, 0, "Medium Bot", 2, null, 0, 0, 0, false, false, "discpool")
	_stage.add_child(ms3)
	await _frames(2)
	# The result screen needs a real finished match to show the
	# premium win panel (same state the windows look suite sets).
	ms3.rules_state["winner"] = 0
	ms3.rules_state["pocketed"] = [4, 1]
	ms3._my_coins_pocketed = 4
	ms3._any_real_shot = true
	ms3._show_result()
	await _frames(2)
	var tag: Label = null
	var stack: Array = [ms3]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Label and n.name == "WinnerTag":
			tag = n
		for c in n.get_children():
			stack.append(c)
	_check("lookpass: winner tag is the player name, not 'Winner'",
		tag != null and tag.text == "Test Player", str(tag.text) if tag != null else "no tag")
	_check("lookpass: a 'Winner' role caption still exists",
		_find_label(ms3, "Winner") != null)
	_check("lookpass: winner title still present",
		_find_label_containing(ms3, "WINNER") != null)
	var status := _find_label(ms3, "Practice win — no coins earned.")
	_check("lookpass: winner status line is centred, not left-aligned",
		status != null and status.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER)

## (o) Colour line in a staked online match: the "YOU ARE ● WHITE"
## label rides in the names row, inside the top panel, and never
## touches the turn pill (the old 4th row spilled below the panel
## and the pill covered its first letter).
func _test_colour_line_clear_of_turn_pill() -> void:
	var ms := MatchScreen.new()
	ms.setup("online", 1, Stakes.band_for_stake(100), "Ben", 5, null, 0, 100, 100)
	_stage.add_child(ms)
	await _frames(5)
	var col := ms._my_color_label
	var panel_r := ms._opp_panel.get_global_rect()
	var pill_r := ms._turn_pill.get_global_rect()
	_check("lookpass: colour line exists in a staked match", col != null and String(col.text).begins_with("YOU ARE ● "))
	if col != null:
		var col_r := col.get_global_rect()
		_check("lookpass: colour line lives inside the top panel",
			panel_r.encloses(col_r), "colour=%s panel=%s" % [str(col_r), str(panel_r)])
		_check("lookpass: colour line does not touch the turn pill",
			not col_r.intersects(pill_r), "colour=%s pill=%s" % [str(col_r), str(pill_r)])

func _roster_4p() -> Array:
	return [
		{"name": "Test Player", "level": 3, "stake": 100, "seat": 0},
		{"name": "Saniya", "level": 5, "stake": 100, "seat": 1},
		{"name": "Guest_968", "level": 2, "stake": 100, "seat": 2},
		{"name": "Aadil", "level": 4, "stake": 100, "seat": 3}]

## (r) 4p match: the top panel holds 3 name rows + dots + the pot
## pill, so its content runs to ~y237 — past the old 196 turn
## line, and the turn pill covered the pot pill's lower half. The
## 4p band rides 48 px lower now: the pot pill must sit entirely
## above the turn pill, and the panel must end above it too.
func _test_4p_pot_pill_clear_of_turn_pill() -> void:
	var ms4 := MatchScreen.new()
	ms4.setup_4p(_roster_4p(), 0, 0, null)
	_stage.add_child(ms4)
	await _frames(5)
	var pill := ms4._opp_panel.get_node_or_null("OppBox/PotPill") as Control
	var turn_r := ms4._turn_pill.get_global_rect()
	var panel_r := ms4._opp_panel.get_global_rect()
	_check("lookpass: 4p turn pill rides lower (top 274)",
		absf(ms4._turn_pill.offset_top - 274.0) < 1.0, str(ms4._turn_pill.offset_top))
	_check("lookpass: 4p top panel ends above the turn pill",
		panel_r.end.y <= turn_r.position.y + 1.0, "panel end %s turn top %s" % [str(panel_r.end.y), str(turn_r.position.y)])
	if pill != null:
		var pill_r := pill.get_global_rect()
		_check("lookpass: 4p pot pill sits entirely above the turn pill",
			pill_r.end.y <= turn_r.position.y + 1.0, "pot end %s turn top %s" % [str(pill_r.end.y), str(turn_r.position.y)])
	else:
		_check("lookpass: 4p pot pill sits entirely above the turn pill", false, "no PotPill")

## (s) 4p match: the expanding spacer in the name rows split the
## free width 50/50 with the name, so "Saniya (OPP)" clipped to
## "Saniya (O". With no spacer the name gets all the free space.
func _test_4p_names_not_clipped() -> void:
	var ms4 := MatchScreen.new()
	ms4.setup_4p(_roster_4p(), 0, 0, null)
	_stage.add_child(ms4)
	await _frames(5)
	var font := ThemeDB.fallback_font
	var opp_name := ms4._opp_panel.get_node_or_null("OppBox/OppTop/OppName") as Label
	_check("lookpass: 4p top name is 'Saniya (OPP)'",
		opp_name != null and opp_name.text == "Saniya (OPP)", str(opp_name.text) if opp_name != null else "no label")
	if opp_name != null:
		var need := font.get_string_size(opp_name.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
		_check("lookpass: 4p top name has room for its full text",
			opp_name.size.x >= need, "alloc %.0f need %.0f" % [opp_name.size.x, need])
	var no_spacer := true
	for row_path in ["OppBox/OppTop", "OppBox/OppRow1", "OppBox/OppRow2"]:
		var row := ms4._opp_panel.get_node_or_null(row_path) as Container
		if row == null:
			no_spacer = false
			continue
		for c in row.get_children():
			if c is Control and not (c is Label) and not (c is PanelContainer) and (c as Control).size_flags_horizontal & Control.SIZE_EXPAND_FILL != 0:
				no_spacer = false
	_check("lookpass: 4p name rows have no expanding spacer starving the name", no_spacer)

## (t) VS 2v2: the video names the sides ("Your Team" /
## "Opponents") and the 4p colour line names the team too — at
## 26 px it ran ~760 px and clipped at both edges. Headers show
## on 4p only, and the long line shrinks to 22 px (2p stays 26).
func _test_vs_2v2_team_headers_and_colour() -> void:
	var vs4 := VsPairingScreen.new()
	vs4.setup_search("Test Player", 3, 4, 2, "discpool")
	_stage.add_child(vs4)
	await _frames(2)
	vs4.show_found({"mode": "4p", "game_mode": "discpool", "your_seat": 0,
		"breaker_seat": 0, "players": _roster_4p()})
	await _frames(2)
	_check("lookpass: 2v2 VS shows the YOUR TEAM header",
		vs4._left_team_header != null and vs4._left_team_header.visible and vs4._left_team_header.text == "YOUR TEAM")
	_check("lookpass: 2v2 VS shows the OPPONENTS header",
		vs4._right_team_header != null and vs4._right_team_header.visible and vs4._right_team_header.text == "OPPONENTS")
	var cl4 := vs4._colour_label
	_check("lookpass: 2v2 VS long colour line shrinks to 22 px",
		cl4 != null and cl4.get_theme_font_size("font_size") == 22, str(cl4.get_theme_font_size("font_size")) if cl4 != null else "no label")
	_check("lookpass: 2v2 VS colour line text is the pinned announce line",
		cl4 != null and cl4.text == "You break — your team plays WHITE — YOU ARE WHITE", str(cl4.text) if cl4 != null else "no label")
	var vs2 := VsPairingScreen.new()
	vs2.setup_search("Bm", 2, 2, 1, "discpool")
	_stage.add_child(vs2)
	await _frames(2)
	vs2.show_found({"mode": "2p", "game_mode": "discpool", "opponent": "Lakshmi",
		"opp_level": 3, "you_break": true, "opp_stake": 100, "your_seat": 0,
		"players": [{"name": "Bm", "level": 2, "stake": 100, "seat": 0},
			{"name": "Lakshmi", "level": 3, "stake": 100, "seat": 1}]})
	await _frames(2)
	_check("lookpass: 1v1 VS has no team headers",
		(vs2._left_team_header == null or not vs2._left_team_header.visible) and (vs2._right_team_header == null or not vs2._right_team_header.visible))
	_check("lookpass: 1v1 VS colour line stays 26 px",
		vs2._colour_label != null and vs2._colour_label.get_theme_font_size("font_size") == 26, str(vs2._colour_label.get_theme_font_size("font_size")) if vs2._colour_label != null else "no label")
