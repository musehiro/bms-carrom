extends Node

## Premium win-screen test (v6): force online wins on a solo match and
## check the pot hold, the COLLECT button, the WATCH 2 ADS -> DOUBLE
## offer (full path through Main + the ad ladder), and the exit-credits
## path. v10 adds: Win 5 (tour stake 0 — earn offer, NEVER a bare ◉ 0),
## fireworks on every win screen, and the solo win has no duplicate
## PRACTICE WIN / CONTINUE button. Run headless:
##   godot --headless --path . res://tests/win_double_test.tscn
## Exit 0 = all pass, 1 = any fail.

var _passed := 0
var _failed := 0
var _main = null
var _done := false
var _wait := 0.0
var _ad_earned := 0

func _ready() -> void:
	Ads.rewarded_earned.connect(func(_reason: String, _sim: bool) -> void: _ad_earned += 1)
	# v7: registration is mandatory — seed a test account so Main
	# reaches the home screen instead of the auth screen.
	Save.account_gmail = "test.player@gmail.com"
	Save.account_id = "test-account-id"
	Save.account_verified = true
	Save.player_name = "Test Player"
	Save.pending_pot = 0 # a held pot from an earlier run must not leak in
	Save.save()
	var main_scene: PackedScene = load("res://scenes/main.tscn")
	_main = main_scene.instantiate()
	add_child(_main)
	_run()

func _process(delta: float) -> void:
	if _done:
		return
	_wait += delta
	if _wait > 90.0:
		print("[WinDoubleTest] TIMEOUT")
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

func _find_button_with_label(root: Node, text: String) -> Button:
	for n in root.get_children():
		if n is Button:
			if _find_label(n, text) != null:
				return n
		var found := _find_button_with_label(n, text)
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

## Like _find_label, but matches a label CONTAINING the text (the loss
## screen joins several lines into one label).
func _find_label_containing(root: Node, text: String) -> Label:
	for n in root.get_children():
		if n is Label and (n as Label).text.contains(text):
			return n
		var found := _find_label_containing(n, text)
		if found:
			return found
	return null

## Force an online win on a fresh solo match (stakes your/opp).
## lose_reason, when set, forces a FORFEIT win (the opponent lost on a
## rule) so the win screen's forfeit line can be checked.
func _force_online_win(your_stake: int, opp_stake: int, lose_reason: String = "") -> void:
	_main._start_solo(1)
	var waited := 0.0
	while waited < 9.0:
		await get_tree().create_timer(0.5).timeout
		waited += 0.5
		if _main._match != null and _main._match.phase == "place":
			break
	var m = _main._match
	if m == null:
		return
	Save.interstitial_counter = 0 # never auto-show an interstitial here
	m.mode = "online"
	m.your_stake = your_stake
	m.opp_stake = opp_stake
	# v8 gate: an online win screen needs at least one real shot
	# played — a no-shot "win" is the Dec 1 phantom win (it cancels
	# with a refund instead of showing a winner). Play one real
	# stroke first, so the forced win is a win of a match that really
	# started; the win-screen assertions below are unchanged.
	m._shoot(Vector2(0, -1), 0.6, true)
	m.phase = "place"
	m._resolve_shot()
	await _frames(2)
	m.rules_state["over"] = true
	m.rules_state["winner"] = 0
	m.rules_state["lose_reason"] = lose_reason
	m._show_result()
	await _frames(3)

## Main's loading screen fills over a 1.5 s minimum pace + 0.15 s hold
## before _show_home() — a fixed frame count is NOT enough in headless
## (frames run far faster than wall time), so poll on the wall clock.
## Baseline note: with only `await _frames(5)` this test died at the
## "home shown" check (0 passed, 1 failed) on pristine d362806.
func _wait_for_home() -> Control:
	var deadline := Time.get_ticks_msec() + 25000
	while _main._home == null and Time.get_ticks_msec() < deadline:
		await _frames(5)
	return _main._home

