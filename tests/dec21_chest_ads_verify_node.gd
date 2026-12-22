extends Node
## Dec 21 fix 7 verify: middle gems/chest pedestal tap froze/
## exited the app in a 4P win. Middle pedestal now claims the
## gems shown (never an ad; +0 greyed, harmless), WATCH AD is
## the only two-ad extra, Ads sequences are generation/identity
## guarded, preloads are single-flight and never load behind a
## showing ad, exit during optional loading cancels it.
## Headless: godot --headless --path . \
##   res://tests/dec21_chest_ads_verify.tscn -- <outdir>
## Screenshot: xvfb-run godot --resolution 720x1640 --path . \
##   res://tests/dec21_chest_ads_verify.tscn -- <outdir>
var OUT := "/tmp/dec21_chest_ads"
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

func _wait_until(cond: Callable, timeout_sec: float) -> bool:
	var waited := 0.0
	while waited < timeout_sec:
		if bool(cond.call()):
			return true
		await get_tree().create_timer(0.1).timeout
		waited += 0.1
	return bool(cond.call())

func _shot(nm: String) -> void:
	await _frames(45)
	var img := get_viewport().get_texture().get_image()
	if img != null:
		img.save_png(OUT + "/" + nm)
		print("SHOT: ", nm, " ", img.get_size())

func _reset_ads() -> void:
	Ads.cancel_sequence()
	Ads._simulated = true
	Ads._force_plugin_live_for_test = false
	Ads._rewarded_active = false
	Ads._interstitial_in_flight = false
	Ads._rewarded_showing = false
	Ads._interstitial_showing = false
	Ads._rewarded_loading = false
	Ads._interstitial_loading = false
	Ads._preload_rewarded_loading = false
	Ads._preload_interstitial_loading = false
	Ads._preload_rewarded_token += 1
	Ads._preload_interstitial_token += 1
	Ads._preload_deferred = false
	Ads._preloaded_rewarded = null
	Ads._preloaded_interstitial = null
	Ads._rewarded_ad = null
	Ads._interstitial_ad = null
	Ads._rewarded_show_pending = false
	Ads._interstitial_show_pending = false
	Ads._last_rewarded_msec = -10000
	Ads._last_interstitial_msec = -10000
	Ads._disarm_timeout()
	if Ads._rewarded_timer:
		Ads._rewarded_timer.queue_free()
		Ads._rewarded_timer = null
	if Ads._sim_interstitial_timer:
		Ads._sim_interstitial_timer.queue_free()
		Ads._sim_interstitial_timer = null
	Ads._free_sim_chrome()
	Save.ad_free_until = 0

func _make(won: bool, pot: int, entry: int, chest: bool,
		opp: String = "BOT") -> WinLoseFlow:
	var f := WinLoseFlow.new()
	f.won = won
	f.win_coins = pot
	f.coins_claimable = pot if won else 0
	f.bonus_base = pot
	f.win_gems = WinLoseFlow.gems_for_pot(pot) if won else 0
	f.chest_awarded = chest
	f.entry_fee = entry
	f.player_name = "Buddhika"
	f.opponent_name = opp
	add_child(f)
	return f

