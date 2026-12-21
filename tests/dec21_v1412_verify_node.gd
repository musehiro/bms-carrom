extends Node

## Dec 21 v14.12 verify: two-ad sequences settle once, shop Royal
## Rewards daily/trial rules, Freestyle any-piece rules + carousel
## card order. Headless (simulated ads off-Android only).
## Run: godot --headless --path . res://tests/dec21_v1412_verify.tscn

var _passed := 0
var _failed := 0

func _check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		_passed += 1
		print("PASS: ", name)
	else:
		_failed += 1
		print("FAIL: ", name, (" — " + detail if detail != "" else ""))

func _ready() -> void:
	_run()

func _run() -> void:
	print("=== v14.12 verify ===")
	# --- Freestyle rules: any piece counts, board-clear win (Dec 21 night) ---
	var st := CarromRules.fresh_state(0, 2, "freestyle")
	_check("freestyle mode kept", String(st["game_mode"]) == "freestyle")
	_check("freestyle board total 19", CarromRules.pieces_per_side(st) == 19)
	CarromRules.resolve_shot(st, ["black", "queen"], false)
	_check("any piece counts for shooter", int(st["pocketed"][0]) == 2 and int(st["pocketed"][1]) == 0, str(st["pocketed"]))
	_check("pocket keeps turn", int(st["turn"]) == 0)
	CarromRules.resolve_shot(st, [], false)
	_check("miss passes turn rightward", int(st["turn"]) == 1)
	# 4P: 10 pieces with pieces remaining is NOT a win (user Dec 21 night)
	var st4 := CarromRules.fresh_state(0, 4, "freestyle")
	st4["pocketed"] = [9, 3]
	CarromRules.resolve_shot(st4, ["white"], false)
	_check("4p freestyle no early win at 10", not bool(st4["over"]))
	var st4b := CarromRules.fresh_state(0, 4, "freestyle")
	for i in range(4):
		CarromRules.resolve_shot(st4b, [], false)
	_check("4p turn rotates 0-1-2-3-0", int(st4b["turn"]) == 0)
	# foul: disc in returns one piece, turn passes
	var stf := CarromRules.fresh_state(0, 2, "freestyle")
	stf["pocketed"] = [3, 0]
	CarromRules.resolve_shot(stf, ["black"], true)
	_check("freestyle foul returns one + passes", int(stf["pocketed"][0]) == 3 and int(stf["turn"]) == 1, str(stf["pocketed"]))
	# classic unchanged: opponent piece counts for opponent
	var stc := CarromRules.fresh_state(0, 2, "classic")
	CarromRules.resolve_shot(stc, ["black"], false)
	_check("classic unchanged", int(stc["pocketed"][1]) == 1)

	# --- Shop Royal Rewards ---
	var coins_before: int = Save.coins
	Save.shop_free_claim = ""
	Save.shop_pucks_claim = ""
	Save.shop_trail_claim = ""
	_check("royal coins available", ShopData.royal_available(Save, "coins"))
	var r1: Dictionary = ShopData.claim_free_coins(Save)
	_check("royal coins +500 once", bool(r1["ok"]) and Save.coins == coins_before + 500)
	_check("royal coins blocked same day", not ShopData.royal_available(Save, "coins"))
	var rp: Dictionary = ShopData.claim_royal_pucks(Save)
	_check("royal pucks x5 trial equipped", bool(rp["ok"]) and Save.trial_puck_left == 5 and Save.equipped_puck == Save.trial_puck_id)
	_check("royal pucks not owned permanent", not Save.owned_pucks.has(Save.trial_puck_id) or Save.trial_puck_id == "")
	_check("royal pucks blocked same day", not ShopData.royal_available(Save, "pucks"))
	var rt: Dictionary = ShopData.claim_royal_trail(Save)
	_check("royal trail x5 trial equipped", bool(rt["ok"]) and Save.trial_trail_left == 5 and Save.equipped_trail == Save.trial_trail_id)
	for i in range(5):
		Save.consume_trial_charges()
	_check("trial charges spent after 5 matches", Save.trial_puck_left == 0 and Save.trial_trail_left == 0)
	_check("own puck restored", Save.owned_pucks.has(Save.equipped_puck))
	_check("countdown positive", Save.seconds_to_midnight() > 0)
	# money/gem items still never free
	var gems_before: int = Save.gems
	var rm: Dictionary = ShopData.buy_money_item(Save, "50 gems", "$0.99")
	_check("money item grants nothing", not bool(rm["ok"]) and Save.gems == gems_before)
	var rc: Dictionary = ShopData.buy_chest(Save, 100)
	_check("gem chest refuses when short or deducts", (not bool(rc["ok"]) and Save.gems == gems_before) or Save.gems == gems_before - 100)

	# --- Two-ad rewarded sequence settles once (simulated) ---
	var earned := [0]
	var failed := [0]
	var on_e := func(_r: String, _s: bool) -> void: earned[0] += 1
	var on_f := func(_r: String) -> void: failed[0] += 1
	Ads.rewarded_earned.connect(on_e)
	Ads.rewarded_failed.connect(on_f)
	Ads.show_rewarded("dec21_test", 2)
	await get_tree().create_timer(4.0).timeout
	_check("two rewarded ads -> earned once", earned[0] == 1 and failed[0] == 0, "earned=%d failed=%d" % [earned[0], failed[0]])
	Ads.rewarded_earned.disconnect(on_e)
	Ads.rewarded_failed.disconnect(on_f)

	# --- Two interstitials -> closed once ---
	var closed := [0]
	var on_c := func() -> void: closed[0] += 1
	Ads.interstitial_closed.connect(on_c)
	Save.ad_free_until = 0
	Ads.show_interstitial_always(2)
	await get_tree().create_timer(8.0).timeout
	_check("two interstitials -> closed once", closed[0] == 1, "closed=%d" % closed[0])
	Ads.interstitial_closed.disconnect(on_c)

	# --- Freestyle carousel card order ---
	var car = preload("res://scripts/stage_carousel.gd").new()
	car.freestyle = true
	car.mode_name = "Freestyle"
	add_child(car)
	await get_tree().process_frame
	var order: Array = []
	for d in car._data.slice(0, 6):
		order.append("%dP/%d" % [int(d[3]), int(d[2])])
	_check("carousel 2P low,4P low,2P higher,4P higher",
		order == ["2P/500", "4P/500", "2P/1000", "4P/1000", "2P/2500", "4P/2500"], str(order))
	car.queue_free()

	print("=== v14.12 verify: %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)
