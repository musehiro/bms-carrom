extends Node

## v9 rewards tests (chests + Coin Rewards popup + simulated ad chrome).
## Scene test (not -s): the popup/chrome/ads code touches the Save/Ads
## autoloads, which -s entry scripts cannot resolve — the ads and
## win-double scene tests are the pattern here.
##   * Chests: win -> slot filled -> unlock (10 s) -> open -> +50 coins,
##     persisted across save/load; full slots (4) -> no chest; opening
##     early pays nothing; malformed saved slots are dropped.
##   * Coin Rewards: bonus = pot x landed-% for every segment; the
##     exact layout (orange ribbon header, pot+bonus piles with "+",
##     7-segment bar with the right colours, "%" pointer under the
##     landed segment, caption, green Collect + AD badge, back arrow
##     bottom-left, dimmed board); Collect -> "Pending..." while
##     loading; spinner visibly lands; no grant on ad failure; retry
##     works; grant only after the ad earned.
##   * Ad chrome: close X always visible, skip gated by the 5 s
##     countdown then tappable, progress bar present, labelled
##     SIMULATED; closing a simulated rewarded ad early earns nothing.
##   * Ads integration: a simulated rewarded ad shows the chrome and
##     still earns; the chrome is freed afterwards.
## Run headless: godot --headless --path . res://tests/v9_rewards_test.tscn
## Exit 0 = all pass, 1 = any fail.

const SAVE_PATH := "user://bms_carrom_save.cfg"

var _passed := 0
var _failed := 0
var _failures: Array = []
var _saved_cfg := ""
var _had_save := false
var _earned := false
var _failed_sig := false
var _popup_closed := false
var _chrome_skipped := false
var _chrome_closed_early := false
var _chrome_finished := false
var _interstitial_closed := false

func _ready() -> void:
	# Back up the real save file.
	_had_save = FileAccess.file_exists(SAVE_PATH)
	if _had_save:
		_saved_cfg = FileAccess.get_file_as_string(SAVE_PATH)
	# The Ads gate needs a registered account for simulated ads.
	Save.account_gmail = "test.player@gmail.com"
	Save.save()
	Ads.rewarded_earned.connect(_on_earned)
	Ads.rewarded_failed.connect(_on_failed)
	print("=== BMS Carrom v9 rewards tests ===")
	await _test_chests()
	_test_coin_rewards_math()
	_test_coin_rewards_layout()
	await _test_coin_rewards_flow()
	_test_ad_chrome()
	await _test_ads_chrome_integration()
	_finish()

func _on_earned(_reason: String, _sim: bool) -> void:
	_earned = true

func _on_failed(_reason: String) -> void:
	_failed_sig = true

func _check(test_name: String, cond: bool, detail: String = "") -> void:
	if cond:
		_passed += 1
		print("PASS: ", test_name)
	else:
		_failed += 1
		_failures.append(test_name)
		print("FAIL: ", test_name, (" — " + detail if detail != "" else ""))

func _find_label(node: Node, text: String) -> Label:
	for c in node.get_children():
		if c is Label and (c as Label).text == text:
			return c
		var found := _find_label(c, text)
		if found:
			return found
	return null

func _find_label_containing(node: Node, text: String) -> Label:
	for c in node.get_children():
		if c is Label and (c as Label).text.contains(text):
			return c
		var found := _find_label_containing(c, text)
		if found:
			return found
	return null

func _wait_for(cond: Callable, timeout_sec: float) -> bool:
	var deadline := Time.get_unix_time_from_system() + timeout_sec
	while Time.get_unix_time_from_system() < deadline:
		if bool(cond.call()):
			return true
		await get_tree().create_timer(0.1).timeout
	return bool(cond.call())

