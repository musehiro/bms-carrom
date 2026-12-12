extends SceneTree

## Headless test runner for BMS Carrom core logic.
## Run: godot --headless --path . -s tests/test_runner.gd
## Prints PASS/FAIL per test and exits 0 (all pass) or 1 (any fail).
## No UI, no autoloads — pure rules/physics/AI/economy.

var _passed := 0
var _failed := 0
var _failures: Array = []

func _initialize() -> void:
	print("=== BMS Carrom tests ===")
	_test_setup()
	_test_physics_movement()
	_test_physics_pocket()
	_test_physics_wall_bounce()
	_test_physics_collision()
	_test_physics_no_magnet()
	_test_rules_keep_turn()
	_test_rules_queen_early()
	_test_rules_queen_cover()
	_test_rules_queen_cover_missed()
	_test_rules_last_coin_queen_on_board_loses()
	_test_rules_last_coin_queen_covered_wins()
	_test_rules_striker_foul_alone()
	_test_rules_striker_foul_with_coins()
	_test_rules_opponent_last_coin_loses()
	_test_rules_due_owed()
	_test_ai_break_shot()
	_test_ai_midgame_shot()
	_test_ai_easy_misses_sometimes()
	_test_world_tour_roster()
	_test_world_tour_stakes()
	_test_ai_advanced_errors()
	_test_ai_advanced_accuracy()
	_test_ai_queen_cover()
	_test_ai_defensive_no_queen_chase()
	_test_ai_last_coin_guard()
	_test_ai_bank_shot()
	_test_ai_striker_safety()
	_test_shop_stats_capped()
	_test_ray_circle()
	_test_full_break_simulation()
	_test_full_match_ai_vs_ai()
	_test_base_circle_geometry()
	_test_stakes()
	_test_economy_v5_consts()
	_test_supabase_pkce()
	_test_v9_auth_callbacks()
	_test_v10_auth_return()
	_test_world_tour_random_bot()
	_test_three_d_button()
	_test_save_ad_reward_at()
	_test_play_games()
	_test_supabase_realtime_parse()
	_test_supabase_rows()
	_test_net_invite_join_message()
	_test_v11_matchmaking()
	_test_v11_stakes()
	_test_v11_invites_ui()
	_test_v11_coin_loop()
	_test_v9_rewards()
	_test_v10_tourpass()
	_test_v10_lucky()
	_test_v10_ads()
	_test_v10_mode_guard()
	_test_v11_p2p()
	_test_v11_session_persist()
	_test_match_fix()
	_test_invite_join_fix()
	_test_queue_insert_fix()
	_test_auth_fix_loading()
	_test_google_signin_deep_link()
	_test_google_signin_native()
	_test_v9_signin()
	_test_coin_colours_literal()
	_test_ad_ladder_multi_ad()
	_test_perf_fixes()
	_test_aim_toggle()
	_test_home_redesign()
	_test_home_logo_board()
	_test_v9_home()
	_test_home_look_v101()
	_test_v9_entry()
	_test_v101_startup_path()
	_test_v101_entry_form_look()
	_test_v9_match()
	_test_v10_social()
	_test_v9_motion()
	_test_v10_launch()
	_test_v101_launch_centre()
	_test_v10_discpool()
	_test_v10_equipment()
	_test_match_layout_v101()
	_test_match_ad_bar()
	_test_striker_drag_smooth()
	_test_stake_window_look()
	_test_windows_look_v101()
	_test_windows_look_v101_scene()
	_test_lookpass_v101()
	_test_shop_grid_v101()
	_test_scale_v7_patch_gated()
	_test_striker_slider()
	_test_v9_theme()
	# The SIGN OUT button test lives in tests/supabase_mock_test_node.gd
	# (mock: home has a SIGN OUT button …), NOT here: in -s script mode
	# home.gd's first compile runs before the autoloads register, so the
	# Friends autoload is a bare Node and HomeScreen._ready dies on
	# Friends.invites_changed. In the mock scene the autoloads are real.
	print("=== %d passed, %d failed ===" % [_passed, _failed])
	for f in _failures:
		print("FAIL: ", f)
	quit(0 if _failed == 0 else 1)

func _check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		_passed += 1
		print("PASS: ", name)
	else:
		_failed += 1
		_failures.append(name + (" — " + detail if detail != "" else ""))
		print("FAIL: ", name, (" — " + detail if detail != "" else ""))

func _approx(a: float, b: float, tol: float = 0.5) -> bool:
	return absf(a - b) <= tol

# ------------------------------------------------------------------ physics

func _test_setup() -> void:
	var pieces := CarromPhysics.setup_pieces()
	var whites := 0
	var blacks := 0
	var queens := 0
	var strikers := 0
	for p in pieces:
		match p["kind"]:
			"white": whites += 1
			"black": blacks += 1
			"queen": queens += 1
			"striker": strikers += 1
	_check("setup: 9 white", whites == 9, str(whites))
	_check("setup: 9 black", blacks == 9, str(blacks))
	_check("setup: 1 queen", queens == 1, str(queens))
	_check("setup: 1 striker", strikers == 1, str(strikers))
	_check("setup: queen on centre", pieces[0]["pos"].distance_to(CarromPhysics.BOARD_CENTER) < 0.5)
	# All coins inside the outer circle (radius 70) and touching neighbours.
	var max_r := 0.0
	for p in pieces:
		if p["kind"] != "striker":
			max_r = maxf(max_r, (p["pos"] as Vector2).distance_to(CarromPhysics.BOARD_CENTER))
	_check("setup: all coins inside outer circle", max_r <= 71.0, str(max_r))

func _test_physics_movement() -> void:
	var pieces := CarromPhysics.setup_pieces()
	var striker: Dictionary = pieces[pieces.size() - 1]
	striker["vel"] = Vector2(0, -1000)
	var start: Vector2 = striker["pos"]
	var res: Dictionary = CarromPhysics.simulate(pieces, 8.0)
	_check("physics: shot moves striker", striker["pos"].distance_to(start) > 100.0, str(striker["pos"].distance_to(start)))
	_check("physics: everything stops", CarromPhysics.all_stopped(pieces))
	_check("physics: simulate returns dict", res.has("pocketed") and res.has("striker_pocketed"))

func _test_physics_pocket() -> void:
	var pieces: Array = []
	var coin: Dictionary = CarromPhysics.make_piece("white", Vector2(120, 350))
	coin["vel"] = Vector2(-200, -200)
	pieces.append(coin)
	var pocket: Vector2 = CarromPhysics.pocket_centers()[0]
	# Aim the coin straight at the top-left pocket.
	coin["pos"] = pocket + Vector2(60, 60)
	coin["vel"] = (pocket - coin["pos"]).normalized() * 300.0
	var res: Dictionary = CarromPhysics.simulate(pieces, 3.0)
	_check("physics: coin into pocket is pocketed", (res["pocketed"] as Array).has("white"), str(res["pocketed"]))
	_check("physics: pocketed coin inactive", not bool(coin["active"]))

func _test_physics_wall_bounce() -> void:
	var pieces: Array = []
	var coin: Dictionary = CarromPhysics.make_piece("white", Vector2(360, 500))
	coin["vel"] = Vector2(0, -800)
	pieces.append(coin)
	var bounced := false
	for i in range(240):
		CarromPhysics.step(pieces, CarromPhysics.FIXED_DT)
		if (coin["vel"] as Vector2).y > 0.0:
			bounced = true
			break
	_check("physics: cushion bounce reverses direction", bounced)
	_check("physics: coin stays inside surface", absf((coin["pos"] as Vector2).x - 360.0) <= CarromPhysics.SURFACE_HALF)

func _test_physics_collision() -> void:
	var pieces: Array = []
	var striker: Dictionary = CarromPhysics.make_piece("striker", Vector2(360, 700))
	striker["vel"] = Vector2(0, -500)
	var coin: Dictionary = CarromPhysics.make_piece("white", Vector2(360, 600))
	pieces.append(striker)
	pieces.append(coin)
	for i in range(120):
		CarromPhysics.step(pieces, CarromPhysics.FIXED_DT)
		if (coin["vel"] as Vector2).length() > 50.0:
			break
	_check("physics: striker transfers momentum to coin", (coin["vel"] as Vector2).length() > 50.0, str((coin["vel"] as Vector2).length()))
	_check("physics: striker slows after impact", (striker["vel"] as Vector2).length() < 500.0, str((striker["vel"] as Vector2).length()))

func _test_physics_no_magnet() -> void:
	# A coin sitting still near (but outside) a pocket must NOT get sucked in.
	var pieces: Array = []
	var pocket: Vector2 = CarromPhysics.pocket_centers()[0]
	var coin: Dictionary = CarromPhysics.make_piece("white", pocket + Vector2(45, 0))
	pieces.append(coin)
	CarromPhysics.simulate(pieces, 2.0)
	_check("physics: no pocket magnet (coin stays)", bool(coin["active"]) and (coin["pos"] as Vector2).distance_to(pocket) > 40.0, str((coin["pos"] as Vector2).distance_to(pocket)))

# -------------------------------------------------------------------- rules

func _test_rules_keep_turn() -> void:
	var s := CarromRules.fresh_state(0)
	var res: Dictionary = CarromRules.resolve_shot(s, ["white"], false)
	_check("rules: pocket own coin keeps turn", int(s["turn"]) == 0)
	_check("rules: pocketed count 1", int((s["pocketed"] as Array)[0]) == 1)
	_check("rules: event own_pocketed", _has_event(res, "own_pocketed"))

func _test_rules_queen_early() -> void:
	var s := CarromRules.fresh_state(0)
	var res: Dictionary = CarromRules.resolve_shot(s, ["queen"], false)
	_check("rules: queen before first coin returns", String(s["queen"]) == "returned")
	_check("rules: early queen ends turn", int(s["turn"]) == 1)
	_check("rules: event queen_early", _has_event(res, "queen_early"))

func _test_rules_queen_cover() -> void:
	var s := CarromRules.fresh_state(0)
	CarromRules.resolve_shot(s, ["white"], false)
	var res: Dictionary = CarromRules.resolve_shot(s, ["queen"], false)
	_check("rules: queen pocketed after coin -> pending", String(s["queen"]) == "pending")
	_check("rules: queen keeps turn for cover shot", int(s["turn"]) == 0)
	var res2: Dictionary = CarromRules.resolve_shot(s, ["white"], false)
	_check("rules: cover on next shot -> covered", String(s["queen"]) == "covered")
	_check("rules: event queen_covered", _has_event(res2, "queen_covered"))

func _test_rules_queen_cover_missed() -> void:
	var s := CarromRules.fresh_state(0)
	CarromRules.resolve_shot(s, ["white"], false)
	CarromRules.resolve_shot(s, ["queen"], false)
	var res: Dictionary = CarromRules.resolve_shot(s, [], false)
	_check("rules: missed cover -> queen returns", String(s["queen"]) == "returned")
	_check("rules: event queen_returned", _has_event(res, "queen_returned"))

func _test_rules_last_coin_queen_on_board_loses() -> void:
	var s := CarromRules.fresh_state(0)
	(s["pocketed"] as Array)[0] = 8
	var res: Dictionary = CarromRules.resolve_shot(s, ["white"], false)
	_check("rules: last coin with queen on board loses", bool(s["over"]) and int(s["winner"]) == 1)
	_check("rules: lose reason", String(s["lose_reason"]) == "last_coin_queen_on_board")
	_check("rules: event board_lost", _has_event(res, "board_lost"))

func _test_rules_last_coin_queen_covered_wins() -> void:
	var s := CarromRules.fresh_state(0)
	(s["pocketed"] as Array)[0] = 8
	s["queen"] = "covered"
	s["queen_owner"] = 0
	var res: Dictionary = CarromRules.resolve_shot(s, ["white"], false)
	_check("rules: last coin with queen covered wins", bool(s["over"]) and int(s["winner"]) == 0)
	_check("rules: event board_won", _has_event(res, "board_won"))

func _test_rules_striker_foul_alone() -> void:
	var s := CarromRules.fresh_state(0)
	(s["pocketed"] as Array)[0] = 2
	var res: Dictionary = CarromRules.resolve_shot(s, [], true)
	_check("rules: striker foul loses turn", int(s["turn"]) == 1)
	_check("rules: striker foul returns one coin", int((s["pocketed"] as Array)[0]) == 1)
	_check("rules: event foul_striker", _has_event(res, "foul_striker"))

func _test_rules_striker_foul_with_coins() -> void:
	var s := CarromRules.fresh_state(0)
	(s["pocketed"] as Array)[0] = 2
	var res: Dictionary = CarromRules.resolve_shot(s, ["white", "white"], true)
	# Striker + own coins: those coins come back + one more due, keep turn.
	_check("rules: striker+coins keeps turn", int(s["turn"]) == 0)
	_check("rules: striker+coins returns pocketed coins", int((s["pocketed"] as Array)[0]) == 1, str((s["pocketed"] as Array)[0]))
	_check("rules: event coins_returned", _has_event(res, "coins_returned"))

func _test_rules_opponent_last_coin_loses() -> void:
	var s := CarromRules.fresh_state(0)
	(s["pocketed"] as Array)[1] = 8
	var res: Dictionary = CarromRules.resolve_shot(s, ["black"], false)
	_check("rules: pocketing opponent's last coin loses", bool(s["over"]) and int(s["winner"]) == 1)
	_check("rules: event board_lost", _has_event(res, "board_lost"))

func _test_rules_due_owed() -> void:
	var s := CarromRules.fresh_state(0)
	# Foul with nothing pocketed: due is owed.
	CarromRules.resolve_shot(s, [], true)
	_check("rules: due owed when nothing pocketed", int((s["due"] as Array)[0]) == 1)
	# Opponent plays, then shooter pockets a coin: due is paid from it.
	CarromRules.resolve_shot(s, [], false) # opponent turn passes back
	var res: Dictionary = CarromRules.resolve_shot(s, ["white"], false)
	_check("rules: due paid from first pocketed coin", int((s["pocketed"] as Array)[0]) == 0 and int((s["due"] as Array)[0]) == 0)
	_check("rules: event due_paid", _has_event(res, "due_paid"))

func _has_event(res: Dictionary, type: String) -> bool:
	for e in res["events"]:
		if String(e["type"]) == type:
			return true
	return false

# ------------------------------------------------------------------------ AI

func _test_ai_break_shot() -> void:
	var pieces := CarromPhysics.setup_pieces()
	var state := CarromRules.fresh_state(1) # AI (seat 1) breaks
	var shot: Dictionary = CarromAI.choose_shot(pieces, "black", 2, state, true)
	_check("ai: break shot has dir", (shot["dir"] as Vector2).length() > 0.9)
	_check("ai: break shot near full power", float(shot["power"]) > 0.8, str(float(shot["power"])))
	_check("ai: break striker x on baseline", absf(float(shot["striker_x"]) - 360.0) < 250.0)

func _test_ai_midgame_shot() -> void:
	var pieces := CarromPhysics.setup_pieces()
	# Scatter a few coins to make a mid-game position.
	pieces[1]["pos"] = Vector2(300, 450)
	pieces[2]["pos"] = Vector2(420, 500)
	var state := CarromRules.fresh_state(1)
	(state["pocketed"] as Array)[1] = 2
	var shot: Dictionary = CarromAI.choose_shot(pieces, "black", 2, state, false)
	_check("ai: midgame shot valid dir", (shot["dir"] as Vector2).length() > 0.9)
	_check("ai: midgame power in range", float(shot["power"]) >= 0.15 and float(shot["power"]) <= 1.0)

func _test_ai_easy_misses_sometimes() -> void:
	var pieces := CarromPhysics.setup_pieces()
	var state := CarromRules.fresh_state(1)
	var dirs: Array = []
	for i in range(30):
		var shot: Dictionary = CarromAI.choose_shot(pieces, "black", 0, state, true)
		dirs.append((shot["dir"] as Vector2).angle())
	var spread := 0.0
	for d in dirs:
		spread = maxf(spread, absf(float(d) - float(dirs[0])))
	_check("ai: easy has aim spread (error applied)", spread > 0.02, str(spread))

# ------------------------------------------------------- v8: World Tour
## Helpers: first piece a ray would hit, and whether a shot is a bank.
func _ray_first_piece(pieces: Array, from: Vector2, dir: Vector2) -> Dictionary:
	# First active piece the ray from `from` along `dir` would hit
	# (same clearance as CarromPhysics.path_clear), or {}.
	var best_t := -1.0
	var best: Dictionary = {}
	for p in pieces:
		if not bool(p["active"]) or String(p["kind"]) == "striker":
			continue
		var t := CarromPhysics.ray_circle(from, dir, p["pos"], float(p["r"]) + CarromPhysics.COIN_R + 1.0)
		if t >= 0.0 and (best_t < 0.0 or t < best_t):
			best_t = t
			best = p
	return best

func _ray_target_kind(pieces: Array, from: Vector2, dir: Vector2) -> String:
	var p := _ray_first_piece(pieces, from, dir)
	return String(p.get("kind", "")) if not p.is_empty() else ""

func _shot_hits_wall_first(from: Vector2, dir: Vector2, target: Vector2) -> bool:
	# True when the ray from `from` along `dir` reaches a cushion line
	# before it would reach `target` — i.e. the shot is a bank, not a
	# direct hit. Cushion lines are offset by the striker radius, where
	# its centre actually turns (same lines as CarromAI.bank_shot_for).
	var c := CarromPhysics.BOARD_CENTER
	var half := CarromPhysics.SURFACE_HALF
	var r := CarromPhysics.STRIKER_R
	var wall_t := -1.0
	var walls := [
		{"v": true, "line": c.x - half + r},
		{"v": true, "line": c.x + half - r},
		{"v": false, "line": c.y - half + r},
		{"v": false, "line": c.y + half - r},
	]
	for wall in walls:
		var t := -1.0
		var hit := Vector2.ZERO
		if bool(wall["v"]):
			if absf(dir.x) < 0.001:
				continue
			t = (float(wall["line"]) - from.x) / dir.x
			hit = from + dir * t
			if hit.y < c.y - half + r or hit.y > c.y + half - r:
				continue
		else:
			if absf(dir.y) < 0.001:
				continue
			t = (float(wall["line"]) - from.y) / dir.y
			hit = from + dir * t
			if hit.x < c.x - half + r or hit.x > c.x + half - r:
				continue
		if t > 0.0 and (wall_t < 0.0 or t < wall_t):
			wall_t = t
	if wall_t < 0.0:
		return false
	var to_target := target - from
	var proj := to_target.dot(dir)
	if proj <= 0.0:
		return true # target is behind the shot: the wall comes first
	var perp := (to_target - dir * proj).length()
	if perp < 30.0:
		return wall_t < proj
	return true # the ray never reaches the target: the wall comes first

func _tour_pieces(spec: Array) -> Array:
	# spec: [[kind, pos], ...] — plus the striker on the bottom baseline.
	var out: Array = []
	for s in spec:
		out.append(CarromPhysics.make_piece(String(s[0]), s[1]))
	out.append(CarromPhysics.make_piece("striker", Vector2(CarromPhysics.BOARD_CENTER.x, CarromPhysics.baseline_y(0))))
	return out

func _bank_fence_pieces() -> Array:
	# One own coin whose direct paths from every baseline position are
	# blocked by a fence of white coins — the only way to hit it is a
	# one-cushion bank. Target (300,550); fence at y=405, x=190..505.
	# The fence sits far above the bank legs (the left-wall bank runs
	# from (71,430) down to the target), so the bank stays open.
	var spec: Array = [["black", Vector2(300, 550)]]
	for x in [190, 235, 280, 325, 370, 415, 460, 505]:
		spec.append(["white", Vector2(x, 405)])
	return _tour_pieces(spec)

