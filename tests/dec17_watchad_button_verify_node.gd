extends Node
## Dec 17 (user screenshot 6417): WATCH AD button remade taller,
## amount inside the button's ornate inset plate as 3D gold Cinzel,
## never plain text over the border. Win +10,000 (his case), Lose
## small, long +200,000 auto-fit; shown = credited exactly once.
## xvfb-run godot --resolution 720x1640 --path . res://tests/dec17_watchad_button_verify.tscn -- <outdir>
const SAVE_PATH := "user://bms_carrom_save.cfg"
var OUT := "/tmp/watchadbtn"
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
func _amount_label(f: WinLoseFlow) -> Label:
	for n in f._ad_button.get_children():
		if n is Label and n.name == "WatchAdAmount":
			return n
	return null
func _check_button(f: WinLoseFlow, expect_txt: String, tag: String) -> void:
	var b := f._ad_button
	_check(tag + ": tall button art", b != null and b.texture_normal != null
		and b.texture_normal.resource_path.ends_with("watch_ad_v3.png"))
	_check(tag + ": taller two-line aspect", b.size.y > b.size.x * 0.40,
		str(b.size))
	var amt := _amount_label(f)
	_check(tag + ": amount text exact", amt != null and amt.text == expect_txt,
		amt.text if amt != null else "none")
	# Dec 19 v3: ONE amount label centred in the bay baked into
	# the button art (text zone x 430..1170/1600, cy 530/720);
	# no plaque overlay, no stacked Fx labels.
	var centre := amt.position + amt.size * 0.5
	var labels := 0
	for n in b.get_children():
		if n is Label:
			labels += 1
	_check(tag + ": single amount label in baked bay",
		labels == 1 and b.get_child_count() == 1
		and absf(centre.x - b.size.x * 0.5) < 3.0
		and absf(centre.y - b.size.y * 530.0 / 720.0) < 3.0,
		"centre=" + str(centre) + " btn " + str(b.size))
	var font: Font = amt.get_theme_font("font")
	var fs: int = amt.get_theme_font_size("font_size")
	var tw := font.get_string_size(amt.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	_check(tag + ": amount auto-fit width", tw <= b.size.x * 740.0 / 1600.0,
		"tw=%d max=%d fs=%d" % [tw, int(b.size.x * 740.0 / 1600.0), fs])
	_check(tag + ": no overlay layers (Dec 19 sharp single label)",
		b.get_child_count() == 1, str(b.get_child_count()))
func _closeup(f: WinLoseFlow, img: Image, nm: String) -> void:
	var r := Rect2i(f._ad_button.position - Vector2(14, 14),
		f._ad_button.size + Vector2(28, 28))
	r = r.intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	img.get_region(r).save_png(OUT + "/" + nm)
	print("SHOT: ", nm, " ", r.size)
func _run() -> void:
	var aimg := Image.load_from_file("res://art/win_user/watch_ad_v3.png")
	_check("asset: 1600x720 transparent corners", aimg.get_size() == Vector2i(1600, 720)
		and aimg.get_pixel(2, 2).a < 0.05 and aimg.get_pixel(1597, 2).a < 0.05
		and aimg.get_pixel(2, 717).a < 0.05)
	# WIN his case: pot 10,000 -> WATCH AD +10,000
	Save.coins = 500000
	Save.gems = 10
	Save.pending_pot = 10000
	var kinds: Array = []
	var f := _make(true, 10000, 5000)
	f.ad_requested.connect(func(k: String) -> void: kinds.append(k))
	await _frames(3)
	f.show_banner()
	await _frames(90)
	var win_img := await _shot("win.png")
	_check_button(f, "+10,000", "win")
	_closeup(f, win_img, "button-closeup-win.png")
	f._ad_button.pressed.emit()
	f._ad_button.pressed.emit()
	_check("win: ad requested once", kinds == ["extra"], str(kinds))
	var paid := f.on_optional_ad_earned()
	_check("win: shown 10,000 credited exactly once",
		paid == 10000 and Save.coins == 510000
		and f.on_optional_ad_earned() == 0 and Save.coins == 510000,
		str(Save.coins))
	_check("win: button disabled after credit", f._ad_button.disabled)
	f.queue_free()
	await _frames(3)
	# WIN long amount: pot 200,000 -> +200,000 auto-fit
	Save.coins = 500000
	Save.pending_pot = 200000
	var f2 := _make(true, 200000, 100000)
	await _frames(3)
	f2.show_banner()
	await _frames(90)
	var img2 := await _shot("win-long.png")
	_check_button(f2, "+200,000", "win-long")
	_closeup(f2, img2, "button-closeup-long.png")
	f2.queue_free()
	await _frames(3)
	# LOSE: entry 100,000 -> small +10,000
	Save.coins = 500000
	var kinds3: Array = []
	var f3 := _make(false, 0, 100000)
	f3.ad_requested.connect(func(k: String) -> void: kinds3.append(k))
	await _frames(3)
	f3.show_banner()
	await _frames(90)
	var lose_img := await _shot("lose.png")
	_check_button(f3, "+10,000", "lose")
	_closeup(f3, lose_img, "button-closeup-lose.png")
	f3._ad_button.pressed.emit()
	_check("lose: small ad requested once", kinds3 == ["small"], str(kinds3))
	var paid3 := f3.on_optional_ad_earned()
	_check("lose: shown 10,000 credited exactly once",
		paid3 == 10000 and Save.coins == 510000
		and f3.on_optional_ad_earned() == 0 and Save.coins == 510000,
		str(Save.coins))
	f3.queue_free()
	_restore()
	print("WATCHAD_BUTTON_DONE pass=%d fail=%d" % [_pass, _fail])
	get_tree().quit(0 if _fail == 0 else 1)
func _restore() -> void:
	if _had_save:
		var fh := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		if fh:
			fh.store_string(_saved_cfg)
			fh.close()
	elif FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(SAVE_PATH)
