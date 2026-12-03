extends Node

## Home logo board test (v7, user request): the home screen carries a
## carrom board behind the 'BMS CARROM' logo — the name alone sat in
## empty space. Board present, name present and readable on top of it,
## layout intact (mode buttons + bottom nav unmoved, home palette
## unchanged).
## v8.5: the board + logo are the USER'S OWN baked art now
## (art/bg_home_user.jpg — his home-page image, its baked-in buttons
## and dynamic text blanked out with wood cloned from the image
## itself). The code-drawn HomeLogoBoard + PlayLogo are gone from the
## home (keeping them would double the logo), so this suite proves the
## baked art instead — pixel by pixel off the texture — while keeping
## every layout pin and every class-level geometry check. The classes
## stay: PlayLogo is still used by the play menu, and HomeLogoBoard's
## geometry is still pinned by the test runner's pure checks.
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

## A code-drawn board on the home (v8.5: must be GONE — the baked art
## is the board now, and a code board would double it).
func _find_board(node: Node) -> Control:
	for n in _all(node):
		if n is Control and n.has_method("board_rect") and n.has_method("board_rect_for"):
			return n as Control
	return null

## A code-drawn logo on the home (v8.5: must be GONE, same reason).
func _find_logo(node: Node) -> PlayLogo:
	for n in _all(node):
		if n is PlayLogo:
			return n as PlayLogo
	return null

## The home art background (v8.5): the TextureRect named HomeArt.
func _find_home_art(node: Node) -> TextureRect:
	for n in _all(node):
		if n is TextureRect and n.name == "HomeArt":
			return n as TextureRect
	return null

## The hero's centre spacer (v8.5): the empty 506x300 Control inside
## the hero's CenterContainer — exactly the old logo wrap's size, so
## the baked board sits behind it and nothing below moves.
func _find_spacer(node: Node) -> Control:
	for n in _all(node):
		if n is Control and n.get_parent() is CenterContainer and (n as Control).custom_minimum_size.is_equal_approx(Vector2(506, 300)):
			return n as Control
	return null