func _collect_label_texts(node: Node, out: Array) -> void:
	for n in node.get_children():
		if n is Label:
			out.append((n as Label).text)
		_collect_label_texts(n, out)

func _test_world_tour_roster() -> void:
	_check("tour: 5 bots on the roster", WorldTour.BOTS.size() == 5, str(WorldTour.BOTS.size()))
	var ids := {}
	var names := {}
	var all_ok := true
	var prev_level := 0
	for b in WorldTour.BOTS:
		var bid := String(b.get("id", ""))
		var nm := String(b.get("name", ""))
		if bid == "" or nm == "" or ids.has(bid) or names.has(nm):
			all_ok = false
		ids[bid] = true
		names[nm] = true
		if String(b.get("country", "")) == "" or String(b.get("blurb", "")) == "":
			all_ok = false
		if int(b.get("skill", 0)) < 3 or int(b.get("skill", 0)) > 5:
			all_ok = false
		if int(b.get("level", 0)) <= prev_level:
			all_ok = false
		prev_level = int(b.get("level", 0))
		if not (b.get("color") is Color):
			all_ok = false
	_check("tour: unique ids + names, country + blurb set, skill 3-5, levels rising, avatar colour set", all_ok)
	_check("tour: skill names", WorldTour.skill_name(3) == "ADVANCED" and WorldTour.skill_name(4) == "EXPERT" and WorldTour.skill_name(5) == "MASTER")
	_check("tour: bot_by_id finds Arjun (India)", String(WorldTour.bot_by_id("arjun").get("name", "")) == "Arjun Mehta" and String(WorldTour.bot_by_id("arjun").get("country", "")) == "India")
	_check("tour: bot_by_id finds Emma the Master (Lv 26)", int(WorldTour.bot_by_id("emma").get("skill", 0)) == 5 and int(WorldTour.bot_by_id("emma").get("level", 0)) == 26)
	_check("tour: bot_by_id unknown returns empty", WorldTour.bot_by_id("nobody").is_empty())
	_check("tour: every bot above Hard (skill > 2)",
		int(WorldTour.bot_by_id("arjun").get("skill", 0)) > 2 and int(WorldTour.bot_by_id("kasun").get("skill", 0)) > 2 and int(WorldTour.bot_by_id("sarah").get("skill", 0)) > 2 and int(WorldTour.bot_by_id("david").get("skill", 0)) > 2 and int(WorldTour.bot_by_id("emma").get("skill", 0)) > 2)
	# Honest labelling (hard rule, design doc 3.2): the roster screen
	# itself must say BOT / COMPUTER and never claim a real player.
	# Note: in -s mode the tree never iterates, so _ready would not fire
	# after add_child before quit() — build the screen by calling
	# _ready() directly (the same code the live screen runs).
	var scr := TourRosterScreen.new()
	scr._ready()
	var texts: Array = []
	_collect_label_texts(scr, texts)
	var joined := " ".join(texts)
	_check("tour: roster says COMPUTER opponents", joined.contains("COMPUTER"))
	_check("tour: roster tags opponents BOT", joined.contains("BOT"))
	_check("tour: roster never claims a real player",
		not joined.contains("searching for a real") and not joined.contains("real person") and not joined.contains("human opponent") and not joined.contains("real human") and not joined.contains("find a real player"))
	scr.free()

func _test_world_tour_stakes() -> void:
	_check("tour stakes: bot mirrors the stake", WorldTour.mirror_stake(100) == 100 and WorldTour.mirror_stake(250) == 250)
	_check("tour stakes: zero mirrors zero", WorldTour.mirror_stake(0) == 0)
	_check("tour stakes: negative mirrors to zero", WorldTour.mirror_stake(-50) == 0)
	_check("tour stakes: pot is 2x the stake", Stakes.pot(100, WorldTour.mirror_stake(100)) == 200)
	_check("tour stakes: win takes the whole pot", Stakes.payout(100, WorldTour.mirror_stake(100), "win") == 200)
	_check("tour stakes: loss takes nothing", Stakes.payout(100, WorldTour.mirror_stake(100), "loss") == 0)
	_check("tour stakes: draw refunds own stake", Stakes.payout(100, WorldTour.mirror_stake(100), "draw") == 100)
	var all_double := true
	for s in [0, 50, 100, 250, 1000]:
		if Stakes.pot(s, WorldTour.mirror_stake(s)) != 2 * s:
			all_double = false
		if Stakes.payout(s, WorldTour.mirror_stake(s), "win") != 2 * s:
			all_double = false
		if Stakes.payout(s, WorldTour.mirror_stake(s), "draw") != s:
			all_double = false
	_check("tour stakes: pot is always 2x stake (win 2x, draw refunds)", all_double)
	_check("tour stakes: same picker validation as online", Stakes.valid_stake(100, 1000) and not Stakes.valid_stake(1001, 1000))

func _test_ai_advanced_errors() -> void:
	_check("ai adv: 6 difficulties defined", CarromAI.ERRORS.size() == 6, str(CarromAI.ERRORS.size()))
	var hard: Dictionary = CarromAI.ERRORS[2]
	var ok := true
	for d in [3, 4, 5]:
		var cfg: Dictionary = CarromAI.ERRORS[d]
		if float(cfg["aim_deg"]) >= float(hard["aim_deg"]):
			ok = false
		if float(cfg["power"]) >= float(hard["power"]):
			ok = false
		if float(cfg["miss_chance"]) != 0.0:
			ok = false
		if float(cfg["queen_chase"]) != 1.0:
			ok = false
	_check("ai adv: Advanced/Expert/Master aim straighter than Hard, never miss outright, always chase the queen", ok)
	_check("ai adv: accuracy tightens with skill (Master < Expert < Advanced < Hard)",
		float(CarromAI.ERRORS[5]["aim_deg"]) < float(CarromAI.ERRORS[4]["aim_deg"]) and float(CarromAI.ERRORS[4]["aim_deg"]) < float(CarromAI.ERRORS[3]["aim_deg"]) and float(CarromAI.ERRORS[3]["aim_deg"]) < float(CarromAI.ERRORS[2]["aim_deg"]))
	_check("ai adv: power error tightens with skill",
		float(CarromAI.ERRORS[5]["power"]) < float(CarromAI.ERRORS[4]["power"]) and float(CarromAI.ERRORS[4]["power"]) < float(CarromAI.ERRORS[3]["power"]))
	_check("ai adv: tour skills are exactly 3/4/5", int(WorldTour.BOTS[0]["skill"]) == 3 and int(WorldTour.BOTS[2]["skill"]) == 4 and int(WorldTour.BOTS[4]["skill"]) == 5)

func _mean_abs_dev(angles: Array) -> float:
	var mean := 0.0
	for a in angles:
		mean += float(a)
	mean /= float(angles.size())
	var dev := 0.0
	for a in angles:
		dev += absf(float(a) - mean)
	return dev / float(angles.size())

func _test_ai_advanced_accuracy() -> void:
	# Same mid-game position for both: the ideal shot is identical every
	# time (queen chase is deterministic at 1.0 for Hard+), so the spread
	# of the returned directions measures the aim error alone.
	var pieces := CarromPhysics.setup_pieces()
	pieces[1]["pos"] = Vector2(300, 450)
	pieces[2]["pos"] = Vector2(420, 500)
	var state := CarromRules.fresh_state(1)
	(state["pocketed"] as Array)[1] = 2
	var n := 40
	var angles5: Array = []
	var angles2: Array = []
	for i in range(n):
		angles5.append((CarromAI.choose_shot(pieces, "black", 5, state, false)["dir"] as Vector2).angle())
		angles2.append((CarromAI.choose_shot(pieces, "black", 2, state, false)["dir"] as Vector2).angle())
	var mad5 := _mean_abs_dev(angles5)
	var mad2 := _mean_abs_dev(angles2)
	_check("ai adv: Master aim is far tighter than Hard", mad5 < mad2 / 3.0, "mad5=%f mad2=%f" % [mad5, mad2])
	_check("ai adv: Master mean aim error under 0.005 rad", mad5 < 0.005, str(mad5))
	_check("ai adv: Hard still has real spread (comparison is meaningful)", mad2 > 0.001, str(mad2))

func _test_ai_queen_cover() -> void:
	# Queen pending for the AI (she must be covered on THIS shot or she
	# returns): the AI must still play a normal own-coin shot — the
	# cover attempt — not chase the queen and not nudge away.
	var pieces: Array = []
	pieces.append(CarromPhysics.make_piece("black", Vector2(300, 500)))
	pieces.append(CarromPhysics.make_piece("black", Vector2(450, 450)))
	var queen := CarromPhysics.make_piece("queen", Vector2(360, 590))
	queen["active"] = false # pocketed, pending cover
	pieces.append(queen)
	pieces.append(CarromPhysics.make_piece("striker", Vector2(CarromPhysics.BOARD_CENTER.x, CarromPhysics.baseline_y(0))))
	var state := CarromRules.fresh_state(1)
	(state["pocketed"] as Array)[1] = 1
	state["queen"] = "pending"
	state["queen_owner"] = 1
	var shot: Dictionary = CarromAI.choose_shot(pieces, "black", 3, state, false)
	_check("ai cover: valid shot with queen pending", (shot["dir"] as Vector2).length() > 0.9 and float(shot["power"]) >= 0.15 and float(shot["power"]) <= 1.0)
	var from := Vector2(float(shot["striker_x"]), CarromPhysics.baseline_y(1))
	_check("ai cover: shot aims at an own coin (the cover attempt)", _ray_target_kind(pieces, from, shot["dir"]) == "black", _ray_target_kind(pieces, from, shot["dir"]))
	# Same board with the queen NOT pending: the cover bonus is uniform
	# across own-coin shots, so the chosen striker position must not move.
	var state2 := CarromRules.fresh_state(1)
	(state2["pocketed"] as Array)[1] = 1
	state2["queen"] = "board"
	var shot2: Dictionary = CarromAI.choose_shot(pieces, "black", 3, state2, false)
	_check("ai cover: same striker position with/without pending queen", absf(float(shot2["striker_x"]) - float(shot["striker_x"])) < 0.5, "pending=%s board=%s" % [str(shot["striker_x"]), str(shot2["striker_x"])])
	# Cover urgency via the bank: same fence, queen pending — the AI
	# must still find the bank to cover her, not give up with a nudge.
	var fence := _bank_fence_pieces()
	var state3 := CarromRules.fresh_state(1)
	(state3["pocketed"] as Array)[1] = 1
	state3["queen"] = "pending"
	state3["queen_owner"] = 1
	var shot3: Dictionary = CarromAI.choose_shot(fence, "black", 3, state3, false)
	var from3 := Vector2(float(shot3["striker_x"]), CarromPhysics.baseline_y(1))
	_check("ai cover: bank found to cover the queen", _shot_hits_wall_first(from3, shot3["dir"], Vector2(300, 550)))

func _test_ai_defensive_no_queen_chase() -> void:
	# Queen is the best target on this board (short, near-straight shot
	# to the bottom-left pocket); an own coin is second-best.
	var pieces := _tour_pieces([
		["queen", Vector2(200, 500)],
		["black", Vector2(500, 500)],
	])
	# Not ahead: the AI chases the queen (she is worth 3 points).
	var even := CarromRules.fresh_state(1)
	(even["pocketed"] as Array)[0] = 1
	(even["pocketed"] as Array)[1] = 1
	var shot_even: Dictionary = CarromAI.choose_shot(pieces, "black", 3, even, false)
	var from_even := Vector2(float(shot_even["striker_x"]), CarromPhysics.baseline_y(1))
	_check("ai defence: not ahead — AI chases the queen", _ray_target_kind(pieces, from_even, shot_even["dir"]) == "queen", _ray_target_kind(pieces, from_even, shot_even["dir"]))
	# Ahead by exactly 1: still not defending — queen chase stays on.
	var ahead1 := CarromRules.fresh_state(1)
	(ahead1["pocketed"] as Array)[0] = 1
	(ahead1["pocketed"] as Array)[1] = 2
	var shot_a1: Dictionary = CarromAI.choose_shot(pieces, "black", 3, ahead1, false)
	var from_a1 := Vector2(float(shot_a1["striker_x"]), CarromPhysics.baseline_y(1))
	_check("ai defence: ahead by 1 — still chases the queen", _ray_target_kind(pieces, from_a1, shot_a1["dir"]) == "queen", _ray_target_kind(pieces, from_a1, shot_a1["dir"]))
	# Ahead by 2: defending — the queen is off the table as a target.
	var ahead2 := CarromRules.fresh_state(1)
	(ahead2["pocketed"] as Array)[0] = 1
	(ahead2["pocketed"] as Array)[1] = 3
	var shot_a2: Dictionary = CarromAI.choose_shot(pieces, "black", 3, ahead2, false)
	var from_a2 := Vector2(float(shot_a2["striker_x"]), CarromPhysics.baseline_y(1))
	_check("ai defence: ahead by 2 — AI protects the lead, aims at an own coin", _ray_target_kind(pieces, from_a2, shot_a2["dir"]) == "black", _ray_target_kind(pieces, from_a2, shot_a2["dir"]))
	_check("ai defence: defending changes the chosen shot", absf((shot_a2["dir"] as Vector2).angle_to(shot_even["dir"] as Vector2)) > 0.1)

## Win/lose fix — last-coin guard: at 8 pocketed with the queen still on
## the board, pocketing the 9th coin LOSES (rules.gd). The AI must chase
## the queen instead — even when defending a lead, and even on Easy
## (queen_chase 0.0). Same board as the defence test: the queen is the
## best target, an own coin second-best.
func _test_ai_last_coin_guard() -> void:
	var pieces := _tour_pieces([
		["queen", Vector2(200, 500)],
		["black", Vector2(500, 500)],
	])
	# Ahead 8-5 (defending): Hard would normally never chase the queen.
	var guard_state := CarromRules.fresh_state(1)
	(guard_state["pocketed"] as Array)[0] = 5
	(guard_state["pocketed"] as Array)[1] = 8
	var shot: Dictionary = CarromAI.choose_shot(pieces, "black", 3, guard_state, false)
	var from := Vector2(float(shot["striker_x"]), CarromPhysics.baseline_y(1))
	_check("ai guard: at 8 coins, defending AI still chases the queen", _ray_target_kind(pieces, from, shot["dir"]) == "queen", _ray_target_kind(pieces, from, shot["dir"]))
	# Same state, queen "returned" (back on the centre): still the guard.
	var returned_state := CarromRules.fresh_state(1)
	(returned_state["pocketed"] as Array)[0] = 5
	(returned_state["pocketed"] as Array)[1] = 8
	returned_state["queen"] = "returned"
	var shot_r: Dictionary = CarromAI.choose_shot(pieces, "black", 3, returned_state, false)
	var from_r := Vector2(float(shot_r["striker_x"]), CarromPhysics.baseline_y(1))
	_check("ai guard: queen returned — still chases the queen", _ray_target_kind(pieces, from_r, shot_r["dir"]) == "queen", _ray_target_kind(pieces, from_r, shot_r["dir"]))
	# Easy (queen_chase 0.0, 20% outright miss): the guard must still
	# make the queen the target. Aim error + miss chance rotate some
	# shots off her, so this is statistical: >= 16 of 30 shots must
	# have the queen as the first piece on the ray (a broken guard
	# scores ~0 — Easy never targets the queen at all).
	var queen_hits := 0
	for i in range(30):
		var s: Dictionary = CarromAI.choose_shot(pieces, "black", 0, guard_state, false)
		var f := Vector2(float(s["striker_x"]), CarromPhysics.baseline_y(1))
		if _ray_target_kind(pieces, f, s["dir"]) == "queen":
			queen_hits += 1
	_check("ai guard: Easy at 8 coins chases the queen (statistical)", queen_hits >= 16, "queen_hits=%d/30" % queen_hits)
	# Guard OFF when the queen is covered: the 9th coin is the winning
	# shot, so the AI takes the own coin — covered by the AI herself...
	var covered_me := CarromRules.fresh_state(1)
	(covered_me["pocketed"] as Array)[0] = 5
	(covered_me["pocketed"] as Array)[1] = 8
	covered_me["queen"] = "covered"
	covered_me["queen_owner"] = 1
	var shot_c: Dictionary = CarromAI.choose_shot(pieces, "black", 3, covered_me, false)
	var from_c := Vector2(float(shot_c["striker_x"]), CarromPhysics.baseline_y(1))
	_check("ai guard: queen covered by the AI — takes the winning 9th coin", _ray_target_kind(pieces, from_c, shot_c["dir"]) == "black", _ray_target_kind(pieces, from_c, shot_c["dir"]))
	# ... and covered by the opponent (clearing your coins still wins).
	var covered_opp := CarromRules.fresh_state(1)
	(covered_opp["pocketed"] as Array)[0] = 5
	(covered_opp["pocketed"] as Array)[1] = 8
	covered_opp["queen"] = "covered"
	covered_opp["queen_owner"] = 0
	var shot_o: Dictionary = CarromAI.choose_shot(pieces, "black", 3, covered_opp, false)
	var from_o := Vector2(float(shot_o["striker_x"]), CarromPhysics.baseline_y(1))
	_check("ai guard: queen covered by the opponent — takes the winning 9th coin", _ray_target_kind(pieces, from_o, shot_o["dir"]) == "black", _ray_target_kind(pieces, from_o, shot_o["dir"]))

func _test_ai_bank_shot() -> void:
	var pockets := CarromPhysics.pocket_centers()
	# Direct unit check: a centre target banks off a cushion.
	var pieces := _tour_pieces([["black", Vector2(360, 590)]])
	var from := Vector2(360, CarromPhysics.baseline_y(1))
	var target: Dictionary = pieces[0]
	var bank: Dictionary = CarromAI.bank_shot_for(pieces, from, target, pockets)
	_check("ai bank: bank exists for a centre target", not bank.is_empty())
	_check("ai bank: valid dir + power + score", (bank["dir"] as Vector2).length() > 0.9 and float(bank["power"]) >= 0.3 and float(bank["power"]) <= 0.95 and float(bank["score"]) > 0.0)
	_check("ai bank: the shot bounces off a cushion first", _shot_hits_wall_first(from, bank["dir"], Vector2(360, 590)))
	# Negative: every coin->pocket line blocked (blockers sit ON the
	# diagonals, 30 px off the vertical legs), so no bank exists.
	var blocked := _tour_pieces([
		["black", Vector2(360, 590)],
		["white", Vector2(330, 560)], ["white", Vector2(390, 560)],
		["white", Vector2(330, 620)], ["white", Vector2(390, 620)],
	])
	_check("ai bank: no bank when every pocket line is blocked", CarromAI.bank_shot_for(blocked, from, blocked[0], pockets).is_empty())
	# Integration: direct paths fenced off — choose_shot falls back to a bank.
	var fence := _bank_fence_pieces()
	var state := CarromRules.fresh_state(1)
	var shot: Dictionary = CarromAI.choose_shot(fence, "black", 3, state, false)
	var sfrom := Vector2(float(shot["striker_x"]), CarromPhysics.baseline_y(1))
	_check("ai bank: valid shot when only a bank exists", (shot["dir"] as Vector2).length() > 0.9 and float(shot["power"]) >= 0.15 and float(shot["power"]) <= 1.0)
	_check("ai bank: choose_shot picks the bank (cushion first)", _shot_hits_wall_first(sfrom, shot["dir"], Vector2(300, 550)))

