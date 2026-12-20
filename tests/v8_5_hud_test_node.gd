extends Node

## v8.5 HUD test — faults 3 + 4 (Dec 2 user screenshot, 720x1280):
##   F3: the bottom bar was CUT OFF at the right edge — the gold AIM
##       ON toggle and the blue pause button were half off-screen.
##       v10.1: the bottom player panel is GONE (it duplicated the
##       top bar) — AIM ON + pause moved up into the slim control
##       row above the small ad bar. F3 now pins THAT row: the
##       whole row (AIM ON + pause) must fit INSIDE the 720 px
##       viewport, and a long name must clip in the TOP bar.
##   F4: player panels + scores — on each phone the owner's panel is
##       on the LEFT and the other player on the RIGHT (Dec 17 user
##       reversed the old owner-right rule, screenshot 6415); under
##       EACH player their points/score number is visible to BOTH
##       players, updating live as pieces are pocketed, from the
##       SHARED rules state (synced), not local-only counts.
## Run headless:
##   godot --headless --path . res://tests/v8_5_hud_test.tscn
## Exit 0 = all pass, 1 = any fail.

var _passed := 0
var _failed := 0
var _done := false
var _wait := 0.0
var _orig_name := ""
var _orig_coins := 0
var _orig_xp := 0
var _orig_aim_on := true
var _orig_pending_stake := 0
var _orig_pending_pot := 0

func _ready() -> void:
	_orig_name = String(Save.player_name)
	_orig_coins = int(Save.coins)
	_orig_xp = int(Save.xp)
	_orig_aim_on = bool(Save.aim_line_on)
	# The staked setups below lock entry stakes (spend_coins saves
	# at once) and record them in pending_stake; restoring coins
	# alone would leave the stake behind for the NEXT launch to
	# refund a second time (recover_pending_stake at launch).
	_orig_pending_stake = int(Save.pending_stake)
	_orig_pending_pot = int(Save.pending_pot)
	_run()

func _process(delta: float) -> void:
	if _done:
		return
	_wait += delta
	if _wait > 120.0:
		print("[V85HudTest] TIMEOUT")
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

## Wait until a control's rect stops moving (containers settle over
## the first frames after add_child; a rect read too early is the
## pre-layout position).
func _stable_rect(c: Control) -> Rect2:
	var prev := c.get_global_rect()
	for i in 8:
		await _frames(2)
		var cur := c.get_global_rect()
		if cur == prev:
			return cur
		prev = cur
	return prev

## The design viewport the game is built for (project.godot).
func _vp() -> Vector2:
	return Vector2(720, 1280)

func _inside(r: Rect2, bounds: Rect2, margin: float) -> bool:
	return r.position.x >= bounds.position.x + margin and r.position.y >= bounds.position.y + margin and r.end.x <= bounds.end.x - margin and r.end.y <= bounds.end.y - margin

func _roster() -> Array:
	return [
		{"name": "Alice", "level": 5, "stake": 100, "seat": 0},
		{"name": "Bob", "level": 6, "stake": 100, "seat": 1},
		{"name": "Carol", "level": 5, "stake": 100, "seat": 2},
		{"name": "Dave", "level": 7, "stake": 100, "seat": 3},
	]

