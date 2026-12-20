class_name PlayMenuScreen
extends Control

## Play menu — redesigned 2026-12-15 with the user's OWN new
## Play-choice medallion icons (art/play_user/, supplied Dec 15
## 15:18, white backgrounds already removed): bot, same level,
## 4 players, world tour, info, nearby Wi-Fi, search friend.
## Palace background, PLAY title in his red title banner, his
## back button top-left, info medallion top-right. Every entry
## is a wide palace window (his red banner plate; the bot entry
## his gold plate) with its medallion LARGE at the left edge —
## roughly the window's height, overlapping the edge — and the
## title + subtitle CENTRED inside the window, in the space
## beside the medallion, so nothing overflows the plate.
## No 2-players icon was supplied, so that window stays clean
## with its words centred in the whole window (no invented icon).
##
##   (1) PLAY WITH A BOT — solo vs the computer (free, offline).
##       Routes to the existing solo/BOT flow (Main._start_solo_direct).
##   (2) 2 PLAYERS — 1 VS 1 — tap and it asks for YOUR stake first
##       (any amount up to your balance, 0 = friendly), then
##       auto-connects with one online player who staked the EXACT
##       same amount (equal-stake rule, v8.5 fault 5). Main
##       owns the picker + broke-player routing; this screen never
##       touches net_client.gd.
##   (2b) SAME LEVEL — same 2 player, same-level only:
##       Main._on_play_same_two_players -> start_matchmaking("2p",
##       false, true).
##   (3) 4 PLAYERS — DOUBLES — same as (2), but find_match mode '4p':
##       auto-connects with three online players who staked the
##       exact same amount.
##   WORLD TOUR, NEARBY — SAME WI-FI and SEARCH FRIEND (the
##   name-search / invite flow; the 2P/4P buttons never send
##   invites) are full entries of their own, same size as the
##   rest. The info medallion toggles a palace panel with the
##   stake explanation that used to sit on this screen.
##
## Layout is height-driven: the seven windows share the space
## under the title equally (VBox expand), so the page fills
## 720x1280 and 720x1640 with nothing cut and the safe top kept.
## Medallion size and text size follow each window's height on
## resize. Click/back sounds come from the Sfx global hook
## (every BaseButton; "BackButton" gets the back sound).

signal bot_chosen
signal two_players_chosen
signal same_two_players_chosen
signal four_players_chosen
signal tour_chosen
signal nearby_chosen
signal search_friend_chosen
signal go_back

const DISPLAY_FONT = preload("res://art/royal/Cinzel-Bold.ttf")
const BACK_TEX = preload("res://art/royal/back_btn.png")
const TITLE_TEX = preload("res://art/royal/title_red.png")
const BOT_TEX = preload("res://art/play_user/bot.png")
const SAME_LEVEL_TEX = preload("res://art/play_user/same_level.png")
const FOUR_TEX = preload("res://art/play_user/four.png")
const WORLD_TOUR_TEX = preload("res://art/play_user/world_tour.png")
const INFO_TEX = preload("res://art/play_user/info.png")
const NEARBY_TEX = preload("res://art/play_user/nearby.png")
const SEARCH_FRIEND_TEX = preload("res://art/play_user/search_friend.png")

## The entry buttons, named so tests (and future code) can find
## them without depending on layout order.
var bot_button: Button = null
var two_players_button: Button = null
var same_two_players_button: Button = null
var four_players_button: Button = null
var tour_button: Button = null
var nearby_button: Button = null
var search_friend_button: Button = null
var back_button: Button = null
var info_button: TextureButton = null
var _layouts: Array = []

var _info_dim: ColorRect = null
var _info_panel: Panel = null

## Entrance pop for one header element (mirrors RoyalUi.animate_in:
## slight overshoot, fade in, each element on its own delay).
func _pop(c: Control, delay: float) -> void:
	c.pivot_offset = c.size * 0.5
	var tw := c.create_tween()
	tw.tween_interval(delay)
	tw.tween_callback(func() -> void:
		c.pivot_offset = c.size * 0.5
		c.scale = Vector2(0.86, 0.86)
		c.modulate.a = 0.0)
	tw.tween_property(c, "scale", Vector2.ONE, 0.34).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(c, "modulate:a", 1.0, 0.22)