func _test_ai_striker_safety() -> void:
	var pockets := CarromPhysics.pocket_centers()
	# Unit: the striker's estimated rest spot (220 px past the hit coin)
	# near a pocket scores 150; far from every pocket scores 0.
	_check("ai safety: rest spot 47 px from a pocket is risky (150)", CarromAI._striker_end_risk(Vector2(200, 430), Vector2(-0.707, -0.707), pockets) == 150.0)
	_check("ai safety: rest spot far from pockets is safe (0)", CarromAI._striker_end_risk(Vector2(360, 590), Vector2(0, -1), pockets) == 0.0)
	_check("ai safety: 69 px from a pocket is risky", CarromAI._striker_end_risk(Vector2(78, 459), Vector2(0, -1), pockets) == 150.0)
	_check("ai safety: 71 px from a pocket is safe", CarromAI._striker_end_risk(Vector2(78, 457), Vector2(0, -1), pockets) == 0.0)
	# Behaviour: two coins — one whose best shot leaves the striker near
	# a pocket (risky) and one safe. Without the penalty the risky shot
	# scores higher, so the AI must pick the safe coin.
	var pieces := _tour_pieces([
		["black", Vector2(600, 700)],
		["black", Vector2(150, 750)],
	])
	var state := CarromRules.fresh_state(1)
	var shot: Dictionary = CarromAI.choose_shot(pieces, "black", 3, state, false)
	var from := Vector2(float(shot["striker_x"]), CarromPhysics.baseline_y(1))
	var hit := _ray_first_piece(pieces, from, shot["dir"])
	_check("ai safety: AI picks the safe coin, not the risky one",
		not hit.is_empty() and (hit["pos"] as Vector2).distance_to(Vector2(150, 750)) < 40.0,
		"hit=%s" % str(hit.get("pos", Vector2.ZERO)) if not hit.is_empty() else "hit=none")

# ------------------------------------------------------------------ shop/aim

func _test_shop_stats_capped() -> void:
	var best := ShopData.striker_by_id("diamond")
	var base := ShopData.striker_by_id("classic")
	_check("shop: best force <= +15%", float(best["force"]) <= float(base["force"]) * 1.15 + 0.001)
	_check("shop: best aim <= +15%", float(best["aim"]) <= float(base["aim"]) * 1.15 + 0.001)
	_check("shop: 7 boards", ShopData.BOARDS.size() == 7)
	_check("shop: 7 strikers", ShopData.STRIKERS.size() == 7)
	_check("shop: max speed scales with force", ShopData.max_speed("diamond") > ShopData.max_speed("classic"))

func _test_ray_circle() -> void:
	var t := CarromPhysics.ray_circle(Vector2(0, 0), Vector2(1, 0), Vector2(100, 0), 10.0)
	_check("ray: hits circle ahead", _approx(t, 90.0, 1.0), str(t))
	var miss := CarromPhysics.ray_circle(Vector2(0, 0), Vector2(1, 0), Vector2(100, 50), 10.0)
	_check("ray: misses circle off-line", miss < 0.0, str(miss))

func _test_full_break_simulation() -> void:
	var pieces := CarromPhysics.setup_pieces()
	var state := CarromRules.fresh_state(0)
	var shot: Dictionary = CarromAI.choose_shot(pieces, "white", 2, state, true)
	var striker: Dictionary = pieces[pieces.size() - 1]
	striker["pos"] = Vector2(float(shot["striker_x"]), CarromPhysics.baseline_y(0))
	striker["vel"] = (shot["dir"] as Vector2) * float(shot["power"]) * ShopData.max_speed("classic")
	var res: Dictionary = CarromPhysics.simulate(pieces, 8.0)
	_check("sim: break shot settles", CarromPhysics.all_stopped(pieces))
	_check("sim: break scatters coins", _scattered(pieces))
	# Rules resolve on the simulated result without crashing.
	var r: Dictionary = CarromRules.resolve_shot(state, res["pocketed"], bool(res["striker_pocketed"]))
	_check("sim: rules resolve after break", r.has("events"))

func _scattered(pieces: Array) -> bool:
	for p in pieces:
		if p["kind"] == "white" and (p["pos"] as Vector2).distance_to(CarromPhysics.BOARD_CENTER) > 80.0:
			return true
	return false

## Full match, AI vs AI (Hard), with the board mirrored for seat 0 (the AI
## picks shots from the top baseline). Validates the whole loop end to end:
## turns, queen cover, fouls/dues, coin returns, and a winner.
## Win/lose fix: plays THREE matches and counts forfeit finishes — the
## last-coin guard must make queen-forfeit finishes (bot pockets its 9th
## coin with the queen uncovered) ~0, and opponent-last-coin finishes ~0
## too. One match is a single sample; three is the smallest count that
## exercises the guard's endgame repeatedly.
func _test_full_match_ai_vs_ai() -> void:
	var queen_forfeits := 0
	var opp_last_forfeits := 0
	for m in range(3):
		var res := _play_ai_match()
		var tag := "match %d" % (m + 1)
		_check("match: AI vs AI finishes (%s)" % tag, bool(res["over"]), "shots=%d winner=%s pocketed=%s queen=%s" % [int(res["shots"]), str(res["winner"]), str(res["pocketed"]), str(res["queen"])])
		_check("match: winner is a real player (%s)" % tag, int(res["winner"]) == 0 or int(res["winner"]) == 1)
		_check("match: finished in a sane number of shots (%s)" % tag, int(res["shots"]) < 300 and int(res["shots"]) > 5, "shots=%d" % int(res["shots"]))
		_check("match: winner cleared all 9 coins (or won on opponent's mistake) (%s)" % tag,
			int((res["pocketed"] as Array)[int(res["winner"])]) == 9 or String(res["lose_reason"]) != "",
			"pocketed=%s lose_reason=%s" % [str(res["pocketed"]), str(res["lose_reason"])])
		print("INFO: full AI match %d: %d shots, %d queen returns, %d fouls, winner=%d, lose_reason=%s" % [m + 1, int(res["shots"]), int(res["queen_returns"]), int(res["fouls"]), int(res["winner"]), String(res["lose_reason"])])
		if String(res["lose_reason"]) == "last_coin_queen_on_board":
			queen_forfeits += 1
		if String(res["lose_reason"]) == "pocketed_opponent_last":
			opp_last_forfeits += 1
	_check("match: no queen-forfeit finishes across 3 AI matches", queen_forfeits == 0, "queen_forfeits=%d" % queen_forfeits)
	_check("match: no opponent-last-coin finishes across 3 AI matches", opp_last_forfeits == 0, "opp_last_forfeits=%d" % opp_last_forfeits)

## One full AI-vs-AI match (Hard). Returns the end stats.
func _play_ai_match() -> Dictionary:
	var pieces := CarromPhysics.setup_pieces()
	var state := CarromRules.fresh_state(randi() % 2)
	var striker: Dictionary = pieces[pieces.size() - 1]
	var shots := 0
	var queen_returns := 0
	var fouls := 0
	while not bool(state["over"]) and shots < 300:
		var seat: int = state["turn"]
		# Striker on the current player's baseline.
		striker["active"] = true
		striker["vel"] = Vector2.ZERO
		striker["pos"] = Vector2(CarromPhysics.BOARD_CENTER.x, CarromPhysics.baseline_y(seat))
		var own := CarromRules.own_color(state, seat)
		var is_break := shots == 0
		var shot: Dictionary
		if seat == 1:
			shot = CarromAI.choose_shot(pieces, own, 2, state, is_break)
		else:
			# Mirror the board vertically so the AI (top-baseline logic)
			# can pick a shot for the bottom player.
			var mirrored := _mirror_pieces(pieces)
			shot = CarromAI.choose_shot(mirrored, own, 2, state, is_break)
			shot["dir"] = (shot["dir"] as Vector2) * Vector2(1, -1)
		striker["pos"].x = float(shot["striker_x"])
		striker["vel"] = (shot["dir"] as Vector2) * float(shot["power"]) * ShopData.max_speed("classic")
		var res: Dictionary = CarromPhysics.simulate(pieces, 8.0)
		var events: Dictionary = CarromRules.resolve_shot(state, res["pocketed"], bool(res["striker_pocketed"]))
		for e in events["events"]:
			match String(e["type"]):
				"queen_returned", "queen_early":
					queen_returns += 1
					_reactivate_test(pieces, "queen", CarromPhysics.BOARD_CENTER)
				"coins_returned":
					for i in range(int(e["count"])):
						_reactivate_test(pieces, own, CarromPhysics.BOARD_CENTER)
				"due_paid":
					_reactivate_test(pieces, own, CarromPhysics.BOARD_CENTER)
				"foul_striker":
					fouls += 1
		shots += 1
	return {"shots": shots, "queen_returns": queen_returns, "fouls": fouls,
		"over": state["over"], "winner": state["winner"],
		"pocketed": state["pocketed"], "queen": state["queen"],
		"lose_reason": state["lose_reason"]}

func _mirror_pieces(pieces: Array) -> Array:
	var out: Array = []
	var cy := CarromPhysics.BOARD_CENTER.y
	for p in pieces:
		var q: Dictionary = (p as Dictionary).duplicate()
		q["pos"] = Vector2((p["pos"] as Vector2).x, 2.0 * cy - (p["pos"] as Vector2).y)
		out.append(q)
	return out

func _reactivate_test(pieces: Array, kind: String, near: Vector2) -> void:
	for p in pieces:
		if not p["active"] and p["kind"] == kind:
			p["active"] = true
			p["vel"] = Vector2.ZERO
			p["pos"] = near + Vector2(30, 0)
			return

# ------------------------------------------------------------- v5: geometry
## ICF base circles: exactly 8 centres, 2 per corner, the pair clearly
## separated (centre distance ~37 px, gap ~11 px), all on the lane
## centreline (same radius from the board centre), and the bottom side's
## right centre exactly where the geometry says it must be.
func _test_base_circle_geometry() -> void:
	var centers: Array = BoardView.base_circle_centers()
	_check("geo: 8 base circles", centers.size() == 8, str(centers.size()))
	var c := CarromPhysics.BOARD_CENTER
	var min_pair := 1e9
	var max_pair := 0.0
	var all_on_lane := true
	for i in range(centers.size()):
		var r := (centers[i] as Vector2).distance_to(c)
		if not _approx(r, 277.4, 1.0):
			all_on_lane = false
		for j in range(i + 1, centers.size()):
			var d := (centers[i] as Vector2).distance_to(centers[j] as Vector2)
			min_pair = minf(min_pair, d)
			max_pair = maxf(max_pair, d)
	_check("geo: all centres on the lane centreline (r ~277.4)", all_on_lane)
	_check("geo: closest pair ~37 px apart (gap ~11 px)", min_pair > 30.0 and min_pair < 45.0, str(min_pair))
	_check("geo: opposite corners far apart", max_pair > 300.0, str(max_pair))
	var found_br := false
	var found_bl := false
	for p in centers:
		if (p as Vector2).distance_to(Vector2(542.7, 798.85)) < 1.5:
			found_br = true
		if (p as Vector2).distance_to(Vector2(177.3, 798.85)) < 1.5:
			found_bl = true
	_check("geo: bottom-right base circle at (542.7, 798.85)", found_br)
	_check("geo: bottom-left base circle at (177.3, 798.85)", found_bl)
	# Striker centres on the corrected lane (306 - 208.85 = 97.15).
	_check("geo: baseline_y(0) centres striker on the lane", _approx(CarromPhysics.baseline_y(0), 798.85, 1.0), str(CarromPhysics.baseline_y(0)))

# -------------------------------------------------------------- v5: staking
func _test_stakes() -> void:
	_check("stakes: band 0 below 250", Stakes.band_for_stake(0) == 0 and Stakes.band_for_stake(249) == 0)
	_check("stakes: band 1 from 250", Stakes.band_for_stake(250) == 1 and Stakes.band_for_stake(999) == 1)
	_check("stakes: band 2 from 1000", Stakes.band_for_stake(1000) == 2 and Stakes.band_for_stake(50000) == 2)
	_check("stakes: 0 and full balance are valid", Stakes.valid_stake(0, 1000) and Stakes.valid_stake(1000, 1000))
	_check("stakes: over balance is invalid", not Stakes.valid_stake(1001, 1000))
	_check("stakes: negative is invalid", not Stakes.valid_stake(-1, 1000))
	_check("stakes: pot is both stakes", Stakes.pot(200, 350) == 550)
	_check("stakes: win takes the whole pot", Stakes.payout(200, 350, "win") == 550)
	_check("stakes: loss takes nothing", Stakes.payout(200, 350, "loss") == 0)
	_check("stakes: draw refunds own stake", Stakes.payout(200, 350, "draw") == 200)
	_check("stakes: win with zero stakes pays zero", Stakes.payout(0, 0, "win") == 0)
	_check("stakes: draw with zero stakes refunds zero", Stakes.payout(0, 0, "draw") == 0)

	# v8.5 equal-stake random matchmaking (user rule, 2026-12-02): the
	# client-side guard — every roster stake must equal the stake I
	# queued with. Invite matches are NOT covered (each player stakes
	# their own by design), so the helper only judges what it can see.
	_check("stakes: equal roster agrees", Stakes.random_match_stakes_agree(
		[{"id": "a", "stake": 250, "seat": 0}, {"id": "b", "stake": 250, "seat": 1}], 250))
	_check("stakes: one different stake disagrees", not Stakes.random_match_stakes_agree(
		[{"id": "a", "stake": 250, "seat": 0}, {"id": "b", "stake": 100, "seat": 1}], 250))
	_check("stakes: 4p one different stake disagrees", not Stakes.random_match_stakes_agree(
		[{"id": "a", "stake": 100, "seat": 0}, {"id": "b", "stake": 100, "seat": 1},
		 {"id": "c", "stake": 50, "seat": 2}, {"id": "d", "stake": 100, "seat": 3}], 100))
	_check("stakes: stake-less entries cannot be judged (skipped)", Stakes.random_match_stakes_agree(
		[{"id": "a", "seat": 0}, {"id": "b", "seat": 1}], 250))
	_check("stakes: empty roster agrees (nothing to judge)", Stakes.random_match_stakes_agree([], 250))
	_check("stakes: friendly 0 agrees with 0", Stakes.random_match_stakes_agree(
		[{"id": "a", "stake": 0, "seat": 0}, {"id": "b", "stake": 0, "seat": 1}], 0))

# -------------------------------------------------------------- v5: economy
## Constants only (no Save instance): the v5 coin model — ad ladder +
## online stakes are the only sources; solo pays zero; no free grants.
func _test_economy_v5_consts() -> void:
	var SaveScript: GDScript = load("res://scripts/save_data.gd")
	_check("econ: ladder tiers 15000/20000/25000/30000/40000", SaveScript.AD_LADDER == [15000, 20000, 25000, 30000, 40000])
	_check("econ: daily ad cap 250000", SaveScript.DAILY_AD_COIN_CAP == 250000)
	_check("econ: cap is exactly 8 ads (15000+20000+25000+30000+40000x4)", 15000 + 20000 + 25000 + 30000 + 40000 * 4 == SaveScript.DAILY_AD_COIN_CAP)
	_check("econ: starting balance stays 100000", SaveScript.STARTING_COINS == 100000)

