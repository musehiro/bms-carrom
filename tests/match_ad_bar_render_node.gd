extends Node

## v10.1 match ad bar renders (manual eyes-on verification, NOT part
## of the test runner): two 720x1280 PNGs under
## ~/workspace/carrom-prep/v101-renders/adbar/ —
##   1. midmatch-adbar-placeholder.png — mid-match, the bottom ad bar
##      showing the labelled "AD / Sponsored" placeholder (headless /
##      desktop has no fill, so the placeholder is what a real phone
##      shows while the test banner loads or on no fill).
##   2. result-adbar-banner-hidden.png — the result screen: the
##      banner is hidden, the placeholder is restored in the slot.
## Run: xvfb-run -a godot --resolution 720x1280 --path . res://tests/match_ad_bar_render.tscn
## Exit 0 when both PNGs are written.

const SAVE_PATH := "user://bms_carrom_save.cfg"
const OUT_DIR := "/home/hatch/workspace/carrom-prep/v101-renders/adbar"

var _saved_cfg := ""
var _had_save := false
var _orig_name := ""
var _orig_coins := 0

func _ready() -> void:
	_had_save = FileAccess.file_exists(SAVE_PATH)
	if _had_save:
		_saved_cfg = FileAccess.get_file_as_string(SAVE_PATH)
	_orig_name = String(Save.player_name)
	_orig_coins = int(Save.coins)
	Save.account_gmail = "test.player@gmail.com"
	Save.player_name = "BMS"
	Save.coins = 1000
	Save.save()
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	get_window().size = Vector2i(720, 1280)
	await _phase_midmatch()
	await _phase_result()
	_restore_save()
	get_tree().quit(0)

func _restore_save() -> void:
	Save.player_name = _orig_name
	Save.coins = _orig_coins
	Save.save()
	if _had_save:
		var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		if f:
			f.store_string(_saved_cfg)
			f.close()
		Save.load_save()
	elif FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(SAVE_PATH)
		Save.load_save()

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame

func _shot(path: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png(path)
	print("SHOT: %s err=%d size=%s" % [path, err, str(img.get_size())])

func _phase_midmatch() -> void:
	var m := MatchScreen.new()
	m.setup("solo", 0, 0, "Medium Bot", 2, null, 1)
	add_child(m)
	await _frames(30)
	print("RENDER midmatch: banner_shown=", Ads._banner_shown, " placeholder_visible=", m._ad_placeholder.visible)
	await _shot(OUT_DIR + "/midmatch-adbar-placeholder.png")
	m.queue_free()
	await _frames(3)

func _phase_result() -> void:
	var m := MatchScreen.new()
	m.setup("solo", 0, 0, "Medium Bot", 2, null, 1)
	add_child(m)
	await _frames(30)
	m._show_result()
	await _frames(10)
	print("RENDER result: banner_shown=", Ads._banner_shown, " placeholder_visible=", m._ad_placeholder.visible, " result_shown=", m.result_shown)
	await _shot(OUT_DIR + "/result-adbar-banner-hidden.png")
	m.queue_free()
	await _frames(3)
