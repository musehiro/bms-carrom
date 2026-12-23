extends Node
## Dec 23 v14.25 TikTok-style preload verify (user): preload/cache
## ads while the menu is idle (minimal 1 GB phones too), instant
## WATCH AD / result HOME from cache, next-match art warmed in
## background, never heavy-load mid-match, only visible runs.
## godot --headless --path . res://tests/dec23_preload_verify.tscn
var _pass := 0
var _fail := 0

func _check(nm: String, ok: bool, detail: String = "") -> void:
	if ok:
		_pass += 1
		print("PASS: ", nm)
	else:
		_fail += 1
		print("FAIL: ", nm, " ", detail)

func _read(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	return f.get_as_text() if f != null else ""

func _ready() -> void:
	_run()

func _run() -> void:
	var main_src := _read("res://scripts/main.gd")
	var ads_src := _read("res://scripts/ads.gd")
	var tp_src := _read("res://scripts/threaded_preload.gd")
	# --- ads.gd policy / match gate / expiry (source) ---
	_check("ads preload policy api", ads_src.contains("func set_preload_policy(minimal: bool)"))
	_check("ads match started/ended api", ads_src.contains("func on_match_started()") and ads_src.contains("func on_match_ended()"))
	_check("ads match-active preload gate", ads_src.contains("if _match_active:") and ads_src.count("_preload_deferred = true") >= 3)
	_check("ads 50min max age", ads_src.contains("PRELOAD_MAX_AGE_MSEC := 50 * 60 * 1000"))
	_check("ads stale drop wired", ads_src.count("_drop_stale_preloads()") >= 4)
	_check("ads minimal frees interstitial only", ads_src.contains("if _preload_minimal and _preloaded_interstitial != null:"))
	_check("ads single-flight kept", ads_src.contains("_preload_rewarded_token") and ads_src.contains("never run two native full-screen loads at once"))
	# --- main.gd scheduling (source) ---
	_check("no once-per-session gate", not main_src.contains("_ads_preload_scheduled"))
	_check("ads timer in-flight guard", main_src.contains("_ads_preload_timer_pending"))
	_check("ads preload minimal 6s other 3s", main_src.contains("6.0 if _ram_tier() == \"minimal\" else 3.0"))
	_check("ads preload no minimal skip", not main_src.contains("no preload at all") and not main_src.contains("create_timer(30.0)"))
	_check("ads preload guards entry/match/login", main_src.contains("if _entry != null or _match != null or Accounts.is_login_pending():"))
	_check("ads policy set from tier", main_src.count("Ads.set_preload_policy(_ram_tier() == \"minimal\")") >= 2)
	_check("page preload minimal 10s other 5s", main_src.contains("10.0 if _ram_tier() == \"minimal\" else 5.0"))
	_check("page preload no minimal skip", not main_src.contains("never on minimal-RAM"))
	_check("next-match paths helper", main_src.contains("func _next_match_preload_paths() -> Array:"))
	_check("match entry gate wired", main_src.contains("Ads.on_match_started()"))
	_check("match exit ended + delayed preload", main_src.contains("Ads.on_match_ended()") and main_src.contains("create_timer(2.5)"))
	_check("login re-warm minimal next-match only", main_src.contains("minimal re-warms ONLY"))
	# --- threaded preload discard (source) ---
	_check("threaded ignore-on-release", tp_src.contains("_ignored[path] = true") and tp_src.contains("func ignored_count()"))
	# --- version ---
	var presets := _read("res://export_presets.cfg")
	_check("version 14.26/166", presets.contains("version/code=166") and presets.contains("version/name=\"14.26\""))
	# --- pure freshness helper ---
	var ads_script = load("res://scripts/ads.gd")
	var now := 100000000
	_check("fresh now", ads_script.preload_is_fresh(now, now))
	_check("fresh 49min", ads_script.preload_is_fresh(now - 49 * 60 * 1000, now))
	_check("fresh boundary 50min", ads_script.preload_is_fresh(now - 50 * 60 * 1000, now))
	_check("stale 51min", not ads_script.preload_is_fresh(now - 51 * 60 * 1000, now))
	_check("stale never loaded", not ads_script.preload_is_fresh(0, now))
	_check("stale future stamp", not ads_script.preload_is_fresh(now + 1000, now))
	# --- Ads policy / match gate state (headless simulated) ---
	var saved_starts: Dictionary = Ads._preload_load_starts.duplicate()
	Ads._preloaded_rewarded = RewardedAd.new(990001)
	Ads._preloaded_rewarded_at_msec = Time.get_ticks_msec()
	Ads._preloaded_interstitial = InterstitialAd.new(990002)
	Ads._preloaded_interstitial_at_msec = Time.get_ticks_msec()
	Ads.set_preload_policy(true)
	Ads.on_match_started()
	_check("minimal match start frees interstitial", Ads._preloaded_interstitial == null)
	_check("minimal match start keeps rewarded", Ads._preloaded_rewarded != null)
	_check("match active flag", Ads._match_active)
	Ads.on_match_started() # idempotent (5 creation sites + fallback)
	_check("match started idempotent", Ads._match_active and Ads._preloaded_rewarded != null)
	Ads.preload_ads() # mid-match: must defer, never load
	_check("mid-match preload defers", Ads._preload_deferred)
	_check("mid-match preload starts no load", Ads._preload_load_starts == saved_starts)
	Ads.on_match_ended()
	_check("match end clears gate", not Ads._match_active)
	_check("match end flushes deferred", not Ads._preload_deferred)
	# Non-minimal keeps both cached ads at match start.
	Ads._preloaded_interstitial = InterstitialAd.new(990003)
	Ads._preloaded_interstitial_at_msec = Time.get_ticks_msec()
	Ads.set_preload_policy(false)
	Ads.on_match_started()
	_check("non-minimal keeps interstitial", Ads._preloaded_interstitial != null)
	_check("non-minimal keeps rewarded", Ads._preloaded_rewarded != null)
	Ads.on_match_ended()
	# Stale cached ads are dropped, fresh ones kept.
	Ads._preloaded_rewarded_at_msec = Time.get_ticks_msec() - 51 * 60 * 1000
	Ads._drop_stale_preloads()
	_check("stale rewarded dropped", Ads._preloaded_rewarded == null)
	_check("fresh interstitial kept", Ads._preloaded_interstitial != null)
	# Restore Ads state for any later test in this process.
	Ads._preloaded_interstitial = null
	Ads._preloaded_interstitial_at_msec = 0
	Ads._preloaded_rewarded_at_msec = 0
	Ads.set_preload_policy(false)
	Ads._match_active = false
	Ads._preload_deferred = false
	# --- threaded preload: released pending loads never cache ---
	var tp = load("res://scripts/threaded_preload.gd").new()
	tp.request(["res://art/home_user/chest.png"])
	tp.release_except([])
	var guard := 0
	while not tp.is_done() and guard < 600:
		tp.poll()
		guard += 1
		await get_tree().process_frame
	_check("released load not cached", tp.cached_count() == 0, str(tp.cached_count()))
	_check("ignored drained after poll", tp.ignored_count() == 0)
	var tp2 = load("res://scripts/threaded_preload.gd").new()
	tp2.request(["res://art/home_user/gem_bonus.png"])
	tp2.release_except([])
	tp2.request(["res://art/home_user/gem_bonus.png"]) # wanted again
	guard = 0
	while not tp2.is_done() and guard < 600:
		tp2.poll()
		guard += 1
		await get_tree().process_frame
	_check("re-requested load caches", tp2.cached_count() == 1, str(tp2.cached_count()))
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
