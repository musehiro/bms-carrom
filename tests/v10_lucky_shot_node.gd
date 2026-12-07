extends Node

## One-off v10-lucky render check: captures four 720x1280 PNGs for
## eyeballing — home with the Lucky Shot tile ("Free Shot Ready" +
## red "!" badge), the spin wheel screen, a spin result with coins
## granted, and the "Not enough Coins?" popup. Not a test — it just
## captures frames and quits. The popups sit over the real home
## screen, exactly as the player sees them.
## Run under Xvfb:
##   xvfb-run -a godot --path . --resolution 720x1280 \
##     res://tests/v10_lucky_shot.tscn -- --shot-out-dir=<dir>
## Kept in tests/ because the repo already carries its shot scenes there.

const SAVE_PATH := "user://bms_carrom_save.cfg"

var _out_dir := "user://"
var _saved_cfg := ""
var _had_save := false
var _orig := {}

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot-out-dir="):
			_out_dir = a.trim_prefix("--shot-out-dir=")
	_had_save = FileAccess.file_exists(SAVE_PATH)
	if _had_save:
		_saved_cfg = FileAccess.get_file_as_string(SAVE_PATH)
	_orig = {
		"name": Save.player_name, "coins": Save.coins, "xp": Save.xp,
		"gmail": Save.account_gmail, "verified": Save.account_verified,
		"configured": Supabase.configured,
		"last_daily": Save.last_daily_claim,
		"last_spin": Save.last_lucky_spin_at, "spins": Save.lucky_spins_claimed,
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
	_run()

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame

func _shot(name: String) -> void:
	var img: Image = null
	var tex := get_viewport().get_texture()
	if tex != null:
		img = tex.get_image()
	if img == null:
		print("SHOT_SKIPPED headless has no viewport texture: ", name)
		return
	var path: String = _out_dir + "/" + name
	var err := img.save_png(path)
	print("SHOT_SAVED ", path, " err=", err, " size=", img.get_size())

func _run() -> void:
	var stage := Control.new()
	UiKit.full_rect(stage)
	add_child(stage)
	var home := HomeScreen.new()
	stage.add_child(home)
	await _frames(5)
	_shot("lucky-home-tile.png")
	# Wheel screen (free shot ready).
	var pop := LuckyShot.new()
	stage.add_child(pop)
	pop.setup()
	await _frames(5)
	_shot("lucky-wheel.png")
	# Spin result: land on the 10-gem wedge, gems granted.
	pop.land_on(3)
	await _frames(3)
	_shot("lucky-result.png")
	pop.queue_free()
	await _frames(2)
	# Not-enough-coins offer: 100 coins against a 200 entry fee, daily
	# bonus still claimable so both offer paths show.
	Save.coins = 100
	Save.last_daily_claim = ""
	home.refresh()
	var offer := NotEnoughCoinsPopup.new()
	stage.add_child(offer)
	offer.setup(200)
	await _frames(5)
	_shot("lucky-not-enough.png")
	_restore_and_quit()

func _restore_and_quit() -> void:
	Save.player_name = _orig["name"]
	Save.coins = _orig["coins"]
	Save.xp = _orig["xp"]
	Save.account_gmail = _orig["gmail"]
	Save.account_verified = _orig["verified"]
	Supabase.configured = _orig["configured"]
	Save.last_daily_claim = _orig["last_daily"]
	Save.last_lucky_spin_at = _orig["last_spin"]
	Save.lucky_spins_claimed = _orig["spins"]
	if _had_save:
		var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		if f:
			f.store_string(_saved_cfg)
			f.close()
		Save.load_save()
	elif FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(SAVE_PATH)
		Save.load_save()
	get_tree().quit()