## Wire a flow to Ads exactly as Main does (extra/small = two
## rewarded, exit = two interstitials). Returns [kinds, finished,
## disconnect_callable].
func _wire(f: WinLoseFlow) -> Array:
	var kinds: Array = []
	var finished: Array = []
	var conns: Array = []
	var on_kind := func(kind: String) -> void:
		kinds.append(kind)
		if kind == "exit":
			Ads.show_interstitial_always(2)
		else:
			Ads.show_rewarded("winlose_" + kind, 2)
	var on_rstarted := func(_r: String) -> void:
		if is_instance_valid(f):
			f.on_optional_ad_started()
	var on_rearned := func(r: String, _s: bool) -> void:
		if r.begins_with("winlose_") and is_instance_valid(f):
			f.on_optional_ad_earned()
	var on_rfailed := func(r: String) -> void:
		if r.begins_with("winlose_") and is_instance_valid(f):
			f.on_optional_ad_failed()
	var on_istarted := func() -> void:
		if is_instance_valid(f):
			f.on_exit_ad_started()
	var on_iclosed := func() -> void:
		if is_instance_valid(f):
			f.exit_after_interstitial()
	var on_ifailed := func() -> void:
		if is_instance_valid(f):
			f.exit_after_interstitial(true)
	var on_finished := func(w: bool, c: int) -> void:
		finished.append([w, c])
	f.ad_requested.connect(on_kind)
	f.finished.connect(on_finished)
	Ads.rewarded_started.connect(on_rstarted)
	Ads.rewarded_earned.connect(on_rearned)
	Ads.rewarded_failed.connect(on_rfailed)
	Ads.interstitial_started.connect(on_istarted)
	Ads.interstitial_closed.connect(on_iclosed)
	Ads.interstitial_failed.connect(on_ifailed)
	conns = [on_rstarted, on_rearned, on_rfailed,
		on_istarted, on_iclosed, on_ifailed]
	var disconnect_all := func() -> void:
		Ads.rewarded_started.disconnect(conns[0])
		Ads.rewarded_earned.disconnect(conns[1])
		Ads.rewarded_failed.disconnect(conns[2])
		Ads.interstitial_started.disconnect(conns[3])
		Ads.interstitial_closed.disconnect(conns[4])
		Ads.interstitial_failed.disconnect(conns[5])
	return [kinds, finished, disconnect_all]

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		OUT = args[0]
	DirAccess.make_dir_recursive_absolute(OUT)
	_run()

