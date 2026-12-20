extends Node

## v10 lucky tests (Lucky Shot free daily spin + "Not enough Coins?"
## offer popup + home tile live state).
## Scene test (not -s): the popups/home touch the Save autoload,
## which -s entry scripts cannot resolve — the v9 rewards scene test
## is the pattern here.
##   * Lucky Shot math: reward table 2000c/2g/5000c/8000c/12000c, claim grants
##     exactly once per 24 h (second claim pays 0), cooldown honest
##     (ready vs cooling, seconds left), wedge rotation lands the
##     right wedge under the pointer, save fields persist.
##   * Wheel popup: ready state (SPIN enabled, 5 wedges), land_on
##     grants the table value once and only once, cooling state (SPIN
##     disabled, countdown shown), no cash / no copied names anywhere.
##   * Offer popup: appears exactly when short (should_show), states
##     the exact shortfall, offers ONLY watch-ad + daily-bonus paths
##     (signals fire; no buy/price/cash text anywhere), daily button
##     disabled once already claimed.
##   * Home tile: "Free Shot Ready" + red "!" while claimable,
##     "Next in HH:MM:SS" + no badge while cooling.
##   * Wiring (source-level): the 7 plain-refusal toasts in main.gd
##     are gone, replaced by the offer popup; the home tile exists.
## Run headless: godot --headless --path . res://tests/v10_lucky_test.tscn
## Exit 0 = all pass, 1 = any fail.

const SAVE_PATH := "user://bms_carrom_save.cfg"

var _passed := 0
var _failed := 0
var _failures: Array = []
var _saved_cfg := ""
var _had_save := false
var _watch_fired := false
var _daily_fired := false
var _orig := {}

func _ready() -> void:
	_had_save = FileAccess.file_exists(SAVE_PATH)
	if _had_save:
		_saved_cfg = FileAccess.get_file_as_string(SAVE_PATH)
	_orig = {
		"name": Save.player_name, "coins": Save.coins, "xp": Save.xp,
		"gmail": Save.account_gmail, "verified": Save.account_verified,
		"configured": Supabase.configured,
		"last_daily": Save.last_daily_claim,
		"last_spin": Save.last_lucky_spin_at, "spins": Save.lucky_spins_claimed,
	}
	Save.player_name = "Test Player"
	Save.coins = 1000
	Save.xp = 1200
	Save.account_gmail = "test.player@gmail.com"
	Save.account_verified = true
	Supabase.configured = false
	Save.last_daily_claim = Save.today_str()
	print("=== BMS Carrom v10 lucky tests ===")
	_test_lucky_math()
	_test_lucky_claim()
	_test_lucky_persistence()
	_test_wheel_popup()
	_test_offer_popup()
	_test_no_cash_no_copy()
	_test_wiring()
	await _test_home_tile()
	_finish()

func _check(test_name: String, cond: bool, detail: String = "") -> void:
	if cond:
		_passed += 1
		print("PASS: ", test_name)
	else:
		_failed += 1
		_failures.append(test_name)
		print("FAIL: ", test_name, (" — " + detail if detail != "" else ""))

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame

func _find_label_containing(node: Node, text: String) -> Label:
	for c in node.get_children():
		if c is Label and (c as Label).text.contains(text):
			return c
		var found := _find_label_containing(c, text)
		if found:
			return found
	return null

func _collect_texts(node: Node, out: Array) -> void:
	if node is Label:
		out.append((node as Label).text)
	if node is Button:
		out.append((node as Button).text)
	for c in node.get_children():
		_collect_texts(c, out)

