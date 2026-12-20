extends Node
## Dec 17 fix 6/6 data/sound: dual sound mute one truth (Settings
## toggle after simulated restart), friends PLAY = tapped player,
## Gifts honest empty, Inbox real invites/requests, leaderboard
## real-rows wiring (pure ranking + page rows + my rank/world_rank),
## match_points in profile sync row. Probe data is labelled TEST —
## no real players are shown. NO APK.
## xvfb-run godot --resolution 720x1640 --path . \
##   res://tests/dec17_fix6_data_sound_verify.tscn -- <outdir>
var OUT := "/tmp/fix6"
var _pass := 0
var _fail := 0

func _check(nm: String, ok: bool, detail: String = "") -> void:
	if ok:
		_pass += 1
		print("PASS: ", nm)
	else:
		_fail += 1
		print("FAIL: ", nm, " ", detail)

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame

func _all(root: Node, out: Array) -> void:
	out.append(root)
	for c in root.get_children():
		if not c.is_queued_for_deletion():
			_all(c, out)

func _buttons(root: Node, text: String) -> Array:
	var nodes: Array = []
	_all(root, nodes)
	var out: Array = []
	for n in nodes:
		if n is Button and (n as Button).text == text:
			out.append(n)
	return out

func _label_contains(root: Node, frag: String) -> bool:
	var nodes: Array = []
	_all(root, nodes)
	for n in nodes:
		if n is Label and (n as Label).text.contains(frag):
			return true
	return false

func _shot(nm: String) -> void:
	await _frames(20)
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + "/" + nm)
	print("SHOT: ", nm, " ", img.get_size())

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		OUT = args[0]
	DirAccess.make_dir_recursive_absolute(OUT)
	_run()

