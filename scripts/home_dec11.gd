class_name HomeDec11
extends Control

## Dec 11/12 home: ChatGPT element art, everything animated.
## Design space 841x1870, scaled to fit viewport (720x1640 phone).
signal carrom_chosen
signal bot_chosen
signal discpool_chosen
signal freestyle_chosen
signal arena_chosen
signal lucky_shot_chosen
signal chests_chosen
signal daily_chosen
signal leaderboard_chosen
signal shop_chosen
signal friends_chosen
signal equipment_chosen
signal events_chosen
signal profile_chosen
signal settings_chosen
signal mail_chosen
signal adfree_chosen
signal doubles_chosen
signal same_level_chosen
signal nearby_chosen
signal search_friend_chosen
signal nav_friends
signal nav_leaderboard
signal nav_home
signal nav_equipment
signal nav_store
signal achievements_chosen
signal open_shop
signal open_shop_currency
signal open_howto
signal open_aim_assist
signal watch_ad_coins
signal watch_ad_daily
signal sign_out_requested
signal save_progress_requested
signal sign_in_requested
signal play_broke_bot
signal profile_requested
signal pass_requested
signal invite_accept_chosen(invite)
signal invite_send_chosen(player)
signal group_invite_send_chosen(players)

const DW := 841.0
const DH := 1870.0

