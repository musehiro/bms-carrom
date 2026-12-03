extends Node

## VS pairing screen test (2026-11-28): the random-match flow that
## replaces the FINDING OPPONENT popup + its 15 s bot fallback.
## Part A drives the VsPairingScreen state machine directly
## (deterministic _process deltas — no Main, no Net):
##   searching -> found -> burst -> rain -> pile, with the placeholder
##   cycling, the pot totalling, and the labelled BACK button visible
##   (and tappable, with a real rect) in search AND after found.
## Part B drives the REAL Main scene (mock Supabase backend, same as
## search_popup_stuck_test):
##   random search opens the VS screen (no popup, no bot button);
##   match_found shows the opponent + pot; matched hard-cuts to the
##   board with the pot pill and NO lobby; back-arrow cancels to mode
##   select; queue_failed (mesh failure) toasts and exits the screen;
##   an invite/discovery match still opens the lobby.
## Part C (2026-12-01, Issue 2 — VS BACK button):
##   cancel-during-search deletes the queue row (mock-verified) and
##   leaves clean state; cancel-after-match-found still escapes and a
##   late `matched` for the cancelled match opens neither board nor
##   lobby; a fresh search after a cancel works immediately.
## Run: godot --headless --path . res://tests/vs_pairing_test.tscn
## Exit 0 = all pass, 1 = any fail.

const MOCK_PORT := 18081
const MOCK_URL := "http://127.0.0.1:18081"

var _passed := 0
var _failed := 0
var _main = null
var _done := false
var _wait := 0.0
var _mock_pid := 0
var _back_presses := 0 # back_pressed emissions captured by _on_back_capture

func _on_back_capture() -> void:
	_back_presses += 1

func _ready() -> void:
	_run()

func _process(delta: float) -> void:
	if _done:
		return
	_wait += delta
	if _wait > 90.0:
		print("[VsPairingTest] TIMEOUT")
		_done = true
		if _mock_pid > 0:
			OS.kill(_mock_pid)
		get_tree().quit(1)

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame

func _check(test_name: String, cond: bool, detail: String = "") -> void:
	if cond:
		_passed += 1
		print("PASS: ", test_name)
	else:
		_failed += 1
		print("FAIL: ", test_name, (" — " + detail if detail != "" else ""))

## GET a JSON body from the mock Supabase server (queue-row checks).
func _mock_get_json(path: String) -> Variant:
	var http := HTTPRequest.new()
	add_child(http)
	http.request(MOCK_URL + path)
	var res: Array = await http.request_completed
	http.queue_free()
	if int(res[1]) != 200:
		return null
	return JSON.parse_string((res[3] as PackedByteArray).get_string_from_utf8())

func _fail(test_name: String) -> void:
	_failed += 1
	print("FAIL: ", test_name)

## Count labels with exactly this text under a node (independent of
## the code's own flags — the popup must really be gone).
func _count_labels(node: Node, text_want: String) -> int:
	var n := 0
	if node is Label and String((node as Label).text) == text_want:
		n += 1
	for c in node.get_children():
		n += _count_labels(c, text_want)
	return n

func _payload_2p() -> Dictionary:
	return {"mode": "2p", "opponent": "vishan", "opp_level": 1,
		"you_break": true, "opp_stake": 100, "match_id": "match-vs-2p",
		"players": [{"id": "id-me", "name": "Bm", "level": 2, "stake": 100, "seat": 0},
			{"id": "id-opp", "name": "vishan", "level": 1, "stake": 100, "seat": 1}]}

func _payload_4p() -> Dictionary:
	return {"mode": "4p", "your_seat": 0, "breaker_seat": 0, "match_id": "match-vs-4p",
		"players": [{"id": "a", "name": "Bm", "level": 2, "stake": 100, "seat": 0},
			{"id": "b", "name": "vishan", "level": 1, "stake": 100, "seat": 1},
			{"id": "c", "name": "Nimal", "level": 3, "stake": 100, "seat": 2},
			{"id": "d", "name": "Saman", "level": 5, "stake": 100, "seat": 3}]}

## Drive a VS screen's state machine with fixed deltas (the engine
## also calls _process, but with tiny deltas — these dominate).
func _drive(vs: VsPairingScreen, seconds: float, step: float = 0.1) -> void:
	var t := 0.0
	while t < seconds:
		vs._process(step)
		t += step

