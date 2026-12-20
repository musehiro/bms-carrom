extends Node
## Dec 15 14:53 (user): fresh screenshot of EVERY page, sent to him
## each one separately. Manual eyes-on renders, NOT part of the
## test runner. Run:
##   xvfb-run -a godot --resolution 720x1640 --path . \
##     res://tests/dec15_all_pages_shot.tscn
## Saves 16 page PNGs to OUT_DIR (app icon is icon.png itself).
## Staged Save values are in-memory only; the real save file is
## restored afterwards.

var OUT_DIR := "/tmp/allpages"
const SAVE_PATH := "user://bms_carrom_save.cfg"

var _saved_cfg := ""
var _had_save := false
var _stage: Control = null
var _shots := 0

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		OUT_DIR = args[0]
	_had_save = FileAccess.file_exists(SAVE_PATH)
	if _had_save:
		_saved_cfg = FileAccess.get_file_as_string(SAVE_PATH)
	Save.player_name = "Bm"
	Save.coins = 125000
	Save.gems = 25
	Save.xp = 1200
	Save.account_gmail = "test.player@gmail.com"
	Save.account_verified = true
	Supabase.configured = false
	Save.last_daily_claim = Save.today_str()
	Save.last_lucky_spin_at = 0
	Save.lucky_spins_claimed = 0
	Save.chest_slots = []
	Save.matches_played = 12
	Save.matches_won = 7
	Save.tutorial_seen = true
	Save.tour_wins = 5
	Save.tour_wins_by_stage = {"sunset-court": 5}
	Save.bms_pass_season = BmsPass.current_season_id()
	Save.bms_pass_claimed = []
	_stage = Control.new()
	UiKit.full_rect(_stage)
	add_child(_stage)
	_run()

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame

func _shot(page_name: String) -> void:
	await _frames(60)
	var img := get_viewport().get_texture().get_image()
	var path := OUT_DIR + "/" + page_name
	var err := img.save_png(path)
	_shots += 1
	print("SHOT: %s err=%d size=%s" % [path, err, str(img.get_size())])
	await _frames(2)

func _clear() -> void:
	for c in _stage.get_children():
		c.queue_free()
	await _frames(5)

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	# 01 home (+ 16 settings popup over it later). Dec 15 fix:
	# the REAL home main.gd _show_home uses is home_dec11.gd
	# (palace, art/home_user/); HomeScreen (home.gd) is the OLD
	# blue/green/purple DISC POOL home the user rejected.
	var home = preload("res://scripts/home_dec11.gd").new()
	_stage.add_child(home)
	await _shot("01-home.png")
	home._settings()
	await _shot("16-settings.png")
	await _clear()
	# 02 shop
	var shop = preload("res://scripts/shop_dec12.gd").new()
	_stage.add_child(shop)
	await _shot("02-shop.png")
	await _clear()
	# 03-06 equipment tabs: strikers / boards / carrom men / powers
	var tab_names := ["03-equipment-strikers.png", "04-boards.png",
		"05-pucks.png", "06-powers.png"]
	for i in range(4):
		var eq = preload("res://scripts/equipment_dec12.gd").new()
		eq.tab = i
		_stage.add_child(eq)
		await _shot(tab_names[i])
		await _clear()
	# 07 friends
	var friends = preload("res://scripts/friends_dec13.gd").new()
	_stage.add_child(friends)
	await _shot("07-friends.png")
	await _clear()
	# 08 leaderboard
	var board = preload("res://scripts/leaderboard_dec13.gd").new()
	_stage.add_child(board)
	await _shot("08-leaderboard.png")
	await _clear()
	# 09 BMS pass
	var pass_screen := BmsPassScreen.new()
	_stage.add_child(pass_screen)
	await _shot("09-pass.png")
	await _clear()
	# 10 stages (stage carousel, Carrom)
	var car = preload("res://scripts/stage_carousel.gd").new()
	car.mode_name = "Carrom"
	car.pieces = 9
	_stage.add_child(car)
	await _shot("10-stages.png")
	await _clear()
	# 11 VS (found, chest coin-fall, bigger MREC ad slot)
	var vs := VsPairingScreen.new()
	vs.setup_search("Bm", 2, 2, 1, "classic")
	_stage.add_child(vs)
	await _frames(5)
	vs.debug_freeze("rain", {"mode": "2p", "opponent": "VISHAN",
		"opp_level": 1, "you_break": true, "opp_stake": 68, "your_seat": 0,
		"players": [{"name": "Bm", "level": 2, "stake": 68, "seat": 0},
			{"name": "VISHAN", "level": 1, "stake": 68, "seat": 1}]})
	await _shot("11-vs.png")
	print("VS_AD pos=%s size=%s" % [str(vs._ad_slot.position), str(vs._ad_slot.size)])
	await _clear()
	# 12 match (online HUD, both profiles + piece colours)
	var ms := MatchScreen.new()
	ms.setup("online", 1, Stakes.band_for_stake(100), "VISHAN", 5, null, 0, 100, 100)
	_stage.add_child(ms)
	await _shot("12-match.png")
	await _clear()
	# 13 win / 14 lose banners. Dec 15 tap-to-claim staging: a real
	# 60,000 pot (30,000 entry each) held for claim, +1 gem, chest
	# awarded — no sample +100,000 anywhere.
	for won in [true, false]:
		var flow := WinLoseFlow.new()
		flow.won = won
		flow.win_coins = 60000
		flow.coins_claimable = 60000
		flow.bonus_base = 60000
		flow.win_gems = WinLoseFlow.gems_for_pot(60000)
		flow.chest_awarded = true
		flow.entry_fee = 30000
		flow.player_name = "Bm"
		flow.opponent_name = "VISHAN"
		_stage.add_child(flow)
		await _frames(3)
		flow.show_banner()
		if won:
			await _shot("13-win.png")
		else:
			# Lose banner auto-advances after 2.4s — capture it
			# before it becomes the Coin Rewards refund page.
			await _frames(45)
			var img := get_viewport().get_texture().get_image()
			img.save_png(OUT_DIR + "/14-lose.png")
			_shots += 1
			print("SHOT: 14-lose.png size=%s" % str(img.get_size()))
		await _clear()
	# 15 profile
	var profile := ProfileScreen.new()
	_stage.add_child(profile)
	await _shot("15-profile.png")
	await _clear()
	# Dec 15 16:28: Play page REMOVED (duplicate) — no shot;
	# WORLD TOUR / NEARBY / SEARCH FRIEND / SAME LEVEL are on
	# home (01-home.png) now.
	# 17 world tour (Dec 15 night redesign) + 18 victory chests
	Save.tour_wins = 0
	Save.chest_slots = [{"tier": "Bronze", "state": "locked", "unlock_at": 0}]
	var wt := TourStageSelectScreen.new()
	_stage.add_child(wt)
	await _shot("17-world-tour.png")
	await _clear()
	var ch := Chests.new()
	_stage.add_child(ch)
	ch.setup(true)
	await _shot("18-victory-chests.png")
	await _clear()
	_restore()
	print("ALL_PAGES_DONE shots=%d" % _shots)
	get_tree().quit(0 if _shots == 18 else 1)

func _restore() -> void:
	if _had_save:
		var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		if f:
			f.store_string(_saved_cfg)
			f.close()
		Save.load_save()
	elif FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(SAVE_PATH)
		Save.load_save()