var coins_label: Label
var gems_label: Label
var level_label: Label
var _home_frame_overlay: ProfileFrame.Overlay = null
var _home_avatar_pic: TextureRect = null
var _home_avatar_frame_rect := Rect2()
var _t := 0.0
var _anim: Array = []  # [node, base_pos, kind, phase]

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := TextureRect.new()
	bg.texture = load("res://art/home_user/bg.jpg")
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	# Dec 18 graphics quality: living home ambience — soft gold
	# sparkles over the palace bg (10 stars, ~30 fps, hidden-stops)
	# + a breathing glow behind the primary BOT play button. Both
	# sit above the bg and below every live control, never eat
	# taps, and replace the old dead HomeAmbient redraw waste.
	var sc0 := _scale()
	if RemoteFlags.home_fx: # server kill-switch, cached + live
		var glow := PolishFx.glow(self, Rect2(165 * sc0.x, 575 * sc0.y,
			230 * sc0.x, 210 * sc0.y))
		glow.name = "HomeFxGlow"
		var spark := PolishFx.sparkles(self, Rect2(Vector2.ZERO, size),
			Color(1, 0.85, 0.3), 10, 18)
		spark.name = "HomeFxSparkles"
	var profile_plate := _u("profile_top", Rect2(0, 88, 300, 140), "profile_requested")
	# Dec 16 (user): his exact supplied frame by real level/world
	# rank around the profile pic on the home plate too (rides
	# the plate's bob as its child; refresh() re-tiers it).
	var plate_h := profile_plate.size.y
	var pf_frame := TextureRect.new()
	pf_frame.name = "HomeLevelFrameTex"
	pf_frame.texture = ProfileFrame.texture_for(1)
	pf_frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pf_frame.stretch_mode = TextureRect.STRETCH_SCALE
	pf_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pf_frame.size = Vector2(plate_h, plate_h)
	# Clamp inside the screen edge: nothing of the frame is cut.
	pf_frame.position = Vector2(maxf(2.0,
		profile_plate.size.x * 0.20 - plate_h * 0.5), 0)
	# Dec 17: my chosen cartoon icon / Google / uploaded photo
	# inside the supplied frame hole on the home plate.
	_home_avatar_pic = TextureRect.new()
	_home_avatar_pic.name = "HomeAvatarPic"
	_home_avatar_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_home_avatar_pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_home_avatar_pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_home_avatar_frame_rect = Rect2(pf_frame.position, Vector2(plate_h, plate_h))
	profile_plate.add_child(_home_avatar_pic)
	profile_plate.add_child(pf_frame)
	var pf_overlay := ProfileFrame.apply(pf_frame, profile_plate, 1)
	pf_overlay.set_anchors_preset(Control.PRESET_TOP_LEFT)
	pf_overlay.size = Vector2(plate_h, plate_h)
	pf_overlay.position = pf_frame.position
	pf_overlay.name = "HomeLevelFrame"
	_home_frame_overlay = pf_overlay
	_u("coins", Rect2(310, 93, 250, 90), "open_shop_currency")
	_u("gems", Rect2(575, 93, 250, 90), "open_shop_currency")
	coins_label = _label(Rect2(330, 108, 150, 60), "100,000")
	gems_label = _label(Rect2(595, 108, 150, 60), "0")
	level_label = _label(Rect2(70, 230, 170, 42), "LV 1")
	# Dec 15: no duplicate gem pill visual (it read as a second
	# empty gem balance); the daily-bonus tap zone stays.
	_zone(Rect2(520, 193, 300, 80), "watch_ad_daily", null)
	_u("shop", Rect2(5, 300, 130, 145), "nav_store")
	_u("equip", Rect2(5, 460, 130, 145), "nav_equipment")
	_u("friends", Rect2(5, 620, 130, 145), "nav_friends")
	_u("leader", Rect2(5, 780, 130, 145), "nav_leaderboard")
	_u("wheel", Rect2(706, 300, 130, 145), "lucky_shot_chosen") # Dec31: wheel opens Lucky Shot spin, NOT Victory Chests
	_u("chest", Rect2(706, 460, 130, 145), "chests_chosen")
	_u("mail", Rect2(706, 620, 130, 145), "mail_chosen")
	_u("settings", Rect2(706, 780, 130, 145), "_settings")
	# v12.8 (user Dec 15 night): BOT opens the Easy/Hard choice —
	# it was wired to discpool_chosen, so stage/city cards appeared
	# stacked over the VS screen and no bot game ever started.
	var bot_btn := _u("bot", Rect2(150, 560, 260, 240), "bot_chosen")
	if RemoteFlags.home_fx:
		PolishFx.gold_shimmer(bot_btn, 3.5) # primary play CTA
	_u("2p", Rect2(430, 560, 260, 240), "carrom_chosen")
	_u("4p", Rect2(150, 820, 260, 240), "doubles_chosen")
	_u("free", Rect2(430, 820, 260, 240), "freestyle_chosen")
	# Dec 15 16:28 (user): the duplicate Play page is REMOVED.
	# WORLD TOUR / NEARBY / SEARCH FRIEND live here on home, in
	# the empty space below the four mode buttons and above the
	# bottom bar (his home screenshot 6270), balanced as one row
	# of three medallions on red plates — his own icons (world
	# 6256, Wi-Fi 6255, search 6257, in art/play_user/), 3D
	# Cinzel labels centred inside each plate, nothing cut at
	# 720x1640 or 720x1280. SAME LEVEL (only on the old Play
	# page) stays reachable as one slim wide plate centred
	# under the row, clear of the modes, side buttons and the
	# bottom bar. Sounds: the overlay Buttons get the Sfx
	# global click hook like every other home button.
	_lower_mode("WorldTourButton", "WORLD TOUR",
		"res://art/play_user/world_tour.png",
		Rect2(22, 1115, 252, 265), "arena_chosen", 33)
	_lower_mode("NearbyButton", "NEARBY",
		"res://art/play_user/nearby.png",
		Rect2(294, 1115, 252, 265), "nearby_chosen", 33)
	_lower_mode("SearchFriendButton", "SEARCH FRIEND",
		"res://art/play_user/search_friend.png",
		Rect2(566, 1115, 252, 265), "search_friend_chosen", 27)
	_same_level_plate()
	_championship_plate()
	_u("home", Rect2(5, 1680, 160, 165), "nav_home")
	_u("pass", Rect2(170, 1680, 160, 165), "pass_requested")
	_u("events", Rect2(340, 1660, 170, 185), "events_chosen")
	_u("howto", Rect2(515, 1680, 160, 165), "open_howto")
	_u("profile", Rect2(680, 1680, 160, 165), "profile_requested")
	# Text rides WITH its pill image (same phase, same bob).
	_anim.append([coins_label, coins_label.position, "bob", float("coins".hash() % 628) / 100.0])
	_anim.append([gems_label, gems_label.position, "bob", float("gems".hash() % 628) / 100.0])
	_anim.append([level_label, level_label.position, "bob", float("profile_top".hash() % 628) / 100.0])
	# Coins/gems/chest sparkle (gold, pink, gold).
	var sc2 := _scale()
	if RemoteFlags.home_fx:
		var sp1 := RoyalUi.sparkle(self, Vector2(435 * sc2.x, 138 * sc2.y), Vector2(90 * sc2.x, 26 * sc2.y), Color(1, 0.85, 0.3), 22)
		sp1.name = "HomeFxCoins"
		var sp2 := RoyalUi.sparkle(self, Vector2(700 * sc2.x, 138 * sc2.y), Vector2(90 * sc2.x, 26 * sc2.y), Color(1.0, 0.55, 0.70), 20)
		sp2.name = "HomeFxGems"
		if QualityManager.tier == "full": # Jan1: 3rd emitter full only
			var sp3 := RoyalUi.sparkle(self, Vector2(771 * sc2.x, 532 * sc2.y), Vector2(46 * sc2.x, 40 * sc2.y), Color(1, 0.85, 0.3), 24)
			sp3.name = "HomeFxChest"
	refresh()
	PolishFx.fade_in(self, 0.18) # gentle home entrance (Dec 18)