func _run() -> void:
	var home = await _wait_for_home()
	_check("home shown", home != null)
	if home == null:
		_finish()
		return
	# Reset the ad ladder for this run so the ladder math is
	# deterministic no matter how many times the suite ran today.
	var ad_count0 := Save.ad_count_today
	var ad_coins0 := Save.ad_coins_today
	var ad_date0 := Save.ad_date
	Save.ad_count_today = 0
	Save.ad_coins_today = 0
	Save.ad_date = Save.today_str()
	Save.save()
	var coins0 := Save.coins
	# --- Win 1: pot 200 held, then 2 double ads -> 400 + ladder ---
	await _force_online_win(100, 100)
	var m1 = _main._match
	_check("win1: match exists", m1 != null)
	if m1 == null:
		_finish()
		return
	_check("win1: pot held (not credited yet)", Save.coins == coins0 and m1._pot_pending == 200 and not m1._pot_credited)
	_check("win1: COLLECT shows ◉ 200 big", _find_label(_main, "◉ 200") != null)
	_check("win1: DOUBLE shows ◉ 400", _find_label(_main, "DOUBLE TO ◉ 400") != null)
	_check("win1: double button exists", m1._double_button != null)
	_check("win1: fireworks burst on the win screen", m1._fireworks != null and m1._fireworks.particle_count() > 0)
	var ladder1 := Save.ad_next_reward()
	_ad_earned = 0
	Ads.show_rewarded("double_win")
	await _wait_for_ads(1)
	_check("win1: first double ad earned", _ad_earned == 1 and m1._double_ads == 1)
	_check("win1: pot still held after 1 ad", not m1._pot_credited and m1._pot_pending == 200)
	var ladder2 := Save.ad_next_reward()
	Ads.show_rewarded("double_win")
	await _wait_for_ads(1)
	_check("win1: second double ad earned", _ad_earned == 2 and m1._double_ads == 2)
	var expected := coins0 + ladder1 + ladder2 + 400
	_check("win1: doubled pot + ladder credited", Save.coins == expected, "coins=%d expected=%d" % [Save.coins, expected])
	_check("win1: collect disabled after double", m1._collect_button != null and m1._collect_button.disabled)
	_check("win1: double button disabled after double", m1._double_button.disabled)
	# --- Win 2: COLLECT pays the base pot, double disabled ---
	var coins1 := Save.coins
	await _force_online_win(50, 50)
	var m2 = _main._match
	_check("win2: match exists", m2 != null)
	if m2 == null:
		_finish()
		return
	_check("win2: pot held (100)", m2._pot_pending == 100 and Save.coins == coins1)
	var collect_btn := _find_button_with_label(_main, "◉ 100")
	_check("win2: COLLECT button found", collect_btn != null)
	if collect_btn:
		collect_btn.pressed.emit()
		await _frames(2)
	_check("win2: COLLECT credits the base pot", Save.coins == coins1 + 100, "coins=%d expected=%d" % [Save.coins, coins1 + 100])
	_check("win2: double disabled after collect", m2._double_button == null or m2._double_button.disabled)
	# --- Win 3 (Dec 15 tap-to-claim): leaving without collecting holds
	# the pot for the Win page pedestal; claiming there credits it ---
	var coins2 := Save.coins
	await _force_online_win(50, 50)
	var m3 = _main._match
	_check("win3: match exists", m3 != null)
	if m3 == null:
		_finish()
		return
	var home_btn := _find_button(_main, "HOME")
	_check("win3: HOME button found", home_btn != null)
	if home_btn:
		home_btn.pressed.emit()
		await _frames(2)
	_check("win3: exit holds pot for Win-page claim (not yet paid)", Save.coins == coins2 and Save.pending_pot == 100, "coins=%d pending=%d" % [Save.coins, Save.pending_pot])
	_check("win3: Win page flow exists with claimable 100", is_instance_valid(_main._winlose_flow) and _main._winlose_flow.coins_claimable == 100)
	if is_instance_valid(_main._winlose_flow):
		_main._winlose_flow.claim_all_rewards()
	_check("win3: Win-page claim credits the base pot exactly once", Save.coins == coins2 + 100 and Save.pending_pot == 0, "coins=%d expected=%d" % [Save.coins, coins2 + 100])
	# --- Win 4 (v8 tour): a real World Tour match — stake locked at
	# start, pot held on the win, DOUBLE to 400 with 2 ads + ladder.
	var coins3 := Save.coins
	var tour0 := Save.tour_wins
	Save.interstitial_counter = 0
	_main._start_tour_board(WorldTour.BOTS[0], 100)
	await _wait_for_match()
	var m4 = _main._match
	_check("tour: match exists", m4 != null)
	if m4 == null:
		_finish()
		return
	_check("tour: stake locked at match start", Save.coins == coins3 - 100, "coins=%d expected=%d" % [Save.coins, coins3 - 100])
	_check("tour: mode is tour, opponent name only (Dec 18)", m4.mode == "tour" and not String(m4.opponent_name).contains("BOT"), m4.opponent_name)
	m4.rules_state["over"] = true
	m4.rules_state["winner"] = 0
	m4._show_result()
	await _frames(3)
	_check("tour: pot held (200)", m4._pot_pending == 200 and not m4._pot_credited and Save.coins == coins3 - 100)
	_check("tour: COLLECT shows ◉ 200", _find_label(_main, "◉ 200") != null)
	_check("tour: DOUBLE shows ◉ 400", _find_label(_main, "DOUBLE TO ◉ 400") != null)
	_check("tour: win screen names the bot", _find_label(_main, "World Tour — you beat Arjun Mehta") != null)
	_check("tour: no forfeit line on a clean win", _find_label_containing(_main, "pocketed their last coin") == null and _find_label_containing(_main, "pocketed your last coin") == null)
	_check("tour: tour_wins incremented", Save.tour_wins == tour0 + 1)
	var ladder3 := Save.ad_next_reward()
	_ad_earned = 0
	Ads.show_rewarded("double_win")
	await _wait_for_ads(1)
	_check("tour: first double ad earned", _ad_earned == 1 and m4._double_ads == 1)
	_check("tour: pot still held after 1 ad", not m4._pot_credited and m4._pot_pending == 200)
	var ladder4 := Save.ad_next_reward()
	Ads.show_rewarded("double_win")
	await _wait_for_ads(1)
	var expected4 := coins3 - 100 + ladder3 + ladder4 + 400
	_check("tour: doubled pot + ladder credited", Save.coins == expected4, "coins=%d expected=%d" % [Save.coins, expected4])
	_check("tour: collect disabled after double", m4._collect_button != null and m4._collect_button.disabled)
	# --- Loss (v8 tour): losing costs the stake; the loss screen names the bot.
	var coins4 := Save.coins
	var tour_wins_before := Save.tour_wins
	Save.interstitial_counter = 0
	_main._start_tour_board(WorldTour.BOTS[0], 100)
	await _wait_for_match()
	var m5 = _main._match
	_check("tour loss: match exists", m5 != null)
	if m5 == null:
		_finish()
		return
	_check("tour loss: stake locked at match start", Save.coins == coins4 - 100)
	m5.rules_state["over"] = true
	m5.rules_state["winner"] = 1
	m5._show_result()
	await _frames(3)
	_check("tour loss: stake stays lost (no refund)", Save.coins == coins4 - 100, "coins=%d expected=%d" % [Save.coins, coins4 - 100])
	_check("tour loss: title reads 'You Lost'", _find_label(_main, "You Lost") != null)
	_check("tour loss: loss screen names the bot", _find_label_containing(_main, "World Tour loss — Arjun Mehta wins your stake ◉ 100") != null)
	_check("tour loss: tour_wins unchanged", Save.tour_wins == tour_wins_before)
	# --- Forfeit win (win/lose fix): the bot pocketed his last coin
	# with the queen still on the board, so the player wins on the rule.
	# The win screen must SAY so (naming the bot) instead of looking
	# like a clean win — and the pot still pays out exactly as usual.
	var coinsF := Save.coins
	var tour_winsF := Save.tour_wins
	Save.interstitial_counter = 0
	_main._start_tour_board(WorldTour.BOTS[0], 100)
	await _wait_for_match()
	var mF = _main._match
	_check("forfeit: match exists", mF != null)
	if mF == null:
		_finish()
		return
	_check("forfeit: stake locked at match start", Save.coins == coinsF - 100)
	mF.rules_state["over"] = true
	mF.rules_state["winner"] = 0
	mF.rules_state["lose_reason"] = "last_coin_queen_on_board"
	mF._show_result()
	await _frames(3)
	_check("forfeit: WINNER banner still shown", _find_label(_main, "★ WINNER ★") != null)
	_check("forfeit: win screen names the forfeit", _find_label_containing(_main, "You win — Arjun Mehta pocketed their last coin with the queen still on the board.") != null)
	_check("forfeit: pot held (200) like any win", mF._pot_pending == 200 and not mF._pot_credited and Save.coins == coinsF - 100)
	_check("forfeit: tour_wins incremented", Save.tour_wins == tour_winsF + 1)
	var homeF := _find_button(_main, "HOME")
	_check("forfeit: HOME button found", homeF != null)
	if homeF:
		homeF.pressed.emit()
		await _frames(2)
	_check("forfeit: exit holds pot for Win-page claim", Save.coins == coinsF - 100 and Save.pending_pot == 200, "coins=%d pending=%d" % [Save.coins, Save.pending_pot])
	_check("forfeit: Win page flow claimable 200", is_instance_valid(_main._winlose_flow) and _main._winlose_flow.coins_claimable == 200,
		"valid=%s claimable=%s" % [str(is_instance_valid(_main._winlose_flow)), str(_main._winlose_flow.coins_claimable) if is_instance_valid(_main._winlose_flow) else "n/a"])
	if is_instance_valid(_main._winlose_flow):
		_main._winlose_flow.claim_all_rewards()
	_check("forfeit: Win-page claim credits the base pot", Save.coins == coinsF + 100, "coins=%d expected=%d" % [Save.coins, coinsF + 100])
	# --- Forfeit win, second reason: the bot pocketed the PLAYER's last
	# coin. Same honesty rule, other sentence.
	await _force_online_win(50, 50, "pocketed_opponent_last")
	var mF2 = _main._match
	_check("forfeit2: match exists", mF2 != null)
	if mF2 == null:
		_finish()
		return
	_check("forfeit2: win screen names the forfeit", _find_label_containing(_main, "You win — Medium Bot pocketed your last coin.") != null)
	_check("forfeit2: pot held (100)", mF2._pot_pending == 100 and not mF2._pot_credited)
	# Restore the held pot so later blocks start clean (same reason as
	# the F8 restore at the end: a held pot would be recovered as coins
	# by the next match's _ready).
	Save.pending_pot = 0
	# --- Win 5 (v10): tour stake 0 — NEVER a bare ◉ 0. The big button
	# is the earn path: WATCH 2 ADS -> EARN the next two ladder steps.
	var coins5z := Save.coins
	Save.interstitial_counter = 0
	_main._start_tour_board(WorldTour.BOTS[1], 0)
	await _wait_for_match()
	var m5z = _main._match
	_check("tour0: match exists", m5z != null)
	if m5z == null:
		_finish()
		return
	_check("tour0: stake 0 costs nothing", Save.coins == coins5z)
	m5z.rules_state["over"] = true
	m5z.rules_state["winner"] = 0
	m5z._show_result()
	await _frames(3)
	_check("tour0: earn mode (pot 0)", m5z._earn_mode and m5z._pot_pending == 0)
	_check("tour0: no bare ◉ 0 anywhere on the win screen", _find_label_containing(_main, "◉ 0") == null)
	var earn_sum := Save.ad_reward_at(Save.ad_count_today) + Save.ad_reward_at(Save.ad_count_today + 1)
	_check("tour0: WATCH 2 ADS offer shown", _find_label(_main, "WATCH 2 ADS") != null)
	_check("tour0: EARN shows the two ladder steps big", _find_label(_main, "EARN ◉ %d" % earn_sum) != null, "earn_sum=%d" % earn_sum)
	_check("tour0: earn button exists", m5z._double_button != null)
	_check("tour0: no COLLECT button on a 0 pot", m5z._collect_button == null)
	_check("tour0: fireworks burst on the win screen", m5z._fireworks != null and m5z._fireworks.particle_count() > 0)
	_ad_earned = 0
	if m5z._double_button != null:
		m5z._double_button.pressed.emit()
	await _wait_for_ads(1)
	_check("tour0: first earn ad watched", _ad_earned == 1 and m5z._double_ads == 1)
	_check("tour0: after ad 1 it asks for one more", _find_label(_main, "Ad 1 of 2 watched — one more to earn!") != null)
	if m5z._double_button != null:
		m5z._double_button.pressed.emit()
	await _wait_for_ads(1)
	_check("tour0: second earn ad watched", _ad_earned == 2 and m5z._double_ads == 2)
	_check("tour0: two ads earned the ladder sum", Save.coins == coins5z + earn_sum, "coins=%d expected=%d" % [Save.coins, coins5z + earn_sum])
	_check("tour0: EARNED label shows the real amount", _find_label(_main, "EARNED ◉ %d ✓" % earn_sum) != null)
	# --- Solo win (v8): zero coins without an ad; WATCH 1 AD earns the ladder.
	var coins5 := Save.coins
	var solo0 := Save.solo_wins
	Save.interstitial_counter = 0
	_main._start_solo(1)
	await _wait_for_match()
	var m6 = _main._match
	_check("solo: match exists", m6 != null)
	if m6 == null:
		_finish()
		return
	m6.rules_state["over"] = true
	m6.rules_state["winner"] = 0
	m6._show_result()
	await _frames(3)
	_check("solo: win pays zero coins without an ad", Save.coins == coins5, "coins=%d expected=%d" % [Save.coins, coins5])
	_check("solo: solo_wins incremented", Save.solo_wins == solo0 + 1)
	_check("solo: practice win note shown", _find_label(_main, "Practice win — no coins earned.") != null)
	_check("solo: no duplicate PRACTICE WIN continue button (v10)", _find_label(_main, "★ PRACTICE WIN ★") == null)
	_check("solo: no bare ◉ 0 anywhere on the win screen", _find_label_containing(_main, "◉ 0") == null)
	_check("solo: fireworks burst on the win screen", m6._fireworks != null and m6._fireworks.particle_count() > 0)
	var fw_shapes := {}
	for p in m6._fireworks._particles:
		fw_shapes[String((p as Dictionary).get("shape", "dot"))] = true
	_check("solo: fireworks mix dots, petals and confetti", fw_shapes.has("dot") and fw_shapes.has("petal") and fw_shapes.has("rect"), str(fw_shapes.keys()))
	var ladder5 := Save.ad_next_reward()
	_check("solo: WATCH 1 AD offer shown", _find_label(_main, "WATCH 1 AD") != null)
	_check("solo: EARN shows the ladder amount", _find_label(_main, "EARN ◉ %d" % ladder5) != null)
	_check("solo: earn button exists", m6._solo_earn_button != null)
	_ad_earned = 0
	if m6._solo_earn_button != null:
		m6._solo_earn_button.pressed.emit()
	await _wait_for_ads(1)
	_check("solo: ad earned the ladder amount", Save.coins == coins5 + ladder5, "coins=%d expected=%d" % [Save.coins, coins5 + ladder5])
	_check("solo: earn button disabled after the ad", m6._solo_earn_button != null and m6._solo_earn_button.disabled)
	# --- Win 6 (F8, main.gd half): a FAILED double ad must not count
	# toward the double and must not lose the pot. (The button
	# re-enable itself needs MatchScreen.on_double_ad_failed in
	# match.gd — assert that there once it lands.)
	var coins6 := Save.coins
	Save.interstitial_counter = 0
	await _force_online_win(50, 50)
	var m7 = _main._match
	_check("f8: match exists", m7 != null)
	if m7 == null:
		_finish()
		return
	_check("f8: pot held (100)", m7._pot_pending == 100)
	if m7._double_button != null:
		m7._double_button.pressed.emit()
		await _frames(2)
	_check("f8: double button disabled while the ad plays", m7._double_button != null and m7._double_button.disabled)
	_main._on_rewarded_failed("double_win")
	await _frames(2)
	_check("f8: failed double ad does not count as watched", m7._double_ads == 0)
	_check("f8: pot still held after the failed ad", not m7._pot_credited and m7._pot_pending == 100 and Save.coins == coins6)
	# Drain the f8 simulated ad before Win 7 captures its baseline:
	# show_rewarded() starts a 1.2 s headless timer that the
	# simulated failure does NOT cancel, so it still pays the ladder
	# ~1.2 s later (and pokes the match's double handler). If it
	# landed mid-Win-7 it would move the coin baseline between two
	# exact-coin checks (that is what failed this section on the
	# first run: +200 between the re-collect and exit checks).
	await get_tree().create_timer(1.5).timeout
	# --- Win 7 (v8.4 collect): online win 100/100 — pot held, COLLECT
	# credits exactly once, the balance line + coin pill show it, and
	# the collect-time cloud sync reports visibly. The f8 held pot is
	# cleared first so the "coins unchanged at the win screen" check
	# below is meaningful (no recovery credit in between).
	Save.pending_pot = 0
	var coins7 := Save.coins
	Save.interstitial_counter = 0
	await _force_online_win(100, 100)
	var m8 = _main._match
	_check("v84-collect: match exists", m8 != null)
	if m8 == null:
		_finish()
		return
	_check("v84-collect: at win screen coins unchanged, pot held 200", Save.coins == coins7 and m8._pot_pending == 200 and not m8._pot_credited and Save.pending_pot == 200, "coins=%d pot=%d pending_pot=%d" % [Save.coins, m8._pot_pending, Save.pending_pot])
	_check("v84-collect: named stake lines shown", _find_label(_main, "You put in ◉ 100 — Test Player") != null and _find_label(_main, "Medium Bot put in ◉ 100") != null)
	_check("v84-collect: pot total shown on the win screen", _find_label(_main, "Pot ◉ 200 — winner takes all") != null)
	var collect7 := _find_button_with_label(_main, "◉ 200")
	_check("v84-collect: COLLECT button found", collect7 != null)
	if collect7:
		collect7.pressed.emit()
		await _frames(2)
	_check("v84-collect: COLLECT credits the base pot once", Save.coins == coins7 + 200 and m8._pot_credited and m8._pot_pending == 0 and Save.pending_pot == 0, "coins=%d expected=%d" % [Save.coins, coins7 + 200])
	_check("v84-collect: balance line shows old → new", _find_label(_main, "Balance ◉ %d → ◉ %d ✓" % [coins7, coins7 + 200]) != null)
	_check("v84-collect: coin pill shows the new total", m8._opp_coins_label != null and m8._opp_coins_label.text == "◉ %d" % (coins7 + 200), str(m8._opp_coins_label.text) if m8._opp_coins_label != null else "no pill")
	# The collect-time sync runs async (fire-and-forget from the
	# button) — poll on WALL time for its terminal label. The live
	# backend is unreachable headless, so the attempt runs to the
	# HTTP layer's 15 s timeout (x2 with a 401 retry) before it can
	# report failure; a frame-count poll expires in under a second
	# headless and would always see "Saving to cloud…". The mock
	# suite proves the success path against the mock server.
	var sync_deadline := Time.get_ticks_msec() + 35000
	var sync_settled := false
	while Time.get_ticks_msec() < sync_deadline:
		await _frames(2)
		if m8._sync_label != null and m8._sync_label.text != "" and m8._sync_label.text != "Saving to cloud…":
			sync_settled = true
			break
	_check("v84-collect: cloud sync reports visibly (success or failure)", sync_settled and (m8._sync_label.text == "✓ Saved to cloud" or m8._sync_label.text.begins_with("Cloud sync failed")), str(m8._sync_label.text) if m8._sync_label != null else "no label")
	_check("v84-collect: sync never changes the local coins", Save.coins == coins7 + 200)
	# Double-tap + exit must never pay twice: exactly +200 total.
	if collect7:
		collect7.pressed.emit()
		await _frames(2)
	_check("v84-collect: double-tap pays nothing extra", Save.coins == coins7 + 200, "coins=%d" % Save.coins)
	m8._collect_pot_if_pending()
	_check("v84-collect: re-collect pays nothing extra", Save.coins == coins7 + 200)
	m8._exit_result_home()
	await _frames(2)
	_check("v84-collect: exit after collect pays nothing extra", Save.coins == coins7 + 200, "coins=%d" % Save.coins)
	# --- Win 8 (v8.4 kill recovery): a pot held when the app was
	# killed on the win screen is recovered exactly once at the next
	# match start — and never again after that.
	var coins8 := Save.coins
	Save.pending_pot = 200
	Save.save()
	_main._start_solo(1)
	await _wait_for_match()
	var m9 = _main._match
	_check("v84-recovery: match exists", m9 != null)
	if m9 != null:
		_check("v84-recovery: killed win screen recovers exactly 200 once", Save.coins == coins8 + 200 and Save.pending_pot == 0, "coins=%d expected=%d pending=%d" % [Save.coins, coins8 + 200, Save.pending_pot])
		_check("v84-recovery: recovery toast shown", _find_label_containing(_main, "Recovered ◉ 200") != null)
		_main._start_solo(1)
		await _wait_for_match()
		_check("v84-recovery: no second recovery on the next match", Save.coins == coins8 + 200, "coins=%d" % Save.coins)
	# --- Draw (v8.4 regression): a draw refunds the own stake
	# immediately — no hold, no collect step. (The 2-ads-pay-400-once
	# half is Win 1 above: doubled 400 + ladder, collect disabled.)
	var coinsD := Save.coins
	_main._start_solo(1)
	await _wait_for_match()
	var mD = _main._match
	_check("v84-draw: match exists", mD != null)
	if mD != null:
		mD.mode = "online"
		mD.your_stake = 100
		mD.opp_stake = 100
		mD._any_real_shot = true
		mD.rules_state["over"] = true
		mD.rules_state["winner"] = -1
		mD._show_result()
		await _frames(3)
		_check("v84-draw: own stake refunded immediately", Save.coins == coinsD + 100, "coins=%d expected=%d" % [Save.coins, coinsD + 100])
		_check("v84-draw: draw screen shown", _find_label(_main, "DRAW") != null)
	# Restore the sandbox save so later runs start clean.
	# F8 leaves a 100-coin pot held (Save.pending_pot); the next run's
	# match _ready would recover it as +100 coins, so clear it here.
	Save.pending_pot = 0
	Save.coins = coins0
	Save.ad_count_today = ad_count0
	Save.ad_coins_today = ad_coins0
	Save.ad_date = ad_date0
	Save.save()
	_finish()

## Wait until the current match exists and is in the "place" phase
## (up to 4 s — the AI may shoot first, the forced result still works).
func _wait_for_match() -> void:
	var waited := 0.0
	while waited < 4.0:
		await get_tree().create_timer(0.25).timeout
		waited += 0.25
		if _main._match != null and _main._match.phase == "place":
			return

func _wait_for_ads(count: int) -> void:
	var target := _ad_earned + count
	var waited := 0.0
	while _ad_earned < target and waited < 10.0:
		await get_tree().create_timer(0.2).timeout
		waited += 0.2

func _finish() -> void:
	_done = true
	print("=== win-double test: %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
