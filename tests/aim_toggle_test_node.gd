extends Node

## Aim-line toggle test (2026-11-30, user request): a separate ON/OFF
## switch for the aim guide line on the play screen — bottom panel,
## right side, next to pause. Default ON, persisted per player; the
## switch only controls visibility and never grants or revokes the
## paid Aim-Assist extended guide.
## Run headless: godot --headless --path . res://tests/aim_toggle_test.tscn
## Exit 0 = all pass, 1 = any fail.

var _passed := 0
var _failed := 0
var _done := false
var _wait := 0.0

var _orig_guide: String = "full"
var _orig_line_on := true
var _orig_assist_until := 0

func _ready() -> void:
	Save.player_name = "Test Player"
	Save.coins = 10000
	_run()

func _process(delta: float) -> void:
	if _done:
		return
	_wait += delta
	if _wait > 30.0:
		print("[AimToggleTest] TIMEOUT")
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

func _fresh_save():
	return load("res://scripts/save_data.gd").new()

func _roster() -> Array:
	return [
		{"name": "Alice", "level": 5, "stake": 100, "seat": 0},
		{"name": "Bob", "level": 6, "stake": 100, "seat": 1},
		{"name": "Carol", "level": 5, "stake": 100, "seat": 2},
		{"name": "Dave", "level": 7, "stake": 100, "seat": 3},
	]

func _restore() -> void:
	Save.aim_guide = _orig_guide
	if Save.get("aim_line_on") != null:
		Save.aim_line_on = _orig_line_on
	Save.aim_assist_until = _orig_assist_until
	Save.save()