## Live server kill-switch: stop FX already on screen. Icon
## bob/pulse motion itself stays (the player likes it moving).
func set_home_fx_enabled(enabled: bool) -> void:
	if enabled:
		return
	var stack: Array = [self]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n != self and (String(n.name).begins_with("HomeFx")
				or String(n.name) == "GoldShimmer"):
			if n is CPUParticles2D:
				(n as CPUParticles2D).emitting = false
			n.set_process(false)
			if n is CanvasItem:
				(n as CanvasItem).visible = false

func _u(tex_name: String, r: Rect2, sig: String) -> TextureRect:
	var sc := _scale()
	var tr := TextureRect.new()
	tr.texture = load("res://art/home_user/" + tex_name + ".png")
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.position = Vector2(r.position.x * sc.x, r.position.y * sc.y)
	tr.size = Vector2(r.size.x * sc.x, r.size.y * sc.y)
	tr.pivot_offset = tr.size * 0.5
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tr)
	# Dec 15 (user): each element its own animation — mode/chest/
	# wheel pulse, the rest bob; phase from the name so the text
	# label over a pill can ride the exact same motion.
	var kind := "pulse" if tex_name in ["chest", "wheel", "bot", "2p", "4p", "free"] else "bob"
	_anim.append([tr, tr.position, kind, float(tex_name.hash() % 628) / 100.0])
	if sig != "":
		_zone(r, sig, tr)
	return tr

## One lower-home mode: his medallion icon over his red banner
## plate, 3D Cinzel title centred inside the plate (RoyalUi
## label = outline + drop shadow), the whole entry pulsing as
## one element and squashing on press. The invisible overlay
## Button covers icon + plate, is named for tests, and gets
## the Sfx click sound from the global BaseButton hook.
func _lower_mode(btn_name: String, title: String, icon_path: String,
		r: Rect2, sig: String, font_design: int) -> void:
	var sc := _scale()
	var holder := Control.new()
	holder.position = Vector2(r.position.x * sc.x, r.position.y * sc.y)
	holder.size = Vector2(r.size.x * sc.x, r.size.y * sc.y)
	holder.pivot_offset = holder.size * 0.5
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	var icon := TextureRect.new()
	icon.texture = load(icon_path)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.position = Vector2(31 * sc.x, 0)
	icon.size = Vector2(190 * sc.x, 195 * sc.y)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(icon)
	var plate := TextureRect.new()
	plate.texture = load("res://art/royal/banner_red.png")
	plate.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	plate.stretch_mode = TextureRect.STRETCH_SCALE
	plate.position = Vector2(0, 173 * sc.y)
	plate.size = Vector2(r.size.x * sc.x, 92 * sc.y)
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(plate)
	var l := RoyalUi.label(title, maxi(18, int(font_design * sc.x)),
		RoyalUi.GOLD_LIGHT)
	l.position = Vector2(14 * sc.x, 173 * sc.y)
	l.size = Vector2((r.size.x - 28) * sc.x, 92 * sc.y)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	holder.add_child(l)
	_anim.append([holder, holder.position, "pulse",
		float(btn_name.hash() % 628) / 100.0])
	var b := Button.new()
	b.name = btn_name
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.position = holder.position
	b.size = holder.size
	add_child(b)
	b.pressed.connect(func() -> void: emit_signal(sig))
	b.button_down.connect(func() -> void:
		holder.scale = Vector2(0.95, 0.93))
	b.button_up.connect(func() -> void: holder.scale = Vector2.ONE)

