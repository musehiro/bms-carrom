extends Node

## v10.1 shop-grid renders (manual eyes-on verification, NOT part of
## the test runner): the Shop screen as a 3-column grid, both tabs,
## at 720x1280 under Xvfb, to
## ~/workspace/carrom-prep/v101-renders/shopgrid/ for a human to
## compare against the video frame k_672.jpg:
##   shop-boards.png    — Shop, Boards tab, 7 board cards (3 rows)
##   shop-strikers.png  — Shop, Strikers tab, 7 striker cards (3 rows)
##   shop-pucks.png     — Shop, Pucks tab, 6 puck sets (2 rows) +
##                         Premium Puck Sets footer
##   shop-currency.png  — Shop, COINS & GEMS tab: coin packs on top,
##                        "BUY GEMS" heading, gem packs below (one page)
## Run: xvfb-run -a godot --resolution 720x1280 --path .
##      res://tests/shop_grid_v101_shot.tscn
## Exit 0 when both PNGs are written. The real save file is
## restored afterwards (in-memory values only during the run).

const OUT_DIR := "/home/hatch/workspace/carrom-prep/v101-renders/shopgrid"
const SAVE_PATH := "user://bms_carrom_save.cfg"

var _saved_cfg := ""
var _had_save := false
var _orig := {}
var _stage: Control = null

func _ready() -> void:
	_had_save = FileAccess.file_exists(SAVE_PATH)
	if _had_save:
		_saved_cfg = FileAccess.get_file_as_string(SAVE_PATH)
	_orig = {
		"name": Save.player_name, "coins": Save.coins, "xp": Save.xp,
		"gmail": Save.account_gmail, "verified": Save.account_verified,
		"configured": Supabase.configured,
		"last_daily": Save.last_daily_claim,
		"last_spin": Save.last_lucky_spin_at, "spins": Save.lucky_spins_claimed,
		"chest_slots": Save.chest_slots.duplicate(true),
		"matches_played": Save.matches_played, "tutorial_seen": Save.tutorial_seen,
		"owned_strikers": Save.owned_strikers.duplicate(),
		"equipped_striker": Save.equipped_striker,
		"owned_boards": Save.owned_boards.duplicate(),
		"equipped_board": Save.equipped_board,
	}
	Save.player_name = "Test Player"
	Save.coins = 5432
	Save.xp = 1200
	Save.account_gmail = "test.player@gmail.com"
	Save.account_verified = true
	Supabase.configured = false
	Save.last_daily_claim = Save.today_str()
	Save.last_lucky_spin_at = 0
	Save.lucky_spins_claimed = 0
	Save.chest_slots = []
	Save.matches_played = 5
	Save.tutorial_seen = true
	Save.owned_strikers = ["classic", "golden"]
	Save.equipped_striker = "golden"
	Save.owned_boards = ["classic"]
	Save.equipped_board = "classic"
	_stage = Control.new()
	UiKit.full_rect(_stage)
	add_child(_stage)
	_run()

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame

func _shot(name: String) -> void:
	await _frames(45)
	var img := get_viewport().get_texture().get_image()
	var path := OUT_DIR + "/" + name
	var err := img.save_png(path)
	print("SHOT: %s err=%d size=%s" % [path, err, str(img.get_size())])
	await _frames(2)

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	var shop := ShopScreen.new()
	_stage.add_child(shop)
	await _shot("shop-boards.png")
	(shop as ShopScreen)._set_tab("strikers")
	await _shot("shop-strikers.png")
	(shop as ShopScreen)._set_tab("pucks")
	await _shot("shop-pucks.png")
	(shop as ShopScreen)._set_tab("currency")
	await _shot("shop-currency.png")
	shop.queue_free()
	# Restore the real save.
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
	print("SHOPGRID SHOTS DONE")
	get_tree().quit(0)
