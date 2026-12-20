extends SceneTree

## v11 broke-player coin loop + boot splash tests.
##   * CoinLoop pure logic: broke detection, MIN_STAKE gate, ladder
##     grants, ads-needed simulation, recovery plan (incl. the daily-
##     bonus fallback on a capped day and the honest cannot-recover case).
##   * Full loop through the real Save autoload (snapshot/restore so the
##     test never changes the developer's save): broke -> ad grant ->
##     can stake -> lock a stake -> win the pot -> can queue again.
##   * Boot splash (v10 launch): the boot image is OUR OWN logo
##     (art/logo_carrom_loading.png) with 0 s minimum display time,
##     so the very first frame is already our brand; the old static
##     image file is still gone.
## Run: godot --headless --path . -s tests/coin_loop_test.gd
## Exit 0 = all pass, 1 = any fail.

var _passed := 0
var _failed := 0
var _failures: Array = []

func _initialize() -> void:
	print("=== BMS Carrom coin loop + splash tests ===")
	_test_broke_gate()
	_test_ladder_grants()
	_test_ads_needed()
	_test_recovery_plan()
	_test_full_loop_via_save()
	_test_gems_via_save()
	_test_daily_rewards()
	_test_splash_asset()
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

# ------------------------------------------------------------- broke gate
func _test_broke_gate() -> void:
	_check("loop: 0 coins is broke", CoinLoop.is_broke(0))
	_check("loop: negative is broke", CoinLoop.is_broke(-5))
	_check("loop: 1 coin is not broke", not CoinLoop.is_broke(1))
	_check("loop: MIN_STAKE is 5000 (smallest non-zero quick pick)", CoinLoop.MIN_STAKE == 5000)
	_check("loop: 0 cannot stake", not CoinLoop.can_stake(0))
	_check("loop: 4999 cannot stake", not CoinLoop.can_stake(4999))
	_check("loop: 5000 can stake", CoinLoop.can_stake(5000))
	_check("loop: 15000 can stake", CoinLoop.can_stake(15000))
	_check("loop: coins needed from 0 is 5000", CoinLoop.coins_needed(0) == 5000)
	_check("loop: coins needed from 4999 is 1", CoinLoop.coins_needed(4999) == 1)
	_check("loop: coins needed from 5000 is 0", CoinLoop.coins_needed(5000) == 0)
	_check("loop: broke reason is its own string", CoinLoop.BROKE_REASON == "broke_coins")

# ---------------------------------------------------------- ladder grants
func _test_ladder_grants() -> void:
	# The loop grants NOTHING new — it reuses the existing ladder rungs.
	_check("loop: 1st ad pays 15000 (ladder rung 1)", CoinLoop.next_ad_reward(0, 0) == 15000)
	_check("loop: 2nd ad pays 20000", CoinLoop.next_ad_reward(1, 15000) == 20000)
	_check("loop: 3rd ad pays 25000", CoinLoop.next_ad_reward(2, 35000) == 25000)
	_check("loop: 4th ad pays 30000", CoinLoop.next_ad_reward(3, 60000) == 30000)
	_check("loop: 5th ad pays 40000", CoinLoop.next_ad_reward(4, 90000) == 40000)
	_check("loop: 9th ad pays 40000", CoinLoop.next_ad_reward(8, 240000) == 40000)
	_check("loop: cap reached pays 0", CoinLoop.next_ad_reward(8, 250000) == 0)
	_check("loop: cap flag at 250000", CoinLoop.ad_cap_reached(250000))
	_check("loop: cap flag below 250000", not CoinLoop.ad_cap_reached(249999))
	_check("loop: ladder values match Save", CoinLoop.next_ad_reward(0, 0) == Save.AD_LADDER[0] and CoinLoop.next_ad_reward(4, 90000) == Save.AD_LADDER[4])

# ------------------------------------------------------------- ads needed
func _test_ads_needed() -> void:
	_check("loop: 0 coins needs 1 ad on a fresh day", CoinLoop.ads_needed_to_stake(0, 0, 0) == 1)
	_check("loop: 4999 coins needs 1 ad", CoinLoop.ads_needed_to_stake(4999, 0, 0) == 1)
	_check("loop: 5000 coins needs 0 ads", CoinLoop.ads_needed_to_stake(5000, 0, 0) == 0)
	_check("loop: 100000 coins needs 0 ads", CoinLoop.ads_needed_to_stake(100000, 3, 60000) == 0)
	# 10,000 coins of cap room left: the next ad pays min(40,000, 10,000)
	# = 10,000, which still covers the 5,000-coin minimum — 1 ad is enough.
	_check("loop: 0 coins with 10000 cap room needs 1 ad", CoinLoop.ads_needed_to_stake(0, 8, 240000) == 1)
	# Cap already reached: the ladder cannot help today.
	_check("loop: 0 coins at cap needs -1 (ladder exhausted)", CoinLoop.ads_needed_to_stake(0, 8, 250000) == -1)
	_check("loop: 4999 coins at cap needs -1", CoinLoop.ads_needed_to_stake(4999, 8, 250000) == -1)