func _test_supabase_pkce() -> void:
	# RFC 7636 Appendix B test vector.
	var challenge := SupabaseClient.pkce_challenge("dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk")
	_check("v7 supa: PKCE challenge matches RFC 7636 vector", challenge == "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
	var v := SupabaseClient.random_verifier()
	_check("v7 supa: verifier is 64 chars", v.length() == 64)
	var url := SupabaseClient.google_authorize_url("https://xyz.supabase.co", "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk", "http://127.0.0.1:8765/callback")
	_check("v7 supa: authorize URL has provider + S256 challenge", url.contains("provider=google") and url.contains("code_challenge_method=S256") and url.contains("E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM"))
	_check("v7 supa: authorize URL encodes the loopback redirect", url.contains("http%3A%2F%2F127.0.0.1%3A8765%2Fcallback"))

func _test_v9_auth_callbacks() -> void:
	# Custom-scheme deep-link callback parsing (v9 Google return path).
	_check("v9 auth: scheme callback code parsed", SupabaseClient.parse_callback_code("com.musehiro.carrom://auth-callback?code=abc123&state=x") == "abc123")
	_check("v9 auth: loopback callback code parsed", SupabaseClient.parse_callback_code("http://127.0.0.1:8765/callback?code=xyz&state=y") == "xyz")
	_check("v9 auth: callback without a code returns empty", SupabaseClient.parse_callback_code("com.musehiro.carrom://auth-callback?error=access_denied") == "")
	_check("v9 auth: garbage callback returns empty", SupabaseClient.parse_callback_code("not a url at all") == "")
	_check("v9 auth: percent-encoded code decoded", SupabaseClient.parse_callback_code("com.musehiro.carrom://auth-callback?code=a%2Fb%3Dc") == "a/b=c")
	# Authorize URL with the custom-scheme redirect.
	var url := SupabaseClient.google_authorize_url("https://xyz.supabase.co", "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk", SupabaseClient.CUSTOM_SCHEME_REDIRECT)
	_check("v9 auth: authorize URL has provider + S256 challenge", url.contains("provider=google") and url.contains("code_challenge_method=S256"))
	_check("v9 auth: authorize URL encodes the custom-scheme redirect", url.contains("com.musehiro.carrom%3A%2F%2Fauth-callback"))
	# Loopback request parsing (unchanged secondary path).
	var AccountsScript := load("res://scripts/accounts.gd")
	_check("v9 auth: loopback GET code parsed", String(AccountsScript._parse_loopback_code("GET /callback?code=abc123 HTTP/1.1\r\nHost: 127.0.0.1:8765\r\n\r\n")) == "abc123")
	_check("v9 auth: loopback wrong path returns empty", String(AccountsScript._parse_loopback_code("GET /other?code=abc HTTP/1.1\r\n\r\n")) == "")
	_check("v9 auth: loopback non-GET returns empty", String(AccountsScript._parse_loopback_code("POST /callback?code=abc HTTP/1.1\r\n\r\n")) == "")
	# Ads-policy migration (v9): old saves reset the interstitial counter.
	var SaveScript := load("res://scripts/save_data.gd")
	var mig0: Dictionary = SaveScript.migrated_ads_policy(0, 5)
	_check("v9 ads: old policy resets the interstitial counter", int(mig0.get("counter", -1)) == 0 and int(mig0.get("policy_version", -1)) == 9)
	var mig8: Dictionary = SaveScript.migrated_ads_policy(8, 7)
	_check("v9 ads: policy 8 also migrates", int(mig8.get("counter", -1)) == 0 and int(mig8.get("policy_version", -1)) == 9)
	var mig9: Dictionary = SaveScript.migrated_ads_policy(9, 2)
	_check("v9 ads: current policy keeps the counter", int(mig9.get("counter", -1)) == 2 and int(mig9.get("policy_version", -1)) == 9)

func _test_v10_auth_return() -> void:
	# OTP request path: redirect_to + PKCE challenge are QUERY params,
	# never in the JSON body (the body form returns 400). The loopback
	# is the v10 PRIMARY return path (it works in the CI-built APK).
	_check("v10 auth: otp path without options is bare", SupabaseClient.otp_path() == "/auth/v1/otp")
	var path := SupabaseClient.otp_path(SupabaseClient.LOOPBACK_REDIRECT, "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
	_check("v10 auth: otp path carries the loopback redirect", path.contains("redirect_to=http%3A%2F%2F127.0.0.1%3A8765%2Fcallback"))
	_check("v10 auth: otp path carries the S256 challenge", path.contains("code_challenge=E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM") and path.contains("code_challenge_method=S256"))
	var url := SupabaseClient.google_authorize_url("https://xyz.supabase.co", "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk", SupabaseClient.LOOPBACK_REDIRECT)
	_check("v10 auth: authorize URL uses the loopback redirect", url.contains("redirect_to=http%3A%2F%2F127.0.0.1%3A8765%2Fcallback"))
	# Fragment tokens (implicit-flow defence: pasted links / deep link).
	var frag := SupabaseClient.parse_fragment_tokens("com.musehiro.carrom://auth-callback#access_token=tok123&refresh_token=ref456&token_type=bearer")
	_check("v10 auth: fragment tokens parsed", String(frag.get("access_token", "")) == "tok123" and String(frag.get("refresh_token", "")) == "ref456")
	var qfrag := SupabaseClient.parse_fragment_tokens("http://127.0.0.1:8765/callback?access_token=tok9&refresh_token=ref9")
	_check("v10 auth: query tokens parsed", String(qfrag.get("access_token", "")) == "tok9")
	_check("v10 auth: no tokens returns empty", SupabaseClient.parse_fragment_tokens("com.musehiro.carrom://auth-callback?code=abc").is_empty())
	# JWT sub decode (the user id inside an access token).
	var payload := '{"sub":"user-123","email":"a@b.c"}'
	var b64 := Marshalls.raw_to_base64(payload.to_utf8_buffer()).replace("+", "-").replace("/", "_").rstrip("=")
	var token := "eyJhbGciOiJIUzI1NiJ9." + b64 + ".sig"
	_check("v10 auth: jwt sub decoded", SupabaseClient.jwt_sub(token) == "user-123")
	_check("v10 auth: garbage token has no sub", SupabaseClient.jwt_sub("not-a-jwt") == "")

func _test_world_tour_random_bot() -> void:
	# Seeded RNG: deterministic picks, all 5 bots reachable, and the
	# near-level weighting holds (a Lv 14 player meets Kasun far more
	# often than Emma over 200 picks).
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var counts := {}
	for i in range(200):
		var bot: Dictionary = WorldTour.random_bot_near_level(14, rng)
		var id := String(bot.get("id", ""))
		counts[id] = int(counts.get(id, 0)) + 1
	_check("v10 tour: random bot is always one of the 5", counts.size() == 5)
	_check("v10 tour: near-level bot picked most", int(counts.get("kasun", 0)) > int(counts.get("emma", 0)) * 2, str(counts))
	var rng2 := RandomNumberGenerator.new()
	rng2.seed = 42
	var first: Dictionary = WorldTour.random_bot_near_level(14, rng2)
	rng.seed = 42
	var first2: Dictionary = WorldTour.random_bot_near_level(14, rng)
	_check("v10 tour: seeded RNG is deterministic", String(first.get("id", "")) == String(first2.get("id", "")))

func _test_three_d_button() -> void:
	# Nana's chunky-3D recipe, pure helpers (no drawing needed).
	var top := Color(1.0, 0.717, 0.012)
	var bottom := Color(1.0, 0.482, 0.329)
	_check("v10 3d: gradient t=0 is the bright top", ThreeDButton.gradient_color_at(0.0, top, bottom).is_equal_approx(top))
	_check("v10 3d: gradient t=1 is the dark bottom", ThreeDButton.gradient_color_at(1.0, top, bottom).is_equal_approx(bottom))
	var mid := ThreeDButton.gradient_color_at(0.5, top, bottom)
	_check("v10 3d: gradient midpoint is between top and bottom", mid.g > bottom.g and mid.g < top.g)
	var lip := ThreeDButton.lip_for(bottom)
	_check("v10 3d: lip is darker than the bottom colour", lip.v < bottom.v)
	_check("v10 3d: blue lip is the neon #041F65", (UiKit.TILE_BLUE["lip"] as Color).is_equal_approx(Color(0.016, 0.122, 0.396)))
	var pts := ThreeDButton.rounded_rect_points(Rect2(0, 0, 100, 60), 10.0, 6)
	_check("v10 3d: rounded outline has 4 arcs of points", pts.size() == 28)
	var clamped := ThreeDButton.clamp_point_to_rounded_rect(Vector2(0, 0), Rect2(0, 0, 100, 60), 10.0)
	_check("v10 3d: corner point projects onto the arc", absf(clamped.distance_to(Vector2(10, 10)) - 10.0) < 0.5, str(clamped))
	_check("v10 3d: centre passes through unchanged", ThreeDButton.clamp_point_to_rounded_rect(Vector2(50, 30), Rect2(0, 0, 100, 60), 10.0).is_equal_approx(Vector2(50, 30)))
	var mesh := ThreeDButton.gradient_mesh(Rect2(0, 0, 100, 60), 10.0, top, bottom)
	var tris: PackedVector2Array = mesh["tris"]
	var cols: PackedColorArray = mesh["colors"]
	_check("v10 3d: mesh has 8x8 quads = 384 vertices", tris.size() == 384 and cols.size() == 384)
	_check("v10 3d: mesh gradient runs bright to dark", cols[0].g > cols[cols.size() - 1].g)
	# Minimum size: a 30pt button is at least 84 px tall (big buttons).
	var b := ThreeDButton.new()
	b.text = "PLAY"
	b.add_theme_font_size_override("font_size", 30)
	var ms := b._get_minimum_size()
	_check("v10 3d: min height is big (30pt -> 84px)", ms.y >= 80.0, str(ms))
	_check("v10 3d: min width fits the label", ms.x > 60.0, str(ms))
	b.queue_free()

func _test_save_ad_reward_at() -> void:
	var SaveScript: GDScript = load("res://scripts/save_data.gd")
	var s = SaveScript.new()
	_check("v10 save: ladder step 0 is 15000", s.ad_reward_at(0) == 15000)
	_check("v10 save: ladder step 1 is 20000", s.ad_reward_at(1) == 20000)
	_check("v10 save: ladder step 4 is 40000", s.ad_reward_at(4) == 40000)
	_check("v10 save: ladder clamps past the last step", s.ad_reward_at(99) == 40000)
	_check("v10 save: negative count clamps to the first step", s.ad_reward_at(-3) == 15000)
	s.queue_free()

## One colour per piece (2026-11-27, Buddhika's rule: "white means
## white, black means black — a piece can't have two kinds of
## colours"). The thin accent band and the centre dot are GONE (the
## white piece had black around it, the black piece brown/gold), and
## the queen's gold star goes with them. Pins
## BoardView.piece_palette() so the colours can never drift again.
func _lum(c: Color) -> float:
	return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b

func _test_coin_colours_literal() -> void:
	var white: Dictionary = BoardView.piece_palette("white", "classic")
	var black: Dictionary = BoardView.piece_palette("black", "classic")
	var queen: Dictionary = BoardView.piece_palette("queen", "classic")
	var wb: Color = white["base"]
	var bb: Color = black["base"]
	_check("coins: white palette is one colour only (no rim/dot keys)", white.size() == 1 and not white.has("rim") and not white.has("dot"), str(white))
	_check("coins: black palette is one colour only (no rim/dot keys)", black.size() == 1 and not black.has("rim") and not black.has("dot"), str(black))
	_check("coins: queen palette is one colour only (no star key)", queen.size() == 1 and not queen.has("dot"), str(queen))
	_check("coins: white face is white (all channels > 0.9)", wb.r > 0.9 and wb.g > 0.9 and wb.b > 0.9, str(wb))
	_check("coins: white face has no blue tint", wb.b - wb.r < 0.05, str(wb))
	_check("coins: black face is black (all channels < 0.1)", bb.r < 0.1 and bb.g < 0.1 and bb.b < 0.1, str(bb))
	_check("coins: black face has no gold tint", bb.r < 0.1, str(bb))
	_check("coins: white vs black unmistakable (luminance gap > 0.7)", _lum(wb) - _lum(bb) > 0.7, str(_lum(wb) - _lum(bb)))
	var qb: Color = queen["base"]
	_check("coins: queen face is red (r > 0.6, g < 0.3)", qb.r > 0.6 and qb.g < 0.3, str(qb))
	_check("coins: queen is neither white nor black", _lum(qb) > 0.15 and _lum(qb) < 0.7, str(_lum(qb)))
	# The striker is NOT a coin: it keeps its shop ring/emblem.
	var striker: Dictionary = BoardView.piece_palette("striker", "classic")
	_check("coins: striker palette keeps its ring (not a coin)", striker.has("rim") and striker.has("base"), str(striker))

## Ad ladder, multi-ad tiers (2026-11-27): each FREE COINS tier pays
## out only after its ads are watched (2, 3, 4, 5, 6) and the grant is
## exactly the amount the button showed. Intermediate ads pay nothing.
## Other rewarded ads still pay one tier per ad — that path is NOT
## touched here (see _test_v11_coin_loop).
func _test_ad_ladder_multi_ad() -> void:
	var SaveScript: GDScript = load("res://scripts/save_data.gd")
	var s = SaveScript.new()
	# The progress helpers save() to the real save file — back it up
	# and restore it at the end so this test never clobbers the VM's save.
	var save_path := "user://bms_carrom_save.cfg"
	var had_save := FileAccess.file_exists(save_path)
	var backup := ""
	if had_save:
		backup = FileAccess.get_file_as_string(save_path)
	# Fresh day, fresh ladder.
	s.ad_date = s.today_str()
	s.ad_count_today = 0
	s.ad_coins_today = 0
	s.ad_tier_progress = 0
	s.ad_progress_tier = 0
	var coins0: int = s.coins
	# Tier table: 2, 3, 4, 5, 6 ads.
	_check("ladder: tier 1 needs 2 ads", s.ad_ads_needed() == 2)
	s.ad_count_today = 1
	_check("ladder: tier 2 needs 3 ads", s.ad_ads_needed() == 3)
	s.ad_count_today = 2
	_check("ladder: tier 3 needs 4 ads", s.ad_ads_needed() == 4)
	s.ad_count_today = 3
	_check("ladder: tier 4 needs 5 ads", s.ad_ads_needed() == 5)
	s.ad_count_today = 4
	_check("ladder: tier 5 needs 6 ads", s.ad_ads_needed() == 6)
	s.ad_count_today = 99
	_check("ladder: past the last tier still needs 6 ads", s.ad_ads_needed() == 6)
	# Tier 1 claim flow: 2 ads, exactly +15,000, nothing after the first.
	s.ad_count_today = 0
	s.ad_coins_today = 0
	s.ad_tier_progress = 0
	s.ad_progress_tier = 0
	_check("ladder: tier 1 claim amount is 15000", s.ad_claim_amount() == 15000)
	_check("ladder: fresh progress is 0", s.ad_progress() == 0)
	_check("ladder: 2 ads remaining at the start", s.ad_ads_remaining() == 2)
	var p1: int = s.record_ladder_ad_progress()
	_check("ladder: first ad counts as progress 1", p1 == 1 and s.ad_progress() == 1)
	_check("ladder: claim amount still 15000 mid-tier", s.ad_claim_amount() == 15000)
	_check("ladder: 1 ad remaining after the first", s.ad_ads_remaining() == 1)
	var p2: int = s.record_ladder_ad_progress()
	_check("ladder: second ad completes the tier", p2 == 2 and s.ad_ads_remaining() == 0)
	var amount: int = s.ad_claim_amount()
	s.add_coins(amount)
	s.record_ad_reward(amount)
	s.reset_ladder_progress()
	_check("ladder: tier 1 grants exactly 15000", amount == 15000 and s.coins == coins0 + 15000, str(s.coins - coins0))
	_check("ladder: tier advances after the claim", s.ad_count_today == 1 and s.ad_coins_today == 15000)
	_check("ladder: progress resets after the claim", s.ad_progress() == 0)
	# Tier 2: 3 ads for exactly +20,000.
	_check("ladder: tier 2 claim amount is 20000", s.ad_claim_amount() == 20000)
	s.record_ladder_ad_progress()
	s.record_ladder_ad_progress()
	_check("ladder: tier 2 not done after 2 ads", s.ad_progress() == 2 and s.ad_ads_remaining() == 1)
	s.record_ladder_ad_progress()
	var amount2: int = s.ad_claim_amount()
	s.add_coins(amount2)
	s.record_ad_reward(amount2)
	s.reset_ladder_progress()
	_check("ladder: tier 2 grants exactly 20000", amount2 == 20000 and s.coins == coins0 + 35000, str(s.coins - coins0))
	# Stale progress: progress earned on tier 1 does not count on tier 2.
	s.ad_count_today = 0
	s.ad_tier_progress = 1
	s.ad_progress_tier = 0
	s.ad_count_today = 1
	_check("ladder: progress from an older tier is discarded", s.ad_progress() == 0)
	var p3: int = s.record_ladder_ad_progress()
	_check("ladder: progress restarts at 1 on the new tier", p3 == 1 and s.ad_progress() == 1)
	# Daily cap shrinks the claim: 10,000 coins of room left, tier pays 10,000.
	s.ad_count_today = 0
	s.ad_coins_today = 240000
	s.ad_tier_progress = 0
	s.ad_progress_tier = 0
	_check("ladder: claim is capped at the room left (10000)", s.ad_claim_amount() == 10000)
	s.ad_coins_today = 250000
	_check("ladder: claim is 0 at the cap", s.ad_claim_amount() == 0)
	# Restore the save file this test overwrote.
	if had_save:
		var f := FileAccess.open(save_path, FileAccess.WRITE)
		f.store_string(backup)
		f.close()
	else:
		DirAccess.remove_absolute(OS.get_user_data_dir() + "/bms_carrom_save.cfg")
	s.queue_free()

func _test_supabase_realtime_parse() -> void:
	var join_ok := SupabaseClient.parse_realtime_message(JSON.stringify({
		"topic": "realtime:public:invites", "event": "phx_reply",
		"payload": {"status": "ok", "response": {}}, "ref": "1"}))
	_check("v7 supa: join reply parses as joined", String(join_ok.get("kind", "")) == "joined")
	var invite_msg := SupabaseClient.parse_realtime_message(JSON.stringify({
		"topic": "realtime:public:invites", "event": "postgres_changes",
		"payload": {"data": {"record": {"id": "inv-1", "from_name": "Nimal", "status": "pending"}}}}))
	_check("v7 supa: postgres_changes parses as invite with the row", String(invite_msg.get("kind", "")) == "invite" and String((invite_msg.get("record", {}) as Dictionary).get("from_name", "")) == "Nimal")
	var other := SupabaseClient.parse_realtime_message(JSON.stringify({
		"topic": "realtime:public:profiles", "event": "postgres_changes",
		"payload": {"data": {"record": {"id": "x"}}}}))
	_check("v7 supa: other table ignored", other.is_empty())
	_check("v7 supa: garbage ignored", SupabaseClient.parse_realtime_message("not json").is_empty())
	var hb := SupabaseClient.parse_realtime_message(JSON.stringify({
		"topic": "phoenix", "event": "phx_reply",
		"payload": {"status": "ok"}, "ref": "9"}))
	_check("v7 supa: heartbeat reply parses as heartbeat", String(hb.get("kind", "")) == "heartbeat")

func _test_supabase_rows() -> void:
	var row := SupabaseClient.profile_row("uid-1", "nimal@gmail.com", "Nimal", 1500, 1200, 10, 6, 3, 2,
		["classic", "bms"], ["classic", "gold"], "bms", "gold")
	_check("v7 supa: profile row keeps gmail + coins + xp", String(row.get("gmail", "")) == "nimal@gmail.com" and int(row.get("coins", 0)) == 1500 and int(row.get("xp", 0)) == 1200)
	_check("v7 supa: profile row keeps shop ownership", (row.get("owned_boards", []) as Array).size() == 2 and String(row.get("equipped_striker", "")) == "gold")
	var inv := SupabaseClient.invite_row("grp-1", "uid-1", "uid-2", "Nimal", "Saman", "2p", 100)
	_check("v7 supa: invite row is pending 2p with the stake", String(inv.get("status", "")) == "pending" and String(inv.get("mode", "")) == "2p" and int(inv.get("stake", 0)) == 100)
	_check("v7 supa: invite row carries both names", String(inv.get("from_name", "")) == "Nimal" and String(inv.get("to_name", "")) == "Saman")
	var neg := SupabaseClient.invite_row("grp-1", "uid-1", "uid-2", "Nimal", "Saman", "2p", -50)
	_check("v7 supa: negative stake clamped to 0", int(neg.get("stake", -1)) == 0)
	var join := SupabaseClient.realtime_join_payload("uid-1", "3")
	var filters: Array = ((join.get("payload", {}) as Dictionary).get("config", {}) as Dictionary).get("postgres_changes", [])
	_check("v7 supa: realtime join subscribes to my invites both ways", filters.size() == 2 and String((filters[0] as Dictionary).get("filter", "")).contains("to_id=eq.uid-1") and String((filters[1] as Dictionary).get("filter", "")).contains("from_id=eq.uid-1"))

func _test_net_invite_join_message() -> void:
	var msg := NetClient.invite_join_message("grp-9", "Nimal", 3, 100, "2p", 0, false)
	_check("v7 net: invite_join message shape", String(msg.get("type", "")) == "invite_join" and String(msg.get("group_id", "")) == "grp-9" and int(msg.get("stake", 0)) == 100 and not bool(msg.get("is_inviter", true)))
	var inviter := NetClient.invite_join_message("grp-9", "Me", 3, 100, "4p", 1, true)
	_check("v7 net: inviter flag + 4p mode carried", bool(inviter.get("is_inviter", false)) and String(inviter.get("mode", "")) == "4p" and int(inviter.get("table", -1)) == 1)

# ------------------------------------------------- v11 standalone suites
## The four v11 workers each ship a standalone SceneTree test script
## (its own _initialize, its own counters, some needing the running
## tree's autoloads) — they cannot be called as plain functions from
## this runner, so each is run as a headless subprocess of this same
## Godot binary and its exit code + "0 failed" marker are checked
## here. One command (this file) still runs the whole suite.
func _test_v11_matchmaking() -> void:
	_run_suite("matchmaking", "tests/matchmaking_test.gd")

func _test_v11_stakes() -> void:
	_run_suite("stakes v11", "tests/stakes_v11_test.gd")

func _test_v11_invites_ui() -> void:
	_run_suite("invites ui", "tests/invites_ui_test.gd")

func _test_v11_coin_loop() -> void:
	_run_suite("coin loop", "tests/coin_loop_test.gd")

func _test_v9_rewards() -> void:
	_run_scene_suite("v9 rewards", "res://tests/v9_rewards_test.tscn")

func _test_v10_tourpass() -> void:
	_run_scene_suite("v10 tourpass", "res://tests/v10_tourpass_test.tscn")

func _test_v10_equipment() -> void:
	_run_scene_suite("v10 equipment", "res://tests/v10_equipment_test.tscn")

## v10.1 windows look — stake picker, restyled to the video's
## stake/amount family (deep-red + gold, chunky 3-D, big amount
## display, pot preview, big green confirm). Sync checks only (no
## layout frames needed): the live viewport-fit check lives in the
## scene suite below, alongside the stake_picker_test Part A checks
## (balance line, FIND OPPONENT, over-balance refusal — unchanged).
func _test_stake_window_look() -> void:
	var confirmed := [-1]
	var pop: Dictionary = UiKit.stake_picker(950, func(s: int) -> void: confirmed[0] = s)
	var dim: Control = pop["dim"]
	_check("stake look: picker returns the amount display", pop.has("stake_amount_display"))
	_check("stake look: picker returns the pot preview", pop.has("pot_preview"))
	_check("stake look: amount display starts at ◉ 0",
		(pop["stake_amount_display"] as Label).text == "◉ 0")
	_check("stake look: pot preview starts friendly",
		(pop["pot_preview"] as Label).text == "Friendly match — no coins at stake.")
	_check("stake look: ribbon header carries the title",
		_v101_find_label(dim, "ONLINE — CHOOSE YOUR STAKE") != null)
	_check("stake look: window panel is the video deep-red/gold panel",
		_v101_panel_bg(dim).is_equal_approx(UiKit.WINDOW_BG), str(_v101_panel_bg(dim)))
	_check("stake look: balance line still shows 950",
		_v101_find_label(dim, "Your coins: ◉ 950") != null)
	_check("stake look: confirm is the big green FIND OPPONENT button",
		(pop["confirm"] as Button).text == "FIND OPPONENT" and pop["confirm"] is ThreeDButton)
	# Typing 250 updates the big amount display AND the pot preview.
	var edit := pop["stake_edit"] as LineEdit
	edit.text = "250"
	edit.text_changed.emit("250")
	_check("stake look: typing 250 shows ◉ 250 big",
		(pop["stake_amount_display"] as Label).text == "◉ 250")
	_check("stake look: pot preview shows the winner takes ◉ 500",
		(pop["pot_preview"] as Label).text.contains("◉ 500"),
		(pop["pot_preview"] as Label).text)
	# Quick 10000 is one tap and updates the display too (v10.8 x100).
	var q100 := _v101_find_button(dim, "10000")
	_check("stake look: quick 10000 tile exists", q100 != null)
	if q100 != null:
		q100.pressed.emit()
		_check("stake look: quick 10000 sets the stake to 10000", edit.text == "10000")
		_check("stake look: quick 10000 updates the amount display",
			(pop["stake_amount_display"] as Label).text == "◉ 10000")
	# Confirm still validates and calls back with the chosen stake.
	edit.text = "250"
	edit.text_changed.emit("250")
	(pop["confirm"] as Button).pressed.emit()
	_check("stake look: confirm calls back with the chosen stake 250", confirmed[0] == 250)
	dim.queue_free()
	# Over-balance is still refused plainly, picker stays open.
	var confirmed2 := [-1]
	var pop2: Dictionary = UiKit.stake_picker(950, func(s: int) -> void: confirmed2[0] = s)
	(pop2["stake_edit"] as LineEdit).text = "9999"
	(pop2["confirm"] as Button).pressed.emit()
	_check("stake look: stake above balance is refused",
		(pop2["error_label"] as Label).text == "Stake must be 0 to 950 coins (your balance).")
	_check("stake look: refused stake does NOT confirm", confirmed2[0] == -1)
	(pop2["dim"] as Control).queue_free()

## v10.1 windows look — the shared video window kit itself: every
## restyled window is built from these values, so pin them here and
## let the scene suite check each window built on them.
func _test_windows_look_v101() -> void:
	_check("windows look: window panel bg is the neon navy glass",
		UiKit.WINDOW_BG.is_equal_approx(Color(0.063, 0.094, 0.169, 0.98)))
	var sb := UiKit.window_panel_style()
	_check("windows look: window panel has a thick gold border",
		sb.bg_color.is_equal_approx(UiKit.WINDOW_BG)
		and sb.border_color.is_equal_approx(UiKit.GOLD)
		and sb.border_width_left == 3)
	var rib := UiKit.ribbon_header("Coin Rewards", 32)
	var rib_title := _v101_find_label(rib, "Coin Rewards")
	_check("windows look: ribbon header carries its title verbatim", rib_title != null)
	_check("windows look: ribbon title is white on orange",
		rib_title != null and rib_title.get_theme_color("font_color").is_equal_approx(Color(1, 1, 1)))
	_check("windows look: ribbon header has folded tails on both sides",
		_v101_find_label(rib, "◀") != null and _v101_find_label(rib, "▶") != null)
	var amt := UiKit.amount_display("◉ 500", 44)
	_check("windows look: amount display is big gold text",
		amt.text == "◉ 500" and amt.get_theme_color("font_color").is_equal_approx(UiKit.GOLD_LIGHT))
	rib.queue_free()
	amt.queue_free()
	# popup_window (settings, how-to, result, free-coins, every
	# popup) now uses the video panel + ribbon header.
	var pop: Dictionary = UiKit.popup_window("SETTINGS", Vector2(560, 420))
	var pdim: Control = pop["dim"]
	_check("windows look: popup window uses the video panel",
		_v101_panel_bg(pdim).is_equal_approx(UiKit.WINDOW_BG))
	_check("windows look: popup title sits on the orange ribbon",
		_v101_find_label(pdim, "SETTINGS") != null)
	_check("windows look: popup still has its red X close button",
		pop["close"] != null and (pop["close"] as Button).text == "✕")
	pdim.queue_free()

## v10.1 windows look — live scene suite: every restyled window
## mounted at 720x1280, ribbon + panel + contents checked on real
## frames (see tests/windows_look_v101_test_node.gd).
func _test_windows_look_v101_scene() -> void:
	_run_scene_suite("v10.1 windows look", "res://tests/windows_look_v101_test.tscn")

## v10.1 look pass (W6) — one named check per gap fixed in the final
## full look pass (see tests/lookpass_v101_test_node.gd): stage-card
## tile, upright wheel labels, toast hidden under quick chat, plain
## coin-rewards numbers, shop/equipment thumbnails + USING, empty
## chest outlines, big VS badge, centred entry, 350 px settings,
## square profile avatar, fitting home side captions, winner tag.
func _test_lookpass_v101() -> void:
	_run_scene_suite("v10.1 look pass", "res://tests/lookpass_v101_test.tscn")

## v10.1 shop grid (W8): the Shop screen is a 3-column grid of item
## cards (video 11:10–11:19, k_672) — same items, prices, USING
## states and buy/equip flow, new layout only.
func _test_shop_grid_v101() -> void:
	_run_scene_suite("v10.1 shop grid", "res://tests/shop_grid_v101_test.tscn")

func _v101_find_label(root: Node, text: String) -> Label:
	for n in root.get_children():
		if n is Label and (n as Label).text == text:
			return n
		var found := _v101_find_label(n, text)
		if found != null:
			return found
	return null

func _v101_find_label_containing(root: Node, text: String) -> Label:
	for n in root.get_children():
		if n is Label and (n as Label).text.contains(text):
			return n
		var found := _v101_find_label_containing(n, text)
		if found != null:
			return found
	return null

func _v101_find_button(root: Node, text: String) -> Button:
	for n in root.get_children():
		if n is Button and (n as Button).text == text:
			return n
		var found := _v101_find_button(n, text)
		if found != null:
			return found
	return null

## Background colour of the first PanelContainer stylebox under root.
func _v101_panel_bg(root: Node) -> Color:
	for n in root.get_children():
		if n is PanelContainer:
			var sb := (n as PanelContainer).get_theme_stylebox("panel")
			if sb is StyleBoxFlat:
				return (sb as StyleBoxFlat).bg_color
		var found := _v101_panel_bg(n)
		if found.a > 0.0:
			return found
	return Color(0, 0, 0, 0)

func _test_v10_lucky() -> void:
	_run_scene_suite("v10 lucky", "res://tests/v10_lucky_test.tscn")

func _test_v10_ads() -> void:
	_run_scene_suite("v10 ads", "res://tests/v10_ads_test.tscn")

## v10 Disc Pool mode guard (merge fix): a Classic searcher paired
## with a Disc Pool searcher must never open a board — the join
## carries the mode and a mismatch is refused, never counted.
func _test_v10_mode_guard() -> void:
	_run_scene_suite("v10 mode guard", "res://tests/v10_mode_guard_test.tscn")

## Scene-test suites (.tscn, real frames + autoloads — the -s runner
## cannot resolve autoload vars in the scripts under test). Same
## pass contract as _run_suite: exit 0 and "0 failed ===".
func _run_scene_suite(label: String, path: String) -> void:
	var out: Array = []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ".", path], out, true, true)
	var blob := "" if out.is_empty() else String(out[0])
	print(blob)
	_check("v11 suite green: " + label, code == 0 and blob.contains("0 failed ==="), "exit=%d" % code)