## SAME LEVEL slim plate under the three lower modes: his
## same-level medallion overlapping the left end of his red
## banner plate, 3D Cinzel title centred in the plate beside
## it. Same press/sound behaviour as _lower_mode.
func _same_level_plate() -> void:
	var sc := _scale()
	var r := Rect2(22, 1396, 390, 128) # Dec 17 fix5: taller plate row
	var holder := Control.new()
	holder.position = Vector2(r.position.x * sc.x, r.position.y * sc.y)
	holder.size = Vector2(r.size.x * sc.x, r.size.y * sc.y)
	holder.pivot_offset = holder.size * 0.5
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	var plate := TextureRect.new()
	plate.texture = load("res://art/royal/banner_red.png")
	plate.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	plate.stretch_mode = TextureRect.STRETCH_SCALE
	plate.size = holder.size
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(plate)
	var icon := TextureRect.new()
	icon.texture = load("res://art/play_user/same_level.png")
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.position = Vector2(-6 * sc.x, -14 * sc.y)
	icon.size = Vector2(132 * sc.x, 132 * sc.y)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(icon)
	var l := RoyalUi.label("SAME LEVEL", maxi(20, int(35 * sc.x)),
		RoyalUi.GOLD_LIGHT)
	l.position = Vector2(86 * sc.x, 0)
	l.size = Vector2((r.size.x - 110) * sc.x, r.size.y * sc.y)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	holder.add_child(l)
	_anim.append([holder, holder.position, "pulse",
		float("SameLevelButton".hash() % 628) / 100.0])
	var b := Button.new()
	b.name = "SameLevelButton"
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.position = Vector2(r.position.x * sc.x, r.position.y * sc.y)
	b.size = Vector2(r.size.x * sc.x, r.size.y * sc.y)
	add_child(b)
	b.pressed.connect(func() -> void: emit_signal("same_level_chosen"))
	b.button_down.connect(func() -> void:
		holder.scale = Vector2(0.96, 0.94))
	b.button_up.connect(func() -> void: holder.scale = Vector2.ONE)

