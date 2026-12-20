extends Node

## Ads — autoload wrapper around the Poing GodotAdMob plugin (v4.3.1).
## TEST IDs ONLY (see ads_config.gd). Real IDs come from Nana later.
##
## On Android the real plugin loads/shows real test ads. Everywhere else
## (editor, desktop, headless tests) the native plugin singleton does not
## exist, so rewarded/interstitial requests fall back to a clearly-labelled
## SIMULATED test ad (1.2 s delay, then the reward is granted) — the reward
## flow stays testable and the game never hard-blocks on an ad.
## v10 ads: on Android, a real ad that fails to load/show (no fill) or
## times out ALSO falls back to the labelled simulated ad — the player
## still earns, and nothing is ever granted without an ad being watched
## (real or labelled-simulated) to completion. A real rewarded ad closed
## early, without the SDK reporting the reward, grants NOTHING (the
## caller gets rewarded_failed so Coin Rewards can offer a retry).

signal rewarded_started(reason: String)
signal interstitial_started()
signal rewarded_earned(reason: String, simulated: bool)
signal rewarded_failed(reason: String)
signal interstitial_closed()
# v10.1 match banner: the native banner reports through these so the
# match screen can hide its labelled placeholder only once a real ad
# is actually up (and show it again on no-fill). Headless/desktop
# never fires either — the placeholder stays visible there.
signal match_banner_loaded()
signal match_banner_failed_to_load()
# Dec 15 (user): small ad window in the empty middle of his VS
# page — same placeholder discipline as the match banner.
signal vs_banner_loaded()
signal vs_banner_failed_to_load()
# v10 ads: kept for API compat. No-fill/timeout on the real path now
# falls back to the labelled simulated ad (see _fallback_to_simulated_*)
# instead of emitting this, so it is no longer emitted in practice.
signal interstitial_failed()

var _rewarded_ad: RewardedAd = null
var _interstitial_ad: InterstitialAd = null
# v10.1 match banner: _banner_shown is true while the match banner
# is requested (a match is live). It says nothing about fill — on
# Android the native view reports through _match_banner_loaded, and
# everywhere else (editor/desktop/headless) there is no fill, so the
# match screen keeps its labelled placeholder visible. The HOME
# banner is still a no-op (show_home_banner below never touches this).
var _banner_shown := false
# v10.1 match banner: the single native AdView for the match ad bar,
# created once per session and re-shown on every match (hide() between
# matches, never destroyed — a reload per match would waste fill).
# Null on non-Android builds and until the first show_match_banner().
var _match_banner_view: AdView = null
var _match_banner_loaded := false
var _match_banner_loading := false
# A show was requested and not yet hidden — a load that arrives after
# a hide is stale and must never pop a banner over a later screen.
var _match_banner_wanted := false
var _match_banner_listener := AdListener.new()
# Dec 15 (user): VS-page ad window — its own native AdView
# (MEDIUM_RECTANGLE since 14:44, anchored CENTER; exact
# lower-slot placement is beyond the plugin's 9 anchors — see
# show_vs_banner), separate from the match bottom banner.
var _vs_banner_view: AdView = null
var _vs_banner_loaded := false
var _vs_banner_loading := false
var _vs_banner_wanted := false
var _vs_banner_listener := AdListener.new()
var _rewarded_reason := ""
var _rewarded_load_cb := RewardedAdLoadCallback.new()
var _rewarded_listener := OnUserEarnedRewardListener.new()
var _rewarded_content_cb := FullScreenContentCallback.new()
var _interstitial_load_cb := InterstitialAdLoadCallback.new()
var _interstitial_content_cb := FullScreenContentCallback.new()
var _rewarded_timer: Timer = null
var _load_timeouts := {} # kind -> Timer (Dec 18: per-kind, no cross-disarm)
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
var _interstitial_in_flight := false # Dec 16: X-exit guard, one at a time
var _simulated := false
# F9: AdMob init is deferred off the startup path — the native SDK init
# call lives in initialize_sdk() below, not in _ready().
var _sdk_initialized := false
# v10 ads: per-request state for the REAL rewarded path (Android only).
# _rewarded_earned_this_show tracks whether the SDK reported the reward
# for this show; _rewarded_settled guards against a second outcome for
# the same request; _rewarded_load_valid invalidates a load that arrives
# after its request already timed out / fell back, so a late ad can
# never pop up over a later screen.
var _rewarded_earned_this_show := false
var _rewarded_settled := false
var _rewarded_load_valid := false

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
	# v10 ads: ad audio at game volume, and muted whenever the player
	# muted the game — on every build (the MobileAds calls no-op where
	# the native plugin is absent).
	apply_ad_audio_settings()

