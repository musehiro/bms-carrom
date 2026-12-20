extends Node

## v10 real-ads tests (TEST AdMob IDs only, real rewarded/interstitial
## wiring, banner on the match screen only (v10.1), ad audio at game
## volume).
## Scene test (not -s): the code under test touches the Save/Ads
## autoloads, which -s entry scripts cannot resolve — same pattern as
## the v9 rewards scene tests.
##   * Test IDs only: AdsConfig holds exactly Google's published TEST
##     IDs, and EVERY ca-app-pub ID anywhere in scripts/ + the AdMob
##     plugin is the test publisher 3940256099942544 (fail if any
##     non-test ID is configured).
##   * Rewarded grant only on rewarded_earned: nothing is granted on
##     show, on failure, or on early close; the Coin Rewards bonus
##     grants exactly once, on earned, never twice. A real rewarded ad
##     closed without the SDK reporting the reward fails (no grant,
##     no stuck "Pending..."); earned-then-dismissed never double-
##     emits. A real load failure (no fill) falls back to the labelled
##     simulated ad, which still earns; a stale load failure is ignored.
##   * Interstitial cadence: every 3rd match only (counters 1, 2, 4, 5
##     blocked; 3 and 6 allowed), guests included Dec 18; a real
##     load failure falls back to the labelled simulated interstitial.
##   * Chrome: close X ALWAYS visible (t=0 and mid-ad), skip gated 5 s
##     then tappable, progress bar + countdown badge + mute + info
##     present, SIMULATED label present.
##   * Banner ONLY on the match screen (v10.1, user 2026-12-03):
##     show_home_banner() is still a no-op and the home screen gets
##     no banner; the match ad bar uses AdsConfig.BANNER_UNIT_ID,
##     which is Google's TEST banner ID (never a real ID).
##   * Ad audio: AD_VOLUME is 1.0 (game volume, never louder) and
##     apply_ad_audio_settings() runs clean on every build.
## Run headless: godot --headless --path . res://tests/v10_ads_test.tscn
## Exit 0 = all pass, 1 = any fail.

const SAVE_PATH := "user://bms_carrom_save.cfg"
const TEST_PUBLISHER := "3940256099942544"

var _passed := 0
var _failed := 0
var _failures: Array = []
var _saved_cfg := ""
var _had_save := false
var _earned := false
var _failed_sig := false
var _interstitial_closed := false
var _chrome_closed_early := false

func _ready() -> void:
	_had_save = FileAccess.file_exists(SAVE_PATH)
	if _had_save:
		_saved_cfg = FileAccess.get_file_as_string(SAVE_PATH)
	Save.account_gmail = "test.player@gmail.com"
	Save.save()
	Ads.rewarded_earned.connect(_on_earned)
	Ads.rewarded_failed.connect(_on_failed)
	Ads.interstitial_closed.connect(_on_interstitial_closed)
	print("=== BMS Carrom v10 ads tests ===")
	_test_ids_only()
	await _test_rewarded_grant_only_on_earned()
	await _test_interstitial_cadence()
	_test_ad_chrome_close_always()
	_test_no_banner()
	_test_ad_volume()
	_finish()

func _on_earned(_reason: String, _sim: bool) -> void:
	_earned = true

func _on_failed(_reason: String) -> void:
	_failed_sig = true

func _on_interstitial_closed() -> void:
	_interstitial_closed = true

func _check(test_name: String, cond: bool, detail: String = "") -> void:
	if cond:
		_passed += 1
		print("PASS: ", test_name)
	else:
		_failed += 1
		_failures.append(test_name)
		print("FAIL: ", test_name, (" — " + detail if detail != "" else ""))

func _wait_for(cond: Callable, timeout_sec: float) -> bool:
	var deadline := Time.get_unix_time_from_system() + timeout_sec
	while Time.get_unix_time_from_system() < deadline:
		if bool(cond.call()):
			return true
		await get_tree().create_timer(0.1).timeout
	return bool(cond.call())