func _run() -> void:
	_orig_guide = String(Save.get("aim_guide"))
	_orig_line_on = bool(Save.get("aim_line_on")) if Save.get("aim_line_on") != null else true
	_orig_assist_until = int(Save.get("aim_assist_until"))
	# ---- T0: the switch exists in Save ----
	var has_switch := Save.get("aim_line_on") != null and Save.has_method("aim_guide_effective")
	_check("t0: Save has aim_line_on + aim_guide_effective", has_switch)
	if not has_switch:
		# Fail-before path: nothing else can run without the switch.
		_finish()
		return
	# Pure effective-mode checks on a fresh instance (no UI).
	var s = _fresh_save()
	s.aim_guide = "full"
	s.aim_line_on = true
	_check("t0: full + ON -> full", s.aim_guide_effective() == "full", s.aim_guide_effective())
	s.aim_line_on = false
	_check("t0: full + OFF -> off", s.aim_guide_effective() == "off", s.aim_guide_effective())
	s.aim_guide = "basic"
	s.aim_line_on = true
	_check("t0: basic + ON -> basic", s.aim_guide_effective() == "basic", s.aim_guide_effective())
	s.aim_line_on = false
	_check("t0: basic + OFF -> off", s.aim_guide_effective() == "off", s.aim_guide_effective())
	# ---- Real match screen, solo ----
	Save.aim_guide = "full"
	Save.aim_line_on = true
	Save.aim_assist_until = 0
	var m := MatchScreen.new()
	m.setup("solo", 0, 0, "Bot", 1, null)
	add_child(m)
	await _frames(2)
	var tog = m.get("_aim_toggle")
	_check("t1: toggle button exists on the match screen", tog != null)
	if tog == null:
		m.queue_free()
		_restore()
		_finish()
		return
	_check("t1: toggle starts ON with the line on", tog.button_pressed and String(tog.text) == "AIM ON", tog.text)
	_check("t1: board starts in full guide mode", m.board_view.aim_mode == "full", m.board_view.aim_mode)
	# ---- Placement: control row above the ad bar, right side, next to pause ----
	# (v10.1: the bottom panel is gone — the toggle moved up with
	# pause into the slim control row; the row sits below the power
	# bar, above the ad bar.)
	_check("t2: toggle lives in the control row (no bottom panel any more)", tog.get_parent() != null and String(tog.get_parent().name) == "ControlRow")
	var row: Node = tog.get_parent()
	_check("t2: toggle sits in the control row HBox", row is HBoxContainer)
	var last = row.get_child(row.get_child_count() - 1)
	_check("t2: toggle is right-side, pause button after it", tog.get_index() == row.get_child_count() - 2 and last is Button and String((last as Button).text) == "II", "idx=%d count=%d last=%s" % [tog.get_index(), row.get_child_count(), String((last as Button).text) if last is Button else "?"])
	_check("t2: control row sits below the power bar (no overlap)", (row as Control).offset_top >= m._power_bar.offset_bottom, "row_top=%d power_bottom=%d" % [(row as Control).offset_top, m._power_bar.offset_bottom])
	# ---- OFF hides the line ----
	tog.button_pressed = false
	_check("t3: OFF flips the saved choice", Save.aim_line_on == false)
	_check("t3: OFF hides the guide (aim_mode off)", m.board_view.aim_mode == "off", m.board_view.aim_mode)
	_check("t3: OFF relabels the switch", String(tog.text) == "AIM OFF", tog.text)
	# ---- ON restores it ----
	tog.button_pressed = true
	_check("t4: ON restores the saved choice", Save.aim_line_on == true)
	_check("t4: ON restores full guide mode", m.board_view.aim_mode == "full", m.board_view.aim_mode)
	_check("t4: ON relabels the switch", String(tog.text) == "AIM ON", tog.text)
	# ---- Persistence across restart (fresh Save instance) ----
	tog.button_pressed = false
	Save.save()
	var s2 = _fresh_save()
	s2.load_save()
	_check("t5: OFF survives a restart (fresh load)", s2.aim_line_on == false, str(s2.aim_line_on))
	tog.button_pressed = true
	Save.save()
	var s3 = _fresh_save()
	s3.load_save()
	_check("t5: ON survives a restart (fresh load)", s3.aim_line_on == true, str(s3.aim_line_on))
	# ---- Aim-Assist gating: the switch never grants or revokes it ----
	Save.grant_aim_assist(1.0)
	var until_before := Save.aim_assist_until
	_check("t6: assist is active for the test", Save.aim_assist_active())
	tog.button_pressed = false
	_check("t6: OFF hides even the extended assist guide", m.board_view.aim_mode == "off", m.board_view.aim_mode)
	_check("t6: OFF does not revoke the assist grant", Save.aim_assist_active() and Save.aim_assist_until == until_before, str(Save.aim_assist_until))
	_check("t6: OFF does not change the saved richness", Save.aim_guide == "full", Save.aim_guide)
	tog.button_pressed = true
	_check("t6: ON restores the extended guide entitlement", m.board_view.aim_mode == "full" and Save.aim_assist_active(), m.board_view.aim_mode)
	Save.aim_assist_until = 0
	# ---- Basic richness is preserved across the switch ----
	Save.aim_guide = "basic"
	m._on_aim_toggle(true)
	_check("t7: basic + ON -> basic (richness kept)", m.board_view.aim_mode == "basic", m.board_view.aim_mode)
	tog.button_pressed = false
	_check("t7: basic + OFF -> off", m.board_view.aim_mode == "off", m.board_view.aim_mode)
	# ---- 4p: same HUD, same switch ----
	var m4 := MatchScreen.new()
	m4.setup_4p(_roster(), 1, 0, null)
	add_child(m4)
	await _frames(2)
	var tog4 = m4.get("_aim_toggle")
	_check("t8: toggle exists on the 4p screen too", tog4 != null)
	if tog4 != null:
		_check("t8: 4p toggle starts in the saved state", tog4.button_pressed == Save.aim_line_on)
	m.queue_free()
	m4.queue_free()
	_restore()
	_finish()

func _finish() -> void:
	if _done:
		return
	_done = true
	print("=== %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