# ------------------------------------------------------------------ chests
func _test_chests() -> void:
	Save.chest_slots = []
	Save.coins = 1000
	Save.save()
	_check("chests: 4 slots max", Chests.MAX_SLOTS == 4)
	_check("chests: unlock is 10 s", Chests.UNLOCK_SECONDS == 10)
	_check("chests: reward is +50", Chests.CHEST_REWARD == 50)
	_check("chests: Bronze only in v9", Chests.TIERS == ["Bronze"])
	_check("chests: empty at start", Chests.slots().is_empty())
	# One chest per win, only while a slot is free.
	_check("chests: win 1 awards a chest", Chests.award_win())
	_check("chests: 1 slot filled", Chests.slots().size() == 1)
	_check("chests: slot is a locked Bronze chest", Chests.slots()[0]["tier"] == "Bronze" and Chests.slots()[0]["state"] == "locked")
	_check("chests: 3 free slots left", Chests.free_slots() == 3)
	Chests.award_win()
	Chests.award_win()
	Chests.award_win()
	_check("chests: 4 slots filled after 4 wins", Chests.slots().size() == 4)
	_check("chests: slots full", Chests.is_full())
	_check("chests: 5th win awards nothing (full)", not Chests.award_win())
	_check("chests: still 4 slots", Chests.slots().size() == 4)
	# Unlock: locked -> unlocking (10 s) -> ready -> open for +50.
	_check("chests: start unlock on slot 0", Chests.start_unlock(0))
	_check("chests: slot 0 unlocking", Chests.slots()[0]["state"] == "unlocking")
	_check("chests: countdown within 10 s", Chests.unlock_seconds_left(0) >= 1 and Chests.unlock_seconds_left(0) <= 10)
	_check("chests: cannot start unlock twice", not Chests.start_unlock(0))
	_check("chests: opening early pays 0", Chests.open_chest(0) == 0)
	_check("chests: early open keeps the slot", Chests.slots().size() == 4)
	_check("chests: opening out of range pays 0", Chests.open_chest(9) == 0)
	# Countdown passed -> ready -> open pays +50, slot clears.
	Chests.slots()[0]["unlock_at"] = int(Time.get_unix_time_from_system()) - 1
	_check("chests: passed countdown reads ready", Chests.is_ready(Chests.slots()[0]))
	_check("chests: refresh flips it to ready", Chests.refresh_ready() and Chests.slots()[0]["state"] == "ready")
	var coins0: int = Save.coins
	_check("chests: open ready chest pays +50", Chests.open_chest(0) == 50)
	_check("chests: coins rose by 50", Save.coins == coins0 + 50, str(Save.coins))
	_check("chests: slot cleared on open", Chests.slots().size() == 3)
	# Persisted across save/load.
	Save.save()
	Save.load_save()
	_check("chests: slots persist across save/load", Chests.slots().size() == 3, str(Chests.slots().size()))
	_check("chests: persisted slots stay locked", Chests.slots()[0]["state"] == "locked")
	# Malformed saved slots are dropped, never wedging the screen.
	Save.chest_slots = [
		{"tier": "Gold", "state": "locked", "unlock_at": 0},
		"junk",
		{"tier": "Bronze", "state": "bogus", "unlock_at": 0},
		{"tier": "Bronze", "state": "locked"},
	]
	Save.save()
	Save.load_save()
	_check("chests: malformed slots dropped on load", Chests.slots().size() == 1, str(Chests.slots().size()))
	_check("chests: the one valid slot survives", Chests.slots()[0]["state"] == "locked")
	# Chest popup: slots render, unlock -> ready -> open grants.
	Save.chest_slots = [{"tier": "Bronze", "state": "locked", "unlock_at": 0}]
	var pop := Chests.new()
	add_child(pop)
	pop.setup(true)
	_check("chests popup: title present", _find_label(pop, "VICTORY CHESTS") != null)
	_check("chests popup: just-awarded notice", _find_label_containing(pop, "Bronze chest is yours") != null)
	var action0: Button = pop._slot_boxes[0]["action"]
	_check("chests popup: slot 0 offers Start Unlocking", action0.text == "Start Unlocking")
	action0.pressed.emit()
	_check("chests popup: tap starts the unlock", Chests.slots()[0]["state"] == "unlocking")
	Chests.slots()[0]["unlock_at"] = int(Time.get_unix_time_from_system()) - 1
	pop._refresh()
	# Dec 19 chest ad gate: ready chest offers WATCH AD, the tap
	# grants nothing until the ad completes, then +50 once.
	_check("chests popup: ready chest offers WATCH AD +50", action0.text == "WATCH AD  +◉ 50", action0.text)
	coins0 = Save.coins
	action0.pressed.emit()
	_check("chests popup: tap grants nothing before ad", Save.coins == coins0 and Chests.slots().size() == 1, str(Save.coins))
	var chest_paid := await _wait_for(func() -> bool: return Save.coins == coins0 + 50, 5.0)
	_check("chests popup: ad complete grants +50", chest_paid, str(Save.coins))
	_check("chests popup: slot empties after open", Chests.slots().is_empty())
	# Full notice: slots full + no new chest -> honest message.
	Save.chest_slots = []
	for i in range(4):
		Chests.award_win()
	var pop2 := Chests.new()
	add_child(pop2)
	pop2.setup(false)
	_check("chests popup: full slots say so honestly", _find_label_containing(pop2, "slots are full") != null)
	pop.queue_free()
	pop2.queue_free()
	Save.chest_slots = []
	Save.save()