## CHAMPIONSHIP (Dec 16 22:46, user): full championship play is a
## FUTURE update with its own mode icon. The icon is prepared now
## at the same premium royal quality as the other mode medallions
## and VISIBLE on home beside SAME LEVEL, but clearly locked:
## dimmed grey-gold, COMING SOON written on the plate, and tapping
## it only shakes + shows the coming-soon note — it never starts
## a championship mode. One board per match stays the game.
func _championship_plate() -> void:
	var sc := _scale()
	# Dec 17 fix5: fully inside the screen (right edge 818/841),
	# taller plate, bright readable text, visible gold lock.
	var r := Rect2(428, 1396, 390, 128)
	var holder := Control.new()
	holder.name = "ChampionshipHolder"
	holder.position = Vector2(r.position.x * sc.x, r.position.y * sc.y)
	holder.size = Vector2(r.size.x * sc.x, r.size.y * sc.y)
	holder.pivot_offset = holder.size * 0.5
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Locked look comes from the gold padlock + COMING SOON, not
	# from dimming the whole plaque unreadable (Dec 17 fix5).
	add_child(holder)
	var plate := TextureRect.new()
	plate.texture = load("res://art/royal/banner_red.png")
	plate.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	plate.stretch_mode = TextureRect.STRETCH_SCALE
	plate.size = holder.size
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(plate)
	var icon := TextureRect.new()
	icon.name = "ChampionshipIcon"
	icon.texture = load("res://art/play_user/championship.png")
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.position = Vector2(-2 * sc.x, -8 * sc.y)
	icon.size = Vector2(140 * sc.x, 140 * sc.y)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(icon)
	var lock := TextureRect.new()
	lock.name = "ChampionshipLock"
	lock.texture = load("res://art/world_tour/lock_gold.png")
	lock.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	lock.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	lock.position = Vector2(96 * sc.x, -20 * sc.y)
	lock.size = Vector2(46 * sc.x, 64 * sc.y)
	lock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(lock)
	var l := RoyalUi.label("CHAMPIONSHIP", maxi(18, int(28 * sc.x)),
		RoyalUi.GOLD_LIGHT)
	l.name = "ChampionshipTitle"
	l.position = Vector2(128 * sc.x, 14 * sc.y)
	l.size = Vector2((r.size.x - 142) * sc.x, 52 * sc.y)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	holder.add_child(l)
	var soon := RoyalUi.label("COMING SOON", maxi(16, int(26 * sc.x)),
		Color(1.0, 0.86, 0.40))
	soon.name = "ChampionshipComingSoon"
	soon.position = Vector2(128 * sc.x, 66 * sc.y)
	soon.size = Vector2((r.size.x - 142) * sc.x, 46 * sc.y)
	soon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	soon.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	holder.add_child(soon)
	_anim.append([holder, holder.position, "bob",
		float("ChampionshipButton".hash() % 628) / 100.0])
	var b := Button.new()
	b.name = "ChampionshipButton"
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.position = holder.position
	b.size = holder.size
	add_child(b)
	b.pressed.connect(func() -> void: _championship_locked_tap(holder))

## Locked tap: a small shake + a COMING SOON note above the plate.
## No signal, no mode — championship does not exist yet.
func _championship_locked_tap(holder: Control) -> void:
	var sc := _scale()
	var base_x := holder.position.x
	var tw := create_tween().bind_node(holder)
	for dx in [-8.0, 8.0, -5.0, 5.0, 0.0]:
		tw.tween_property(holder, "position:x", base_x + dx * sc.x, 0.05)
	var note := RoyalUi.label("Championship — COMING SOON!", maxi(16, int(28 * sc.x)),
		Color(1.0, 0.86, 0.40))
	note.name = "ChampionshipNote"
	note.position = Vector2(428 * sc.x, 1340 * sc.y)
	note.size = Vector2(390 * sc.x, 48 * sc.y)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(note)
	var ntw := create_tween().bind_node(note)
	ntw.tween_interval(1.6)
	ntw.tween_property(note, "modulate:a", 0.0, 0.4)
	ntw.tween_callback(note.queue_free)

func _icon(tex_name: String, r: Rect2, sig: String) -> void:
	var sc := _scale()
	var tr := TextureRect.new()
	tr.texture = load("res://art/dec13_named/" + tex_name + ".png")
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.position = Vector2(r.position.x * sc.x, r.position.y * sc.y)
	tr.size = Vector2(r.size.x * sc.x, r.size.y * sc.y)
	tr.pivot_offset = tr.size * 0.5
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tr)
	_anim.append([tr, tr.position, "bob", randf() * TAU])
	if sig != "":
		_zone(r, sig, tr)

func _card(tex_name: String, r: Rect2, sig: String) -> void:
	var sc := _scale()
	var tr := TextureRect.new()
	tr.texture = load("res://art/dec13_named/" + tex_name + ".png")
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.position = Vector2(r.position.x * sc.x, r.position.y * sc.y)
	tr.size = Vector2(r.size.x * sc.x, r.size.y * sc.y)
	tr.pivot_offset = tr.size * 0.5
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tr)
	_anim.append([tr, tr.position, "shine", 0.0])
	if sig != "":
		_zone(r, sig, tr)

