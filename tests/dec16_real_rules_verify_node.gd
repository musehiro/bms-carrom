extends Node
## Dec 16 verify: REAL carrom rules audit vs Laws of Carrom (ICF).
## Queen cover 92/95/96/97, striker+queen 98/99, cover-stroke
## striker 100/101, dues 72-75, turn 48, scoring 52-56/103-107,
## break 45c, due placing 78/89b. NO APK.
## xvfb-run godot --resolution 720x1640 --path . \
##   res://tests/dec16_real_rules_verify.tscn -- <outdir>
var OUT := "/tmp/real-rules"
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

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		OUT = args[0]
	DirAccess.make_dir_recursive_absolute(OUT)

	# --- Turn continue (Law 48) ---
	var s := CarromRules.fresh_state(0)
	CarromRules.resolve_shot(s, ["white"], false)
	_check("own coin keeps turn", int(s["turn"]) == 0)
	s = CarromRules.fresh_state(0)
	CarromRules.resolve_shot(s, ["black"], false)
	_check("opp coin only: stays pocketed, turn passes", int(s["turn"]) == 1 and int(s["pocketed"][1]) == 1)
	s = CarromRules.fresh_state(0)
	CarromRules.resolve_shot(s, ["white", "black"], false)
	_check("own+opp coin keeps turn", int(s["turn"]) == 0)
	s = CarromRules.fresh_state(0)
	CarromRules.resolve_shot(s, [], false)
	_check("miss passes turn", int(s["turn"]) == 1)

	# --- Queen eligibility + cover (92/95/96/97) ---
	s = CarromRules.fresh_state(0)
	CarromRules.resolve_shot(s, ["queen"], false)
	_check("95a queen before first coin returns, turn lost", String(s["queen"]) == "returned" and int(s["turn"]) == 1)
	s = CarromRules.fresh_state(0)
	s["pocketed"] = [2, 0]
	s["due"] = [1, 0]
	var r := CarromRules.resolve_shot(s, ["queen"], false)
	_check("95b queen while due owed returns, turn lost", String(s["queen"]) == "returned" and int(s["turn"]) == 1 and _has(r, "queen_early"))
	s = CarromRules.fresh_state(0)
	CarromRules.resolve_shot(s, ["queen", "white"], false)
	_check("97b queen+first single coin = pending, still needs cover", String(s["queen"]) == "pending" and int(s["turn"]) == 0)
	CarromRules.resolve_shot(s, ["white"], false)
	_check("97b cover next stroke = covered", String(s["queen"]) == "covered")
	s = CarromRules.fresh_state(0)
	CarromRules.resolve_shot(s, ["queen", "white", "white"], false)
	_check("97b queen+2 first coins = covered at once", String(s["queen"]) == "covered")
	s = CarromRules.fresh_state(0)
	s["pocketed"] = [1, 0]
	CarromRules.resolve_shot(s, ["queen", "white"], false)
	_check("97a queen+coin same stroke covered", String(s["queen"]) == "covered")
	s = CarromRules.fresh_state(0)
	s["pocketed"] = [1, 0]
	CarromRules.resolve_shot(s, ["queen"], false)
	_check("queen alone pending, turn kept for cover", String(s["queen"]) == "pending" and int(s["turn"]) == 0)
	CarromRules.resolve_shot(s, [], false)
	_check("96 cover missed: queen returns, turn passes", String(s["queen"]) == "returned" and int(s["turn"]) == 1)

	# --- Striker fouls / dues (72-75) ---
	s = CarromRules.fresh_state(0)
	s["pocketed"] = [2, 0]
	CarromRules.resolve_shot(s, [], true)
	_check("72a striker alone: due coin back, turn lost", int(s["pocketed"][0]) == 1 and int(s["turn"]) == 1)
	s = CarromRules.fresh_state(0)
	CarromRules.resolve_shot(s, [], true)
	_check("72c striker alone, none pocketed: due owed", int(s["due"][0]) == 1 and int(s["turn"]) == 1)
	s["turn"] = 0
	CarromRules.resolve_shot(s, ["white"], false)
	_check("due paid from next own coin pocketed", int(s["due"][0]) == 0 and int(s["pocketed"][0]) == 0)
	s = CarromRules.fresh_state(0)
	s["pocketed"] = [2, 0]
	CarromRules.resolve_shot(s, ["white"], true)
	_check("Dec18 disc+own: piece returns, turn PASSES (supersedes 73)", int(s["pocketed"][0]) == 2 and int(s["turn"]) == 1)
	s = CarromRules.fresh_state(0)
	s["pocketed"] = [2, 0]
	CarromRules.resolve_shot(s, ["black"], true)
	_check("74 striker+opp: opp stays, due back, turn lost", int(s["pocketed"][1]) == 1 and int(s["pocketed"][0]) == 1 and int(s["turn"]) == 1)
	s = CarromRules.fresh_state(0)
	CarromRules.resolve_shot(s, [], true, true)
	_check("45c break striker no-touch: turn lost, NO due", int(s["due"][0]) == 0 and int(s["turn"]) == 1)

	# --- Queen + striker (98/99/100/101) ---
	s = CarromRules.fresh_state(0)
	s["pocketed"] = [2, 0]
	CarromRules.resolve_shot(s, ["queen"], true)
	_check("Dec18 queen+disc: queen back, one coin back, turn PASSES", String(s["queen"]) == "returned" and int(s["pocketed"][0]) == 1 and int(s["turn"]) == 1)
	s = CarromRules.fresh_state(0)
	s["pocketed"] = [2, 0]
	r = CarromRules.resolve_shot(s, ["queen", "white"], true)
	_check("Dec18 queen+own+disc: queen+piece back, turn PASSES, no covered credit", String(s["queen"]) == "returned" and int(s["pocketed"][0]) == 2 and int(s["turn"]) == 1 and not _has(r, "queen_covered"))
	s = CarromRules.fresh_state(0)
	s["pocketed"] = [1, 0]
	CarromRules.resolve_shot(s, ["queen"], false)
	CarromRules.resolve_shot(s, [], true)
	_check("100a cover shot striker alone: queen back, due, turn lost", String(s["queen"]) == "returned" and int(s["pocketed"][0]) == 0 and int(s["turn"]) == 1)
	s = CarromRules.fresh_state(0)
	s["pocketed"] = [2, 0]
	CarromRules.resolve_shot(s, ["queen"], false)
	CarromRules.resolve_shot(s, ["white"], true)
	_check("Dec18 cover coin+disc: piece back, queen returns, turn PASSES", String(s["queen"]) == "returned" and int(s["pocketed"][0]) == 2 and int(s["turn"]) == 1)
	CarromRules.resolve_shot(s, [], false) # opponent miss, turn back
	CarromRules.resolve_shot(s, ["queen", "white"], false)
	_check("Dec18 returned queen can be pocketed+covered later", String(s["queen"]) == "covered")

	# --- Scoring / win (52-56, 102-107) ---
	s = CarromRules.fresh_state(0)
	s["pocketed"] = [8, 6]
	s["queen"] = "covered"
	s["queen_owner"] = 0
	CarromRules.resolve_shot(s, ["white"], false)
	_check("clear own coins, queen covered by me: win", bool(s["over"]) and int(s["winner"]) == 0)
	_check("score = opp left 3 + queen 3 = 6", CarromRules.board_score(s, 0) == 6, str(CarromRules.board_score(s, 0)))
	_check("54 queen pts stop at 22+: score 3", CarromRules.board_score(s, 0, 22) == 3)
	s = CarromRules.fresh_state(0)
	s["pocketed"] = [8, 6]
	s["queen"] = "covered"
	s["queen_owner"] = 1
	CarromRules.resolve_shot(s, ["white"], false)
	_check("queen covered by loser: winner gets no queen pts", int(s["winner"]) == 0 and CarromRules.board_score(s, 0) == 3)
	s = CarromRules.fresh_state(0)
	s["pocketed"] = [8, 4]
	CarromRules.resolve_shot(s, ["white"], false)
	_check("107 last coin queen on board: lose by 3", bool(s["over"]) and int(s["winner"]) == 1 and CarromRules.board_score(s, 1) == 3)
	_check("107 at 22+: lose by 1", CarromRules.board_score(s, 1, 22) == 1)
	s = CarromRules.fresh_state(0)
	s["pocketed"] = [5, 8]
	CarromRules.resolve_shot(s, ["black"], false)
	_check("106 opp last, queen on board: lose by own left 4 + queen 3 = 7", bool(s["over"]) and int(s["winner"]) == 1 and CarromRules.board_score(s, 1) == 7, str(CarromRules.board_score(s, 1)))
	s = CarromRules.fresh_state(0)
	s["pocketed"] = [8, 8]
	s["queen"] = "covered"
	s["queen_owner"] = 0
	CarromRules.resolve_shot(s, ["white", "black"], false)
	_check("102/104 own last+opp last, queen mine: WIN by 3", bool(s["over"]) and int(s["winner"]) == 0 and CarromRules.board_score(s, 0) == 3)

	# --- Doubles queen team (partner cover) ---
	s = CarromRules.fresh_state(0, 4)
	s["turn"] = 2
	s["pocketed"] = [8, 4]
	s["queen"] = "covered"
	s["queen_owner"] = 0 # partner covered her
	CarromRules.resolve_shot(s, ["white"], false)
	_check("4p partner covered queen, I clear: team wins", bool(s["over"]) and int(s["winner"]) == 2)
	s = CarromRules.fresh_state(0, 4)
	s["turn"] = 2
	s["pocketed"] = [8, 4]
	CarromRules.resolve_shot(s, ["white"], false)
	_check("4p last coin queen on board: winner is opposing seat, not partner", bool(s["over"]) and int(s["winner"]) == 1, str(s["winner"]))

	# --- Match screen: due placing + screenshot ---
	var snap := {}
	for k in ["player_name", "xp", "coins", "tutorial_seen", "world_rank", "matches_played", "equipped_striker", "equipped_trail"]:
		snap[k] = Save.get(k)
	Save.player_name = "Buddhika"
	Save.xp = 56 * 500 + 100
	Save.coins = 125000
	Save.tutorial_seen = true
	Save.world_rank = 0
	Save.equipped_striker = "striker10"
	Save.equipped_trail = "none"
	var BotId = preload("res://scripts/bot_identity.gd")
	var identity: Dictionary = BotId.make_with_index(3, 5, 4 * 500)
	var m := MatchScreen.new()
	m.setup("tour", int(identity["difficulty"]), 1, String(identity["name"]), int(identity["level"]), null, 0, 5000, 5000, false, false, "classic", identity)
	m.pot_from_pairing = 10000
	m.opponent_is_matchmaking_bot = true
	add_child(m)
	await _frames(25)
	var spot: Vector2 = m._due_spot()
	var d := spot.distance_to(CarromPhysics.BOARD_CENTER)
	_check("due spot inside outer circle, not covering centre", d > 30.0 and d + CarromPhysics.COIN_R <= 72.0, "d=%f spot=%s" % [d, spot])
	# Queen pending state on the real board for his eye-check.
	m.rules_state["pocketed"] = [3, 5]
	m.rules_state["queen"] = "pending"
	m.rules_state["queen_owner"] = 0
	m._my_queen_pending = true
	m._update_hud()
	m._show_message("Queen pocketed — cover her with your next coin!", 9.0)
	await _frames(20)
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + "/real-rules-queen-pending.png")
	print("SHOT: real-rules-queen-pending.png ", img.get_size())
	_check("screenshot board visible", m.board_view.visible)
	m.queue_free()
	await _frames(3)
	for k in snap:
		Save.set(k, snap[k])
	Save.save()
	# Dec31: only white left, queen pending, cover white+striker -> white+queen return, no loss
	s = CarromRules.fresh_state(0)
	s["pocketed"] = [8, 3]; s["queen"] = "pending"; s["queen_owner"] = 0
	var rq := CarromRules.resolve_shot(s, ["white"], true)
	_check("cover foul last white: queen+white return, not over", not bool(s["over"]) and String(s["queen"]) == "returned" and int(s["pocketed"][0]) == 8 and _has(rq, "coins_returned") and _has(rq, "queen_returned"), str(s))
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