func _run() -> void:
	print("=== BMS Carrom v8.5 HUD tests ===")
	print("[V85] viewport size=", get_viewport().size, " visible=", get_viewport().get_visible_rect().size)
	# Headless runs in a 64x64 window, so the stretch expands the
	# layout viewport to 1280x1280 — force the 720x1280 design
	# viewport the game is built for before mounting anything.
	get_window().size = Vector2i(720, 1280)
	await _frames(5)
	print("[V85] after resize: viewport size=", get_viewport().size, " visible=", get_viewport().get_visible_rect().size)
	Save.aim_line_on = true
	Save.save()
	# ---- Screenshot case: buddhika2 (YOU) vs Arjun Mehta (BOT) Lv 12,
	# staked 50/50 — the exact match in the user's screenshot.
	Save.player_name = "buddhika2"
	Save.coins = 950
	Save.xp = 0
	Save.save()
	var m := MatchScreen.new()
	m.setup("tour", 3, 0, "Arjun Mehta (BOT)", 12, null, -1, 50, 50, false)
	add_child(m)
	await _frames(5)
	# ---- F3: v10.1 — NO bottom panel any more. AIM ON + pause live
	# in the slim control row above the small ad bar, and the whole
	# row (like the old bar) must fit INSIDE the 720 px viewport.
	var vp := Rect2(Vector2.ZERO, _vp())
	_check("f3: bottom player panel is gone (v10.1)", m.get("_my_panel") == null)
	var row: HBoxContainer = m.get("_control_row")
	_check("f3: control row exists above the ad bar", row != null)
	if row == null:
		m.queue_free()
		_finish()
		return
	var row_r: Rect2 = await _stable_rect(row)
	print("[V85] control-row rect=", row_r, " viewport=", vp, " offsets t/b=", row.offset_top, "/", row.offset_bottom)
	_check("f3: control row itself is inside the 720px viewport", _inside(row_r, vp, 0.0), str(row_r))
	_check("f3: control row sits above the ad bar", row_r.end.y <= m._ad_bar.get_global_rect().position.y, "row=%s ad=%s" % [str(row_r), str(m._ad_bar.get_global_rect())])
	# Every control in the row must be fully inside the viewport
	# (with margin to spare) — the screenshot fault was AIM ON +
	# pause hanging off the right edge.
	var row_controls: Array = []
	for c in row.get_children():
		row_controls.append(c)
	var all_inside := true
	var worst := ""
	for c in row_controls:
		var r := (c as Control).get_global_rect()
		if not _inside(r, vp, 4.0):
			all_inside = false
			worst = "%s rect=%s" % [String((c as Control).name), str(r)]
	_check("f3: every control-row control is inside the viewport (4px margin)", all_inside, worst)
	var tog: Button = m.get("_aim_toggle")
	var tog_r: Rect2 = await _stable_rect(tog)
	var pause_btn: Button = row.get_node("PauseButton")
	var pause_r := pause_btn.get_global_rect()
	_check("f3: AIM ON toggle is fully visible + tappable", tog.visible and tog_r.size.x >= 44 and tog_r.size.y >= 44 and _inside(tog_r, vp, 4.0), str(tog_r))
	_check("f3: pause button is fully visible + tappable", pause_btn.visible and pause_r.size.x >= 44 and pause_r.size.y >= 44 and _inside(pause_r, vp, 4.0), str(pause_r))
	_check("f3: AIM ON sits left of pause, both inside the row", tog_r.end.x <= pause_r.position.x + 0.5 and _inside(tog_r, row_r, 0.0) and _inside(pause_r, row_r, 0.0), "tog=%s pause=%s row=%s" % [str(tog_r), str(pause_r), str(row_r)])
	_check("f3: aim toggle is second-to-last, pause last (t2 contract)", tog.get_index() == row.get_child_count() - 2 and pause_btn.get_index() == row.get_child_count() - 1, "idx=%d count=%d" % [tog.get_index(), row.get_child_count()])
	var my_name: Label = m._my_top_name_label
	_check("f3: owner name lives in the top bar now (clips there)", my_name != null and my_name.get_global_rect().end.x <= m._opp_panel.get_global_rect().end.x - 8.0, "" if my_name == null else str(my_name.get_global_rect()))
	# ---- F4: panels — owner LEFT, opponent right (Dec 17); score under each name.
	var opp_name: Label = m._opp_panel.get_node("OppBox/OppTop/OppName")
	var my_top_name: Label = m._my_top_name_label
	var opp_r := opp_name.get_global_rect()
	var my_r := my_top_name.get_global_rect()
	print("[V85] opp name rect=", opp_r, " my-top name rect=", my_r)
	_check("f4: opponent name is on the RIGHT half", opp_r.get_center().x > 360.0, str(opp_r))
	_check("f4: owner name is on the LEFT half", my_r.get_center().x < 360.0, str(my_r))
	_check("f4: owner block starts left of the opponent block", my_r.position.x < opp_r.position.x, "opp.x=%f my.x=%f" % [opp_r.position.x, my_r.position.x])
	_check("f4: top bar shows the right names", String(opp_name.text).begins_with("Arjun Mehta") and String(my_top_name.text) == "buddhika2", "opp=%s mine=%s" % [opp_name.text, my_top_name.text])
	var opp_score: Label = m._opp_score_label
	var my_score: Label = m._my_score_label
	var opp_s_r := opp_score.get_global_rect()
	var my_s_r := my_score.get_global_rect()
	_check("f4: opponent score sits UNDER the opponent name", opp_s_r.position.y >= opp_r.end.y - 2.0 and opp_s_r.get_center().x > 360.0, "score=%s name=%s" % [str(opp_s_r), str(opp_r)])
	_check("f4: owner score sits UNDER the owner name", my_s_r.position.y >= my_r.end.y - 2.0 and my_s_r.get_center().x < 360.0, "score=%s name=%s" % [str(my_s_r), str(my_r)])
	_check("f4: both scores start at Points: 0", String(opp_score.text) == "0/9 coins · 0 pts" and String(my_score.text) == "0/9 coins · 0 pts", "opp=%s mine=%s" % [opp_score.text, my_score.text])
	# ---- F4: scores update live from the SHARED rules state.
	m.rules_state["pocketed"] = [3, 0]
	m._update_hud()
	_check("f4: my 3 pocketed coins read Points: 30", String(m._my_score_label.text) == "3/9 coins · 30 pts", m._my_score_label.text)
	_check("f4: opponent still Points: 0", String(m._opp_score_label.text) == "0/9 coins · 0 pts", m._opp_score_label.text)
	m.rules_state["pocketed"] = [3, 2]
	m._update_hud()
	_check("f4: opponent 2 pocketed coins read Points: 20", String(m._opp_score_label.text) == "2/9 coins · 20 pts", m._opp_score_label.text)
	m.rules_state["queen"] = "covered"
	m.rules_state["queen_owner"] = 0
	m._update_hud()
	_check("f4: my covered queen adds +25 (Points: 55)", String(m._my_score_label.text) == "3/9 coins · 55 pts", m._my_score_label.text)
	m.rules_state["queen_owner"] = 1
	m._update_hud()
	_check("f4: opponent covering the queen moves the +25 to them", String(m._my_score_label.text) == "3/9 coins · 30 pts" and String(m._opp_score_label.text) == "2/9 coins · 45 pts", "mine=%s opp=%s" % [m._my_score_label.text, m._opp_score_label.text])
	# Pure helper, no UI: same numbers straight from MatchPoints.
	var st := CarromRules.fresh_state(0, 2)
	st["pocketed"] = [3, 2]
	_check("f4: points_for_seat pure — seat 0 pockets 3 -> 30", MatchPoints.points_for_seat(st, 0) == 30, str(MatchPoints.points_for_seat(st, 0)))
	_check("f4: points_for_seat pure — seat 1 pockets 2 -> 20", MatchPoints.points_for_seat(st, 1) == 20, str(MatchPoints.points_for_seat(st, 1)))
	st["queen"] = "covered"
	st["queen_owner"] = 1
	_check("f4: points_for_seat pure — queen covered by seat 1 -> 45", MatchPoints.points_for_seat(st, 1) == 45, str(MatchPoints.points_for_seat(st, 1)))
	_check("f4: points_for_seat pure — seat 0 keeps 30", MatchPoints.points_for_seat(st, 0) == 30, str(MatchPoints.points_for_seat(st, 0)))
	var st4 := CarromRules.fresh_state(0, 4)
	st4["pocketed"] = [2, 1]
	st4["queen"] = "covered"
	st4["queen_owner"] = 2
	_check("f4: points_for_seat pure 4p — team 0 seats read 45", MatchPoints.points_for_seat(st4, 0) == 45 and MatchPoints.points_for_seat(st4, 2) == 45, "%d/%d" % [MatchPoints.points_for_seat(st4, 0), MatchPoints.points_for_seat(st4, 2)])
	_check("f4: points_for_seat pure 4p — team 1 seats read 10", MatchPoints.points_for_seat(st4, 1) == 10 and MatchPoints.points_for_seat(st4, 3) == 10, "%d/%d" % [MatchPoints.points_for_seat(st4, 1), MatchPoints.points_for_seat(st4, 3)])
	m.queue_free()
	await _frames(3)
	# ---- F3 stress: a LONG name must still fit (it clips; the
	# switch and pause never leave the viewport).
	Save.player_name = "Buddhika Manoj Sirimanna"
	Save.coins = 950
	Save.save()
	var m2 := MatchScreen.new()
	m2.setup("tour", 3, 0, "Arjun Mehta (BOT)", 12, null, -1, 50, 50, false)
	add_child(m2)
	await _frames(5)
	# ---- F3 stress: a LONG name must still fit — it clips in the
	# TOP bar now (the bottom panel is gone), and the control row
	# (AIM ON + pause) never leaves the viewport.
	var row2: HBoxContainer = m2.get("_control_row")
	var row2_r: Rect2 = await _stable_rect(row2)
	_check("f3: long-name control row inside the viewport", _inside(row2_r, vp, 0.0), str(row2_r))
	var long_ok := true
	var long_worst := ""
	for c in row2.get_children():
		var r := (c as Control).get_global_rect()
		if not _inside(r, vp, 4.0):
			long_ok = false
			long_worst = "%s rect=%s" % [String((c as Control).name), str(r)]
	_check("f3: long name — every control-row control still inside the viewport", long_ok, long_worst)
	var tog2: Button = m2.get("_aim_toggle")
	var pause2: Button = row2.get_node("PauseButton")
	_check("f3: long name — AIM ON + pause still fully visible", _inside(tog2.get_global_rect(), vp, 4.0) and _inside(pause2.get_global_rect(), vp, 4.0), "tog=%s pause=%s" % [str(tog2.get_global_rect()), str(pause2.get_global_rect())])
	_check("f3: long name — top-bar name text kept, rect clipped inside the top panel", String(m2._my_top_name_label.text) == "Buddhika Manoj Sirimanna" and m2._my_top_name_label.get_global_rect().end.x <= m2._opp_panel.get_global_rect().end.x - 8.0, str(m2._my_top_name_label.get_global_rect()))
	m2.queue_free()
	await _frames(3)
	# ---- F4 mirror: the OTHER phone — its owner (Arjun) is on the
	# LEFT and buddhika2 on the RIGHT, with the scores swapped.
	Save.player_name = "Arjun Mehta"
	Save.coins = 950
	Save.save()
	var m3 := MatchScreen.new()
	m3.setup("online", 0, 0, "buddhika2", 1, null, 1, 50, 50, false, true)
	add_child(m3)
	await _frames(5)
	m3.rules_state["pocketed"] = [2, 3]
	m3._hint_timer = 0.0
	m3._update_hud()
	await _frames(2)
	var opp3: Label = m3._opp_panel.get_node("OppBox/OppTop/OppName")
	var my3: Label = m3._my_top_name_label
	_check("f4 mirror: other phone shows buddhika2 on the RIGHT", String(opp3.text) == "buddhika2" and opp3.get_global_rect().get_center().x > 360.0, "opp=%s rect=%s" % [opp3.text, str(opp3.get_global_rect())])
	_check("f4 mirror: other phone shows its owner Arjun on the LEFT", String(my3.text) == "Arjun Mehta" and my3.get_global_rect().get_center().x < 360.0, "mine=%s rect=%s" % [my3.text, str(my3.get_global_rect())])
	_check("f4 mirror: other phone's owner score is Points: 20", String(m3._my_score_label.text) == "2/9 coins · 20 pts", m3._my_score_label.text)
	_check("f4 mirror: other phone sees buddhika2 at Points: 30", String(m3._opp_score_label.text) == "3/9 coins · 30 pts", m3._opp_score_label.text)
	_check("f4: online PointsLine contract kept (starts Points: 0, visible)", m3._points_label != null and m3._points_label.visible and String(m3._points_label.text) == "Points: 0", "" if m3._points_label == null else m3._points_label.text)
	m3.queue_free()
	await _frames(3)
	# ---- F4 4p: every listed player shows a team score in the row.
	var m4 := MatchScreen.new()
	m4.setup_4p(_roster(), 1, 3, null)
	add_child(m4)
	await _frames(5)
	m4.rules_state["pocketed"] = [2, 1]
	m4._update_hud()
	await _frames(2)
	# Dec 19 grid slots [me, partner, opp, opp]: local seat 1, so
	# seats 1, 3, 2, 0 — team 1 (10), team 1 (10), team 0 (20), team 0 (20).
	var cell_scores: Array = []
	for cell in m4._cells4:
		cell_scores.append((cell["score"] as Label).text)
	_check("f4 4p: my cell score is the team score (Points: 10)", cell_scores.size() == 4 and String(cell_scores[0]) == "Points: 10", str(cell_scores))
	_check("f4 4p: partner cell score is the team score (Points: 10)", cell_scores.size() == 4 and String(cell_scores[1]) == "Points: 10", str(cell_scores))
	_check("f4 4p: opponent cells show Points: 20", cell_scores.size() == 4 and String(cell_scores[2]) == "Points: 20" and String(cell_scores[3]) == "Points: 20", str(cell_scores))
	m4.queue_free()
	await _frames(3)
	_finish()

func _finish() -> void:
	Save.player_name = _orig_name
	Save.coins = _orig_coins
	Save.xp = _orig_xp
	Save.aim_line_on = _orig_aim_on
	Save.pending_stake = _orig_pending_stake
	Save.pending_pot = _orig_pending_pot
	Save.save()
	_done = true
	print("=== v8.5 HUD: %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