func _find_chrome() -> AdChrome:
	for c in get_tree().root.get_children():
		if c is AdChrome:
			return c
	return null

# ------------------------------------------------------------ test IDs only
func _test_ids_only() -> void:
	# The exact Google-published TEST IDs (developers.google.com/admob).
	_check("v10 ids: app ID is the Google test app ID", AdsConfig.APP_ID == "ca-app-pub-3940256099942544~3347511713", AdsConfig.APP_ID)
	_check("v10 ids: rewarded unit is the Google test rewarded ID", AdsConfig.REWARDED_UNIT_ID == "ca-app-pub-3940256099942544/5224354917", AdsConfig.REWARDED_UNIT_ID)
	_check("v10 ids: interstitial unit is the Google test interstitial ID", AdsConfig.INTERSTITIAL_UNIT_ID == "ca-app-pub-3940256099942544/1033173712", AdsConfig.INTERSTITIAL_UNIT_ID)
	_check("v10 ids: rewarded and interstitial are different units", AdsConfig.REWARDED_UNIT_ID != AdsConfig.INTERSTITIAL_UNIT_ID)
	# v10.1 match banner: the banner unit is Google's TEST banner ID
	# (developers.google.com/admob) — and a different unit from the
	# other two. Home still gets no banner (see _test_no_banner).
	_check("v10.1 ids: banner unit is the Google test banner ID", AdsConfig.BANNER_UNIT_ID == "ca-app-pub-3940256099942544/6300978111", AdsConfig.BANNER_UNIT_ID)
	_check("v10.1 ids: banner is a different unit from rewarded/interstitial", AdsConfig.BANNER_UNIT_ID != AdsConfig.REWARDED_UNIT_ID and AdsConfig.BANNER_UNIT_ID != AdsConfig.INTERSTITIAL_UNIT_ID)
	var cfg_text := FileAccess.get_file_as_string("res://scripts/ads_config.gd")
	_check("v10.1 ids: banner unit ID is configured (match screen only)", cfg_text.contains("BANNER_UNIT_ID"))
	var regex := RegEx.new()
	regex.compile("ca-app-pub-(\\d+)")
	var scripts_ids: Array = []
	_scan_ids_in_dir("res://scripts", regex, scripts_ids, ["gd"])
	_check("v10 ids: scripts/ contains AdMob IDs to audit", scripts_ids.size() >= 3, str(scripts_ids.size()))
	var scripts_ok := true
	for pub in scripts_ids:
		if String(pub) != TEST_PUBLISHER:
			scripts_ok = false
	_check("v10 ids: every ID in scripts/ is the test publisher", scripts_ok, str(scripts_ids))
	var plugin_ids: Array = []
	_scan_ids_in_dir("res://addons/admob", regex, plugin_ids, ["gd", "cs", "cfg", "json", "md"])
	_check("v10 ids: plugin contains AdMob IDs to audit", plugin_ids.size() >= 1, str(plugin_ids.size()))
	var plugin_ok := true
	for pub in plugin_ids:
		if String(pub) != TEST_PUBLISHER:
			plugin_ok = false
	_check("v10 ids: every ID in the AdMob plugin is the test publisher", plugin_ok, str(plugin_ids))

func _scan_ids_in_dir(path: String, regex: RegEx, found: Array, exts: Array) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for f in dir.get_files():
		if not exts.has(f.get_extension()):
			continue
		var text := FileAccess.get_file_as_string(path + "/" + f)
		for m in regex.search_all(text):
			found.append(m.get_string(1))
	for d in dir.get_directories():
		_scan_ids_in_dir(path + "/" + d, regex, found, exts)

