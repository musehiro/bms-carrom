extends Node

## v8.4 turn/result authority test: the Dec 2 real match proved two
## phones could both play at once (turn desync) and both show WINNER
## (mirrored timeout forfeit). The fixes under test:
##   (1) ONE turn authority (the breaker) — the other phone never
##       advances the turn or forfeits on its own timer; it applies
##       turns only from sequenced authority messages.
##   (2) ONE result authority — a forfeit/timeout result is decided
##       by the authority and sent once as {auth_result}; the peer
##       renders from it (or holds an unconfirmed local win until it
##       arrives). Timeout counters count CONSECUTIVE expiries only:
##       any real shot by either side resets both.
##   (3) A shot arriving on a turn mismatch is QUEUED + a resync is
##       requested, never silently dropped; a state snapshot arriving
##       mid-shot is queued, not dropped.
##   (4) Colours are announced: breaker message, persistent HUD
##       indicator, VS screen, lobby.
##   (5) A disconnect is an instant win only for the authority; the
##       other phone waits out a grace period for the decision.
## Run headless:
##   godot --headless --path . res://tests/v8_4_match_authority_test.tscn
## Exit 0 = all pass, 1 = any fail.

var _passed := 0
var _failed := 0
var _main = null
var _done := false
var _wait := 0.0
var _coins0 := 0

func _ready() -> void:
	Save.account_gmail = "test.player@gmail.com"
	Save.account_id = "test-account-id"
	Save.account_verified = true
	Save.player_name = "Test Player"
	Save.save()
	_coins0 = Save.coins
	var main_scene: PackedScene = load("res://scenes/main.tscn")
	_main = main_scene.instantiate()
	add_child(_main)
	_run()

func _process(delta: float) -> void:
	if _done:
		return
	_wait += delta
	if _wait > 120.0:
		print("[V84AuthorityTest] TIMEOUT")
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

func _wait_for_home() -> Control:
	var deadline := Time.get_ticks_msec() + 6000
	while _main._home == null and Time.get_ticks_msec() < deadline:
		await _frames(5)
	return _main._home

func _wait_for_match() -> void:
	var waited := 0.0
	while waited < 4.0:
		await get_tree().create_timer(0.25).timeout
		waited += 0.25
		if _main._match != null and _main._match.phase == "place":
			return

## A live online match on this phone: solo board reconfigured as an
## online match against the real Net autoload (no transport headless,
## so sends land in Net.last_sent and go nowhere — the observable
## seam). `breaker` is the breaker seat in the LOCAL 2p frame
## (0 = I break = I am the authority, 1 = opponent breaks).
func _new_online_match(breaker: int) -> Variant:
	Save.interstitial_counter = 0
	_main._start_solo(1)
	await _wait_for_match()
	var m = _main._match
	if m == null:
		return null
	m.mode = "online"
	m.net = Net
	m._both_joined = true
	m._any_real_shot = true
	m.your_stake = 100
	m.opp_stake = 100
	m.opponent_name = "vishan"
	m.rules_state["breaker"] = breaker
	m.phase = "place"
	m.turn_time_max = 20.0
	m.turn_time_left = 20.0
	m._connect_net_signals()
	return m