func _run() -> void:
	print("=== dec21 chest/ads fix 7 verify ===")
	var snap := {"coins": Save.coins, "gems": Save.gems,
		"pending_pot": Save.pending_pot,
		"ad_free_until": Save.ad_free_until}
	_reset_ads()

	# --- 1. Middle pedestal claims gems, never an ad (2P win) ---
	Save.coins = 500000
	Save.gems = 10
	Save.pending_pot = 60000
	var f := _make(true, 60000, 30000, true)
	var w := _wire(f)
	await _frames(3)
	f.show_banner()
	await _shot("win-pedestals.png")
	_check("win: 3 pedestals built", f._ped_buttons.size() == 3)
	_check("win: gems label +1", f._ped_labels[1].text == "+1",
		f._ped_labels[1].text)
	f._ped_buttons[1].pressed.emit()
	f._ped_buttons[1].pressed.emit() # double-tap
	_check("middle tap claims gems once", Save.gems == 11, str(Save.gems))
	_check("middle tap starts NO ad", w[0].is_empty(), str(w[0]))
	_check("middle label ticked", f._ped_labels[1].text == "+1 ✓",
		f._ped_labels[1].text)
	# chest tap (2P win) + double-tap
	f._ped_buttons[2].pressed.emit()
	f._ped_buttons[2].pressed.emit()
	_check("chest tap claims once, no ad",
		f._ped_labels[2].text == "CHEST ✓" and w[0].is_empty(),
		f._ped_labels[2].text)
	await _shot("win-pedestals-claimed.png")
	w[2].call()
	f.queue_free()
	await _frames(5)
	_reset_ads()

	# --- 2. Gems = 0: +0 greyed, tap harmless, no ad ---
	Save.gems = 10
	f = _make(true, 10000, 5000, false) # pot < 50k -> 0 gems, chest FULL
	w = _wire(f)
	await _frames(3)
	f.show_banner()
	await _frames(10)
	_check("gems0 label +0 greyed", f._ped_labels[1].text == "+0"
		and f._ped_labels[1].modulate.r < 0.7,
		f._ped_labels[1].text + " " + str(f._ped_labels[1].modulate))
	_check("chest FULL label", f._ped_labels[2].text == "FULL")
	f._ped_buttons[1].pressed.emit()
	f._ped_buttons[1].pressed.emit()
	f._ped_buttons[2].pressed.emit() # FULL chest tap: no crash
	_check("gems0 tap safe: no gems, no ad",
		Save.gems == 10 and w[0].is_empty(), str(w[0]))
	_check("gems0 ticked +0", f._ped_labels[1].text == "+0 ✓",
		f._ped_labels[1].text)
	w[2].call()
	f.queue_free()
	await _frames(5)
	_reset_ads()

	# --- 3. 4P win middle+chest; lose banner chest claim safe ---
	Save.gems = 20
	f = _make(true, 60000, 20000, true, "Amal + Nimal + Saman")
	w = _wire(f)
	await _frames(3)
	f.show_banner()
	await _frames(10)
	f._ped_buttons[1].pressed.emit()
	f._ped_buttons[2].pressed.emit()
	_check("4P win middle+chest claim, no ad/freeze",
		Save.gems == 21 and w[0].is_empty()
		and f._ped_labels[2].text == "CHEST ✓", str(w[0]))
	w[2].call()
	f.queue_free()
	await _frames(5)
	_reset_ads()
	f = _make(false, 0, 30000, false)
	w = _wire(f)
	await _frames(3)
	f.show_banner()
	await _frames(10)
	_check("lose: no pedestals, claim_chest safe",
		f._ped_buttons.is_empty() and not f.claim_chest())
	await _shot("lose.png")
	w[2].call()
	f.queue_free()
	await _frames(5)
	_reset_ads()

	# --- 4. WATCH AD: two simulated slots, earn once, controls
	#        disabled while playing; exit = claim-all + 2 ads ---
	Save.coins = 500000
	Save.gems = 10
	Save.pending_pot = 60000
	f = _make(true, 60000, 30000, true)
	w = _wire(f)
	await _frames(3)
	f.show_banner()
	await _frames(10)
	f._ad_button.pressed.emit()
	f._ad_button.pressed.emit() # double-tap
	_check("watch ad requested once", w[0] == ["extra"], str(w[0]))
	_check("pedestals+HOME disabled while ad playing (no X, Dec 22)",
		f._ped_buttons[0].disabled and f._ped_buttons[1].disabled
		and f._ped_buttons[2].disabled and f._x_button == null
		and f._exit_buttons.size() == 1 and f._exit_buttons[0].disabled) # Dec 22 HOME only
	f._ped_buttons[1].pressed.emit() # bypass attempt while busy
	_check("pedestal tap during ad claims nothing", Save.gems == 10)
	var earned_ok: bool = await _wait_until(
		func() -> bool: return Save.coins == 560000, 5.0)
	_check("two ad slots credit extra once (+60000)",
		earned_ok and Save.coins == 560000, str(Save.coins))
	_check("controls re-enabled, ad button spent",
		not f._ped_buttons[1].disabled and f._x_button == null
		and f._ad_button.disabled)
	f._ad_button.pressed.emit()
	_check("watch ad cannot re-run after credit", w[0] == ["extra"])
	# Exit: claim-all first, two interstitials, finished once.
	f._exit_buttons[0].pressed.emit()
	f._exit_buttons[0].pressed.emit()
	_check("exit claims gems+coins before ads",
		Save.gems == 11 and Save.coins == 620000,
		"gems=%d coins=%d" % [Save.gems, Save.coins])
	_check("exit requested once, not finished yet",
		w[0] == ["extra", "exit"] and w[1].is_empty(), str(w[0]))
	var exited: bool = await _wait_until(
		func() -> bool: return w[1].size() == 1, 9.0)
	_check("exit after 2 interstitials, finished once",
		exited and w[1].size() == 1, str(w[1]))
	_check("no double credit on exit", Save.coins == 620000
		and Save.gems == 11)
	w[2].call()
	f.queue_free()
	await _frames(5)
	_reset_ads()

	# --- 5. Simulated early close: no reward, controls back ---
	Save.coins = 500000
	f = _make(true, 60000, 30000, true)
	w = _wire(f)
	await _frames(3)
	f.show_banner()
	await _frames(10)
	f._ad_button.pressed.emit()
	await _frames(5)
	_check("sim ad chrome up", Ads._ad_chrome != null)
	if Ads._ad_chrome != null:
		Ads._ad_chrome._on_close_pressed()
	await _frames(5)
	_check("early close: no credit, button live again",
		Save.coins == 500000 and not f._ad_button.disabled
		and not f._ped_buttons[1].disabled)
	w[2].call()
	f.queue_free()
	await _frames(5)
	_reset_ads()

	# --- 6. Real-path state machine with fake ad objects ---
	Ads._simulated = false
	Ads._force_plugin_live_for_test = true
	Ads._preload_load_starts = {"rewarded": 0, "interstitial": 0}
	# 6a preload single-flight + serialized formats
	for i in range(5):
		Ads.preload_ads()
	_check("preload single-flight, one format at a time",
		int(Ads._preload_load_starts["rewarded"]) == 1
		and int(Ads._preload_load_starts["interstitial"]) == 0,
		str(Ads._preload_load_starts))
	var fake_r1 := RewardedAd.new(9101)
	Ads._on_preload_rewarded_loaded(fake_r1, Ads._preload_rewarded_token)
	_check("preload chains interstitial after rewarded",
		int(Ads._preload_load_starts["interstitial"]) == 1
		and Ads._preloaded_rewarded == fake_r1)
	for i in range(3):
		Ads.preload_ads()
	_check("preload no-op while loading/loaded",
		int(Ads._preload_load_starts["rewarded"]) == 1
		and int(Ads._preload_load_starts["interstitial"]) == 1)
	var fake_i1 := InterstitialAd.new(9102)
	Ads._on_preload_interstitial_loaded(fake_i1,
		Ads._preload_interstitial_token)
	Ads.preload_ads()
	_check("preload no-op when both loaded",
		int(Ads._preload_load_starts["rewarded"]) == 1
		and int(Ads._preload_load_starts["interstitial"]) == 1)

	# 6b earn-before-dismiss: no slot 2, no destroy, settle on dismiss
	var earned := [0]
	var failed := [0]
	var on_e := func(_r: String, _s: bool) -> void: earned[0] += 1
	var on_f := func(_r: String) -> void: failed[0] += 1
	Ads.rewarded_earned.connect(on_e)
	Ads.rewarded_failed.connect(on_f)
	Ads._last_rewarded_msec = -10000
	Ads.show_rewarded("fix7_test", 2)
	var gen: int = Ads._rewarded_gen
	_check("slot1 showing from preload", Ads._rewarded_ad == fake_r1
		and Ads._rewarded_showing)
	var starts_before: int = int(Ads._preload_load_starts["rewarded"]) \
		+ int(Ads._preload_load_starts["interstitial"])
	Ads.preload_ads() # must defer behind showing ad
	_check("no preload load behind showing ad",
		int(Ads._preload_load_starts["rewarded"])
		+ int(Ads._preload_load_starts["interstitial"]) == starts_before)
	Ads._on_user_earned_reward(RewardedItem.new(1, "coins"), fake_r1, gen)
	await get_tree().create_timer(3.4).timeout
	_check("earn-before-dismiss: slot2 not started, ad not destroyed",
		earned[0] == 0 and Ads._rewarded_ad == fake_r1
		and Ads._rew_remaining == 1,
		"earned=%d remaining=%d" % [earned[0], Ads._rew_remaining])
	Ads._on_rewarded_dismissed(fake_r1, gen)
	_check("dismiss starts slot2 load",
		Ads._rewarded_ad == null and Ads._rewarded_loading
		and earned[0] == 0)
	Ads._on_rewarded_dismissed(fake_r1, gen) # stale slot1 dismiss
	_check("stale dismiss touches nothing",
		Ads._rewarded_loading and earned[0] == 0 and failed[0] == 0)
	var fake_r2 := RewardedAd.new(9103)
	Ads._on_rewarded_loaded(fake_r2, gen)
	Ads._on_user_earned_reward(RewardedItem.new(1, "coins"), fake_r1, gen)
	_check("stale earn ignored", not Ads._rewarded_earned_this_show)
	Ads._on_user_earned_reward(RewardedItem.new(1, "coins"), fake_r2, gen)
	Ads._on_rewarded_dismissed(fake_r2, gen)
	Ads._on_rewarded_dismissed(fake_r2, gen) # duplicate dismiss
	_check("two real slots earn exactly once",
		earned[0] == 1 and failed[0] == 0,
		"earned=%d failed=%d" % [earned[0], failed[0]])
	Ads.rewarded_earned.disconnect(on_e)
	Ads.rewarded_failed.disconnect(on_f)
	_reset_ads()
	Ads._simulated = false
	Ads._force_plugin_live_for_test = true

	# 6c early close (real): dismiss without earn -> failed once
	earned[0] = 0
	failed[0] = 0
	Ads.rewarded_earned.connect(on_e)
	Ads.rewarded_failed.connect(on_f)
	Ads._preloaded_rewarded = RewardedAd.new(9104)
	Ads.show_rewarded("fix7_early", 2)
	Ads._on_rewarded_dismissed(Ads._rewarded_ad, Ads._rewarded_gen)
	_check("real early close: failed once, no slot2",
		failed[0] == 1 and earned[0] == 0 and not Ads._rewarded_active)
	Ads.rewarded_earned.disconnect(on_e)
	Ads.rewarded_failed.disconnect(on_f)
	_reset_ads()
	Ads._simulated = false
	Ads._force_plugin_live_for_test = true

	# 6d no-fill rewarded -> failed once
	failed[0] = 0
	Ads.rewarded_failed.connect(on_f)
	Ads.show_rewarded("fix7_nofill", 2)
	_check("no-fill path loading", Ads._rewarded_loading)
	Ads._on_rewarded_failed_to_load(null, Ads._rewarded_gen)
	_check("rewarded no-fill settles failed once",
		failed[0] == 1 and not Ads._rewarded_active)
	Ads.rewarded_failed.disconnect(on_f)
	_reset_ads()
	Ads._simulated = false
	Ads._force_plugin_live_for_test = true

	# 6e no-fill interstitial slots -> closed once (exit anyway)
	var closed := [0]
	var on_c := func() -> void: closed[0] += 1
	Ads.interstitial_closed.connect(on_c)
	Ads.show_interstitial_always(2)
	Ads._on_interstitial_failed_to_load(null, Ads._interstitial_gen)
	_check("interstitial slot1 no-fill tries slot2",
		Ads._interstitial_loading and closed[0] == 0)
	Ads._on_interstitial_failed_to_load(null, Ads._interstitial_gen)
	_check("interstitial no-fill x2 closes once",
		closed[0] == 1 and not Ads._interstitial_in_flight)
	Ads.interstitial_closed.disconnect(on_c)
	_reset_ads()

	# --- 7. Exit during optional loading cancels the sequence ---
	Ads._simulated = false
	Ads._force_plugin_live_for_test = true
	Save.coins = 500000
	Save.gems = 10
	Save.pending_pot = 60000
	f = _make(true, 60000, 30000, true)
	w = _wire(f)
	await _frames(3)
	f.show_banner()
	await _frames(10)
	f._ad_button.pressed.emit() # rewarded loading, never starts
	await _frames(5)
	_check("optional ad loading, controls disabled",
		f._ad_busy and not f._ad_started and f._x_button == null
		and Ads._rewarded_loading)
	f.request_exit() # programmatic: must cancel + exit via ads
	await _frames(5)
	_check("exit cancels optional sequence",
		not Ads._rewarded_active and w[0] == ["extra", "exit"],
		str(w[0]))
	_check("exit claimed rewards first",
		Save.gems == 11 and Save.coins == 560000,
		"gems=%d coins=%d" % [Save.gems, Save.coins])
	# Late rewarded load: kept as preload, never shown; the
	# pending exit interstitial then loads.
	var late := RewardedAd.new(9105)
	Ads._on_rewarded_loaded(late, Ads._rewarded_gen - 1)
	_check("late optional load not shown, exit ad loading",
		Ads._rewarded_ad == null and Ads._preloaded_rewarded == late
		and Ads._interstitial_loading)
	Ads._on_interstitial_loaded(InterstitialAd.new(9106),
		Ads._interstitial_gen)
	Ads._on_interstitial_dismissed(Ads._interstitial_ad,
		Ads._interstitial_gen)
	_check("exit slot2 loads after slot1 dismiss",
		Ads._interstitial_loading and w[1].is_empty())
	Ads._on_interstitial_loaded(InterstitialAd.new(9107),
		Ads._interstitial_gen)
	Ads._on_interstitial_dismissed(Ads._interstitial_ad,
		Ads._interstitial_gen)
	await _frames(5)
	_check("exit finishes once, no optional credit",
		w[1].size() == 1 and Save.coins == 560000, str(w[1]))
	w[2].call()
	f.queue_free()
	await _frames(5)
	_reset_ads()

	for k in snap:
		Save.set(k, snap[k])
	Save.save()
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