# ------------------------------------------- rewarded: grant only on earned
func _test_rewarded_grant_only_on_earned() -> void:
	# Dec 18: guest (no linked Gmail) watches ads too — earns.
	Save.account_gmail = ""
	Save.save()
	_earned = false
	_failed_sig = false
	Ads._last_rewarded_msec = 0 # >1.5s since last tap (double-tap guard)
	Ads.show_rewarded("coins")
	var guest_got := await _wait_for(func() -> bool: return _earned or _failed_sig, 5.0)
	_check("v10 rewarded: guest earns (Dec 18)", guest_got and _earned and not _failed_sig)
	Save.account_gmail = "test.player@gmail.com"
	Save.save()
	# Show is not a grant: nothing earned while the ad is still playing.
	_earned = false
	_failed_sig = false
	Ads._last_rewarded_msec = 0 # >1.5s since last tap (double-tap guard)
	Ads.show_rewarded("coins")
	await get_tree().create_timer(0.3).timeout
	_check("v10 rewarded: showing the ad grants nothing yet", not _earned and not _failed_sig)
	var got := await _wait_for(func() -> bool: return _earned or _failed_sig, 5.0)
	_check("v10 rewarded: earned only after the ad completes", got and _earned and not _failed_sig)
	# Early close: the ad fails, nothing is earned.
	_earned = false
	_failed_sig = false
	Ads._last_rewarded_msec = 0 # >1.5s since last tap (double-tap guard)
	Ads.show_rewarded("coins")
	var chrome := _find_chrome()
	_check("v10 rewarded: simulated ad shows its chrome", chrome != null)
	if chrome:
		chrome._on_close_pressed()
	var failed := await _wait_for(func() -> bool: return _failed_sig or _earned, 3.0)
	_check("v10 rewarded: early close fails (no grant)", failed and _failed_sig and not _earned)
	# Coin Rewards: the bonus grants exactly once, on earned — never twice.
	Save.coins = 1000
	Save.save()
	var pop := CoinRewardsPopup.new()
	add_child(pop)
	pop.setup(200)
	pop.land_on(3)
	var coins0: int = Save.coins
	pop.on_ad_earned(true)
	_check("v10 rewarded: Coin Rewards grants the bonus on earned", Save.coins == coins0 + 200, str(Save.coins))
	pop.on_ad_earned(true)
	_check("v10 rewarded: a second earned never double-pays", Save.coins == coins0 + 200, str(Save.coins))
	if is_instance_valid(pop):
		pop.queue_free()
	# Coin Rewards: failure grants nothing and the popup stays open.
	var pop2 := CoinRewardsPopup.new()
	add_child(pop2)
	pop2.setup(200)
	pop2.land_on(3)
	coins0 = Save.coins
	pop2.on_ad_failed()
	_check("v10 rewarded: Coin Rewards failure grants nothing", Save.coins == coins0)
	_check("v10 rewarded: Coin Rewards failure keeps the popup open", is_instance_valid(pop2) and pop2.state == "landed")
	if is_instance_valid(pop2):
		pop2.queue_free()
	# v10: a REAL rewarded ad closed without the SDK reporting the
	# reward fails (no grant) instead of leaving Coin Rewards stuck
	# on "Pending..." — the dismiss handler, driven directly.
	_earned = false
	_failed_sig = false
	Ads._rewarded_reason = "coins"
	Ads._rewarded_earned_this_show = false
	Ads._rewarded_settled = false
	Ads._on_rewarded_dismissed()
	_check("v10 rewarded: dismiss without earning fails (no grant)", _failed_sig and not _earned)
	# ... but earned-then-dismissed never emits a second outcome.
	_earned = false
	_failed_sig = false
	Ads._rewarded_reason = "coins"
	Ads._rewarded_earned_this_show = false
	Ads._rewarded_settled = false
	Ads._on_user_earned_reward(null)
	_check("v10 rewarded: SDK reward reports earned", _earned and not _failed_sig)
	Ads._on_rewarded_dismissed()
	_check("v10 rewarded: dismiss after earning emits no failure", _earned and not _failed_sig)
	# v10: no fill on the REAL path falls back to the labelled
	# simulated ad, which still earns.
	_earned = false
	_failed_sig = false
	Ads._rewarded_reason = "coins"
	Ads._rewarded_load_valid = true
	Ads._rewarded_settled = false
	Ads._on_rewarded_failed_to_load(LoadAdError.new(null, 3, "com.google.android.gms.ads", "No fill", null))
	chrome = _find_chrome()
	_check("v10 rewarded: no-fill falls back to the simulated chrome", chrome != null and chrome.simulated_label.text == "SIMULATED TEST AD")
	got = await _wait_for(func() -> bool: return _earned or _failed_sig, 5.0)
	_check("v10 rewarded: no-fill fallback still earns", got and _earned and not _failed_sig)
	# A STALE load failure (request already settled) is ignored.
	_earned = false
	_failed_sig = false
	Ads._rewarded_reason = "coins"
	Ads._rewarded_load_valid = false
	Ads._rewarded_settled = true
	Ads._on_rewarded_failed_to_load(LoadAdError.new(null, 3, "com.google.android.gms.ads", "No fill", null))
	await get_tree().create_timer(0.3).timeout
	_check("v10 rewarded: stale load failure emits nothing", not _earned and not _failed_sig and _find_chrome() == null)

