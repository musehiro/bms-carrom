extends Node

## v10.1 windows-look renders (manual eyes-on verification, NOT part
## of the test runner): mounts each restyled window at 720x1280 under
## Xvfb and saves one PNG per window to
## ~/workspace/carrom-prep/v101-renders/windows/ for a human to
## compare against its video frame:
##   stake-picker.png    — stake picker over home (k_100 family)
##   coin-rewards.png    — Coin Rewards, landed 100% (k_472)
##   winner.png          — Winner screen, Disc Pool solo win (k_571)
##   vs.png              — VS screen, Disc Pool 1v1 (k_100)
##   profile.png         — Profile screen (k_684)
##   chests.png          — Victory Chests, one Bronze slot (video 10:00)
##   stage-select.png    — World Tour stage cards (video 10:10)
##   equipment.png       — Equipment, Strikers tab (video 10:20)
##   shop.png            — Shop, Boards tab (video 11:10)
##   not-enough-coins.png — "Not enough Coins?" offer (video 11:40)
##   lucky-wheel.png     — Lucky Shot wheel (video 16:20)
##   lucky-result.png    — Lucky Shot result, +250 coins
##   quickchat.png       — quick-chat menu open on a board (video 16:50)
##   settings.png        — Settings popup over home
## Run: xvfb-run -a godot --resolution 720x1280 --path .
##      res://tests/windows_look_v101_shot.tscn
## Exit 0 when all fourteen PNGs are written. The real save file is
## restored afterwards (in-memory values only during the run).

const OUT_DIR := "/home/hatch/workspace/carrom-prep/v101-renders/windows"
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

func _clear_stage() -> void:
	for c in _stage.get_children():
		c.queue_free()
	await _frames(5)

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	# 1 — stake picker over the home screen, 500 typed in.
	var home := HomeScreen.new()
	_stage.add_child(home)
	await _frames(5)
	var pop: Dictionary = UiKit.stake_picker(5432, func(_s: int) -> void: pass)
	_stage.add_child(pop["dim"])
	(pop["stake_edit"] as LineEdit).text = "500"
	(pop["stake_edit"] as LineEdit).text_changed.emit("500")
	await _shot("stake-picker.png")
	(pop["dim"] as Control).queue_free()
	await _frames(2)

	# 2 — Coin Rewards, spinner landed on the 100% segment.
	var rewards := CoinRewardsPopup.new()
	_stage.add_child(rewards)
	rewards.setup(400)
	await _frames(5)
	rewards.land_on(3)
	await _shot("coin-rewards.png")
	rewards.queue_free()
	await _frames(2)

	# 3 — Winner screen (solo Disc Pool win).
	var ms3 := MatchScreen.new()
	ms3.setup("solo", 1, 0, "Medium Bot", 2, null, 0, 0, 0, false, false, "discpool")
	_stage.add_child(ms3)
	await _frames(5)
	ms3.rules_state["winner"] = 0
	ms3.rules_state["pocketed"] = [4, 1]
	ms3._my_coins_pocketed = 4
	ms3._any_real_shot = true
	ms3._show_result()
	await _shot("winner.png")
	ms3.queue_free()
	await _frames(2)

	# 4 — VS screen (Disc Pool 1v1, opponent found, pot showing).
	var vs := VsPairingScreen.new()
	vs.setup_search("Bm", 2, 2, 1, "discpool")
	_stage.add_child(vs)
	await _frames(5)
	vs.show_found({"mode": "2p", "game_mode": "discpool", "opponent": "Lakshmi",
		"opp_level": 3, "you_break": true, "opp_stake": 100, "your_seat": 0,
		"players": [{"name": "Bm", "level": 2, "stake": 100, "seat": 0},
			{"name": "Lakshmi", "level": 3, "stake": 100, "seat": 1}]})
	vs.debug_frozen = true
	if vs._pot_label != null:
		vs._pot_label.modulate.a = 1.0
	await _shot("vs.png")
	vs.queue_free()
	await _frames(2)

	# 5 — Profile screen.
	var profile := ProfileScreen.new()
	_stage.add_child(profile)
	await _shot("profile.png")
	profile.queue_free()
	await _frames(2)

	# 6 — Victory Chests, one locked Bronze slot.
	Save.chest_slots = [{"tier": "Bronze", "state": "locked", "unlock_at": 0}]
	var chests := Chests.new()
	_stage.add_child(chests)
	chests.setup(true)
	await _shot("chests.png")
	chests.queue_free()
	await _frames(2)

	# 7 — World Tour stage select.
	var stages := TourStageSelectScreen.new()
	_stage.add_child(stages)
	await _shot("stage-select.png")
	stages.queue_free()
	await _frames(2)

	# 8 — Equipment screen, Strikers tab, golden set equipped.
	var eq := EquipmentScreen.new()
	_stage.add_child(eq)
	await _shot("equipment.png")
	eq.queue_free()
	await _frames(2)

	# 9 — Shop, Boards tab.
	var shop := ShopScreen.new()
	_stage.add_child(shop)
	await _shot("shop.png")
	shop.queue_free()
	await _frames(2)

	# 10 — "Not enough Coins?" offer (100 coins vs a 200 fee).
	Save.coins = 100
	Save.last_daily_claim = ""
	var offer := NotEnoughCoinsPopup.new()
	_stage.add_child(offer)
	offer.setup(200)
	await _shot("not-enough-coins.png")
	offer.queue_free()
	await _frames(2)
	Save.coins = 5432
	Save.last_daily_claim = Save.today_str()

	# 11 — Lucky Shot wheel, free shot ready.
	Save.last_lucky_spin_at = 0
	Save.lucky_spins_claimed = 0
	var lucky := LuckyShot.new()
	_stage.add_child(lucky)
	lucky.setup()
	await _shot("lucky-wheel.png")
	# 12 — Lucky Shot result: landed on the 250 wedge.
	lucky.land_on(3)
	await _shot("lucky-result.png")
	lucky.queue_free()
	await _frames(2)

	# 13 — Quick-chat menu open on a staked online board.
	var ms := MatchScreen.new()
	ms.setup("online", 1, Stakes.band_for_stake(100), "Ben", 5, null, 0, 100, 100)
	_stage.add_child(ms)
	await _frames(5)
	ms._ensure_quick_chat()
	ms._quick_chat.open()
	await _shot("quickchat.png")
	ms.queue_free()
	await _frames(2)

	# 14 — Settings popup over home.
	home._open_settings_popup()
	await _shot("settings.png")
	home.queue_free()
	await _frames(2)

	_restore()
	print("RENDERS DONE")
	get_tree().quit(0)

func _restore() -> void:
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
	if _had_save:
		var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		if f:
			f.store_string(_saved_cfg)
			f.close()
		Save.load_save()
	elif FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(SAVE_PATH)
		Save.load_save()