func _mode_btn(text: String, r: Rect2, sig: String, tex: String) -> void:
	var sc := _scale()
	var tr := TextureRect.new()
	tr.texture = load("res://art/dec13_named/" + tex + ".png")
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.position = Vector2(r.position.x * sc.x, r.position.y * sc.y)
	tr.size = Vector2(r.size.x * sc.x, r.size.y * sc.y)
	tr.pivot_offset = tr.size * 0.5
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tr)
	_anim.append([tr, tr.position, "pulse", randf() * TAU])
	var l := _label(r, text)
	l.add_theme_font_size_override("font_size", int(64 * sc.x))
	_zone(r, sig, tr)

func _scale() -> Vector2:
	var s := get_viewport_rect().size
	if s.x <= 0.0:
		s = Vector2(720, 1640)
	return Vector2(s.x / DW, s.y / DH)

func _add(tex_name: String, r: Rect2, sig: String, kind: String) -> void:
	var sc := _scale()
	var tr := TextureRect.new()
	tr.texture = load("res://art/home_dec11/" + tex_name + ".png")
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.position = Vector2(r.position.x * sc.x, r.position.y * sc.y)
	tr.size = Vector2(r.size.x * sc.x, r.size.y * sc.y)
	tr.pivot_offset = tr.size * 0.5
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tr)
	_anim.append([tr, tr.position, kind, randf() * TAU])
	if sig != "":
		_zone(r, sig, tr)

func _zone(r: Rect2, sig: String, squash: TextureRect = null) -> void:
	var sc := _scale()
	var b := Button.new()
	b.flat = true
	b.position = Vector2(r.position.x * sc.x, r.position.y * sc.y)
	b.size = Vector2(r.size.x * sc.x, r.size.y * sc.y)
	b.focus_mode = Control.FOCUS_NONE
	add_child(b)
	b.pressed.connect(func() -> void:
		if sig.begins_with("_"):
			call(sig)
		else:
			emit_signal(sig))
	if squash != null:
		b.button_down.connect(func() -> void: squash.scale = Vector2(0.96, 0.94))
		b.button_up.connect(func() -> void: squash.scale = Vector2.ONE)

func _label(r: Rect2, text: String) -> Label:
	var sc := _scale()
	var l := Label.new()
	l.text = text
	l.position = Vector2(r.position.x * sc.x, r.position.y * sc.y)
	l.size = Vector2(r.size.x * sc.x, r.size.y * sc.y)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", load("res://art/royal/Cinzel-Bold.ttf"))
	l.add_theme_font_size_override("font_size", int(38 * sc.x))
	l.add_theme_color_override("font_color", Color(1,0.85,0.35))
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l

func _maybe_golden_trial() -> void:
	var sv = get_node_or_null("/root/Save")
	if sv == null:
		return
	if int(sv.get("matches_played")) < 20:
		return
	if bool(sv.get("golden_trial_offered")):
		return
	if "golden" in sv.get("owned_strikers"):
		return
	sv.set("golden_trial_offered", true)
	sv.call("save")
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.65)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.size = get_viewport_rect().size
	dim.z_index = 50
	add_child(dim)
	var vs := get_viewport_rect().size
	var panel := Panel.new()
	panel.size = Vector2(vs.x * 0.84, 560)
	panel.position = Vector2(vs.x * 0.08, vs.y * 0.28)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.32, 0.05, 0.08)
	sb.border_color = Color(1, 0.8, 0.25)
	sb.set_border_width_all(6)
	sb.set_corner_radius_all(28)
	panel.add_theme_stylebox_override("panel", sb)
	dim.add_child(panel)
	var title := Label.new()
	title.text = "Golden Striker FREE!"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", load("res://art/royal/Cinzel-Bold.ttf"))
	title.add_theme_font_size_override("font_size", 50)
	title.add_theme_color_override("font_color", Color(1, 0.85, 0.3))
	title.size = Vector2(panel.size.x, 80)
	title.position.y = 30
	panel.add_child(title)
	var body := Label.new()
	body.text = "You played 20 matches!\nClaim the Golden Striker and play\n2 games FREE with it!"
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_theme_font_override("font", load("res://art/royal/Cinzel-Bold.ttf"))
	body.add_theme_font_size_override("font_size", 38)
	body.add_theme_color_override("font_color", Color.WHITE)
	body.size = Vector2(panel.size.x - 40, 220)
	body.position = Vector2(20, 130)
	panel.add_child(body)
	var claim := Button.new()
	claim.text = "CLAIM"
	claim.add_theme_font_override("font", load("res://art/royal/Cinzel-Bold.ttf"))
	claim.add_theme_font_size_override("font_size", 48)
	claim.size = Vector2(panel.size.x - 100, 110)
	claim.position = Vector2(50, 380)
	panel.add_child(claim)
	claim.pressed.connect(func() -> void:
		sv.set("striker_before_trial", String(sv.get("equipped_striker")))
		sv.set("equipped_striker", "golden")
		sv.set("golden_trial_left", 2)
		sv.call("save")
		dim.queue_free())