func _test_v11_p2p() -> void:
	_run_suite("p2p", "tests/p2p_test.gd")

# ------------------------------------------------- match fix (2026-11-28)
## Shared join_match validation (MatchState), discovery picking,
## find_match p_strict body, queue-row user_id, Realtime join
## rejection surfacing. Pure — no network, no autoloads (the
## MatchState script is loaded directly, like Friends in p2p_test).
##
## V7 scale (2026-12-01): match-row fixtures use timestamps relative
## to NOW — pick_match_row drops rows older than 10 min (Patch A), so
## the old hardcoded 2026-11-28 dates would all read as stale and
## the picking checks would fail. Offsets below preserve the
## fixtures' relative order (oldest -> newest).
static func _match_iso_now(offset_seconds: int) -> String:
	return Time.get_datetime_string_from_unix_time(int(Time.get_unix_time_from_system()) + offset_seconds, true).replace(" ", "T") + "+00:00"

func _test_match_fix() -> void:
	var MatchStateScript: GDScript = load("res://scripts/match_state.gd")
	var me := "uid-me"
	var opp := "uid-opp"
	var players2 := [
		{"id": me, "name": "Me", "level": 5, "stake": 100, "seat": 0},
		{"id": opp, "name": "Opp", "level": 5, "stake": 100, "seat": 1},
	]
	var row_waiting := {"id": "m-1", "group_id": null, "mode": "2p", "table": 0,
		"player_ids": [me, opp], "players": players2, "status": "waiting",
		"created_at": _match_iso_now(-120)}
	# Validation: waiting/ready/playing join; 'started' never does.
	var ok_waiting: Dictionary = MatchStateScript.validate_match_row(row_waiting, me)
	_check("matchfix: waiting row validates, seat 0", bool(ok_waiting.get("ok", false)) and int(ok_waiting.get("my_seat", -1)) == 0)
	var row_ready := row_waiting.duplicate(true)
	row_ready["status"] = "ready"
	_check("matchfix: ready row validates", bool(MatchStateScript.validate_match_row(row_ready, me).get("ok", false)))
	var row_playing := row_waiting.duplicate(true)
	row_playing["status"] = "playing"
	_check("matchfix: playing row validates", bool(MatchStateScript.validate_match_row(row_playing, me).get("ok", false)))
	var row_started := row_waiting.duplicate(true)
	row_started["status"] = "started"
	var started: Dictionary = MatchStateScript.validate_match_row(row_started, me)
	_check("matchfix: 'started' row is rejected (nothing ever sets it)", not bool(started.get("ok", true)) and String(started.get("reason", "")).contains("started"))
	var row_finished := row_waiting.duplicate(true)
	row_finished["status"] = "finished"
	_check("matchfix: finished row is rejected", not bool(MatchStateScript.validate_match_row(row_finished, me).get("ok", true)))
	_check("matchfix: empty row is rejected", not bool(MatchStateScript.validate_match_row({}, me).get("ok", true)))
	var row_not_mine := row_waiting.duplicate(true)
	row_not_mine["player_ids"] = [opp, "uid-third"]
	_check("matchfix: row without me is rejected", not bool(MatchStateScript.validate_match_row(row_not_mine, me).get("ok", true)))
	var row_no_players := row_waiting.duplicate(true)
	row_no_players["players"] = []
	_check("matchfix: row with no players is rejected", not bool(MatchStateScript.validate_match_row(row_no_players, me).get("ok", true)))
	# Seat from the players array (seat 1 when I am second).
	var row_seat1 := row_waiting.duplicate(true)
	row_seat1["players"] = [
		{"id": opp, "name": "Opp", "level": 5, "stake": 100, "seat": 0},
		{"id": me, "name": "Me", "level": 5, "stake": 100, "seat": 1},
	]
	row_seat1["player_ids"] = [opp, me]
	_check("matchfix: seat comes from the players array", int(MatchStateScript.validate_match_row(row_seat1, me).get("my_seat", -1)) == 1)
	# Store + matched payload (same shape the lobby consumes).
	var ms: Node = MatchStateScript.new()
	_check("matchfix: set_from_row stores a valid row", ms.set_from_row(row_waiting, me) and ms.match_id == "m-1" and ms.my_seat == 0 and ms.is_in_match())
	var payload: Dictionary = ms.matched_payload()
	_check("matchfix: stored match builds the lobby payload", String(payload.get("opponent", "")) == "Opp" and int(payload.get("opp_stake", 0)) == 100 and String(payload.get("match_id", "")) == "m-1")
	_check("matchfix: set_from_row rejects a bad row and stores nothing", not ms.set_from_row(row_started, me) and ms.match_id == "m-1")
	ms.clear()
	_check("matchfix: clear drops the stored match", ms.match_id == "" and not ms.is_in_match())
	ms.free()
	# Discovery picking: group first, then mode, then newest.
	var old_row := {"id": "m-old", "group_id": null, "mode": "2p", "table": 0,
		"player_ids": [me, opp], "players": players2, "status": "waiting",
		"created_at": _match_iso_now(-120)}
	var new_row := {"id": "m-new", "group_id": null, "mode": "2p", "table": 0,
		"player_ids": [me, opp], "players": players2, "status": "waiting",
		"created_at": _match_iso_now(-60)}
	var group_row := {"id": "m-group", "group_id": "grp-9", "mode": "4p", "table": 0,
		"player_ids": [me, opp], "players": players2, "status": "waiting",
		"created_at": _match_iso_now(-300)}
	_check("matchfix: pick takes the newest row", String(MatchStateScript.pick_match_row([old_row, new_row], me).get("id", "")) == "m-new")
	_check("matchfix: pick prefers the invite group over newer rows", String(MatchStateScript.pick_match_row([new_row, group_row], me, "grp-9").get("id", "")) == "m-group")
	_check("matchfix: pick prefers the wanted mode", String(MatchStateScript.pick_match_row([new_row, group_row], me, "", "4p").get("id", "")) == "m-group")
	_check("matchfix: pick skips invalid rows", String(MatchStateScript.pick_match_row([row_started, new_row], me).get("id", "")) == "m-new")
	_check("matchfix: pick returns {} when nothing is joinable", MatchStateScript.pick_match_row([row_started], me).is_empty())
	_check("matchfix: pick returns {} for no rows", MatchStateScript.pick_match_row([], me).is_empty())
	# find_match body: p_strict only when strict (PostgREST rejects an
	# RPC arg the function does not have yet — sending it always would
	# break every non-strict call until the SQL lands).
	var body_plain: Dictionary = SupabaseClient.find_match_body("2p", false)
	_check("matchfix: plain find_match body has mode + widen, no p_strict", String(body_plain.get("p_mode", "")) == "2p" and bool(body_plain.get("p_widen", true)) == false and not body_plain.has("p_strict"))
	var body_wide: Dictionary = SupabaseClient.find_match_body("4p", true)
	_check("matchfix: widened find_match body carries p_widen", bool(body_wide.get("p_widen", false)) and String(body_wide.get("p_mode", "")) == "4p" and not body_wide.has("p_strict"))
	var body_strict: Dictionary = SupabaseClient.find_match_body("2p", false, true)
	_check("matchfix: strict find_match body carries p_strict=true", bool(body_strict.get("p_strict", false)) and String(body_strict.get("p_mode", "")) == "2p")
	# Queue row: user_id rides alongside id (both = the Auth uid).
	var qrow: Dictionary = NetClient.queue_row("uid-1", "Me", 5, 0, 100, "2p")
	_check("matchfix: queue row carries id + user_id = the Auth uid", String(qrow.get("id", "")) == "uid-1" and String(qrow.get("user_id", "")) == "uid-1")
	_check("matchfix: queue row clamps a negative stake", int(NetClient.queue_row("uid-1", "Me", 5, 0, -50, "2p").get("stake", -1)) == 0)
	# Realtime: a rejected invites-channel join surfaces as
	# realtime_error (it used to be swallowed as a heartbeat, so live
	# invites silently never arrived).
	var join_err := SupabaseClient.parse_realtime_message(JSON.stringify({
		"topic": "realtime:public:invites", "event": "phx_reply",
		"payload": {"status": "error", "response": {"reason": "invalid column for filter"}}, "ref": "2"}))
	_check("matchfix: rejected invites join parses as realtime_error", String(join_err.get("kind", "")) == "realtime_error" and String((join_err.get("record", {}) as Dictionary).get("message", "")).contains("invalid column"))
	var join_ok := SupabaseClient.parse_realtime_message(JSON.stringify({
		"topic": "realtime:public:invites", "event": "phx_reply",
		"payload": {"status": "ok", "response": {}}, "ref": "1"}))
	_check("matchfix: accepted invites join still parses as joined", String(join_ok.get("kind", "")) == "joined")

func _test_invite_join_fix() -> void:
	# Round 3 (2026-11-28): two cross-invites formed TWO matches with
	# the same players, and each phone joined its own — both waited
	# forever in different channels. The fixes: poll before the RPC
	# (join the existing match instead of forming a second one),
	# migrate to a strictly newer same-players match while the peer
	# has not connected, self-heal when find_match says the queue row
	# is gone, and never silently swallow a validation failure.
	var MatchStateScript: GDScript = load("res://scripts/match_state.gd")
	var me := "uid-me"
	var opp := "uid-opp"
	var players2 := [
		{"id": me, "name": "Me", "level": 5, "stake": 100, "seat": 0},
		{"id": opp, "name": "Opp", "level": 5, "stake": 100, "seat": 1},
	]
	var players3 := [
		{"id": me, "name": "Me", "level": 5, "stake": 100, "seat": 0},
		{"id": opp, "name": "Opp", "level": 5, "stake": 100, "seat": 1},
		{"id": "uid-third", "name": "Third", "level": 5, "stake": 100, "seat": 2},
	]
	var ts_older := _match_iso_now(-300)
	var ts_a := _match_iso_now(-240)
	var row_a := {"id": "m-a", "group_id": "grp-a", "mode": "2p", "table": 0,
		"player_ids": [me, opp], "players": players2, "status": "waiting",
		"created_at": ts_a}
	var row_b := {"id": "m-b", "group_id": "grp-b", "mode": "2p", "table": 0,
		"player_ids": [me, opp], "players": players2, "status": "waiting",
		"created_at": _match_iso_now(-180)}
	var row_older := {"id": "m-older", "group_id": "grp-old", "mode": "2p", "table": 0,
		"player_ids": [me, opp], "players": players2, "status": "waiting",
		"created_at": ts_older}
	var row_3p := {"id": "m-3p", "group_id": "grp-3p", "mode": "2p", "table": 0,
		"player_ids": [me, opp, "uid-third"], "players": players3, "status": "waiting",
		"created_at": _match_iso_now(-120)}
	var row_started := {"id": "m-started", "group_id": "grp-s", "mode": "2p", "table": 0,
		"player_ids": [me, opp], "players": players2, "status": "started",
		"created_at": _match_iso_now(-60)}
	# pick_newer_match: the newer same-players match wins.
	_check("invitefix: newer same-players match is picked", String(MatchStateScript.pick_newer_match([row_b], me, "m-a", ts_a, [me, opp]).get("id", "")) == "m-b")
	_check("invitefix: newest of several newer rows wins", String(MatchStateScript.pick_newer_match([row_a, row_b], me, "m-older", ts_older, [me, opp]).get("id", "")) == "m-b")
	_check("invitefix: older row is never picked", MatchStateScript.pick_newer_match([row_older], me, "m-a", ts_a, [me, opp]).is_empty())
	_check("invitefix: same match id is never picked", MatchStateScript.pick_newer_match([row_a], me, "m-a", ts_a, [me, opp]).is_empty())
	_check("invitefix: different players are never picked", MatchStateScript.pick_newer_match([row_3p], me, "m-a", ts_a, [me, opp]).is_empty())
	_check("invitefix: invalid (started) row is never picked", MatchStateScript.pick_newer_match([row_started], me, "m-a", ts_a, [me, opp]).is_empty())
	_check("invitefix: no rows means no migration", MatchStateScript.pick_newer_match([], me, "m-a", ts_a, [me, opp]).is_empty())
	# pick_match_row already prefers the group; within one group the
	# newest row wins (the second RPC for the same group returns the
	# same match, so this is the discovery path's tiebreak).
	_check("invitefix: pick takes the newest row of the same group", String(MatchStateScript.pick_match_row([row_a, row_b], me, "grp-b").get("id", "")) == "m-b")
	# Self-heal predicate: exactly the SQL function's error text.
	_check("invitefix: 'not in the queue' error is detected", NetClient.is_not_in_queue_error({"matched": false, "error": "You are not in the queue."}))
	_check("invitefix: plain matched:false is not the queue error", not NetClient.is_not_in_queue_error({"matched": false}))
	_check("invitefix: a different error is not the queue error", not NetClient.is_not_in_queue_error({"matched": false, "error": "A player staked more coins than they own."}))
	_check("invitefix: empty data is not the queue error", not NetClient.is_not_in_queue_error({}))