## v10 ads: ad audio follows the game — volume at game level
## (AdsConfig.AD_VOLUME, never louder) and muted exactly when the
## player muted the game (Save.sound_on). Called from initialize_sdk()
## and from the SOUND toggles in home/match. Safe on non-Android
## builds: the plugin calls no-op when the native plugin is absent.
func apply_ad_audio_settings() -> void:
	MobileAds.set_app_volume(AdsConfig.AD_VOLUME)
	MobileAds.set_app_muted(not Save.sound_on)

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
	# v10.1 match banner: the native AdView reports through this
	# listener (same pattern as the sample Banner tab).
	_match_banner_listener.on_ad_loaded = _on_match_banner_loaded
	_match_banner_listener.on_ad_failed_to_load = _on_match_banner_failed_to_load
	_vs_banner_listener.on_ad_loaded = _on_vs_banner_loaded
	_vs_banner_listener.on_ad_failed_to_load = _on_vs_banner_failed_to_load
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

## Ad gate. Dec 18 (user screenshot 6458: tapped WATCH AD, no ad
## played): the old v9 gate refused anyone without a linked Gmail,
## so a Guest — his normal phone state while Google/Facebook login
## is still being fixed — could NEVER watch an ad; the tap just
## failed. A guest already has an anonymous identity (that IS the
## registration), and every ad here is on an explicit tap or the
## result-window exit, so ads are allowed for guests too. Real ad
## first; no-fill/timeout falls back to the labelled simulated ad.
func _ads_allowed() -> bool:
	return true

## Dec 18: a bought NO ADS hour (shop, 100,000 coins) suppresses
## FORCED ads — banners and interstitials, including the Win/Lose
## X long ad (the caller still settles via interstitial_failed).
## Rewarded ads stay: the player taps those for a reward.
func _forced_ads_allowed() -> bool:
	return not Save.ad_free_active()

# ------------------------------------------------------------------ banner
## v10.1 match banner (user 2026-12-03): a small ad bar at the bottom
## of the MATCH screen only — the space the removed bottom player
## panel left. The old v10 "no banner anywhere" policy is narrowed,
## not dropped: the HOME screen still gets NO banner (show_home_banner
## below stays a no-op — the v9 home banner is not coming back).
## Same AdMob singleton + TEST-ID discipline as rewarded/interstitial
## (see ads_config.gd: BANNER_UNIT_ID is Google's test banner ID).
## The native view is anchored BOTTOM (AdPosition.Values.BOTTOM) in
## the 320x50 BANNER size — it sits in the ad-bar slot below the
## slider, never on the board, never over the slider or corner buttons.
## No fill / still loading: the match screen keeps its labelled
## "AD / Sponsored" placeholder visible, so the layout never has a
## hole — a labelled placeholder, never a fake ad.
func show_match_banner() -> bool:
	if not _forced_ads_allowed():
		return false
	# Dec 19 night crash-again (user v14.7: board shown, then the
	# app closes entering a match): this banner was the FIRST
	# native AdMob call of the session, 0.6 s after the board
	# appeared — MobileAds.initialize() is a synchronous Play
	# Services bind that already froze/killed this game on a
	# low-RAM phone once (Dec 7, home). A banner must never be
	# the thing that starts the SDK. It shows only when the SDK
	# is already running (started by an explicit rewarded tap or
	# the result-screen interstitial); until then the labelled
	# placeholder stays and ZERO native ad code runs at match
	# entry. Gameplay first, test-ID banner second.
	if not _sdk_initialized:
		return false
	_match_banner_wanted = true
	_banner_shown = true
	if not _is_plugin_live():
		# Editor/desktop/headless: no native plugin, so no fill —
		# the match screen keeps its placeholder. Still "shown"
		# (requested): the match flow and tests read _banner_shown.
		return true
	if _match_banner_view == null:
		_match_banner_view = AdView.new(AdsConfig.BANNER_UNIT_ID, AdSize.BANNER, AdPosition.Values.BOTTOM)
		_match_banner_view.ad_listener = _match_banner_listener
		_match_banner_loading = true
		_match_banner_view.load_ad(AdRequest.new())
	elif _match_banner_loaded:
		_match_banner_view.show()
	elif not _match_banner_loading:
		# A previous load failed (no fill) — retry for this match.
		_match_banner_loading = true
		_match_banner_view.load_ad(AdRequest.new())
	return true