func _run() -> void:
	# ---- Part A: the screen alone ----
	var vs := VsPairingScreen.new()
	vs.setup_search("Bm", 2, 2, 1)
	add_child(vs)
	await _frames(3)
	_check("vs A1: starts searching", vs.state_name() == "searching", vs.state_name())
	_check("vs A1: own card shows my name", vs.my_team_names() == ["Bm"], str(vs.my_team_names()))
	_check("vs A1: opponent slot says Searching", vs.opponent_names() == ["Searching"], str(vs.opponent_names()))
	_check("vs A1: no FINDING OPPONENT label anywhere", _count_labels(vs, "FINDING OPPONENT") == 0)
	_check("vs A1: back button visible while searching",
		vs._back_button != null and vs._back_button.visible)
	_check("vs A1: back button is a labelled BACK button, not a bare arrow",
		vs._back_button != null and String(vs._back_button.text) == "← BACK",
		vs._back_button.text if vs._back_button != null else "null")
	_check("vs A1: pot label hidden while searching",
		vs._pot_label != null and vs._pot_label.modulate.a == 0.0)
	_check("vs A1: arena banner is our table name",
		_count_labels(vs, "SILVER TABLE") == 1)
	# Placeholder cycles ~every 1.2 s (slot-machine style).
	vs._process(1.3)
	_check("vs A2: placeholder cycles after ~1.2 s", vs.placeholder_index == 1, str(vs.placeholder_index))
	vs._process(1.3)
	_check("vs A2: placeholder cycles again", vs.placeholder_index == 2, str(vs.placeholder_index))
	# Opponent found: snap, hold, no back arrow, pot = both stakes.
	vs.show_found(_payload_2p())
	_check("vs A3: found state on match_found", vs.state_name() == "found", vs.state_name())
	_check("vs A3: opponent slot snaps to the real name", vs.opponent_names() == ["vishan"], str(vs.opponent_names()))
	_check("vs A3: pot is both stakes pooled", vs.pot_total == 200, str(vs.pot_total))
	_check("vs A3: pot label shows ◉ 200", vs._pot_label != null and vs._pot_label.text == "◉ 200", vs._pot_label.text if vs._pot_label else "null")
	# 2026-12-01 (Issue 2): the BACK button used to HIDE once the
	# match was found, leaving no escape — it must STAY visible (and
	# tappable) in the found state, through the coin-drop, until the
	# board opens. Fails on the old code (visible == false).
	_check("vs A3: back button STAYS visible once found",
		vs._back_button != null and vs._back_button.visible)
	_check("vs A3: back button still says BACK once found",
		vs._back_button != null and String(vs._back_button.text) == "← BACK")
	_back_presses = 0
	vs.back_pressed.connect(_on_back_capture)
	vs._back_button.pressed.emit()
	_check("vs A3: pressing BACK in the found state emits back_pressed",
		_back_presses == 1, str(_back_presses))
	# Geometry (2026-12-01): the old arrow never set a size, so its
	# rect came out as whatever the Button minimum worked out to
	# ((72,118) headless — 22 px past the bottom edge on a 1280
	# screen) instead of the intended 72x72. The button must have a
	# real 220-wide, >=72-tall rect at the bottom-left, below the pot
	# label (pot: vp.y-150..vp.y-96) and clear of the VS row (ends
	# well above it). Fails on the old code (size == (72,118)).
	vs.size = Vector2(720, 1280)
	vs._layout()
	_check("vs A3: back button has a real tappable rect (220 wide, >=72 tall)",
		vs._back_button != null and vs._back_button.size.x == 220.0 and vs._back_button.size.y >= 72.0
			and vs._back_button.position.y + vs._back_button.size.y <= 1280.0,
		str(vs._back_button.size) if vs._back_button != null else "null")
	_check("vs A3: back button sits bottom-left below the pot label",
		vs._back_button != null and vs._back_button.position == Vector2(24, 1184),
		str(vs._back_button.position) if vs._back_button != null else "null")
	_check("vs A3: back button does not overlap the pot label",
		vs._pot_label != null and vs._back_button != null
			and vs._back_button.position.y >= 1280.0 + float(vs._pot_label.offset_bottom),
		"pot bottom=%s button top=%s" % [str(1280.0 + float(vs._pot_label.offset_bottom)) if vs._pot_label != null else "?", str(vs._back_button.position.y) if vs._back_button != null else "?"])
	_check("vs A3: back button does not overlap the VS row",
		vs._row != null and vs._back_button != null
			and vs._row.position.y + 340.0 < vs._back_button.position.y,
		"row bottom=%s button top=%s" % [str(vs._row.position.y + 340.0) if vs._row != null else "?", str(vs._back_button.position.y) if vs._back_button != null else "?"])
	# A3b — the 2026-11-30 two-phone test: Damith (Lv 1) created the
	# match, so Bm (Lv 2) is seat 1. The 2p payload used to omit
	# "your_seat", so the screen kept my_seat = 0 and showed Bm's own
	# name on BOTH cards. The payload is built through the REAL
	# p2p_matched_payload (not hand-written), so this test fails on
	# the unfixed code. Columns are by seat (left = seat 0, right =
	# seat 1), so the seat-1 phone shows Damith left / Bm right.
	var vs2 := VsPairingScreen.new()
	vs2.setup_search("Bm Sirimanna", 2, 2, 0)
	add_child(vs2)
	await _frames(3)
	var payload_seat1: Dictionary = NetClient.p2p_matched_payload([
		{"id": "id-damith", "name": "Damith Dinesha", "level": 1, "stake": 100, "seat": 0},
		{"id": "id-bm", "name": "Bm Sirimanna", "level": 2, "stake": 100, "seat": 1}], 1, "match-seat1")
	vs2.show_found(payload_seat1)
	_check("vs A3b: seat 1 - left card is the seat-0 opponent, not me",
		vs2.my_team_names() == ["Damith Dinesha"], str(vs2.my_team_names()))
	_check("vs A3b: seat 1 - right card is me, not the opponent",
		vs2.opponent_names() == ["Bm Sirimanna"], str(vs2.opponent_names()))
	_check("vs A3b: seat 1 - the two cards show different players",
		vs2.my_team_names() != vs2.opponent_names())
	_check("vs A3b: seat 1 - pot is both stakes pooled", vs2.pot_total == 200, str(vs2.pot_total))
	vs2.queue_free()
	await _frames(2)
	# Hold ~0.3 s, then the burst: ~20 coins from both cards.
	# (Reset the hold timer first: the engine's own _process ticks
	# during A3b's awaits already advanced it an unpredictable
	# amount, which made this check a timing flake — failing 3/3 at
	# baseline and 2/3 after the fix. The hold itself is what is
	# under test, not the frames that elapsed before it.)
	vs.state_t = 0.0
	vs._process(0.2)
	_check("vs A4: still found during the 0.3 s hold", vs.state_name() == "found", vs.state_name())
	vs._process(0.2)
	_check("vs A4: burst starts after the hold", vs.state_name() == "burst", vs.state_name())
	_check("vs A4: burst spawns ~20 coins", vs._coin_layer != null and vs._coin_layer.coins.size() == 20,
		str(vs._coin_layer.coins.size()) if vs._coin_layer else "null")
	_drive(vs, 0.5)
	_check("vs A4: pot label fades in during the burst",
		vs._pot_label != null and vs._pot_label.modulate.a > 0.0 and vs._pot_label.modulate.a < 1.0,
		str(vs._pot_label.modulate.a) if vs._pot_label else "null")
	# Burst ~1.4 s, then the rain; pile after ~1.0 s more.
	_drive(vs, 1.0)
	_check("vs A5: rain starts after the burst", vs.state_name() == "rain", vs.state_name())
	_check("vs A5: rain keeps all coins", vs._coin_layer.coins.size() == 20,
		str(vs._coin_layer.coins.size()))
	_drive(vs, 1.0)
	_check("vs A5: pile forms after the rain", vs.state_name() == "pile", vs.state_name())
	_check("vs A5: pile holds ~9 coins", vs._coin_layer.pile.size() == 9,
		str(vs._coin_layer.pile.size()))
	_check("vs A5: landing flash fires", vs._coin_layer.flash > 0.0, str(vs._coin_layer.flash))
	_check("vs A5: pot label fully visible at rest",
		vs._pot_label != null and vs._pot_label.modulate.a == 1.0)
	_check("vs A5: coin-drop sting exists (synthesised, no audio file)",
		Sfx.has_method("coin_drop"))
	vs.queue_free()
	await _frames(2)
	# 4p: two cards per side, pot = all four stakes.
	var vs4 := VsPairingScreen.new()
	vs4.setup_search("Bm", 2, 4, 2)
	add_child(vs4)
	await _frames(3)
	_check("vs A6: 4p has two cards per side",
		vs4.my_team_names().size() == 2 and vs4.opponent_names().size() == 2,
		"mine=%s theirs=%s" % [str(vs4.my_team_names()), str(vs4.opponent_names())])
	vs4.show_found(_payload_4p())
	_check("vs A6: 4p pot is all four stakes", vs4.pot_total == 400, str(vs4.pot_total))
	_check("vs A6: 4p names all four players",
		vs4.my_team_names() == ["Bm", "Nimal"] and vs4.opponent_names() == ["vishan", "Saman"],
		"mine=%s theirs=%s" % [str(vs4.my_team_names()), str(vs4.opponent_names())])
	_check("vs A6: thousands separator formats 5000", VsPairingScreen.fmt_coins(5000) == "5,000",
		VsPairingScreen.fmt_coins(5000))
	vs4.queue_free()
	await _frames(2)

	# ---- Part B: Main integration (mock Supabase backend) ----
	Save.account_gmail = "test.player@gmail.com"
	Save.account_id = "test-account-id"
	Save.account_verified = true
	Save.player_name = "Bm"
	Save.coins = 1000
	# v8.1: start from a clean session — a stale refresh token left
	# in the save file by an earlier suite would fail
	# restore_session(), and Main now (correctly, per the brief)
	# routes a failed restore to the auth screen instead of home.
	# Part B is about matchmaking, not session restore, so it starts
	# with no saved session (local-only account -> HOME).
	Save.session_access_token = ""
	Save.session_refresh_token = ""
	Save.session_saved_at = 0
	Save.save()
	var main_scene: PackedScene = load("res://scenes/main.tscn")
	_main = main_scene.instantiate()
	add_child(_main)
	var home_deadline := Time.get_unix_time_from_system() + 15.0
	while _main._home == null and Time.get_unix_time_from_system() < home_deadline:
		await get_tree().process_frame
	_check("vs B0: home shown", _main._home != null)
	if _main._home == null:
		_finish()
		return
	var script_path := ProjectSettings.globalize_path("res://tests/mock_supabase.py")
	_mock_pid = OS.create_process("python3", [script_path, "--port", str(MOCK_PORT)])
	if _mock_pid <= 0:
		_fail("could not start the mock Supabase server")
		_finish()
		return
	var healthy := false
	var h_deadline := Time.get_unix_time_from_system() + 10.0
	while Time.get_unix_time_from_system() < h_deadline:
		var http := HTTPRequest.new()
		add_child(http)
		http.request(MOCK_URL + "/health")
		var res: Array = await http.request_completed
		http.queue_free()
		if int(res[1]) == 200:
			healthy = true
			break
		await get_tree().create_timer(0.3).timeout
	_check("vs B0: mock Supabase answers", healthy)
	if not healthy:
		_finish()
		return
	Supabase.set_config(MOCK_URL, "test-anon-key", "")
	var anon := await Supabase.signup_anonymous()
	_check("vs B0: mock anonymous signup gives a user id",
		bool(anon.get("ok", false)) and Supabase.user_id != "")
	if Supabase.user_id == "":
		_finish()
		return
	Save.account_id = Supabase.user_id
	Save.save()

	# B1: random search opens the VS screen — no popup, no bot offer.
	_main._start_matchmaking(100, "", 2)
	await get_tree().create_timer(1.0).timeout
	_check("vs B1: random search opens the VS screen",
		_main._vs != null and is_instance_valid(_main._vs) and _main._vs_active)
	_check("vs B1: no FINDING OPPONENT popup for random search",
		_count_labels(_main, "FINDING OPPONENT") == 0 and _main._searching == null)
	_check("vs B1: no bot fallback button for random search", _main._search_bot_button == null)
	_check("vs B1: VS screen is searching with my name",
		_main._vs != null and _main._vs.state_name() == "searching" and _main._vs.my_team_names() == ["Bm"])
	# The 12 s bot-fallback window must NOT produce a bot button.
	_main._search_elapsed = 11.9
	await _frames(30)
	_check("vs B1: still no bot fallback after 12 s", _main._search_bot_button == null)
	_check("vs B1: VS screen still up after 12 s",
		_main._vs != null and is_instance_valid(_main._vs) and _main._vs_active)

	# B2: match_found -> opponent + pot; matched -> board, no lobby.
	_main._on_match_found(_payload_2p())
	_check("vs B2: match_found shows the opponent", _main._vs.opponent_names() == ["vishan"])
	_check("vs B2: match_found pools the pot", _main._vs_pot == 200, str(_main._vs_pot))
	_drive(_main._vs, 3.0)
	_check("vs B2: coin drop reaches the pile before the board", _main._vs.state_name() == "pile",
		_main._vs.state_name())
	_main._on_matched(_payload_2p())
	await _frames(5)
	_check("vs B2: matched hard-cuts to the board (no lobby)",
		_main._match != null and not _main._lobby_active,
		"match=%s lobby=%s" % [str(_main._match), str(_main._lobby_active)])
	_check("vs B2: VS screen is gone on the board",
		_main._vs == null and not _main._vs_active)
	_check("vs B2: board carries the pooled pot",
		_main._match != null and _main._match.pot_from_pairing == 200,
		str(_main._match.pot_from_pairing) if _main._match else "no match")
	if _main._match != null:
		# v9-match: the stake line lives INSIDE the pot pill now
		# (one-line pill — a second line overflowed the top panel);
		# the text itself is unchanged.
		var stake_l: Label = _main._match._opp_panel.get_node_or_null("OppBox/PotPill/PotRow/StakeLine")
		# v8.4: the pooled pot is APPENDED to the per-player stakes
		# line now — the old code replaced the line with just the
		# pot, hiding who put in what for the whole match.
		_check("vs B2: board top bar shows the pot pill",
			stake_l != null and String(stake_l.text) == "Your stake ◉ 100  •  Opponent stake ◉ 100  •  Pot ◉ 200",
			stake_l.text if stake_l != null else "no StakeLine")

	# B3: back-arrow cancels a random search -> mode select, no match.
	_main._show_home()
	await _frames(5)
	_main._open_mode_choice()
	await _frames(3)
	_main._start_matchmaking(100, "", 2)
	await get_tree().create_timer(0.5).timeout
	_check("vs B3: second search opens the VS screen again", _main._vs_active)
	_main._cancel_vs_search()
	await _frames(3)
	_check("vs B3: back-arrow cancel closes the VS screen",
		_main._vs == null and not _main._vs_active)
	_check("vs B3: cancel stops the search", not _main._searching_active)
	_check("vs B3: cancel returns to mode select",
		_main._mode != null and is_instance_valid(_main._mode))

	# B4: mesh failure (queue_failed) after pairing -> toast + exit.
	_main._start_matchmaking(100, "", 2)
	await get_tree().create_timer(0.5).timeout
	_main._on_match_found(_payload_2p())
	_main._on_queue_failed("Could not connect to the other player in 20 seconds.")
	await _frames(3)
	_check("vs B4: mesh failure closes the VS screen",
		_main._vs == null and not _main._vs_active)
	_check("vs B4: mesh failure toasts instead of stalling",
		_main._toast_label != null and is_instance_valid(_main._toast_label))
	_check("vs B4: mesh failure returns to mode select",
		_main._mode != null and is_instance_valid(_main._mode))

	# B5: invite/discovery match still opens the LOBBY (not the board).
	_main._on_matched(_payload_2p())
	await _frames(3)
	_check("vs B5: invite/discovery match still opens the lobby",
		_main._lobby_active and _main._match == null,
		"lobby=%s match=%s" % [str(_main._lobby_active), str(_main._match)])
	if _main._lobby_active:
		_main._cancel_lobby()
		await _frames(3)

	# ---- Part C: Issue 2 — BACK cancels cleanly, in both states ----
	# C1: cancel-during-search deletes the queue row (verified against
	# the mock, not just a flag) and leaves clean state.
	_main._show_home()
	await _frames(5)
	_main._open_mode_choice()
	await _frames(3)
	_main._start_matchmaking(100, "", 2)
	await get_tree().create_timer(1.0).timeout
	_check("vs C1: third search opens the VS screen", _main._vs_active)
	var queue_before: Variant = await _mock_get_json("/rest/v1/matchmaking_queue?id=eq." + Supabase.user_id.uri_encode())
	_check("vs C1: queue row exists while searching",
		queue_before is Array and not (queue_before as Array).is_empty(),
		"rows=%s" % str(queue_before))
	_main._cancel_vs_search()
	await get_tree().create_timer(1.0).timeout # let the async DELETE land
	_check("vs C1: cancel closes the VS screen",
		_main._vs == null and not _main._vs_active)
	_check("vs C1: cancel stops the search", not _main._searching_active)
	var queue_after: Variant = await _mock_get_json("/rest/v1/matchmaking_queue?id=eq." + Supabase.user_id.uri_encode())
	_check("vs C1: queue row is gone after cancel",
		queue_after is Array and (queue_after as Array).is_empty(),
		"rows=%s" % str(queue_after))

	# C2: cancel-AFTER-match-found still escapes, and a late `matched`
	# for the cancelled match opens neither the board nor the lobby.
	_main._start_matchmaking(100, "", 2)
	await get_tree().create_timer(0.5).timeout
	_check("vs C2: fourth search opens the VS screen", _main._vs_active)
	# Net._p2p_match_id is set by hand AFTER the search starts to
	# model the real post-found state (in the live flow the tick's
	# join_match sets it during the search; here match_found is
	# driven directly, so Net never saw the join). It must NOT be set
	# before _start_matchmaking: v8 dedupe expires a match id held
	# from a PREVIOUS finished match when a new search starts, so an
	# id set before the search would be (correctly) expired, not
	# recorded as the cancelled match.
	Net._p2p_match_id = "match-vs-2p"
	Net._p2p_searching = false
	_main._on_match_found(_payload_2p())
	_check("vs C2: match_found shows the opponent", _main._vs.opponent_names() == ["vishan"])
	_check("vs C2: back button visible after match found",
		_main._vs != null and _main._vs._back_button != null and _main._vs._back_button.visible)
	_main._vs._back_button.pressed.emit() # the real button, not the handler
	await _frames(3)
	_check("vs C2: BACK after found closes the VS screen",
		_main._vs == null and not _main._vs_active)
	_check("vs C2: BACK after found stops the search", not _main._searching_active)
	_check("vs C2: BACK after found opens no match", _main._match == null)
	_check("vs C2: cancel records the cancelled match id",
		_main.get("_vs_cancelled_match_id") == "match-vs-2p", str(_main.get("_vs_cancelled_match_id")))
	_main._on_matched(_payload_2p()) # late mesh connect for the cancelled match
	await _frames(3)
	_check("vs C2: late matched for the cancelled match opens no board",
		_main._match == null, "match=%s" % str(_main._match))
	_check("vs C2: late matched for the cancelled match opens no lobby",
		not _main._lobby_active, "lobby=%s" % str(_main._lobby_active))

	# C3: search-again-after-cancel — a fresh search works immediately
	# (no stale queue row, no stale epoch blocking it).
	_main._start_matchmaking(100, "", 2)
	await get_tree().create_timer(1.0).timeout
	_check("vs C3: search again after cancel opens the VS screen", _main._vs_active)
	_check("vs C3: fresh search is searching again",
		_main._vs != null and _main._vs.state_name() == "searching",
		_main._vs.state_name() if _main._vs != null else "no vs")
	_check("vs C3: fresh search clears the cancelled match id",
		_main.get("_vs_cancelled_match_id") == "", str(_main.get("_vs_cancelled_match_id")))
	var queue_again: Variant = await _mock_get_json("/rest/v1/matchmaking_queue?id=eq." + Supabase.user_id.uri_encode())
	_check("vs C3: fresh search re-inserts the queue row",
		queue_again is Array and not (queue_again as Array).is_empty(),
		"rows=%s" % str(queue_again))
	_check("vs C3: fresh search is actually searching on Net",
		Net.is_p2p_searching(), "searching=%s" % str(Net.is_p2p_searching()))
	_main._cancel_vs_search()
	await _frames(3)
	_finish()

func _finish() -> void:
	if _done:
		return
	_done = true
	if _mock_pid > 0:
		OS.kill(_mock_pid)
	print("=== vs pairing test: %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
