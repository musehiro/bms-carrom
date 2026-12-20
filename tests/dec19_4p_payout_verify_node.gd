extends Node
## Dec 19 (user): 4 players put in 500 each, winning pair should
## EACH get 1000 (pot 2000 split by the pair) — he got 500.
## Simulates the real paths end to end at stake 500:
##  A) bot-fallback 4P (local bots, seat 0) win -> held pot -> Win
##     page claim (Main's exact handover amounts).
##  B) real online 4P, local seat 2, partner (seat 0) wins.
##  C) loss pays 0; D) pure Stakes/stage math every seat.
## xvfb-run godot --resolution 720x1640 --path . res://tests/dec19_4p_payout_verify.tscn -- <outdir>
var OUT := "/tmp/4ppayout"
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

func _shot(nm: String) -> void:
	await _frames(25)
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + "/" + nm)
	print("SHOT: ", nm, " ", img.get_size())

func _roster(stake: int) -> Array:
	return [
		{"name": "Alice", "level": 30, "stake": stake, "seat": 0, "avatar_id": ""},
		{"name": "Ruwan", "level": 12, "stake": stake, "seat": 1, "avatar_id": ""},
		{"name": "PartnerPal", "level": 18, "stake": stake, "seat": 2, "avatar_id": ""},
		{"name": "Lefty", "level": 9, "stake": stake, "seat": 3, "avatar_id": ""}]

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		OUT = args[0]
	DirAccess.make_dir_recursive_absolute(OUT)
	var save_bytes := FileAccess.get_file_as_bytes(Save.SAVE_PATH)
	var snap := {}
	for k in ["player_name", "xp", "coins", "gems", "tutorial_seen", "world_rank",
			"equipped_striker", "equipped_trail", "equipped_board", "equipped_puck",
			"pending_stake", "pending_pot", "matches_played", "matches_won",
			"online_wins", "tour_wins", "win_streak", "total_coins_pocketed",
			"match_points", "interstitial_counter", "total_match_winnings"]:
		snap[k] = Save.get(k)
	Save.player_name = "BUDDHIKA"
	Save.xp = 29 * 500
	Save.tutorial_seen = true
	Save.world_rank = 0
	Save.pending_stake = 0
	Save.pending_pot = 0

	# --- D) Pure math: 4 x 500 -> pot 2000, each winner 1000. ---
	_check("pot_4p [500,500,500,500] == 2000",
		Stakes.pot_4p([500, 500, 500, 500]) == 2000)
	for seat in range(4):
		_check("payout_4p win seat %d == 1000" % seat,
			Stakes.payout_4p([500, 500, 500, 500], seat, "win") == 1000,
			str(Stakes.payout_4p([500, 500, 500, 500], seat, "win")))
	_check("stage card Negombo 4P: pot 2000, each winner 1000",
		Stakes.stage_pot(500, 4) == 2000 and Stakes.stage_per_winner(500, 4) == 1000)
	_check("payout_4p loss == 0, draw refunds 500",
		Stakes.payout_4p([500, 500, 500, 500], 0, "loss") == 0
		and Stakes.payout_4p([500, 500, 500, 500], 0, "draw") == 500)

	# --- A) Bot-fallback 4P win, seat 0, stake 500 each. ---
	Save.coins = 10000
	Save.save()
	var m := MatchScreen.new()
	m.setup_4p(_roster(500), 0, 0, null, true, "classic", true)
	add_child(m)
	await _frames(15)
	_check("A entry locked: 10000 -> 9500", Save.coins == 9500, str(Save.coins))
	_check("A stakes4 all 500, pot 2000",
		m.stakes4 == [500, 500, 500, 500] and Stakes.pot_4p(m.stakes4) == 2000,
		str(m.stakes4))
	m.rules_state["over"] = true
	m.rules_state["winner"] = 0
	m._show_result()
	await _frames(5)
	print("A held=", m.last_result_held, " pot=", m.last_result_pot,
		" pending_pot=", Save.pending_pot, " coins=", Save.coins)
	_check("A win holds 1000 (not 500)",
		m.last_result_pot == 1000 and m.last_result_held == 1000
		and Save.pending_pot == 1000,
		"pot=%d held=%d pending=%d" % [m.last_result_pot, m.last_result_held, Save.pending_pot])
	# Main's exact Win-page handover, then the pedestal claim.
	var flow = preload("res://scripts/win_lose_flow.gd").new()
	flow.won = true
	flow.win_coins = m.last_result_pot
	flow.coins_claimable = m.last_result_held
	flow.already_credited = m.last_result_credited
	flow.bonus_base = m.last_result_pot
	flow.entry_fee = m.your_stake
	flow.result_info = m.last_result_info
	_check("A result line names pot 2000 + share 1000",
		m.last_result_info.contains("Pot ◉2000")
		and m.last_result_info.contains("your share ◉1000"),
		m.last_result_info)
	flow.player_name = Save.player_name
	flow.opponent_name = m.opponent_name
	add_child(flow)
	flow.show_banner()
	m.visible = false
	await _frames(15)
	_check("A win page pedestal shows +1000",
		flow._ped_labels.size() >= 1
		and String((flow._ped_labels[0] as Label).text).contains("1,000"),
		String((flow._ped_labels[0] as Label).text) if flow._ped_labels.size() >= 1 else "no pedestal")
	await _shot("win-4p-500each.png")
	var claimed: int = flow.claim_coins()
	print("A claimed=", claimed, " coins=", Save.coins)
	_check("A claim credits exactly 1000 -> balance 10500",
		claimed == 1000 and Save.coins == 10500,
		"claimed=%d coins=%d" % [claimed, Save.coins])
	_check("A claim clears pending_pot, second claim pays 0",
		Save.pending_pot == 0 and flow.claim_coins() == 0 and Save.coins == 10500)
	flow.queue_free()
	m.queue_free()
	await _frames(5)

	# --- B) Real online 4P, local seat 2, partner seat 0 wins. ---
	Save.coins = 10000
	Save.pending_pot = 0
	Save.save()
	var m2 := MatchScreen.new()
	m2.setup_4p(_roster(500), 2, 0, null, true, "classic", false)
	add_child(m2)
	await _frames(15)
	m2._any_real_shot = true
	_check("B entry locked: 10000 -> 9500", Save.coins == 9500, str(Save.coins))
	m2.rules_state["over"] = true
	m2.rules_state["winner"] = 0 # partner wins -> my team wins
	m2._show_result()
	await _frames(5)
	print("B held=", m2.last_result_held, " pot=", m2.last_result_pot,
		" pending_pot=", Save.pending_pot)
	_check("B partner win holds 1000 for me",
		m2.last_result_won and m2.last_result_pot == 1000
		and m2.last_result_held == 1000 and Save.pending_pot == 1000,
		"won=%s pot=%d held=%d" % [str(m2.last_result_won), m2.last_result_pot, m2.last_result_held])
	m2.queue_free()
	await _frames(5)

	# --- C) Loss: opponent team wins, nothing credited. ---
	Save.coins = 10000
	Save.pending_pot = 0
	Save.save()
	var m3 := MatchScreen.new()
	m3.setup_4p(_roster(500), 0, 0, null, true, "classic", true)
	add_child(m3)
	await _frames(15)
	m3.rules_state["over"] = true
	m3.rules_state["winner"] = 1
	m3._show_result()
	await _frames(5)
	_check("C loss: stake gone, no pot held",
		Save.coins == 9500 and m3.last_result_pot == 0 and Save.pending_pot == 0,
		"coins=%d pot=%d" % [Save.coins, m3.last_result_pot])
	m3.queue_free()
	await _frames(5)

	for k in snap:
		Save.set(k, snap[k])
	if not save_bytes.is_empty():
		var f := FileAccess.open(Save.SAVE_PATH, FileAccess.WRITE)
		f.store_buffer(save_bytes)
		f.close()
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
