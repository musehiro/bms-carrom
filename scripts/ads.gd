extends Node

## Ads — autoload wrapper around the Poing GodotAdMob plugin (v4.3.1).
## TEST IDs ONLY (see ads_config.gd). Real IDs come from Nana later.
##
## On Android the real plugin loads/shows real test ads. Everywhere else
## (editor, desktop, headless tests) the native plugin singleton does not
## exist, so rewarded/interstitial requests fall back to a clearly-labelled
## SIMULATED test ad (1.2 s delay, then the reward is granted) — the reward
## flow stays testable and the game never hard-blocks on an ad.
## If a real ad fails to load/show, the caller gets a failure signal and the
## game continues gracefully (no reward, no crash, no retry loop).

signal rewarded_earned(reason: String, simulated: bool)
signal rewarded_failed(reason: String)
signal interstitial_closed()
signal interstitial_failed()

var _rewarded_ad: RewardedAd = null
var _interstitial_ad: InterstitialAd = null
var _banner_view: AdView = null
var _banner_listener := AdListener.new()
var _banner_shown := false
var _rewarded_reason := ""
var _rewarded_load_cb := RewardedAdLoadCallback.new()
var _rewarded_listener := OnUserEarnedRewardListener.new()
var _rewarded_content_cb := FullScreenContentCallback.new()
var _interstitial_load_cb := InterstitialAdLoadCallback.new()
var _interstitial_content_cb := FullScreenContentCallback.new()
var _rewarded_timer: Timer = null
var _load_timeout: Timer = null
# v9 rewards: the simulated-ad chrome overlay (AdChrome, shown only
# for simulated ads — real Android ads render the SDK's own chrome).
# Added to the tree root, never to Ads, so the L9 child-count checks
# in the ads tests are unaffected. Null when no simulated ad is up.
var _ad_chrome: AdChrome = null
# Guards so a simulated ad emits exactly one outcome even when its
# timer and its chrome finish on the same frame (or the player taps
# the chrome's close X first).
var _sim_rewarded_done := false
var _sim_interstitial_timer: Timer = null
var _sim_interstitial_done := false
# F12: set when maybe_show_interstitial() has to load an ad on demand
# (no preloaded one) — the load callback shows it once it arrives.
# A warm_up() preload leaves this false and just stays preloaded.
var _interstitial_show_pending := false
var _simulated := false
# F9: AdMob init is deferred off the startup path — the native SDK init
# call lives in initialize_sdk() below, not in _ready().
var _sdk_initialized := false

## F9: initialise the AdMob SDK. Safe to call repeatedly (second call
## is a no-op); no-op on non-Android builds. Called from main after
## the loading screen shows, NOT from _ready.
func initialize_sdk() -> void:
	if _sdk_initialized:
		return
	_sdk_initialized = true
	if OS.has_feature("android"):
		MobileAds.initialize()
		# NOTE (v9): the interstitial is NOT preloaded here any more.
		# Preloading at startup meant a returning player could see a
		# full-screen ad the moment they finished their first match —
		# before they had played anything in v9. warm_up() is called
		# from the home screen, after login, instead.
	else:
		print("[Ads] Non-Android build: test ads will be simulated.")

func _ready() -> void:
	_simulated = not OS.has_feature("android")
	_rewarded_load_cb.on_ad_loaded = _on_rewarded_loaded
	_rewarded_load_cb.on_ad_failed_to_load = _on_rewarded_failed_to_load
	_rewarded_listener.on_user_earned_reward = _on_user_earned_reward
	_rewarded_content_cb.on_ad_dismissed_full_screen_content = _on_rewarded_dismissed
	_rewarded_content_cb.on_ad_failed_to_show_full_screen_content = _on_rewarded_show_failed
	_interstitial_load_cb.on_ad_loaded = _on_interstitial_loaded
	_interstitial_load_cb.on_ad_failed_to_load = _on_interstitial_failed_to_load
	_interstitial_content_cb.on_ad_dismissed_full_screen_content = _on_interstitial_dismissed
	_interstitial_content_cb.on_ad_failed_to_show_full_screen_content = _on_interstitial_show_failed
	_banner_listener.on_ad_loaded = func() -> void: print("[Ads] Home banner loaded.")
	_banner_listener.on_ad_failed_to_load = func(err: LoadAdError) -> void: print("[Ads] Home banner failed to load: ", err.message)
	# F9: NO SDK init here any more — see initialize_sdk().

## Warm up ads after the player is logged in and on the home screen:
## preloads the interstitial so it is instant when it is due (after
## every 3rd completed match). Called from main._show_home() — never
## before registration.
func warm_up() -> void:
	# F9: the SDK must be initialised before any load; _show_home
	# already called initialize_sdk(), this is the belt-and-braces
	# path for any other caller.
	initialize_sdk()
	_preload_interstitial()

func _is_plugin_live() -> bool:
	# The native singleton only exists inside a real Android export.
	return OS.has_feature("android")

## v9 ad gate — ZERO ads of any kind before registration. Every ad
## entry point checks this first, so no caller can show an ad to a
## player who has not registered yet.
func _ads_allowed() -> bool:
	return Accounts.has_account()