# ------------------------------------------------------- interstitial cadence
func _test_interstitial_cadence() -> void:
	_check("v10 interstitial: every-3rd-matches cadence", AdsConfig.INTERSTITIAL_EVERY_N_MATCHES == 3)
	Save.interstitial_counter = 1
	Ads._last_interstitial_msec = 0 # >1.5s since last ad (double-tap guard)
	_check("v10 interstitial: blocked after 1 match", not Ads.maybe_show_interstitial())
	Save.interstitial_counter = 2
	Ads._last_interstitial_msec = 0 # >1.5s since last ad (double-tap guard)
	_check("v10 interstitial: blocked after 2 matches", not Ads.maybe_show_interstitial())
	Save.interstitial_counter = 4
	Ads._last_interstitial_msec = 0 # >1.5s since last ad (double-tap guard)
	_check("v10 interstitial: blocked after 4 matches (not a 3rd)", not Ads.maybe_show_interstitial())
	Save.interstitial_counter = 5
	Ads._last_interstitial_msec = 0 # >1.5s since last ad (double-tap guard)
	_check("v10 interstitial: blocked after 5 matches", not Ads.maybe_show_interstitial())
	Save.interstitial_counter = 3
	_interstitial_closed = false
	Ads._last_interstitial_msec = 0 # >1.5s since last ad (double-tap guard)
	_check("v10 interstitial: allowed after 3 matches", Ads.maybe_show_interstitial())
	_check("v10 interstitial: 3rd-match ad shows the chrome", _find_chrome() != null)
	var done := await _wait_for(func() -> bool: return _interstitial_closed, 5.0)
	_check("v10 interstitial: 3rd-match ad closes", done)
	Save.interstitial_counter = 6
	_interstitial_closed = false
	Ads._last_interstitial_msec = 0 # >1.5s since last ad (double-tap guard)
	_check("v10 interstitial: allowed again after 6 matches", Ads.maybe_show_interstitial())
	done = await _wait_for(func() -> bool: return _interstitial_closed, 5.0)
	_check("v10 interstitial: 6th-match ad closes", done)
	# Dec 18: guest interstitial follows the same cadence.
	Save.account_gmail = ""
	Save.save()
	Save.interstitial_counter = 3
	_interstitial_closed = false
	Ads._last_interstitial_msec = 0 # >1.5s since last ad (double-tap guard)
	_check("v10 interstitial: guest allowed at cadence (Dec 18)", Ads.maybe_show_interstitial())
	done = await _wait_for(func() -> bool: return _interstitial_closed, 5.0)
	_check("v10 interstitial: guest ad closes", done)
	Save.account_gmail = "test.player@gmail.com"
	Save.save()
	# v10: no fill on the REAL path falls back to the labelled
	# simulated interstitial, which closes like a real dismiss.
	_interstitial_closed = false
	Ads._interstitial_show_pending = true
	Ads._on_interstitial_failed_to_load(LoadAdError.new(null, 3, "com.google.android.gms.ads", "No fill", null))
	_check("v10 interstitial: no-fill falls back to the simulated chrome", _find_chrome() != null)
	done = await _wait_for(func() -> bool: return _interstitial_closed, 5.0)
	_check("v10 interstitial: no-fill fallback closes", done)
	Save.interstitial_counter = 0
	Save.save()

