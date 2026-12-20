extends Node

## v9-match HUD + tooltips + slow-connection + tutorial + winner
## screen test (2026-12-03). Covers the v9-match workstream:
##   (1) POT PILL: centred gold pill "◉ N" + per-stake text on the
##       same line inside it (StakeLine lives in the pill at
##       OppBox/PotPill/PotRow/StakeLine with its exact v8.4 text —
##       a two-line pill overflowed the 126 px top panel).
##   (2) GLOWING CORNER BUTTONS: chat (bottom-left) + menu
##       (bottom-right) at the board's bottom corners, above the
##       bottom panel and clear of the slider strip + power bar;
##       chat opens quick chat, menu opens the pause menu.
##   (3) QUICK-CHAT: symbol grid + one-tap lines render speech
##       bubbles on the board near the sender (local + opponent side).
##   (4) QUEEN TOOLTIPS at the exact moment: pocketed uncovered,
##       cover pending, failed cover (local + opponent wording).
##   (5) MATCH-START TOOLTIP SEQUENCE: breaker announce, then
##       "You go first" (when I break), "Pot all your pucks…",
##       "Clock is ticking".
##   (6) SLOW-CONNECTION TOAST: online live matches only, >3 s of
##       relay silence; cleared when traffic resumes; never in bot
##       matches.
##   (7) GLOW RING COLOURS: gold on my side, green/teal on the
##       opponent's side (BoardView.striker_glow_color).
##   (8) FIRST-MATCH TUTORIAL: empty board + slider lesson, then
##       aiming; SKIP / "Got it" dismisses it for good.
##   (9) WINNER SCREEN: stage badge (shield + stage name), gold
##       "Winner" over the winner's avatar (chat-bubble badge),
##       green add-friend badge on the opponent's avatar, mode label
##       at the bottom; Save.best_win_streak / total_match_winnings.
## Run: godot --headless --path . res://tests/v9_match_test.tscn
## Exit 0 = all pass, 1 = any fail.

var _passed := 0
var _failed := 0
var _done := false
var _wait := 0.0
var _save0 := {}

func _ready() -> void:
	get_tree().root.size = Vector2i(720, 1280) # portrait phone, not headless 1280x720
	# The menu test pauses the tree — this node must keep processing
	# (and its 120 s timeout must keep firing) while paused.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_save0 = _snapshot_save()
	Save.player_name = "Test Player"
	Save.save()
	_run()

func _process(delta: float) -> void:
	if _done:
		return
	_wait += delta
	if _wait > 120.0:
		print("[V9MatchTest] TIMEOUT")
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
	print("=== v9_match: %d passed, %d failed ===" % [_passed, _failed])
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

func _make_board(p_mode: String, breaker: int, your_stake: int = 0, opp_stake: int = 0, net: NetClient = null) -> MatchScreen:
	var ms := MatchScreen.new()
	ms.setup(p_mode, 1, Stakes.band_for_stake(your_stake), "Ben", 5, net, breaker, your_stake, opp_stake)
	add_child(ms)
	ms.set_process(false)
	ms.set_physics_process(false)
	await _frames(3)
	return ms

func _find_label_containing(root: Node, text: String) -> Label:
	for n in root.get_children():
		if n is Label and (n as Label).text.contains(text):
			return n
		var found := _find_label_containing(n, text)
		if found != null:
			return found
	return null

func _find_button(root: Node, text: String) -> Button:
	for n in root.get_children():
		if n is Button and (n as Button).text == text:
			return n
		var found := _find_button(n, text)
		if found != null:
			return found
	return null

## Color has no distance_to in Godot 4.3 — Euclidean RGB distance.
func _color_dist(a: Color, b: Color) -> float:
	return sqrt((a.r - b.r) * (a.r - b.r) + (a.g - b.g) * (a.g - b.g) + (a.b - b.b) * (a.b - b.b))

func _count_buttons_with_text(root: Node, texts: Array) -> int:
	var n := 0
	for ch in root.get_children():
		if ch is Button and texts.has((ch as Button).text):
			n += 1
		n += _count_buttons_with_text(ch, texts)
	return n

