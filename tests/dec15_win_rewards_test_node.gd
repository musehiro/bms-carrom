extends Node
## Dec 15 (user): Win rewards tap-to-claim calculation proof.
## At several pot/entry sizes: shown coins/gems/bonus must equal
## the exact balance increase on claim, no double claim, leaving
## claims the rest, already-paid (COLLECT/DOUBLE) never pays again,
## lose refund pays the shown amount. Prints a CALC table.
## Run: godot --headless --path . res://tests/dec15_win_rewards_test.tscn

const SAVE_PATH := "user://bms_carrom_save.cfg"
var _passed := 0
var _failed := 0
var _saved_cfg := ""
var _had_save := false

func _ready() -> void:
	_had_save = FileAccess.file_exists(SAVE_PATH)
	if _had_save:
		_saved_cfg = FileAccess.get_file_as_string(SAVE_PATH)
	_run()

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

func _find_button(root: Node, prefix: String) -> Button:
	for n in root.get_children():
		if n is Button and String((n as Button).text).begins_with(prefix):
			return n
		var found := _find_button(n, prefix)
		if found:
			return found
	return null

func _make_flow(pot: int, entry: int, claimable: int, already: int, chest: bool) -> WinLoseFlow:
	var flow := WinLoseFlow.new()
	flow.won = true
	flow.win_coins = already if already > 0 else pot
	flow.coins_claimable = claimable
	flow.already_credited = already
	flow.bonus_base = pot
	flow.win_gems = WinLoseFlow.gems_for_pot(pot)
	flow.chest_awarded = chest
	flow.entry_fee = entry
	flow.player_name = "Bm"
	flow.opponent_name = "VISHAN"
	add_child(flow)
	return flow