## Hide the match banner: result screen, forfeit, back to home, exit.
## Hides (never destroys) the native view so the next match re-shows
## it without a reload. Safe to call when no banner was ever shown.
func hide_match_banner() -> void:
	_match_banner_wanted = false
	_banner_shown = false
	if _match_banner_view != null:
		_match_banner_view.hide()

## Dec 15 14:44 (user): VS ad even bigger — native format is
## now MEDIUM_RECTANGLE (300x250; the Poing plugin exposes it
## in AdSize and AdMob banner units serve it), matching the
## 600x500 reserved slot in vs_pairing.gd. LIMITATION, exact:
## the plugin anchors native ads only to 9 fixed positions
## (TOP/BOTTOM/LEFT/RIGHT/corners/CENTER) with NO custom offset,
## so the native view CANNOT sit exactly in the lower reserved
## slot — CENTER (kept) puts the 300x250 mid-screen over the
## emblem/chest area, BOTTOM would cover the board + BMS
## CARROM footer. Exact slot placement needs a plugin fork /
## custom native view before release; do not claim the slot
## position for the native ad until then. The screenshot shows
## the intended reserved slot/placeholder. No fill / headless
## keeps the labelled placeholder. Same gate + test IDs.
func show_vs_banner() -> bool:
	if not _forced_ads_allowed():
		return false
	# Same Dec 19 night rule as show_match_banner: the VS banner
	# never starts the native SDK either — placeholder until an
	# explicit ad use has initialized it.
	if not _sdk_initialized:
		return false
	_vs_banner_wanted = true
	if not _is_plugin_live():
		return true
	if _vs_banner_view == null:
		_vs_banner_view = AdView.new(AdsConfig.BANNER_UNIT_ID, AdSize.MEDIUM_RECTANGLE, AdPosition.Values.BOTTOM) # Dec 16 (user): ad DOWN at the bottom, never over the VS names
		_vs_banner_view.ad_listener = _vs_banner_listener
		_vs_banner_loading = true
		_vs_banner_view.load_ad(AdRequest.new())
	elif _vs_banner_loaded:
		_vs_banner_view.show()
	elif not _vs_banner_loading:
		_vs_banner_loading = true
		_vs_banner_view.load_ad(AdRequest.new())
	return true

## Hide the VS ad window (board opens, back, cancel). Hides,
## never destroys — the next VS search re-shows it.
func hide_vs_banner() -> void:
	_vs_banner_wanted = false
	if _vs_banner_view != null:
		_vs_banner_view.hide()

func _on_vs_banner_loaded() -> void:
	_vs_banner_loading = false
	if not _vs_banner_wanted:
		if _vs_banner_view != null:
			_vs_banner_view.hide()
		return
	_vs_banner_loaded = true
	if _vs_banner_view != null:
		_vs_banner_view.show()
	vs_banner_loaded.emit()

func _on_vs_banner_failed_to_load(error: LoadAdError) -> void:
	_vs_banner_loading = false
	_vs_banner_loaded = false
	print("[Ads] VS banner failed to load: ", error.message)
	vs_banner_failed_to_load.emit()

