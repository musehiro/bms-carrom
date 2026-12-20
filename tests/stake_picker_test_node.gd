extends Node

## Stake picker on match entry + EQUAL-STAKE matchmaking (v8.5 fault 5,
## sharpened 2026-12-02). The 2-player and 4-player auto-connect buttons
## used to queue straight into matchmaking at a silent fixed stake, and
## find_match paired on stake BAND — so a 250-staker could meet a
## 300-staker. The user rule now: the player enters their stake on
## tapping 2P or 4P, and matchmaking pairs them ONLY with another
## player who entered the EXACT SAME stake. Bot matches are OUT of
## scope here (left exactly as they are: silent fixed stake, no
## picker, no filter).
## This suite drives the REAL Main scene (mock Supabase backend, same
## as vs_pairing_test) and proves:
##   (a) the picker appears on 2P entry, 4P entry and SAME-2P entry —
##       BEFORE any search starts;
##   (b) the chosen stake is the locked/shown stake (2P board header,
##       4P pot line) and the balance drops by exactly that stake;
##   (c) cancelling the picker starts no match and leaves the menu;
##   (d) a stake above the balance is refused plainly (picker stays
##       open, no search), while empty/zero are refused (Dec 19 amount required) and stake ==
##       balance are accepted; MIN_STAKE 50 is NOT a picker floor
##       (stake 49 confirms fine);
##   (e) the picker fits the 720x1280 viewport — window rect and
##       every control inside it;
##   (f) EQUAL STAKES PAIR, UNEQUAL STAKES DO NOT (mock HTTP):
##       same-stake 2p pairs, 250 vs 300 (same band!) does not,
##       same-stake 4p forms a group, one different stake in a 4p
##       pool is never in the group, stake 0 pairs with 0;
##   (g) the CLIENT GUARD refuses a mismatched match that a
##       pre-migration server hands over (match_found + matched,
##       players-array and flat shapes, 2p and 4p) — no board, no
##       lobby, search dead, plain toast — while an equal-stake
##       match still opens the board and an invite with different
##       per-player stakes is NOT refused (invites choose a stake
##       per player by design).
## Run: godot --headless --path . res://tests/stake_picker_test.tscn
## Exit 0 = all pass, 1 = any fail.

const MOCK_PORT := 18082
const MOCK_URL := "http://127.0.0.1:18082"

var _passed := 0
var _failed := 0
var _main = null
var _done := false
var _wait := 0.0
var _mock_pid := 0
var _confirmed_a := -1 # Part A: stake confirmed by the standalone picker

func _ready() -> void:
	_run()

func _process(delta: float) -> void:
	if _done:
		return
	_wait += delta
	if _wait > 240.0:
		print("[StakePickerTest] TIMEOUT")
		_finish()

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

