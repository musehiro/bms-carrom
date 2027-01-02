extends Node
## Jan 2 (user phone, v14.54): install -> enter -> wheel -> spin
## -> game exited as the wheel landed. Cause: landing emitted
## ad_requested -> Ads.maybe_show_interstitial(); on a fresh
## session that stacked first native SDK init + on-demand
## interstitial load/show on home+wheel+particles. The free
## daily spin is ad-free by design. Verify: landing grants the
## prize, starts NO interstitial, does NOT init the ad SDK, and
## no source path wires the wheel to an ad. Ads elsewhere
## (rewarded taps, result exit) are covered by
## jan02_no_ad_preload_verify.
## godot --headless --path . res://tests/jan02_wheel_spin_no_ad_verify.tscn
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
	var lucky_src := _read("res://scripts/lucky_shot.gd")
	var main_src := _read("res://scripts/main.gd")
	_check("wheel declares no ad signal", not lucky_src.contains("signal ad_requested"))
	_check("wheel emits no ad request", not lucky_src.contains("emit_signal(\"ad_requested\")"))
	_check("main wires no wheel ad", not main_src.contains("_lucky_shot.ad_requested"))
	_check("result ads untouched", main_src.contains("flow.ad_requested.connect"))

	# Behaviour: a real landing grants once and touches no ads.
	var orig_coins := Save.coins
	var orig_gems := Save.gems
	var orig_last := Save.last_lucky_spin_at
	var orig_claimed := Save.lucky_spins_claimed
	var orig_counter := Save.interstitial_counter
	Save.last_lucky_spin_at = 0
	Save.interstitial_counter = 3 # old path: cadence met, ad fired
	Ads._sdk_initialized = false
	Ads._interstitial_in_flight = false
	Ads._last_interstitial_msec = -10000
	var started := [0]
	Ads.interstitial_started.connect(func() -> void: started[0] += 1)
	var wheel := LuckyShot.new()
	add_child(wheel)
	wheel.setup()
	await get_tree().process_frame
	wheel.land_on(2) # 5,000 coins wedge
	await get_tree().process_frame
	_check("landing grants prize", wheel.granted_coins == 5000 and Save.coins == orig_coins + 5000,
		"granted=%d coins=%d" % [wheel.granted_coins, Save.coins])
	_check("landing starts no interstitial", started[0] == 0 and not Ads._interstitial_in_flight)
	_check("landing does not init ad SDK", not Ads._sdk_initialized)
	_check("back enabled after landing", not wheel.back_button.disabled)
	wheel.queue_free()
	Save.coins = orig_coins
	Save.gems = orig_gems
	Save.last_lucky_spin_at = orig_last
	Save.lucky_spins_claimed = orig_claimed
	Save.interstitial_counter = orig_counter
	Save.save()
	print("RESULT %d/%d" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
