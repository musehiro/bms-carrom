extends Node

## v10-social render check (manual eyes-on verification, NOT part of
## the test runner): renders four 720x1280 frames under Xvfb and
## saves PNGs to ~/workspace/carrom-prep/v10-renders/social/ for a
## human to inspect:
##   quickchat.png — quick-chat panel open on a staked board:
##                    symbol grid + one-tap lines
##   bubble.png    — a RECEIVED chat line as a speech bubble near the
##                    opponent's (far) side of the board
##   winner.png    — Winner screen with the working + ADD FRIEND
##                    button under the opponent's avatar
##   friends.png   — Friends tab (invite box): incoming friend
##                    request with ACCEPT/DECLINE + a listed friend
## Run: xvfb-run -a godot --resolution 720x1280 --path . res://tests/v10_social_render.tscn
## Exit 0 when all four PNGs are written.

const OUT_DIR := "/home/hatch/workspace/carrom-prep/v10-renders/social"

var _save0 := {}

func _ready() -> void:
	_save0 = {"coins": Save.coins, "matches_played": Save.matches_played,
		"tutorial_seen": Save.tutorial_seen, "player_name": Save.player_name,
		"win_streak": Save.win_streak, "best_win_streak": Save.best_win_streak,
		"total_match_winnings": Save.total_match_winnings,
		"matches_won": Save.matches_won, "tour_wins": Save.tour_wins,
		"total_coins_pocketed": Save.total_coins_pocketed,
		"pending_pot": Save.pending_pot, "interstitial_counter": Save.interstitial_counter,
		"xp": Save.xp, "account_id": Save.account_id,
		"friends_list": Friends.friends_list.duplicate(true),
		"req_in": Friends.friend_requests_incoming.duplicate(true),
		"req_out": Friends.friend_requests_outgoing.duplicate(true),
		"available": Friends.friends_available, "error": Friends.friends_error,
		"configured": Supabase.configured}
	Save.player_name = "Test Player"
	Save.account_id = "uid-ana"
	Save.matches_played = 5
	Save.tutorial_seen = true
	Save.coins = 5000
	Supabase.configured = false
	Friends.friends_list = []
	Friends.friend_requests_incoming = []
	Friends.friend_requests_outgoing = []
	Friends.friends_available = true
	Friends.friends_error = ""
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

func _restore() -> void:
	Save.coins = int(_save0["coins"])
	Save.matches_played = int(_save0["matches_played"])
	Save.tutorial_seen = bool(_save0["tutorial_seen"])
	Save.player_name = String(_save0["player_name"])
	Save.win_streak = int(_save0["win_streak"])
	Save.best_win_streak = int(_save0["best_win_streak"])
	Save.total_match_winnings = int(_save0["total_match_winnings"])
	Save.matches_won = int(_save0["matches_won"])
	Save.tour_wins = int(_save0["tour_wins"])
	Save.total_coins_pocketed = int(_save0["total_coins_pocketed"])
	Save.pending_pot = int(_save0["pending_pot"])
	Save.interstitial_counter = int(_save0["interstitial_counter"])
	Save.xp = int(_save0["xp"])
	Save.account_id = String(_save0["account_id"])
	Friends.friends_list = _save0["friends_list"]
	Friends.friend_requests_incoming = _save0["req_in"]
	Friends.friend_requests_outgoing = _save0["req_out"]
	Friends.friends_available = bool(_save0["available"])
	Friends.friends_error = String(_save0["error"])
	Supabase.configured = bool(_save0["configured"])

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	# 1 — quick-chat panel open on a staked online board.
	var ms := MatchScreen.new()
	ms.setup("online", 1, Stakes.band_for_stake(100), "Ben", 5, null, 0, 100, 100)
	add_child(ms)
	await _frames(5)
	ms._ensure_quick_chat()
	ms._quick_chat.open()
	await _shot(OUT_DIR + "/quickchat.png")
	ms.queue_free()
	await _frames(5)
	# 2 — a RECEIVED chat line as a bubble near the opponent's side.
	var ms2 := MatchScreen.new()
	ms2.setup("online", 1, Stakes.band_for_stake(100), "Ben", 5, null, 0, 100, 100)
	add_child(ms2)
	await _frames(5)
	for i in range(3):
		(ms2.pieces[i] as Dictionary)["active"] = false
	ms2._slide_striker_to(0.8)
	await _shot(OUT_DIR + "/bubble.png", func() -> void:
		QuickChat.show_bubble(ms2._hud_root, "Well played!", "opponent"))
	ms2.queue_free()
	await _frames(5)
	# 3 — Winner screen with the working + ADD FRIEND button.
	var net := NetClient.new()
	add_child(net)
	net._p2p_my_id = "uid-ana"
	net._p2p_players = [
		{"id": "uid-ana", "name": "Test Player", "level": 5, "stake": 100, "seat": 0},
		{"id": "uid-bee", "name": "Ben", "level": 5, "stake": 100, "seat": 1},
	]
	var ms3 := MatchScreen.new()
	ms3.setup("online", 1, Stakes.band_for_stake(100), "Ben", 5, net, 0, 100, 100)
	add_child(ms3)
	await _frames(5)
	ms3.rules_state["winner"] = 0
	ms3._any_real_shot = true
	ms3._show_result()
	await _shot(OUT_DIR + "/winner.png")
	ms3.queue_free()
	net.queue_free()
	await _frames(5)
	# 4 — Friends tab: incoming request + a listed friend.
	Friends.friend_requests_incoming = [{"id": "req-1", "requester_id": "uid-bee",
		"addressee_id": "uid-ana", "requester_name": "Ben", "addressee_name": "Test Player", "status": "pending"}]
	Friends.friends_list = [{"id": "uid-cid", "name": "Cid"}]
	var home := HomeScreen.new()
	add_child(home)
	await _frames(5)
	home.open_invite_box()
	await _shot(OUT_DIR + "/friends.png")
	home.queue_free()
	await _frames(2)
	_restore()
	print("V10-RENDER-DONE")
	get_tree().quit(0)
