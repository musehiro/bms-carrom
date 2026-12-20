extends Node

## v10.1 match ad bar tests (W7): the REAL Google test banner wired
## into the match screen's bottom ad bar (user 2026-12-03: "put a
## small ad there, like an ad bar, the way the small ad used to come
## before"). Phases:
##   1. IDs: BANNER_UNIT_ID is Google's TEST banner ID
##      (ca-app-pub-3940256099942544/6300978111) — never a real
##      publisher ID — and a different unit from rewarded/interstitial;
##      AdSize.BANNER is 320x50.
##   2. Gate: no account -> show_match_banner() refuses (zero ads
##      before registration, same gate as rewarded/interstitial);
##      with an account -> it requests the banner. Headless has no
##      native plugin, so there is no fill: _match_banner_loaded
##      stays false and the labelled placeholder stays visible.
##   3. Home still gets NO banner: show_home_banner() is a no-op and
##      never sets _banner_shown.
##   4. Match enter: a MatchScreen shows the banner on _ready and
##      keeps the labelled AD / Sponsored placeholder visible (no
##      fill headless); the ad bar still sits at the very bottom
##      (y 1206..1264), below the slider and the control row.
##   5. Match end: _show_result() hides the banner (it must never
##      sit over the result popup) and restores the placeholder.
##   6. Rematch: a fresh MatchScreen shows the banner again.
##   7. Cancel: an online match that never started routes through
##      _cancel_unstarted_match and hides the banner too.
## Run headless:
##   godot --headless --path . res://tests/match_ad_bar_test.tscn
## Exit 0 = all pass, 1 = any fail.

const SAVE_PATH := "user://bms_carrom_save.cfg"
const TEST_BANNER_ID := "ca-app-pub-3940256099942544/6300978111"
const TEST_PUBLISHER := "3940256099942544"

var _passed := 0
var _failed := 0
var _failures: Array = []
var _saved_cfg := ""
var _had_save := false
var _done := false
var _orig_name := ""
var _orig_coins := 0

func _ready() -> void:
	_had_save = FileAccess.file_exists(SAVE_PATH)
	if _had_save:
		_saved_cfg = FileAccess.get_file_as_string(SAVE_PATH)
	_orig_name = String(Save.player_name)
	_orig_coins = int(Save.coins)
	_run()

func _process(delta: float) -> void:
	if _done:
		return

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame

func _check(test_name: String, cond: bool, detail: String = "") -> void:
	if cond:
		_passed += 1
		print("PASS: ", test_name)
	else:
		_failed += 1
		_failures.append(test_name)
		print("FAIL: ", test_name, (" — " + detail if detail != "" else ""))

func _all_label_texts(n: Node, out: Array) -> void:
	if n is Label:
		out.append(String((n as Label).text))
	for c in n.get_children():
		_all_label_texts(c, out)

