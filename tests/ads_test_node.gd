extends Node

## Ads gate test: Dec 18 guests watch ads too (user tap played
## nothing as guest); interstitial only after 3 completed matches.
## Phases:
##   1. No account (guest) -> show_rewarded earns (simulated),
##      show_home_banner does nothing.
##   2. Account set -> show_rewarded earns (simulated), interstitial
##      blocked at counter 1 and 2, allowed at counter 3.
##   3. Migration: a save with policy_version 0 + counter 5 loads as
##      counter 0 + version 9 (save file backed up + restored).
## Run headless: godot --headless --path . res://tests/ads_test.tscn

const SAVE_PATH := "user://bms_carrom_save.cfg"

var _passed := 0
var _failed := 0
var _failures: Array = []
var _earned := false
var _failed_sig := false
var _saved_cfg := ""
var _had_save := false
var _done := false

func _ready() -> void:
	Ads.rewarded_earned.connect(_on_earned)
	Ads.rewarded_failed.connect(_on_failed)
	_run()

func _check(test_name: String, cond: bool, detail: String = "") -> void:
	if cond:
		_passed += 1
		print("PASS: ", test_name)
	else:
		_failed += 1
		_failures.append(test_name)
		print("FAIL: ", test_name, (" — " + detail if detail != "" else ""))

func _on_earned(_reason: String, _simulated: bool) -> void:
	_earned = true

func _on_failed(_reason: String) -> void:
	_failed_sig = true

func _wait_for_condition(cond: Callable, timeout_sec: float) -> bool:
	var deadline := Time.get_unix_time_from_system() + timeout_sec
	while Time.get_unix_time_from_system() < deadline:
		if bool(cond.call()):
			return true
		await get_tree().create_timer(0.1).timeout
	return bool(cond.call())

func _run() -> void:
	print("=== BMS Carrom ads gate tests (v9) ===")
	# Back up the real save file.
	_had_save = FileAccess.file_exists(SAVE_PATH)
	if _had_save:
		_saved_cfg = FileAccess.get_file_as_string(SAVE_PATH)
	# --- Phase 1: no account ---
	Save.account_gmail = ""
	Save.save()
	_earned = false
	_failed_sig = false
	Ads._last_rewarded_msec = -10000 # Dec 20: 0 trips the 1.5s double-tap guard when the engine boots fast (flaky)
	Ads.show_rewarded("coins")
	var guest_got := await _wait_for_condition(func() -> bool: return _earned or _failed_sig, 5.0)
	_check("ads: guest rewarded earns (Dec 18)", guest_got and _earned and not _failed_sig)
	Ads.show_home_banner()
	_check("ads: home banner still no-op", not Ads._banner_shown)
	# --- Phase 2: account set ---
	Save.account_gmail = "test.player@gmail.com"
	Save.save()
	_earned = false
	_failed_sig = false
	Ads._last_rewarded_msec = -10000 # Dec 20: 0 trips the 1.5s double-tap guard when the engine boots fast (flaky)
	Ads.show_rewarded("coins")
	var got := await _wait_for_condition(func() -> bool: return _earned or _failed_sig, 5.0)
	_check("ads: rewarded earns with account", got and _earned and not _failed_sig)
	Save.interstitial_counter = 1
	Ads._last_interstitial_msec = 0
	_check("ads: interstitial blocked at counter 1", not Ads.maybe_show_interstitial())
	Save.interstitial_counter = 2
	Ads._last_interstitial_msec = 0
	_check("ads: interstitial blocked at counter 2", not Ads.maybe_show_interstitial())
	Save.interstitial_counter = 3
	Ads._last_interstitial_msec = 0
	_check("ads: interstitial allowed at counter 3", Ads.maybe_show_interstitial())
	# --- Phase 2b: L9 — simulated-ad timers are freed after firing ---
	# The rewarded timer from Phase 2 above must already be gone.
	_check("L9: simulated rewarded timer freed after firing", Ads._rewarded_timer == null)
	var ads_kids := Ads.get_child_count()
	await get_tree().create_timer(1.5).timeout
	_check("L9: simulated interstitial timer freed after firing", Ads.get_child_count() == ads_kids - 1)
	# --- Phase 3: migration ---
	var cfg := ConfigFile.new()
	cfg.set_value("ads", "interstitial_counter", 5)
	cfg.set_value("ads", "policy_version", 0)
	cfg.save(SAVE_PATH)
	Save.load_save()
	_check("v9 ads: old save migrates counter to 0", Save.interstitial_counter == 0)
	_check("v9 ads: old save migrates policy to 9", Save.ads_policy_version == 9)
	_finish()

func _finish() -> void:
	# Restore the real save file (the test mutated coins/account/counter).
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
	print("=== ads gate tests: %d passed, %d failed ===" % [_passed, _failed])
	for f in _failures:
		print("FAIL: ", f)
	get_tree().quit(0 if _failed == 0 else 1)