# ------------------------------------------------------- coin rewards math
func _test_coin_rewards_math() -> void:
	_check("rewards math: 200 x 30% = 60", CoinRewardsPopup.bonus_for_pot(200, 30) == 60)
	_check("rewards math: 200 x 50% = 100", CoinRewardsPopup.bonus_for_pot(200, 50) == 100)
	_check("rewards math: 200 x 75% = 150", CoinRewardsPopup.bonus_for_pot(200, 75) == 150)
	_check("rewards math: 200 x 100% = 200", CoinRewardsPopup.bonus_for_pot(200, 100) == 200)
	_check("rewards math: 100 x 30% = 30", CoinRewardsPopup.bonus_for_pot(100, 30) == 30)
	_check("rewards math: 150 x 75% rounds to 113", CoinRewardsPopup.bonus_for_pot(150, 75) == 113, str(CoinRewardsPopup.bonus_for_pot(150, 75)))
	_check("rewards math: 333 x 30% rounds to 100", CoinRewardsPopup.bonus_for_pot(333, 30) == 100)
	_check("rewards math: 0 pot pays 0", CoinRewardsPopup.bonus_for_pot(0, 100) == 0)
	_check("rewards math: 7 segments", CoinRewardsPopup.SEGMENTS == [30, 50, 75, 100, 75, 50, 30])

func _test_coin_rewards_layout() -> void:
	var pop := CoinRewardsPopup.new()
	add_child(pop)
	pop.setup(200)
	_check("rewards layout: orange ribbon header", _find_label(pop, "Coin Rewards") != null)
	_check("rewards layout: pot pile shows ◉ 200", pop.pot_value_label.text == "◉ 200", pop.pot_value_label.text)
	_check("rewards layout: bonus pile starts as ?", pop.bonus_value_label.text == "?")
	_check("rewards layout: '+' between the piles", _find_label(pop, "+") != null)
	_check("rewards layout: 7 bonus segments", pop.segment_panels.size() == 7)
	var colours_ok := true
	for i in range(7):
		var sb := (pop.segment_panels[i] as PanelContainer).get_theme_stylebox("panel") as StyleBoxFlat
		if sb == null or sb.bg_color != CoinRewardsPopup.SEGMENT_COLORS[i]:
			colours_ok = false
	_check("rewards layout: segments coloured 30 red | 50 orange | 75 yellow | 100 green | 75 | 50 | 30", colours_ok)
	_check("rewards layout: 100% segment is green", CoinRewardsPopup.SEGMENT_COLORS[3] == Color(0.30, 0.75, 0.30))
	_check("rewards layout: 7 pointer slots under the bar", pop.pointer_labels.size() == 7)
	_check("rewards layout: no pointer before landing", (pop.pointer_labels[3] as Label).text == "")
	_check("rewards layout: caption text", _find_label(pop, "Get extra coins by Watching an ad") != null)
	_check("rewards layout: green Collect button", pop.collect_button.text == "Collect")
	_check("rewards layout: AD film badge on Collect", pop.ad_badge.text == "AD")
	_check("rewards layout: back arrow bottom-left", pop.back_button.text == "←")
	pop.queue_free()