# ---------------------------------------------------------------- run

func _run() -> void:
	await _test_pot_pill()
	await _test_corner_buttons_and_chat()
	await _test_queen_tooltips()
	await _test_slow_connection()
	await _test_glow_colours()
	await _test_tutorial()
	await _test_winner_screen()
	_finish()

func _test_pot_pill() -> void:
	var ms := await _make_board("online", 0, 100, 100)
	var pill: PanelContainer = ms._opp_panel.get_node_or_null("OppBox/PotPill")
	_check("v9 pot pill exists", pill != null)
	if pill != null:
		_check("v9 pot pill visible", pill.visible)
		var r := pill.get_global_rect()
		# Headless runs at a 1280-wide viewport, so "inside the
		# viewport" is checked against the DESIGN width instead:
		# the pill must fit 720 px and sit centred in its panel.
		var panel_r := ms._opp_panel.get_global_rect()
		_check("v9 pot pill fits the 720 design width, centred in the panel",
			r.size.x <= 680.0 and absf(r.get_center().x - panel_r.get_center().x) < 5.0,
			"rect=%s panel=%s" % [str(r), str(panel_r)])
	_check("v9 pot pill value ◉ 200",
		ms._pot_value_label != null and ms._pot_value_label.text == "◉ 200",
		ms._pot_value_label.text if ms._pot_value_label != null else "no label")
	var stake_l: Label = ms._opp_panel.get_node_or_null("OppBox/PotPill/PotRow/StakeLine")
	_check("v9 stake line keeps exact text inside the pill",
		stake_l != null and stake_l.text == "Your stake ◉ 100  •  Opponent stake ◉ 100",
		stake_l.text if stake_l != null else "no StakeLine")
	# Start-toast sequence on the same board (I break): the breaker
	# announce shows now, the three toasts wait in the queue.
	var q: Array = ms._toast_queue.duplicate()
	_check("v9 start toasts queued in order",
		q.size() == 3 and String(q[0]["text"]) == "You go first, it's your turn"
			and String(q[1]["text"]) == "Pot all your pucks to win the match"
			and String(q[2]["text"]) == "Clock is ticking",
		str(q))
	ms.queue_free()
	await _frames(2)
	# Opponent breaks: no "You go first", the other two still queue.
	var ms2 := await _make_board("online", 1, 100, 100)
	var q2: Array = ms2._toast_queue.duplicate()
	_check("v9 start toasts skip 'you go first' when opponent breaks",
		q2.size() == 2 and String(q2[0]["text"]) == "Pot all your pucks to win the match"
			and String(q2[1]["text"]) == "Clock is ticking",
		str(q2))
	ms2.queue_free()
	await _frames(2)
	# Friendly 0-stake: no pill, no stake line (v10 clean-UI rule).
	var ms3 := await _make_board("online", 0, 0, 0)
	var pill3: PanelContainer = ms3._opp_panel.get_node_or_null("OppBox/PotPill")
	_check("v9 friendly match hides the pot pill",
		pill3 == null or not pill3.visible)
	_check("v9 friendly match has no visible stake line",
		pill3 == null or not pill3.visible)
	ms3.queue_free()
	await _frames(2)

