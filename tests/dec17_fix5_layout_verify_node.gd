extends Node
## Dec 17 fix 5/6 visual/layout only: championship plaque inside
## screen + lock + COMING SOON, boards bottom prices inside frame,
## Win/Lose HOME left + CONTINUE right on both, match counts/points
## agree (9 coins, legend PTS), shop SPECIAL OFFERS inside frame,
## no grey scrollbars, profile board = equipped board, pass strip
## inside frame, USING ornate emerald/gold, powers note inside
## frame, short-phone key buttons inside viewport + scroll reaches
## bottom content. NO APK.
## xvfb-run godot --resolution 720x1640 --path . \
##   res://tests/dec17_fix5_layout_verify.tscn -- <outdir>
var OUT := "/tmp/fix5"
var _pass := 0
var _fail := 0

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

func _find_named(root: Node, nm: String) -> Node:
	var nodes: Array = []
	_all(root, nodes)
	for n in nodes:
		if n.name == nm:
			return n
	return null

func _label_with(root: Node, text: String) -> Label:
	var nodes: Array = []
	_all(root, nodes)
	for n in nodes:
		if n is Label and (n as Label).text == text:
			return n
	return null

func _button_with(root: Node, text: String) -> Button:
	var nodes: Array = []
	_all(root, nodes)
	for n in nodes:
		if n is Button and (n as Button).text == text:
			return n
	return null

func _scrolls(root: Node) -> Array:
	var nodes: Array = []
	_all(root, nodes)
	var out: Array = []
	for n in nodes:
		if n is ScrollContainer:
			out.append(n)
	return out

func _bars_hidden(root: Node) -> bool:
	for sc in _scrolls(root):
		if sc.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_AUTO \
				or sc.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_SHOW_ALWAYS \
				or sc.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_AUTO \
				or sc.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_SHOW_ALWAYS:
			return false
	return true