## The native banner loaded — show it over the ad-bar slot and tell
## the match screen to hide its placeholder. A load that arrives
## after a hide is stale: hide the view again, never show it over a
## later screen (same guard as the rewarded stale-load rule).
func _on_match_banner_loaded() -> void:
	_match_banner_loading = false
	if not _match_banner_wanted:
		if _match_banner_view != null:
			_match_banner_view.hide()
		return
	_match_banner_loaded = true
	if _match_banner_view != null:
		_match_banner_view.show()
	print("[Ads] Match banner loaded (TEST ID).")
	match_banner_loaded.emit()

## No fill on the native banner — nothing to show, and nothing to
## fake: the match screen keeps its labelled placeholder visible.
func _on_match_banner_failed_to_load(error: LoadAdError) -> void:
	_match_banner_loading = false
	_match_banner_loaded = false
	print("[Ads] Match banner failed to load: ", error.message)
	match_banner_failed_to_load.emit()

## v10 ads: NO banner on the home screen (policy, from the reference
## study §4 — the v9 home banner was removed with the v10 real-ads
## wiring and stays removed). Deprecated no-op kept only so old
## callers and tests keep compiling; it never shows anything.
func show_home_banner() -> void:
	print("[Ads] No banner ads on home (policy) — show_home_banner is a no-op.")

func hide_home_banner() -> void:
	pass

# ---------------------------------------------------------------- rewarded

var _last_rewarded_msec := 0
var _last_interstitial_msec := 0

func show_rewarded(reason: String) -> void:
	# Dec 16 freeze hardening: double-tap guard. A second tap
	# while a rewarded load/show is in flight used to issue a
	# second native load and stack two full-screen ads (native
	# crash/ANR shape). Ignore re-entry for 1.5 s.
	if Time.get_ticks_msec() - _last_rewarded_msec < 1500:
		# Dec 17 (user stuck on Lose page): a silently-dropped
		# request left the caller "busy" forever and its X dead.
		# Every request now settles: earned OR failed, always.
		rewarded_failed.emit.call_deferred(reason)
		return
	_last_rewarded_msec = Time.get_ticks_msec()
	# Rewarded ads only on an explicit tap (Dec 18: guests too).
	if not _ads_allowed():
		rewarded_failed.emit(reason)
		return
	# v10.5 lazy Ads init: the SDK starts on this first ad use
	# (never at startup/home — the same Play Services bind that
	# froze the Dec 7 launch). Idempotent; the home warm_up call
	# is gone, so this is the init point for rewarded ads.
	initialize_sdk()
	_rewarded_reason = reason
	if _simulated or not _is_plugin_live():
		_simulate_rewarded()
		return
	# v10 ads: fresh real request — no outcome settled yet, no reward
	# earned yet, and this load is the valid one (a late load from an
	# earlier request is ignored in _on_rewarded_loaded).
	_rewarded_earned_this_show = false
	_rewarded_settled = false
	_rewarded_load_valid = true
	RewardedAdLoader.new().load(AdsConfig.REWARDED_UNIT_ID, AdRequest.new(), _rewarded_load_cb)
	_arm_load_timeout("rewarded")

func _simulate_rewarded() -> void:
	rewarded_started.emit(_rewarded_reason)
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
	_interstitial_in_flight = false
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
	_disarm_timeout("rewarded")
	# v10 ads: a load that arrives after its request already timed out
	# or fell back is stale — destroy it, never show it over a later
	# screen.
	if not _rewarded_load_valid:
		ad.destroy()
		return
	_rewarded_ad = ad
	_rewarded_ad.full_screen_content_callback = _rewarded_content_cb
	rewarded_started.emit(_rewarded_reason)
	_rewarded_ad.show(_rewarded_listener)

## v10 ads: a real rewarded ad that fails to load (no fill) falls back
## to the clearly-labelled simulated ad instead of failing the reward
## outright — the player can still earn, and the chrome says
## SIMULATED TEST AD. A stale failure (after a fallback/timeout
## already settled the request) is ignored.
func _on_rewarded_failed_to_load(error: LoadAdError) -> void:
	_disarm_timeout("rewarded")
	if not _rewarded_load_valid:
		return
	_rewarded_load_valid = false
	print("[Ads] Rewarded failed to load: ", error.message)
	_fallback_to_simulated_rewarded()

