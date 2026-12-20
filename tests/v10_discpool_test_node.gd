extends Node

## v10 Disc Pool tests (2026-12-03). Covers the v10-discpool workstream:
##   (A) RULES: mode flag selects no-queen setup + correct piece counts
##       (Classic 9 a side; Disc Pool 4 in 1v1, 9 in 2v2).
##   (B) WIN CONDITION: pot-all wins in Disc Pool; no queen logic runs
##       (no queen events even if a "queen" kind is fed in); Classic
##       keeps its queen rules (last coin with the queen on the board
##       still loses).
##   (C) BOARD SETUP: Disc Pool physics setup has no queen and the
##       right coin counts; Classic setup is unchanged.
##   (D) MATCHSCREEN: solo + online + 4p Disc Pool boards build with
##       the right pieces/rules, the Disc Pool hint + winner-mode label;
##       Classic boards are unchanged.
##   (E) BOT: the AI plays Disc Pool (no queen chase, no last-coin
##       guard) and returns a legal shot.
##   (F) VS: the VS screen shows the "Disc Pool" mode label + tip line
##       for Disc Pool searches, Classic text otherwise.
##   (G) LOBBY: from_matched carries the game mode through.
##   (H) HOME: the blue DISC POOL tile exists and emits discpool_chosen.
##   (I) STAKE/POT: the stake/pot flow is unchanged in Disc Pool
##       (entry stake locked, pot pill shows the pooled pot).
## Run: godot --headless --path . res://tests/v10_discpool_test.tscn
## Exit 0 = all pass, 1 = any fail.

var _passed := 0
var _failed := 0
var _done := false
var _wait := 0.0
var _save0 := {}
var _discpool_fired := false # home-tile recorder target (a member: lambdas capture locals by value, so a local flag would never flip)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_save0 = _snapshot_save()
	Save.player_name = "Test Player"
	Save.coins = 10000
	Save.tutorial_seen = true
	Save.save()
	_run()