func _settings() -> void:
	emit_signal("settings_chosen")
	# Dec 15 (user): palace settings — ornate panel, SETTINGS
	# fitting inside his red title banner, palace banner buttons
	# with centred text, animated in. Sound/Vibration keep their
	# Save keys + AudioServer mute; HOW TO PLAY / ACHIEVEMENTS
	# emit the existing signals main.gd already connects.
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.66)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.size = get_viewport_rect().size
	dim.z_index = 60
	add_child(dim)
	var vs := get_viewport_rect().size
	var pw := minf(vs.x * 0.88, 640.0)
	var ph := minf(762.0, vs.y - 120.0)
	var panel := Panel.new()
	panel.size = Vector2(pw, ph)
	panel.position = Vector2((vs.x - pw) * 0.5, (vs.y - ph) * 0.5)
	panel.add_theme_stylebox_override("panel", RoyalUi.card_style())
	panel.pivot_offset = panel.size * 0.5
	dim.add_child(panel)
	# Title banner overlapping the panel top, text centred and
	# fitting inside it (banner is wider than the word needs).
	var banner := TextureRect.new()
	banner.texture = load("res://art/royal/title_red.png")
	banner.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	banner.stretch_mode = TextureRect.STRETCH_SCALE
	banner.size = Vector2(pw * 0.82, 118)
	banner.position = Vector2(pw * 0.09, 26)
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(banner)
	var title := Label.new()
	title.text = "SETTINGS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", load("res://art/royal/Cinzel-Bold.ttf"))
	title.add_theme_font_size_override("font_size", 46)
	title.add_theme_color_override("font_color", RoyalUi.GOLD_LIGHT)
	title.add_theme_color_override("font_outline_color", Color(0.12, 0.02, 0.03, 0.9))
	title.add_theme_constant_override("outline_size", 6)
	title.size = banner.size
	title.position = banner.position
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(title)
	var sv = get_node_or_null("/root/Save")
	var rows := [["SOUND", "sound_on"], ["VIBRATION", "vibration_on"]]
	var by := 178.0
	for i in range(rows.size()):
		var b := RoyalUi.button("", 40)
		var key: String = rows[i][1]
		var row_name: String = rows[i][0]
		var on := true
		if sv != null:
			on = bool(sv.get(key))
		b.text = row_name + ":  " + ("ON" if on else "OFF")
		b.size = Vector2(pw - 110, 92)
		b.position = Vector2(55, by)
		panel.add_child(b)
		b.pressed.connect(func() -> void:
			if sv != null:
				var now := not bool(sv.get(key))
				if key == "sound_on" and sv.has_method("set_sound_on"):
					# Dec 17 fix6: one truth — gate + bus + ads + save.
					sv.call("set_sound_on", now)
				else:
					sv.set(key, now)
					if sv.has_method("save"):
						sv.call("save")
				b.text = row_name + ":  " + ("ON" if now else "OFF"))
		by += 112.0
	var howto := RoyalUi.button("HOW TO PLAY", 40)
	howto.size = Vector2(pw - 110, 92)
	howto.position = Vector2(55, by)
	panel.add_child(howto)
	howto.pressed.connect(func() -> void:
		dim.queue_free()
		emit_signal("open_howto"))
	by += 112.0
	var ach := RoyalUi.button("ACHIEVEMENTS", 40)
	ach.size = Vector2(pw - 110, 92)
	ach.position = Vector2(55, by)
	panel.add_child(ach)
	ach.pressed.connect(func() -> void:
		dim.queue_free()
		emit_signal("achievements_chosen"))
	by += 112.0
	var close := RoyalUi.button("CLOSE", 40, RoyalUi.GREEN)
	close.size = Vector2(pw - 110, 92)
	close.position = Vector2(55, by)
	panel.add_child(close)
	close.pressed.connect(dim.queue_free)
	# Animated in: panel pops, banner/buttons stagger as their
	# own elements (text rides inside each button).
	panel.scale = Vector2(0.86, 0.86)
	panel.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(panel, "scale", Vector2.ONE, 0.32) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(panel, "modulate:a", 1.0, 0.2)
	RoyalUi.animate_in(panel, 0.06)

