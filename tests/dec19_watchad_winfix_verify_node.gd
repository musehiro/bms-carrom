extends Node
## Dec 19 (user screenshot 6529): WIN page clipped left/right on
## his phone (pedestals, "MIDDLE REWARD..." line, HOME/CONTINUE
## cut at edges) and WATCH AD +60,000 looked like a blurred
## overlay plaque. Fix: button v3 redrawn from scratch with the
## amount bay baked into the art + ONE crisp amount label; win/
## lose layout genuinely responsive (scale from BOTH viewport
## dims, safe margins, no scale floor, every width hard-capped).
## This suite renders win/lose in SubViewports at his size and
## narrower/shorter sizes and checks EVERY control rect (except
## the decorative PanelShimmer sweep) sits inside the viewport,
## HOME only centred (Dec 22), single exact amount label in the
## bay at +100/+60,000/+200,000, credit exactly once.
## xvfb-run godot --resolution 720x1640 --path . \
##   res://tests/dec19_watchad_winfix_verify.tscn -- <outdir>
const SAVE_PATH := "user://bms_carrom_save.cfg"
var OUT := "/tmp/dec19winfix"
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
	f.player_name = "BM"
	f.opponent_name = "VISHAN"
	f.result_info = "Mode: Online  •  XP +290  •  Points: 0"
	return f
# Render one banner at an exact logical size in a SubViewport,
# screenshot it, return [flow, image, subviewport].
func _render(won: bool, pot: int, entry: int, size: Vector2i,
		shot: String) -> Array:
	var sv := SubViewport.new()
	sv.size = size
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	sv.transparent_bg = false
	var svc := SubViewportContainer.new()
	svc.add_child(sv)
	add_child(svc)
	var f := _make(won, pot, entry)
	sv.add_child(f)
	await _frames(3)
	f.show_banner()
	# Let drop-ins/pops settle (tweens are time-based).
	await get_tree().create_timer(2.2).timeout
	await _frames(5)
	var img := sv.get_texture().get_image()
	img.save_png(OUT + "/" + shot)
	print("SHOT: ", shot, " ", img.get_size())
	return [f, img, svc]
func _closeup(f: WinLoseFlow, img: Image, nm: String) -> void:
	var r := Rect2i(Vector2i(f._ad_button.position) - Vector2i(14, 14),
		Vector2i(f._ad_button.size) + Vector2i(28, 28))
	r = r.intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	# Upscale 2x nearest so the amount sharpness is eye-checkable.
	var crop := img.get_region(r)
	crop.resize(crop.get_width() * 2, crop.get_height() * 2,
		Image.INTERPOLATE_NEAREST)
	crop.save_png(OUT + "/" + nm)
	print("SHOT: ", nm, " ", crop.get_size())
func _all_controls(root: Node, out: Array) -> void:
	for n in root.get_children():
		if n is Control:
			out.append(n)
		_all_controls(n, out)
func _check_inside(f: WinLoseFlow, size: Vector2i, tag: String) -> void:
	var controls: Array = []
	_all_controls(f, controls)
	var bad: Array = []
	for c in controls:
		if c.name == "PanelShimmer":
			continue # decorative translucent sweep, by design
		if not c.visible:
			continue
		var r: Rect2 = c.get_global_rect()
		if r.position.x < -1.0 or r.position.y < -1.0 \
				or r.position.x + r.size.x > float(size.x) + 1.0 \
				or r.position.y + r.size.y > float(size.y) + 1.0:
			bad.append("%s [%s] parent=%s %s" % [c.name, c.text if c is Label else "", c.get_parent().name, str(r)])
	_check(tag + ": every element rect inside viewport",
		bad.is_empty(), "; ".join(bad.slice(0, 6)))
	# Named key elements, explicitly.
	var home: Button = null
	var cont: Button = null
	for c in controls:
		if c is Button and c.text == "HOME":
			home = c
		if c is Button and c.text == "CONTINUE":
			cont = c
	_check(tag + ": HOME only centred inside, no CONTINUE",
		home != null and cont == null
		and home.get_global_rect().position.x >= 0.0
		and absf(home.get_global_rect().get_center().x - float(size.x) * 0.5) < 2.0
		and home.get_global_rect().end.x <= float(size.x),
		"home=%s cont=%s" % [str(home.get_global_rect()) if home else "none",
			str(cont.get_global_rect()) if cont else "none"])
	var panel: Control = f.get_node_or_null("WinRewardsPanel")
	if panel == null:
		panel = f.get_node_or_null("LoseRewardsPanel")
	_check(tag + ": rewards panel inside",
		panel != null and panel.get_global_rect().position.x >= 0.0
		and panel.get_global_rect().end.x <= float(size.x),
		str(panel.get_global_rect()) if panel else "none")
	if f._ped_buttons.size() == 3:
		var ped_ok := true
		for pb in f._ped_buttons:
			var pr: Rect2 = pb.get_global_rect()
			if pr.position.x < panel.get_global_rect().position.x - 1.0 \
					or pr.end.x > panel.get_global_rect().end.x + 1.0:
				ped_ok = false
		_check(tag + ": pedestal columns inside panel", ped_ok)
	_check(tag + ": ad button inside",
		f._ad_button != null
		and f._ad_button.get_global_rect().position.x >= 0.0
		and f._ad_button.get_global_rect().end.x <= float(size.x)
		and f._ad_button.get_global_rect().end.y <= float(size.y),
		str(f._ad_button.get_global_rect()) if f._ad_button else "none")
