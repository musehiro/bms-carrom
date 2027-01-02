extends Node
## Jan 2 (user): ad preload REMOVED. Background preload after a
## win bypassed ads_preload=false (result timer, slot settle,
## shop timer) and its native load landing on home+wheel exited
## the game. Ads must load ONLY on demand and still play.
## godot --headless --path . res://tests/jan02_no_ad_preload_verify.tscn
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
	var ads_src := _read("res://scripts/ads.gd")
	var main_src := _read("res://scripts/main.gd")
	var shop_src := _read("res://scripts/shop_dec12.gd")
	var rf_src := _read("res://scripts/remote_flags.gd")
	_check("no preload call in main", not main_src.contains("Ads.preload_ads()"))
	_check("no preload call in shop", not shop_src.contains("Ads.preload_ads()"))
	_check("no home ads scheduler", not main_src.contains("_schedule_ads_preload"))
	_check("preload_ads is no-op drop", ads_src.contains("preload removed — permanent no-op"))
	_check("no native preload loaders left",
		not ads_src.contains("RewardedAdLoader.new().load(AdsConfig.REWARDED_UNIT_ID, AdRequest.new(), cb)\n\t\treturn")
		and ads_src.count("AdLoader.new().load") == 2,
		str(ads_src.count("AdLoader.new().load")))
	_check("server flag cannot re-enable", rf_src.contains("ads_preload = false"))
	_check("on-demand loaders kept",
		ads_src.contains("func _start_rewarded_slot()")
		and ads_src.contains("func _start_interstitial_slot("))

	# Behaviour: even with plugin forced live, preload starts
	# zero native loads and drops anything cached.
	Ads._force_plugin_live_for_test = true
	Ads._preload_load_starts = {"rewarded": 0, "interstitial": 0}
	Ads._preloaded_rewarded = RewardedAd.new(990101)
	Ads._preloaded_interstitial = InterstitialAd.new(990102)
	Ads._preload_deferred = true
	Ads.preload_ads()
	Ads._preload_ads_round()
	Ads.warm_up()
	_check("preload starts no native load",
		int(Ads._preload_load_starts["rewarded"]) == 0
		and int(Ads._preload_load_starts["interstitial"]) == 0,
		str(Ads._preload_load_starts))
	_check("preload drops cached ads",
		Ads._preloaded_rewarded == null and Ads._preloaded_interstitial == null)
	_check("preload never deferred", not Ads._preload_deferred)
	Ads._force_plugin_live_for_test = false

	# Ads still play on demand (simulated off-Android): rewarded
	# earns once, two-slot interstitial closes once, and neither
	# settle starts a preload load.
	Ads._simulated = true
	Ads._last_rewarded_msec = -10000
	Ads._last_interstitial_msec = -10000
	Save.ad_free_until = 0
	var earned := [0]
	Ads.rewarded_earned.connect(func(_r: String, _s: bool) -> void: earned[0] += 1)
	Ads.show_rewarded("jan02_test", 1)
	await get_tree().create_timer(1.6).timeout
	_check("rewarded ad still plays on demand", earned[0] == 1, str(earned[0]))
	var closed := [0]
	Ads.interstitial_closed.connect(func() -> void: closed[0] += 1)
	Ads.show_interstitial_always(2)
	await get_tree().create_timer(7.0).timeout
	_check("two interstitials still play on demand", closed[0] == 1, str(closed[0]))
	_check("settle starts no preload",
		int(Ads._preload_load_starts["rewarded"]) == 0
		and int(Ads._preload_load_starts["interstitial"]) == 0,
		str(Ads._preload_load_starts))
	print("RESULT %d/%d" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