func _run() -> void:
	var had_save := FileAccess.file_exists(Save.SAVE_PATH)
	var saved := PackedByteArray()
	if had_save:
		saved = FileAccess.get_file_as_bytes(Save.SAVE_PATH)
	print("VIEWPORT: ", get_viewport().get_visible_rect().size)
	Save.player_name = "Bm"
	Save.coins = 125000
	Save.xp = 1200
	Save.match_points = 165
	Save.account_id = "me-test"
	Save.world_rank = 0
	Save.save_now()

	# ---- 1 sound: OFF, simulated restart, Settings ON must unmute all
	Save.set_sound_on(false)
	_check("sound OFF: save+gate+bus all off",
		not Save.sound_on and not Sfx.is_enabled() and AudioServer.is_bus_mute(0))
	Sfx.set_enabled(Save.sound_on) # main.gd startup line
	_check("restart with OFF: gate+bus still off",
		not Sfx.is_enabled() and AudioServer.is_bus_mute(0))
	var home = preload("res://scripts/home_dec11.gd").new()
	add_child(home)
	await _frames(15)
	home.call("_settings")
	await _frames(15)
	var sound_btns := _buttons(home, "SOUND:  OFF")
	_check("settings shows SOUND: OFF", sound_btns.size() == 1, str(sound_btns.size()))
	if sound_btns.size() == 1:
		(sound_btns[0] as Button).pressed.emit()
		await _frames(5)
		_check("settings ON after restart: save+gate+bus all on",
			Save.sound_on and Sfx.is_enabled() and not AudioServer.is_bus_mute(0),
			"save=%s gate=%s bus_mute=%s" % [Save.sound_on, Sfx.is_enabled(), AudioServer.is_bus_mute(0)])
		await _shot("settings-sound-on.png")
		(sound_btns[0] as Button).pressed.emit()
		await _frames(5)
		_check("settings OFF again: all off together",
			not Save.sound_on and not Sfx.is_enabled() and AudioServer.is_bus_mute(0))
		(sound_btns[0] as Button).pressed.emit()
		await _frames(5)
	home.queue_free()
	await _frames(5)

	# ---- 2 pure leaderboard ranking / paths / sync row
	var rows := SupabaseClient.leaderboard_rows([
		{"id": "b", "display_name": "Test B", "xp": 2600, "match_points": 90, "online_wins": 4},
		{"id": "a", "display_name": "Test A", "xp": 900, "match_points": 165, "online_wins": 9},
		{"id": "", "display_name": "Ghost", "xp": 9999, "match_points": 999},
		{"id": "c", "display_name": "", "xp": 1, "match_points": 1},
		{"id": "me-test", "display_name": "Bm", "xp": 1200, "match_points": 165, "online_wins": 7}])
	_check("leaderboard rows: sorted points>xp, junk dropped, ranks 1..3",
		rows.size() == 3 and rows[0]["id"] == "me-test" and rows[1]["id"] == "a"
		and rows[2]["id"] == "b" and int(rows[0]["rank"]) == 1 and int(rows[2]["rank"]) == 3
		and int(rows[0]["level"]) == 3, str(rows))
	_check("leaderboard path selects no gmail/coins",
		not SupabaseClient.leaderboard_path(100).contains("gmail")
		and not SupabaseClient.leaderboard_path(100).contains("coins"))
	_check("friends leaderboard path dedupes + empty-safe",
		SupabaseClient.leaderboard_friends_path([]) == ""
		and SupabaseClient.leaderboard_friends_path(["x", "x", "y"]).contains("in.(x,y)"))
	var prow := SupabaseClient.profile_row("me-test", "", "Bm", 1, 1200, 0, 0, 0, 0, [], [], "board01", "striker01", 165)
	_check("profile sync row carries match_points", int(prow.get("match_points", -1)) == 165)

	# ---- 3 friends page: PLAY tapped player, offline friend, inbox, gifts
	var old_online: Array = Friends.online_players.duplicate(true)
	var old_friends: Array = Friends.friends_list.duplicate(true)
	var old_incoming: Array = Friends.incoming.duplicate(true)
	var old_reqs: Array = Friends.friend_requests_incoming.duplicate(true)
	Friends.online_players = [
		{"id": "test-1", "display_name": "Test Player One", "level": 5, "status": "online"},
		{"id": "test-2", "display_name": "Test Player Two", "level": 3, "status": "in_match"}]
	Friends.friends_list = [{"id": "test-3", "name": "Test Offline Friend"}]
	Friends.incoming = [{"id": "inv-1", "group_id": "g-1", "from_id": "test-1",
		"from_name": "Test Player One", "mode": "2p", "stake": 5000, "status": "pending"}]
	Friends.friend_requests_incoming = [{"id": "req-1", "requester_id": "test-2",
		"requester_name": "Test Player Two", "status": "pending"}]
	var page = preload("res://scripts/friends_dec13.gd").new()
	add_child(page)
	await _frames(20)
	var challenged: Array = []
	page.challenge_requested.connect(func(pl) -> void: challenged.append(pl))
	var play_btns := _buttons(page, "PLAY")
	_check("friends: 2 online PLAY rows + offline friend row",
		play_btns.size() == 2 and _label_contains(page, "TEST OFFLINE FRIEND")
		and _label_contains(page, "FRIEND  •  OFFLINE"), str(play_btns.size()))
	if play_btns.size() >= 2:
		(play_btns[1] as Button).pressed.emit()
		await _frames(3)
		_check("PLAY uses the tapped player (second row)",
			challenged.size() == 1 and String(challenged[0].get("id", "")) == "test-2",
			str(challenged))
	await _shot("friends-challenge.png")
	page.tab = 2
	page.call("_rebuild")
	await _frames(15)
	var accepted: Array = []
	page.invite_accept_requested.connect(func(inv) -> void: accepted.append(inv))
	var accept_btns := _buttons(page, "ACCEPT")
	_check("inbox: real invite + friend request rows with ACCEPT",
		accept_btns.size() == 2 and _label_contains(page, "1 vs 1 match invite")
		and _label_contains(page, "Sent you a friend request"), str(accept_btns.size()))
	if accept_btns.size() >= 1:
		(accept_btns[0] as Button).pressed.emit()
		await _frames(3)
		_check("inbox ACCEPT carries that invite",
			accepted.size() == 1 and String(accepted[0].get("id", "")) == "inv-1", str(accepted))
	await _shot("friends-inbox.png")
	page.tab = 1
	page.call("_rebuild")
	await _frames(15)
	_check("gifts: honest not-open empty state",
		_label_contains(page, "Gift sending is not open yet"))
	await _shot("friends-gifts.png")
	page.queue_free()
	await _frames(5)
	Friends.online_players = old_online
	Friends.friends_list = old_friends
	Friends.incoming = old_incoming
	Friends.friend_requests_incoming = old_reqs

	# ---- 4 leaderboard page with real-shaped rows
	var lb = preload("res://scripts/leaderboard_dec13.gd").new()
	add_child(lb)
	await _frames(10)
	lb.set("_state", "ok")
	lb.set("_rows", rows)
	lb.call("_update_my_rank", Save)
	lb.call("_rebuild")
	await _frames(15)
	_check("leaderboard page shows ranked rows + my rank 1 pinned",
		_label_contains(lb, "TEST A") and _label_contains(lb, "165 PTS")
		and Save.world_rank == 1, "world_rank=%d" % Save.world_rank)
	await _shot("leaderboard-global.png")
	lb.set("_state", "empty_friends")
	lb.set("_rows", [])
	lb.call("_rebuild")
	await _frames(15)
	_check("leaderboard friends empty state honest",
		_label_contains(lb, "No friends on the board yet"))
	await _shot("leaderboard-friends-empty.png")
	lb.queue_free()
	await _frames(5)

	# restore real save byte-for-byte + sound truth from it
	if had_save:
		var f := FileAccess.open(Save.SAVE_PATH, FileAccess.WRITE)
		f.store_buffer(saved)
		f.close()
	elif FileAccess.file_exists(Save.SAVE_PATH):
		DirAccess.remove_absolute(Save.SAVE_PATH)
	Save.load_save()
	Sfx.set_enabled(Save.sound_on)
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
