extends Node

## v10 tourpass renders (NOT a test — captures frames and quits).
## Mounts the real screens and saves 720x1280 PNGs for eyeballing:
##   shot-stage-select.png — stage select (2 unlocked, 2 locked)
##   shot-stage-locked.png — same screen after tapping locked Palm Garden
##   shot-bms-pass.png — BMS Pass track screen
##   shot-home-pass-banner.png — home with the BMS Pass banner + WORLD TOUR tile
##   shot-vs-stage-badge.png — VS screen frozen at the pile, Sunset Court badge
## Run under Xvfb:
##   xvfb-run -a godot --path . --resolution 720x1280 \
##     res://tests/v10_tourpass_shot.tscn -- --shot-out-dir=<dir>
## Kept in tests/ because the repo already carries its shot scenes there.

var _out_dir := "user://"

var _orig_name := ""
var _orig_coins := 0
var _orig_xp := 0
var _orig_gmail := ""
var _orig_verified := false
var _orig_supabase_configured := false
var _orig_tour_wins := 0
var _orig_matches_won := 0
var _orig_tour_wins_by_stage := {}
var _orig_pass_season := ""
var _orig_pass_claimed: Array = []
var _orig_chest_slots: Array = []

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot-out-dir="):
			_out_dir = a.trim_prefix("--shot-out-dir=")
	_orig_name = Save.player_name
	_orig_coins = Save.coins
	_orig_xp = Save.xp
	_orig_gmail = Save.account_gmail
	_orig_verified = Save.account_verified
	_orig_supabase_configured = Supabase.configured
	_orig_tour_wins = Save.tour_wins
	_orig_matches_won = Save.matches_won
	_orig_tour_wins_by_stage = Save.tour_wins_by_stage.duplicate(true)
	_orig_pass_season = Save.bms_pass_season
	_orig_pass_claimed = Save.bms_pass_claimed.duplicate()
	_orig_chest_slots = Save.chest_slots.duplicate(true)
	# Staged state, in memory only (never Save.save()): level 3,
	# 5 tour wins (Sunset + Harbour open, Palm + Mountain locked),
	# 12 match wins (BMS Pass milestones 5 + 10 ready, 15 locked),
	# current season so ensure_season() never writes the save file.
	Save.player_name = "Test Player"
	Save.coins = 5432
	Save.xp = 1200
	Save.tour_wins = 5
	Save.matches_won = 12
	Save.tour_wins_by_stage = {"sunset-court": 5}
	Save.bms_pass_season = BmsPass.current_season_id()
	Save.bms_pass_claimed = []
	Save.chest_slots = []
	Save.account_gmail = "test.player@gmail.com"
	Save.account_verified = true
	Supabase.configured = false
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
		print("SHOT_SKIPPED ", name, " headless has no viewport texture")
		return
	var path: String = _out_dir + "/" + name
	var err := img.save_png(path)
	print("SHOT_SAVED ", path, " err=", err, " size=", img.get_size())

func _clear_children() -> void:
	for c in get_children():
		c.queue_free()
	await _frames(2)

func _run() -> void:
	# 1 — stage select.
	var stages := TourStageSelectScreen.new()
	add_child(stages)
	await _frames(5)
	_shot("shot-stage-select.png")
	# 2 — tap the locked Palm Garden card: the notice line refuses.
	var locked_btn: Button = stages._stage_buttons[2]["button"]
	locked_btn.pressed.emit()
	await _frames(3)
	_shot("shot-stage-locked.png")
	await _clear_children()
	# 3 — BMS Pass track screen.
	var bp := BmsPassScreen.new()
	add_child(bp)
	await _frames(5)
	_shot("shot-bms-pass.png")
	await _clear_children()
	# 4 — home with the pass banner + WORLD TOUR tile.
	var home := HomeScreen.new()
	add_child(home)
	await _frames(5)
	_shot("shot-home-pass-banner.png")
	await _clear_children()
	# 5 — VS screen, Sunset Court badge, bot found, frozen at pile.
	var vs := VsPairingScreen.new()
	vs.setup_search(Save.player_name, Save.level(), 2, Stakes.band_for_stake(150))
	vs.set_stage_name("Sunset Court")
	vs.set_subtitle("WORLD TOUR") # what Main sets for a staged tour match
	add_child(vs)
	await _frames(2)
	vs.debug_freeze("pile", {"mode": "2p", "you_break": true, "players": [
		{"id": "me", "name": Save.player_name, "level": Save.level(), "stake": 150, "seat": 0},
		{"id": "bot", "name": "Arjun Mehta", "level": 12, "stake": 150, "seat": 1}]})
	await _frames(5)
	_shot("shot-vs-stage-badge.png")
	_restore_and_quit()

func _restore_and_quit() -> void:
	Save.player_name = _orig_name
	Save.coins = _orig_coins
	Save.xp = _orig_xp
	Save.account_gmail = _orig_gmail
	Save.account_verified = _orig_verified
	Supabase.configured = _orig_supabase_configured
	Save.tour_wins = _orig_tour_wins
	Save.matches_won = _orig_matches_won
	Save.tour_wins_by_stage = _orig_tour_wins_by_stage
	Save.bms_pass_season = _orig_pass_season
	Save.bms_pass_claimed = _orig_pass_claimed
	Save.chest_slots = _orig_chest_slots
	get_tree().quit()
