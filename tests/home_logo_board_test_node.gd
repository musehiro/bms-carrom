extends Node

## Home logo board test (v7, user request): a SMALL code-drawn carrom
## board sits behind the 'BMS CARROM' logo on the home screen — the
## name alone sat in empty space. Board present, name present and
## readable on top of it, layout intact (mode buttons + bottom nav
## unmoved, home palette unchanged).
## Run headless: godot --headless --path . res://tests/home_logo_board_test.tscn
## Exit 0 = all pass, 1 = any fail.

var _passed := 0
var _failed := 0
var _done := false
var _wait := 0.0

var _orig_name := ""
var _orig_coins := 0
var _orig_xp := 0
# Reward state that shapes the hero side labels (and therefore the
# hero height the layout pins measure): the daily tile shows only
# while claimable, the free-coins caption names the live ladder tier,
# the AIM caption shows a countdown while assist is active. Other
# scene tests persist this state to disk (e.g. aim_toggle grants an
# hour of assist), so without a reset the pins below would depend on
# which tests ran first. Snapshot + force the fresh-player baseline
# in memory only — never Save.save(), so the disk save is untouched.
var _orig_daily_streak := 0
var _orig_last_daily := ""
var _orig_ad_count := 0
var _orig_ad_coins := 0
var _orig_ad_progress := 0
var _orig_ad_progress_tier := 0
var _orig_ad_date := ""
var _orig_aim_until := 0
var _orig_aim_ads := 0
# The verify banner also shapes the layout: when the disk save holds
# an unverified account it shows above the hero and shifts every pin
# below by its height. The pins are a no-banner layout, so force the
# backend off for the baseline (same in-memory-only pattern).
var _orig_supabase_configured := false

func _ready() -> void:
	_orig_name = Save.player_name
	_orig_coins = Save.coins
	_orig_xp = Save.xp
	_orig_daily_streak = Save.daily_streak
	_orig_last_daily = Save.last_daily_claim
	_orig_ad_count = Save.ad_count_today
	_orig_ad_coins = Save.ad_coins_today
	_orig_ad_progress = Save.ad_tier_progress
	_orig_ad_progress_tier = Save.ad_progress_tier
	_orig_ad_date = Save.ad_date
	_orig_aim_until = Save.aim_assist_until
	_orig_aim_ads = Save.aim_assist_ads_progress
	_orig_supabase_configured = Supabase.configured
	Save.player_name = "Test Player"
	Save.coins = 5432
	Save.xp = 1200
	Save.daily_streak = 0
	Save.last_daily_claim = ""
	Save.ad_count_today = 0
	Save.ad_coins_today = 0
	Save.ad_tier_progress = 0
	Save.ad_progress_tier = 0
	Save.ad_date = ""
	Save.aim_assist_until = 0
	Save.aim_assist_ads_progress = 0
	Supabase.configured = false
	_run()

func _process(delta: float) -> void:
	if _done:
		return
	_wait += delta
	if _wait > 30.0:
		print("[HomeLogoBoardTest] TIMEOUT")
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

## Colour distance (Color has no length()/distance_to()): summed
## absolute channel differences, 0..3.
func _col_dist(a: Color, b: Color) -> float:
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b)

