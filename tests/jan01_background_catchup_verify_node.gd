extends Node
## Jan 1 (user): a match NEVER waits for one player. Pause menu
## must not freeze timer/bots; screen-off/background time is
## caught up on resume — absent seat times out and skips, bots
## keep playing, a long absence finds a finished match.
## xvfb-run godot --resolution 720x1640 --path . \
##   res://tests/jan01_background_catchup_verify.tscn
var _pass := 0
var _fail := 0

func _check(nm: String, ok: bool, detail: String = "") -> void:
	if ok:
		_pass += 1
		print("PASS: ", nm)
	else:
		_fail += 1
		print("FAIL: ", nm, " ", detail)

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame

func _players() -> Array:
	var out: Array = []
	for i in range(4):
		out.append({"name": "P%d" % i, "level": 5, "stake": 0,
			"is_matchmaking_bot": i != 0, "difficulty": 2,
			"disc_tier": 0, "world_rank": 0})
	return out

func _make_4p() -> MatchScreen:
	var m := MatchScreen.new()
	m.setup_4p(_players(), 0, 0, null, false, "classic", true)
	add_child(m)
	return m

func _ready() -> void:
	var snap := {}
	for k in ["player_name", "coins", "tutorial_seen",
			"equipped_striker", "equipped_board", "equipped_puck"]:
		snap[k] = Save.get(k)
	Save.player_name = "Buddhika"
	Save.coins = 125000
	Save.tutorial_seen = true
	Save.equipped_striker = "striker01"
	Save.equipped_board = "board01"
	Save.equipped_puck = "puckset01"

	# 1) Pause menu does not freeze the match clock.
	var m := _make_4p()
	await _frames(20)
	m.phase = "place"
	m.rules_state["turn"] = m.local_seat
	m.turn_time_max = 25.0
	m.turn_time_left = 20.0
	m._on_pause_pressed()
	_check("pause menu does not pause tree", not get_tree().paused)
	m._process(1.0)
	_check("timer runs behind pause menu",
		absf(m.turn_time_left - 19.0) < 0.001,
		"left=%f" % m.turn_time_left)

	# 2) Short absence only deducts its seconds.
	m._catch_up_after_background(5.0)
	_check("short absence deducts 5s, same turn",
		absf(m.turn_time_left - 14.0) < 0.001
		and int(m.rules_state["turn"]) == m.local_seat,
		"left=%f turn=%d" % [m.turn_time_left, int(m.rules_state["turn"])])

	# 3) Absence past my clock: my turn skips, bots play.
	m._catch_up_after_background(60.0)
	_check("absent local turn timed out and skipped",
		m.timeouts_in_a_row >= 1 or m._any_real_shot,
		"timeouts=%d shot=%s turn=%d" % [m.timeouts_in_a_row,
			str(m._any_real_shot), int(m.rules_state["turn"])])
	_check("bots played during absence", m._any_real_shot)
	m.queue_free()
	await _frames(5)

	# 4) Two hours away: match is finished, not frozen.
	var m2 := _make_4p()
	await _frames(20)
	m2.phase = "place"
	m2.rules_state["turn"] = m2.local_seat
	m2.turn_time_max = 25.0
	m2.turn_time_left = 25.0
	m2._catch_up_after_background(7200.0)
	_check("long absence finishes the match",
		m2.phase == "over" or m2.result_shown,
		"phase=%s result=%s turn=%d" % [m2.phase,
			str(m2.result_shown), int(m2.rules_state.get("turn", -1))])

	for k in snap:
		Save.set(k, snap[k])
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
