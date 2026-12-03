extends Node

## v10.1 look-pass renders (manual eyes-on verification, NOT part of
## the test runner): re-renders every screen this pass changed, at
## 720x1280 under Xvfb, one PNG per screen, to
## ~/workspace/carrom-prep/v101-renders/lookpass/ for a human to
## compare against its video frame:
##   entry.png         — entry screen, centred stack (k_5)
##   home.png          — home, 12 px side captions (k_70)
##   stage-select.png  — World Tour stage cards, tile shape (video 10:10)
##   vs.png            — VS screen, big badge + blue avatars (k_100)
##   coin-rewards.png  — Coin Rewards, landed 100%, plain numbers (k_472)
##   winner.png        — Winner screen, name tag + Winner caption (k_571)
##   profile.png       — Profile screen, square avatar (k_684)
##   equipment.png     — Equipment, Strikers tab, thumbnails (k_620)
##   shop.png          — Shop, Boards tab, thumbnails (video 11:10)
##   chests.png        — Victory Chests, outline empty slots (k_602)
##   lucky-wheel.png   — Lucky Shot wheel, upright labels (video 16:20)
##   lucky-result.png  — Lucky Shot result, landed 250 wedge
##   quickchat.png     — quick-chat open WITH a live toast: the toast
##                       must be hidden, not striped across the panel
##                       (video 16:50)
##   vs-2v2.png        — 2v2 VS screen, two cards per side (k_720)
##   match-2v2.png     — 2v2 match HUD, four avatars + pot (k_900)
##   settings.png      — Settings popup over home, 350 px tall
## Run: xvfb-run -a godot --resolution 720x1280 --path .
##      res://tests/lookpass_v101_shot.tscn
## Exit 0 when all sixteen PNGs are written. The real save file is
## restored afterwards (in-memory values only during the run).

const OUT_DIR := "/home/hatch/workspace/carrom-prep/v101-renders/lookpass"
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

func _clear_stage() -> void:
	for c in _stage.get_children():
		c.queue_free()
	await _frames(5)

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)

	# 1 — Entry screen: the stack centres now (top spacer), Google
	# sub-label dark amber on the white button. (k_5)
	var entry := EntryScreen.new()
	_stage.add_child(entry)
	await _shot("entry.png")
	entry.queue_free()
	await _frames(2)

	# 2 — Home: side captions at 12 px, free-coins line on one line.
	# (k_70)
	var home := HomeScreen.new()
	_stage.add_child(home)
	await _shot("home.png")

	# 3 — World Tour stage select: tile cards, art inside the arc.
	# (video 10:10)
	var stages := TourStageSelectScreen.new()
	_stage.add_child(stages)
	await _shot("stage-select.png")
	stages.queue_free()
	await _frames(2)

	# 4 — VS screen: big 440x150 badge upper-middle, blue avatars,
	# row higher. (k_100)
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

	# 5 — Coin Rewards, landed on the 100% segment: plain numbers,
	# one continuous bar, "%" only under the landed cell. (k_472)
	var rewards := CoinRewardsPopup.new()
	_stage.add_child(rewards)
	rewards.setup(400)
	await _frames(5)
	rewards.land_on(3)
	await _shot("coin-rewards.png")
	rewards.queue_free()
	await _frames(2)

	# 6 — Winner screen (solo Disc Pool win): the tag over the
	# winner avatar is the player name, "Winner" the caption under
	# it — no stutter under "★ WINNER ★". (k_571)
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

	# 7 — Profile screen: the avatar is square now. (k_684)
	var profile := ProfileScreen.new()
	_stage.add_child(profile)
	await _shot("profile.png")
	profile.queue_free()
	await _frames(2)

	# 8 — Equipment, Strikers tab: code-drawn thumbnails on every
	# card, USING on the equipped card. (k_620)
	var eq := EquipmentScreen.new()
	_stage.add_child(eq)
	await _shot("equipment.png")
	eq.queue_free()
	await _frames(2)

	# 9 — Shop, Boards tab: mini-board thumbnails on every row,
	# USING on the equipped board. (video 11:10)
	var shop := ShopScreen.new()
	_stage.add_child(shop)
	await _shot("shop.png")
	shop.queue_free()
	await _frames(2)

	# 10 — Victory Chests, one locked Bronze slot: empty slots draw
	# a faint outline only; the chest lid is a trapezoid now.
	# (k_602 / video 10:00)
	Save.chest_slots = [{"tier": "Bronze", "state": "locked", "unlock_at": 0}]
	var chests := Chests.new()
	_stage.add_child(chests)
	chests.setup(true)
	await _shot("chests.png")
	chests.queue_free()
	await _frames(2)

	# 11 — Lucky Shot wheel, free shot ready: every wedge label
	# upright, bottom "150" reads normally. (video 16:20)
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

	# 13 — Quick-chat open on a staked online board WITH a live
	# toast: the toast must be hidden while the panel is open, not
	# striped across the panel's top edge. (video 16:50)
	var ms := MatchScreen.new()
	ms.setup("online", 1, Stakes.band_for_stake(100), "Ben", 5, null, 0, 100, 100)
	_stage.add_child(ms)
	await _frames(5)
	ms._show_message("Pot all your pucks to win the match", 30.0)
	ms._on_chat_pressed()
	await _shot("quickchat.png")
	ms.queue_free()
	await _frames(2)

	# 14 — 2v2 VS screen: two cards per side, pot pill, Start
	# Match. (k_720)
	var vs4 := VsPairingScreen.new()
	vs4.setup_search("Test Player", 3, 4, 2, "discpool")
	_stage.add_child(vs4)
	await _frames(5)
	vs4.show_found({"mode": "4p", "game_mode": "discpool", "your_seat": 0,
		"breaker_seat": 0, "players": [
			{"name": "Test Player", "level": 3, "stake": 100, "seat": 0},
			{"name": "Saniya", "level": 5, "stake": 100, "seat": 1},
			{"name": "Guest_968", "level": 2, "stake": 100, "seat": 2},
			{"name": "Aadil", "level": 4, "stake": 100, "seat": 3}]})
	vs4.debug_frozen = true
	if vs4._pot_label != null:
		vs4._pot_label.modulate.a = 1.0
	await _shot("vs-2v2.png")
	vs4.queue_free()
	await _frames(2)

	# 15 — 2v2 match HUD: four avatars, team scores, pot pill,
	# colour line in the names row. (k_900)
	var ms4 := MatchScreen.new()
	ms4.setup_4p([
		{"name": "Test Player", "level": 3, "stake": 100, "seat": 0},
		{"name": "Saniya", "level": 5, "stake": 100, "seat": 1},
		{"name": "Guest_968", "level": 2, "stake": 100, "seat": 2},
		{"name": "Aadil", "level": 4, "stake": 100, "seat": 3}], 0, 0, null)
	_stage.add_child(ms4)
	await _frames(5)
	await _shot("match-2v2.png")
	ms4.queue_free()
	await _frames(2)

	# 16 — Settings popup over home: 350 px tall, no dead space.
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
	Save.owned_boards = _orig["owned_boards"]
	Save.equipped_board = _orig["equipped_board"]
	if _had_save:
		var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		if f:
			f.store_string(_saved_cfg)
			f.close()
		Save.load_save()
	elif FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(SAVE_PATH)
		Save.load_save()