func _finish() -> void:
	if _done:
		return
	_done = true
	print("=== %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)

func _all(node: Node) -> Array:
	var out: Array = [node]
	for c in node.get_children():
		out.append_array(_all(c))
	return out

func _find_button(node: Node, needle: String) -> Button:
	for n in node.get_children():
		if n is Button and String((n as Button).text).contains(needle):
			return n as Button
		var found := _find_button(n, needle)
		if found != null:
			return found
	return null

## A bottom-nav tab: a Button whose descendant Label says `label`.
func _find_nav_button(node: Node, label: String) -> Button:
	for n in node.get_children():
		if n is Button:
			for c in _all(n):
				if c is Label and (c as Label).text == label:
					return n as Button
		var found := _find_nav_button(n, label)
		if found != null:
			return found
	return null

func _find_board(node: Node) -> Control:
	for n in _all(node):
		if n is Control and n.has_method("board_rect") and n.has_method("board_rect_for"):
			return n as Control
	return null

func _find_logo(node: Node) -> PlayLogo:
	for n in _all(node):
		if n is PlayLogo:
			return n as PlayLogo
	return null

func _restore() -> void:
	Save.player_name = _orig_name
	Save.coins = _orig_coins
	Save.xp = _orig_xp
	Save.daily_streak = _orig_daily_streak
	Save.last_daily_claim = _orig_last_daily
	Save.ad_count_today = _orig_ad_count
	Save.ad_coins_today = _orig_ad_coins
	Save.ad_tier_progress = _orig_ad_progress
	Save.ad_progress_tier = _orig_ad_progress_tier
	Save.ad_date = _orig_ad_date
	Save.aim_assist_until = _orig_aim_until
	Save.aim_assist_ads_progress = _orig_aim_ads
	Supabase.configured = _orig_supabase_configured

func _run() -> void:
	# ---- Build the real home ----
	var home := HomeScreen.new()
	add_child(home)
	await _frames(3)
	# The board script is loaded at runtime (not referenced by type)
	# so this test also runs — and fails cleanly — on code without it.
	var board_script: GDScript = load("res://scripts/home_logo_board.gd")
	_check("logo: HomeLogoBoard script exists", board_script != null)
	var board := _find_board(home)
	var logo := _find_logo(home)
	_check("logo: small carrom board present on the home", board != null)
	_check("logo: BMS CARROM logo still present", logo != null)
	# ---- Board behind the logo, name on top of the board ----
	if board != null and logo != null:
		_check("logo: board and logo share one parent", board.get_parent() == logo.get_parent(), str(board.get_parent()))
		_check("logo: board is added before the logo (drawn behind it)", board.get_index() < logo.get_index(), "%d vs %d" % [board.get_index(), logo.get_index()])
		var brect: Rect2 = board.board_rect()
		_check("logo: board is square", is_equal_approx(brect.size.x, brect.size.y), str(brect.size))
		_check("logo: board is small (300px, far below the 680px match board)", absf(brect.size.x - 300.0) <= 1.0 and brect.size.x < 680.0, str(brect.size))
		_check("logo: board does not eat taps", board.mouse_filter == Control.MOUSE_FILTER_IGNORE)
		_check("logo: logo does not eat taps", logo.mouse_filter == Control.MOUSE_FILTER_IGNORE)
		# Board geometry: 4 pockets near the corners, 8 base circles
		# inside the surface (same ICF layout as the match board).
		if board_script != null:
			var pockets: Array = board_script.pocket_centers_for(board.size)
			_check("logo: board has 4 corner pockets", pockets.size() == 4, str(pockets.size()))
			var pockets_ok := pockets.size() == 4
			for p in pockets:
				if not brect.has_point(p):
					pockets_ok = false
				var corner_d := 1e9
				for corner in [brect.position, brect.position + Vector2(brect.size.x, 0), brect.position + Vector2(0, brect.size.y), brect.position + brect.size]:
					corner_d = minf(corner_d, (p as Vector2).distance_to(corner))
				if corner_d < 10.0 or corner_d > 60.0:
					pockets_ok = false
			_check("logo: pockets sit inside the board, near the corners", pockets_ok)
			var circles: Array = board_script.base_circle_centers_for(board.size)
			_check("logo: board has 8 base circles", circles.size() == 8, str(circles.size()))
			var circles_ok := circles.size() == 8
			var min_gap := 1e9
			for i in range(circles.size()):
				if not brect.has_point(circles[i]):
					circles_ok = false
				if (circles[i] as Vector2).distance_to(brect.get_center()) > brect.size.x * 0.45:
					circles_ok = false
				for j in range(i + 1, circles.size()):
					min_gap = minf(min_gap, (circles[i] as Vector2).distance_to(circles[j] as Vector2))
			if min_gap < 8.0:
				circles_ok = false
			_check("logo: base circles sit inside the surface, none on top of another", circles_ok, "min gap %.1f" % min_gap)
			var pal: Dictionary = board_script.palette()
			var classic: Dictionary = ShopData.board_by_id("classic")
			_check("logo: board uses the classic match-board palette", (pal["surface"] as Color).is_equal_approx(classic["surface"]) and (pal["frame"] as Color).is_equal_approx(classic["frame"]) and (pal["accent"] as Color).is_equal_approx(classic["accent"]))
		else:
			_check("logo: pockets checked (needs the board script)", false)
			_check("logo: base circles checked (needs the board script)", false)
			_check("logo: board palette checked (needs the board script)", false)
		# The name sits ON the board: the logo's centre is inside the
		# board's square, and the two rects overlap.
		var board_global: Rect2 = board.get_global_transform() * brect
		var logo_global := logo.get_global_rect()
		_check("logo: logo overlaps the board", board_global.intersects(logo_global), "%s vs %s" % [str(board_global), str(logo_global)])
		_check("logo: logo centre sits on the board", board_global.has_point(logo_global.get_center()), "%s centre %s" % [str(board_global), str(logo_global.get_center())])
	else:
		_check("logo: board/logo order checked (needs both)", false)
		_check("logo: board size checked (needs both)", false)
		_check("logo: logo overlaps the board (needs both)", false)
		_check("logo: logo centre sits on the board (needs both)", false)
	# ---- Name readable on top of the board ----
	# Gold BMS keeps its dark outline (that is what reads on light
	# wood), cream CARROM sits on the red ribbon with a big luminance
	# gap, and the board surface itself is light wood.
	var logo_consts := (load("res://scripts/play_logo.gd") as GDScript).get_script_constant_map()
	_check("logo: PlayLogo names its BMS outline (testable readability)", logo_consts.has("BMS_OUTLINE"))
	if logo_consts.has("BMS_OUTLINE"):
		var outline: Color = logo_consts["BMS_OUTLINE"]
		_check("logo: BMS outline is dark (reads on light wood)", outline.get_luminance() < 0.15, str(outline))
		_check("logo: gold BMS stands far from its dark outline", _col_dist(PlayLogo.GOLD_TEXT, outline) > 1.0, str(_col_dist(PlayLogo.GOLD_TEXT, outline)))
	if logo_consts.has("CARROM_OUTLINE") and logo_consts.has("RIBBON_TOP") and logo_consts.has("CREAM"):
		_check("logo: cream CARROM stands far from the red ribbon", absf((logo_consts["CREAM"] as Color).get_luminance() - (logo_consts["RIBBON_TOP"] as Color).get_luminance()) > 0.4, "cream %.2f ribbon %.2f" % [(logo_consts["CREAM"] as Color).get_luminance(), (logo_consts["RIBBON_TOP"] as Color).get_luminance()])
	else:
		_check("logo: CARROM/ribbon contrast checked (needs the named consts)", false)
	var surf: Color = ShopData.board_by_id("classic")["surface"]
	_check("logo: board surface is light wood (gold + dark outline read on it)", surf.get_luminance() > 0.5, str(surf))
	# ---- Layout intact: baseline pins from the pre-fix probe ----
	# (headless viewport 1280x1280): the mode buttons and bottom nav
	# sit exactly where they sat before the board was added, the logo
	# itself has not moved, and the hero still fits its own height.
	# v8 home audit: the logo's x pin is 383, not the pre-scroll 387
	# — the ScrollContainer reserves 8 px for its vertical scrollbar
	# (headless content always overflows: inflated font metrics), so
	# the centred logo sits 4 px further left. On a real display with
	# no banners the content fits, there is no scrollbar, and the
	# logo is exactly where it was.
	var carrom_btn := _find_button(home, "Carrom")
	if carrom_btn != null:
		_check("logo: Carrom mode button unmoved", absf(carrom_btn.get_global_rect().position.y - 637.0) <= 1.0, str(carrom_btn.get_global_rect()))
		var top_col: Color = carrom_btn.get("top_color")
		_check("logo: Carrom button keeps its deep green palette", top_col.is_equal_approx(UiKit.TILE_GREEN["top"]), str(top_col))
	else:
		_check("logo: Carrom mode button found for its position check", false)
		_check("logo: Carrom button keeps its deep green palette", false)
	var nav_home := _find_nav_button(home, "Home")
	if nav_home != null:
		_check("logo: bottom-nav Home tab unmoved", absf(nav_home.get_global_rect().position.y - 1507.0) <= 1.0, str(nav_home.get_global_rect()))
	else:
		_check("logo: bottom-nav Home tab found for its position check", false)
	if logo != null:
		var lg := logo.get_global_rect()
		_check("logo: logo itself unmoved", absf(lg.position.x - 383.0) <= 1.0 and absf(lg.position.y - 305.0) <= 1.0 and absf(lg.size.x - 506.0) <= 1.0 and absf(lg.size.y - 170.0) <= 1.0, str(lg))
		var hero: Control = logo
		while hero != null and not (hero is HBoxContainer):
			hero = hero.get_parent()
		_check("logo: hero row height unchanged", hero != null and absf(hero.size.y - 477.0) <= 1.0, str(hero.size.y) if hero != null else "hero not found")
	else:
		_check("logo: logo itself unmoved (needs the logo)", false)
		_check("logo: hero row height unchanged (needs the logo)", false)
	# v8 home audit: the root VBox lives inside the home's
	# ScrollContainer now, not directly under the home.
	var root_vbox: VBoxContainer = null
	for c in home.get_children():
		if c is ScrollContainer:
			for sub in (c as ScrollContainer).get_children():
				if sub is VBoxContainer:
					root_vbox = sub as VBoxContainer
	if root_vbox != null and root_vbox.get_child_count() > 0:
		var banner: Control = root_vbox.get_child(root_vbox.get_child_count() - 1)
		var banner_bottom := banner.get_global_rect().position.y + banner.get_global_rect().size.y
		_check("logo: banner-ad slot unmoved (content bottom)", absf(banner_bottom - 1706.0) <= 1.0, str(banner_bottom))
	else:
		_check("logo: banner-ad slot found for its position check", false)
	home.queue_free()
	_restore()
	_finish()
