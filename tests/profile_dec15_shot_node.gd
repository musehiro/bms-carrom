extends Node
## Dec 15 profile-page screenshot harness (manual eyes-on render,
## not part of the test runner). Stages the user's sample design
## data in memory only, restores the real save afterwards.
##   xvfb-run -a godot --resolution 720x1640 --path . \
##     res://tests/profile_dec15_shot.tscn -- 1640

const SAVE_PATH := "user://bms_carrom_save.cfg"
const UI_PATH := "user://profile_ui.cfg"

var _saved := ""
var _had := false
var _saved_ui := ""
var _had_ui := false

func _ready() -> void:
	_had = FileAccess.file_exists(SAVE_PATH)
	if _had:
		_saved = FileAccess.get_file_as_string(SAVE_PATH)
	_had_ui = FileAccess.file_exists(UI_PATH)
	if _had_ui:
		_saved_ui = FileAccess.get_file_as_string(UI_PATH)
		DirAccess.remove_absolute(UI_PATH)
	Save.player_name = "BM"
	Save.account_id = "91707-sample"
	Save.xp = 1200
	Save.coins = 124900
	Save.gems = 25
	Save.matches_played = 12
	Save.matches_won = 7
	Save.win_streak = 3
	Save.set("best_win_streak", 3)
	Save.set("total_match_winnings", 200)
	Save.equipped_striker = "striker01"
	Save.equipped_board = "classic"
	Save.equipped_puck = "classic"
	Save.equipped_trail = "none"
	Save.equipped_pocket = "classic"
	Supabase.configured = false
	_run()

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame

func _shot(tag: String, name: String) -> void:
	await _frames(70)
	var img := get_viewport().get_texture().get_image()
	var path := "/tmp/profile_shots/profile-%s-%s.png" % [tag, name]
	var err := img.save_png(path)
	print("SHOT: %s err=%d size=%s" % [path, err, str(img.get_size())])

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var tag := String(args[0]) if args.size() > 0 else "1640"
	DirAccess.make_dir_recursive_absolute("/tmp/profile_shots")
	var stage := Control.new()
	UiKit.full_rect(stage)
	add_child(stage)
	var profile := ProfileScreen.new()
	stage.add_child(profile)
	await _shot(tag, "info")
	for c in profile.get_children():
		if c is ScrollContainer:
			c.scroll_vertical = int(c.get_v_scroll_bar().max_value)
			break
	await _shot(tag, "info_bottom")
	for c in profile.get_children():
		if c is ScrollContainer:
			c.scroll_vertical = 0
			break
	profile._set_tab("avatars")
	await _shot(tag, "avatars")
	profile._set_tab("frames")
	await _shot(tag, "frames")
	if _had:
		var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		f.store_string(_saved)
		f.close()
	if _had_ui:
		var f2 := FileAccess.open(UI_PATH, FileAccess.WRITE)
		f2.store_string(_saved_ui)
		f2.close()
	print("PROFILE_SHOTS_DONE")
	get_tree().quit()