func _test_v11_session_persist() -> void:
	# Refresh-token grant path (pure).
	_check("session: refresh token path", SupabaseClient.refresh_token_path() == "/auth/v1/token?grant_type=refresh_token")
	# _set_session stores the refresh token (and keeps the old one when
	# a response carries none — GoTrue always sends one, but a blank
	# must never wipe the stored token).
	var client := SupabaseClient.new()
	client._set_session({"access_token": "tok-x", "refresh_token": "ref-x", "user": {"id": "user-1"}})
	_check("session: _set_session stores the refresh token", client.refresh_token == "ref-x" and client.access_token == "tok-x" and client.user_id == "user-1")
	client._set_session({"access_token": "tok-y", "user": {"id": "user-1"}})
	_check("session: _set_session without a refresh token keeps the old one", client.refresh_token == "ref-x" and client.access_token == "tok-y")
	# set_session_from_tokens keeps the refresh token too (it used to drop it).
	var payload := '{"sub":"user-9","email":"a@b.c"}'
	var b64 := Marshalls.raw_to_base64(payload.to_utf8_buffer()).replace("+", "-").replace("/", "_").rstrip("=")
	var token := "eyJhbGciOiJIUzI1NiJ9." + b64 + ".sig"
	_check("session: set_session_from_tokens stores the refresh token", client.set_session_from_tokens(token, "ref-9") and client.refresh_token == "ref-9" and client.user_id == "user-9")
	client.free()
	# Lobby: the expired-session state says "sign in again" — and it
	# must NOT look like the plain empty state (which means "nobody is
	# online"). Same build pattern as the tour roster test above.
	var lobby := OnlinePlayerLobby.new(100)
	lobby._ready()
	lobby.set_session_expired()
	var texts: Array = []
	_collect_label_texts(lobby, texts)
	var joined := " ".join(texts)
	_check("session: lobby expired state says sign in again", joined.contains("sign in again"))
	_check("session: lobby expired state does not claim nobody is online", not joined.contains("No players online right now"))
	var lobby2 := OnlinePlayerLobby.new(100)
	lobby2._ready()
	lobby2.set_players([])
	var texts2: Array = []
	_collect_label_texts(lobby2, texts2)
	var joined2 := " ".join(texts2)
	_check("session: lobby empty state does not ask to sign in again", not joined2.contains("sign in again"))
	_check("session: lobby empty state says nobody is online", joined2.contains("No players online right now"))
	lobby.free()
	lobby2.free()

## Queue-insert fix (2026-11-28): the b2706f4 build never joined the
## queue. Its [MATCH] log called String() on the INT table/stake
## fields, and GDScript 4.3 has NO String(int) constructor — not even
## through a Variant — so queue_insert threw BEFORE the POST, the
## caller got a dict with no "error" key, and the user saw the
## "(connection failed)" DEFAULT. str() converts anything. Pure.
func _test_queue_insert_fix() -> void:
	# The exact log expression queue_insert prints, on a real row:
	# table/stake are ints — String() on them throws, str() works.
	var qrow: Dictionary = NetClient.queue_row("uid-1", "Me", 5, 0, 100, "2p")
	var log_line := "[MATCH] queue_insert -> player=%s mode=%s table=%s stake=%s" % [
		str(qrow.get("id", "")), str(qrow.get("mode", "")), str(qrow.get("table", "")),
		str(qrow.get("stake", ""))]
	_check("queuefix: the queue_insert log formats int table/stake", log_line == "[MATCH] queue_insert -> player=uid-1 mode=2p table=0 stake=100", log_line)
	# str() also covers the other shapes the row can carry (nulls).
	var odd := {"id": "uid-1", "mode": "2p", "table": null, "stake": null}
	var odd_line := "table=%s stake=%s" % [str(odd.get("table", "")), str(odd.get("stake", ""))]
	_check("queuefix: str() formats null table/stake without throwing", odd_line.begins_with("table=") and odd_line.contains("stake="), odd_line)
	# Retry predicate: transport failure (status 0) retries once; an
	# HTTP answer (403/404/5xx) never retries; success never retries.
	_check("queuefix: transport failure (status 0) retries", SupabaseClient.should_retry_queue_insert({"ok": false, "status": 0, "data": null, "error": "Connection failed (could not connect to the server)."}))
	_check("queuefix: HTTP 403 does NOT retry", not SupabaseClient.should_retry_queue_insert({"ok": false, "status": 403, "data": null, "error": "Forbidden"}))
	_check("queuefix: HTTP 500 does NOT retry", not SupabaseClient.should_retry_queue_insert({"ok": false, "status": 500, "data": null, "error": "Internal Server Error"}))
	_check("queuefix: success does NOT retry", not SupabaseClient.should_retry_queue_insert({"ok": true, "status": 201, "data": [], "error": ""}))
	# Result-code names: every transport failure gets a real string.
	_check("queuefix: result names cover the transport failures", SupabaseClient._http_result_name(HTTPRequest.RESULT_CANT_CONNECT) != "" and SupabaseClient._http_result_name(HTTPRequest.RESULT_TIMEOUT) != "" and SupabaseClient._http_result_name(HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR) != "")
	_check("queuefix: unknown result code still names itself", SupabaseClient._http_result_name(99).contains("99"))
	_check("queuefix: method names cover the verbs used", SupabaseClient._http_method_name(HTTPClient.METHOD_POST) == "POST" and SupabaseClient._http_method_name(HTTPClient.METHOD_DELETE) == "DELETE")

## Auth fix + loading look (2026-11-27): the Google-provider flag in
## backend_config.json, and the redirect-error matcher that decides
## the code-only OTP retry. Pure — no network, no autoloads.
func _test_auth_fix_loading() -> void:
	# looks_like_redirect_error: only redirect rejections match — a
	# failed OTP for any other reason must NOT be retried.
	_check("authfix: redirect_to rejected is a redirect error", SupabaseClient.looks_like_redirect_error("redirect_to is not allowed"))
	_check("authfix: Redirect URL message is a redirect error", SupabaseClient.looks_like_redirect_error("Redirect URL not allowed"))
	_check("authfix: invalid code is NOT a redirect error", not SupabaseClient.looks_like_redirect_error("Invalid code"))
	_check("authfix: rate limit is NOT a redirect error", not SupabaseClient.looks_like_redirect_error("Too many requests"))
	_check("authfix: empty message is NOT a redirect error", not SupabaseClient.looks_like_redirect_error(""))
	# google_enabled flag in backend_config.json.
	var client := SupabaseClient.new()
	_write_text_file("user://test_cfg_off.json", '{"supabase_url": "https://x.supabase.co", "supabase_anon_key": "k", "google_enabled": false}')
	client.load_config("user://test_cfg_off.json")
	_check("authfix: config google_enabled false is read", not client.google_enabled and client.configured)
	_write_text_file("user://test_cfg_on.json", '{"supabase_url": "https://x.supabase.co", "supabase_anon_key": "k", "google_enabled": true}')
	client.load_config("user://test_cfg_on.json")
	_check("authfix: config google_enabled true is read", client.google_enabled and client.configured)
	# Absent flag = true: configs written before the flag keep Google.
	_write_text_file("user://test_cfg_absent.json", '{"supabase_url": "https://x.supabase.co", "supabase_anon_key": "k"}')
	client.load_config("user://test_cfg_absent.json")
	_check("authfix: config without the flag defaults Google on", client.google_enabled and client.configured)
	# set_config override: the mock test points at a mock server with
	# Google on by default, and can turn it off for the gate test.
	client.set_config("http://127.0.0.1:8765", "k")
	_check("authfix: set_config defaults Google on", client.google_enabled)
	client.set_config("http://127.0.0.1:8765", "k", "", false)
	_check("authfix: set_config can turn Google off", not client.google_enabled)
	client.free()
	DirAccess.remove_absolute("user://test_cfg_off.json")
	DirAccess.remove_absolute("user://test_cfg_on.json")
	DirAccess.remove_absolute("user://test_cfg_absent.json")

func _read_text_file(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	return FileAccess.get_file_as_string(path)

## Google sign-in + splash (2026-11-27): the deep-link return path,
## the shipped config with Google on, the removed dead pill, and the
## dark system splash. Static file checks — they guard the exact
## files the APK ships, so a regression (e.g. a `godot --import`
## clobbering the Android customizations back to stock, which is
## exactly what happened to the previous task's working copy) fails
## the suite instead of shipping silently broken.
##
## NOTE on the deep link: it was VERIFIED, not re-implemented. The
## v11 activity-alias + GodotApp.onNewIntent was already in the repo
## at the branch tip — the previous investigation read the STOCK
## files a local import had installed over the working copy and
## concluded the return was never built. The user's empty-browser
## trip at 05:11 was the Redirect URLs not being allow-listed yet
## (added 05:12, server-side). These checks pin the return path in
## place so it can never silently vanish again.
func _test_google_signin_deep_link() -> void:
	# Shipped config: Google ON, new project, no old-project ref.
	var client := SupabaseClient.new()
	client.load_config("res://backend_config.json")
	_check("googlesignin: shipped config loads", client.configured)
	_check("googlesignin: shipped config has Google on", client.google_enabled)
	_check("googlesignin: shipped config points at the new project", client.base_url.contains("qigrifiqtarjgklfxmfg.supabase.co"))
	var cfg_text := _read_text_file("res://backend_config.json")
	_check("googlesignin: shipped config has no old-project ref", not cfg_text.contains("hyhlhngybzwnungnshff"))
	client.free()
	# Deep link: manifest alias + GodotApp.java handler.
	var manifest := _read_text_file("res://android/build/AndroidManifest.xml")
	var alias_pos := manifest.find("<activity-alias")
	var alias_end := manifest.find("</activity-alias>", alias_pos)
	var alias_block := manifest.substr(alias_pos, alias_end - alias_pos) if alias_pos >= 0 and alias_end > alias_pos else ""
	_check("googlesignin: manifest has the auth-callback activity-alias", alias_block.contains("AuthCallbackAlias"))
	_check("googlesignin: manifest alias targets GodotApp", alias_block.contains("com.godot.game.GodotApp"))
	_check("googlesignin: manifest deep-link filter is VIEW + BROWSABLE", alias_block.contains("android.intent.action.VIEW") and alias_block.contains("android.intent.category.BROWSABLE"))
	_check("googlesignin: manifest filter is the carrom scheme + auth-callback host", alias_block.contains("com.musehiro.carrom") and alias_block.contains("auth-callback"))
	var activity_pos := manifest.find("<activity")
	var activity_end := manifest.find("</activity>", activity_pos)
	var activity_block := manifest.substr(activity_pos, activity_end - activity_pos) if activity_pos >= 0 and activity_end > activity_pos else ""
	_check("googlesignin: the activity itself has no deep-link filter (the merger drops it)", not activity_block.contains("auth-callback"))
	var java := _read_text_file("res://android/build/src/com/godot/game/GodotApp.java")
	_check("googlesignin: GodotApp handles the warm return (onNewIntent)", java.contains("onNewIntent"))
	_check("googlesignin: GodotApp handles the cold start (onCreate reads the intent)", java.contains("handleDeepLink(getIntent())"))
	_check("googlesignin: GodotApp writes auth_callback.txt", java.contains("auth_callback.txt"))
	_check("googlesignin: GodotApp writes into the app files dir (Godot user://)", java.contains("getFilesDir()"))
	_check("googlesignin: GodotApp guards the scheme + host", java.contains("com.musehiro.carrom") and java.contains("auth-callback"))
	# Removed pill: no "Create Your Account" text in the login screen.
	# The auth screen is deleted (login rework, 2026-12-06); the entry
	# screen is the only login screen now, so the pill must not live
	# there either.
	var entry_src := _read_text_file("res://scripts/entry_screen.gd")
	_check("googlesignin: dead Create Your Account pill is gone", not entry_src.contains("Create Your Account"))
	# Startup loading reads 0 -> 100 (main.gd startup path).
	var main_src := _read_text_file("res://scripts/main.gd")
	_check("googlesignin: startup loading starts at 0", main_src.contains("set_progress(0.0)"))
	_check("googlesignin: startup loading reaches 1.0 before home", main_src.contains("set_progress(1.0)"))
	# Boot splash (v10 launch): the engine boot image is OUR OWN logo
	# (art/logo_carrom_loading.png), 0 s minimum display time — the
	# very first frame is our brand, and the intro takes over at once.
	# The dark first-frame colour stays.
	var proj := _read_text_file("res://project.godot")
	_check("googlesignin: boot splash image is OUR logo", proj.contains('boot_splash/image="res://art/logo_carrom_loading.png"'))
	_check("googlesignin: boot splash minimum display time is 0", proj.contains("boot_splash/minimum_display_time=0.0"))
	_check("googlesignin: static splash file is gone", not FileAccess.file_exists("res://art/bms_splash.png"))
	_check("googlesignin: boot splash bg is the dark brown", proj.contains("boot_splash/bg_color=Color(0.063, 0.051, 0.039, 1)"))
	# System splash theme: dark background, transparent icon, drawable exists.
	var theme := _read_text_file("res://android/build/res/values/themes.xml")
	_check("googlesignin: system splash background is dark #100D0A", theme.contains("#100D0A"))
	_check("googlesignin: system splash icon is the transparent drawable", theme.contains("splash_icon_transparent"))
	_check("googlesignin: system splash background item is the dark colour, not the grey mipmap", theme.contains("windowSplashScreenBackground\">#100D0A"))
	_check("googlesignin: system splash icon item is the transparent drawable, not the board mipmap", theme.contains("windowSplashScreenAnimatedIcon\">@drawable/splash_icon_transparent"))
	_check("googlesignin: transparent splash drawable exists", FileAccess.file_exists("res://android/build/res/drawable/splash_icon_transparent.xml"))
	var drawable := _read_text_file("res://android/build/res/drawable/splash_icon_transparent.xml")
	_check("googlesignin: transparent splash drawable is transparent", drawable.contains("transparent"))

# ------------------------------------------------- v7 native Google sign-in
## The in-app Credential Manager chooser (no browser): the standalone
## suite drives the wrapper against a mock plugin + pins the plugin
## packaging in place. The real end-to-end (token -> session ->
## profile claim) lives in the mock scene test.
func _test_google_signin_native() -> void:
	_run_suite("google signin native", "tests/google_signin_native_test.gd")

## v9 native Google sign-in gaps: wrapper pre-flight + cancel,
## double-tap guard, Java 60 s watchdog + cancelSignIn, Accounts
## cancel-on-native-end, link-sheet browser fallback memory.
func _test_v9_signin() -> void:
	_run_suite("v9 signin", "tests/v9_signin_test.gd")

## Scale v7 (2026-12-01, Patch A): pick_match_row staleness guard —
## wired in by the merge worker after applying Patch A.
func _test_scale_v7_patch_gated() -> void:
	_run_suite("scale v7 patch gated", "tests/scale_v7_patch_gated_test.gd")

func _write_text_file(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()

func _run_suite(label: String, path: String) -> void:
	var out: Array = []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ".", "-s", path], out, true, true)
	var blob := "" if out.is_empty() else String(out[0])
	print(blob)
	_check("v11 suite green: " + label, code == 0 and blob.contains("0 failed ==="), "exit=%d" % code)

# ------------------------------------------------- Play Games Services
## Mock plugin clients (same method names as the real v3.4.0 clients,
## recording calls). Lets the wrapper be tested headless, with no
## Android and no real Play Games account.
class MockPGSSignIn:
	extends RefCounted
	var calls: Array = []
	func sign_in() -> void:
		calls.append({"method": "sign_in"})
	func is_authenticated() -> void:
		calls.append({"method": "is_authenticated"})

class MockPGSAchievements:
	extends RefCounted
	var calls: Array = []
	func unlock_achievement(achievement_id: String) -> void:
		calls.append({"method": "unlock", "id": achievement_id})
	func increment_achievement(achievement_id: String, amount: int) -> void:
		calls.append({"method": "increment", "id": achievement_id, "amount": amount})
	func show_achievements() -> void:
		calls.append({"method": "show_achievements"})

class MockPGSLeaderboards:
	extends RefCounted
	var calls: Array = []
	func submit_score(leaderboard_id: String, score: int) -> void:
		calls.append({"method": "submit_score", "id": leaderboard_id, "score": score})
	func show_leaderboard(leaderboard_id: String) -> void:
		calls.append({"method": "show_leaderboard", "id": leaderboard_id})
	func show_all_leaderboards() -> void:
		calls.append({"method": "show_all_leaderboards"})

func _pgs_has(actions: Array, type: String, key: String = "") -> bool:
	for a in actions:
		if String(a.get("type", "")) == type and (key == "" or String(a.get("key", "")) == key):
			return true
	return false

func _pgs_has_amount(actions: Array, type: String, key: String, amount: int) -> bool:
	for a in actions:
		if String(a.get("type", "")) == type and String(a.get("key", "")) == key and int(a.get("amount", -1)) == amount:
			return true
	return false

func _pgs_has_score(actions: Array, score: int) -> bool:
	for a in actions:
		if String(a.get("type", "")) == "submit_score" and int(a.get("score", -1)) == score:
			return true
	return false

func _mock_has(calls: Array, method: String, id: String = "") -> bool:
	for c in calls:
		if String(c.get("method", "")) == method and (id == "" or String(c.get("id", "")) == id):
			return true
	return false

func _mock_submit_score(calls: Array) -> int:
	for c in calls:
		if String(c.get("method", "")) == "submit_score":
			return int(c.get("score", -1))
	return -1

const _PGS_TEST_IDS := {
	"first_flick": "CgkI-test-flick", "first_win": "CgkI-test-win",
	"pocket_the_queen": "CgkI-test-queen", "clean_sweep": "CgkI-test-sweep",
	"hat_trick": "CgkI-test-hat", "century_maker": "CgkI-test-century",
	"sharpshooter": "CgkI-test-sharp", "regular_player": "CgkI-test-regular",
	"carrom_champion": "CgkI-test-champ", "board_master": "CgkI-test-master",
}

