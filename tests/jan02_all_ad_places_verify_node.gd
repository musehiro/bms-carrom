extends Node
## Jan 2 (user phone): EVERY ad place froze/exited before the
## ad played, not only the wheel. Audit: 13 rewarded taps
## (shop, chest, coin-rewards x2, double-win, solo-win,
## win/lose x2 kinds, not-enough-coins, daily-bonus x3,
## broke, aim-assist, free-coins), result-exit interstitial
## x2, match banner, VS banner, home banner no-op. Shared
## shape at the Ads choke point: first ad of a session ran
## SDK init + native load in the tap's call stack; slot 2
## loaded in slot 1's dismiss frame; VS banner had no
## weak-phone gate; a banner load could run beside a
## full-screen load. Verify the staggered start, between-
## slot settle, banner gates/exclusivity, and cancel safety.
## godot --headless --path . res://tests/jan02_all_ad_places_verify.tscn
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
	# Source audit: every ad site still wired through Ads.
	var sites := {
		"res://scripts/shop_dec12.gd": "Ads.show_rewarded(",
		"res://scripts/chests.gd": "Ads.show_rewarded(",
		"res://scripts/coin_rewards.gd": "Ads.show_rewarded(",
		"res://scripts/match.gd": "Ads.show_match_banner()",
		"res://scripts/vs_pairing.gd": "Ads.show_vs_banner()",
		"res://scripts/main.gd": "Ads.show_interstitial_always(2)",
	}
	for path in sites:
		_check("ad site wired: " + path.get_file(),
			_read(path).contains(sites[path]))
	var ads_src := _read("res://scripts/ads.gd")
	_check("staggered start at choke point",
		ads_src.contains("func _defer_slot_start(")
		and ads_src.contains("FIRST_INIT_SETTLE_SEC")
		and ads_src.contains("BETWEEN_SLOTS_SETTLE_SEC"))
	_check("no direct slot start from show_rewarded",
		not ads_src.contains("\t_seq_remaining = _rew_remaining\n\t_start_rewarded_slot()"))
	_check("vs banner weak-phone gate",
		ads_src.contains("same weak-phone gate as match banner"))

	Ads._simulated = true
	Save.ad_free_until = 0

	# 1) First ad of session: init happens, load/show does NOT
	# start in the tap frame; it starts after the settle and
	# still earns exactly once.
	Ads._sdk_initialized = false
	Ads._last_rewarded_msec = -10000
	var started := [0]
	var earned := [0]
	Ads.rewarded_started.connect(func(_r: String) -> void: started[0] += 1)
	Ads.rewarded_earned.connect(func(_r: String, _s: bool) -> void: earned[0] += 1)
	Ads.show_rewarded("jan02_all_first", 1)
	_check("first ad: no show in tap frame",
		started[0] == 0 and not Ads._rewarded_showing)
	_check("first ad: sequence active (busy guards hold)",
		Ads._rewarded_active)
	_check("banner refused beside active rewarded",
		not Ads.show_match_banner() and not Ads.show_vs_banner())
	await get_tree().create_timer(2.4).timeout
	_check("first ad: plays after settle, earns once",
		started[0] == 1 and earned[0] == 1,
		"started=%d earned=%d" % [started[0], earned[0]])

	# 2) Cancel during the settle window: nothing loads,
	# nothing settles, no wedge.
	Ads._last_rewarded_msec = -10000
	Ads.show_rewarded("jan02_all_cancel", 1)
	Ads.cancel_sequence()
	await get_tree().create_timer(2.0).timeout
	_check("cancel during settle: no show, no earn",
		started[0] == 1 and earned[0] == 1 and not Ads._rewarded_active,
		"started=%d earned=%d" % [started[0], earned[0]])

	# 3) Two-slot exit interstitial: both slots play, closed
	# once, and slot 2 waits out the between-slot settle
	# (0.35 start + 3.0 slot + 0.6 settle + 3.0 slot = 6.95s).
	Ads._last_interstitial_msec = -10000
	var closed := [0]
	Ads.interstitial_closed.connect(func() -> void: closed[0] += 1)
	var t0 := Time.get_ticks_msec()
	Ads.show_interstitial_always(2)
	await get_tree().create_timer(5.0).timeout
	_check("exit ads: not closed early (slot 2 settled, not stacked)",
		closed[0] == 0)
	await get_tree().create_timer(3.5).timeout
	var elapsed := float(Time.get_ticks_msec() - t0) / 1000.0
	_check("exit ads: both play, closed once",
		closed[0] == 1 and elapsed >= 6.8,
		"closed=%d elapsed=%.2f" % [closed[0], elapsed])

	# 4) Weak-phone banner gates: VS + match both refuse,
	# placeholder stays; full tier still allowed when idle.
	Ads.set_preload_policy(true)
	_check("weak phone: vs banner refused",
		not Ads.show_vs_banner() and not Ads._vs_banner_wanted)
	_check("weak phone: match banner refused",
		not Ads.show_match_banner() and not Ads._banner_shown)
	Ads.set_preload_policy(false)
	_check("full tier idle: vs banner allowed",
		Ads.show_vs_banner() and Ads._vs_banner_wanted)
	Ads.hide_vs_banner()

	print("RESULT %d/%d" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