## v10 ads: the no-fill fallback. Marks the real request settled so a
## late real callback can never emit a second outcome, then plays the
## labelled simulated ad (which grants only on completion, never on
## early close — same contract as the headless path).
func _fallback_to_simulated_rewarded() -> void:
	_rewarded_settled = true
	print("[Ads] Real rewarded ad unavailable — labelled simulated ad instead, for: ", _rewarded_reason)
	_simulate_rewarded()

func _on_user_earned_reward(_item: RewardedItem) -> void:
	# v10 ads: this is the ONLY real-path event that grants a reward.
	_rewarded_earned_this_show = true
	if _rewarded_settled:
		return
	_rewarded_settled = true
	rewarded_earned.emit(_rewarded_reason, false)

func _on_rewarded_dismissed() -> void:
	if _rewarded_ad:
		_rewarded_ad.destroy()
		_rewarded_ad = null
	# v10 ads: the player closed the real ad WITHOUT earning (or the
	# SDK dismissed it with no reward) — no grant. The caller shows
	# its retry path. Without this, Coin Rewards would sit on
	# "Pending..." forever after an early close on a real phone.
	if _rewarded_earned_this_show or _rewarded_settled:
		return
	_rewarded_settled = true
	rewarded_failed.emit(_rewarded_reason)

func _on_rewarded_show_failed(_err: AdError) -> void:
	if _rewarded_settled:
		return
	_rewarded_load_valid = false
	print("[Ads] Rewarded failed to show — labelled simulated ad instead.")
	_fallback_to_simulated_rewarded()

# ------------------------------------------------------------ interstitial

## Dec 16 (user): closing the Win/Lose window ALWAYS shows a long
## interstitial first, every time — bypasses the every-3rd-match
## counter (if ads are not allowed interstitial_failed fires so
## the caller exits instead of trapping).
func show_interstitial_always() -> bool:
	return _show_interstitial(true)

func maybe_show_interstitial() -> bool:
	return _show_interstitial(false)

func _show_interstitial(force: bool) -> bool:
	if _interstitial_in_flight:
		# Dec 17: never stack a second one — but a forced (X-exit)
		# request must still settle, or the caller waits forever
		# on a stale in-flight flag. Report failed; caller exits.
		if force:
			interstitial_failed.emit.call_deferred()
		return true
	if Time.get_ticks_msec() - _last_interstitial_msec < 1500:
		if force:
			# X tapped right after another ad: still must not close
			# free, but also must not trap — report failed, caller exits.
			interstitial_failed.emit.call_deferred()
			return true
		return false
	_last_interstitial_msec = Time.get_ticks_msec()
	# Policy: only after every 3rd match (Dec 18: guests too).
	# The counter gate is checked here (not only in the caller), so any
	# caller is safe — the modulo makes this "every 3rd match" at the
	# Ads layer itself, not just in match.gd's result screen. The counter
	# resets to 0 on the first v9 launch (Save.ads_policy_version
	# migration), so a returning player gets three full v9 matches
	# before the first interstitial.
	if not _forced_ads_allowed():
		if force:
			interstitial_failed.emit.call_deferred()
			return true
		return false
	if not force and Save.interstitial_counter % AdsConfig.INTERSTITIAL_EVERY_N_MATCHES != 0:
		return false
	_interstitial_in_flight = true
	# v10.5 lazy Ads init (same as show_rewarded): the SDK starts
	# on this first interstitial use, never at startup/home.
	initialize_sdk()
	# Loads + shows one interstitial. Returns true if an ad was attempted.
	if _simulated or not _is_plugin_live():
		print("[Ads] Simulated interstitial (editor/desktop).")
		_simulate_interstitial(3.0 if force else 1.0)
		return true
	if _interstitial_ad:
		interstitial_started.emit()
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

