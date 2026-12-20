extends Node
## Dec 19 night crash-again verify (user v14.7: board shown,
## entering a match the app closes, freeze remains in the
## background). Sequential after the v14.8 32-bit build.
## Fixes under test:
##  1. Match/VS banners never initialize the native AdMob SDK —
##     that first native call 0.6 s after the board appeared is
##     the entry-crash suspect (Dec 7 precedent). Placeholder
##     only until an explicit ad use starts the SDK.
##  2. BoardView quality: RAM tier at start (3 GB low, 2 GB
##     minimal) + frame sampler in EVERY phase (idle/aim too,
##     not only while pieces roll) + ~12 fps idle redraw.
##  3. Friends invite/group polling paused during a match
##     (presence heartbeat keeps running).
##  4. ThreadedPreload.release_except frees pinned page art.
##  5. Match entry integration: board up, no banner/init,
##     Friends.match_active set then cleared on exit, screenshot.
##   xvfb-run godot --resolution 720x1640 --path . \
##     res://tests/dec19_crash_again_verify.tscn -- <outdir>
var OUT := "/tmp/crashagain"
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

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		OUT = args[0]
	DirAccess.make_dir_recursive_absolute(OUT)
	var snap := {}
	for k in ["player_name", "coins", "tutorial_seen",
			"equipped_striker", "equipped_board", "equipped_trail"]:
		snap[k] = Save.get(k)
	Save.player_name = "BMS BUDDHIKA"
	Save.coins = 125000
	Save.tutorial_seen = true
	Save.equipped_striker = "striker01"
	Save.equipped_board = "board01"
	Save.equipped_trail = "none"

	# --- 1: banners never start the native SDK.
	Ads.hide_match_banner()
	Ads.hide_vs_banner()
	Ads._sdk_initialized = false
	_check("match banner refused while SDK uninitialized",
		not Ads.show_match_banner() and not Ads._banner_shown)
	_check("match banner did not initialize SDK", not Ads._sdk_initialized)
	_check("vs banner refused + no init",
		not Ads.show_vs_banner() and not Ads._sdk_initialized)
	Ads.initialize_sdk() # explicit ad use (simulated off-Android)
	_check("banner shows once SDK already running",
		Ads.show_match_banner() and Ads._banner_shown)
	Ads.hide_match_banner()
	Ads._sdk_initialized = false

	# --- 2: quality tiers.
	_check("RAM tier: unknown -> full",
		BoardView.quality_tier_for_ram(0) == "full")
	_check("RAM tier: 2GB -> minimal",
		BoardView.quality_tier_for_ram(2 * 1024 * 1024 * 1024) == "minimal")
	_check("RAM tier: 3GB -> low",
		BoardView.quality_tier_for_ram(3 * 1024 * 1024 * 1024) == "low")
	_check("RAM tier: 8GB -> full",
		BoardView.quality_tier_for_ram(8 * 1024 * 1024 * 1024) == "full")
	_check("idle redraw ~12fps", BoardView.IDLE_REDRAW_SECONDS >= 0.08,
		str(BoardView.IDLE_REDRAW_SECONDS))
	# Idle-phase slow frames now drop the tier (pieces still).
	var bv := BoardView.new()
	add_child(bv)
	await _frames(3)
	bv.pieces = CarromPhysics.setup_pieces() # all still = idle/aim phase
	bv.quality_low = false
	bv.quality_minimal = false
	for i in range(45):
		bv._process(0.04)
	_check("slow IDLE frames drop to minimal", bv.quality_low and bv.quality_minimal)
	var bv2 := BoardView.new()
	add_child(bv2)
	await _frames(3)
	bv2.pieces = CarromPhysics.setup_pieces()
	bv2.quality_low = false
	bv2.quality_minimal = false
	for i in range(45):
		bv2._process(0.016)
	_check("fast idle frames keep full quality",
		not bv2.quality_low and not bv2.quality_minimal)
	bv.queue_free()
	bv2.queue_free()
	await _frames(2)

	# --- 3: Friends polling paused mid-match, heartbeat exempt.
	var was_listening: bool = Friends._listening
	Friends._listening = true
	Friends.match_active = true
	Friends._incoming_timer = 999.0
	Friends._poll_timer = 999.0
	Friends._presence_timer = 0.0
	Friends._process(0.1)
	_check("invite poll paused in match", Friends._incoming_timer == 999.0,
		str(Friends._incoming_timer))
	_check("group poll paused in match", Friends._poll_timer == 999.0,
		str(Friends._poll_timer))
	_check("presence heartbeat still ticks in match",
		Friends._presence_timer > 0.0, str(Friends._presence_timer))
	Friends.match_active = false
	Friends._listening = was_listening

	# --- 4: preload release.
	var tp = load("res://scripts/threaded_preload.gd").new()
	tp.request(["res://art/royal/gameplay_bg.jpg",
		"res://art/pass_user/bg.jpg", "res://art/home_user/chest.png"])
	for i in range(120):
		tp.poll()
		if tp.is_done():
			break
		await _frames(1)
	var before: int = tp.cached_count()
	var dropped: int = tp.release_except(["res://art/royal/gameplay_bg.jpg"])
	_check("preload release drops page art, keeps match backdrop",
		before >= 2 and dropped == before - 1 and tp.cached_count() == 1,
		"before=%d dropped=%d after=%d" % [before, dropped, tp.cached_count()])

	# --- 5: match entry integration.
	Ads._sdk_initialized = false
	var m := MatchScreen.new()
	m.setup("solo", 0, 0, "BOT", 1, null, 0)
	add_child(m)
	await _frames(3)
	_check("match entered, board view up", m.board_view != null)
	_check("background polls paused while match alive", Friends.match_active)
	await get_tree().create_timer(0.8).timeout
	_check("no native banner/init after entry (placeholder only)",
		not Ads._banner_shown and not Ads._sdk_initialized)
	await _frames(8)
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + "/match-crash-again-720x1640.png")
	print("SHOT: match-crash-again-720x1640.png ", img.get_size())
	m.queue_free()
	await _frames(3)
	_check("background polls resume after match exits",
		not Friends.match_active)

	for k in snap:
		Save.set(k, snap[k])
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
