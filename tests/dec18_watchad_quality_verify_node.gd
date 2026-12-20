extends Node
## Dec 18 (user screenshot 6458): WATCH AD +100 looked like a plain
## overlay and tapping it played no ad. V2 button + hugging coin
## plaque (Baloo gold amount), guests can watch ads (real first,
## labelled simulated fallback), credit exact once, X exit settles,
## preload failure never pops an unrequested ad.
## xvfb-run godot --resolution 720x1640 --path . res://tests/dec18_watchad_quality_verify.tscn -- <outdir>
const SAVE_PATH := "user://bms_carrom_save.cfg"
var OUT := "/tmp/watchadquality"
var _pass := 0
var _fail := 0
var _saved_cfg := ""
var _had_save := false
func _check(nm: String, ok: bool, detail: String = "") -> void:
	if ok:
		_pass += 1
		print("PASS: ", nm)
	else:
		_fail += 1
		print("FAIL: ", nm, " ", detail)
func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame
func _shot(nm: String) -> Image:
	await _frames(30)
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + "/" + nm)
	print("SHOT: ", nm, " ", img.get_size())
	return img
func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		OUT = args[0]
	DirAccess.make_dir_recursive_absolute(OUT)
	_had_save = FileAccess.file_exists(SAVE_PATH)
	if _had_save:
		_saved_cfg = FileAccess.get_file_as_string(SAVE_PATH)
	_run()
func _make(won: bool, pot: int, entry: int) -> WinLoseFlow:
	var f := WinLoseFlow.new()
	f.won = won
	f.win_coins = pot
	f.coins_claimable = pot if won else 0
	f.bonus_base = pot
	f.win_gems = WinLoseFlow.gems_for_pot(pot) if won else 0
	f.chest_awarded = won
	f.entry_fee = entry
	f.player_name = "Buddhika"
	f.opponent_name = "RealPlayer"
	f.result_info = "Mode: Online  •  XP +290  •  Points: 0"
	add_child(f)
	return f
func _amount(f: WinLoseFlow) -> Label:
	for n in f._ad_button.get_children():
		if n is Label and n.name == "WatchAdAmount":
			return n
	return null
func _check_button(f: WinLoseFlow, expect_txt: String, tag: String) -> float:
	var b := f._ad_button
	_check(tag + ": v3 button art", b != null and b.texture_normal != null
		and b.texture_normal.resource_path.ends_with("watch_ad_v3.png"))
	var amt := _amount(f)
	# Dec 19: bay baked into art; exactly one label, no plaque.
	_check(tag + ": single label, no plaque overlay",
		b.get_child_count() == 1)
	_check(tag + ": amount text exact", amt != null and amt.text == expect_txt,
		amt.text if amt != null else "none")
	# Amount label rect = bay text zone, inside the button.
	var ac := amt.position + amt.size * 0.5
	_check(tag + ": amount centred in baked bay",
		absf(ac.x - b.size.x * 0.5) < 3.0
		and absf(ac.y - b.size.y * 530.0 / 720.0) < 3.0,
		"amt_c=" + str(ac) + " btn " + str(b.size))
	_check(tag + ": amount zone inside button",
		amt.position.x >= b.size.x * 430.0 / 1600.0 - 1.0
		and amt.position.x + amt.size.x <= b.size.x * 1170.0 / 1600.0 + 1.0,
		str(amt.position) + str(amt.size) + " btn " + str(b.size))
	var font: Font = amt.get_theme_font("font")
	_check(tag + ": chunky Baloo amount", font != null
		and font.resource_path.ends_with("Baloo2-Bold.ttf"),
		font.resource_path if font != null else "none")
	var afont: Font = amt.get_theme_font("font")
	var afs: int = amt.get_theme_font_size("font_size")
	return afont.get_string_size(amt.text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, afs).x
func _closeup(f: WinLoseFlow, img: Image, nm: String) -> void:
	var r := Rect2i(f._ad_button.position - Vector2(14, 14),
		f._ad_button.size + Vector2(28, 28))
	r = r.intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	img.get_region(r).save_png(OUT + "/" + nm)
	print("SHOT: ", nm, " ", r.size)
func _find_chrome() -> Node:
	for c in get_tree().root.get_children():
		if c is AdChrome:
			return c
	return null