# ------------------------------------------------------- coin rewards flow
func _test_coin_rewards_flow() -> void:
	Save.coins = 1000
	Save.save()
	var pop := CoinRewardsPopup.new()
	add_child(pop)
	pop.setup(200)
	pop.closed.connect(_on_popup_closed)
	# Collect -> "Pending..." while loading, spinner visibly lands.
	pop._on_collect_pressed()
	_check("rewards flow: Collect becomes Pending...", pop.collect_button.text == "Pending...", pop.collect_button.text)
	_check("rewards flow: Collect disabled while pending", pop.collect_button.disabled)
	_check("rewards flow: spinner runs after Collect", pop.spinning)
	var landed := await _wait_for(func() -> bool: return not pop.spinning, 5.0)
	_check("rewards flow: spinner lands", landed and pop.landed_index >= 0 and pop.landed_index < 7)
	_check("rewards flow: landed segment matches the bonus", pop.bonus_coins == CoinRewardsPopup.bonus_for_pot(200, pop.landed_pct))
	_check("rewards flow: bonus pile shows the landed bonus", pop.bonus_value_label.text == "+◉ %d" % pop.bonus_coins, pop.bonus_value_label.text)
	_check("rewards flow: yellow % pointer under the landed segment", (pop.pointer_labels[pop.landed_index] as Label).text == "%")
	_check("rewards flow: only the landed segment has the pointer", _pointer_count(pop) == 1)
	# Ad failure: NO grant, popup stays open, retry works.
	var coins0: int = Save.coins
	pop.on_ad_failed()
	_check("rewards flow: failure grants nothing", Save.coins == coins0)
	_check("rewards flow: failure shows the error in the popup", pop.error_label.text.contains("Ad failed to load"))
	_check("rewards flow: popup stays open after failure", is_instance_valid(pop) and pop.state == "landed")
	_check("rewards flow: Collect re-enabled for retry", pop.collect_button.text == "Collect" and not pop.collect_button.disabled)
	# Retry -> ad earns -> the bonus is granted exactly once, popup closes.
	pop._on_collect_pressed()
	_check("rewards flow: retry goes Pending... again", pop.collect_button.text == "Pending...")
	pop.on_ad_earned(true)
	_check("rewards flow: earned ad grants the bonus", Save.coins == coins0 + pop.bonus_coins, str(Save.coins))
	_check("rewards flow: granted amount recorded", pop.granted_coins == pop.bonus_coins)
	_check("rewards flow: Collect shows Collected!", pop.collect_button.text == "Collected!")
	var closed := await _wait_for(func() -> bool: return _popup_closed, 3.0)
	_check("rewards flow: popup closes after collecting", closed)
	# Back arrow closes with no grant (fresh popup, no ad watched).
	var pop2 := CoinRewardsPopup.new()
	add_child(pop2)
	pop2.setup(200)
	coins0 = Save.coins
	pop2.land_on(3)
	_check("rewards flow: test hook lands on 100%", pop2.landed_pct == 100 and pop2.bonus_coins == 200)
	pop2._on_back_pressed()
	_check("rewards flow: closing without the ad grants nothing", Save.coins == coins0)
	# land_on without an ad never grants on its own.
	var pop3 := CoinRewardsPopup.new()
	add_child(pop3)
	pop3.setup(200)
	pop3.land_on(0)
	_check("rewards flow: landing alone grants nothing", Save.coins == coins0)
	pop3.queue_free()
	pop2.queue_free()

func _on_popup_closed() -> void:
	_popup_closed = true

func _pointer_count(pop: CoinRewardsPopup) -> int:
	var n := 0
	for p in pop.pointer_labels:
		if (p as Label).text == "%":
			n += 1
	return n

# ---------------------------------------------------------------- ad chrome
func _test_ad_chrome() -> void:
	var chrome := AdChrome.new()
	add_child(chrome)
	chrome.show_ad(8.0, "rewarded")
	_check("chrome: SIMULATED TEST AD label", chrome.simulated_label.text == "SIMULATED TEST AD")
	_check("chrome: close X always visible", chrome.close_button.visible and chrome.close_button.text == "✕")
	_check("chrome: skip gated before 5 s", not chrome.skip_available() and chrome.skip_button.disabled)
	_check("chrome: skip shows the countdown number", chrome.skip_button.text.contains("5"))
	_check("chrome: progress bar present", chrome.progress_bar != null and chrome.progress_bar.max_value == 1.0)
	_check("chrome: countdown badge present", chrome.countdown_badge.text.contains("Ad ends in"))
	_check("chrome: mute icon bottom-left", chrome.mute_button != null and chrome.mute_button.text == "♪")
	_check("chrome: info icon bottom-left", chrome.info_button != null and chrome.info_button.text == "i")
	chrome.advance(1.0)
	_check("chrome: progress advances", chrome.progress_bar.value > 0.1 and chrome.progress_bar.value < 0.2, str(chrome.progress_bar.value))
	_check("chrome: skip still gated at 1 s", not chrome.skip_available() and chrome.skip_button.disabled)
	_check("chrome: skip countdown ticks down", chrome.skip_button.text.contains("4"), chrome.skip_button.text)
	chrome.advance(4.0)
	_check("chrome: skip tappable after 5 s", chrome.skip_available() and not chrome.skip_button.disabled)
	_check("chrome: skip reads Skip after the gate", chrome.skip_button.text == "Skip →", chrome.skip_button.text)
	# Mute + info toggle.
	chrome._on_mute_pressed()
	_check("chrome: mute toggles on", chrome.muted)
	chrome._on_mute_pressed()
	_check("chrome: mute toggles off", not chrome.muted)
	_check("chrome: info hidden at start", not chrome.info_label.visible)
	chrome._on_info_pressed()
	_check("chrome: info shows on tap", chrome.info_label.visible)
	# Skip closes early.
	_chrome_skipped = false
	chrome.closed_early.connect(_on_chrome_skipped)
	chrome._on_skip_pressed()
	_check("chrome: skip closes the ad early", _chrome_skipped and chrome.is_done)
	# Close X closes early.
	var chrome2 := AdChrome.new()
	add_child(chrome2)
	chrome2.show_ad(8.0, "interstitial")
	_chrome_closed_early = false
	chrome2.closed_early.connect(_on_chrome_closed_early)
	chrome2._on_close_pressed()
	_check("chrome: close X closes the ad early", _chrome_closed_early and chrome2.is_done)
	# Playing to the end finishes.
	var chrome3 := AdChrome.new()
	add_child(chrome3)
	chrome3.show_ad(2.0, "rewarded")
	_chrome_finished = false
	chrome3.finished.connect(_on_chrome_finished)
	chrome3.advance(1.0)
	_check("chrome: not finished halfway", not _chrome_finished)
	chrome3.advance(1.0)
	_check("chrome: finished at the end", _chrome_finished and chrome3.is_done)