## Press pop shared by the back and info medallions (same feel
## as RoyalUi.button / RoyalUi.back_button).
func _press_pop(b: BaseButton) -> void:
	b.button_down.connect(func() -> void:
		b.pivot_offset = b.size * 0.5
		b.create_tween().tween_property(b, "scale", Vector2(0.92, 0.92), 0.08))
	b.button_up.connect(func() -> void:
		b.create_tween().tween_property(b, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT))

## One Play-choice entry: a wide palace window (his banner plate,
## gold for the bot) inside an expanding row holder, its
## medallion large over the left edge, title + subtitle centred
## in the window beside the medallion (whole window when no
## medallion was supplied). Sizes follow the row height, so the
## same page fits 720x1280 and 720x1640.
func _entry(root: VBoxContainer, btn_name: String, title: String,
		subtitle: String, icon_tex: Texture2D, gold: bool,
		cb: Callable, index: int) -> Button:
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(0, 118)
	holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(holder)
	# The window itself: inset so the medallion can overlap its
	# left edge and still sit fully on screen.
	var btn := RoyalUi.button("", 30, RoyalUi.GREEN if gold else RoyalUi.DEEP_RED)
	btn.name = btn_name
	btn.custom_minimum_size = Vector2(0, 118)
	btn.anchor_left = 0.0
	btn.anchor_right = 1.0
	btn.anchor_top = 0.0
	btn.anchor_bottom = 1.0
	btn.offset_left = 76.0
	btn.offset_right = -76.0
	btn.offset_top = 0.0
	btn.offset_bottom = 0.0
	btn.clip_contents = false
	btn.pressed.connect(cb)
	holder.add_child(btn)
	var icon: TextureRect = null
	if icon_tex != null:
		icon = TextureRect.new()
		icon.texture = icon_tex
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.z_index = 5
		btn.add_child(icon)
	var title_col := RoyalUi.DARK_TEXT if gold else RoyalUi.GOLD_LIGHT
	var sub_col := Color(0.35, 0.18, 0.04) if gold else RoyalUi.CREAM
	var title_label := RoyalUi.label(title, 30, title_col)
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	btn.add_child(title_label)
	var sub_label := RoyalUi.label(subtitle, 17, sub_col)
	sub_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	btn.add_child(sub_label)
	# Fit medallion + words to the window whenever its height is
	# set (first layout and any resize). Medallion centre sits
	# just inside the window's left edge; the words centre in
	# the remaining window, clear of the medallion and of the
	# plate's ornate right end.
	var layout := func() -> void:
		var h := btn.size.y
		if h < 10.0 or btn.size.x < 10.0:
			return
		var text_left := 36.0
		if icon != null:
			var s := clampf(h - 12.0, 96.0, 156.0)
			icon.size = Vector2(s, s)
			icon.position = Vector2(10.0 - s * 0.5, (h - s) * 0.5)
			icon.pivot_offset = Vector2(s, s) * 0.5
			text_left = 10.0 + s * 0.5 + 14.0
		var text_w := btn.size.x - 28.0 - text_left
		title_label.position = Vector2(text_left, h * 0.5 - 38.0)
		title_label.size = Vector2(text_w, 42.0)
		title_label.add_theme_font_size_override("font_size",
			roundi(clampf(h * 0.21, 27.0, 33.0)))
		sub_label.position = Vector2(text_left, h * 0.5 + 6.0)
		sub_label.size = Vector2(text_w, 28.0)
		sub_label.add_theme_font_size_override("font_size",
			roundi(clampf(h * 0.122, 16.0, 19.0)))
	btn.resized.connect(layout)
	holder.resized.connect(layout)
	_layouts.append(layout)
	layout.call_deferred()
	# The medallion breathes gently on its own phase; the whole
	# window pops in staggered via RoyalUi.animate_in(root).
	if icon != null and is_inside_tree():
		var pulse := icon.create_tween().set_loops()
		pulse.tween_interval(0.55 + float(index) * 0.16)
		pulse.tween_property(icon, "scale", Vector2(1.045, 1.045), 1.05).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		pulse.tween_property(icon, "scale", Vector2.ONE, 1.05).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		pulse.tween_interval(0.7)
	return btn