func _run() -> void:
	print("CALC | pot | entry | shown_coins | shown_gems | bonus_pct | shown_bonus | coins_before | coins_after | coins_diff | gems_before | gems_after | gems_diff")
	# Rows: [pot, bonus_pct] — entry is half the pot (1v1 both stakes).
	var rows := [[200, 30], [10000, 50], [60000, 40], [100000, 100], [250000, 70]]
	for row in rows:
		var pot: int = row[0]
		var pct: int = row[1]
		var entry := pot / 2
		Save.coins = 500000
		Save.gems = 10
		Save.pending_pot = pot
		var flow := _make_flow(pot, entry, pot, 0, true)
		await _frames(3)
		flow.show_banner()
		await _frames(5)
		var shown_coins := flow.win_coins
		var shown_gems := flow.win_gems
		var coins_before := Save.coins
		var gems_before := Save.gems
		# Tap the coins + gems + chest pedestals (the real buttons).
		flow._ped_buttons[0].pressed.emit()
		flow._ped_buttons[1].pressed.emit()
		flow._ped_buttons[2].pressed.emit()
		await _frames(2)
		# Double-tap everything: must pay nothing extra.
		flow._ped_buttons[0].pressed.emit()
		flow._ped_buttons[1].pressed.emit()
		flow.claim_all_rewards()
		var coins_mid := Save.coins
		var gems_mid := Save.gems
		_check("pot %d: claim credits shown coins exactly" % pot,
			coins_mid - coins_before == shown_coins,
			"diff=%d shown=%d" % [coins_mid - coins_before, shown_coins])
		_check("pot %d: claim credits shown gems exactly" % pot,
			gems_mid - gems_before == shown_gems,
			"diff=%d shown=%d" % [gems_mid - gems_before, shown_gems])
		_check("pot %d: pending_pot cleared on claim" % pot, Save.pending_pot == 0)
		# Bonus-% step: spinner frozen at pct, ad earns, exact credit.
		# Dec 16: CONTINUE now exits via interstitial; the legacy
		# Coin Rewards page is exercised directly here.
		flow.show_coin_rewards()
		await _frames(3)
		flow._pct = pct
		flow._update_amount()
		var shown_bonus := WinLoseFlow.bonus_for(pot, pct)
		var collect := _find_button(flow, "Collect")
		_check("pot %d: Collect button found" % pot, collect != null)
		if collect:
			collect.pressed.emit()
		await _frames(2)
		_check("pot %d: bonus frozen at shown amount" % pot,
			flow._bonus_amount == shown_bonus,
			"frozen=%d shown=%d" % [flow._bonus_amount, shown_bonus])
		flow.on_bonus_ad_earned()
		flow.on_bonus_ad_earned() # second earn must pay nothing
		var coins_after := Save.coins
		_check("pot %d: bonus credits shown amount exactly once" % pot,
			coins_after - coins_mid == shown_bonus,
			"diff=%d shown=%d" % [coins_after - coins_mid, shown_bonus])
		print("CALC | %d | %d | %d | %d | %d%% | %d | %d | %d | %d | %d | %d | %d" % [
			pot, entry, shown_coins, shown_gems, pct, shown_bonus,
			coins_before, coins_after, coins_after - coins_before,
			gems_before, Save.gems, Save.gems - gems_before])
		flow.queue_free()
		await _frames(3)
	# Already paid on the match screen (COLLECT pot / DOUBLE 2x):
	# tapping the pedestal must pay nothing again; gems still claim.
	for already in [60000, 120000]:
		Save.coins = 500000
		Save.gems = 10
		Save.pending_pot = 0
		var flow2 := _make_flow(60000, 30000, 0, already, true)
		await _frames(3)
		flow2.show_banner()
		await _frames(5)
		flow2._ped_buttons[0].pressed.emit()
		flow2._ped_buttons[1].pressed.emit()
		flow2.claim_all_rewards()
		_check("already paid %d: pedestal pays 0 extra coins" % already,
			Save.coins == 500000, "coins=%d" % Save.coins)
		_check("already paid %d: gems +1 credited" % already, Save.gems == 11)
		flow2.queue_free()
		await _frames(3)
	# Leaving without tapping claims everything (never lost).
	Save.coins = 500000
	Save.gems = 10
	Save.pending_pot = 60000
	var flow3 := _make_flow(60000, 30000, 60000, 0, false)
	await _frames(3)
	flow3.show_banner()
	await _frames(5)
	_check("chest full: plate says FULL", flow3._ped_labels[2].text == "FULL",
		flow3._ped_labels[2].text)
	flow3._banner_home()
	_check("leave without tap: coins+gems claimed", Save.coins == 560000 and Save.gems == 11,
		"coins=%d gems=%d" % [Save.coins, Save.gems])
	flow3.queue_free()
	await _frames(3)
	# Lose refund: entry 30,000 at 40% shows and credits 12,000.
	Save.coins = 500000
	var flow4 := WinLoseFlow.new()
	flow4.won = false
	flow4.entry_fee = 30000
	flow4.player_name = "Bm"
	flow4.opponent_name = "VISHAN"
	add_child(flow4)
	await _frames(3)
	flow4.show_coin_rewards()
	await _frames(3)
	flow4._pct = 40
	flow4._update_amount()
	var collect4 := _find_button(flow4, "Collect")
	if collect4:
		collect4.pressed.emit()
	await _frames(2)
	flow4.on_bonus_ad_earned()
	_check("lose refund 40% of 30000 credits 12000 exactly",
		Save.coins == 512000, "coins=%d" % Save.coins)
	print("CALC | lose entry 30000 | refund 40%% | shown 12000 | before 500000 | after %d | diff %d" % [Save.coins, Save.coins - 500000])
	flow4.queue_free()
	# Gems formula bounds (Rev 7 scarcity).
	_check("gems: pot 0/200/49999 -> 0", WinLoseFlow.gems_for_pot(0) == 0
		and WinLoseFlow.gems_for_pot(200) == 0 and WinLoseFlow.gems_for_pot(49999) == 0)
	_check("gems: pot 50000/199999 -> 1", WinLoseFlow.gems_for_pot(50000) == 1
		and WinLoseFlow.gems_for_pot(199999) == 1)
	_check("gems: pot 200000/999999 -> 2 cap", WinLoseFlow.gems_for_pot(200000) == 2
		and WinLoseFlow.gems_for_pot(999999) == 2)
	_restore()
	print("WIN_REWARDS_DONE passed=%d failed=%d" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)

func _restore() -> void:
	if _had_save:
		var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		if f:
			f.store_string(_saved_cfg)
			f.close()
		Save.load_save()
	elif FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(SAVE_PATH)
		Save.load_save()