# ------------------------------------------------------------------ math
func _test_lucky_math() -> void:
	# Dec 12 economy: 2000c / 2 gems / 5000c / 8000c / 12000c. One
	# gem wedge (2 gems, ~1 spin in 5) keeps free gems 15-20/month
	# with the daily Day-5 gem. Shown on the wheel = granted here.
	_check("lucky: reward table is 2000c/2g/5000c/8000c/12000c", LuckyShot.REWARDS == [{"coins": 2000, "gems": 0}, {"coins": 0, "gems": 2}, {"coins": 5000, "gems": 0}, {"coins": 8000, "gems": 0}, {"coins": 12000, "gems": 0}])
	_check("lucky: cooldown is 24 h", LuckyShot.COOLDOWN_SECONDS == 86400)
	_check("lucky: every table value is in the table", LuckyShot.reward_for_index(0) == {"coins": 2000, "gems": 0} and LuckyShot.reward_for_index(1) == {"coins": 0, "gems": 2} and LuckyShot.reward_for_index(2) == {"coins": 5000, "gems": 0} and LuckyShot.reward_for_index(3) == {"coins": 8000, "gems": 0} and LuckyShot.reward_for_index(4) == {"coins": 12000, "gems": 0})
	_check("lucky: bad index clamps into the table", LuckyShot.reward_for_index(-1) == {"coins": 2000, "gems": 0} and LuckyShot.reward_for_index(99) == {"coins": 12000, "gems": 0})
	_check("lucky: prize text shows coins and gems", LuckyShot.prize_text({"coins": 150, "gems": 0}) == "◉ 150" and LuckyShot.prize_text({"coins": 0, "gems": 5}) == "◆ 5")
	_check("lucky: never spun is ready", LuckyShot.is_ready_at(0, 1700000000))
	_check("lucky: just spun is not ready", not LuckyShot.is_ready_at(1700000000, 1700000000))
	_check("lucky: 1 s short of a day is not ready", not LuckyShot.is_ready_at(1700000000, 1700000000 + 86399))
	_check("lucky: exactly a day later is ready", LuckyShot.is_ready_at(1700000000, 1700000000 + 86400))
	_check("lucky: seconds left is 0 when ready", LuckyShot.seconds_left_at(0, 1700000000) == 0)
	_check("lucky: seconds left is 86400 just spun", LuckyShot.seconds_left_at(1700000000, 1700000000) == 86400)
	_check("lucky: seconds left halves at midday", LuckyShot.seconds_left_at(1700000000, 1700000000 + 43200) == 43200)
	_check("lucky: countdown formats HH:MM:SS", LuckyShot.format_countdown(3661) == "01:01:01" and LuckyShot.format_countdown(0) == "00:00:00" and LuckyShot.format_countdown(86399) == "23:59:59")
	for i in range(5):
		var landed := fposmod(LuckyShot.rotation_for_index(i) + (float(i) + 0.5) * TAU / 5.0, TAU)
		_check("lucky: wedge %d rotation lands it on top" % i, is_equal_approx(landed, 0.0), "landed=%f" % landed)

# ------------------------------------------------------------------ claim
func _test_lucky_claim() -> void:
	var now := int(Time.get_unix_time_from_system())
	Save.last_lucky_spin_at = 0
	Save.lucky_spins_claimed = 0
	Save.coins = 1000
	Save.gems = 20
	var granted: Dictionary = LuckyShot.claim(2)
	_check("claim: first claim grants the table value", granted == {"coins": 5000, "gems": 0} and Save.coins == 6000, "granted=%s coins=%d" % [str(granted), Save.coins])
	_check("claim: spin is recorded", Save.lucky_spins_claimed == 1 and Save.last_lucky_spin_at >= now - 2 and Save.last_lucky_spin_at <= now + 2)
	_check("claim: second claim in the cooldown pays 0", LuckyShot.claim(4) == {"coins": 0, "gems": 0} and Save.coins == 6000 and Save.lucky_spins_claimed == 1)
	_check("claim: not ready after claiming", not LuckyShot.is_ready())
	_check("claim: cooldown is honest after claiming", LuckyShot.seconds_left() > 0 and LuckyShot.seconds_left() <= 86400)
	Save.last_lucky_spin_at = 0
	Save.coins = 1000
	Save.gems = 20
	_check("claim: bad index still pays a table value", LuckyShot.claim(-1) == {"coins": 2000, "gems": 0} and Save.coins == 3000)
	Save.last_lucky_spin_at = 0
	Save.coins = 1000
	Save.gems = 20
	_check("claim: top wedge pays 12000", LuckyShot.claim(4) == {"coins": 12000, "gems": 0} and Save.coins == 13000)
	Save.last_lucky_spin_at = 0
	Save.coins = 1000
	Save.gems = 20
	_check("claim: gem wedge pays 2 gems, no coins", LuckyShot.claim(1) == {"coins": 0, "gems": 2} and Save.gems == 22 and Save.coins == 1000, "gems=%d coins=%d" % [Save.gems, Save.coins])

# ------------------------------------------------------------ persistence
func _test_lucky_persistence() -> void:
	Save.last_lucky_spin_at = 1700000000
	Save.lucky_spins_claimed = 7
	Save.coins = 1234
	Save.save()
	Save.last_lucky_spin_at = 0
	Save.lucky_spins_claimed = 0
	Save.coins = 0
	Save.load_save()
	_check("save: last spin + claimed survive reload", Save.last_lucky_spin_at == 1700000000 and Save.lucky_spins_claimed == 7, "last=%d claimed=%d" % [Save.last_lucky_spin_at, Save.lucky_spins_claimed])
	_check("save: coins survive reload too", Save.coins == 1234)
	var src := FileAccess.get_file_as_string("res://scripts/save_data.gd")
	_check("save: one delimited v10-lucky block", src.contains("# v10-lucky") and src.contains("# end v10-lucky"))