func _inside(rect: Rect2, vp: Vector2, margin: float = 0.0) -> bool:
	return rect.position.x >= -margin and rect.position.y >= -margin \
		and rect.end.x <= vp.x + margin and rect.end.y <= vp.y + margin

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
	var vp := get_viewport().get_visible_rect().size
	print("VIEWPORT: ", vp)
	Save.player_name = "Bm"
	Save.coins = 125000
	Save.gems = 25
	Save.xp = 1200
	Save.equipped_board = "board01"
	Save.owned_boards = ["board01"]
	Save.equipped_puck = "puckset01"
	Save.owned_pucks = ["puckset01"]
	Save.equipped_striker = "striker01"
	Save.owned_strikers = ["striker01"]
	Save.save_now()

	# 1 home championship
	var home = preload("res://scripts/home_dec11.gd").new()
	add_child(home)
	await _frames(20)
	var holder := _find_named(home, "ChampionshipHolder") as Control
	var lock := _find_named(home, "ChampionshipLock") as Control
	var soon := _find_named(home, "ChampionshipComingSoon") as Label
	var title := _find_named(home, "ChampionshipTitle") as Label
	_check("championship holder inside screen",
		holder != null and _inside(holder.get_global_rect(), vp, 2.0),
		str(holder.get_global_rect()) if holder else "null")
	_check("championship lock visible inside holder",
		lock != null and lock.visible and holder != null \
		and holder.get_global_rect().grow(24).encloses(lock.get_global_rect()),
		str(lock.get_global_rect()) if lock else "null")
	_check("championship title + COMING SOON readable size",
		title != null and soon != null and soon.text == "COMING SOON" \
		and title.get_theme_font_size("font_size") >= 20 \
		and soon.get_theme_font_size("font_size") >= 19,
		"%s/%s" % [title.get_theme_font_size("font_size") if title else -1,
			soon.get_theme_font_size("font_size") if soon else -1])
	home.queue_free()
	await _frames(5)

	# 2/6/9/10 equipment: boards, powers, USING style, scrollbars
	var eq = EquipmentDec12.new()
	eq.tab = 1
	add_child(eq)
	await _frames(20)
	var using_btn := _button_with(eq, "USING")
	var sb := using_btn.get_theme_stylebox("normal") if using_btn else null
	_check("USING uses ornate emerald texture style",
		sb is StyleBoxTexture and (sb as StyleBoxTexture).texture == RoyalUi.PRICE_GREEN_TEX,
		str(sb))
	_check("equipment scrollbars hidden", _bars_hidden(eq))
	var scrolls := _scrolls(eq)
	var scroll: ScrollContainer = scrolls[0] if scrolls.size() > 0 else null
	# third-row price button (card index 4/5) inside scroll viewport
	# on tall screens; on short screens scroll must reach it.
	var nodes: Array = []
	_all(eq, nodes)
	var price_btns: Array = []
	for n in nodes:
		if n is Button and (n as Button).text.ends_with("COINS"):
			price_btns.append(n)
	if vp.y >= 1500.0:
		var third_ok := price_btns.size() >= 4
		for i in range(mini(4, price_btns.size())):
			var r := (price_btns[i] as Control).get_global_rect()
			if scroll == null or r.end.y > scroll.get_global_rect().end.y + 2.0:
				third_ok = false
		_check("boards rows 1-3 prices inside frame (tall)", third_ok,
			str(price_btns[3].get_global_rect()) if price_btns.size() > 3 else "few")
	if scroll != null:
		scroll.scroll_vertical = 100000
		await _frames(10)
		var last: Button = price_btns[price_btns.size() - 1] if price_btns.size() > 0 else null
		_check("boards scroll reaches last price inside frame",
			last != null and last.get_global_rect().end.y <= scroll.get_global_rect().end.y + 2.0,
			str(last.get_global_rect()) if last else "null")
	eq.queue_free()
	await _frames(5)

	var eqp = EquipmentDec12.new()
	eqp.tab = 3
	add_child(eqp)
	await _frames(20)
	var note := _find_named(eqp, "PowersNote") as Label
	var pscrolls := _scrolls(eqp)
	var pscroll: ScrollContainer = pscrolls[0] if pscrolls.size() > 0 else null
	_check("powers note inside frame with side space",
		note != null and pscroll != null \
		and note.get_global_rect().position.x >= pscroll.get_global_rect().position.x + 20.0 \
		and note.get_global_rect().end.x <= pscroll.get_global_rect().end.x - 20.0,
		"note=%s scroll=%s" % [note.get_global_rect() if note else Rect2(),
			pscroll.get_global_rect() if pscroll else Rect2()])
	if pscroll != null:
		pscroll.scroll_vertical = 100000
		await _frames(10)
		var magnet := _label_with(eqp, "MAGNET")
		_check("powers scroll reaches MAGNET inside frame",
			magnet != null and magnet.get_global_rect().end.y <= pscroll.get_global_rect().end.y + 2.0,
			str(magnet.get_global_rect()) if magnet else "null")
	eqp.queue_free()
	await _frames(5)

	# 5 shop SPECIAL OFFERS
	var shop = preload("res://scripts/shop_dec12.gd").new()
	add_child(shop)
	await _frames(20)
	var offers := _label_with(shop, "SPECIAL OFFERS")
	var sscrolls := _scrolls(shop)
	var sscroll: ScrollContainer = sscrolls[0] if sscrolls.size() > 0 else null
	if vp.y >= 1500.0:
		_check("shop SPECIAL OFFERS inside frame (tall)",
			offers != null and sscroll != null \
			and offers.get_global_rect().end.y <= sscroll.get_global_rect().end.y - 4.0,
			"offers=%s scroll=%s" % [offers.get_global_rect() if offers else Rect2(),
				sscroll.get_global_rect() if sscroll else Rect2()])
	_check("shop scrollbars hidden", _bars_hidden(shop))
	shop.queue_free()
	await _frames(5)

	# 7 profile board agrees (board01 = Ocean Wave, art present)
	var profile := ProfileScreen.new()
	add_child(profile)
	await _frames(20)
	var board_name: String = str(ShopData.board_by_id(Save.equipped_board)["name"])
	var name_label := _label_with(profile, String(board_name).to_upper())
	_check("profile board name == equipped board",
		name_label != null and String(board_name) == "Ocean Wave",
		"want %s" % board_name)
	_check("board_by_id board20 resolves",
		String(ShopData.board_by_id("board20")["name"]) == "Slate Neon" \
		and String(ShopData.board_by_id("classic")["name"]) == "Classic Wood")
	_check("profile scrollbars hidden", _bars_hidden(profile))
	var prscrolls := _scrolls(profile)
	if prscrolls.size() > 0:
		var prscroll: ScrollContainer = prscrolls[0]
		prscroll.scroll_vertical = 100000
		await _frames(10)
		var stats := _label_with(profile, "COUNTRY RANK RECORD: —")
		_check("profile scroll reaches bottom stats inside frame",
			stats != null and stats.get_global_rect().end.y <= prscroll.get_global_rect().end.y + 2.0,
			str(stats.get_global_rect()) if stats else "null")
	profile.queue_free()
	await _frames(5)

	# 8 pass strip inside frame
	var pass_screen := BmsPassScreen.new()
	add_child(pass_screen)
	await _frames(25)
	var prem: Label = null
	var pnodes: Array = []
	_all(pass_screen, pnodes)
	for n in pnodes:
		if n is Label and (n as Label).text == "PREMIUM TRACK":
			prem = n
	var upgrade := _button_with(pass_screen, "UPGRADE — " + BmsPass.PREMIUM_PRICE)
	_check("pass PREMIUM TRACK + UPGRADE inside screen/frame",
		prem != null and upgrade != null \
		and prem.get_global_rect().position.x >= 80.0 \
		and upgrade.get_global_rect().end.x <= vp.x - 80.0 \
		and _inside(upgrade.get_global_rect(), vp, 2.0),
		"prem=%s up=%s" % [prem.get_global_rect() if prem else Rect2(),
			upgrade.get_global_rect() if upgrade else Rect2()])
	pass_screen.queue_free()
	await _frames(5)

	# 3 win/lose sides + short fit
	for won in [true, false]:
		var flow := WinLoseFlow.new()
		flow.won = won
		flow.win_coins = 60000
		flow.coins_claimable = 60000
		flow.bonus_base = 60000
		flow.win_gems = WinLoseFlow.gems_for_pot(60000)
		flow.chest_awarded = true
		flow.entry_fee = 30000
		flow.player_name = "Bm"
		flow.opponent_name = "VISHAN"
		add_child(flow)
		await _frames(3)
		flow.show_banner()
		await _frames(20)
		var home_btn := _button_with(flow, "HOME")
		var cont_btn := _button_with(flow, "CONTINUE")
		var tag := "win" if won else "lose"
		_check(tag + " HOME left, CONTINUE right",
			home_btn != null and cont_btn != null \
			and home_btn.get_global_rect().position.x < cont_btn.get_global_rect().position.x,
			"home=%s cont=%s" % [home_btn.get_global_rect() if home_btn else Rect2(),
				cont_btn.get_global_rect() if cont_btn else Rect2()])
		_check(tag + " HOME/CONTINUE fully inside viewport",
			home_btn != null and cont_btn != null \
			and _inside(home_btn.get_global_rect(), vp, 2.0) \
			and _inside(cont_btn.get_global_rect(), vp, 2.0),
			"home=%s cont=%s vp=%s" % [home_btn.get_global_rect() if home_btn else Rect2(),
				cont_btn.get_global_rect() if cont_btn else Rect2(), vp])
		flow.queue_free()
		await _frames(5)

	# 4 match counts/points + AIM/pause inside
	var ms := MatchScreen.new()
	ms.setup("online", 1, Stakes.band_for_stake(100), "VISHAN", 5, null, 0, 100, 100)
	add_child(ms)
	await _frames(25)
	_check("match score labels say coins + pts",
		String(ms._my_score_label.text) == "0/9 coins · 0 pts" \
		and String(ms._opp_score_label.text) == "0/9 coins · 0 pts",
		"%s / %s" % [ms._my_score_label.text, ms._opp_score_label.text])
	_check("legend values are points (10/10/+25)",
		GoldCheckPointLegend.points_text("white") == "10" \
		and GoldCheckPointLegend.points_text("queen") == "+25")
	var aim := _find_named(ms, "AimToggle") as Control
	var pause := _find_named(ms, "PauseButton") as Control
	_check("match AIM + pause inside viewport",
		aim != null and pause != null \
		and _inside(aim.get_global_rect(), vp, 2.0) \
		and _inside(pause.get_global_rect(), vp, 2.0),
		"aim=%s pause=%s" % [aim.get_global_rect() if aim else Rect2(),
			pause.get_global_rect() if pause else Rect2()])
	ms.queue_free()
	await _frames(5)

	# 11 world tour BACK clear of cards
	var wt := TourStageSelectScreen.new()
	add_child(wt)
	await _frames(20)
	var back := _find_named(wt, "BackButton") as Control
	var wscrolls := _scrolls(wt)
	var wscroll: ScrollContainer = wscrolls[0] if wscrolls.size() > 0 else null
	_check("world tour BACK inside viewport, clear of card scroll",
		back != null and wscroll != null and _inside(back.get_global_rect(), vp, 2.0) \
		and wscroll.get_global_rect().end.y <= back.get_global_rect().position.y + 2.0,
		"back=%s scroll=%s" % [back.get_global_rect() if back else Rect2(),
			wscroll.get_global_rect() if wscroll else Rect2()])
	_check("world tour scrollbars hidden", _bars_hidden(wt))
	wt.queue_free()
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