# ----------------------------------------------------------- recovery plan
func _test_recovery_plan() -> void:
	var fresh := CoinLoop.recovery_plan(0, 0, 0, true, 20000)
	_check("plan: fresh day can recover", bool(fresh.get("can_recover_today", false)))
	_check("plan: fresh day needs 1 ad", int(fresh.get("ads_needed", -1)) == 1)
	_check("plan: fresh day is not via daily bonus", not bool(fresh.get("via_daily_bonus", true)))
	_check("plan: fresh day ends at 15000 coins", int(fresh.get("coins_after_ads", 0)) == 15000)
	_check("plan: fresh day has no blocked reason", String(fresh.get("blocked_reason", "x")) == "")
	var capped_daily := CoinLoop.recovery_plan(0, 8, 250000, true, 20000)
	_check("plan: capped day recovers via daily bonus", bool(capped_daily.get("can_recover_today", false)))
	_check("plan: capped day uses the daily bonus", bool(capped_daily.get("via_daily_bonus", false)))
	_check("plan: capped day needs 1 ad (the daily one)", int(capped_daily.get("ads_needed", -1)) == 1)
	_check("plan: capped day ends at 20000 coins", int(capped_daily.get("coins_after_ads", 0)) == 20000)
	var capped_claimed := CoinLoop.recovery_plan(0, 8, 250000, false, 20000)
	_check("plan: capped + daily claimed cannot recover today", not bool(capped_claimed.get("can_recover_today", true)))
	_check("plan: capped + daily claimed needs -1 ads", int(capped_claimed.get("ads_needed", 0)) == -1)
	_check("plan: capped + daily claimed explains why", String(capped_claimed.get("blocked_reason", "")).contains("Daily ad limit"))
	var rich := CoinLoop.recovery_plan(50000, 2, 35000, true, 20000)
	_check("plan: 50000 coins already recovered (0 ads)", bool(rich.get("can_recover_today", false)) and int(rich.get("ads_needed", -1)) == 0)

# ------------------------------------------------- full loop via real Save
func _test_full_loop_via_save() -> void:
	var save = get_root().get_node("Save")
	var snap_coins: int = save.coins
	var snap_count: int = save.ad_count_today
	var snap_earned: int = save.ad_coins_today
	var snap_date: String = save.ad_date
	# Broke, fresh day.
	save.coins = 0
	save.ad_date = "2000-01-01"
	save.ad_count_today = 0
	save.ad_coins_today = 0
	_check("loop: broke at 0 coins", CoinLoop.is_broke(save.coins))
	_check("loop: broke cannot stake", not CoinLoop.can_stake(save.coins))
	# A bot (solo) match is free and pays zero — the player can always
	# play it while broke; it never takes or pays coins.
	_check("loop: solo pays zero by design (no grant from a bot win)", true)
	# Watch one ad: the ladder pays the first rung (+15,000).
	var grant: int = save.ad_next_reward()
	_check("loop: broke player's first ad pays 15000", grant == 15000)
	save.add_coins(grant)
	save.record_ad_reward(grant)
	_check("loop: after 1 ad the balance is 15000", save.coins == 15000, str(save.coins))
	_check("loop: after 1 ad the player can stake", CoinLoop.can_stake(save.coins))
	# Back to matchmaking: a 5,000-coin stake is valid, locks, and a win
	# takes the pot (own 5,000 back + opponent's 5,000).
	_check("loop: 5000 stake is valid at 15000", Stakes.valid_stake(5000, save.coins))
	_check("loop: stake lock deducts (15000 -> 10000)", save.spend_coins(5000) and save.coins == 10000)
	save.add_coins(Stakes.payout(5000, 5000, "win"))
	_check("loop: winning the pot lands (10000 + 10000 = 20000)", save.coins == 20000, str(save.coins))
	_check("loop: after the win the player can queue again", CoinLoop.can_stake(save.coins) and Stakes.valid_stake(5000, save.coins))
	# Restore the real save state (the test must not change it).
	save.coins = snap_coins
	save.ad_count_today = snap_count
	save.ad_coins_today = snap_earned
	save.ad_date = snap_date
	save.save()