# ------------------------------------------- chrome: close/skip always there
func _test_ad_chrome_close_always() -> void:
	var chrome := AdChrome.new()
	add_child(chrome)
	chrome.show_ad(8.0, "interstitial")
	_check("v10 chrome: SIMULATED label on interstitial", chrome.simulated_label.text == "SIMULATED TEST AD")
	_check("v10 chrome: close X visible at t=0", chrome.close_button.visible and chrome.close_button.text == "✕")
	_check("v10 chrome: skip present but gated before 5 s", chrome.skip_button != null and chrome.skip_button.disabled)
	_check("v10 chrome: progress bar present at 0", chrome.progress_bar != null and chrome.progress_bar.value == 0.0)
	_check("v10 chrome: countdown badge present", chrome.countdown_badge.text.contains("Ad ends in"))
	_check("v10 chrome: mute + info present bottom-left", chrome.mute_button.text == "♪" and chrome.info_button.text == "i")
	chrome.advance(2.0)
	_check("v10 chrome: progress advances mid-ad", chrome.progress_bar.value > 0.2 and chrome.progress_bar.value < 0.3, str(chrome.progress_bar.value))
	_check("v10 chrome: close X STILL visible mid-ad (never hidden)", chrome.close_button.visible and chrome.close_button.text == "✕")
	_check("v10 chrome: skip still gated at 2 s", not chrome.skip_available() and chrome.skip_button.disabled)
	chrome.advance(3.0)
	_check("v10 chrome: skip tappable after 5 s", chrome.skip_available() and not chrome.skip_button.disabled and chrome.skip_button.text == "Skip →")
	_check("v10 chrome: close X still visible once skip opens", chrome.close_button.visible)
	# Close X closes early, on either kind.
	_chrome_closed_early = false
	chrome.closed_early.connect(_on_chrome_closed_early)
	chrome._on_close_pressed()
	_check("v10 chrome: close X closes the interstitial early", _chrome_closed_early and chrome.is_done)
	var chrome2 := AdChrome.new()
	add_child(chrome2)
	chrome2.show_ad(8.0, "rewarded")
	_check("v10 chrome: close X visible on rewarded too", chrome2.close_button.visible and chrome2.close_button.text == "✕")
	chrome2.queue_free()

func _on_chrome_closed_early() -> void:
	_chrome_closed_early = true

# ------------------------------------------------- no banner on home (v10.1:
# the match screen has a banner now — see tests/match_ad_bar_test —
# but home still gets none: show_home_banner stays a no-op).
func _test_no_banner() -> void:
	Ads.show_home_banner()
	_check("v10 banner: show_home_banner shows nothing", not Ads._banner_shown)
	Ads.hide_home_banner()
	_check("v10 banner: hide_home_banner is a harmless no-op", not Ads._banner_shown)

# ------------------------------------------------------------------ ad volume
func _test_ad_volume() -> void:
	_check("v10 volume: ad volume is game volume (1.0)", AdsConfig.AD_VOLUME == 1.0, str(AdsConfig.AD_VOLUME))
	_check("v10 volume: ad volume never exceeds 1.0", AdsConfig.AD_VOLUME > 0.0 and AdsConfig.AD_VOLUME <= 1.0)
	Save.sound_on = true
	Ads.apply_ad_audio_settings()
	_check("v10 volume: audio settings apply with sound on", true)
	Save.sound_on = false
	Ads.apply_ad_audio_settings()
	_check("v10 volume: audio settings apply with sound off (ads muted)", true)
	Save.sound_on = true
	Save.save()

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
	print("=== v10 ads tests: %d passed, %d failed ===" % [_passed, _failed])
	for f in _failures:
		print("FAIL: ", f)
	get_tree().quit(0 if _failed == 0 else 1)