# ------------------------------------------------------------------ banner
## Home-page banner (v5, Buddhika 2026-11-22): an anchored adaptive banner
## pinned to the very bottom of the home screen only. TEST unit ID for now;
## the real banner ID comes from Nana later, like the interstitials. The
## home screen reserves a ~96 px slot at the bottom with a subtle "AD"
## placeholder, so the layout is identical with or without a live banner.
## On non-Android builds this is a no-op (the placeholder proves the slot).

func show_home_banner() -> void:
	# v9: banner only on the home screen AFTER login — never before
	# registration.
	if not _ads_allowed():
		return
	if not _is_plugin_live():
		print("[Ads] Home banner: non-Android, placeholder slot only.")
		return
	if _banner_view == null:
		var ad_size := AdSize.get_current_orientation_anchored_adaptive_banner_ad_size(AdSize.FULL_WIDTH)
		_banner_view = AdView.new(AdsConfig.BANNER_UNIT_ID, ad_size, AdPosition.Values.BOTTOM)
		_banner_view.ad_listener = _banner_listener
		_banner_view.load_ad(AdRequest.new())
	_banner_view.show()
	_banner_shown = true

func hide_home_banner() -> void:
	if _banner_view != null:
		_banner_view.hide()
	_banner_shown = false

# ---------------------------------------------------------------- rewarded

func show_rewarded(reason: String) -> void:
	# v9: rewarded ads only on an explicit tap AND only after
	# registration — never before.
	if not _ads_allowed():
		rewarded_failed.emit(reason)
		return
	_rewarded_reason = reason
	if _simulated or not _is_plugin_live():
		_simulate_rewarded()
		return
	RewardedAdLoader.new().load(AdsConfig.REWARDED_UNIT_ID, AdRequest.new(), _rewarded_load_cb)
	_arm_load_timeout("rewarded")

func _simulate_rewarded() -> void:
	print("[Ads] Simulated test ad (editor/desktop) for: ", _rewarded_reason)
	_sim_rewarded_done = false
	# v9 rewards: the simulated ad shows the ad-player chrome (close
	# X, skip gate, progress bar, SIMULATED label). The 1.2 s length
	# is unchanged — existing tests drain on it. A still-pending
	# timer from an earlier show is freed first, so a rapid re-show
	# (e.g. a Coin Rewards retry) can never let the old timer fire
	# late and free the new one.
	_show_sim_chrome("rewarded", 1.2)
	if _rewarded_timer:
		_rewarded_timer.queue_free()
		_rewarded_timer = null
	_rewarded_timer = Timer.new()
	_rewarded_timer.wait_time = 1.2
	_rewarded_timer.one_shot = true
	_rewarded_timer.timeout.connect(_on_simulated_rewarded_done)
	add_child(_rewarded_timer)
	_rewarded_timer.start()

## Show the simulated-ad chrome overlay (non-Android only). Returns
## the chrome, or null when there is no tree to attach it to.
func _show_sim_chrome(kind: String, duration_sec: float) -> AdChrome:
	if get_tree() == null:
		return null
	_free_sim_chrome()
	var chrome := AdChrome.new()
	get_tree().root.add_child(chrome)
	chrome.show_ad(duration_sec, kind)
	_ad_chrome = chrome
	if kind == "rewarded":
		chrome.closed_early.connect(_on_sim_rewarded_closed_early)
	else:
		chrome.closed_early.connect(_on_sim_interstitial_closed_early)
	return chrome

func _free_sim_chrome() -> void:
	if _ad_chrome != null and is_instance_valid(_ad_chrome):
		_ad_chrome.queue_free()
	_ad_chrome = null

## The player closed the simulated rewarded ad early (close X / skip)
## — a rewarded ad closed early earns NOTHING.
func _on_sim_rewarded_closed_early() -> void:
	if _sim_rewarded_done:
		return
	_sim_rewarded_done = true
	_ad_chrome = null
	if _rewarded_timer:
		_rewarded_timer.queue_free()
		_rewarded_timer = null
	rewarded_failed.emit(_rewarded_reason)

## The player closed the simulated interstitial early — it just closes.
func _on_sim_interstitial_closed_early() -> void:
	if _sim_interstitial_done:
		return
	_sim_interstitial_done = true
	_ad_chrome = null
	if _sim_interstitial_timer:
		_sim_interstitial_timer.queue_free()
		_sim_interstitial_timer = null
	interstitial_closed.emit()

func _on_simulated_rewarded_done() -> void:
	if _sim_rewarded_done:
		return
	_sim_rewarded_done = true
	_ad_chrome = null
	rewarded_earned.emit(_rewarded_reason, true)
	# L9: free the one-shot timer instead of leaking it as a child of
	# the Ads autoload on every simulated ad.
	if _rewarded_timer:
		_rewarded_timer.queue_free()
		_rewarded_timer = null

func _on_rewarded_loaded(ad: RewardedAd) -> void:
	_disarm_timeout()
	_rewarded_ad = ad
	_rewarded_ad.full_screen_content_callback = _rewarded_content_cb
	_rewarded_ad.show(_rewarded_listener)

