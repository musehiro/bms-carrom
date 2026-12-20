extends Node
## Dec 17 (user 10:10): Win trophy sparkles AND pulses big-small
## like the stars (gentle sine 1.0-1.03, pivot centred, sparkles +
## glow kept); trophy+stars ~11% smaller; WHOLE bottom set
## (rewards panel + TAP line + WATCH AD + HOME/CONTINUE, spacing
## kept) lifted with clear space below the buttons; same balanced
## lift on Lose. Checked at 720x1640 and 720x1280 (360x640 maps to
## the same 720x1280 canvas). NO APK.
## xvfb-run godot --resolution 720x1640 --path . \
##   res://tests/dec17_win_trophy_pulse_verify.tscn -- <outdir>
const SAVE_PATH := "user://bms_carrom_save.cfg"
var OUT := "/tmp/trophypulse"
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

func _shot(nm: String) -> void:
	await _frames(20)
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + "/" + nm)
	print("SHOT: ", nm, " ", img.get_size())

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
	f.result_info = "Mode: Online  •  XP +290  •  Level up! Lv 4"
	add_child(f)
	return f

func _named(f: WinLoseFlow, nm: String) -> Control:
	for c in f.get_children():
		if c.name == nm:
			return c as Control
	return null

func _label_starting(f: WinLoseFlow, prefix: String) -> Label:
	for c in f.get_children():
		if c is Label and (c as Label).text.begins_with(prefix):
			return c as Label
	return null