## The stake explanation, behind the info medallion: a palace
## panel (his card frame) over a dim; tap anywhere to close.
## Text is the explanation this screen always carried.
func _build_info_panel() -> void:
	_info_dim = ColorRect.new()
	_info_dim.color = Color(0.05, 0.01, 0.02, 0.72)
	_info_dim.z_index = 80
	_info_dim.visible = false
	UiKit.full_rect(_info_dim)
	_info_dim.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
			_info_dim.visible = false)
	add_child(_info_dim)
	_info_panel = Panel.new()
	_info_panel.add_theme_stylebox_override("panel", RoyalUi.card_style(RoyalUi.CARD_BG))
	_info_panel.anchor_left = 0.5
	_info_panel.anchor_right = 0.5
	_info_panel.anchor_top = 0.5
	_info_panel.anchor_bottom = 0.5
	_info_panel.offset_left = -300.0
	_info_panel.offset_right = 300.0
	_info_panel.offset_top = -195.0
	_info_panel.offset_bottom = 195.0
	_info_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_info_dim.add_child(_info_panel)
	var medallion := TextureRect.new()
	medallion.texture = INFO_TEX
	medallion.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	medallion.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	medallion.position = Vector2(254, -46)
	medallion.size = Vector2(92, 92)
	medallion.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_info_panel.add_child(medallion)
	var heading := RoyalUi.label("HOW IT WORKS", 30, RoyalUi.GOLD_LIGHT)
	heading.position = Vector2(40, 56)
	heading.size = Vector2(520, 42)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_info_panel.add_child(heading)
	var body := RoyalUi.label("Bot matches are free and pay no coins.\n\n2-player and 4-player matches ask for YOUR stake first — you only meet players who staked the exact same amount. Winner takes the pot (2p) / winning team splits it (4p).", 20, RoyalUi.CREAM)
	body.position = Vector2(56, 112)
	body.size = Vector2(488, 196)
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info_panel.add_child(body)
	var hint := RoyalUi.label("Tap anywhere to close", 16, RoyalUi.GOLD)
	hint.position = Vector2(40, 322)
	hint.size = Vector2(520, 28)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_info_panel.add_child(hint)