func _process(delta: float) -> void:
	if _done:
		return
	_wait += delta
	if _wait > 120.0:
		print("[V10DiscPoolTest] TIMEOUT")
		_failed += 1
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
	_restore_save()
	_done = true
	print("=== v10_discpool: %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)

# ---------------------------------------------------------------- harness

func _snapshot_save() -> Dictionary:
	return {"coins": Save.coins, "xp": Save.xp, "matches_played": Save.matches_played,
		"matches_won": Save.matches_won, "solo_wins": Save.solo_wins,
		"online_wins": Save.online_wins, "tour_wins": Save.tour_wins,
		"win_streak": Save.win_streak, "best_win_streak": Save.best_win_streak,
		"total_match_winnings": Save.total_match_winnings,
		"total_coins_pocketed": Save.total_coins_pocketed,
		"pending_pot": Save.pending_pot, "pending_stake": Save.pending_stake,
		"tutorial_seen": Save.tutorial_seen, "match_points": Save.match_points,
		"online_draws": Save.online_draws, "queens_covered": Save.queens_covered,
		"interstitial_counter": Save.interstitial_counter,
		"player_name": Save.player_name}

func _restore_save() -> void:
	for k in _save0.keys():
		Save.set(k, _save0[k])
	Save.save()

func _make_board(p_mode: String, breaker: int, your_stake: int = 0, opp_stake: int = 0, game_mode: String = "classic") -> MatchScreen:
	var ms := MatchScreen.new()
	ms.setup(p_mode, 1, Stakes.band_for_stake(your_stake), "Ben", 5, null, breaker, your_stake, opp_stake, false, false, game_mode)
	add_child(ms)
	ms.set_process(false)
	ms.set_physics_process(false)
	await _frames(3)
	return ms

func _make_board_4p(game_mode: String = "classic") -> MatchScreen:
	var players := [
		{"name": "Me", "level": 5, "stake": 100, "seat": 0},
		{"name": "Opp1", "level": 5, "stake": 100, "seat": 1},
		{"name": "Mate", "level": 5, "stake": 100, "seat": 2},
		{"name": "Opp2", "level": 5, "stake": 100, "seat": 3},
	]
	var ms := MatchScreen.new()
	ms.setup_4p(players, 0, 0, null, false, game_mode)
	add_child(ms)
	ms.set_process(false)
	ms.set_physics_process(false)
	await _frames(3)
	return ms

func _count_kind(pieces: Array, kind: String) -> int:
	var n := 0
	for p in pieces:
		if String(p.get("kind", "")) == kind:
			n += 1
	return n

func _find_button(root: Node, text: String) -> Button:
	for n in root.get_children():
		if n is Button and (n as Button).text == text:
			return n
		var found := _find_button(n, text)
		if found != null:
			return found
	return null

# ---------------------------------------------------------------- run

func _run() -> void:
	_test_rules()
	_test_physics_setup()
	await _test_match_boards()
	_test_ai_discpool()
	await _test_vs_labels()
	_test_lobby()
	await _test_home_tile()
	await _test_stake_pot()
	_finish()

func _test_rules() -> void:
	var classic := CarromRules.fresh_state(0, 2)
	_check("rules: classic is the default mode", String(classic.get("game_mode", "")) == "classic")
	_check("rules: classic has a queen", CarromRules.has_queen(classic))
	_check("rules: classic pieces per side = 9", CarromRules.pieces_per_side(classic) == 9)
	var dp1 := CarromRules.fresh_state(0, 2, "discpool")
	_check("rules: discpool flag sticks in fresh_state", String(dp1.get("game_mode", "")) == "discpool")
	_check("rules: discpool has NO queen", not CarromRules.has_queen(dp1))
	_check("rules: discpool 1v1 pieces per side = 4", CarromRules.pieces_per_side(dp1) == 4)
	var dp2 := CarromRules.fresh_state(0, 4, "discpool")
	_check("rules: discpool 2v2 pieces per side = 9", CarromRules.pieces_per_side(dp2) == 9)
	var bad := CarromRules.fresh_state(0, 2, "nonsense")
	_check("rules: unknown game mode falls back to classic", String(bad.get("game_mode", "")) == "classic")

	# B: win condition — pot all 4 own pucks in 1v1 Disc Pool.
	var st := CarromRules.fresh_state(0, 2, "discpool")
	var r1: Dictionary = CarromRules.resolve_shot(st, ["white"], false)
	_check("rules: discpool 1 own puck keeps the turn, not over",
		not bool(st.get("over", true)) and int(st.get("turn", -1)) == 0,
		str(r1))
	var st2 := CarromRules.fresh_state(0, 2, "discpool")
	var r2: Dictionary = CarromRules.resolve_shot(st2, ["white", "white", "white", "white"], false)
	_check("rules: discpool potting all 4 wins the board",
		bool(st2.get("over", false)) and int(st2.get("winner", -1)) == 0 and String(st2.get("lose_reason", "x")) == "",
		str(r2))
	var types2: Array = []
	for e in (r2.get("events", []) as Array):
		types2.append(String(e.get("type", "")))
	_check("rules: discpool win event is board_won, no queen event",
		types2.has("board_won") and not types2.has("queen_pocketed") and not types2.has("queen_covered"),
		str(types2))
	# 3 of 4 is not a win yet.
	var st3 := CarromRules.fresh_state(0, 2, "discpool")
	CarromRules.resolve_shot(st3, ["white", "white", "white"], false)
	_check("rules: discpool 3 of 4 is not over", not bool(st3.get("over", true)))
	# A "queen" kind fed into a Disc Pool state runs no queen logic.
	var st4 := CarromRules.fresh_state(0, 2, "discpool")
	var r4: Dictionary = CarromRules.resolve_shot(st4, ["queen", "white"], false)
	var types4: Array = []
	for e in (r4.get("events", []) as Array):
		types4.append(String(e.get("type", "")))
	_check("rules: discpool ignores a queen kind entirely (no queen events)",
		not types4.has("queen_pocketed") and not types4.has("queen_early") and not types4.has("queen_returned"),
		str(types4))
	# 2v2 Disc Pool: 9 own pucks wins.
	var st5 := CarromRules.fresh_state(0, 4, "discpool")
	var kinds5: Array = []
	for i in range(9):
		kinds5.append("white")
	CarromRules.resolve_shot(st5, kinds5, false)
	_check("rules: discpool 2v2 potting all 9 wins",
		bool(st5.get("over", false)) and int(st5.get("winner", -1)) == 0)
	# Classic is unchanged: last coin with the queen on the board loses.
	var st6 := CarromRules.fresh_state(0, 2, "classic")
	var kinds6: Array = []
	for i in range(9):
		kinds6.append("white")
	var r6: Dictionary = CarromRules.resolve_shot(st6, kinds6, false)
	_check("rules: classic last coin with queen on board still loses",
		bool(st6.get("over", false)) and int(st6.get("winner", -1)) == 1
			and String(st6.get("lose_reason", "")) == "last_coin_queen_on_board",
		str(r6))
	# Classic: pocketing the opponent's last coin still loses.
	var st7 := CarromRules.fresh_state(0, 2, "classic")
	st7["pocketed"] = [0, 8]
	CarromRules.resolve_shot(st7, ["black"], false)
	_check("rules: classic pocketing opponent's last coin still loses",
		bool(st7.get("over", false)) and String(st7.get("lose_reason", "")) == "pocketed_opponent_last")
	# Disc Pool board score: coins pocketed by the winning team.
	_check("rules: discpool board score is the winner's pocketed count",
		CarromRules.board_score(st2, 0) == 4)
	# Dec 16 real Laws: last coin with queen on board loses by the
	# queen value (3, Laws 107-109) — was 0 in the old math.
	_check("rules: classic board score keeps the queen bonus math",
		CarromRules.board_score(st6, 1) == 3)

func _test_physics_setup() -> void:
	var dp1 := CarromPhysics.setup_pieces_discpool(2)
	_check("physics: discpool 1v1 has 8 coins + striker, no queen",
		dp1.size() == 9 and _count_kind(dp1, "queen") == 0
			and _count_kind(dp1, "white") == 4 and _count_kind(dp1, "black") == 4
			and _count_kind(dp1, "striker") == 1,
		"size=%d white=%d black=%d" % [dp1.size(), _count_kind(dp1, "white"), _count_kind(dp1, "black")])
	var dp2 := CarromPhysics.setup_pieces_discpool(4)
	_check("physics: discpool 2v2 has 18 coins + striker, no queen",
		dp2.size() == 19 and _count_kind(dp2, "queen") == 0
			and _count_kind(dp2, "white") == 9 and _count_kind(dp2, "black") == 9,
		"size=%d" % dp2.size())
	var cl := CarromPhysics.setup_pieces()
	_check("physics: classic setup unchanged (queen + 18 coins + striker)",
		cl.size() == 20 and _count_kind(cl, "queen") == 1
			and _count_kind(cl, "white") == 9 and _count_kind(cl, "black") == 9,
		"size=%d" % cl.size())

func _test_match_boards() -> void:
	var ms := await _make_board("solo", 0, 0, 0, "discpool")
	_check("match: solo discpool board has 9 pieces, no queen",
		ms.pieces.size() == 9 and _count_kind(ms.pieces, "queen") == 0,
		"size=%d" % ms.pieces.size())
	_check("match: solo discpool rules carry the mode",
		String(ms.rules_state.get("game_mode", "")) == "discpool")
	_check("match: solo discpool hint teaches the rule, no queen",
		ms._mode_hint_label != null and ms._mode_hint_label.text == "Pot all your pucks to win",
		ms._mode_hint_label.text if ms._mode_hint_label != null else "no hint label")
	_check("match: discpool winner-mode label names Disc Pool",
		ms._mode_label_text().contains("Disc Pool"),
		ms._mode_label_text())
	_check("match: discpool board is a bot match (solo mode kept)",
		ms.mode == "solo" and ms._is_local_ai_mode())
	ms.queue_free()
	await _frames(2)
	var mc := await _make_board("solo", 0, 0, 0, "classic")
	_check("match: classic solo board unchanged (20 pieces, queen)",
		mc.pieces.size() == 20 and _count_kind(mc.pieces, "queen") == 1,
		"size=%d" % mc.pieces.size())
	_check("match: classic hint still teaches the queen rule",
		mc._mode_hint_label != null and mc._mode_hint_label.text.contains("queen"),
		mc._mode_hint_label.text if mc._mode_hint_label != null else "no hint label")
	_check("match: classic winner-mode label names Classic",
		mc._mode_label_text().contains("Classic"),
		mc._mode_label_text())
	mc.queue_free()
	await _frames(2)
	# 4p Disc Pool: 19 pieces, 9-a-side rules.
	var m4 := await _make_board_4p("discpool")
	_check("match: 4p discpool board has 19 pieces, no queen",
		m4.pieces.size() == 19 and _count_kind(m4.pieces, "queen") == 0,
		"size=%d" % m4.pieces.size())
	_check("match: 4p discpool rules are 9-a-side",
		String(m4.rules_state.get("game_mode", "")) == "discpool"
			and CarromRules.pieces_per_side(m4.rules_state) == 9)
	_check("match: 4p discpool winner-mode label names Disc Pool + 4 Players",
		m4._mode_label_text().contains("Disc Pool") and m4._mode_label_text().contains("4 Players"),
		m4._mode_label_text())
	m4.queue_free()
	await _frames(2)

func _test_ai_discpool() -> void:
	# The AI plays Disc Pool: no queen to chase, no last-coin guard.
	var st := CarromRules.fresh_state(0, 2, "discpool")
	st["pocketed"] = [0, 3] # AI (seat 1, black) has 3 of 4 — one from winning.
	var pieces := CarromPhysics.setup_pieces_discpool(2)
	var shot: Dictionary = CarromAI.choose_shot(pieces, "black", 2, st, false, 1)
	_check("ai: discpool shot returns a legal shot (dir + power)",
		shot.has("dir") and shot.has("power") and (shot["dir"] as Vector2).length() > 0.9
			and float(shot["power"]) > 0.0 and float(shot["power"]) <= 1.0,
		str(shot))
	var st2 := CarromRules.fresh_state(0, 2, "discpool")
	var shot2: Dictionary = CarromAI.choose_shot(CarromPhysics.setup_pieces_discpool(2), "black", 0, st2, true, 1)
	_check("ai: discpool break shot is legal",
		shot2.has("dir") and float(shot2.get("power", 0.0)) > 0.0,
		str(shot2))

func _test_vs_labels() -> void:
	var vs := VsPairingScreen.new()
	vs.setup_search("Bm", 2, 2, 1, "discpool")
	add_child(vs)
	vs.debug_frozen = true
	await _frames(3)
	_check("vs: discpool 1v1 mode label reads DISC POOL — 1 VS 1",
		vs._mode_label != null and vs._mode_label.text == "DISC POOL — 1 VS 1",
		vs._mode_label.text if vs._mode_label != null else "no ModeLabel")
	_check("vs: discpool tip line teaches the rule",
		vs._tip_label != null and vs._tip_label.text == VsPairingScreen.DISCPOOL_TIP,
		vs._tip_label.text if vs._tip_label != null else "no TipLabel")
	_check("vs: discpool label never mentions the other mode's name",
		vs._mode_label != null and not vs._mode_label.text.contains("Carrom" + " Pool"))
	# show_found with a discpool payload keeps the label.
	vs.show_found({"mode": "2p", "game_mode": "discpool", "opponent": "Lakshmi",
		"opp_level": 3, "you_break": true, "opp_stake": 100, "your_seat": 0})
	_check("vs: show_found with a discpool payload keeps the Disc Pool label",
		vs._mode_label != null and vs._mode_label.text == "DISC POOL — 1 VS 1",
		vs._mode_label.text if vs._mode_label != null else "no ModeLabel")
	vs.queue_free()
	await _frames(2)
	var vs4 := VsPairingScreen.new()
	vs4.setup_search("Bm", 2, 4, 1, "discpool")
	add_child(vs4)
	vs4.debug_frozen = true
	await _frames(3)
	_check("vs: discpool 2v2 mode label reads DISC POOL — 2 VS 2",
		vs4._mode_label != null and vs4._mode_label.text == "DISC POOL — 2 VS 2",
		vs4._mode_label.text if vs4._mode_label != null else "no ModeLabel")
	vs4.queue_free()
	await _frames(2)
	var vc := VsPairingScreen.new()
	vc.setup_search("Bm", 2, 2, 1)
	add_child(vc)
	vc.debug_frozen = true
	await _frames(3)
	_check("vs: classic mode label is unchanged (1 VS 1)",
		vc._mode_label != null and vc._mode_label.text == "1 VS 1",
		vc._mode_label.text if vc._mode_label != null else "no ModeLabel")
	_check("vs: classic tip line is unchanged (queen tip still in rotation)",
		vc._tip_label != null and vc._tip_label.text == VsPairingScreen.VS_TIPS[0],
		vc._tip_label.text if vc._tip_label != null else "no TipLabel")
	vc.queue_free()
	await _frames(2)

func _test_lobby() -> void:
	var data := {"mode": "2p", "game_mode": "discpool", "opponent": "Lakshmi",
		"opp_level": 3, "you_break": true, "opp_stake": 100}
	var lobby := OnlineLobby.from_matched(data, "Bm", 2, 100)
	_check("lobby: from_matched carries discpool through",
		lobby.game_mode == "discpool")
	_check("lobby: discpool payload still builds a 2p lobby",
		lobby.mode == "2p" and lobby.expected == 2)
	var classic_data := {"mode": "2p", "opponent": "Lakshmi", "opp_level": 3,
		"you_break": true, "opp_stake": 100}
	var lobby2 := OnlineLobby.from_matched(classic_data, "Bm", 2, 100)
	_check("lobby: payload without a game mode defaults to classic",
		lobby2.game_mode == "classic")

func _test_home_tile() -> void:
	var home := HomeScreen.new()
	add_child(home)
	await _frames(3)
	_check("home: mode_flow maps discpool to the discpool flow",
		home.mode_flow("discpool") == "discpool")
	var tile := _find_button(home, "DISC POOL")
	_check("home: DISC POOL tile exists on the home screen", tile != null)
	if tile != null:
		_discpool_fired = false
		home.discpool_chosen.connect(func() -> void: _discpool_fired = true)
		tile.pressed.emit()
		await _frames(2)
		_check("home: tapping DISC POOL emits discpool_chosen", _discpool_fired)
	home.set_process(false)
	home.queue_free()
	await _frames(2)

func _test_stake_pot() -> void:
	# Stake/pot flow is unchanged in Disc Pool: the entry stake locks
	# and the pot pill shows the pooled pot, exactly like Classic.
	var coins_before := Save.coins
	var ms := await _make_board("online", 0, 100, 100, "discpool")
	_check("stake: discpool online locks the entry stake",
		ms.entry_paid and Save.coins == coins_before - 100,
		"entry_paid=%s coins=%d (was %d)" % [str(ms.entry_paid), Save.coins, coins_before])
	_check("stake: discpool pot pill shows the pooled pot ◉ 200",
		ms._pot_value_label != null and ms._pot_value_label.text == "◉ 200",
		ms._pot_value_label.text if ms._pot_value_label != null else "no pot label")
	var stake_l: Label = ms._opp_panel.get_node_or_null("OppBox/PotPill/PotRow/StakeLine")
	_check("stake: discpool stake line keeps the exact v8.4 text",
		stake_l != null and stake_l.text == "Your stake ◉ 100  •  Opponent stake ◉ 100",
		stake_l.text if stake_l != null else "no StakeLine")
	ms.queue_free()
	await _frames(2)
	Save.coins = coins_before
	Save.save()