func _check_amount(f: WinLoseFlow, expect_txt: String, tag: String) -> void:
	var b := f._ad_button
	_check(tag + ": v3 button art", b != null and b.texture_normal != null
		and b.texture_normal.resource_path.ends_with("watch_ad_v3.png"))
	var labels: Array = []
	for n in b.get_children():
		if n is Label:
			labels.append(n)
	_check(tag + ": exactly one amount label, no overlay stack",
		labels.size() == 1 and b.get_child_count() == 1,
		"children=%d" % b.get_child_count())
	if labels.is_empty():
		return
	var amt: Label = labels[0]
	_check(tag + ": amount text exact " + expect_txt,
		amt.text == expect_txt, amt.text)
	var font: Font = amt.get_theme_font("font")
	var fs: int = amt.get_theme_font_size("font_size")
	var tw := font.get_string_size(amt.text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	_check(tag + ": amount fits baked bay zone",
		tw <= b.size.x * 740.0 / 1600.0
		and amt.position.x >= b.size.x * 430.0 / 1600.0 - 1.0
		and amt.position.x + amt.size.x <= b.size.x * 1170.0 / 1600.0 + 1.0,
		"tw=%.0f zone=%.0f fs=%d" % [tw, b.size.x * 740.0 / 1600.0, fs])
	var centre := amt.position + amt.size * 0.5
	_check(tag + ": amount centred in bay",
		absf(centre.x - b.size.x * 0.5) < 3.0
		and absf(centre.y - b.size.y * 530.0 / 720.0) < 3.0,
		"centre=%s bsize=%s amtpos=%s amtsize=%s" % [centre, b.size,
			amt.position, amt.size])
	_check(tag + ": chunky Baloo amount", font != null
		and font.resource_path.ends_with("Baloo2-Bold.ttf"))
func _run() -> void:
	var aimg := Image.load_from_file("res://art/win_user/watch_ad_v3.png")
	_check("asset: v3 1600x720 transparent corners",
		aimg.get_size() == Vector2i(1600, 720)
		and aimg.get_pixel(2, 2).a < 0.05
		and aimg.get_pixel(1597, 2).a < 0.05
		and aimg.get_pixel(2, 717).a < 0.05)
	_check("asset: engraved bay baked into art (dark bay, gold rim)",
		aimg.get_pixel(800, 470).r < 0.35
		and aimg.get_pixel(800, 428).r > 0.55,
		str(aimg.get_pixel(800, 470)) + " " + str(aimg.get_pixel(800, 428)))
	Save.coins = 500000
	Save.gems = 10
	Save.account_gmail = "" # guest: his phone state
	# WIN his case +60,000 at his size and narrower/shorter sizes.
	var win_sizes := [Vector2i(720, 1640), Vector2i(720, 1280),
		Vector2i(540, 1200), Vector2i(480, 800), Vector2i(360, 640)]
	for size in win_sizes:
		Save.pending_pot = 60000
		var tag := "win %dx%d" % [size.x, size.y]
		var r := await _render(true, 60000, 30000, size,
			"win-60000-%dx%d.png" % [size.x, size.y])
		_check_inside(r[0], size, tag)
		_check_amount(r[0], "+60,000", tag)
		if size == Vector2i(720, 1640):
			_closeup(r[0], r[1], "button-closeup-60000.png")
			# Credit exactly the shown amount, once, then disabled.
			var before := Save.coins
			var paid: int = r[0].on_optional_ad_earned()
			_check("win: +60,000 credited exactly once",
				paid == 60000 and Save.coins == before + 60000
				and r[0].on_optional_ad_earned() == 0
				and Save.coins == before + 60000, str(Save.coins))
			_check("win: button disabled after credit",
				r[0]._ad_button.disabled)
		r[2].queue_free()
		await _frames(3)
	# Amount extremes at his size (close-ups for the eye check).
	Save.pending_pot = 100
	var r100 := await _render(true, 100, 50, Vector2i(720, 1640),
		"win-100-720x1640.png")
	_check_amount(r100[0], "+100", "win+100")
	_closeup(r100[0], r100[1], "button-closeup-100.png")
	r100[2].queue_free()
	await _frames(3)
	Save.pending_pot = 200000
	var r200 := await _render(true, 200000, 100000, Vector2i(720, 1640),
		"win-200000-720x1640.png")
	_check_amount(r200[0], "+200,000", "win+200k")
	_closeup(r200[0], r200[1], "button-closeup-200000.png")
	r200[2].queue_free()
	await _frames(3)
	# LOSE at his size + one narrow size (entry 1,000 -> +100).
	for size in [Vector2i(720, 1640), Vector2i(480, 800)]:
		var tag := "lose %dx%d" % [size.x, size.y]
		var r := await _render(false, 0, 1000, size,
			"lose-100-%dx%d.png" % [size.x, size.y])
		_check_inside(r[0], size, tag)
		_check_amount(r[0], "+100", tag)
		r[2].queue_free()
		await _frames(3)
	_restore()
	print("DEC19_WATCHAD_WINFIX_DONE pass=%d fail=%d" % [_pass, _fail])
	get_tree().quit(0 if _fail == 0 else 1)
func _restore() -> void:
	if _had_save:
		var fh := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		if fh:
			fh.store_string(_saved_cfg)
			fh.close()
	elif FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(SAVE_PATH)