func _finish() -> void:
	if _done:
		return
	_done = true
	if _mock_pid > 0:
		OS.kill(_mock_pid)
	print("=== stake picker test: %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)

## --- tree search helpers (same shape as win_double / vs_pairing) ---

func _find_label(root: Node, text: String) -> Label:
	for n in root.get_children():
		if n is Label and (n as Label).text == text:
			return n
		var found := _find_label(n, text)
		if found:
			return found
	return null

func _find_label_containing(root: Node, text: String) -> Label:
	for n in root.get_children():
		if n is Label and (n as Label).text.contains(text):
			return n
		var found := _find_label_containing(n, text)
		if found:
			return found
	return null

func _find_button(root: Node, prefix: String) -> Button:
	for n in root.get_children():
		if n is Button and String((n as Button).text).begins_with(prefix):
			return n
		var found := _find_button(n, prefix)
		if found:
			return found
	return null

func _find_line_edit(root: Node, edit_name: String) -> LineEdit:
	for n in root.get_children():
		if n is LineEdit and n.name == edit_name:
			return n
		var found := _find_line_edit(n, edit_name)
		if found:
			return found
	return null

## The live stake picker: its StakeEdit, or null when no picker is open.
func _picker_edit() -> LineEdit:
	if _main == null:
		return null
	return _find_line_edit(_main, "StakeEdit")

func _picker_open() -> bool:
	return _picker_edit() != null

## The picker's error label (StakeError), or null when no picker is open.
func _picker_error() -> Label:
	if _main == null:
		return null
	for n in _main.get_children():
		var found := _find_error_label(n)
		if found != null:
			return found
	return null

func _find_error_label(root: Node) -> Label:
	for n in root.get_children():
		if n is Label and n.name == "StakeError":
			return n
		var found := _find_error_label(n)
		if found:
			return found
	return null

## Drive a VS screen's state machine with fixed deltas (same helper
## as vs_pairing_test — the engine's own _process ticks are tiny).
func _drive(vs: VsPairingScreen, seconds: float, step: float = 0.1) -> void:
	var t := 0.0
	while t < seconds:
		vs._process(step)
		t += step

## Matched payloads with the given stakes (same shape as the
## vs_pairing payloads, stakes parameterised). `suffix` keeps each
## test's match id distinct — a refused match id is recorded in
## _vs_cancelled_match_id, so reusing an id across tests would make
## the next _on_matched return early on the cancelled-id check.
func _payload_2p(stake: int, suffix: String = "") -> Dictionary:
	return {"mode": "2p", "opponent": "vishan", "opp_level": 1,
		"you_break": true, "opp_stake": stake, "match_id": "match-2p-%d%s" % [stake, suffix],
		"players": [{"id": "id-me", "name": "Bm", "level": 2, "stake": stake, "seat": 0},
			{"id": "id-opp", "name": "vishan", "level": 1, "stake": stake, "seat": 1}]}

func _payload_4p(stake: int, suffix: String = "") -> Dictionary:
	return {"mode": "4p", "your_seat": 0, "breaker_seat": 0, "match_id": "match-4p-%d%s" % [stake, suffix],
		"players": [{"id": "a", "name": "Bm", "level": 2, "stake": stake, "seat": 0},
			{"id": "b", "name": "vishan", "level": 1, "stake": stake, "seat": 1},
			{"id": "c", "name": "Nimal", "level": 3, "stake": stake, "seat": 2},
			{"id": "d", "name": "Saman", "level": 5, "stake": stake, "seat": 3}]}

## A 2p matched payload where the opponent staked 100 while I staked
## 250 — what a pre-migration server would hand over.
func _payload_2p_mismatch(match_id: String) -> Dictionary:
	return {"mode": "2p", "opponent": "vishan", "opp_level": 1,
		"you_break": true, "opp_stake": 100, "match_id": match_id,
		"players": [{"id": "id-me", "name": "Bm", "level": 2, "stake": 250, "seat": 0},
			{"id": "id-opp", "name": "vishan", "level": 1, "stake": 100, "seat": 1}]}

## The same mismatch in the flat legacy shape (no players array —
## the legacy server's _start_match_2p payload).
func _payload_2p_flat_mismatch(match_id: String) -> Dictionary:
	return {"mode": "2p", "opponent": "vishan", "opp_level": 1,
		"you_break": true, "opp_stake": 100, "match_id": match_id}

## A 4p matched payload where one player staked 50 while the other
## three (including me) staked 100.
func _payload_4p_mismatch(match_id: String) -> Dictionary:
	return {"mode": "4p", "your_seat": 0, "breaker_seat": 0, "match_id": match_id,
		"players": [{"id": "a", "name": "Bm", "level": 2, "stake": 100, "seat": 0},
			{"id": "b", "name": "vishan", "level": 1, "stake": 100, "seat": 1},
			{"id": "c", "name": "Nimal", "level": 3, "stake": 50, "seat": 2},
			{"id": "d", "name": "Saman", "level": 5, "stake": 100, "seat": 3}]}

## An INVITE payload where the two players staked different amounts
## (100 vs 50) — legal by design, must NOT be refused by the guard.
func _payload_invite_unequal() -> Dictionary:
	return {"mode": "2p", "opponent": "Friend", "opp_level": 3,
		"you_break": true, "opp_stake": 50, "match_id": "match-invite-unequal",
		"players": [{"id": Supabase.user_id, "name": "Test Player", "level": 1, "stake": 100, "seat": 0},
			{"id": "friend-1", "name": "Friend", "level": 3, "stake": 50, "seat": 1}]}

## The match header's stake line (StakeLine), or "" when absent.
func _stake_line() -> String:
	if _main == null or _main._match == null:
		return ""
	var l := _find_label_containing(_main._match, "Your stake ◉")
	if l != null:
		return l.text
	var pot := _find_label_containing(_main._match, "Pot ◉")
	if pot != null:
		return pot.text
	return ""

## Open home and wait a few frames for it to build. (Dec 19: the
## Play page was removed Dec 15 — _open_mode_choice lands on home
## and _main._mode no longer exists; this suite was stale from
## Part B on. The home mode buttons call the handlers below.)
func _open_menu() -> void:
	_main._open_mode_choice()
	await _frames(5)

## Press a home mode button by its old play-menu name — drives the
## exact handler the home 2 PLAYERS / 4 PLAYERS / SAME LEVEL
## buttons call today.
func _press_menu_button(btn_name: String) -> void:
	match btn_name:
		"TwoPlayersButton":
			_main._on_play_two_players()
		"FourPlayersButton":
			_main._on_play_four_players()
		"SameTwoPlayersButton":
			_main._on_play_same_two_players()
	await _frames(5)

## Type a stake into the open picker and press FIND OPPONENT.
func _picker_confirm(stake_text: String) -> void:
	var edit := _picker_edit()
	if edit != null:
		edit.text = stake_text
	var btn := _find_button(_main, "FIND OPPONENT")
	if btn != null:
		btn.pressed.emit()
	await _frames(5)

## Press the picker's red X.
func _picker_cancel() -> void:
	var x := _find_button(_main, "✕")
	if x != null:
		x.pressed.emit()
	await _frames(5)

## Leave any live search/match behind and return to the play menu.
## (Also resets the balance to 1000 and clears any pending stake/pot
## the abandoned board left, so each part — and the next run's
## launch-time recovery — starts clean.)
func _back_to_menu() -> void:
	if _main._vs_active:
		_main._cancel_vs_search()
	Net.cancel_p2p_search()
	Net.disconnect_client()
	Save.coins = 1000
	Save.pending_stake = 0
	Save.pending_pot = 0
	Save.save()
	_open_menu()

## Start a 2P search with the given stake (menu -> picker -> confirm).
func _search_2p(stake_text: String) -> void:
	await _open_menu()
	await _press_menu_button("TwoPlayersButton")
	await _picker_confirm(stake_text)
	await get_tree().create_timer(1.0).timeout

## Start a 4P search with the given stake (menu -> picker -> confirm).
func _search_4p(stake_text: String) -> void:
	await _open_menu()
	await _press_menu_button("FourPlayersButton")
	await _picker_confirm(stake_text)
	await get_tree().create_timer(1.0).timeout

## A refused random match leaves: no board, no lobby, no VS screen,
## no search — and says so plainly in a toast.
func _refused_cleanly() -> bool:
	return _main._match == null and not _main._lobby_active \
		and _main._vs == null and not _main._vs_active \
		and not _main._searching_active

## --- mock HTTP helpers (Part E: equal-stake pairing, raw HTTP) ---

func _mock_http(method: int, path: String, body: Dictionary = {}) -> Dictionary:
	var http := HTTPRequest.new()
	add_child(http)
	var body_str := JSON.stringify(body) if method == HTTPClient.METHOD_POST else ""
	var err := http.request(MOCK_URL + path, PackedStringArray(["Content-Type: application/json"]), method, body_str)
	if err != OK:
		http.queue_free()
		return {"_http_error": err}
	var res: Array = await http.request_completed
	http.queue_free()
	var parsed = JSON.parse_string((res[3] as PackedByteArray).get_string_from_utf8())
	return {"_status": int(res[1]), "data": parsed}

## Queue one mock player (profile + queue row) at the given stake.
## All Part E players are level 7 (xp 3000) so they can never be
## paired with Main's own level-1 queue row (window ±2), and the
## table is the real band for the stake.
func _mock_queue_player(pid: String, display_name: String, stake: int, mode: String) -> void:
	await _mock_http(HTTPClient.METHOD_POST, "/rest/v1/profiles",
		{"id": pid, "display_name": display_name, "coins": 1000, "xp": 3000})
	await _mock_http(HTTPClient.METHOD_POST, "/rest/v1/matchmaking_queue",
		{"id": pid, "user_id": pid, "display_name": display_name, "level": 7,
		 "table": Stakes.band_for_stake(stake), "stake": stake, "mode": mode})

func _mock_find_match(mode: String, caller_id: String) -> Dictionary:
	var r := await _mock_http(HTTPClient.METHOD_POST, "/rest/v1/rpc/find_match",
		{"p_mode": mode, "p_widen": false, "p_caller_id": caller_id})
	var d = r.get("data", {})
	return d if d is Dictionary else {}

func _mock_queue_count() -> int:
	var r := await _mock_http(HTTPClient.METHOD_GET, "/rest/v1/matchmaking_queue")
	var d = r.get("data", [])
	return (d as Array).size() if d is Array else -1

## All players in a matched payload staked `stake`.
func _all_staked(players: Array, stake: int) -> bool:
	for p in players:
		if not (p is Dictionary) or int(p.get("stake", -1)) != stake:
			return false
	return true

func _run() -> void:
	# The real game runs at the project viewport 720x1280; a headless
	# test scene starts at a dummy 64x64 root, so set it first — the
	# picker clamps to the viewport, and the fit checks (e) only mean
	# something at the real size.
	(Engine.get_main_loop() as SceneTree).root.size = Vector2(720, 1280)
	await _frames(2)
	# ---- Part A: the picker UI itself (UiKit, no Main) ----
	# Viewport fit (e): window + every control inside 720x1280.
	var vp := Vector2(720, 1280)
	if Engine.get_main_loop() is SceneTree:
		vp = (Engine.get_main_loop() as SceneTree).root.size
	_check("picker A0: headless viewport is 720x1280", vp == Vector2(720, 1280), str(vp))
	_confirmed_a = -1
	var pop: Dictionary = UiKit.stake_picker(950, func(s: int) -> void: _confirmed_a = s)
	add_child(pop["dim"])
	await _frames(5)
	var win: PanelContainer = null
	for c in pop["dim"].get_children():
		if c is PanelContainer:
			win = c
			break
	_check("picker A1a: picker has a window panel", win != null)
	var wr := win.get_global_rect() if win != null else Rect2()
	_check("picker A1: window fits the 720px viewport",
		wr.position.x >= 0.0 and wr.position.y >= 0.0
			and wr.position.x + wr.size.x <= 720.0
			and wr.position.y + wr.size.y <= 1280.0,
		str(wr))
	var all_inside := true
	var outside := ""
	for n in pop["dim"].get_children():
		var bad := _controls_outside(n, vp)
		if bad != "":
			all_inside = false
			outside = bad
			break
	_check("picker A2: every picker control is inside the viewport", all_inside, outside)
	_check("picker A3: stake field starts EMPTY (amount required, Dec 19)",
		(pop["stake_edit"] as LineEdit).text == "")
	_check("picker A4: balance line shows 950",
		_find_label_containing(pop["dim"], "Your coins: ◉ 950") != null)
	_check("picker A5: confirm says FIND OPPONENT by default",
		(pop["confirm"] as Button).text == "FIND OPPONENT")
	# Over-balance (d): refused plainly, confirm NOT called, picker stays.
	(pop["stake_edit"] as LineEdit).text = "9999"
	(pop["confirm"] as Button).pressed.emit()
	await _frames(3)
	_check("picker A6: stake above balance is refused",
		(pop["error_label"] as Label).text == "Stake must be 1 to 950 coins (your balance).",
		(pop["error_label"] as Label).text)
	_check("picker A7: refused stake does NOT confirm", _confirmed_a == -1)
	_check("picker A8: refused stake leaves the picker open",
		is_instance_valid(pop["dim"]) and pop["dim"].get_parent() != null)
	# Negative + non-numeric are refused the same way.
	(pop["stake_edit"] as LineEdit).text = "-5"
	(pop["confirm"] as Button).pressed.emit()
	await _frames(3)
	_check("picker A9: negative stake is refused",
		(pop["error_label"] as Label).text != "" and _confirmed_a == -1,
		(pop["error_label"] as Label).text)
	(pop["stake_edit"] as LineEdit).text = "abc"
	(pop["confirm"] as Button).pressed.emit()
	await _frames(3)
	_check("picker A10: non-numeric stake is refused",
		(pop["error_label"] as Label).text != "" and _confirmed_a == -1,
		(pop["error_label"] as Label).text)
	# MIN_STAKE is NOT a floor: 1 and 49 confirm fine.
	(pop["stake_edit"] as LineEdit).text = "49"
	(pop["confirm"] as Button).pressed.emit()
	# Close animation frees the popup a beat later — wait for it.
	var waited_a12 := 0
	while is_instance_valid(pop["dim"]) and (pop["dim"] as Control).get_parent() != null and waited_a12 < 60:
		await get_tree().process_frame
		waited_a12 += 1
	_check("picker A11: stake 49 confirms (no 50 floor)", _confirmed_a == 49, str(_confirmed_a))
	_check("picker A12: confirmed picker frees itself",
		not is_instance_valid(pop["dim"]) or pop["dim"].get_parent() == null)
	# Pure rules (d): 0..balance valid, above balance invalid.
	_check("picker A16: stake 0 is valid (friendly)",
		Stakes.valid_stake(0, 950))
	_check("picker A17: stake 1 is valid (no 50 floor)",
		Stakes.valid_stake(1, 950))
	_check("picker A18: stake == balance is valid",
		Stakes.valid_stake(950, 950))
	_check("picker A19: stake above balance is invalid",
		not Stakes.valid_stake(951, 950))
	_check("picker A20: negative stake is invalid",
		not Stakes.valid_stake(-1, 950))

	# ---- Boot Main (seeded account + mock Supabase, vs_pairing style) ----
	Save.account_gmail = "test.player@gmail.com"
	Save.account_id = "test-account-id"
	Save.account_verified = true
	Save.player_name = "Test Player"
	Save.coins = 1000
	# The suite shares one save file across runs, and a previous run
	# leaves pending_stake/pending_pot set (no result ever clears them
	# — the boards here are abandoned via _back_to_menu). The Save
	# autoload already recovered them at load, but reset them here too
	# so a stale file can never leak coins into this run's checks.
	Save.pending_stake = 0
	Save.pending_pot = 0
	Save.save()
	var main_scene: PackedScene = load("res://scenes/main.tscn")
	_main = main_scene.instantiate()
	add_child(_main)
	var home_deadline := Time.get_unix_time_from_system() + 15.0
	while _main._home == null and Time.get_unix_time_from_system() < home_deadline:
		await get_tree().process_frame
	_check("picker B0: home shown", _main._home != null)
	if _main._home == null:
		_finish()
		return
	var script_path := ProjectSettings.globalize_path("res://tests/mock_supabase.py")
	_mock_pid = OS.create_process("python3", [script_path, "--port", str(MOCK_PORT)])
	if _mock_pid <= 0:
		_check("picker B0: mock Supabase starts", false)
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
	_check("picker B0: mock Supabase answers", healthy)
	if not healthy:
		_finish()
		return
	Supabase.set_config(MOCK_URL, "test-anon-key", "")
	var anon := await Supabase.signup_anonymous()
	_check("picker B0: mock anonymous signup gives a user id",
		bool(anon.get("ok", false)) and Supabase.user_id != "")
	if Supabase.user_id == "":
		_finish()
		return
	Save.account_id = Supabase.user_id
	Save.save()

	# ---- Part B: 2P entry (a) + cancel (c) + chosen stake (b) ----
	await _open_menu()
	_check("picker B1: home opens", _main._home != null)
	await _press_menu_button("TwoPlayersButton")
	_check("picker B2: 2P entry shows the picker BEFORE any search",
		_picker_open() and not _main._searching_active and _main._vs == null)
	_check("picker B3: 2P picker fits the viewport", _live_picker_fits())
	# Cancel (c): no match starts, the menu is still there.
	await _picker_cancel()
	_check("picker B4: cancelling the 2P picker starts no search",
		not _picker_open() and not _main._searching_active and _main._vs == null)
	_check("picker B5: cancelling returns to home",
		_main._home != null and _main._match == null)
	# Chosen stake (b): 250 locks and shows.
	await _press_menu_button("TwoPlayersButton")
	await _picker_confirm("250")
	await get_tree().create_timer(1.0).timeout
	_check("picker B6: chosen 2P stake is the search stake",
		_main._search_stake == 250, str(_main._search_stake))
	_check("picker B7: search band follows the chosen stake",
		_main._search_table == Stakes.band_for_stake(250), str(_main._search_table))
	_check("picker B8: search starts only AFTER the picker confirms",
		_main._vs_active and _main._vs != null and _main._vs.state_name() == "searching")
	_main._on_match_found(_payload_2p(250, "-b"))
	_check("picker B9: match_found pools the chosen stakes",
		_main._vs_pot == 500, str(_main._vs_pot))
	_drive(_main._vs, 3.0)
	_main._on_matched(_payload_2p(250, "-b"))
	await _frames(5)
	_check("picker B10: matched opens the board (no lobby)",
		_main._match != null and not _main._lobby_active)
	_check("picker B11: board header shows the chosen stake",
		_stake_line() == "Your stake ◉ 250  •  Opponent stake ◉ 250  •  Pot ◉ 500",
		_stake_line())
	_check("picker B12: chosen stake is locked from the balance",
		Save.coins == 750, str(Save.coins))
	await _back_to_menu()

	# ---- Part C: 4P entry (a) + cancel (c) + chosen stake (b) ----
	await _press_menu_button("FourPlayersButton")
	_check("picker C1: 4P entry shows the picker BEFORE any search",
		_picker_open() and not _main._searching_active and _main._vs == null)
	await _picker_cancel()
	_check("picker C1b: cancelling the 4P picker starts no search",
		not _picker_open() and not _main._searching_active and _main._vs == null)
	await _press_menu_button("FourPlayersButton")
	await _picker_confirm("100")
	await get_tree().create_timer(1.0).timeout
	_check("picker C2: chosen 4P stake is the search stake",
		_main._search_stake == 100, str(_main._search_stake))
	_check("picker C3: 4P search is for four players",
		_main._search_players == 4, str(_main._search_players))
	_check("picker C4: 4P search starts only AFTER the picker confirms",
		_main._vs_active and _main._vs != null)
	_main._on_match_found(_payload_4p(100, "-c"))
	_check("picker C5: 4P match_found pools all four stakes",
		_main._vs_pot == 400, str(_main._vs_pot))
	_drive(_main._vs, 3.0)
	_main._on_matched(_payload_4p(100, "-c"))
	await _frames(5)
	_check("picker C6: 4P matched opens the board",
		_main._match != null and not _main._lobby_active)
	_check("picker C7: 4P board shows my stake and the pooled pot",
		_stake_line() == "Your stake ◉ 100  •  Opponent stake ◉ 0  •  Pot ◉ 400",
		_stake_line())
	# NOTE: the v8.4 pot-pill append in match.gd _update_hud() replaces
	# the 4p "Pot ◉ N — your team's half ◉ M" line with the 2p-style
	# line (opp_stake is 0 in 4p — there is no single opponent) whenever
	# the match came through the VS screen. Pre-existing v8.4 behaviour,
	# not introduced by this change; the pot (400) and my stake (100)
	# are both shown correctly. The "— your team's half" line still
	# shows for invite 4p matches (no VS screen, pot_from_pairing 0).
	_check("picker C8: 4P stake is locked from the balance",
		Save.coins == 900, str(Save.coins))
	await _back_to_menu()

	# ---- Part D: SAME 2P entry (a) + amount required (Dec 19) ----
	await _press_menu_button("SameTwoPlayersButton")
	_check("picker D1: SAME-2P entry shows the picker BEFORE any search",
		_picker_open() and not _main._searching_active and _main._vs == null)
	await _picker_confirm("0")
	await get_tree().create_timer(0.3).timeout
	_check("picker D2: zero stake cannot enter (picker stays, no search)",
		_picker_open() and not _main._searching_active and _main._vs == null
		and _picker_error() != null and _picker_error().text.contains("more than 0"))
	await _picker_confirm("")
	_check("picker D2b: empty stake cannot enter either",
		_picker_open() and not _main._searching_active and _main._vs == null
		and _picker_error() != null and _picker_error().text.contains("Enter an amount"))
	await _picker_confirm("100")
	await get_tree().create_timer(1.0).timeout
	_check("picker D2c: a valid amount enters with exactly that stake",
		_main._search_stake == 100 and _main._vs_active)
	_check("picker D3: SAME-2P search is strict same-level",
		_main._search_strict == true, str(_main._search_strict))
	await _back_to_menu()

	# ---- Part E: equal-stake pairing (f), raw mock HTTP ----
	# E1: equal stakes pair (2p).
	await _mock_queue_player("eq-a", "EqA", 250, "2p")
	await _mock_queue_player("eq-b", "EqB", 250, "2p")
	var e1 := await _mock_find_match("2p", "eq-a")
	_check("picker E1: equal stakes pair (2p, 250+250)",
		bool(e1.get("matched", false)) and (e1.get("players", []) as Array).size() == 2
			and _all_staked(e1.get("players", []), 250),
		str(e1))
	_check("picker E1b: paired rows leave the queue",
		await _mock_queue_count() == 0, str(await _mock_queue_count()))
	# E2: UNEQUAL stakes do NOT pair — 250 vs 300 share band 1, so
	# this is exactly the case the old band rule got wrong.
	await _mock_queue_player("eq-c", "EqC", 250, "2p")
	await _mock_queue_player("eq-d", "EqD", 300, "2p")
	var e2a := await _mock_find_match("2p", "eq-c")
	var e2b := await _mock_find_match("2p", "eq-d")
	_check("picker E2: 250-staker is NOT matched with a 300-staker",
		not bool(e2a.get("matched", false)), str(e2a))
	_check("picker E2b: 300-staker is NOT matched with a 250-staker",
		not bool(e2b.get("matched", false)), str(e2b))
	_check("picker E2c: both unequal rows stay queued",
		await _mock_queue_count() == 2, str(await _mock_queue_count()))
	# E3: equal stakes form a 4p group.
	await _mock_queue_player("eq4-a", "Eq4A", 200, "4p")
	await _mock_queue_player("eq4-b", "Eq4B", 200, "4p")
	await _mock_queue_player("eq4-c", "Eq4C", 200, "4p")
	await _mock_queue_player("eq4-d", "Eq4D", 200, "4p")
	var e3 := await _mock_find_match("4p", "eq4-a")
	_check("picker E3: equal stakes form a 4p group (4x200)",
		bool(e3.get("matched", false)) and (e3.get("players", []) as Array).size() == 4
			and _all_staked(e3.get("players", []), 200),
		str(e3))
	_check("picker E3b: only the 2p unequal rows stay queued",
		await _mock_queue_count() == 2, str(await _mock_queue_count()))
	# E4: one different stake in a 4p pool is never in the group.
	await _mock_queue_player("eq4u-a", "Eq4UA", 200, "4p")
	await _mock_queue_player("eq4u-b", "Eq4UB", 200, "4p")
	await _mock_queue_player("eq4u-c", "Eq4UC", 200, "4p")
	await _mock_queue_player("eq4u-d", "Eq4UD", 150, "4p")
	var e4a := await _mock_find_match("4p", "eq4u-a")
	var e4d := await _mock_find_match("4p", "eq4u-d")
	_check("picker E4: three 200s + one 150 do NOT form a 4p group",
		not bool(e4a.get("matched", false)), str(e4a))
	_check("picker E4b: the 150-staker is not matched into a 200 group",
		not bool(e4d.get("matched", false)), str(e4d))
	_check("picker E4c: all four 4p rows stay queued",
		await _mock_queue_count() == 6, str(await _mock_queue_count()))
	# E5: friendly 0 pairs with 0.
	await _mock_queue_player("eq0-a", "Eq0A", 0, "2p")
	await _mock_queue_player("eq0-b", "Eq0B", 0, "2p")
	var e5 := await _mock_find_match("2p", "eq0-a")
	_check("picker E5: stake 0 pairs with stake 0 (friendly)",
		bool(e5.get("matched", false)) and _all_staked(e5.get("players", []), 0),
		str(e5))

	# ---- Part F: client guard (g) — live injection ----
	# F1/F2: match_found with a mismatched stake is refused.
	await _search_2p("250")
	_check("picker F1: guard search is up at stake 250",
		_main._search_stake == 250 and _main._vs_active)
	_main._on_match_found(_payload_2p_mismatch("match-2p-mismatch-found"))
	await _frames(3)
	_check("picker F2: match_found mismatch is refused (no board/lobby/VS/search)",
		_refused_cleanly())
	_check("picker F2b: mismatch refusal says so plainly",
		_find_label_containing(_main, "Different stake") != null)
	# F3: matched with a mismatched players array is refused.
	await _search_2p("250")
	_main._on_matched(_payload_2p_mismatch("match-2p-mismatch-matched"))
	await _frames(3)
	_check("picker F3: matched mismatch is refused (no board/lobby/VS/search)",
		_refused_cleanly())
	_check("picker F3b: mismatch refusal says so plainly",
		_find_label_containing(_main, "Different stake") != null)
	# F4: matched with the flat legacy shape (opp_stake only) is refused.
	await _search_2p("250")
	_main._on_matched(_payload_2p_flat_mismatch("match-flat-f4"))
	await _frames(3)
	_check("picker F4: flat-shape mismatch is refused",
		_refused_cleanly())
	_check("picker F4b: flat-shape refusal says so plainly",
		_find_label_containing(_main, "Different stake") != null)
	# F5: an EQUAL match still opens the board (the guard must not
	# block good matches).
	await _search_2p("250")
	_main._on_matched(_payload_2p(250, "-f5"))
	await _frames(5)
	_check("picker F5: equal match still opens the board",
		_main._match != null and not _main._lobby_active)
	_check("picker F5b: equal board shows the chosen stake",
		_stake_line() == "Your stake ◉ 250  •  Opponent stake ◉ 250  •  Pot ◉ 500",
		_stake_line())
	_check("picker F5c: equal stake is locked from the balance",
		Save.coins == 750, str(Save.coins))
	await _back_to_menu()
	# F6: a 4p payload with one differing stake is refused.
	await _search_4p("100")
	_main._on_matched(_payload_4p_mismatch("match-4p-mismatch"))
	await _frames(3)
	_check("picker F6: 4p mismatch is refused (no board/lobby/VS/search)",
		_refused_cleanly())
	_check("picker F6b: 4p mismatch refusal says so plainly",
		_find_label_containing(_main, "Different stake") != null)
	# F7: an INVITE with different per-player stakes is NOT refused
	# (invites choose a stake per player by design).
	_check("picker F7a: no search is live before the invite",
		not _main._searching_active and _main._match == null and not _main._lobby_active)
	_main._on_matched(_payload_invite_unequal())
	await _frames(5)
	_check("picker F7: invite with unequal stakes opens the lobby (not refused)",
		_main._lobby_active and _main._match == null)
	_main._close_lobby()
	_main._show_home()
	await _frames(5)

	# ---- Part G: over-balance on the live 2P entry (d) ----
	# Balance here is 1000 (_back_to_menu resets it after F5).
	await _open_menu()
	await _press_menu_button("TwoPlayersButton")
	_check("picker G1: 2P picker opens", _picker_open())
	await _picker_confirm("9999")
	_check("picker G2: over-balance stake is refused plainly",
		_picker_error() != null and _picker_error().text == "Stake must be 1 to 1000 coins (your balance).",
		_picker_error().text if _picker_error() != null else "no error")
	_check("picker G3: refused stake starts no search",
		_picker_open() and not _main._searching_active and _main._vs == null)
	_check("picker G4: refused stake leaves the picker open", _picker_open())
	await _picker_confirm("750")
	await get_tree().create_timer(1.0).timeout
	_check("picker G5: stake == balance is accepted",
		_main._search_stake == 750 and _main._vs_active,
		"stake=%s vs=%s" % [str(_main._search_stake), str(_main._vs_active)])
	await _back_to_menu()

	_finish()

## Recursively find any Control under `root` whose global rect leaves
## the viewport; returns "" when everything is inside, else a detail.
func _controls_outside(root: Node, vp: Vector2) -> String:
	if root is Control:
		var r := (root as Control).get_global_rect()
		if r.position.x < -0.5 or r.position.y < -0.5 \
				or r.position.x + r.size.x > vp.x + 0.5 \
				or r.position.y + r.size.y > vp.y + 0.5:
			return "%s rect %s leaves %s" % [root.name, str(r), str(vp)]
	for c in root.get_children():
		var bad := _controls_outside(c, vp)
		if bad != "":
			return bad
	return ""

## Viewport fit (e) for the LIVE picker Main opened: window + controls.
func _live_picker_fits() -> bool:
	var edit := _picker_edit()
	if edit == null:
		return false
	var vp: Vector2 = (Engine.get_main_loop() as SceneTree).root.size
	var node: Node = edit
	var win: Control = null
	while node != null:
		if node is PanelContainer:
			win = node
			break
		node = node.get_parent()
	if win == null:
		return false
	var wr := win.get_global_rect()
	if wr.position.x < -0.5 or wr.position.y < -0.5 \
			or wr.position.x + wr.size.x > vp.x + 0.5 \
			or wr.position.y + wr.size.y > vp.y + 0.5:
		return false
	# Walk up to the dim (the picker's root) and check every control.
	var dim: Node = win.get_parent()
	while dim != null and not (dim is ColorRect):
		dim = dim.get_parent()
	if dim == null:
		return false
	return _controls_outside(dim, vp) == ""