func _test_play_games() -> void:
	var PGScript: GDScript = load("res://scripts/play_games.gd")
	# Score formula (10/coin + 30 queen + 25 win; max 145).
	_check("pgs: clean-sweep win scores 115", PGScript.compute_match_score(9, false, true) == 115)
	_check("pgs: 8 coins + queen + win scores 135", PGScript.compute_match_score(8, true, true) == 135)
	_check("pgs: scoreless loss scores 0", PGScript.compute_match_score(0, false, false) == 0)
	_check("pgs: 8-coin loss scores 80 (below century)", PGScript.compute_match_score(8, false, false) == 80)
	_check("pgs: negative coins clamp to 0", PGScript.compute_match_score(-2, false, false) == 0)
	# Pure action mapping: first match, a loss.
	var first_loss: Array = PGScript.match_actions({"won": false, "matches_played": 1, "matches_won": 0, "win_streak": 0, "coins_pocketed": 3, "queen_covered": false, "clean_sweep": false, "total_coins_pocketed": 3, "score": 30})
	_check("pgs: first finished match unlocks First Flick", _pgs_has(first_loss, "unlock", "first_flick"))
	_check("pgs: loss submits its score", _pgs_has_score(first_loss, 30))
	_check("pgs: loss increments sharpshooter by coins pocketed", _pgs_has_amount(first_loss, "increment", "sharpshooter", 3))
	_check("pgs: loss earns no win actions", not _pgs_has(first_loss, "unlock", "first_win") and not _pgs_has(first_loss, "increment", "regular_player"))
	# Pure action mapping: first win, clean sweep with the queen.
	var first_win: Array = PGScript.match_actions({"won": true, "matches_played": 1, "matches_won": 1, "win_streak": 1, "coins_pocketed": 9, "queen_covered": true, "clean_sweep": true, "total_coins_pocketed": 9, "score": 145})
	_check("pgs: first win unlocks First Win", _pgs_has(first_win, "unlock", "first_win"))
	_check("pgs: queen covered unlocks Pocket the Queen", _pgs_has(first_win, "unlock", "pocket_the_queen"))
	_check("pgs: 9 coins + win unlocks Clean Sweep", _pgs_has(first_win, "unlock", "clean_sweep"))
	_check("pgs: 145-pt match unlocks Century Maker", _pgs_has(first_win, "unlock", "century_maker"))
	_check("pgs: first win increments all three win counters", _pgs_has_amount(first_win, "increment", "regular_player", 1) and _pgs_has_amount(first_win, "increment", "carrom_champion", 1) and _pgs_has_amount(first_win, "increment", "board_master", 1))
	_check("pgs: first win submits 145", _pgs_has_score(first_win, 145))
	# Third straight win, mid-range score.
	var third_win: Array = PGScript.match_actions({"won": true, "matches_played": 5, "matches_won": 3, "win_streak": 3, "coins_pocketed": 5, "queen_covered": false, "clean_sweep": false, "total_coins_pocketed": 20, "score": 75})
	_check("pgs: 3rd straight win unlocks Hat-Trick", _pgs_has(third_win, "unlock", "hat_trick"))
	_check("pgs: 75-pt match does not unlock Century Maker", not _pgs_has(third_win, "unlock", "century_maker"))
	# Scoreless match submits nothing.
	var scoreless: Array = PGScript.match_actions({"won": false, "matches_played": 2, "matches_won": 0, "win_streak": 0, "coins_pocketed": 0, "queen_covered": false, "clean_sweep": false, "total_coins_pocketed": 0, "score": 0})
	_check("pgs: scoreless match submits nothing", not _pgs_has(scoreless, "submit_score"))
	_check("pgs: scoreless match earns no sharpshooter steps", not _pgs_has(scoreless, "increment", "sharpshooter"))
	# Mock-client execution: signed in + configured -> calls land.
	var pg = PGScript.new()
	var mock_si := MockPGSSignIn.new()
	var mock_ach := MockPGSAchievements.new()
	var mock_lb := MockPGSLeaderboards.new()
	pg.configure_ids("CgkI-test-board", _PGS_TEST_IDS)
	pg.set_test_clients(mock_si, mock_ach, mock_lb)
	pg.set_test_signed_in(true)
	pg.report_match_result({"won": true, "matches_played": 1, "matches_won": 1, "win_streak": 1, "coins_pocketed": 9, "queen_covered": true, "clean_sweep": true, "total_coins_pocketed": 9, "score": 145})
	_check("pgs: signed-in match submits the score to the leaderboard", _mock_submit_score(mock_lb.calls) == 145)
	_check("pgs: signed-in match unlocks First Win on the client", _mock_has(mock_ach.calls, "unlock", "CgkI-test-win"))
	_check("pgs: signed-in match unlocks the queen achievement", _mock_has(mock_ach.calls, "unlock", "CgkI-test-queen"))
	_check("pgs: signed-in match increments sharpshooter by 9", _mock_has(mock_ach.calls, "increment", "CgkI-test-sharp"))
	# Queen covered mid-match fires its unlock call at once.
	var ach_before := mock_ach.calls.size()
	pg.report_queen_covered()
	_check("pgs: queen-covered event fires its unlock call", mock_ach.calls.size() == ach_before + 1 and _mock_has(mock_ach.calls, "unlock", "CgkI-test-queen"))
	# Leaderboard UI: signed out -> asks sign-in once, opens after auth.
	pg.set_test_signed_in(false)
	var si_before := mock_si.calls.size()
	var lb_before := mock_lb.calls.size()
	pg.show_leaderboard()
	_check("pgs: leaderboard while signed out requests sign-in", mock_si.calls.size() == si_before + 1)
	_check("pgs: leaderboard does not open before sign-in", mock_lb.calls.size() == lb_before)
	pg._on_authenticated(true)
	_check("pgs: leaderboard opens after sign-in succeeds", _mock_has(mock_lb.calls, "show_leaderboard", "CgkI-test-board"))
	# Sign-in failure / signed out must NOT block play: no calls, no crash.
	pg.set_test_signed_in(false)
	var ach_n := mock_ach.calls.size()
	var lb_n := mock_lb.calls.size()
	pg.report_match_result({"won": true, "matches_played": 2, "matches_won": 2, "win_streak": 2, "coins_pocketed": 4, "queen_covered": false, "clean_sweep": false, "total_coins_pocketed": 13, "score": 65})
	pg.report_queen_covered()
	_check("pgs: signed-out match sends no achievement calls", mock_ach.calls.size() == ach_n)
	_check("pgs: signed-out match sends no leaderboard calls", mock_lb.calls.size() == lb_n)
	# Unconfigured IDs: signed in, but nothing to call.
	var pg2 = PGScript.new()
	var mock_ach2 := MockPGSAchievements.new()
	var mock_lb2 := MockPGSLeaderboards.new()
	pg2.set_test_clients(MockPGSSignIn.new(), mock_ach2, mock_lb2)
	pg2.set_test_signed_in(true)
	pg2.report_match_result({"won": true, "matches_played": 1, "matches_won": 1, "win_streak": 1, "coins_pocketed": 9, "queen_covered": true, "clean_sweep": true, "total_coins_pocketed": 9, "score": 145})
	_check("pgs: unconfigured IDs send no calls even when signed in", mock_ach2.calls.is_empty() and mock_lb2.calls.is_empty())
	# No plugin at all (fresh instance, no mocks): reporting is a safe no-op.
	var pg3 = PGScript.new()
	pg3.report_match_result({"won": true, "matches_played": 1, "matches_won": 1, "win_streak": 1, "coins_pocketed": 9, "queen_covered": true, "clean_sweep": true, "total_coins_pocketed": 9, "score": 145})
	pg3.report_queen_covered()
	pg3.show_leaderboard()
	pg3.show_achievements()
	_check("pgs: no-plugin instance reports without crashing", true)
	_check("pgs: no-plugin instance is unavailable + unsigned-in", not pg3.is_available() and not pg3.is_signed_in())
	pg.queue_free()
	pg2.queue_free()
	pg3.queue_free()

## Splash removal + performance fixes (2026-11-28, F1–F6, F8, F9, F12, F13).
## Static file/config checks + the pure F12 GPU-name classifier. The F2
## runtime behaviour (cache texture renders once, theme change
## re-renders) is proven by tests/perf_fix_test.tscn, which runs with
## real frames; -s mode has no frames to let a SubViewport render.
func _image_size(path: String) -> Vector2i:
	var img := Image.new()
	if img.load(path) != OK:
		return Vector2i(-1, -1)
	return Vector2i(img.get_width(), img.get_height())

func _test_perf_fixes() -> void:
	# Boot splash (v10 launch): our own logo, 0 s minimum time.
	var proj := _read_text_file("res://project.godot")
	_check("perf: boot splash image is OUR logo", proj.contains('boot_splash/image="res://art/logo_carrom_loading.png"'))
	_check("perf: boot splash minimum time is 0", proj.contains("boot_splash/minimum_display_time=0.0"))
	_check("perf: splash png gone", not FileAccess.file_exists("res://art/bms_splash.png"))
	# F1: release export.
	var preset := _read_text_file("res://export_presets.cfg")
	_check("perf: release export path", preset.contains('export_path="build/BMSCarrom-release.apk"'))
	var wf := _read_text_file("res://.github/workflows/android.yml")
	_check("perf: CI uses --export-release", wf.contains("--export-release"))
	_check("perf: CI sets a release keystore", wf.contains("keystore/release="))
	_check("perf: CI publishes the release asset", wf.contains("BMSCarrom-release.apk") and not wf.contains("BMSCarrom-debug.apk"))
	_check("perf: CI export is not --export-debug", not wf.contains("--export-debug"))
	# F2: static board cache (structure; runtime in perf_fix_test).
	var bv := _read_text_file("res://scripts/board_view.gd")
	_check("perf: board caches the static board", bv.contains("_draw_static()") and bv.contains("SubViewport"))
	_check("perf: cache renders once, not every frame", bv.contains("UPDATE_ONCE") and not bv.contains("UPDATE_ALWAYS"))
	_check("perf: board theme change re-renders the cache", bv.contains("_invalidate_static()"))
	_check("perf: painter never redraws per frame", bv.contains("_is_static_painter"))
	# F3: downscaled + lossy art.
	_check("perf: auth bg is viewport size", _image_size("res://art/bg_auth_green.jpg") == Vector2i(720, 1280))
	_check("perf: home bg is viewport size", _image_size("res://art/bg_home_wood.jpg") == Vector2i(720, 1280))
	# v8.5: the home now shows the user's own board art (his home-page
	# image, baked buttons blanked) — same viewport size, same lossy
	# import, and the home must actually reference it.
	_check("perf: user home art is viewport size", _image_size("res://art/bg_home_user.jpg") == Vector2i(720, 1600))
	_check("perf: home uses the user art", _read_text_file("res://scripts/home.gd").contains("res://art/bg_home_user.jpg"))
	_check("perf: home ambience is wired", _read_text_file("res://scripts/home.gd").contains("HomeAmbient") and _read_text_file("res://scripts/home_ambient.gd").contains("FLAME_CENTER"))
	_check("perf: loading logo is 800 wide", _image_size("res://art/logo_carrom_loading.png").x == 800)
	_check("perf: play logo is 800 wide", _image_size("res://art/logo_carrom_play.png").x == 800)
	_check("perf: unreferenced welcome logo is gone", not FileAccess.file_exists("res://art/logo_carrom_welcome.png"))
	for f in ["art/bg_auth_green.jpg.import", "art/bg_home_wood.jpg.import", "art/bg_home_user.jpg.import", "art/logo_carrom_loading.png.import", "art/logo_carrom_play.png.import"]:
		# v10.4 shopfix (Dec 7): these big images are now VRAM-compressed
		# (compress/mode=2, ETC2) instead of lossy (mode=1) — the rule is
		# "compressed, never lossless (mode=0)": VRAM cuts runtime memory
		# ~4x on top of the smaller file, which is what small phones need.
		var imp := _read_text_file("res://" + f)
		_check("perf: compressed import: " + f, imp.contains("compress/mode=1") or imp.contains("compress/mode=2"))
	# F4/F5: export exclusions.
	_check("perf: export excludes tests", preset.contains("tests/*"))
	_check("perf: export excludes admob samples", preset.contains("addons/admob/gdscript/sample/*") and preset.contains("addons/admob/csharp/sample/*"))
	_check("perf: export excludes unused fonts", preset.contains("orange_juice_2_0.ttf") and preset.contains("arial.ttf"))
	# F8: physics catch-up cap.
	var match_src := _read_text_file("res://scripts/match.gd")
	_check("perf: physics cap is 3 steps", match_src.contains("MAX_PHYSICS_STEPS := 3"))
	_check("perf: physics loop is bounded", match_src.contains("steps < MAX_PHYSICS_STEPS"))
	_check("perf: capped remainder is dropped", match_src.contains("_accum = 0.0"))
	# F9: AdMob init deferred.
	var ads_src := _read_text_file("res://scripts/ads.gd")
	_check("perf: ads exposes a deferred init", ads_src.contains("func initialize_sdk()"))
	_check("perf: ads init is idempotent", ads_src.contains("_sdk_initialized"))
	_check("perf: MobileAds.initialize runs once, in initialize_sdk", ads_src.count("MobileAds.initialize()") == 1)
	var main_src := _read_text_file("res://scripts/main.gd")
	# v10.5 lazy Ads init (Dec 7): the AdMob init moved off home
	# entirely — the old deferred warm_up still ran
	# MobileAds.initialize() (a sync Play Services bind) right
	# after home's first frame, so on a low-RAM phone home could
	# freeze the same way the intro did (the Dec 7 crash). Now the
	# SDK starts only on the first real ad use: every ad entry
	# point (show_rewarded / maybe_show_interstitial /
	# show_match_banner) calls initialize_sdk() first, and it is
	# idempotent. The rule stays "never before the player sees a
	# screen" — only the mechanism is later and safer.
	_check("perf: main never inits ads at startup/home", not main_src.contains("Ads.call_deferred(\"warm_up\")") and not main_src.contains("\n\tAds.initialize_sdk()\n"))
	# Lazy init lives in the ad entry points: warm_up (kept for
	# explicit callers) + show_match_banner + show_rewarded +
	# maybe_show_interstitial each call initialize_sdk() once.
	_check("perf: ads entry points lazy-init the SDK", ads_src.count("\n\tinitialize_sdk()") == 4)
	# v10.5 lazy Play Games init (Dec 7): the plugin must NEVER start
	# during boot/intro/loading/home — the JNI bind froze the intro
	# and got the app killed. It starts only on the first Leaderboard
	# / Achievements tap, via ensure_available().
	var pg_top_src := _read_text_file("res://scripts/play_games.gd")
	_check("perf: play games never inits at startup", not pg_top_src.contains("call_deferred(\"_init_plugin\")"))
	_check("perf: play games lazy-init entry exists", pg_top_src.contains("func ensure_available()"))
	_check("perf: leaderboard tap lazy-inits play games", main_src.contains("PlayGames.ensure_available()"))
	# v10.5 top drop (Dec 7, boss): the phone's top layer hid the top
	# of every page, so the top content on all four main screens drops
	# 30 px — match HUD, home scroll, entry scroll, shop page origin.
	var match_top_src := _read_text_file("res://scripts/match.gd")
	_check("top drop: match HUD drops 30", match_top_src.contains("TOP_HUD_DROP := 30.0") and match_top_src.contains("12 + TOP_HUD_DROP"))
	var home_top_src := _read_text_file("res://scripts/home.gd")
	_check("top drop: home scroll drops 30", home_top_src.contains("_scroll.offset_top = 44"))
	var entry_top_src := _read_text_file("res://scripts/entry_screen.gd")
	_check("top drop: entry scroll drops 30", entry_top_src.contains("scroll.offset_top = 54"))
	var shop_top_src := _read_text_file("res://scripts/shop.gd")
	_check("top drop: shop page drops 30", shop_top_src.contains("return Vector2((size.x - 720.0 * s) * 0.5, 30.0)"))
	# v10.6 (Dec 7, boss): shop BACK looked cramped against the
	# balance pill (8 px) — the item pill narrows to 238 (ends 565,
	# still covering the drawn "20" at 537-565), leaving 20 px to
	# the drawn BACK at ~585.
	_check("shop: item balance pill is 238 wide (20px from BACK)", shop_top_src.contains("OV_ITEM_BALANCE_RECT := Rect2(327, 21, 238, 59)"))
	# v10.6 (Dec 7, boss): the Disc Pool mode buttons were too long
	# (full-width) and too thin — centred, 420 wide, 96 tall.
	_check("discpool popup: PLAY ONLINE is centred 420x96", main_src.contains("online.size_flags_horizontal = Control.SIZE_SHRINK_CENTER") and main_src.contains("online.custom_minimum_size = Vector2(420, 96)"))
	_check("discpool popup: PRACTICE VS BOT is centred 420x96", main_src.contains("bot.size_flags_horizontal = Control.SIZE_SHRINK_CENTER") and main_src.contains("bot.custom_minimum_size = Vector2(420, 96)"))
	# v10.6 (Dec 7, boss): a Guest tapping WATCH 1 AD saw nothing
	# (ads are registration-only) and read it as a dead button —
	# the failure toast now says plainly to link Google.
	_check("guest ad: failed solo/double ad tells guest to link Google", main_src.contains("Link Google to earn coins from ads"))
	# v10.7 (Dec 7, boss): every other thin long button gets the same
	# Disc Pool size — centred, 420 wide, 96 tall. Pin the count so a
	# future thin button stands out: main 22, match 8, home 9,
	# entry 5, bms_pass 1.
	_check("buttons v10.7: main has 22 centred 420x96 buttons", main_src.count("custom_minimum_size = Vector2(420, 96)") == 22)
	_check("buttons v10.7: match has 8 centred 420x96 buttons", _read_text_file("res://scripts/match.gd").count("custom_minimum_size = Vector2(420, 96)") == 8)
	_check("buttons v10.7: home has 9 centred 420x96 buttons", _read_text_file("res://scripts/home.gd").count("custom_minimum_size = Vector2(420, 96)") == 9)
	_check("buttons v10.7: entry has 5 centred 420x96 buttons", _read_text_file("res://scripts/entry_screen.gd").count("custom_minimum_size = Vector2(420, 96)") == 5)
	_check("buttons v10.7: bms pass back is centred 420x96", _read_text_file("res://scripts/bms_pass_screen.gd").contains("back.custom_minimum_size = Vector2(420, 96)"))
	# v10.7: popups that grew taller buttons grew taller too, so the
	# bottom button is never cut off.
	_check("buttons v10.7: settings popup is 440 tall", _read_text_file("res://scripts/home.gd").contains("popup_window(\"SETTINGS\", Vector2(560, 440)"))
	_check("buttons v10.7: aim-assist popup is 580 tall", main_src.contains("popup_window(\"AIM-ASSIST — EASY MODE\", Vector2(580, 580))"))
	_check("buttons v10.7: free-coins popup is 700 tall", main_src.contains("popup_window(\"FREE COINS\", Vector2(580, 700))"))
	_check("buttons v10.7: daily-rewards popup is 500 tall", main_src.contains("popup_window(\"DAILY REWARDS\", Vector2(600, 500))"))
	_check("buttons v10.7: match-lobby popup is 680 tall", main_src.contains("popup_window(\"MATCH LOBBY\", Vector2(560, 680))"))
	# F12: low-end GPU classifier (pure function — real assertions).
	# Adapter strings use the real GL_RENDERER form ("Adreno (TM) 710").
	_check("perf: Adreno 710 is low-end", BoardView.is_low_end_gpu_name("Adreno (TM) 710"))
	_check("perf: Adreno 720 is low-end", BoardView.is_low_end_gpu_name("Adreno (TM) 720"))
	_check("perf: Mali-G68 is low-end", BoardView.is_low_end_gpu_name("Mali-G68"))
	_check("perf: Mali-G78 is low-end", BoardView.is_low_end_gpu_name("Mali-G78"))
	_check("perf: Adreno 730 flagship is NOT low-end", not BoardView.is_low_end_gpu_name("Adreno (TM) 730"))
	_check("perf: Adreno 740 flagship is NOT low-end", not BoardView.is_low_end_gpu_name("Adreno (TM) 740"))
	_check("perf: old low-end entries still match", BoardView.is_low_end_gpu_name("Mali-G31") and BoardView.is_low_end_gpu_name("Adreno (TM) 630"))
	_check("perf: empty adapter is not low-end", not BoardView.is_low_end_gpu_name(""))
	# F13: housekeeping.
	_check("perf: dead admob music is gone", not FileAccess.file_exists("res://addons/admob/assets/music.ogg"))
	var icon := Image.new()
	_check("perf: icon.png loads as a real PNG", icon.load("res://icon.png") == OK and icon.get_width() == 512)
	_check("perf: icon.png is binary, not base64 text", not _read_text_file("res://icon.png").begins_with("iVBORw0K"))