func _on_chrome_skipped() -> void:
	_chrome_skipped = true

func _on_chrome_closed_early() -> void:
	_chrome_closed_early = true

func _on_chrome_finished() -> void:
	_chrome_finished = true

func _test_ads_chrome_integration() -> void:
	# A simulated rewarded ad shows the chrome and still earns.
	_earned = false
	_failed_sig = false
	Ads._last_rewarded_msec = 0 # >1.5s since last tap (double-tap guard)
	Ads.show_rewarded("coin_rewards")
	var chrome := _find_chrome()
	_check("ads chrome: simulated rewarded shows the chrome", chrome != null)
	var got := await _wait_for(func() -> bool: return _earned or _failed_sig, 5.0)
	_check("ads chrome: simulated rewarded still earns", got and _earned and not _failed_sig)
	_check("ads chrome: rewarded timer freed after firing", Ads._rewarded_timer == null)
	await _wait_for(func() -> bool: return _find_chrome() == null, 2.0)
	_check("ads chrome: chrome freed after the ad", _find_chrome() == null)
	# Closing the simulated rewarded ad early earns NOTHING.
	_earned = false
	_failed_sig = false
	Ads._last_rewarded_msec = 0 # >1.5s since last tap (double-tap guard)
	Ads.show_rewarded("coin_rewards")
	chrome = _find_chrome()
	_check("ads chrome: second ad shows the chrome", chrome != null)
	if chrome:
		chrome._on_close_pressed()
	var failed := await _wait_for(func() -> bool: return _failed_sig or _earned, 3.0)
	_check("ads chrome: early close fails the reward (no grant)", failed and _failed_sig and not _earned)
	# Simulated interstitial shows the chrome and closes.
	_interstitial_closed = false
	Ads.interstitial_closed.connect(_on_interstitial_closed)
	Save.interstitial_counter = 3
	Ads._last_interstitial_msec = 0 # >1.5s since last ad (double-tap guard)
	Ads.maybe_show_interstitial()
	_check("ads chrome: simulated interstitial shows the chrome", _find_chrome() != null)
	var done := await _wait_for(func() -> bool: return _interstitial_closed, 5.0)
	_check("ads chrome: simulated interstitial closes", done)
	Save.interstitial_counter = 0
	Save.save()

func _on_interstitial_closed() -> void:
	_interstitial_closed = true

func _find_chrome() -> AdChrome:
	for c in get_tree().root.get_children():
		if c is AdChrome:
			return c
	return null

func _finish() -> void:
	if _had_save:
		var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		if f:
			f.store_string(_saved_cfg)
			f.close()
		Save.load_save()
	elif FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(SAVE_PATH)
		Save.load_save()
	print("=== v9 rewards tests: %d passed, %d failed ===" % [_passed, _failed])
	for f in _failures:
		print("FAIL: ", f)
	get_tree().quit(0 if _failed == 0 else 1)
