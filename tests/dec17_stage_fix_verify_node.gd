extends Node
## Dec 17 stage-card fix verify (user screenshot 6431): amounts
## integrated into each card's row plates and FIXED there while
## sliding/squashing, ENTER tap works (incl. slight drift, no
## double-entry), CHOOSE YOUR NAME popup sits fully ABOVE the
## stage screen with SAVE clickable, centre-card glow hugs the
## card with no yellow bleed. Screenshots at whatever resolution:
##   xvfb-run godot --resolution 720x1640 --path . \
##     res://tests/dec17_stage_fix_verify.tscn -- <outdir>
var OUT := "/tmp/stagefix"
var _pass := 0
var _fail := 0
var _chosen: Array = []
var _choose_count := 0
var _saved_name := ""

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
	await _frames(30)
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + "/" + nm)
	print("SHOT: ", nm, " ", img.get_size())

func _click(pos: Vector2) -> void:
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = pos
		ev.global_position = pos
		get_viewport().push_input(ev)
		await _frames(3)

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		OUT = args[0]
	DirAccess.make_dir_recursive_absolute(OUT)
	var vp := get_viewport().get_visible_rect().size
	var coins0: int = Save.coins
	Save.coins = 100000
	var car := StageCarousel.new()
	car.players = 2
	car.index = 0
	add_child(car)
	car.stage_chosen.connect(func(id, fee, reward):
		_chosen = [id, fee, reward]
		_choose_count += 1)
	await _frames(10)
	# --- amounts are part of each card, inside its row plates ---
	var all_inside := true
	var icons_inside := true
	var text_fits := true
	for i in range(StageCarousel.STAGES.size()):
		var card: Control = car._cards[i]
		var inner: Control = car._inners[i]
		for l in [car._name_labels[i], car._plate_labels[i]] + car._row_labels[i]:
			if not inner.is_ancestor_of(l):
				all_inside = false
		if i == 0:
			var card_rect := Rect2(card.global_position, card.size)
			for l in [car._name_labels[i], car._plate_labels[i]] + car._row_labels[i]:
				if not card_rect.grow(2).encloses(l.get_global_rect()):
					all_inside = false
			for icon in car._row_icons[i]:
				var r: Rect2 = icon.get_global_rect()
				# Icon fully inside the row plate x .125-.875.
				if r.position.x < card_rect.position.x + card.size.x * 0.125 \
						or r.end.x > card_rect.position.x + card.size.x * 0.875:
					icons_inside = false
			for l in car._row_labels[i]:
				var fs: int = l.get_theme_font_size("font_size")
				var w: float = car._font.get_string_size(l.text,
					HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
				if w > l.size.x + 1.0:
					text_fits = false
	_check("every card carries name/rows/plate inside itself", all_inside)
	_check("row icons inside the row plates (no spill over border)", icons_inside)
	_check("amount text fits its fixed row box", text_fits)
	_check("centre plate reads 2 PLAYERS ENTER",
		car._plate_labels[0].text == "2 PLAYERS • ENTER",
		car._plate_labels[0].text)
	_check("side card carries its own amounts (Kandy entry 1,000)",
		car._row_labels[1][0].text == "ENTRY  ◉ 1,000",
		car._row_labels[1][0].text)
	# --- glow hugs the card, no bleed ---
	var centre_card: Control = car._cards[0]
	var glow_rect := Rect2(car._card_glow.global_position, car._card_glow.size)
	_check("glow rect inset inside centre card",
		Rect2(centre_card.global_position, centre_card.size).encloses(glow_rect),
		str(glow_rect))
	await get_tree().create_timer(0.2).timeout
	var shadow: int = car._card_glow._boxes[0].shadow_size
	_check("glow shadow small (<=26, was 44-58)", shadow <= 26, str(shadow))
	await _shot("stage-fix-centre.png")
	# --- sliding moves amounts WITH their card, fixed relative ---
	var entry0: Label = car._row_labels[0][0]
	var rel_before: Vector2 = entry0.get_global_rect().get_center() \
		- centre_card.get_global_rect().get_center()
	car._on_arrow(1)
	await get_tree().create_timer(0.5).timeout
	_check("arrow slides to Kandy", car.index == 1, str(car.index))
	var rel_after: Vector2 = entry0.get_global_rect().get_center() \
		- centre_card.get_global_rect().get_center()
	# Side card is scaled 0.82: the fixed offset scales with it,
	# it does not jump to a new place on the card.
	_check("amounts fixed on card through slide (offset scales only)",
		rel_after.distance_to(rel_before * 0.82) < 3.0,
		"%s -> %s" % [rel_before, rel_after])
	var kandy_entry: Label = car._row_labels[1][0]
	_check("new centre amounts centred with card",
		absf(kandy_entry.get_global_rect().get_center().x
			- (vp.x * 0.5 + car._cards[1].size.x * 0.055)) < 3.0,
		str(kandy_entry.get_global_rect().get_center()))
	await _shot("stage-fix-slid.png")
	# --- press squash takes the amounts with the card ---
	var w_before: float = kandy_entry.get_global_rect().size.x
	car._card_press(1, 0.98)
	await get_tree().create_timer(0.2).timeout
	_check("press squash scales amounts with card",
		kandy_entry.get_global_rect().size.x < w_before - 2.0,
		"%f -> %f" % [w_before, kandy_entry.get_global_rect().size.x])
	car._card_press(1, 1.0)
	await get_tree().create_timer(0.2).timeout
	# --- ENTER tap works; double-tap cannot enter twice ---
	car._last_choose_msec = -10000
	var btn: Button = car._card_buttons[1]
	btn.button_down.emit()
	btn.button_up.emit()
	_check("ENTER tap enters Kandy 1,000 / winner 2,000",
		_chosen == ["kandy", 1000, 2000], str(_chosen))
	btn.button_down.emit()
	btn.button_up.emit()
	_check("fast double-tap enters only once", _choose_count == 1,
		str(_choose_count))
	# Tap with 45px drift still counts as ENTER (old dead zone).
	car._last_choose_msec = -10000
	car._press_pos = get_viewport().get_mouse_position() - Vector2(45, 0)
	car._on_card_released(1)
	_check("ENTER tap with slight drift still enters",
		_choose_count == 2, str(_choose_count))
	# --- name popup ABOVE the stage screen, SAVE clickable ---
	var sheet := NameSheet.new()
	add_child(sheet)
	sheet.name_saved.connect(func(nm): _saved_name = nm)
	await _frames(10)
	sheet.set_prefill("Tester")
	await _frames(5)
	var dim: Control = sheet.get_child(0)
	_check("name popup dim z above cards/arrows (100 > 40)",
		dim.z_index == 100, str(dim.z_index))
	var win: Control = dim.get_child(0)
	var win_rect := win.get_global_rect()
	_check("name popup fully inside viewport (width fixed)",
		Rect2(Vector2.ZERO, vp).grow(1).encloses(win_rect), str(win_rect))
	await _shot("stage-fix-name-popup.png")
	var save_btn: Button = sheet._save_button
	await _click(save_btn.get_global_rect().get_center())
	await _frames(5)
	_check("SAVE click reaches popup over stage cards",
		_saved_name == "Tester", _saved_name)
	sheet.queue_free()
	car.queue_free()
	await _frames(5)
	# --- 4P rows/plate ---
	var car4 := StageCarousel.new()
	car4.players = 4
	car4.index = 7 # Taj Mahal 80,000: longest amounts
	add_child(car4)
	await _frames(10)
	_check("4P plate + each-winner row exact",
		car4._plate_labels[7].text == "4 PLAYERS • ENTER"
		and car4._row_labels[7][1].text == "TOTAL POT  ◉ 320,000"
		and car4._row_labels[7][2].text == "EACH WINNER  ◉ 160,000",
		car4._plate_labels[7].text + " / " + car4._row_labels[7][1].text
		+ " / " + car4._row_labels[7][2].text)
	var taj: Label = car4._row_labels[7][1]
	var taj_fs: int = taj.get_theme_font_size("font_size")
	_check("longest amount auto-fit inside row",
		car4._font.get_string_size(taj.text, HORIZONTAL_ALIGNMENT_LEFT,
			-1, taj_fs).x <= taj.size.x + 1.0)
	await _shot("stage-fix-4p.png")
	car4.queue_free()
	Save.coins = coins0
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