func _test_corner_buttons_and_chat() -> void:
	var ms := await _make_board("online", 0, 100, 100)
	var chat_b: Button = ms._hud_root.get_node_or_null("ChatButton")
	var menu_b: Button = ms._hud_root.get_node_or_null("MenuButton")
	_check("v9 chat corner button exists", chat_b != null)
	_check("v9 menu corner button exists", menu_b != null)
	if chat_b != null and menu_b != null:
		var cr := chat_b.get_global_rect()
		var mr := menu_b.get_global_rect()
		_check("v9 chat button bottom-left at board corner",
			cr.position.x < 100.0 and cr.position.y >= 940.0 and cr.position.y <= 990.0,
			"rect=%s" % str(cr))
		_check("v9 menu button bottom-right at board corner",
			mr.position.x > 620.0 and mr.position.x < 720.0 and mr.position.y >= 940.0 and mr.position.y <= 990.0,
			"rect=%s" % str(mr))
		# Dec 17 fix 4: strip top is 1016 at 720x1280 (below the
		# real board bottom 1010); corner buttons end at 1014.
		_check("v9 corner buttons clear of slider strip + power bar",
			cr.end.y <= ms._striker_slider.offset_top and mr.end.y <= ms._striker_slider.offset_top,
			"chat end=%s menu end=%s" % [str(cr.end), str(mr.end)])
		_check("v9 corner buttons stay exactly 48x48 (glyph must not inflate them)",
			cr.size == Vector2(48, 48) and mr.size == Vector2(48, 48),
			"chat=%s menu=%s" % [str(cr.size), str(mr.size)])
		# The chat glyph is a DRAWN bubble, not a text glyph: the 💬
		# emoji renders as tofu boxes (no emoji font in the project).
		_check("v9 chat button carries a drawn bubble icon, not a text glyph",
			chat_b.get_child_count() >= 1 and not (chat_b.get_child(0) is Label))
		# Chat opens the quick-chat panel (toggle on, toggle off).
		chat_b.pressed.emit()
		_check("v9 chat button opens quick chat",
			ms._quick_chat != null and ms._quick_chat.is_open,
			"quick_chat=%s" % str(ms._quick_chat))
		await _frames(20)
		_check("v9 quick chat slides in from the left",
			ms._quick_chat != null and ms._quick_chat.visible and ms._quick_chat.position.x > 0.0,
			"x=%s" % (str(ms._quick_chat.position.x) if ms._quick_chat != null else "?"))
		_check("v9 quick chat has 6 one-tap lines",
			_count_buttons_with_text(ms._quick_chat, QuickChat.LINES) == 6)
		_check("v9 quick chat has 8 reaction symbols",
			_count_buttons_with_text(ms._quick_chat, QuickChat.EMOJIS) == 8)
		# One-tap line renders a speech bubble near the sender.
		var line_b := _find_button(ms._quick_chat, "Well played!")
		_check("v9 quick chat line button found", line_b != null)
		if line_b != null:
			line_b.pressed.emit()
			await _frames(3)
			var bubble := _find_label_containing(ms._hud_root, "Well played!")
			_check("v9 quick chat line renders a bubble",
				bubble != null and bubble.get_parent() != ms._quick_chat)
			if bubble != null:
				var br := (bubble.get_parent() as Control).get_global_rect()
				_check("v9 local bubble sits near my (bottom) side",
					br.position.y >= 650.0 and br.position.y <= 750.0,
					"rect=%s" % str(br))
		# Opponent side renders near the top baseline.
		var opp_bubble: Control = QuickChat.show_bubble(ms._hud_root, "Great shot!", "opponent")
		_check("v9 opponent bubble renders near the top side",
			opp_bubble != null and opp_bubble.position.y >= 400.0 and opp_bubble.position.y <= 500.0,
			"y=%s" % (str(opp_bubble.position.y) if opp_bubble != null else "?"))
		# Menu opens the pause menu; RESUME closes it again. No await
		# while paused — process_frame may not fire for a pausable
		# waiter, so press RESUME synchronously.
		menu_b.pressed.emit()
		_check("v9 menu button opens the pause menu", get_tree().paused)
		var resume_b := _find_button(ms._hud, "RESUME")
		_check("v9 pause menu has RESUME", resume_b != null)
		if resume_b != null:
			resume_b.pressed.emit()
		await _frames(3)
		_check("v9 pause menu resumes", not get_tree().paused)
	ms.queue_free()
	await _frames(2)