func _run() -> void:
	var s: Vector2 = get_viewport().get_visible_rect().size
	Save.coins = 500000
	Save.gems = 10
	Save.pending_pot = 10000
	# ---- WIN ----
	var f := _make(true, 10000, 5000)
	await _frames(3)
	f.show_banner()
	await _frames(100)
	await _shot("win.png")
	var u := clampf(minf((s.y - 96.0) / 1565.0, s.x / 720.0), 0.60, 1.0)
	var stars := _named(f, "WinStars")
	var trophy := _named(f, "WinTrophy")
	var panel := _named(f, "WinRewardsPanel")
	_check("win: stars+trophy+panel present",
		stars != null and trophy != null and panel != null)
	_check("win: stars ~11% smaller (580->516u)",
		absf(stars.size.x - 516.0 * u) < 2.0
		and stars.size.x < 580.0 * u * 0.90
		and stars.size.x > 580.0 * u * 0.87, str(stars.size))
	_check("win: trophy ~11% smaller (590->525u)",
		absf(trophy.size.x - 525.0 * u) < 2.0
		and trophy.size.x < 590.0 * u * 0.90
		and trophy.size.x > 590.0 * u * 0.87, str(trophy.size))
	_check("win: trophy pivot centred",
		trophy.pivot_offset.distance_to(trophy.size * 0.5) < 1.0,
		str(trophy.pivot_offset) + " vs " + str(trophy.size * 0.5))
	_check("win: stars pivot centred",
		stars.pivot_offset.distance_to(stars.size * 0.5) < 1.0)
	# Sample the loops: trophy pulse 1.0-1.03 + brightness swell,
	# stars twinkle 1.0-1.05, glow breathing, sparkles present.
	var glow: TextureRect = null
	var particles := 0
	for c in f.get_children():
		if c is TextureRect and (c as TextureRect).texture != null \
				and (c as TextureRect).texture.resource_path.ends_with("win_user/glow.png"):
			glow = c as TextureRect
		if c is CPUParticles2D:
			particles += 1
	var tro_min := 9.0
	var tro_max := 0.0
	var tro_bright := 0.0
	var star_min := 9.0
	var star_max := 0.0
	var glow_min := 9.0
	var glow_max := 0.0
	for i in range(170):
		await get_tree().process_frame
		tro_min = minf(tro_min, trophy.scale.x)
		tro_max = maxf(tro_max, trophy.scale.x)
		tro_bright = maxf(tro_bright, trophy.modulate.r)
		star_min = minf(star_min, stars.scale.x)
		star_max = maxf(star_max, stars.scale.x)
		if glow != null:
			glow_min = minf(glow_min, glow.modulate.a)
			glow_max = maxf(glow_max, glow.modulate.a)
	print("ANIM trophy scale %.4f..%.4f bright %.3f | stars %.4f..%.4f | glow a %.3f..%.3f | particles %d"
		% [tro_min, tro_max, tro_bright, star_min, star_max, glow_min, glow_max, particles])
	_check("win: trophy pulses big-small 1.0-1.03",
		tro_min <= 1.006 and tro_max >= 1.024 and tro_max <= 1.036,
		"%.4f..%.4f" % [tro_min, tro_max])
	_check("win: trophy brightness swells with pulse", tro_bright >= 1.04,
		"%.3f" % tro_bright)
	_check("win: stars still sparkle-pulse 1.0-1.05",
		star_min <= 1.01 and star_max >= 1.04 and star_max <= 1.056,
		"%.4f..%.4f" % [star_min, star_max])
	_check("win: glow still breathing + sparkles present",
		glow != null and glow_max - glow_min > 0.15 and particles >= 2,
		"glow %.3f..%.3f particles %d" % [glow_min, glow_max, particles])
	# Bottom set lifted together, spacing kept, clear space below.
	var tap := f._ad_label
	var ad := f._ad_button
	var home: Button = f._exit_buttons[0]
	var cont: Button = f._exit_buttons[1]
	var panel_bottom := panel.position.y + panel.size.y
	var tap_c := tap.position.y + tap.size.y * 0.5
	var btn_bottom := home.position.y + home.size.y
	print("WIN s=%s u=%.3f panel %.0f..%.0f tap_c %.0f ad %.0f..%.0f btn %.0f..%.0f margin %.0f"
		% [str(s), u, panel.position.y, panel_bottom, tap_c,
			ad.position.y, ad.position.y + ad.size.y,
			home.position.y, btn_bottom, s.y - btn_bottom])
	_check("win: bottom set order panel<TAP<WATCH<HOME/CONTINUE, no overlap",
		panel_bottom < tap_c and tap_c < ad.position.y
		and ad.position.y + ad.size.y < home.position.y
		and absf(home.position.y - cont.position.y) < 1.0)
	_check("win: clear space below buttons (>=60, was ~20)",
		s.y - btn_bottom >= 60.0 and s.y - btn_bottom <= 130.0,
		"margin %.0f" % (s.y - btn_bottom))
	_check("win: HOME left / CONTINUE right, fully on screen",
		home.position.x < cont.position.x and home.position.x >= 0.0
		and cont.position.x + cont.size.x <= s.x and btn_bottom <= s.y)
	_check("win: pulsing trophy clear of rewards panel",
		trophy.position.y + trophy.size.y + 10.0 < panel.position.y,
		"tro_bottom %.0f panel %.0f" % [trophy.position.y + trophy.size.y, panel.position.y])
	_check("win: stars clear of trophy crown area (no big overlap)",
		stars.position.y + stars.size.y - trophy.position.y < 70.0 * u + 4.0,
		"overlap %.0f" % (stars.position.y + stars.size.y - trophy.position.y))
	f.queue_free()
	await _frames(3)
	# ---- LOSE ----
	var f3 := _make(false, 0, 5000)
	await _frames(3)
	f3.show_banner()
	await _frames(100)
	await _shot("lose.png")
	var u2 := clampf(minf(s.y / 1640.0, s.x / 720.0), 0.62, 1.0)
	var lpanel := _named(f3, "LoseRewardsPanel")
	var lstars := _named(f3, "LoseStars")
	var ltap := f3._ad_label
	var lad := f3._ad_button
	var lhome: Button = f3._exit_buttons[0]
	var lcont: Button = f3._exit_buttons[1]
	var info := _label_starting(f3, "Mode:")
	var lpanel_bottom := lpanel.position.y + lpanel.size.y
	var ltap_c := ltap.position.y + ltap.size.y * 0.5
	var lbtn_bottom := lhome.position.y + lhome.size.y
	print("LOSE s=%s u=%.3f stars_bottom %.0f panel %.0f..%.0f tap_c %.0f ad %.0f..%.0f info_c %.0f btn %.0f..%.0f margin %.0f"
		% [str(s), u2, lstars.position.y + lstars.size.y,
			lpanel.position.y, lpanel_bottom, ltap_c,
			lad.position.y, lad.position.y + lad.size.y,
			info.position.y + info.size.y * 0.5 if info != null else -1.0,
			lhome.position.y, lbtn_bottom, s.y - lbtn_bottom])
	_check("lose: whole bottom set lifted 30u (frame+buttons)",
		absf(lpanel.position.y - (s.y * 0.42 - 30.0 * u2)) < 2.0
		and absf(lhome.position.y - (s.y * 0.83 - 30.0 * u2)) < 2.0,
		"panel %.0f btn %.0f" % [lpanel.position.y, lhome.position.y])
	_check("lose: order panel<TAP<WATCH<mode<HOME/CONTINUE, no overlap",
		lpanel_bottom < ltap_c and ltap_c < lad.position.y
		and lad.position.y + lad.size.y < info.position.y + info.size.y * 0.5
		and info.position.y + info.size.y * 0.5 < lhome.position.y)
	_check("lose: frame clear below grey stars",
		lpanel.position.y > lstars.position.y + lstars.size.y,
		"gap %.0f" % (lpanel.position.y - lstars.position.y - lstars.size.y))
	_check("lose: HOME left / CONTINUE right, fully on screen, clear below",
		lhome.position.x < lcont.position.x and lhome.position.x >= 0.0
		and lcont.position.x + lcont.size.x <= s.x
		and s.y - lbtn_bottom >= 60.0,
		"margin %.0f" % (s.y - lbtn_bottom))
	f3.queue_free()
	_restore()
	print("WIN_TROPHY_PULSE_DONE pass=%d fail=%d" % [_pass, _fail])
	get_tree().quit(0 if _fail == 0 else 1)

func _restore() -> void:
	if _had_save:
		var fh := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		if fh:
			fh.store_string(_saved_cfg)
			fh.close()
	elif FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(SAVE_PATH)