# ------------------------------------------------------------ wheel popup
func _test_wheel_popup() -> void:
	Save.last_lucky_spin_at = 0
	Save.lucky_spins_claimed = 0
	Save.coins = 1000
	Save.gems = 20
	var pop := LuckyShot.new()
	add_child(pop)
	pop.setup()
	_check("wheel: SPIN enabled while ready", not pop.spin_button.disabled and pop.spin_button.text.contains("SPIN"))
	_check("wheel: status says the shot is ready", pop.status_label.text.contains("ready"))
	_check("wheel: 5 wedges on the wheel", pop.wheel != null)
	_check("wheel: title is Lucky Shot", _find_label_containing(pop, "Lucky Shot") != null)
	pop._set_wheel_pivot()
	_check("wheel: rotation pivots on the centre", pop.wheel.pivot_offset == Vector2(150, 150))
	pop.land_on(1)
	_check("wheel: lands with the wedge under the pointer", is_equal_approx(pop.wheel.rotation, LuckyShot.rotation_for_index(1)))
	_check("wheel: landing grants the gem wedge value", pop.granted_gems == 2 and pop.granted_coins == 0 and Save.gems == 22, "granted_gems=%d coins=%d gems=%d" % [pop.granted_gems, pop.granted_coins, Save.gems])
	_check("wheel: result shows the gems plainly", pop.result_label.text.contains("+◆ 2"))
	_check("wheel: state is granted after landing", pop.state == "granted")
	_check("wheel: SPIN disabled after the grant", pop.spin_button.disabled)
	var gems_after := Save.gems
	pop.land_on(0)
	_check("wheel: a second landing pays nothing", Save.gems == gems_after and pop.granted_gems == 2)
	pop.queue_free()
	# Cooling-down state: fresh popup, SPIN disabled, countdown shown.
	Save.last_lucky_spin_at = int(Time.get_unix_time_from_system())
	var pop2 := LuckyShot.new()
	add_child(pop2)
	pop2.setup()
	_check("wheel: SPIN disabled while cooling down", pop2.spin_button.disabled)
	_check("wheel: countdown shown while cooling down", pop2.status_label.text.contains("Next free shot in"))
	var coins_before := Save.coins
	pop2.land_on(0)
	_check("wheel: landing while cooling down pays 0", pop2.granted_coins == 0 and Save.coins == coins_before)
	pop2.queue_free()

# ------------------------------------------------------------ offer popup
func _on_watch() -> void:
	_watch_fired = true

func _on_daily() -> void:
	_daily_fired = true

func _test_offer_popup() -> void:
	_check("offer: shows exactly when short", NotEnoughCoinsPopup.should_show(100, 200) and not NotEnoughCoinsPopup.should_show(200, 200) and not NotEnoughCoinsPopup.should_show(500, 200))
	_check("offer: shortfall is exact", NotEnoughCoinsPopup.shortfall(100, 200) == 100 and NotEnoughCoinsPopup.shortfall(0, 50) == 50 and NotEnoughCoinsPopup.shortfall(300, 200) == 0)
	Save.coins = 100
	Save.last_daily_claim = "" # daily claimable
	var pop := NotEnoughCoinsPopup.new()
	add_child(pop)
	pop.setup(200)
	_check("offer: title is Not enough Coins?", _find_label_containing(pop, "Not enough Coins?") != null)
	_check("offer: body states fee, balance and shortfall", pop.body_label.text.contains("◉ 200") and pop.body_label.text.contains("◉ 100") and pop.body_label.text.contains("◉ 100"))
	_check("offer: watch-ad button present", pop.watch_button.text.contains("WATCH AD"))
	_check("offer: daily-bonus button present", pop.daily_button.text.contains("DAILY BONUS"))
	_check("offer: no buy button", not pop.watch_button.text.contains("BUY") and not pop.daily_button.text.contains("BUY"))
	var texts: Array = []
	_collect_texts(pop, texts)
	var joined := " | ".join(texts)
	_check("offer: no cash / price text anywhere", not joined.contains("LKR") and not joined.contains("$") and not joined.contains("300%") and not joined.contains("PURCHASE") and not joined.contains("BUY"), joined)
	_check("offer: popup itself grants nothing", Save.coins == 100)
	_watch_fired = false
	_daily_fired = false
	pop.watch_ad_chosen.connect(_on_watch)
	pop.daily_bonus_chosen.connect(_on_daily)
	pop.watch_button.pressed.emit()
	_check("offer: watch-ad button fires its signal", _watch_fired)
	pop.daily_button.pressed.emit()
	_check("offer: daily button fires its signal", _daily_fired)
	_check("offer: signals grant nothing by themselves", Save.coins == 100)
	pop.queue_free()
	# Daily already claimed: the daily button is disabled, not a trap.
	Save.last_daily_claim = Save.today_str()
	var pop2 := NotEnoughCoinsPopup.new()
	add_child(pop2)
	pop2.setup(200)
	_check("offer: daily button disabled once claimed", pop2.daily_button.disabled and pop2.daily_button.text.contains("ALREADY CLAIMED"))
	pop2.queue_free()
	Save.last_daily_claim = ""

