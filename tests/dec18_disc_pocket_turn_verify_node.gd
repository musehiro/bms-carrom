extends Node
## Dec 18 verify (user 15:05-15:08): pocketing your own disc/striker
## ALWAYS returns one of your own pocketed pieces to the board AND
## passes the turn to the opponent — never back to the same player,
## no extra chance, even when a piece went in together with the
## disc. Everyone alike: human, opponent, direct Bot, matchmaking
## bot (all resolve through CarromRules.resolve_shot via
## MatchScreen._resolve_shot). Normal pocket without a disc foul
## still keeps the turn. NO APK.
## xvfb-run godot --resolution 720x1640 --path . \
##   res://tests/dec18_disc_pocket_turn_verify.tscn -- <outdir>
var OUT := "/tmp/disc-pocket-turn"
var _pass := 0
var _fail := 0

func _check(nm: String, ok: bool, detail: String = "") -> void:
	if ok:
		_pass += 1
		print("PASS: ", nm)
	else:
		_fail += 1
		print("FAIL: ", nm, " ", detail)

func _has(res: Dictionary, t: String) -> bool:
	for e in res["events"]:
		if String(e.get("type", "")) == t:
			return true
	return false

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame

func _inactive(m: MatchScreen, kind: String) -> int:
	var n := 0
	for p in m.pieces:
		if p["kind"] == kind and not p["active"]:
			n += 1
	return n

func _deactivate(m: MatchScreen, kind: String, count: int) -> void:
	var done := 0
	for p in m.pieces:
		if done >= count:
			return
		if p["kind"] == kind and p["active"]:
			p["active"] = false
			done += 1

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		OUT = args[0]
	DirAccess.make_dir_recursive_absolute(OUT)
	await _run()
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)

