extends Node

## One-off Free Coins render check (v10.4 neon): mounts the REAL Main,
## opens the ladder panel exactly as the player sees it, and saves one
## 720x1280 PNG for eyeballing. Not a test — it just captures a frame
## and quits. The panel sits over the real home screen.
## Run under Xvfb:
##   xvfb-run -a godot --path . --resolution 720x1280 \
##     res://tests/free_coins_shot.tscn -- --shot-out-dir=<dir>
## Kept in tests/ because the repo already carries its shot scenes there.

var _out_dir := "user://"
var _orig := {}

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot-out-dir="):
			_out_dir = a.trim_prefix("--shot-out-dir=")
	_orig = {
		"name": Save.player_name, "coins": Save.coins, "gems": Save.gems,
		"xp": Save.xp, "gmail": Save.account_gmail,
		"verified": Save.account_verified,
		"configured": Supabase.configured,
		"entry_choice": Save.entry_choice_made,
		"ad_count": Save.ad_count_today, "ad_coins": Save.ad_coins_today,
		"ad_date": Save.ad_date, "ad_prog": Save.ad_tier_progress,
		"ad_prog_tier": Save.ad_progress_tier,
	}
	# Fresh-player baseline, in memory only (never Save.save()):
	# verified account + coins + gems, ladder at tier 1 (2 ads -> +150),
	# so the panel shows the first tier as YOUR NEXT TIER.
	Save.player_name = "Test Player"
	Save.coins = 5432
	Save.gems = 20
	Save.xp = 1200
	Save.account_gmail = "test.player@gmail.com"
	Save.account_verified = true
	Save.entry_choice_made = true
	Save.session_access_token = ""
	Save.session_refresh_token = ""
	Save.session_saved_at = 0
	Save.ad_count_today = 0
	Save.ad_coins_today = 0
	Save.ad_date = Save.today_str()
	Save.ad_tier_progress = 0
	Save.ad_progress_tier = 0
	Supabase.configured = false
	Supabase.set_config("", "", "")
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
	var main_scene: PackedScene = load("res://scenes/main.tscn")
	var main = main_scene.instantiate()
	add_child(main)
	await _frames(10)
	main._show_ladder_panel()
	await _frames(5)
	_shot("shot-free-coins.png")
	_restore_and_quit()

func _restore_and_quit() -> void:
	Save.player_name = _orig["name"]
	Save.coins = _orig["coins"]
	Save.gems = _orig["gems"]
	Save.xp = _orig["xp"]
	Save.account_gmail = _orig["gmail"]
	Save.account_verified = _orig["verified"]
	Supabase.configured = _orig["configured"]
	Save.entry_choice_made = _orig["entry_choice"]
	Save.ad_count_today = _orig["ad_count"]
	Save.ad_coins_today = _orig["ad_coins"]
	Save.ad_date = _orig["ad_date"]
	Save.ad_tier_progress = _orig["ad_prog"]
	Save.ad_progress_tier = _orig["ad_prog_tier"]
	get_tree().quit()