func _on_rewarded_failed_to_load(error: LoadAdError) -> void:
	_disarm_timeout()
	print("[Ads] Rewarded failed to load: ", error.message)
	rewarded_failed.emit(_rewarded_reason)

func _on_user_earned_reward(_item: RewardedItem) -> void:
	rewarded_earned.emit(_rewarded_reason, false)

func _on_rewarded_dismissed() -> void:
	if _rewarded_ad:
		_rewarded_ad.destroy()
		_rewarded_ad = null

func _on_rewarded_show_failed(_err: AdError) -> void:
	rewarded_failed.emit(_rewarded_reason)

# ------------------------------------------------------------ interstitial

func maybe_show_interstitial() -> bool:
	# Policy: only after every 3rd match, and NEVER before registration.
	# The counter gate is checked here (not only in the caller), so any
	# caller is safe. The counter resets to 0 on the first v9 launch
	# (Save.ads_policy_version migration), so a returning player gets
	# three full v9 matches before the first interstitial.
	if not _ads_allowed():
		return false
	if Save.interstitial_counter < AdsConfig.INTERSTITIAL_EVERY_N_MATCHES:
		return false
	# Loads + shows one interstitial. Returns true if an ad was attempted.
	if _simulated or not _is_plugin_live():
		print("[Ads] Simulated interstitial (editor/desktop).")
		_simulate_interstitial()
		return true
	if _interstitial_ad:
		_interstitial_ad.show()
		return true
	# F12: no preloaded ad — remember a show was requested so the ad
	# is shown as soon as this load completes (see
	# _on_interstitial_loaded), instead of sitting preloaded until the
	# next 3rd match.
	_interstitial_show_pending = true
	InterstitialAdLoader.new().load(AdsConfig.INTERSTITIAL_UNIT_ID, AdRequest.new(), _interstitial_load_cb)
	_arm_load_timeout("interstitial")
	return true

func _simulate_interstitial() -> void:
	_sim_interstitial_done = false
	# v9 rewards: the simulated interstitial shows the ad-player
	# chrome too. The 1.0 s length is unchanged. A still-pending
	# timer from an earlier show is freed first (same rapid re-show
	# hazard as the rewarded path above).
	_show_sim_chrome("interstitial", 1.0)
	if _sim_interstitial_timer:
		_sim_interstitial_timer.queue_free()
		_sim_interstitial_timer = null
	var t := Timer.new()
	_sim_interstitial_timer = t
	t.wait_time = 1.0
	t.one_shot = true
	t.timeout.connect(func() -> void:
		if _sim_interstitial_done:
			return
		_sim_interstitial_done = true
		_ad_chrome = null
		interstitial_closed.emit()
		# L9: free the one-shot timer instead of leaking it as a
		# child of the Ads autoload on every simulated interstitial.
		t.queue_free()
		_sim_interstitial_timer = null)
	add_child(t)
	t.start()

func _preload_interstitial() -> void:
	if not _is_plugin_live():
		return
	InterstitialAdLoader.new().load(AdsConfig.INTERSTITIAL_UNIT_ID, AdRequest.new(), _interstitial_load_cb)

func _on_interstitial_loaded(ad: InterstitialAd) -> void:
	_disarm_timeout()
	_interstitial_ad = ad
	_interstitial_ad.full_screen_content_callback = _interstitial_content_cb
	# F12: an on-demand load (maybe_show_interstitial with no preloaded
	# ad) is shown now that it has arrived. A warm_up() preload leaves
	# _interstitial_show_pending false and just stays preloaded.
	if _interstitial_show_pending:
		_interstitial_show_pending = false
		_interstitial_ad.show()

func _on_interstitial_failed_to_load(error: LoadAdError) -> void:
	_disarm_timeout()
	_interstitial_show_pending = false
	print("[Ads] Interstitial failed to load: ", error.message)
	interstitial_failed.emit()

func _on_interstitial_dismissed() -> void:
	if _interstitial_ad:
		_interstitial_ad.destroy()
		_interstitial_ad = null
	interstitial_closed.emit()
	_preload_interstitial()

func _on_interstitial_show_failed(_err: AdError) -> void:
	interstitial_failed.emit()

# ------------------------------------------------------------------ timers

func _arm_load_timeout(kind: String) -> void:
	_disarm_timeout()
	_load_timeout = Timer.new()
	_load_timeout.wait_time = 10.0
	_load_timeout.one_shot = true
	_load_timeout.timeout.connect(func() -> void:
		print("[Ads] Load timed out: ", kind)
		if kind == "rewarded":
			rewarded_failed.emit(_rewarded_reason)
		else:
			# F12: an on-demand interstitial load that times out must
			# not show a later-arriving ad for a stale request.
			_interstitial_show_pending = false
			interstitial_failed.emit())
	add_child(_load_timeout)
	_load_timeout.start()

func _disarm_timeout() -> void:
	if _load_timeout:
		_load_timeout.queue_free()
		_load_timeout = null