func _test_queen_tooltips() -> void:
	var ms := await _make_board("solo", 0)
	ms._msg_timer = 0.0
	ms._toast_queue.clear()
	ms._apply_events([{"type": "queen_pocketed", "player": 0}], 0)
	_check("v9 queen pocketed (mine) tooltip",
		ms._msg_label.text == "Pot the Red then cover it with another puck",
		ms._msg_label.text)
	_check("v9 cover-pending reminder queued",
		ms._toast_queue.size() == 1 and String(ms._toast_queue[0]["text"]) == "Pot one more puck to cover the Red",
		str(ms._toast_queue))
	ms._msg_timer = 0.0
	ms._apply_events([{"type": "queen_returned", "player": 0}], 0)
	_check("v9 failed cover (mine) tooltip",
		ms._msg_label.text == "You were unable to cover Red",
		ms._msg_label.text)
	ms._msg_timer = 0.0
	ms._apply_events([{"type": "queen_pocketed", "player": 1}], 1)
	_check("v9 queen pocketed (opponent) tooltip",
		ms._msg_label.text == "Opponent pocketed the Red — they must cover it with another puck",
		ms._msg_label.text)
	ms._msg_timer = 0.0
	ms._apply_events([{"type": "queen_returned", "player": 1}], 1)
	_check("v9 failed cover (opponent) tooltip",
		ms._msg_label.text == "Ben could not cover the Red",
		ms._msg_label.text)
	ms.queue_free()
	await _frames(2)

func _test_slow_connection() -> void:
	var net := NetClient.new()
	var ms := await _make_board("online", 1, 0, 0, net)
	ms._msg_timer = 0.0
	ms._msg_pill.visible = false
	ms._toast_queue.clear()
	# Fabricate a 5 s-old stamp: the engine clock must be past 6 s
	# first, or now-5000 is negative and the detector (correctly)
	# treats it as "never stamped".
	while Time.get_ticks_msec() < 6000:
		await _frames(10)
	ms._last_relay_rx_msec = Time.get_ticks_msec() - 5000
	ms._tick_slow_connection()
	_check("v9 slow-connection toast after 3 s relay silence (online)",
		ms._msg_label.text == "Slow Connection, please wait." and ms._slow_toast_shown,
		ms._msg_label.text)
	ms._note_relay_activity()
	_check("v9 slow-connection toast clears when traffic resumes",
		not ms._slow_toast_shown and not ms._msg_pill.visible)
	# Fresh traffic: no toast.
	ms._last_relay_rx_msec = Time.get_ticks_msec()
	ms._tick_slow_connection()
	_check("v9 no slow-connection toast with fresh traffic",
		not ms._slow_toast_shown)
	ms.queue_free()
	await _frames(2)
	# Bot matches never show it, however stale the clock.
	var solo := await _make_board("solo", 0)
	solo._msg_timer = 0.0
	solo._msg_pill.visible = false
	solo._last_relay_rx_msec = Time.get_ticks_msec() - 60000
	solo._tick_slow_connection()
	_check("v9 no slow-connection toast in bot matches",
		not solo._slow_toast_shown and solo._msg_label.text != "Slow Connection, please wait.")
	solo.queue_free()
	await _frames(2)

func _test_glow_colours() -> void:
	var gold := BoardView.striker_glow_color(true)
	var teal := BoardView.striker_glow_color(false)
	_check("v9 glow ring is gold on my side",
		gold == Color(1.0, 0.78, 0.20), str(gold))
	_check("v9 glow ring is green/teal on the opponent side",
		teal == Color(0.20, 0.85, 0.60), str(teal))
	_check("v9 glow colours clearly differ",
		_color_dist(gold, teal) > 0.5, "dist=%.2f" % _color_dist(gold, teal))
	var ms := await _make_board("solo", 0)
	_check("v9 board marks my turn for the gold ring",
		ms.board_view.your_turn == true)
	ms.queue_free()
	await _frames(2)

