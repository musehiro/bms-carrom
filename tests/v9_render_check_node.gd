extends Node

## v9-match render check (manual eyes-on verification, NOT part of
## the test runner): renders four 720x1280 frames under Xvfb and
## saves PNGs to /tmp/v9-renders/ for a human to inspect:
##   midmatch.png  — staked online board, local turn, gold glow ring,
##                    pot pill, aim guide, chat bubble, queen toast
##   oppturn.png   — opponent's turn: green/teal glow ring on the
##                    top baseline
##   winner.png    — premium win screen: stage shield, avatars with
##                    badges, mode label
##   tutorial.png  — first-match tutorial step 1: empty board, slider
##                    lesson, finger demo, "Drag to position"
##   quickchat.png — quick-chat panel open: symbol grid + one-tap lines
## Run: xvfb-run -a godot --resolution 720x1280 --path . res://tests/v9_render_check.tscn
## Exit 0 when all five PNGs are written.

const OUT_DIR := "/tmp/v9-renders"

var _save0 := {}

func _ready() -> void:
	# Snapshot the local save: _show_result below calls Save.save(),
	# so the in-memory values set here must be restored afterwards.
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

func _shot(path: String, pre: Callable = Callable()) -> void:
	await _frames(45)
	# The pre-capture step runs right before the shot: a speech
	# bubble lives only ~3 s and Xvfb frames are slow, so anything
	# short-lived (bubble) must be created here, not 45 frames ago.
	if pre.is_valid():
		pre.call()
		await _frames(3)
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png(path)
	print("SHOT: ", path, " err=", err, " size=", img.get_size())
	await _frames(2)

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	# 1 — mid-match, local turn, staked.
	var ms := MatchScreen.new()
	ms.setup("online", 1, Stakes.band_for_stake(100), "Ben", 5, null, 0, 100, 100)
	add_child(ms)
	await _frames(5)
	# A few coins already pocketed, striker slid right, aiming.
	for i in range(3):
		(ms.pieces[i] as Dictionary)["active"] = false
	ms._slide_striker_to(0.8)
	ms.board_view.aim_visible = true
	ms.board_view.aim_from = (ms.pieces[ms.pieces.size() - 1] as Dictionary)["pos"]
	ms.board_view.aim_dir = Vector2(-0.4, -1).normalized()
	ms.board_view.aim_power = 0.6
	ms._show_message("Pot the Red then cover it with another puck", 30.0)
	await _shot(OUT_DIR + "/midmatch.png", func() -> void:
		QuickChat.show_bubble(ms._hud_root, "Well played!", "local"))
	ms.queue_free()
	await _frames(5)
	# 2 — opponent's turn: green/teal ring on the top baseline.
	var ms2 := MatchScreen.new()
	ms2.setup("online", 1, Stakes.band_for_stake(100), "Ben", 5, null, 1, 0, 0)
	add_child(ms2)
	await _frames(5)
	ms2.board_view.aim_visible = true
	ms2.board_view.aim_from = (ms2.pieces[ms2.pieces.size() - 1] as Dictionary)["pos"]
	ms2.board_view.aim_dir = Vector2(0.3, 1).normalized()
	ms2.board_view.aim_power = 0.4
	# Clear the start toasts so the ring on the top baseline is visible.
	await _shot(OUT_DIR + "/oppturn.png", func() -> void:
		ms2._toast_queue.clear()
		ms2._msg_timer = 0.0
		if ms2._msg_pill != null:
			ms2._msg_pill.visible = false)
	ms2.queue_free()
	await _frames(5)
	# 3 — winner screen.
	var ms3 := MatchScreen.new()
	ms3.setup("tour", 1, Stakes.band_for_stake(100), "Ravi", 5, null, 0, 100, 100)
	add_child(ms3)
	await _frames(5)
	ms3.rules_state["winner"] = 0
	ms3._any_real_shot = true
	ms3._show_result()
	await _shot(OUT_DIR + "/winner.png")
	ms3.queue_free()
	await _frames(5)
	# 4 — first-match tutorial, step 1.
	Save.matches_played = 0
	Save.tutorial_seen = false
	var ms4 := MatchScreen.new()
	ms4.setup("solo", 1, Stakes.band_for_stake(0), "Computer", 1, null, 0, 0, 0)
	add_child(ms4)
	await _frames(5)
	ms4._process(0.6)
	await _shot(OUT_DIR + "/tutorial.png")
	ms4.queue_free()
	await _frames(5)
	# 5 — quick chat open on a staked board: symbol grid + lines.
	var ms5 := MatchScreen.new()
	ms5.setup("online", 1, Stakes.band_for_stake(100), "Ben", 5, null, 0, 100, 100)
	add_child(ms5)
	await _frames(5)
	ms5._ensure_quick_chat()
	ms5._quick_chat.open()
	await _shot(OUT_DIR + "/quickchat.png")
	ms5.queue_free()
	await _frames(2)
	for k in _save0.keys():
		Save.set(k, _save0[k])
	Save.save()
	print("RENDER DONE")
	get_tree().quit(0)
