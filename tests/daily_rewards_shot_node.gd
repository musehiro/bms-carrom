extends Node

## One-off Daily Rewards render check (v10.4 neon): mounts the REAL Main,
## opens the 7-day calendar popup exactly as the player sees it, and
## saves one 720x1280 PNG for eyeballing. Not a test — it just captures
## a frame and quits. The popup sits over the real home screen.
## The shot state is day 5 (the gem day): streak 4, last claim
## yesterday, so days 1-4 show claimed, day 5 is TODAY with the gem,
## and days 6-7 are locked.
## Run under Xvfb:
##   xvfb-run -a godot --path . --resolution 720x1280 \
##     res://tests/daily_rewards_shot.tscn -- --shot-out-dir=<dir>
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
		"streak": Save.daily_streak, "last_daily": Save.last_daily_claim,
	}
	# Fresh-player baseline, in memory only (never Save.save()):
	# verified account + coins + gems, day 5 of the daily streak.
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
	Save.daily_streak = 4
	Save.last_daily_claim = Time.get_date_string_from_unix_time(Time.get_unix_time_from_system() - 86400)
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
	main._show_daily_rewards()
	await _frames(5)
	_shot("shot-daily-rewards.png")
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
	Save.daily_streak = _orig["streak"]
	Save.last_daily_claim = _orig["last_daily"]
	get_tree().quit()