func _test_tutorial() -> void:
	Save.matches_played = 0
	Save.tutorial_seen = false
	Save.save()
	var ms := await _make_board("solo", 0)
	_check("v9 tutorial starts on the first bot match",
		ms._tutorial_active and ms._tutorial_step == 1)
	_check("v9 tutorial panel visible with slider lesson",
		ms._tutorial_panel != null and ms._tutorial_panel.visible
			and ms._tutorial_text.text.contains("Drag the slider"),
		ms._tutorial_text.text if ms._tutorial_text != null else "no text")
	_check("v9 tutorial board is empty (coins hidden)",
		ms.board_view.hide_coins)
	_check("v9 tutorial shows 'Drag to position' under the board",
		ms._tutorial_sub != null and ms._tutorial_sub.visible
			and ms._tutorial_sub.text == "Drag to position")
	ms._process(0.5)
	_check("v9 tutorial finger demo animates on the slider",
		ms._tutorial_finger != null and ms._tutorial_finger.visible
			and ms._tutorial_finger.position.y >= 950.0 and ms._tutorial_finger.position.y <= 1020.0,
		"finger=%s" % (str(ms._tutorial_finger.position) if ms._tutorial_finger != null else "?"))
	# Dragging the slider advances to the aiming lesson.
	ms._on_slider_value(0.7)
	_check("v9 tutorial advances to aiming on slider drag",
		ms._tutorial_step == 2 and not ms.board_view.hide_coins
			and ms._tutorial_text.text.contains("pull back to aim"),
		"step=%d text=%s" % [ms._tutorial_step, ms._tutorial_text.text])
	_check("v9 tutorial hides 'Drag to position' on step 2",
		ms._tutorial_sub != null and not ms._tutorial_sub.visible)
	# "Got it" dismisses it for good.
	var gotit := _find_button(ms._tutorial_panel, "GOT IT ✓")
	_check("v9 tutorial has GOT IT", gotit != null)
	if gotit != null:
		gotit.pressed.emit()
		await _frames(2)
	_check("v9 tutorial dismissed for good",
		not ms._tutorial_active and Save.tutorial_seen)
	ms.queue_free()
	await _frames(2)
	# Never shows again once dismissed.
	var ms2 := await _make_board("solo", 0)
	_check("v9 tutorial does not repeat after dismiss",
		not ms2._tutorial_active)
	ms2.queue_free()
	await _frames(2)

func _test_winner_screen() -> void:
	Save.interstitial_counter = 1
	Save.win_streak = 2
	Save.best_win_streak = 2
	Save.total_match_winnings = 50
	Save.save()
	var ms := await _make_board("tour", 0, 100, 100)
	ms.rules_state["winner"] = 0
	ms._any_real_shot = true
	ms._show_result()
	_check("v9 win updates best streak",
		Save.win_streak == 3 and Save.best_win_streak == 3,
		"streak=%d best=%d" % [Save.win_streak, Save.best_win_streak])
	_check("v9 win adds my share to total winnings",
		Save.total_match_winnings == 250,
		"total=%d" % Save.total_match_winnings)
	# Dec 15/16: his Win picture flow replaced the shield-badge
	# winner screen; mode/XP honesty lives in last_result_info
	# (fix 3: World Tour XP +0, online matches only).
	_check("v9 winner result info names World Tour mode",
		ms.last_result_info.contains("Mode: World Tour"), ms.last_result_info)
	_check("v9 winner result info shows XP +0 for World Tour",
		ms.last_result_info.contains("XP +0"), ms.last_result_info)
	ms.queue_free()
	await _frames(2)
	# A loss resets the streak but keeps the best.
	Save.win_streak = 5
	Save.best_win_streak = 5
	Save.total_match_winnings = 250
	Save.save()
	var ms2 := await _make_board("tour", 0, 100, 100)
	ms2.rules_state["winner"] = 1
	ms2._any_real_shot = true
	ms2._show_result()
	_check("v9 loss resets streak, keeps best + winnings",
		Save.win_streak == 0 and Save.best_win_streak == 5 and Save.total_match_winnings == 250,
		"streak=%d best=%d total=%d" % [Save.win_streak, Save.best_win_streak, Save.total_match_winnings])
	ms2.queue_free()
	await _frames(2)
