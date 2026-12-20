extends Node

## v10.1 match-layout test (user 2026-12-03): the bottom player panel
## is gone — the top bar already shows BOTH players, so the bottom
## panel was a duplicate. In its place: a small ad bar at the very
## bottom, with AIM ON + pause moved up into a slim control row
## above it. The colour line ("YOU ARE ● WHITE/BLACK") moves into
## the top bar. The slider strip is thicker (150 px, 44 px track).
## Run headless:
##   godot --headless --path . res://tests/match_layout_v101_test.tscn
## Exit 0 = all pass, 1 = any fail.

var _passed := 0
var _failed := 0
var _done := false
var _wait := 0.0
var _orig_name := ""
var _orig_coins := 0
var _orig_xp := 0
var _orig_aim_on := true

func _ready() -> void:
	_orig_name = String(Save.player_name)
	_orig_coins = int(Save.coins)
	_orig_xp = int(Save.xp)
	_orig_aim_on = bool(Save.aim_line_on)
	_run()

func _process(delta: float) -> void:
	if _done:
		return
	_wait += delta
	if _wait > 60.0:
		print("[MatchLayoutV101Test] TIMEOUT")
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

func _stable_rect(c: Control) -> Rect2:
	var prev := c.get_global_rect()
	for i in 8:
		await _frames(2)
		var cur := c.get_global_rect()
		if cur == prev:
			return cur
		prev = cur
	return prev

func _vp() -> Vector2:
	return Vector2(720, 1280)

func _inside(r: Rect2, bounds: Rect2, margin: float) -> bool:
	return r.position.x >= bounds.position.x + margin and r.position.y >= bounds.position.y + margin and r.end.x <= bounds.end.x - margin and r.end.y <= bounds.end.y - margin

## Every Label text in the tree (the duplicate "BMS (YOU)" line must
## be gone entirely, not just moved).
func _all_label_texts(n: Node, out: Array) -> void:
	if n is Label:
		out.append(String((n as Label).text))
	for c in n.get_children():
		_all_label_texts(c, out)

func _roster() -> Array:
	return [
		{"name": "Alice", "level": 5, "stake": 100, "seat": 0},
		{"name": "Bob", "level": 6, "stake": 100, "seat": 1},
		{"name": "Carol", "level": 5, "stake": 100, "seat": 2},
		{"name": "Dave", "level": 7, "stake": 100, "seat": 3},
	]