func refresh() -> void:
	if coins_label == null:
		return
	# Save autoload values when available; preview defaults otherwise.
	if Engine.has_singleton("Save") or get_node_or_null("/root/Save") != null:
		var sv = get_node_or_null("/root/Save")
		if sv != null:
			coins_label.text = _fmt(int(sv.get("coins")))
			gems_label.text = _fmt(int(sv.get("gems")))
			level_label.text = "LV %d" % int(sv.call("level"))
			if _home_frame_overlay != null:
				_home_frame_overlay.set_level(int(sv.call("level")),
					int(sv.get("world_rank")))
			if _home_avatar_pic != null:
				_home_avatar_pic.texture = RoyalUi.avatar_texture(
					String(sv.call("effective_avatar_id")))
				var pr := ProfileFrame.photo_rect(int(sv.call("level")),
					int(sv.get("world_rank")), _home_avatar_frame_rect.size)
				_home_avatar_pic.position = _home_avatar_frame_rect.position + pr.position
				_home_avatar_pic.size = pr.size
				_home_avatar_pic.visible = _home_avatar_pic.texture != null

func _fmt(n: int) -> String:
	var s := str(n)
	var out := ""
	while s.length() > 3:
		out = "," + s.right(3) + out
		s = s.left(s.length() - 3)
	return s + out

var _anim_accum := 0.0

func _process(delta: float) -> void:
	_t += delta
	# Dec 18 graphics quality: bob/glow/shine transforms at
	# ~30 fps like every other ambient system (was every frame).
	# _t still advances on the real clock, so motion is identical,
	# just stepped at 30 Hz — invisible for slow bobs/pulses.
	_anim_accum += delta
	if _anim_accum < QualityManager.anim_step():
		return
	_anim_accum = 0.0
	for a in _anim:
		var node: Control = a[0]
		var base: Vector2 = a[1]
		var kind: String = a[2]
		var ph: float = a[3]
		match kind:
			"bob":
				node.position.y = base.y + sin(_t * 2.0 + ph) * 4.0
			"glow":
				var k := 1.0 + sin(_t * 2.4 + ph) * 0.012
				if node.scale.x >= 0.99:
					node.scale = Vector2(k, k)
				# Jan1: no modulate on large textures any tier;
				# scale/position motion stays, blend recomposite goes.
			"shine", "pulse":
				var k2 := 1.0 + sin(_t * 3.0 + ph) * 0.02
				node.scale = Vector2(k2, k2)

func _add_mode(i: int, rect: Rect2, sig: String) -> void:
	var b := TextureButton.new()
	b.texture_normal = load("res://art/shop_dec12/mode%d.png" % i)
	b.ignore_texture_size = true
	b.stretch_mode = TextureButton.STRETCH_SCALE
	b.position = Vector2(rect.position.x/DW*size.x, rect.position.y/DH*size.y)
	b.size = Vector2(rect.size.x/DW*size.x, rect.size.y/DH*size.y)
	b.pivot_offset = b.size*0.5
	add_child(b)
	b.pressed.connect(func() -> void: emit_signal(sig))