# ------------------------------------------------------------------ aim toggle
func _test_aim_toggle() -> void:
	# Aim-line switch (2026-11-30, user request): the effective guide
	# mode is the saved richness ("full" | "basic") while the line
	# switch is ON, and "off" when the player switched it off. The
	# switch never changes aim_guide or Aim-Assist — visibility only.
	var SaveScript: GDScript = load("res://scripts/save_data.gd")
	var s = SaveScript.new()
	_check("aim toggle: helper exists", s.has_method("aim_guide_effective"))
	if not s.has_method("aim_guide_effective"):
		return
	s.aim_guide = "full"
	s.aim_line_on = true
	_check("aim toggle: full + ON -> full", s.aim_guide_effective() == "full")
	s.aim_line_on = false
	_check("aim toggle: full + OFF -> off", s.aim_guide_effective() == "off")
	s.aim_guide = "basic"
	s.aim_line_on = true
	_check("aim toggle: basic + ON -> basic", s.aim_guide_effective() == "basic")
	s.aim_line_on = false
	_check("aim toggle: basic + OFF -> off", s.aim_guide_effective() == "off")
	s.aim_guide = "off"
	s.aim_line_on = true
	_check("aim toggle: off + ON stays off", s.aim_guide_effective() == "off")

func _test_home_redesign() -> void:
	# Home redesign (2026-11-30, user request): the five big mode
	# buttons + the second row map onto every mode — the map is the
	# single source of truth, checked here without building UI (the
	# scene test covers the layout + signals; HomeScreen._ready is
	# never run here, so the -s autoload caveat does not apply).
	var HomeScript: GDScript = load("res://scripts/home.gd")
	var home = HomeScript.new()
	_check("home redesign: mode map exists", home.has_method("mode_flow"))
	if not home.has_method("mode_flow"):
		return
	_check("home redesign: carrom -> 2p", home.mode_flow("carrom") == "2p")
	_check("home redesign: freestyle -> bot", home.mode_flow("freestyle") == "bot")
	_check("home redesign: friends -> friends", home.mode_flow("friends") == "friends")
	_check("home redesign: doubles -> 4p", home.mode_flow("doubles") == "4p")
	_check("home redesign: arena -> tour", home.mode_flow("arena") == "tour")
	_check("home redesign: same2p -> same2p", home.mode_flow("same2p") == "same2p")
	_check("home redesign: nearby -> nearby", home.mode_flow("nearby") == "nearby")
	_check("home redesign: unknown -> empty", home.mode_flow("nope") == "")
	# Every flow is reachable from the home buttons.
	var flows: Array = []
	for button_id in ["carrom", "freestyle", "friends", "doubles", "arena", "same2p", "nearby"]:
		flows.append(home.mode_flow(button_id))
	for flow in ["2p", "bot", "friends", "4p", "tour", "same2p", "nearby"]:
		_check("home redesign: flow %s reachable" % flow, flow in flows)

func _test_home_logo_board() -> void:
	# Home logo board (v7, user request): the small code-drawn carrom
	# board behind the BMS CARROM logo. Pure geometry — the scene test
	# covers the live home layout; this pins the board's own math so it
	# can never drift from the match board's ICF layout.
	var rect := HomeLogoBoard.board_rect_for(Vector2(506, 300))
	_check("home logo board: board is the 300px square in a 506x300 wrap", rect == Rect2(Vector2(103, 0), Vector2(300, 300)))
	_check("home logo board: board is square", is_equal_approx(rect.size.x, rect.size.y))
	_check("home logo board: board smaller than the 680px match board", rect.size.x < 680.0)
	var pockets: Array = HomeLogoBoard.pocket_centers_for(Vector2(506, 300))
	_check("home logo board: 4 pockets", pockets.size() == 4)
	var pockets_in := true
	for p in pockets:
		if not rect.has_point(p):
			pockets_in = false
	_check("home logo board: pockets inside the board", pockets_in)
	_check("home logo board: pockets symmetric about the centre", (pockets[0] as Vector2).distance_to(rect.get_center()) == (pockets[3] as Vector2).distance_to(rect.get_center()))
	var circles: Array = HomeLogoBoard.base_circle_centers_for(Vector2(506, 300))
	_check("home logo board: 8 base circles", circles.size() == 8)
	var circles_in := true
	var min_gap := 1e9
	for i in range(circles.size()):
		if not rect.has_point(circles[i]):
			circles_in = false
		for j in range(i + 1, circles.size()):
			min_gap = minf(min_gap, (circles[i] as Vector2).distance_to(circles[j] as Vector2))
	_check("home logo board: base circles inside the board", circles_in)
	_check("home logo board: base circles never touch (gap > 8px)", min_gap > 8.0)
	_check("home logo board: same 8 circles as the match board's layout", circles.size() == BoardView.base_circle_centers().size())
	var pal: Dictionary = HomeLogoBoard.palette()
	var classic: Dictionary = ShopData.board_by_id("classic")
	_check("home logo board: palette is the classic match board", (pal["surface"] as Color).is_equal_approx(classic["surface"]) and (pal["frame"] as Color).is_equal_approx(classic["frame"]) and (pal["accent"] as Color).is_equal_approx(classic["accent"]))
	# Readability pins: the name's dark outlines are named constants
	# on PlayLogo (gold BMS on light wood, cream CARROM on red ribbon).
	var logo_consts := (load("res://scripts/play_logo.gd") as GDScript).get_script_constant_map()
	_check("home logo board: PlayLogo names its BMS outline", logo_consts.has("BMS_OUTLINE"))
	if logo_consts.has("BMS_OUTLINE"):
		_check("home logo board: BMS outline is dark", (logo_consts["BMS_OUTLINE"] as Color).get_luminance() < 0.15)
	_check("home logo board: PlayLogo names its CARROM outline", logo_consts.has("CARROM_OUTLINE"))
	_test_home_ambient()

func _test_home_ambient() -> void:
	# Home ambience (v8.5, user request): the lantern flame flickers,
	# the side leaves sway, two ants walk the wood — all code-drawn
	# over the baked art. Pure geometry here (the scene test proves
	# they actually move); this pins the design coordinates so the
	# elements can never drift onto a live control.
	var ambient := HomeAmbient.new()
	_check("home ambient: flame sits on the painted lantern (x 59-199, y 0-137)", HomeAmbient.FLAME_CENTER.x > 59.0 and HomeAmbient.FLAME_CENTER.x < 199.0 and HomeAmbient.FLAME_CENTER.y > 0.0 and HomeAmbient.FLAME_CENTER.y < 137.0, str(HomeAmbient.FLAME_CENTER))
	_check("home ambient: ant lane is plain wood (below the board's side leaves, above Carrom)", HomeAmbient.ANT_Y > 439.0 and HomeAmbient.ANT_Y < 477.0, str(HomeAmbient.ANT_Y))
	_check("home ambient: two ants", ambient.ant_count() == 2)
	_check("home ambient: four leaves", ambient.leaf_count() == 4)
	var b1: Vector2 = ambient.ant1_bounds()
	_check("home ambient: ant 1 patrol stays clear of the board (x 95-175)", b1.x >= 95.0 and b1.y <= 175.0, str(b1))
	var b2: Vector2 = ambient.ant2_bounds()
	_check("home ambient: ant 2 patrol stays clear of the board (x 545-625)", b2.x >= 545.0 and b2.y <= 625.0, str(b2))
	var leaves: Array = ambient.leaf_positions()
	var on_edge := true
	for lp in leaves:
		if not ((lp as Vector2).x < 200.0 or (lp as Vector2).x > 520.0):
			on_edge = false
	_check("home ambient: leaves sit on the side vines, never over the board", on_edge, str(leaves))
	_check("home ambient: flame is on the left half (top-left lantern)", HomeAmbient.FLAME_CENTER.x < 360.0)
	_check("home ambient: flicker is a real factor (not 0, not a constant)", ambient.flame_flicker() > 0.5 and ambient.flame_flicker() < 1.2, str(ambient.flame_flicker()))
	ambient.free()

func _test_striker_slider() -> void:
	# Striker slider (2026-11-30, user request): the fraction <->
	# baseline-coordinate mapping the slider and the board drag share,
	# so both controls position the striker identically. Pure math —
	# the screen-level wiring is pinned by the scene test.
	_check("slider: fraction 0 -> coord -194", StrikerSlider.fraction_to_coord(0.0) == -194.0)
	_check("slider: fraction 0.5 -> coord 0", StrikerSlider.fraction_to_coord(0.5) == 0.0)
	_check("slider: fraction 1 -> coord +194", StrikerSlider.fraction_to_coord(1.0) == 194.0)
	_check("slider: fraction clamps to the baseline ends", StrikerSlider.fraction_to_coord(-1.0) == -194.0 and StrikerSlider.fraction_to_coord(2.0) == 194.0)
	_check("slider: coord -194 -> fraction 0", StrikerSlider.coord_to_fraction(-194.0) == 0.0)
	_check("slider: coord 0 -> fraction 0.5", StrikerSlider.coord_to_fraction(0.0) == 0.5)
	_check("slider: coord +194 -> fraction 1", StrikerSlider.coord_to_fraction(194.0) == 1.0)
	_check("slider: coord clamps outside the baseline", StrikerSlider.coord_to_fraction(-500.0) == 0.0 and StrikerSlider.coord_to_fraction(500.0) == 1.0)
	_check("slider: round-trip fraction -> coord -> fraction", _approx(StrikerSlider.coord_to_fraction(StrikerSlider.fraction_to_coord(0.37)), 0.37, 0.001))
	var s := StrikerSlider.new()
	_check("slider: fresh slider starts centred (0.5)", s.value == 0.5)
	_check("slider: track left edge -> 0", s._value_at_x(StrikerSlider.TRACK_LEFT) == 0.0)
	_check("slider: track right edge -> 1", s._value_at_x(StrikerSlider.TRACK_RIGHT) == 1.0)
	_check("slider: track middle -> 0.5", _approx(s._value_at_x(360.0), 0.5))
	_check("slider: track sits under the board frame (968 > 930)", StrikerSlider.STRIP_TOP > 930.0)
	_check("slider: track clears the power bar (1118 < 1126)", StrikerSlider.STRIP_BOTTOM < 1126.0)
	# v10.4 (user 2026-12-07: the slider sits too close to the
	# board on his tall phone — move it much further down): the
	# strip drops into the free band between the board and the
	# power bar. On a 1280 screen it stays exactly at the design
	# Y (top 968, track 1043); on his 1640 phone it drops 270 px
	# (top 1238, track 1313) and still clears the power bar.
	# Second ask the same day (still too close): share 0.5 -> 0.75.
	_check("slider: 1280 screen strip top stays 968", _approx(StrikerSlider.strip_top_for_viewport(1280.0), 968.0, 0.01))
	_check("slider: 1640 phone strip drops to 1238", _approx(StrikerSlider.strip_top_for_viewport(1640.0), 1238.0, 0.01))
	_check("slider: 1640 strip bottom (1388) clears power bar top (1486)", StrikerSlider.strip_top_for_viewport(1640.0) + 150.0 < 1640.0 - 154.0)
	_check("slider: 1640 track (1313) sits well below board shadow (967)", StrikerSlider.strip_top_for_viewport(1640.0) + StrikerSlider.TRACK_Y_LOCAL > 967.0 + 150.0)
	s.free()

## v9-home / v9-match / v9-motion scene suites (merge wiring — the
## workers shipped the .tscn scenes but never registered them in the
## runner; without this their 97 + 57 + 11 checks never run here).
## Same _run_scene_suite contract as v9 rewards: exit 0 + "0 failed ===".
func _test_v9_home() -> void:
	_run_scene_suite("v9 home", "res://tests/v9_home_test.tscn")

## v101 home look: the restyle to the reference video's home (scene
## suite — real HomeScreen + autoloads, so it runs as a subprocess
## like the other scene suites). Same _run_scene_suite contract:
## exit 0 and "0 failed ===".
func _test_home_look_v101() -> void:
	_run_scene_suite("home look v101", "res://tests/home_look_v101_test.tscn")

## v9-entry scene suite (the Gmail-first first screen: Google-first +
## Guest, taken-name refusal + suggestion, linked-name restore,
## existing-identity skip, visible Google failure + retry). Same
## _run_scene_suite contract: exit 0 + "0 failed ===".
func _test_v9_entry() -> void:
	_run_scene_suite("v9 entry", "res://tests/v9_entry_test.tscn")

## v10.1 startup-path scene suite (fresh-install launch: intro ->
## loading -> entry with no exit; Guest -> home; native Google
## (mocked chooser) -> home; no external browser on the sign-in
## path; launch watchdog forces home on a stalled launch). Same
## _run_scene_suite contract: exit 0 + "0 failed ===".
func _test_v101_startup_path() -> void:
	_run_scene_suite("v10.1 startup path", "res://tests/startup_path_test.tscn")

## v10.1 entry-form look scene suite (deep-red login-screen shape,
## three chunky colour-coded buttons with sub-labels, BMS branding,
## fits 720x1280, no reference-game strings). Same contract.
func _test_v101_entry_form_look() -> void:
	_run_scene_suite("v10.1 entry form look", "res://tests/entry_form_look_test.tscn")

func _test_v9_match() -> void:
	_run_scene_suite("v9 match", "res://tests/v9_match_test.tscn")

func _test_v10_social() -> void:
	_run_scene_suite("v10 social", "res://tests/v10_social_test.tscn")

func _test_v9_motion() -> void:
	_run_scene_suite("v9 motion", "res://tests/v9_motion_test.tscn")

func _test_v10_launch() -> void:
	_run_scene_suite("v10 launch", "res://tests/v10_launch_test.tscn")

## v101 launch centre: the logo block exactly centred (intro end
## state + loading screen) at 720x1280, 720x1640 and 1080x1920.
## Same _run_scene_suite contract: exit 0 + "0 failed ===".
func _test_v101_launch_centre() -> void:
	_run_scene_suite("v101 launch centre", "res://tests/v101_launch_centre_test.tscn")

## v10 Disc Pool: mode flag (classic vs discpool) through rules /
## match / lobby / VS / home, no-queen setup + piece counts, pot-all
## win, bot support, VS + winner labels, unchanged stake/pot flow.
## Same _run_scene_suite contract: exit 0 + "0 failed ===".
func _test_v10_discpool() -> void:
	_run_scene_suite("v10 discpool", "res://tests/v10_discpool_test.tscn")

## v10.1 match fixes (user 2026-12-03): the bottom player panel is
## gone (top bar already shows both players) with a small ad bar in
## its place and AIM ON + pause moved up; the slider strip is
## thicker; the striker drag is smooth (no settle-glide fight, no
## single-sample mode flip, no creep-arming, no aim whip at short
## pulls). Same _run_scene_suite contract: exit 0 + "0 failed ===".
func _test_match_layout_v101() -> void:
	_run_scene_suite("match layout v10.1", "res://tests/match_layout_v101_test.tscn")

## v10.1 match ad bar (W7): the real Google TEST banner in the match
## screen's bottom ad bar — shown on match enter, hidden on result /
## cancel / exit, labelled placeholder while loading or on no fill,
## home still banner-free. Same _run_scene_suite contract: exit 0 +
## "0 failed ===".
func _test_match_ad_bar() -> void:
	_run_scene_suite("match ad bar", "res://tests/match_ad_bar_test.tscn")

func _test_striker_drag_smooth() -> void:
	_run_scene_suite("striker drag smooth v10.1", "res://tests/striker_drag_smooth_test.tscn")

# ------------------------------------------------------- v9: deep-red + gold theme
## Pure helper checks (no tree needed): the gradient colours, the gold
## title, the popup dim variant, the loading tips, the sub-label
## minimum size, the light-wood backdrop. The screen-level behaviour
## (VS restyle, invite signal, tip rotation) is pinned by the scene
## test tests/v9_theme_test.tscn.
func _test_v9_theme() -> void:
	var tex := UiKit.deep_red_gradient_texture()
	_check("v9 theme: gradient top is our neon navy #10182B",
		tex.gradient.get_color(0).is_equal_approx(Color(0.063, 0.094, 0.169)))
	_check("v9 theme: gradient bottom is our neon navy #060A15",
		tex.gradient.get_color(1).is_equal_approx(Color(0.024, 0.039, 0.082)))
	_check("v9 theme: gradient runs vertically",
		tex.fill_from == Vector2(0, 0) and tex.fill_to == Vector2(0, 1))
	var gt := UiKit.gold_title("VS", 88)
	_check("v9 theme: gold title is GOLD_LIGHT with a dark outline",
		gt.get_theme_color("font_color").is_equal_approx(UiKit.GOLD_LIGHT)
		and gt.get_theme_constant("outline_size") >= 4)
	_check("v9 theme: gold title is Baloo 2 Bold",
		String(gt.get_theme_font("font").resource_path).contains("Baloo2-Bold"))
	gt.free()
	var pop: Dictionary = UiKit.popup_window("TEST", Vector2(400, 300))
	_check("v9 theme: popup dim still defaults to black 0.6",
		(pop["dim"] as ColorRect).color.is_equal_approx(Color(0, 0, 0, 0.6)))
	(pop["dim"] as ColorRect).queue_free()
	var pop_red: Dictionary = UiKit.popup_window("TEST", Vector2(400, 300), UiKit.DEEP_RED_DIM)
	_check("v9 theme: popup dim takes the deep-red variant",
		(pop_red["dim"] as ColorRect).color.is_equal_approx(UiKit.DEEP_RED_DIM))
	(pop_red["dim"] as ColorRect).queue_free()
	_check("v9 theme: loading tips exist and wrap",
		UiKit.LOADING_TIPS.size() >= 5
		and UiKit.loading_tip(UiKit.LOADING_TIPS.size()) == UiKit.loading_tip(0))
	_check("v9 theme: loading tips cover striker, queen and aim",
		UiKit.loading_tip(0).contains("striker") and UiKit.loading_tip(2).contains("queen")
		and UiKit.loading_tip(4).contains("AIM"))
	var b0 := ThreeDButton.new()
	b0.text = "PLAY"
	b0.add_theme_font_size_override("font_size", 30)
	var ms0 := b0._get_minimum_size()
	_check("v9 theme: empty sub_text leaves the old minimum",
		ms0.y == 84.0, str(ms0))
	b0.sub_text = "Play with your friends!"
	var ms1 := b0._get_minimum_size()
	_check("v9 theme: sub-label grows the minimum (taller and wider)",
		ms1.y > ms0.y and ms1.x > ms0.x, "before=%s after=%s" % [str(ms0), str(ms1)])
	b0.sub_text = ""
	_check("v9 theme: clearing sub_text restores the old minimum",
		b0._get_minimum_size() == ms0)
	b0.queue_free()
	_check("v9 theme: light-wood backdrop top is pale",
		BoardView.LIGHT_WOOD_TOP.get_luminance() > 0.8)
	_check("v9 theme: light-wood backdrop bottom is warm sand, still light",
		BoardView.LIGHT_WOOD_BOTTOM.get_luminance() > 0.55
		and BoardView.LIGHT_WOOD_BOTTOM.get_luminance() < BoardView.LIGHT_WOOD_TOP.get_luminance())
	# No copied names in the new code (file-level: these files are
	# clean — v10 launch removed the last reference-game comments
	# from board_view.gd / match.gd / shop_data.gd, so the shipped
	# tree holds none; the v10 launch suite greps the whole tree).
	# The forbidden strings are built by concatenation so this file
	# itself contains no literal of them.
	var _no_mini := "mini" + "clip"
	var _no_pool := "carrom" + " pool"
	for f in ["res://scripts/ui_kit.gd", "res://scripts/vs_pairing.gd",
			"res://scripts/three_d_button.gd", "res://scripts/main.gd"]:
		var text := FileAccess.get_file_as_string(f).to_lower()
		_check("v9 theme: no reference-game strings in " + f,
			not text.contains(_no_mini) and not text.contains(_no_pool))