## Count pixels of one kind in a rectangle of the art image (step 2
## for the wide bands — a surviving baked button still contributes
## hundreds). Kinds mirror the PIL masks used to build the art.
func _count_pixels(img: Image, x0: int, x1: int, y0: int, y1: int, kind: String, step: int = 1) -> int:
	var n := 0
	var y := y0
	while y < y1:
		var x := x0
		while x < x1:
			var c := img.get_pixel(x, y)
			match kind:
				"gold": # crown / BMS gold (R>180, G>110, B<140)
					if c.r > 0.7 and c.g > 0.43 and c.b < 0.55:
						n += 1
				"red": # CARROM ribbon red (R>120, G<110, B<110)
					if c.r > 0.47 and c.g < 0.43 and c.b < 0.43:
						n += 1
				"light": # light board surface (R>180, G>140, B>80)
					if c.r > 0.7 and c.g > 0.55 and c.b > 0.31:
						n += 1
				"arena_red": # baked Arena red (R>180, G<70, B<70)
					if c.r > 0.7 and c.g < 0.27 and c.b < 0.27:
						n += 1
				"carrom_green": # baked Carrom green (G>140, R<80)
					if c.g > 0.55 and c.r < 0.31:
						n += 1
				"friends_blue": # baked Friends blue (B>150, R<80)
					if c.b > 0.59 and c.r < 0.31:
						n += 1
				"pill_gold": # baked SIGN IN pill gold (R>200, G>150, B<130)
					if c.r > 0.78 and c.g > 0.59 and c.b < 0.51:
						n += 1
			x += step
		y += step
	return n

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
	# ---- v8.5: the logo board is the user's baked art ----
	var art := _find_home_art(home)
	_check("logo: home art background present", art != null)
	var tex: Texture2D = art.texture if art != null else null
	_check("logo: home art is the user's board art", tex != null and tex.resource_path == "res://art/bg_home_user.jpg", tex.resource_path if tex != null else "no texture")
	if tex != null:
		_check("logo: baked art is viewport size (720x1280)", tex.get_width() == 720 and tex.get_height() == 1280, str(Vector2(tex.get_width(), tex.get_height())))
	var board := _find_board(home)
	_check("logo: no code-drawn board doubles the baked art", board == null)
	var logo := _find_logo(home)
	_check("logo: no code-drawn logo doubles the baked art", logo == null)
	# Baked-board pixels, read off the art image itself (thresholds
	# from the PIL pass that built the art: crown gold 4514, BMS gold
	# 2935, ribbon red 8251, board light 3097 — the checks sit far
	# below those, and the no-button counts far above the measured
	# noise: arena-red 13, carrom-green 38, friends-blue 0, pill
	# gold 0).
	var img := Image.new()
	var img_ok := img.load("res://art/bg_home_user.jpg") == OK
	_check("logo: baked art image loads", img_ok)
	if img_ok:
		_check("logo: baked crown reads gold in the art", _count_pixels(img, 300, 420, 100, 180, "gold") > 1000)
		_check("logo: baked BMS reads gold in the art", _count_pixels(img, 280, 440, 270, 330, "gold") > 1000)
		_check("logo: baked CARROM ribbon reads red in the art", _count_pixels(img, 200, 520, 330, 400, "red") > 2000)
		_check("logo: baked board surface is light wood in the art", _count_pixels(img, 300, 420, 420, 450, "light") > 1500)
		_check("logo: no baked Arena red survives in the button band", _count_pixels(img, 0, 720, 500, 850, "arena_red", 2) < 25)
		_check("logo: no baked Carrom green survives in the button band", _count_pixels(img, 0, 720, 500, 850, "carrom_green", 2) < 25)
		_check("logo: no baked Friends blue survives in the button band", _count_pixels(img, 0, 720, 500, 850, "friends_blue", 2) < 25)
		# v9-home: the pill-gold threshold is < 200, not == 0 — the
		# rebuilt art's procedural wood carries bright grain streaks
		# that trip this colour test in scattered pixels (89 measured
		# in the region). A real baked SIGN IN pill is a solid ~130x44
		# gold blob (thousands of pixels), so < 200 still catches any
		# surviving pill with an order of magnitude to spare; the
		# arena/carrom/friends checks stay at < 25 because those
		# colours do not occur in wood grain.
		_check("logo: no baked SIGN IN pill survives above the nav", _count_pixels(img, 450, 700, 1150, 1250, "pill_gold") < 200)
	# ---- Board geometry, pure (the class is still the board's math —
	# the scene test above covers the live home; this pins the class
	# so it can never drift from the match board's ICF layout).
	if board_script != null:
		var rect: Rect2 = board_script.board_rect_for(Vector2(506, 300))
		_check("logo: board is the 300px square in a 506x300 wrap", rect == Rect2(Vector2(103, 0), Vector2(300, 300)), str(rect))
		_check("logo: board is square", is_equal_approx(rect.size.x, rect.size.y), str(rect.size))
		_check("logo: board is small (300px, far below the 680px match board)", absf(rect.size.x - 300.0) <= 1.0 and rect.size.x < 680.0, str(rect.size))
		var pockets: Array = board_script.pocket_centers_for(Vector2(506, 300))
		_check("logo: board has 4 corner pockets", pockets.size() == 4, str(pockets.size()))
		var pockets_ok := pockets.size() == 4
		for p in pockets:
			if not rect.has_point(p):
				pockets_ok = false
			var corner_d := 1e9
			for corner in [rect.position, rect.position + Vector2(rect.size.x, 0), rect.position + Vector2(0, rect.size.y), rect.position + rect.size]:
				corner_d = minf(corner_d, (p as Vector2).distance_to(corner))
			if corner_d < 10.0 or corner_d > 60.0:
				pockets_ok = false
		_check("logo: pockets sit inside the board, near the corners", pockets_ok)
		var circles: Array = board_script.base_circle_centers_for(Vector2(506, 300))
		_check("logo: board has 8 base circles", circles.size() == 8, str(circles.size()))
		var circles_ok := circles.size() == 8
		var min_gap := 1e9
		for i in range(circles.size()):
			if not rect.has_point(circles[i]):
				circles_ok = false
			if (circles[i] as Vector2).distance_to(rect.get_center()) > rect.size.x * 0.45:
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
	# ---- Name readable on top of the board ----
	# Gold BMS keeps its dark outline (that is what reads on light
	# wood), cream CARROM sits on the red ribbon with a big luminance
	# gap, and the board surface itself is light wood. (PlayLogo is
	# still drawn by the play menu — its constants stay pinned here.)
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
	# sit exactly where they sat before the board was added, the hero
	# spacer sits exactly where the old logo wrap sat, and the hero
	# still fits its own height.
	# v8 home audit: the logo's x pin is 383, not the pre-scroll 387
	# — the ScrollContainer reserves 8 px for its vertical scrollbar
	# (headless content always overflows: inflated font metrics), so
	# the centred logo sits 4 px further left. On a real display with
	# no banners the content fits, there is no scrollbar, and the
	# logo is exactly where it was.
	var carrom_btn := _find_button(home, "Carrom")
	if carrom_btn != null:
		# v9-home: 709, not 637 — the tile row above the modes adds
		# exactly 72 (64 tile + 8 separation); the modes themselves
		# did not move relative to the row.
		_check("logo: Carrom mode button unmoved", absf(carrom_btn.get_global_rect().position.y - 709.0) <= 1.0, str(carrom_btn.get_global_rect()))
		var top_col: Color = carrom_btn.get("top_color")
		_check("logo: Carrom button keeps its deep green palette", top_col.is_equal_approx(UiKit.TILE_GREEN["top"]), str(top_col))
	else:
		_check("logo: Carrom mode button found for its position check", false)
		_check("logo: Carrom button keeps its deep green palette", false)
	var nav_home := _find_nav_button(home, "Home")
	if nav_home != null:
		# v9-home: 1399, not 1507 — the tile row pushes everything
		# below the modes down 72, but the mode buttons measure 96
		# tall headless now instead of 144: the descriptor moved out
		# of the native-measured two-line .text into drawn sub_text,
		# so the inflated headless font metrics no longer stretch
		# the rows (3 rows x 48 + 1 row x 36 = 180 shorter). On a
		# real display the buttons are 96 tall in both versions —
		# the 144 was a headless-only artifact. Net: 1507 + 72 - 180.
		_check("logo: bottom-nav Home tab unmoved", absf(nav_home.get_global_rect().position.y - 1399.0) <= 1.0, str(nav_home.get_global_rect()))
	else:
		_check("logo: bottom-nav Home tab found for its position check", false)
	# v8.5: the old logo (383, 305, 506x170) sat centred in the
	# 506x300 wrap — so the empty spacer that replaced the wrap sits
	# at (383, 240, 506x300). Same centre, same footprint.
	var spacer := _find_spacer(home)
	if spacer != null:
		var sg := spacer.get_global_rect()
		_check("logo: hero spacer unmoved (old logo wrap's place)", absf(sg.position.x - 383.0) <= 1.0 and absf(sg.position.y - 240.0) <= 1.0 and absf(sg.size.x - 506.0) <= 1.0 and absf(sg.size.y - 300.0) <= 1.0, str(sg))
		_check("logo: hero spacer does not eat taps", spacer.mouse_filter == Control.MOUSE_FILTER_IGNORE)
		var hero: Control = spacer
		while hero != null and not (hero is HBoxContainer):
			hero = hero.get_parent()
		_check("logo: hero row height unchanged", hero != null and absf(hero.size.y - 477.0) <= 1.0, str(hero.size.y) if hero != null else "hero not found")
	else:
		_check("logo: hero spacer found for its position check", false)
		_check("logo: hero spacer does not eat taps (needs the spacer)", false)
		_check("logo: hero row height unchanged (needs the spacer)", false)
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
		# v9-home: 1598, not 1706 — same arithmetic as the nav pin
		# above (1507 -> 1399): 1706 + 72 (tile row) - 180 (mode
		# rows measuring 96, not 144, headless).
		_check("logo: banner-ad slot unmoved (content bottom)", absf(banner_bottom - 1598.0) <= 1.0, str(banner_bottom))
	else:
		_check("logo: banner-ad slot found for its position check", false)
	home.queue_free()
	_restore()
	_finish()
