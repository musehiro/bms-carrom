extends Node
## Dec 15 pass-page fix verification shots (home/settings/pass/lose/
## win/play-choice) at the launched resolution. Manual, not a test.
const OUT_DIR := "/home/hatch/workspace/carrom-prep/dec15-pass-page-fix/shots"
var _stage: Control = null
var _suffix := ""

func _ready() -> void:
	Save.player_name = "Bm"
	Save.coins = 125000
	Save.gems = 25
	Save.xp = 1200
	Save.account_verified = true
	Supabase.configured = false
	Save.last_daily_claim = Save.today_str()
	Save.matches_played = 12
	Save.matches_won = 7
	Save.tutorial_seen = true
	Save.bms_pass_season = BmsPass.current_season_id()
	Save.bms_pass_claimed = []
	_suffix = "-%d" % int(get_viewport().get_visible_rect().size.y)
	_stage = Control.new()
	UiKit.full_rect(_stage)
	add_child(_stage)
	_run()

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame

func _shot(page_name: String, frames := 70) -> void:
	await _frames(frames)
	var img := get_viewport().get_texture().get_image()
	var path := OUT_DIR + "/" + page_name + _suffix + ".png"
	print("SHOT: %s err=%d" % [path, img.save_png(path)])
	await _frames(2)

func _clear() -> void:
	for c in _stage.get_children():
		c.queue_free()
	await _frames(5)

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	var home = preload("res://scripts/home_dec11.gd").new()
	_stage.add_child(home)
	await _shot("home")
	home._settings()
	await _shot("settings")
	await _clear()
	var pass_screen := BmsPassScreen.new()
	_stage.add_child(pass_screen)
	await _shot("pass")
	await _clear()
	for won in [false, true]:
		var flow := WinLoseFlow.new()
		flow.won = won
		flow.player_name = "Bm"
		flow.opponent_name = "VISHAN"
		flow.entry_fee = 55000
		flow.win_coins = 104500
		_stage.add_child(flow)
		await _frames(3)
		flow.show_banner()
		await get_tree().create_timer(1.15).timeout
		await _shot("win" if won else "lose", 2)
		await _clear()
	var play := PlayMenuScreen.new()
	_stage.add_child(play)
	await _shot("play-choice")
	await _clear()
	print("PASS_PAGE_SHOTS_DONE")
	get_tree().quit(0)
