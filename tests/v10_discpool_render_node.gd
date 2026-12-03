extends Node

## v10 Disc Pool render check (manual eyes-on verification, NOT part
## of the test runner): renders four 720x1280 frames under Xvfb and
## saves PNGs to ~/workspace/carrom-prep/v10-renders/discpool/ for a
## human to inspect:
##   home-discpool.png    — home screen with the blue DISC POOL tile
##   vs-discpool.png      — VS screen, Disc Pool label + tip + pot
##   midmatch-discpool.png — Disc Pool mid-match board (no queen,
##                           4-a-side, aim guide, pot-all hint)
##   winner-discpool.png  — winner screen with the Disc Pool mode label
## Run: xvfb-run -a godot --resolution 720x1280 --path . res://tests/v10_discpool_render.tscn
## Exit 0 when all four PNGs are written.

const OUT_DIR := "/home/hatch/workspace/carrom-prep/v10-renders/discpool"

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

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	# 1 — home with the blue DISC POOL tile.
	var home := HomeScreen.new()
	add_child(home)
	await _shot(OUT_DIR + "/home-discpool.png")
	home.queue_free()
	await _frames(5)
	# 2 — VS screen, Disc Pool search, opponent found, pot showing.
	var vs := VsPairingScreen.new()
	vs.setup_search("Bm", 2, 2, 1, "discpool")
	add_child(vs)
	await _frames(5)
	vs.show_found({"mode": "2p", "game_mode": "discpool", "opponent": "Lakshmi",
		"opp_level": 3, "you_break": true, "opp_stake": 100, "your_seat": 0,
		"players": [{"name": "Bm", "level": 2, "stake": 100, "seat": 0},
			{"name": "Lakshmi", "level": 3, "stake": 100, "seat": 1}]})
	vs.debug_frozen = true
	if vs._pot_label != null:
		vs._pot_label.modulate.a = 1.0
	await _shot(OUT_DIR + "/vs-discpool.png")
	vs.queue_free()
	await _frames(5)
	# 3 — Disc Pool mid-match: solo bot, local turn, 2 pocketed, aiming.
	var ms := MatchScreen.new()
	ms.setup("solo", 1, 0, "Medium Bot", 2, null, 0, 0, 0, false, false, "discpool")
	add_child(ms)
	await _frames(5)
	var pocketed_white := 0
	for p in ms.pieces:
		if String(p["kind"]) == "white" and pocketed_white < 2:
			p["active"] = false
			pocketed_white += 1
	ms.rules_state["pocketed"] = [2, 0]
	ms._my_coins_pocketed = 2
	ms._update_hud()
	ms._slide_striker_to(0.75)
	ms.board_view.aim_visible = true
	ms.board_view.aim_from = (ms.pieces[ms.pieces.size() - 1] as Dictionary)["pos"]
	ms.board_view.aim_dir = Vector2(-0.4, -1).normalized()
	ms.board_view.aim_power = 0.6
	ms._toast_queue.clear()
	ms._show_message("Pot all your pucks to win the match", 30.0)
	await _shot(OUT_DIR + "/midmatch-discpool.png")
	ms.queue_free()
	await _frames(5)
	# 4 — winner screen, Disc Pool solo win.
	var ms3 := MatchScreen.new()
	ms3.setup("solo", 1, 0, "Medium Bot", 2, null, 0, 0, 0, false, false, "discpool")
	add_child(ms3)
	await _frames(5)
	ms3.rules_state["winner"] = 0
	ms3.rules_state["pocketed"] = [4, 1]
	ms3._my_coins_pocketed = 4
	ms3._any_real_shot = true
	ms3._show_result()
	await _shot(OUT_DIR + "/winner-discpool.png")
	ms3.queue_free()
	await _frames(2)
	for k in _save0.keys():
		Save.set(k, _save0[k])
	Save.save()
	print("RENDER DONE")
	get_tree().quit(0)