func _toggle_info() -> void:
	_info_dim.visible = not _info_dim.visible
	if _info_dim.visible and is_inside_tree():
		_info_panel.pivot_offset = _info_panel.size * 0.5
		_info_panel.scale = Vector2(0.9, 0.9)
		_info_panel.modulate.a = 0.0
		var tw := _info_panel.create_tween()
		tw.tween_property(_info_panel, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(_info_panel, "modulate:a", 1.0, 0.2)

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiKit.full_rect(self)
	# His palace background with the soft dark-red veil.
	RoyalUi.page_bg(self)
	# His back button, top-left, identical on every page (drawn
	# at the same size/place as RoyalUi.back_button; a Button so
	# back_button stays a Button for tests/main).
	back_button = Button.new()
	back_button.name = "BackButton" # Sfx global hook plays the back sound
	back_button.icon = BACK_TEX
	back_button.expand_icon = true
	back_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	back_button.focus_mode = Control.FOCUS_NONE
	for style_name in ["normal", "hover", "pressed", "disabled", "focus"]:
		back_button.add_theme_stylebox_override(style_name, StyleBoxEmpty.new())
	back_button.position = Vector2(16, 14 + RoyalUi.SAFE_TOP)
	back_button.size = Vector2(88, 92)
	back_button.z_index = 60
	back_button.pressed.connect(func() -> void: go_back.emit())
	_press_pop(back_button)
	add_child(back_button)
	# PLAY centred in his red title banner, between the back
	# button and the info medallion.
	var title_holder := Control.new()
	title_holder.position = Vector2(210, 16 + RoyalUi.SAFE_TOP)
	title_holder.size = Vector2(300, 96)
	title_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(title_holder)
	var banner := TextureRect.new()
	banner.texture = TITLE_TEX
	banner.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	banner.stretch_mode = TextureRect.STRETCH_SCALE
	banner.set_anchors_preset(Control.PRESET_FULL_RECT)
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_holder.add_child(banner)
	var title := RoyalUi.label("PLAY", 52, RoyalUi.GOLD_LIGHT)
	title.set_anchors_preset(Control.PRESET_FULL_RECT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title_holder.add_child(title)
	# His info medallion, top-right: toggles the stake panel.
	info_button = TextureButton.new()
	info_button.name = "InfoButton"
	info_button.texture_normal = INFO_TEX
	info_button.ignore_texture_size = true
	info_button.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	info_button.focus_mode = Control.FOCUS_NONE
	info_button.position = Vector2(618, 14 + RoyalUi.SAFE_TOP)
	info_button.size = Vector2(88, 88)
	info_button.z_index = 60
	info_button.pressed.connect(_toggle_info)
	_press_pop(info_button)
	add_child(info_button)
	var sub := RoyalUi.label("Pick how you want to play.", 19, RoyalUi.CREAM)
	sub.position = Vector2(60, 116 + RoyalUi.SAFE_TOP)
	sub.size = Vector2(600, 30)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(sub)
	# The seven entries share the height under the title equally,
	# so both 720x1280 and 720x1640 fill with nothing cut.
	var root := VBoxContainer.new()
	UiKit.full_rect(root)
	root.offset_top = 154.0 + RoyalUi.SAFE_TOP
	root.offset_bottom = -20.0
	root.add_theme_constant_override("separation", 14)
	add_child(root)
	bot_button = _entry(root, "BotButton", "PLAY WITH A BOT",
		"Solo vs the computer — free, offline", BOT_TEX, true,
		func() -> void: bot_chosen.emit(), 0)
	# No 2-players medallion was supplied: clean window, words
	# centred in the whole window.
	two_players_button = _entry(root, "TwoPlayersButton", "2 PLAYERS — 1 VS 1",
		"Auto-connect with one online player", null, false,
		func() -> void: two_players_chosen.emit(), 1)
	same_two_players_button = _entry(root, "SameTwoPlayersButton", "SAME LEVEL",
		"2 players, auto-connect at your level", SAME_LEVEL_TEX, false,
		func() -> void: same_two_players_chosen.emit(), 2)
	four_players_button = _entry(root, "FourPlayersButton", "4 PLAYERS — DOUBLES",
		"Auto-connect with three online players", FOUR_TEX, false,
		func() -> void: four_players_chosen.emit(), 3)
	tour_button = _entry(root, "TourButton", "WORLD TOUR",
		"Travel the world, stage by stage", WORLD_TOUR_TEX, false,
		func() -> void: tour_chosen.emit(), 4)
	nearby_button = _entry(root, "NearbyButton", "NEARBY — SAME WI-FI",
		"Play with someone on your Wi-Fi", NEARBY_TEX, false,
		func() -> void: nearby_chosen.emit(), 5)
	search_friend_button = _entry(root, "SearchFriendButton", "SEARCH FRIEND",
		"Find a friend by name and invite them", SEARCH_FRIEND_TEX, false,
		func() -> void: search_friend_chosen.emit(), 6)
	_build_info_panel()
	if is_inside_tree():
		get_tree().create_timer(0.08).timeout.connect(func() -> void:
			for l in _layouts:
				l.call())
	# Every element animates in separately: header pieces, then
	# the seven windows staggered down the page.
	if is_inside_tree():
		_pop(back_button, 0.0)
		_pop(title_holder, 0.05)
		_pop(info_button, 0.1)
		_pop(sub, 0.15)
		RoyalUi.animate_in(root, 0.07)