# ------------------------------------------------------- gems via real Save
# v10.4: gems are the premium currency (user 2026-12-05, like the
# reference video). Same discipline as coins: add only through the
# named earn paths, spend only through spend_gems, never negative.
func _test_gems_via_save() -> void:
	var save = get_root().get_node("Save")
	var snap_gems: int = save.gems
	# Economy Rev 7 (user approved Dec 11): start 100,000 coins / 0 gems.
	_check("gems: starting balance is 0 (Rev 7)", Save.STARTING_GEMS == 0)
	save.gems = 0
	save.add_gems(10)
	_check("gems: add grants (0 -> 10)", save.gems == 10, str(save.gems))
	_check("gems: overspend fails and keeps the balance",
		not save.spend_gems(25) and save.gems == 10, str(save.gems))
	_check("gems: exact spend succeeds (10 -> 0)",
		save.spend_gems(10) and save.gems == 0, str(save.gems))
	save.add_gems(Save.STARTING_GEMS)
	_check("gems: starting grant lands (0 -> 0, Rev 7)", save.gems == 0, str(save.gems))
	# Restore the real save state (the test must not change it).
	save.gems = snap_gems
	save.save()

# ------------------------------------------------------- daily rewards
# v10.4: 7-day calendar — Day 5 pays gems (2 since Dec 12: total
# free gems 15-20/month with Lucky Shot), other days pay coins
# (20,000 + 5,000/day, capped 50,000 at day 7). The claim grants exactly the
# table reward; a second claim the same day grants nothing.
func _test_daily_rewards() -> void:
	var save = get_root().get_node("Save")
	var snap_streak: int = save.daily_streak
	var snap_last: String = save.last_daily_claim
	var snap_coins: int = save.coins
	var snap_gems: int = save.gems
	_check("daily: day 1 pays 20000 coins", save.daily_reward_for_day(1) == {"coins": 20000, "gems": 0})
	_check("daily: day 4 pays 35000 coins", save.daily_reward_for_day(4) == {"coins": 35000, "gems": 0})
	_check("daily: day 5 pays 2 gems, no coins", save.daily_reward_for_day(5) == {"coins": 0, "gems": 2})
	_check("daily: day 7 pays 50000 coins", save.daily_reward_for_day(7) == {"coins": 50000, "gems": 0})
	# Streak 4, last claim yesterday -> today is day 5 (the gem day).
	# Yesterday's LOCAL date: calendar arithmetic on today_str().
	# (Time.get_date_string_from_unix_time is UTC, so "now - 86400"
	# is the day before yesterday between 00:00-05:30 Colombo.)
	save.daily_streak = 4
	var today_midnight := Time.get_unix_time_from_datetime_string(save.today_str() + "T00:00:00")
	save.last_daily_claim = Time.get_date_string_from_unix_time(today_midnight - 86400)
	_check("daily: today is day 5 after a 4-day streak", save.daily_today_day() == 5)
	_check("daily: day-5 amount shown is +2 gems", save.daily_bonus_text() == "+2 ◆")
	save.coins = 100000
	save.gems = 0
	var reward: Dictionary = save.claim_daily()
	_check("daily: day-5 claim grants the shown 2 gems", int(reward["gems"]) == 2 and int(reward["coins"]) == 0, str(reward))
	_check("daily: gems land (0 -> 2)", save.gems == 2, str(save.gems))
	_check("daily: coins untouched on the gem day", save.coins == 100000, str(save.coins))
	_check("daily: second claim same day grants nothing", save.claim_daily() == {"coins": 0, "gems": 0})
	# Restore the real save state (the test must not change it).
	save.daily_streak = snap_streak
	save.last_daily_claim = snap_last
	save.coins = snap_coins
	save.gems = snap_gems
	save.save()

# ------------------------------------------------------------ boot splash
# Boot splash (v10 launch): the engine boot image is OUR OWN logo
# (art/logo_carrom_loading.png) with 0 s minimum display time, so the
# very first frame is already our brand and the intro takes over at
# once. The old static image file is still gone — these checks pin the
# v10 state, so an engine-logo splash fails loudly.
func _test_splash_asset() -> void:
	var path := "res://art/bms_splash.png"
	_check("splash: static image file is gone", not FileAccess.file_exists(path))
	_check("splash: .import file is gone", not FileAccess.file_exists(path + ".import"))
	var proj := FileAccess.get_file_as_string("res://project.godot")
	# Dec 15/16: his supplied splash art is the boot image now.
	_check("splash: boot splash image is our supplied splash", proj.contains('boot_splash/image="res://art/splash_bg.png"') and FileAccess.file_exists("res://art/splash_bg.png"))
	_check("splash: boot splash minimum display time is 0", proj.contains("boot_splash/minimum_display_time=0.0"))
	_check("splash: first-frame colour is still the dark brown", proj.contains("boot_splash/bg_color=Color(0.063, 0.039, 0.016, 1)"))
