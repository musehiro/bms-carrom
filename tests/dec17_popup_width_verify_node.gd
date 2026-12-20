extends Node
## Dec 17 popup-width fix (user screenshot 6427, v13.0): CHOOSE YOUR
## NAME was cut off on the right of his 720x1640 phone — the panel
## grew past its 560 width because unwrapped content (the muted
## footer line in wide Cinzel caps) forced a bigger minimum size,
## and a centre-anchored PanelContainer grows right/down only.
## This audit builds every popup/window that can be constructed
## standalone (name sheet, how-to, not-enough-coins, player-count,
## stake picker, chests, coin rewards, lucky shot, profile popup,
## quick chat) plus a worst-case popup_window stress (long title,
## long muted/body lines, long button row, long placeholder), and
## checks at whatever resolution it is run at:
##   * every visible control sits inside the viewport (scroll
##     content may run below its scroll box, never wider than it)
##   * label/button text fits its allocated width (no silent clip,
##     unless the control opts into clip_text)
## Run at 720x1640 (his phone), 720x1280 (short phone),
## 1080x2400 (hi-res tall phone) and 900x1280 (wide/fold):
##   xvfb-run godot --resolution 720x1640 --path . \
##     res://tests/dec17_popup_width_verify.tscn -- <outdir>
var OUT := "/tmp/popup_width"
var _pass := 0
var _fail := 0
var _vp := Vector2(720, 1280)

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

func _all(root: Node, out: Array) -> void:
	out.append(root)
	for c in root.get_children():
		if not c.is_queued_for_deletion():
			_all(c, out)

## Width/height audit of one built popup. Controls inside a
## ScrollContainer are clipped by it, so they only have to fit
## its width; everything else must fit the viewport outright.
## Decorative sparkles (PolishFx) are Node2D, not Controls, so
## they never enter this walk.
func _audit(nm: String, root: Node) -> void:
	var nodes: Array = []
	_all(root, nodes)
	var bad: Array = []
	for n in nodes:
		if not (n is Control):
			continue
		var c := n as Control
		if not c.is_visible_in_tree() or c.size.x <= 0.0:
			continue
		var r := c.get_global_rect()
		var scroll := _scroll_ancestor(c)
		if scroll != null:
			var sr := scroll.get_global_rect()
			if r.position.x < sr.position.x - 2.0 \
					or r.end.x > sr.end.x + 2.0:
				bad.append("%s %s wider than scroll %s" % [c.name, r, sr])
		elif r.position.x < -2.0 or r.position.y < -2.0 \
				or r.end.x > _vp.x + 2.0 or r.end.y > _vp.y + 2.0:
			bad.append("%s %s outside viewport %s" % [c.name, r, _vp])
		# Text must fit the width it was given — no silent clip
		# and no ellipsis either. Autowrapped labels reflow, so
		# only single-line text is measured, by its real font.
		if c is Label:
			var l := c as Label
			if l.text != "" and l.autowrap_mode == TextServer.AUTOWRAP_OFF:
				var tw := l.get_theme_font("font").get_string_size(
					l.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
					l.get_theme_font_size("font_size")).x
				if tw > l.size.x + 2.0:
					bad.append("label '%s' text %.0f > width %.0f" % [
						l.text.left(40), tw, l.size.x])
		elif c is Button:
			var b := c as Button
			if b.text != "":
				var sb := b.get_theme_stylebox("normal")
				var tw := b.get_theme_font("font").get_string_size(
					b.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
					b.get_theme_font_size("font_size")).x \
					+ sb.content_margin_left + sb.content_margin_right
				if tw > b.size.x + 2.0:
					bad.append("button '%s' text %.0f > width %.0f" % [
						b.text.left(40), tw, b.size.x])
	# Popup content must be fully visible, not scroll-hidden,
	# unless the panel already grew to the canvas cap.
	for n in nodes:
		if n is ScrollContainer and n.name == "PopupScroll":
			var sc := n as ScrollContainer
			var content := sc.get_child(0) as Control
			var win := sc.get_parent().get_parent() as Control
			if content.get_combined_minimum_size().y > sc.size.y + 2.0 \
					and win.size.y < _vp.y - 50.0:
				bad.append("popup content %.0f scroll-hidden in %.0f (panel %.0f)" % [
					content.get_combined_minimum_size().y, sc.size.y, win.size.y])
	_check(nm + " inside screen, text fits", bad.is_empty(),
		"; ".join(bad.slice(0, 6)))

func _scroll_ancestor(c: Control) -> ScrollContainer:
	var p := c.get_parent()
	while p != null:
		if p is ScrollContainer:
			return p as ScrollContainer
		p = p.get_parent()
	return null