func _run() -> void:
	print("=== BMS Carrom v10.1 match-layout tests ===")
	get_window().size = Vector2i(720, 1280)
	await _frames(5)
	Save.player_name = "BMS"
	Save.coins = 1000
	Save.xp = 0
	Save.aim_line_on = true
	Save.save()
	var vp := Rect2(Vector2.ZERO, _vp())
	# ---- 2p solo bot match (the user's screenshot case) ----
	# The opponent breaks (p_breaker = 1) so the first-match
	# tutorial never arms in this suite — a random breaker would
	# make shot-firing checks a coin flip (the tutorial blocks
	# local shots while it is up; see _shoot).
	var m := MatchScreen.new()
	m.setup("solo", 0, 0, "Medium Bot", 2, null, 1)
	add_child(m)
	await _frames(5)
	# ---- L1: no bottom player panel exists any more ----
	_check("L1: no bottom player panel node", m.get("_my_panel") == null)
	_check("L1: no bottom-panel dots node", m.get("_my_dots") == null)
	_check("L1: no bottom-panel name/avatar nodes", m.get("_my_name_label") == null and m.get("_my_avatar_label") == null)
	var texts: Array = []
	_all_label_texts(m, texts)
	var dup := false
	for t in texts:
		if String(t).contains("(YOU)"):
			dup = true
	_check("L1: no '(YOU)' duplicate line anywhere on the screen", not dup, str(texts))
	# ---- L2: small ad bar where the panel was ----
	var ad = m.get("_ad_bar")
	_check("L2: ad bar exists", ad != null)
	if ad != null:
		var ad_r: Rect2 = await _stable_rect(ad)
		_check("L2: ad bar is named AdBar", String(ad.name) == "AdBar")
		_check("L2: ad bar sits at the very bottom (1206..1264)", ad.offset_top == -74.0 and ad.offset_bottom == -16.0, "t=%s b=%s" % [str(ad.offset_top), str(ad.offset_bottom)])
		_check("L2: ad bar is inside the viewport", _inside(ad_r, vp, 0.0), str(ad_r))
		# 58 px tall by construction (offsets -74/-16); the two
		# labels' content margins make the measured height 62 —
		# pin it as a small strip, not an exact pixel count.
		_check("L2: ad bar is a small strip (50-70 px tall)", ad_r.size.y >= 50.0 and ad_r.size.y <= 70.0, str(ad_r.size))
		_check("L2: ad bar never eats board input (IGNORE filter)", ad.mouse_filter == Control.MOUSE_FILTER_IGNORE)
		var ad_texts: Array = []
		_all_label_texts(ad, ad_texts)
		_check("L2: ad bar is labelled AD / Sponsored", ad_texts.has("AD") and ad_texts.has("Sponsored"), str(ad_texts))
	# ---- L3: AIM ON + pause moved up, above the ad bar ----
	var row: HBoxContainer = m.get("_control_row")
	_check("L3: control row exists", row != null)
	var tog: Button = m.get("_aim_toggle")
	_check("L3: AIM toggle exists", tog != null)
	var pause_btn: Button = null
	if row != null:
		pause_btn = row.get_node_or_null("PauseButton")
	_check("L3: pause button exists in the control row", pause_btn != null)
	if tog != null and pause_btn != null and ad != null:
		var tog_r: Rect2 = await _stable_rect(tog)
		var pause_r := pause_btn.get_global_rect()
		var ad_r2 := (ad as Control).get_global_rect()
		_check("L3: AIM ON fully visible + tappable", tog.visible and tog_r.size.x >= 44 and tog_r.size.y >= 44 and _inside(tog_r, vp, 4.0), str(tog_r))
		_check("L3: pause fully visible + tappable", pause_btn.visible and pause_r.size.x >= 44 and pause_r.size.y >= 44 and _inside(pause_r, vp, 4.0), str(pause_r))
		_check("L3: AIM ON sits left of pause", tog_r.end.x <= pause_r.position.x + 0.5, "tog=%s pause=%s" % [str(tog_r), str(pause_r)])
		_check("L3: AIM ON + pause sit ABOVE the ad bar", tog_r.end.y <= ad_r2.position.y + 0.5 and pause_r.end.y <= ad_r2.position.y + 0.5, "tog=%s pause=%s ad=%s" % [str(tog_r), str(pause_r), str(ad_r2)])
		_check("L3: control row sits below the power bar", row.offset_top >= m._power_bar.offset_bottom, "row=%d power=%d" % [row.offset_top, m._power_bar.offset_bottom])
	# ---- L4: top bar still shows both players + pot + colour line ----
	var opp_name: Label = m._opp_panel.get_node("OppBox/OppTop/OppName")
	var my_top_name: Label = m._my_top_name_label
	_check("L4: top bar shows the opponent name", opp_name != null and String(opp_name.text) == "Medium Bot", "" if opp_name == null else opp_name.text)
	_check("L4: top bar shows my name", my_top_name != null and String(my_top_name.text) == "BMS", "" if my_top_name == null else my_top_name.text)
	_check("L4: top bar shows both scores (0/9 coins · 0 pts)", String(m._opp_score_label.text) == "0/9 coins · 0 pts" and String(m._my_score_label.text) == "0/9 coins · 0 pts", "opp=%s mine=%s" % [m._opp_score_label.text, m._my_score_label.text])
	var col: Label = m._my_color_label
	_check("L4: colour line still exists", col != null)
	if col != null:
		_check("L4: colour line reads YOU ARE ● WHITE/BLACK", String(col.text).begins_with("YOU ARE ● "), col.text)
		var col_r := col.get_global_rect()
		var top_r := m._opp_panel.get_global_rect()
		_check("L4: colour line lives in the top bar (not the bottom half)", _inside(col_r, top_r, 0.0), "colour=%s top=%s" % [str(col_r), str(top_r)])
	# ---- L5: slider strip is thicker ----
	var slider = m.get("_striker_slider")
	_check("L5: slider exists", slider != null)
	if slider != null:
		# Dec 17 fix 4: at 720x1280 the free band between the real
		# board bottom (1010) and the power bar (1126) is 116 px, so
		# the touch strip squeezes to 104 — still a forgiving target,
		# and it no longer overlaps board or power bar. Tall phones
		# keep the full 150 (pinned in test_runner strip_layout).
		_check("L5: slider strip fills the free band (>= 100)", slider.offset_bottom - slider.offset_top >= 100.0, str(slider.offset_bottom - slider.offset_top))
		_check("L5: visible track is 44 px tall (was 26)", 2.0 * StrikerSlider.TRACK_HALF_H == 44.0, str(2.0 * StrikerSlider.TRACK_HALF_H))
		_check("L5: handle is 60 px across (was 44)", 2.0 * StrikerSlider.HANDLE_R == 60.0, str(2.0 * StrikerSlider.HANDLE_R))
		_check("L5: strip sits at y 1016..1120 (below board, above power)", slider.offset_top == 1016.0 and slider.offset_bottom == 1120.0, "t=%s b=%s" % [str(slider.offset_top), str(slider.offset_bottom)])
	# ---- L6: vertical order — no overlaps down the screen ----
	if slider != null and row != null and ad != null:
		_check("L6: slider bottom < power bar top", slider.offset_bottom < 1280.0 + m._power_bar.offset_top, "slider=%s power=%s" % [str(slider.offset_bottom), str(1280.0 + m._power_bar.offset_top)])
		_check("L6: power bar bottom < control row top", 1280.0 + m._power_bar.offset_bottom < 1280.0 + row.offset_top, "power=%s row=%s" % [str(1280.0 + m._power_bar.offset_bottom), str(1280.0 + row.offset_top)])
		_check("L6: control row bottom < ad bar top", 1280.0 + row.offset_bottom < 1280.0 + (ad as Control).offset_top, "row=%s ad=%s" % [str(1280.0 + row.offset_bottom), str(1280.0 + (ad as Control).offset_top)])
	var chat_b: Button = m._hud_root.get_node_or_null("ChatButton")
	var menu_b: Button = m._hud_root.get_node_or_null("MenuButton")
	if chat_b != null and menu_b != null and slider != null:
		_check("L6: corner buttons clear of the slider strip", chat_b.get_global_rect().end.y <= slider.offset_top and menu_b.get_global_rect().end.y <= slider.offset_top, "chat=%s menu=%s strip=%s" % [str(chat_b.get_global_rect().end), str(menu_b.get_global_rect().end), str(slider.offset_top)])
	# ---- L7: points line + mode hint live in the control row ----
	_check("L7: PointsLine is in the control row", m._points_label != null and m._points_label.get_parent() == row)
	_check("L7: ModeHint is in the control row", m._mode_hint_label != null and m._mode_hint_label.get_parent() == row)
	m.queue_free()
	await _frames(3)
	# ---- L8: staked tour match — the pot still shows in the top bar ----
	var m2 := MatchScreen.new()
	m2.setup("tour", 3, 0, "Arjun Mehta (BOT)", 12, null, 1, 50, 50, false)
	add_child(m2)
	await _frames(5)
	_check("L8: staked match has no bottom panel either", m2.get("_my_panel") == null)
	_check("L8: staked match has the ad bar + control row", m2.get("_ad_bar") != null and m2.get("_control_row") != null)
	var pot: Label = m2._pot_value_label
	_check("L8: pot pill still shows in the top bar (◉ 100)", pot != null and String(pot.text) == "◉ 100", "" if pot == null else pot.text)
	_check("L8: staked match colour line exists", m2._my_color_label != null and String(m2._my_color_label.text).begins_with("YOU ARE ● "))
	m2.queue_free()
	await _frames(3)
	# ---- L9: 4p — colour line exists in the top bar too ----
	var m4 := MatchScreen.new()
	m4.setup_4p(_roster(), 1, 3, null)
	add_child(m4)
	await _frames(5)
	_check("L9: 4p has no bottom panel", m4.get("_my_panel") == null)
	_check("L9: 4p has the ad bar + control row", m4.get("_ad_bar") != null and m4.get("_control_row") != null)
	_check("L9: 4p colour line exists in the top bar", m4._my_color_label != null and String(m4._my_color_label.text).begins_with("YOU ARE ● "), "" if m4._my_color_label == null else m4._my_color_label.text)
	if m4._my_color_label != null:
		_check("L9: 4p colour line sits in the top panel", m4._my_color_label.get_global_rect().position.y < 200.0, str(m4._my_color_label.get_global_rect()))
	m4.queue_free()
	await _frames(3)
	_finish()

func _finish() -> void:
	if _done:
		return
	Save.player_name = _orig_name
	Save.coins = _orig_coins
	Save.xp = _orig_xp
	Save.aim_line_on = _orig_aim_on
	Save.save()
	_done = true
	print("=== v10.1 match layout: %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
