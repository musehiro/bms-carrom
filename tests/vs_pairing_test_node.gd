extends Node

## VS pairing screen test (2026-11-28): the random-match flow that
## replaces the FINDING OPPONENT popup + its 15 s bot fallback.
## Part A drives the VsPairingScreen state machine directly
## (deterministic _process deltas — no Main, no Net):
##   searching -> found -> burst -> rain -> pile, with the placeholder
##   cycling, the pot totalling, and the back arrow only in search.
## Part B drives the REAL Main scene (mock Supabase backend, same as
## search_popup_stuck_test):
##   random search opens the VS screen (no popup, no bot button);
##   match_found shows the opponent + pot; matched hard-cuts to the
##   board with the pot pill and NO lobby; back-arrow cancels to mode
##   select; queue_failed (mesh failure) toasts and exits the screen;
##   an invite/discovery match still opens the lobby.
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
	_check("vs A1: back arrow visible while searching",
		vs._back_button != null and vs._back_button.visible)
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
	_check("vs A3: back arrow hidden once found",
		vs._back_button == null or not vs._back_button.visible)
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
		var stake_l: Label = _main._match._opp_panel.get_node_or_null("OppBox/StakeLine")
		_check("vs B2: board top bar shows the pot pill",
			stake_l != null and String(stake_l.text) == "Pot ◉ 200",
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
	_finish()

func _finish() -> void:
	if _done:
		return
	_done = true
	if _mock_pid > 0:
		OS.kill(_mock_pid)
	print("=== vs pairing test: %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