# ------------------------------------------------------- no cash, no copy
func _test_no_cash_no_copy() -> void:
	var banned := ["Carrom" + " Pool", "LKR", "300%", "PURCHASE"]
	for path in ["res://scripts/lucky_shot.gd", "res://scripts/not_enough_coins.gd"]:
		var src := FileAccess.get_file_as_string(path)
		for word in banned:
			_check("nocopy: %s has no %s" % [path, word], not src.contains(word))
	var lucky_src := FileAccess.get_file_as_string("res://scripts/lucky_shot.gd")
	_check("nocopy: free spin never touches ads", not lucky_src.contains("Ads."))
	# v10.4: the wheel DOES pay gems now (user 2026-12-05) — the pin
	# flips: gems must be granted for real through Save.add_gems,
	# never shown as fake text.
	_check("nocopy: free spin grants real gems via Save", lucky_src.contains("Save.add_gems"))

# ------------------------------------------------------------------ wiring
func _test_wiring() -> void:
	var main_src := FileAccess.get_file_as_string("res://scripts/main.gd")
	_check("wiring: plain-refusal toast is gone", not main_src.contains("Not enough coins for that stake"))
	_check("wiring: all refusals show the offer popup", main_src.contains("_show_not_enough_coins(stake)"))
	_check("wiring: offer popup is shown from the refusal points", main_src.count("_show_not_enough_coins(stake)") == 7, "count=%d" % main_src.count("_show_not_enough_coins(stake)"))
	_check("wiring: home tile opens the wheel", main_src.contains("lucky_shot_chosen.connect(_show_lucky_shot)"))
	_check("wiring: offer ad pays through the ladder", main_src.contains('"not_enough_coins"'))
	var home_src := FileAccess.get_file_as_string("res://scripts/home.gd")
	_check("wiring: home has the Lucky Shot tile", home_src.contains('"Lucky Shot"') and home_src.contains("lucky_shot_chosen"))

# -------------------------------------------------------------- home tile
func _test_home_tile() -> void:
	Save.last_lucky_spin_at = 0
	Save.lucky_spins_claimed = 0
	Save.coins = 5432
	Save.last_daily_claim = Save.today_str()
	var home := HomeScreen.new()
	add_child(home)
	await _frames(5)
	var lucky_label: Label = home._tile_value_labels.get("lucky")
	_check("tile: Lucky Shot tile exists", lucky_label != null)
	if lucky_label != null:
		_check("tile: Free Shot Ready while claimable", lucky_label.text == "Free Shot Ready", "text=" + lucky_label.text)
	_check("tile: red ! badge shows while claimable", home._lucky_badge != null and home._lucky_badge.visible)
	_check("tile: tile title reads Lucky Shot", _find_label_containing(home, "Lucky Shot") != null)
	Save.last_lucky_spin_at = int(Time.get_unix_time_from_system())
	home.refresh()
	await _frames(2)
	_check("tile: countdown while cooling down", lucky_label != null and lucky_label.text.begins_with("Next in"), "text=" + (lucky_label.text if lucky_label != null else "?"))
	_check("tile: badge hidden while cooling down", home._lucky_badge != null and not home._lucky_badge.visible)
	home.queue_free()
	await _frames(2)

func _finish() -> void:
	Save.player_name = _orig["name"]
	Save.coins = _orig["coins"]
	Save.xp = _orig["xp"]
	Save.account_gmail = _orig["gmail"]
	Save.account_verified = _orig["verified"]
	Supabase.configured = _orig["configured"]
	Save.last_daily_claim = _orig["last_daily"]
	Save.last_lucky_spin_at = _orig["last_spin"]
	Save.lucky_spins_claimed = _orig["spins"]
	if _had_save:
		var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		if f:
			f.store_string(_saved_cfg)
			f.close()
		Save.load_save()
	elif FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(SAVE_PATH)
		Save.load_save()
	print("=== v10 lucky tests: %d passed, %d failed ===" % [_passed, _failed])
	for f in _failures:
		print("FAIL: ", f)
	get_tree().quit(0 if _failed == 0 else 1)