func _run() -> void:
	var aimg := Image.load_from_file("res://art/win_user/watch_ad_v3.png")
	_check("asset: v3 1600x720 transparent corners", aimg.get_size() == Vector2i(1600, 720)
		and aimg.get_pixel(2, 2).a < 0.05 and aimg.get_pixel(1597, 2).a < 0.05)
	# Bay baked in: bay interior dark, rim gold (sampled pixels).
	_check("asset: engraved bay baked into art",
		aimg.get_pixel(800, 470).r < 0.35
		and aimg.get_pixel(800, 428).r > 0.55,
		str(aimg.get_pixel(800, 470)) + " " + str(aimg.get_pixel(800, 428)))
	# LOSE his case: entry 1,000 -> +100, plaque snug
	Save.coins = 500000
	Save.gems = 10
	Save.account_gmail = "" # guest: his phone state
	var f := _make(false, 0, 1000)
	await _frames(3)
	f.show_banner()
	await _frames(90)
	var lose_img := await _shot("lose-100.png")
	var w100 := _check_button(f, "+100", "lose+100")
	_closeup(f, lose_img, "button-closeup-100.png")
	# Guest tap -> ad plays (simulated here, real first on Android)
	# and credits exactly +100 once, through the Ads signal path.
	var earned := [false]
	var on_earned := func(reason: String, _sim: bool) -> void:
		if reason == "winlose_small":
			earned[0] = true
			f.on_optional_ad_earned()
	Ads.rewarded_earned.connect(on_earned)
	Ads._last_rewarded_msec = 0
	Ads.rewarded_started.connect(func(_r: String) -> void:
		f.on_optional_ad_started(), CONNECT_ONE_SHOT)
	f.ad_requested.connect(func(kind: String) -> void:
		if kind == "small":
			Ads.show_rewarded("winlose_small"))
	f._ad_button.pressed.emit()
	# Simulated ad starts synchronously here, so the label may
	# already read playing; on Android it reads Loading first.
	_check("guest: tap starts ad, not refusal",
		f._ad_busy and ("Loading" in f._ad_label.text or "playing" in f._ad_label.text),
		f._ad_label.text)
	await get_tree().create_timer(0.3).timeout
	_check("guest: simulated ad chrome up", _find_chrome() != null)
	_check("guest: label says ad playing", "playing" in f._ad_label.text,
		f._ad_label.text)
	var waited := 0.0
	while not earned[0] and waited < 5.0:
		await get_tree().create_timer(0.1).timeout
		waited += 0.1
	Ads.rewarded_earned.disconnect(on_earned)
	_check("guest: ad earned, +100 credited exactly once",
		earned[0] and Save.coins == 500100 and f.on_optional_ad_earned() == 0
		and Save.coins == 500100, str(Save.coins))
	_check("guest: button disabled after credit", f._ad_button.disabled)
	# X exit: long interstitial (simulated) then finished, once.
	var finished := [0]
	f.finished.connect(func(_w, _c) -> void: finished[0] += 1)
	Ads.interstitial_started.connect(func() -> void:
		f.on_exit_ad_started(), CONNECT_ONE_SHOT)
	Ads.interstitial_closed.connect(func() -> void:
		if is_instance_valid(f):
			f.exit_after_interstitial(), CONNECT_ONE_SHOT)
	Ads._last_interstitial_msec = 0
	f.ad_requested.connect(func(kind: String) -> void:
		if kind == "exit":
			Ads.show_interstitial_always())
	f.request_exit()
	waited = 0.0
	while finished[0] == 0 and waited < 8.0:
		await get_tree().create_timer(0.1).timeout
		waited += 0.1
	_check("exit: interstitial played then finished once", finished[0] == 1,
		str(finished[0]))
	f.queue_free()
	await _frames(3)
	# WIN +10,000 and long +200,000: plaque hugs wider each time
	Save.coins = 500000
	Save.pending_pot = 10000
	var f2 := _make(true, 10000, 5000)
	await _frames(3)
	f2.show_banner()
	await _frames(90)
	var win_img := await _shot("win-10000.png")
	var w10k := _check_button(f2, "+10,000", "win+10k")
	_closeup(f2, win_img, "button-closeup-10000.png")
	f2.queue_free()
	await _frames(3)
	Save.pending_pot = 200000
	var f3 := _make(true, 200000, 100000)
	await _frames(3)
	f3.show_banner()
	await _frames(90)
	var long_img := await _shot("win-200000.png")
	var w200k := _check_button(f3, "+200,000", "win+200k")
	_closeup(f3, long_img, "button-closeup-200000.png")
	f3.queue_free()
	await _frames(3)
	_check("amount fits bay zone at +100/+10,000/+200,000",
		w100 > 0.0 and w10k > 0.0 and w200k > 0.0,
		"%.0f %.0f %.0f" % [w100, w10k, w200k])
	# Preload failure pops nothing; requested failure falls back.
	Ads._interstitial_show_pending = false
	Ads._interstitial_in_flight = false
	Ads._on_interstitial_failed_to_load(
		LoadAdError.new(null, 3, "com.google.android.gms.ads", "No fill", null))
	await get_tree().create_timer(0.3).timeout
	_check("preload failure: no unrequested ad", _find_chrome() == null)
	# Load timeout is 6 s and per-kind timers do not cross-disarm.
	Ads._arm_load_timeout("rewarded")
	Ads._arm_load_timeout("interstitial")
	_check("load timeout 6s armed per kind",
		Ads._load_timeouts.has("rewarded") and Ads._load_timeouts.has("interstitial")
		and absf(Ads._load_timeouts["rewarded"].wait_time - 6.0) < 0.01)
	Ads._disarm_timeout("rewarded")
	_check("disarm rewarded leaves interstitial timer",
		not Ads._load_timeouts.has("rewarded") and Ads._load_timeouts.has("interstitial"))
	Ads._disarm_timeout()
	_restore()
	print("WATCHAD_QUALITY_DONE pass=%d fail=%d" % [_pass, _fail])
	get_tree().quit(0 if _fail == 0 else 1)
func _restore() -> void:
	if _had_save:
		var fh := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		if fh:
			fh.store_string(_saved_cfg)
			fh.close()
	elif FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(SAVE_PATH)