func _run() -> void:
	# --- Pure rules: human seat 0 (white) ---
	var s := CarromRules.fresh_state(0)
	s["pocketed"] = [2, 1]
	var r := CarromRules.resolve_shot(s, [], true)
	_check("disc alone: one piece returns, turn passes",
		int(s["pocketed"][0]) == 1 and int(s["turn"]) == 1
		and _has(r, "foul_striker") and _has(r, "turn_passed")
		and not _has(r, "turn_kept"), str(s))
	s = CarromRules.fresh_state(0)
	s["pocketed"] = [2, 0]
	r = CarromRules.resolve_shot(s, ["white"], true)
	_check("disc+piece together: piece returns, turn passes, NO extra chance",
		int(s["pocketed"][0]) == 2 and int(s["turn"]) == 1
		and _has(r, "coins_returned") and not _has(r, "turn_kept"), str(s))
	s = CarromRules.fresh_state(0)
	s["pocketed"] = [2, 0]
	CarromRules.resolve_shot(s, ["white"], false)
	_check("normal pocket, no disc foul: turn kept as before",
		int(s["pocketed"][0]) == 3 and int(s["turn"]) == 0, str(s))
	s = CarromRules.fresh_state(0)
	CarromRules.resolve_shot(s, [], true)
	_check("disc alone, none pocketed: one piece owed, turn passes",
		int(s["due"][0]) == 1 and int(s["turn"]) == 1, str(s))
	CarromRules.resolve_shot(s, [], false) # opponent miss
	CarromRules.resolve_shot(s, ["white"], false)
	_check("owed piece paid from next pocket, normal turn kept",
		int(s["due"][0]) == 0 and int(s["pocketed"][0]) == 0
		and int(s["turn"]) == 0, str(s))

	# --- Pure rules: bot seat 1 (black), identical ---
	s = CarromRules.fresh_state(0)
	s["turn"] = 1
	s["pocketed"] = [1, 3]
	r = CarromRules.resolve_shot(s, ["black"], true)
	_check("BOT disc+piece: piece returns, turn passes to human",
		int(s["pocketed"][1]) == 3 and int(s["turn"]) == 0
		and not _has(r, "turn_kept"), str(s))
	s = CarromRules.fresh_state(0)
	s["turn"] = 1
	s["pocketed"] = [1, 3]
	CarromRules.resolve_shot(s, [], true)
	_check("BOT disc alone: one piece returns, turn passes",
		int(s["pocketed"][1]) == 2 and int(s["turn"]) == 0, str(s))
	s = CarromRules.fresh_state(0)
	s["turn"] = 1
	s["pocketed"] = [1, 3]
	CarromRules.resolve_shot(s, ["black"], false)
	_check("BOT normal pocket: turn kept as before",
		int(s["pocketed"][1]) == 4 and int(s["turn"]) == 1, str(s))

	# --- Queen / opponent piece / cover stroke / shield ---
	s = CarromRules.fresh_state(0)
	s["pocketed"] = [2, 0]
	CarromRules.resolve_shot(s, ["queen"], true)
	_check("disc+queen: queen back, one piece back, turn passes",
		String(s["queen"]) == "returned" and int(s["pocketed"][0]) == 1
		and int(s["turn"]) == 1, str(s))
	s = CarromRules.fresh_state(0)
	s["pocketed"] = [2, 2]
	CarromRules.resolve_shot(s, ["black"], true)
	_check("disc+opp piece: theirs stays, one of mine back, turn passes",
		int(s["pocketed"][0]) == 1 and int(s["pocketed"][1]) == 3
		and int(s["turn"]) == 1, str(s))
	s = CarromRules.fresh_state(0)
	s["pocketed"] = [2, 0]
	CarromRules.resolve_shot(s, ["queen"], false)
	CarromRules.resolve_shot(s, ["white"], true)
	_check("cover stroke disc+piece: queen returns, piece back, turn passes",
		String(s["queen"]) == "returned" and int(s["pocketed"][0]) == 2
		and int(s["turn"]) == 1, str(s))
	s = CarromRules.fresh_state(0)
	s["queen"] = "pending"
	s["queen_owner"] = 0
	s["pocketed"] = [3, 0]
	CarromRules.resolve_shot(s, [], true, false, true)
	_check("shield cannot save a disc foul: queen back, turn passes",
		String(s["queen"]) == "returned" and int(s["pocketed"][0]) == 2
		and int(s["turn"]) == 1, str(s))

	# --- Disc Pool + 4-player doubles seats ---
	s = CarromRules.fresh_state(0, 2, "discpool")
	s["pocketed"] = [2, 1]
	CarromRules.resolve_shot(s, ["white"], true)
	_check("Disc Pool disc+piece: piece returns, turn passes",
		int(s["pocketed"][0]) == 2 and int(s["turn"]) == 1, str(s))
	s = CarromRules.fresh_state(0, 4)
	s["turn"] = 2
	s["pocketed"] = [3, 2]
	CarromRules.resolve_shot(s, ["white"], true)
	_check("4p seat2 disc+piece: team piece back, turn to seat3",
		int(s["pocketed"][0]) == 3 and int(s["turn"]) == 3, str(s))
	s = CarromRules.fresh_state(0, 4)
	s["turn"] = 3
	s["pocketed"] = [3, 2]
	CarromRules.resolve_shot(s, [], true)
	_check("4p seat3 bot disc alone: piece back, turn to seat0",
		int(s["pocketed"][1]) == 1 and int(s["turn"]) == 0, str(s))

	# --- How to Play states the rule, old shoot-again wording gone ---
	_check("howto: disc foul = piece back + turn passes, no extra chance",
		HowToScreen.RULES_TEXT.contains("no extra chance")
		and not HowToScreen.RULES_TEXT.contains("but you shoot again"))

	# --- Live match (direct Bot): same funnel for human and bot ---
	Save.player_name = "Buddhika"
	var m := MatchScreen.new()
	m.setup("solo", 0, 0, "BOT", 1, null, 0, 0, 0, true, false, "classic")
	add_child(m)
	await _frames(15)
	m.set_process(false) # no bot/timer interference; resolve by hand
	m.is_break = false
	m.phase = "place"
	# Human disc + own piece together (the exact fault he found).
	m.rules_state["turn"] = m.local_seat
	m.rules_state["pocketed"] = [2, 0]
	_deactivate(m, "white", 3) # 2 already pocketed + this shot's piece
	m._shot_pocketed = [{"kind": "white"}]
	m._shot_striker_pocketed = true
	m._resolve_shot()
	await _frames(5)
	_check("LIVE human disc+piece: piece back on board, bot plays next",
		int(m.rules_state["turn"]) == 1
		and int(m.rules_state["pocketed"][0]) == 2
		and _inactive(m, "white") == 2,
		"turn=%s pocketed=%s inactive_white=%d" % [
			m.rules_state["turn"], m.rules_state["pocketed"],
			_inactive(m, "white")])
	# Bot disc + own piece together: identical.
	m.rules_state["turn"] = 1
	m.rules_state["pocketed"] = [2, 2]
	_deactivate(m, "black", 3)
	m._shot_pocketed = [{"kind": "black"}]
	m._shot_striker_pocketed = true
	m._resolve_shot()
	await _frames(5)
	_check("LIVE bot disc+piece: piece back on board, human plays next",
		int(m.rules_state["turn"]) == 0
		and int(m.rules_state["pocketed"][1]) == 2
		and _inactive(m, "black") == 2,
		"turn=%s pocketed=%s inactive_black=%d" % [
			m.rules_state["turn"], m.rules_state["pocketed"],
			_inactive(m, "black")])
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + "/live-bot-disc-foul.png")
	print("SHOT: live-bot-disc-foul.png ", img.get_size())
	# Bot disc alone.
	m.rules_state["turn"] = 1
	m.rules_state["pocketed"] = [2, 2]
	m._shot_pocketed = []
	m._shot_striker_pocketed = true
	m._resolve_shot()
	await _frames(5)
	_check("LIVE bot disc alone: one piece back, human plays next",
		int(m.rules_state["turn"]) == 0
		and int(m.rules_state["pocketed"][1]) == 1
		and _inactive(m, "black") == 1,
		"turn=%s pocketed=%s inactive_black=%d" % [
			m.rules_state["turn"], m.rules_state["pocketed"],
			_inactive(m, "black")])
	# Human normal pocket: turn kept.
	m.rules_state["turn"] = m.local_seat
	m.rules_state["pocketed"] = [2, 1]
	m._shot_pocketed = [{"kind": "white"}]
	m._shot_striker_pocketed = false
	m._resolve_shot()
	await _frames(5)
	_check("LIVE human normal pocket: turn kept as before",
		int(m.rules_state["turn"]) == m.local_seat
		and int(m.rules_state["pocketed"][0]) == 3,
		"turn=%s pocketed=%s" % [m.rules_state["turn"], m.rules_state["pocketed"]])
	m.queue_free()
	await _frames(5)