func _run() -> void:
	print("=== BMS Carrom v10.1 match ad bar tests ===")
	get_window().size = Vector2i(720, 1280)
	await _frames(5)
	Save.player_name = "BMS"
	Save.coins = 1000
	Save.save()
	# ---- 1: TEST banner ID only ----
	_check("adbar ids: banner unit is the Google test banner ID", AdsConfig.BANNER_UNIT_ID == TEST_BANNER_ID, AdsConfig.BANNER_UNIT_ID)
	_check("adbar ids: banner publisher is the Google test publisher", AdsConfig.BANNER_UNIT_ID.contains(TEST_PUBLISHER))
	_check("adbar ids: banner is not a real publisher ID", not AdsConfig.BANNER_UNIT_ID.contains("ca-app-pub-") or AdsConfig.BANNER_UNIT_ID.begins_with("ca-app-pub-3940256099942544/"))
	_check("adbar ids: banner differs from rewarded/interstitial", AdsConfig.BANNER_UNIT_ID != AdsConfig.REWARDED_UNIT_ID and AdsConfig.BANNER_UNIT_ID != AdsConfig.INTERSTITIAL_UNIT_ID)
	_check("adbar ids: BANNER size is 320x50", AdSize.BANNER.width == 320 and AdSize.BANNER.height == 50, "%dx%d" % [AdSize.BANNER.width, AdSize.BANNER.height])
	# ---- 2: registration gate + headless no-fill ----
	Ads.hide_match_banner()
	# Dec 19 night crash-again: the banner never initializes the
	# native SDK (that first native call at match entry is the
	# crash suspect) — refused, placeholder stays, SDK untouched.
	Ads._sdk_initialized = false
	_check("adbar gate: banner refused while SDK uninitialized", not Ads.show_match_banner() and not Ads._banner_shown)
	_check("adbar gate: banner did NOT initialize the SDK", not Ads._sdk_initialized)
	_check("adbar gate: vs banner also refuses + does not init", not Ads.show_vs_banner() and not Ads._sdk_initialized)
	Ads.initialize_sdk() # explicit ad use starts it (simulated here)
	_check("adbar gate: banner requested once SDK is running", Ads.show_match_banner() and Ads._banner_shown)
	_check("adbar headless: no native view without the Android plugin", Ads._match_banner_view == null)
	_check("adbar headless: no fill, so not loaded", not Ads._match_banner_loaded)
	Ads.hide_match_banner()
	_check("adbar hide: banner down after hide", not Ads._banner_shown)
	# ---- 3: home still gets NO banner ----
	Ads.show_home_banner()
	_check("adbar home: show_home_banner is still a no-op", not Ads._banner_shown)
	Ads.hide_home_banner()
	_check("adbar home: hide_home_banner is a harmless no-op", not Ads._banner_shown)
	# ---- 4: match enter shows the banner, placeholder stays ----
	var m := MatchScreen.new()
	m.setup("solo", 0, 0, "Medium Bot", 2, null, 1)
	add_child(m)
	await _frames(5)
	# Dec 19 lag/crash: banner native init deferred 0.6s off the
	# match-entry frame (placeholder up meanwhile).
	_check("adbar enter: banner not inited on entry frame", not Ads._banner_shown)
	await get_tree().create_timer(0.8).timeout
	_check("adbar enter: banner shown when the match enters the board", Ads._banner_shown)
	var ad = m.get("_ad_bar")
	_check("adbar enter: ad bar exists", ad != null)
	if ad != null:
		_check("adbar enter: ad bar still at the very bottom (1206..1264)", ad.offset_top == -74.0 and ad.offset_bottom == -16.0, "t=%s b=%s" % [str(ad.offset_top), str(ad.offset_bottom)])
		var ph = m.get("_ad_placeholder")
		_check("adbar enter: placeholder node exists", ph != null)
		if ph != null:
			_check("adbar enter: placeholder visible while no fill", ph.visible)
			var texts: Array = []
			_all_label_texts(ph, texts)
			_check("adbar enter: placeholder is labelled AD / Sponsored", texts.has("AD") and texts.has("Sponsored"), str(texts))
		var slider = m.get("_striker_slider")
		var row = m.get("_control_row")
		if slider != null and row != null:
			_check("adbar enter: ad bar sits below the slider strip", 1280.0 + (ad as Control).offset_top > slider.offset_bottom, "ad_top=%s slider=%s" % [str(1280.0 + ad.offset_top), str(slider.offset_bottom)])
			_check("adbar enter: ad bar sits below the control row", 1280.0 + (ad as Control).offset_top > 1280.0 + row.offset_bottom, "ad=%s row=%s" % [str(1280.0 + ad.offset_top), str(1280.0 + row.offset_bottom)])
	# ---- 5: result hides the banner, placeholder comes back ----
	m._show_result()
	await _frames(3)
	_check("adbar result: banner hidden on the result screen", not Ads._banner_shown)
	var ph2 = m.get("_ad_placeholder")
	_check("adbar result: placeholder restored on the result screen", ph2 != null and ph2.visible)
	_check("adbar result: match reports a result", m.result_shown)
	m.queue_free()
	await _frames(3)
	# ---- 6: a fresh match shows the banner again ----
	var m2 := MatchScreen.new()
	m2.setup("solo", 0, 0, "Medium Bot", 2, null, 1)
	add_child(m2)
	await get_tree().create_timer(0.8).timeout
	_check("adbar rematch: banner shown again on a fresh match", Ads._banner_shown)
	m2.queue_free()
	await _frames(3)
	Ads.hide_match_banner()
	# ---- 7: an online match that never started cancels + hides ----
	var m3 := MatchScreen.new()
	m3.setup("online", 0, 0, "Ghost Opp", 2, null, 1)
	add_child(m3)
	await get_tree().create_timer(0.8).timeout
	_check("adbar cancel: banner shown on the online match enter", Ads._banner_shown)
	m3._show_result()
	await _frames(3)
	_check("adbar cancel: no-start cancel hides the banner", not Ads._banner_shown)
	_check("adbar cancel: cancel path ran (no-start cancelled)", m3.get("_no_start_cancelled") == true)
	m3.queue_free()
	await _frames(3)
	Ads.hide_match_banner()
	_finish()

func _finish() -> void:
	if _done:
		return
	Save.player_name = _orig_name
	Save.coins = _orig_coins
	Save.account_gmail = ""
	Save.save()
	if _had_save:
		var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		if f:
			f.store_string(_saved_cfg)
			f.close()
		Save.load_save()
	elif FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(SAVE_PATH)
		Save.load_save()
	_done = true
	print("=== v10.1 match ad bar: %d passed, %d failed ===" % [_passed, _failed])
	for f in _failures:
		print("FAIL: ", f)
	get_tree().quit(0 if _failed == 0 else 1)