func _simulate_interstitial(duration_sec := 1.0) -> void:
	interstitial_started.emit()
	_sim_interstitial_done = false
	# v9 rewards: the simulated interstitial shows the ad-player
	# chrome too. The 1.0 s length is unchanged. A still-pending
	# timer from an earlier show is freed first (same rapid re-show
	# hazard as the rewarded path above).
	_show_sim_chrome("interstitial", duration_sec)
	if _sim_interstitial_timer:
		_sim_interstitial_timer.queue_free()
		_sim_interstitial_timer = null
	var t := Timer.new()
	_sim_interstitial_timer = t
	t.wait_time = duration_sec
	t.one_shot = true
	t.timeout.connect(func() -> void:
		if _sim_interstitial_done:
			return
		_sim_interstitial_done = true
		_interstitial_in_flight = false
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
	_disarm_timeout("interstitial")
	_interstitial_ad = ad
	_interstitial_ad.full_screen_content_callback = _interstitial_content_cb
	# F12: an on-demand load (maybe_show_interstitial with no preloaded
	# ad) is shown now that it has arrived. A warm_up() preload leaves
	# _interstitial_show_pending false and just stays preloaded.
	if _interstitial_show_pending:
		_interstitial_show_pending = false
		interstitial_started.emit()
		_interstitial_ad.show()

func _on_interstitial_failed_to_load(error: LoadAdError) -> void:
	_disarm_timeout("interstitial")
	print("[Ads] Interstitial failed to load: ", error.message)
	# Dec 18 bug: a PRELOAD failure (after the exit ad dismissed,
	# _on_interstitial_dismissed preloads the next) fell back to a
	# simulated interstitial nobody asked for, popping over the
	# next screen. Only a requested show falls back; a preload
	# failure just leaves nothing preloaded.
	if not _interstitial_show_pending and not _interstitial_in_flight:
		return
	_interstitial_show_pending = false
	# v10 ads: no fill — fall back to our own labelled simulated
	# interstitial (close X always visible) instead of failing.
	_fallback_to_simulated_interstitial()

## v10 ads: the no-fill fallback for interstitials. The simulated
## chrome closes with interstitial_closed, exactly like a real ad
## dismiss — the match flow continues either way.
func _fallback_to_simulated_interstitial() -> void:
	print("[Ads] Real interstitial unavailable — labelled simulated interstitial instead.")
	_simulate_interstitial()

func _on_interstitial_dismissed() -> void:
	_interstitial_in_flight = false
	if _interstitial_ad:
		_interstitial_ad.destroy()
		_interstitial_ad = null
	interstitial_closed.emit()
	_preload_interstitial()

func _on_interstitial_show_failed(_err: AdError) -> void:
	if _interstitial_ad:
		_interstitial_ad.destroy()
		_interstitial_ad = null
	if not _interstitial_in_flight:
		return # stale show-failure, nobody is waiting on this slot
	# v10 ads: the loaded ad could not be shown — fall back to our own
	# labelled simulated interstitial instead of dropping the slot.
	_fallback_to_simulated_interstitial()

# ------------------------------------------------------------------ timers

func _arm_load_timeout(kind: String) -> void:
	_disarm_timeout(kind)
	var t := Timer.new()
	_load_timeouts[kind] = t
	# Dec 18: 6 s, not 10 — a tap with nothing on screen for 10 s
	# reads as a dead button; the labelled simulated fallback must
	# start promptly when the real ad has no fill.
	t.wait_time = 6.0
	t.one_shot = true
	t.timeout.connect(func() -> void:
		_load_timeouts.erase(kind)
		t.queue_free()
		print("[Ads] Load timed out: ", kind)
		if kind == "rewarded":
			# v10 ads: a load that never arrives is a no-fill — fall
			# back to the labelled simulated ad. Invalidate the load
			# so a late arrival is destroyed, never shown.
			_rewarded_load_valid = false
			_fallback_to_simulated_rewarded()
		else:
			# F12: an on-demand interstitial load that times out must
			# not show a later-arriving ad for a stale request.
			_interstitial_show_pending = false
			_fallback_to_simulated_interstitial())
	add_child(t)
	t.start()

func _disarm_timeout(kind := "") -> void:
	if kind == "":
		for k in _load_timeouts.keys():
			_disarm_timeout(k)
		return
	var t: Timer = _load_timeouts.get(kind)
	if t != null and is_instance_valid(t):
		t.queue_free()
	_load_timeouts.erase(kind)
