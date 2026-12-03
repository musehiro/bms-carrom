extends Node

## v10.1 match render check (manual eyes-on verification, NOT part
## of the test runner): renders two 720x1280 frames under Xvfb and
## saves PNGs to ~/workspace/carrom-prep/v101-renders/match/ for a
## human to inspect against the video key frames k_260/k_1010 and
## the user's phone screenshot:
##   midmatch-classic.png   — classic solo bot mid-match: top bar
##                             both players + pot, clean board,
##                             thick slider, control row (AIM ON +
##                             pause) above the small ad bar, no
##                             bottom player panel.
##   midmatch-discpool.png  — same layout, Disc Pool mode.
## Run: xvfb-run -a godot --resolution 720x1280 --path . res://tests/v101_match_render.tscn
## Exit 0 when both PNGs are written.

const OUT_DIR := "/home/hatch/workspace/carrom-prep/v101-renders/match"

var _save0 := {}

func _ready() -> void:
	_save0 = {"coins": Save.coins, "matches_played": Save.matches_played,
		"tutorial_seen": Save.tutorial_seen, "player_name": Save.player_name,
		"win_streak": Save.win_streak, "best_win_streak": Save.best_win_streak,
		"total_match_winnings": Save.total_match_winnings,
		"matches_won": Save.matches_won, "tour_wins": Save.tour_wins,
		"total_coins_pocketed": Save.total_coins_pocketed,
		"pending_pot": Save.pending_pot, "interstitial_counter": Save.interstitial_counter,
		"xp": Save.xp}
	Save.player_name = "Test Player"
	Save.matches_played = 5
	Save.tutorial_seen = true
	Save.coins = 5000
	_run()

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame

func _shot(path: String) -> void:
	await _frames(45)
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png(path)
	print("SHOT: ", path, " err=", err, " size=", img.get_size())
	await _frames(2)

func _mid_match(game_mode: String, out_path: String) -> void:
	var ms := MatchScreen.new()
	# Breaker 0: local plays WHITE, like the user's phone shot.
	ms.setup("solo", 1, 0, "Medium Bot", 2, null, 0, 0, 0, false, false, game_mode)
	add_child(ms)
	await _frames(5)
	var pocketed_white := 0
	for p in ms.pieces:
		if String(p["kind"]) == "white" and pocketed_white < 2:
			p["active"] = false
			pocketed_white += 1
	ms.rules_state["pocketed"] = [2, 0]
	ms._my_coins_pocketed = 2
	ms._hint_timer = 0.0
	ms._update_hud()
	ms._slide_striker_to(0.75)
	ms.board_view.aim_visible = true
	ms.board_view.aim_from = (ms.pieces[ms.pieces.size() - 1] as Dictionary)["pos"]
	ms.board_view.aim_dir = Vector2(-0.4, -1).normalized()
	ms.board_view.aim_power = 0.6
	ms._toast_queue.clear()
	# Hide the start-of-match toast too (it would sit over the
	# top of the board for the whole shot); the turn pill already
	# says whose turn it is. The render must show the clean board.
	ms._msg_timer = 0.0
	if ms._msg_pill != null:
		ms._msg_pill.visible = false
	await _shot(out_path)
	ms.queue_free()
	await _frames(5)

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	await _mid_match("classic", OUT_DIR + "/midmatch-classic.png")
	await _mid_match("discpool", OUT_DIR + "/midmatch-discpool.png")
	for k in _save0.keys():
		Save.set(k, _save0[k])
	Save.save()
	print("RENDER DONE")
	get_tree().quit(0)