func _shot(nm: String) -> void:
	await _frames(3)
	var img := get_viewport().get_texture().get_image()
	var path := "%s/%s-%dx%d.png" % [OUT, nm, int(_vp.x), int(_vp.y)]
	var err := img.save_png(path)
	print("SHOT ", path, " err=", err)

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		OUT = args[0]
	DirAccess.make_dir_recursive_absolute(OUT)
	_run()

func _run() -> void:
	var had_save := FileAccess.file_exists(Save.SAVE_PATH)
	var saved := PackedByteArray()
	if had_save:
		saved = FileAccess.get_file_as_bytes(Save.SAVE_PATH)
	_vp = get_viewport().get_visible_rect().size
	print("VIEWPORT canvas=", _vp, " window=", get_window().size)
	Save.player_name = "BuddhikaManojLongName"
	Save.coins = 100000
	Save.gems = 25
	Save.xp = 1200
	Save.chest_slots = [
		{"state": "locked", "ready_at": 0},
		{"state": "ready", "ready_at": 0},
		{"state": "unlocking", "ready_at": int(Time.get_unix_time_from_system()) + 600},
	]
	Save.save_now()

	# Minimum-size probes (the mechanism behind the cut-off).
	var probe_muted := UiKit.muted_label(
		"You can change it later from the home screen. Bot games never need a name.", 16)
	var probe_btn := UiKit.gold_button("NO OPPONENT? PLAY vs COMPUTER INSTEAD", 20)
	var probe_edit := LineEdit.new()
	probe_edit.placeholder_text = "Your name (shown to other players)"
	probe_edit.add_theme_font_size_override("font_size", 24)
	var probe_btn_clip := UiKit.gold_button("DAILY BONUS +500 — WATCH AD", 24)
	probe_btn_clip.clip_text = true
	var probe_lab_clip := UiKit.title_label("ONLINE — CHOOSE YOUR STAKE", 28)
	probe_lab_clip.clip_text = true
	var probe_lab_wrap := UiKit.muted_label(
		"You can change it later from the home screen. Bot games never need a name.", 16)
	probe_lab_wrap.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	print("PROBE muted min=", probe_muted.get_combined_minimum_size(),
		" button min=", probe_btn.get_combined_minimum_size(),
		" lineedit min=", probe_edit.get_combined_minimum_size(),
		" button_clip min=", probe_btn_clip.get_combined_minimum_size(),
		" label_clip min=", probe_lab_clip.get_combined_minimum_size(),
		" muted_wrap min=", probe_lab_wrap.get_combined_minimum_size())

	# 1 — the reported popup itself.
	var sheet := NameSheet.new()
	add_child(sheet)
	await _frames(30)
	_audit("CHOOSE YOUR NAME", sheet)
	await _shot("name_sheet")
	sheet.queue_free()
	await _frames(5)

	# 2 — worst-case popup_window stress: every caller in main/
	# home/match/profile goes through this one builder, so if
	# this fits, their content cannot push a panel off-screen.
	var stress: Dictionary = UiKit.popup_window(
		"ONLINE — CHOOSE YOUR STAKE", Vector2(580, 660))
	add_child(stress["dim"])
	var sbox: VBoxContainer = stress["box"]
	sbox.add_child(UiKit.body_label(
		"Real players worldwide. High stakes (◉ 1,000+) match big-level players (Lv20+) with a paid disc, both sides; smaller stakes match within ±2 levels. You choose your own stake — any amount up to your balance. Winner takes the pot (both stakes).", 20))
	sbox.add_child(UiKit.muted_label(
		"Free practice vs a random bot — no coins needed. The win screen lets you watch an ad to earn coins.", 16))
	var edit := LineEdit.new()
	edit.placeholder_text = "Your name (shown to other players)"
	edit.add_theme_font_size_override("font_size", 24)
	edit.custom_minimum_size = Vector2(0, 62)
	sbox.add_child(edit)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var b1 := UiKit.gold_button("SAVE", 24)
	b1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(b1)
	var b2 := UiKit.dark_button("CANCEL", 24)
	b2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(b2)
	sbox.add_child(row)
	var wide_btn := UiKit.dark_button("NO OPPONENT? PLAY vs COMPUTER INSTEAD", 20)
	wide_btn.custom_minimum_size = Vector2(420, 96)
	sbox.add_child(wide_btn)
	await _frames(30)
	_audit("popup_window stress", stress["dim"])
	await _shot("stress")
	(stress["dim"] as Control).queue_free()
	await _frames(5)

	# 2b — daily-rewards card row, replicated from main.gd
	# _show_daily_rewards (7 cards in a 600 popup): the widest
	# fixed row any popup caller builds.
	var daily: Dictionary = UiKit.popup_window("DAILY REWARDS", Vector2(600, 500))
	add_child(daily["dim"])
	var dbox: VBoxContainer = daily["box"]
	var cards := HBoxContainer.new()
	cards.add_theme_constant_override("separation", 6)
	dbox.add_child(cards)
	for day in range(1, 8):
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel",
			UiKit.panel_style(Color(0.14, 0.20, 0.35), UiKit.GOLD, 12, 2))
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cards.add_child(card)
		var cbox := VBoxContainer.new()
		cbox.add_theme_constant_override("separation", 2)
		card.add_child(cbox)
		cbox.add_child(UiKit.muted_label("Day %d" % day, 14))
		var icon := Label.new()
		icon.text = "◉"
		icon.add_theme_font_size_override("font_size", 26)
		icon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cbox.add_child(icon)
		var amt := Label.new()
		amt.text = "500"
		amt.add_theme_font_size_override("font_size", 18)
		amt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cbox.add_child(amt)
		cbox.add_child(UiKit.muted_label("TODAY", 12))
	await _frames(30)
	_audit("daily rewards card row", daily["dim"])
	await _shot("daily_cards")
	(daily["dim"] as Control).queue_free()
	await _frames(5)

	# 3 — stake picker (long title, quick-amount row, 0 balance).
	var stake: Dictionary = UiKit.stake_picker(0, func(_s: int) -> void: pass)
	add_child(stake["dim"])
	await _frames(30)
	_audit("stake picker", stake["dim"])
	await _shot("stake_picker")
	(stake["dim"] as Control).queue_free()
	await _frames(5)

	# 4 — player-count choice with a long invited name.
	var count: Dictionary = UiKit.choose_player_count("BuddhikaManojLongName")
	add_child(count["dim"])
	await _frames(30)
	_audit("how many players", count["dim"])
	(count["dim"] as Control).queue_free()
	await _frames(5)

	# 5 — how to play (620 wide, inner scroll).
	var howto := HowToScreen.new()
	add_child(howto)
	await _frames(30)
	_audit("how to play", howto)
	await _shot("howto")
	howto.queue_free()
	await _frames(5)

	# 6 — not enough coins (long muted line + long buttons).
	var nec := NotEnoughCoinsPopup.new()
	add_child(nec)
	nec.setup(250000)
	await _frames(30)
	_audit("not enough coins", nec)
	await _shot("not_enough_coins")
	nec.queue_free()
	await _frames(5)

	# 7 — victory chests (4 slots, longest slot button text).
	var chests := Chests.new()
	add_child(chests)
	chests.setup(true)
	await _frames(40)
	_audit("victory chests", chests)
	await _shot("chests")
	chests.queue_free()
	await _frames(5)

	# 8 — coin rewards + lucky shot (hand-built 640 panels).
	var coin := CoinRewardsPopup.new()
	add_child(coin)
	coin.setup(100000)
	await _frames(30)
	_audit("coin rewards", coin)
	await _shot("coin_rewards")
	coin.queue_free()
	await _frames(5)
	var lucky := LuckyShot.new()
	add_child(lucky)
	lucky.setup()
	await _frames(30)
	_audit("lucky shot", lucky)
	await _shot("lucky_shot")
	lucky.queue_free()
	await _frames(5)

	# 9 — profile popup with a long name / big numbers.
	var av := Control.new()
	av.custom_minimum_size = Vector2(124, 124)
	var av_lab := RoyalUi.label("B", 48, RoyalUi.GOLD_LIGHT, )
	av_lab.set_anchors_preset(Control.PRESET_FULL_RECT)
	av_lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	av_lab.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	av.add_child(av_lab)
	var prof: Dictionary = ProfilePopup.build({
		"known": true, "name": "Buddhika Manoj",
		"id_text": "BuddhikaManoj_1234", "country": "Sri Lanka",
		"rank": "Grand Master", "level": 600, "xp": 299999,
		"world_rank": 1, "winnings": 987654321,
		"balance_coins": 100000, "balance_gems": 25,
		"matches": 12345, "wins": 6789, "streak_cur": 99, "streak_best": 123,
		"striker": {"name": "Golden Striker", "force": 119, "aim": 176, "time": 24},
		"puck": {"name": "Royal Emerald Set", "rarity": "Legendary"},
		"achievements": ["Won 100 online matches in a row"],
	}, av, _vp)
	add_child(prof["dim"])
	await _frames(40)
	_audit("profile popup", prof["dim"])
	await _shot("profile_popup")
	(prof["dim"] as Control).queue_free()
	await _frames(5)

	# 10 — quick chat panel open.
	var qc := QuickChat.new()
	qc.position = Vector2(16, 380)
	add_child(qc)
	await _frames(30)
	_audit("quick chat", qc)
	await _shot("quick_chat")
	qc.queue_free()
	await _frames(5)

	# restore real save byte-for-byte
	if had_save:
		var f := FileAccess.open(Save.SAVE_PATH, FileAccess.WRITE)
		f.store_buffer(saved)
		f.close()
	elif FileAccess.file_exists(Save.SAVE_PATH):
		DirAccess.remove_absolute(Save.SAVE_PATH)
	Save.load_save()
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