func _run() -> void:
	var home = await _wait_for_home()
	_check("home shown", home != null)
	if home == null:
		_finish()
		return
	# --- (0) fixed turn length online -------------------------------
	var m0 = await _new_online_match(0)
	_check("v84: match exists", m0 != null)
	if m0 == null:
		_finish()
		return
	_check("v84: online turn time is the fixed 20 s", m0._shot_time() == 20.0 and m0.turn_time_max == 20.0, "shot_time=%s max=%s" % [str(m0._shot_time()), str(m0.turn_time_max)])
	# --- (1) non-authority never decides on its own timer ----------
	var m1 = await _new_online_match(1) # opponent breaks: NOT authority
	_check("v84-turn: non-authority match exists", m1 != null)
	if m1 == null:
		_finish()
		return
	_check("v84-turn: breaker phone is the authority, other is not", m1._is_turn_authority() == false)
	m1.rules_state["turn"] = 1 # opponent's turn, 20 s on the clock
	m1.turn_time_left = 20.0
	m1._tick_timer(25.0) # a direct expiry: must be a complete no-op
	_check("v84-turn: non-authority timer expiry changes nothing", int(m1.rules_state["turn"]) == 1 and not m1.result_shown and m1.remote_timeouts == 0 and m1.turn_time_left == 20.0, "turn=%s shown=%s remote=%d left=%s" % [str(m1.rules_state["turn"]), str(m1.result_shown), m1.remote_timeouts, str(m1.turn_time_left)])
	m1._process(5.0) # the display timer may count down — never decide
	_check("v84-turn: display timer counts down but never decides", m1.turn_time_left < 20.0 and int(m1.rules_state["turn"]) == 1 and not m1.result_shown, "left=%s" % str(m1.turn_time_left))
	m1._process(30.0) # even past zero: still no decision, timer clamps at 0
	_check("v84-turn: display timer clamps at 0, still no forfeit", m1.turn_time_left == 0.0 and not m1.result_shown and int(m1.rules_state["turn"]) == 1)
	# The authority's turn message IS applied — and only once per
	# seq. The turn travels in the SENDER's (authority's) frame:
	# turn=1 there means the peer's turn, which is MY seat 0 here.
	m1._on_turn_message({"turn": 1, "time_left": 20.0, "time_max": 20.0, "seq": 1, "reason": "pass", "from_seat": 1})
	_check("v84-turn: authority turn message passes the turn", int(m1.rules_state["turn"]) == 0 and m1.turn_time_left == 20.0)
	_check("v84-turn: turn passes only on the authority message (input follows it)", m1._is_local_turn())
	m1._on_turn_message({"turn": 0, "time_left": 5.0, "time_max": 20.0, "seq": 1, "reason": "pass", "from_seat": 1})
	_check("v84-turn: duplicate turn seq ignored", int(m1.rules_state["turn"]) == 0 and m1.turn_time_left == 20.0)
	m1._on_turn_message({"turn": 0, "time_left": 5.0, "time_max": 20.0, "seq": 2, "reason": "pass", "from_seat": 1})
	_check("v84-turn: newer turn seq applied", int(m1.rules_state["turn"]) == 1 and m1.turn_time_left == 5.0)
	# --- (2) authority: consecutive-only counters + one result -----
	var m2 = await _new_online_match(0) # I break: authority
	_check("v84-result: authority match exists", m2 != null)
	if m2 == null:
		_finish()
		return
	_check("v84-result: breaker phone is the authority", m2._is_turn_authority())
	m2.rules_state["turn"] = 1 # opponent's turn
	m2.turn_time_left = 20.0
	m2._tick_timer(25.0) # opponent times out once
	_check("v84-result: first remote expiry counts, no forfeit", m2.remote_timeouts == 1 and not m2.result_shown and int(m2.rules_state["turn"]) == 0, "remote=%d turn=%s" % [m2.remote_timeouts, str(m2.rules_state["turn"])])
	# A real shot by EITHER side resets BOTH counters (consecutive only).
	m2._shoot(Vector2(0, -1), 0.6, true)
	m2.phase = "place"
	m2._resolve_shot()
	await _frames(2)
	_check("v84-result: a real local shot resets the remote counter", m2.remote_timeouts == 0 and m2.timeouts_in_a_row == 0, "remote=%d local=%d" % [m2.remote_timeouts, m2.timeouts_in_a_row])
	m2.rules_state["turn"] = 1
	m2.turn_time_left = 20.0
	m2._tick_timer(25.0) # opponent times out again — only 1 in a row
	_check("v84-result: expiry after a real shot is 1 in a row, no forfeit", m2.remote_timeouts == 1 and not m2.result_shown)
	# Second CONSECUTIVE expiry (no real shot between) forfeits — once.
	m2.rules_state["turn"] = 1
	m2.turn_time_left = 20.0
	m2._tick_timer(25.0)
	_check("v84-result: two consecutive remote timeouts forfeit", m2.result_shown and int(m2.rules_state["winner"]) == 0, "shown=%s winner=%s" % [str(m2.result_shown), str(m2.rules_state.get("winner", -1))])
	_check("v84-result: forfeit win names the timeout", _find_label_containing(_main, "ran out of time twice") != null)
	_check("v84-result: authority sent ONE auth_result, winner = me", String(Net.last_sent.get("type", "")) == "auth_result" and int(Net.last_sent.get("winner", -1)) == 0 and String(Net.last_sent.get("reason", "")) == "timeout_forfeit", str(Net.last_sent))
	_check("v84-result: authority win is confirmed at once (collectable)", m2._result_confirmed and m2._collect_button != null and not m2._collect_button.disabled)
	Save.pending_pot = 0 # hold cleared: the forfeit win above held 200
	# --- (3) non-authority renders the authoritative result --------
	var m3 = await _new_online_match(1)
	_check("v84-peer: non-authority match exists", m3 != null)
	if m3 == null:
		_finish()
		return
	m3.rules_state["turn"] = 1
	m3.turn_time_left = 20.0
	m3._tick_timer(25.0)
	m3._tick_timer(25.0)
	_check("v84-peer: own timer can never forfeit (Dec 2 mirrored win)", not m3.result_shown and int(m3.rules_state.get("winner", -1)) == -1, "shown=%s winner=%s" % [str(m3.result_shown), str(m3.rules_state.get("winner", -1))])
	# The winner travels in the AUTHORITY's frame: winner=0 there
	# means the authority won — seat 1 (the opponent) here.
	m3.apply_authoritative_result({"winner": 0, "reason": "timeout_forfeit", "seq": 1, "board_score": 8, "from_seat": 1})
	await _frames(3)
	_check("v84-peer: authoritative loss renders the loser screen", m3.result_shown and _find_label(_main, "You Lost") != null)
	m3.apply_authoritative_result({"winner": 0, "reason": "timeout_forfeit", "seq": 1, "board_score": 8, "from_seat": 1})
	await _frames(2)
	_check("v84-peer: duplicate auth_result ignored (same seq)", m3.result_shown and int(m3.rules_state["winner"]) == 1)
	# Non-authority WINNER: held unconfirmed until the auth result.
	var m4 = await _new_online_match(1)
	_check("v84-hold: non-authority match exists", m4 != null)
	if m4 == null:
		_finish()
		return
	m4.rules_state["over"] = true
	m4.rules_state["winner"] = 0
	m4._show_result()
	await _frames(3)
	_check("v84-hold: locally computed win shows WINNER", _find_label(_main, "★ WINNER ★") != null)
	_check("v84-hold: unconfirmed win holds the pot (collect disabled)", not m4._result_confirmed and m4._collect_button != null and m4._collect_button.disabled and m4._pot_pending == 200, "confirmed=%s pending=%d" % [str(m4._result_confirmed), m4._pot_pending])
	var coins_before := Save.coins
	m4._on_collect_pot()
	_check("v84-hold: collect before confirmation pays nothing", Save.coins == coins_before and not m4._pot_credited)
	m4._exit_result_home()
	_check("v84-hold: exit before confirmation pays nothing (pot stays held)", Save.coins == coins_before and Save.pending_pot == 200, "coins=%d pending=%d" % [Save.coins, Save.pending_pot])
	# The authority's decision arrives (fresh match state: rebuild the
	# screen — the exit above closed it; force the win again on a new
	# match and confirm it there). The held m4 pot is recovered by
	# this match's start, so it is inside the coins5 baseline below.
	var m5 = await _new_online_match(1)
	_check("v84-confirm: non-authority match exists", m5 != null)
	if m5 == null:
		_finish()
		return
	var coins5 := Save.coins
	m5.rules_state["over"] = true
	m5.rules_state["winner"] = 0
	m5._show_result()
	await _frames(3)
	_check("v84-confirm: win held again before the auth result", not m5._result_confirmed and m5._collect_button.disabled)
	# The winner travels in the AUTHORITY's frame: winner=1 there
	# means the peer (me) won — seat 0 here.
	m5.apply_authoritative_result({"winner": 1, "reason": "board_win", "seq": 1, "board_score": 8, "from_seat": 1})
	await _frames(2)
	_check("v84-confirm: auth result confirms the win (collect enabled)", m5._result_confirmed and not m5._collect_button.disabled)
	if m5._collect_button != null:
		m5._collect_button.pressed.emit()
		await _frames(2)
	_check("v84-confirm: collect after confirmation pays exactly 200", Save.coins == coins5 + 200 and m5._pot_credited, "coins=%d expected=%d" % [Save.coins, coins5 + 200])
	Save.pending_pot = 0
	# --- (4) shot on a turn mismatch is queued, never dropped ------
	# (non-authority phone: it APPLIES the authority's turn message,
	# which is what releases the queued shot — the authority itself
	# never applies another phone's turn message, by design).
	var m6 = await _new_online_match(1)
	_check("v84-shot: match exists", m6 != null)
	if m6 == null:
		_finish()
		return
	m6.rules_state["turn"] = 0 # my turn — a remote shot must not drop
	m6.phase = "place"
	var spos: Vector2 = m6._striker["pos"]
	Net.last_sent = {}
	m6._on_remote_shot({"sx": spos.x, "sy": spos.y, "seat": 1, "dx": 0.0, "dy": -1.0, "power": 0.6, "spd": 500.0, "seq": 7, "from_seat": 1})
	_check("v84-shot: turn-mismatch shot is QUEUED, not dropped", not m6._pending_remote_shot.is_empty() and int(m6._pending_remote_shot.get("seq", -1)) == 7)
	_check("v84-shot: queued shot requests a resync", String(Net.last_sent.get("type", "")) == "resync_request", str(Net.last_sent))
	m6._on_remote_shot({"sx": spos.x, "sy": spos.y, "seat": 1, "dx": 0.0, "dy": -1.0, "power": 0.6, "spd": 500.0, "seq": 7, "from_seat": 1})
	_check("v84-shot: duplicate shot seq dropped (still one queued)", not m6._pending_remote_shot.is_empty() and int(m6._pending_remote_shot.get("seq", -1)) == 7)
	# The authority's turn message hands the turn back — queued shot plays.
	# The authority's turn message releases it: turn=0 in the
	# AUTHORITY's frame is the authority's own turn — the remote
	# side (seat 1) here.
	m6._on_turn_message({"turn": 0, "time_left": 20.0, "time_max": 20.0, "seq": 1, "reason": "pass", "from_seat": 1})
	await _frames(3)
	_check("v84-shot: queued shot plays once the turn is the remote side's", m6._pending_remote_shot.is_empty() and (m6.phase == "shooting" or not m6._striker_glide_shot.is_empty()), "phase=%s pending=%s" % [m6.phase, str(m6._pending_remote_shot.is_empty())])
	# --- (5) state arriving mid-shot is queued, not dropped --------
	var m7 = await _new_online_match(0)
	_check("v84-state: match exists", m7 != null)
	if m7 == null:
		_finish()
		return
	var snap: Dictionary = m7._serialize_state()
	# A real peer sends its OWN frame: flip the seats and swap the
	# team arrays — the receiver must translate it back to mine
	# (v8.4 frame translation; a same-frame snapshot would land
	# with the turn, colours and counts mirrored).
	var peer_rules: Dictionary = (snap["rules"] as Dictionary).duplicate(true)
	peer_rules["turn"] = 1 - int(peer_rules["turn"])
	peer_rules["breaker"] = 1 - int(peer_rules["breaker"])
	var peer_pocketed: Array = peer_rules["pocketed"]
	peer_rules["pocketed"] = [peer_pocketed[1], peer_pocketed[0]]
	var peer_snap: Dictionary = {"rules": peer_rules, "pieces": snap["pieces"], "is_break": snap["is_break"], "seq": 9, "from_seat": 1}
	m7.phase = "shooting"
	m7._on_remote_state(peer_snap)
	_check("v84-state: mid-shot snapshot is QUEUED, not dropped", not m7._pending_remote_state.is_empty())
	m7.phase = "place"
	m7._apply_pending_remote_state()
	_check("v84-state: queued snapshot applies once the board is free", m7._pending_remote_state.is_empty())
	_check("v84-state: snapshot translates back to my frame (turn/breaker/counts)", int(m7.rules_state["turn"]) == int((snap["rules"] as Dictionary)["turn"]) and int(m7.rules_state["breaker"]) == int((snap["rules"] as Dictionary)["breaker"]) and int(m7.rules_state["pocketed"][0]) == int((snap["rules"] as Dictionary)["pocketed"][0]), "turn=%s breaker=%s pocketed=%s" % [str(m7.rules_state["turn"]), str(m7.rules_state["breaker"]), str(m7.rules_state["pocketed"])])
	# --- (6) opponent-left: authority at once, peer after grace ----
	var m8a = await _new_online_match(0) # authority
	_check("v84-left: authority match exists", m8a != null)
	if m8a == null:
		_finish()
		return
	m8a._on_opponent_left()
	_check("v84-left: authority awards the win at once", m8a.result_shown and int(m8a.rules_state["winner"]) == 0, "shown=%s" % str(m8a.result_shown))
	_check("v84-left: authority sends the auth_result", String(Net.last_sent.get("type", "")) == "auth_result" and int(Net.last_sent.get("winner", -1)) == 0, str(Net.last_sent))
	Save.pending_pot = 0
	var m8b = await _new_online_match(1) # non-authority
	_check("v84-left: non-authority match exists", m8b != null)
	if m8b == null:
		_finish()
		return
	m8b._on_opponent_left()
	_check("v84-left: non-authority waits (grace, no instant win)", not m8b.result_shown and m8b._opponent_left_pending, "shown=%s pending=%s" % [str(m8b.result_shown), str(m8b._opponent_left_pending)])
	m8b._apply_pending_opponent_left()
	_check("v84-left: grace expiry awards the win", m8b.result_shown and int(m8b.rules_state["winner"]) == 0)
	Save.pending_pot = 0
	# --- (7) colours announced everywhere ---------------------------
	_check("v84-colour: announce line, I break", CarromRules.announce_line(0, 0, "vishan", 2) == "You break — YOU ARE WHITE")
	_check("v84-colour: announce line, opponent breaks", CarromRules.announce_line(0, 1, "vishan", 2) == "vishan breaks — YOU ARE BLACK")
	_check("v84-colour: announce line, 4p partner breaks, I am black", CarromRules.announce_line(1, 0, "Arjun", 4) == "Arjun breaks — their team plays WHITE — YOU ARE BLACK")
	_check("v84-colour: announce line, 4p I am white", CarromRules.announce_line(2, 0, "Arjun", 4) == "Arjun breaks — their team plays WHITE — YOU ARE WHITE")
	var m9 = await _new_online_match(0)
	_check("v84-colour: match exists", m9 != null)
	if m9 == null:
		_finish()
		return
	m9._show_breaker_message(0)
	_check("v84-colour: breaker message names MY colour (white)", m9._msg_label != null and String(m9._msg_label.text).contains("YOU ARE WHITE"), str(m9._msg_label.text) if m9._msg_label != null else "no label")
	m9._show_breaker_message(1)
	_check("v84-colour: breaker message names MY colour (black)", String(m9._msg_label.text).contains("YOU ARE BLACK"), str(m9._msg_label.text))
	m9.rules_state["breaker"] = 0
	m9._update_hud()
	_check("v84-colour: HUD shows the persistent colour line (white)", m9._my_color_label != null and m9._my_color_label.text == "YOU ARE ● WHITE", str(m9._my_color_label.text) if m9._my_color_label != null else "no label")
	m9.rules_state["breaker"] = 1
	m9._update_hud()
	_check("v84-colour: HUD shows the persistent colour line (black)", m9._my_color_label.text == "YOU ARE ● BLACK", str(m9._my_color_label.text))
	# VS screen: the colour line is on the pairing screen, before play.
	var vs = VsPairingScreen.new()
	vs.setup_search("buddhika", 5, 2, 1)
	add_child(vs)
	await _frames(3)
	vs.show_found({"mode": "2p", "opponent": "vishan", "opp_level": 1, "you_break": false, "opp_stake": 100, "your_seat": 0, "match_id": "m1",
		"players": [{"id": "a", "name": "buddhika", "level": 5, "stake": 100, "seat": 0}, {"id": "b", "name": "vishan", "level": 1, "stake": 100, "seat": 1}], "both_joined": true})
	_check("v84-colour: VS screen names MY colour (opponent breaks)", vs._colour_label != null and vs._colour_label.text == "vishan breaks — YOU ARE BLACK", str(vs._colour_label.text) if vs._colour_label != null else "no label")
	vs.show_found({"mode": "2p", "opponent": "vishan", "opp_level": 1, "you_break": true, "opp_stake": 100, "your_seat": 0, "match_id": "m1",
		"players": [{"id": "a", "name": "buddhika", "level": 5, "stake": 100, "seat": 0}, {"id": "b", "name": "vishan", "level": 1, "stake": 100, "seat": 1}], "both_joined": true})
	_check("v84-colour: VS screen names MY colour (I break)", vs._colour_label.text == "You break — YOU ARE WHITE", str(vs._colour_label.text))
	vs.queue_free()
	# Lobby: the breaker seat is the opponent's when they break (v8.4
	# lobby.gd fix — it used to always name my seat the breaker).
	var lobby := OnlineLobby.from_matched({"mode": "2p", "opponent": "vishan", "opp_level": 1, "you_break": false, "opp_stake": 100}, "buddhika", 5, 100)
	_check("v84-colour: lobby breaker seat is the opponent when they break", lobby.breaker_seat == 0 and lobby.your_seat == 1, "breaker=%d mine=%d" % [lobby.breaker_seat, lobby.your_seat])
	_check("v84-colour: lobby colour line names MY colour", CarromRules.announce_line(lobby.your_seat, lobby.breaker_seat, "vishan", 2) == "vishan breaks — YOU ARE BLACK")
	var lobby2 := OnlineLobby.from_matched({"mode": "2p", "opponent": "vishan", "opp_level": 1, "you_break": true, "opp_stake": 100}, "buddhika", 5, 100)
	_check("v84-colour: lobby breaker seat is mine when I break", lobby2.breaker_seat == 0 and lobby2.your_seat == 0, "breaker=%d mine=%d" % [lobby2.breaker_seat, lobby2.your_seat])
	# Restore the sandbox save so later runs start clean.
	Save.pending_pot = 0
	Save.coins = _coins0
	Save.save()
	_finish()

func _finish() -> void:
	_done = true
	print("=== v8.4 authority test: %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
