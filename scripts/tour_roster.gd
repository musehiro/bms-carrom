class_name TourRosterScreen
extends Control

## World Tour roster (v8, legacy page — no button opens it since
## the stage select landed; kept for tests). Dec 18 (user): no
## BOT/computer labelling anywhere outside direct Bot mode, and
## no instant match — the live World Tour entry is the stage
## select, which searches real players for 10 s first. Cards
## here show name + country + skill only.

signal bot_chosen(bot: Dictionary)
signal go_back

## Cartoon icon inside his supplied frame. No photo, no emoji.
class BotAvatar:
	extends Control
	var avatar_id := "cute_01"
	var level := 1 # Dec 16: frame tier fitting this bot's level
	var _t := randf() * 10.0
	var _accum := 0.0

	func _ready() -> void:
		set_process(true) # every supplied tier sparkles

	func _process(delta: float) -> void:
		_t += delta
		_accum += delta
		if _accum >= 0.05:
			_accum = 0.0
			queue_redraw()

	func _draw() -> void:
		var pr := ProfileFrame.photo_rect(level, 0, size)
		var c := pr.get_center()
		var r := pr.size.x * 0.5
		if r <= 0.0:
			return
		draw_circle(c, r, Color(0.35, 0.06, 0.10))
		var tex := AvatarCatalog.texture_of(avatar_id)
		if tex != null:
			draw_texture_rect(tex, pr, false)
		# His exact supplied frame at this bot's level + sparkle.
		draw_texture_rect(ProfileFrame.texture_for(level),
			Rect2(Vector2.ZERO, size), false, Color.WHITE)
		ProfileFrame.draw_tier(self, size, level, _t)

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiKit.full_rect(self)
	var bg := ColorRect.new()
	bg.color = Color(0.09, 0.07, 0.05)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiKit.full_rect(bg)
	add_child(bg)
	var root := VBoxContainer.new()
	UiKit.full_rect(root)
	root.offset_left = 24
	root.offset_right = -24
	root.offset_top = 60
	root.offset_bottom = -60
	root.add_theme_constant_override("separation", 14)
	add_child(root)
	var title := UiKit.title_label("WORLD TOUR", 48)
	root.add_child(title)
	var sub := UiKit.muted_label("Advanced opponents from around the world.\nTap a stage and we search for a player near your level.", 20)
	root.add_child(sub)
	var divider := ColorRect.new()
	divider.color = Color(0.83, 0.69, 0.22, 0.55)
	divider.custom_minimum_size = Vector2(0, 3)
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(divider)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	RoyalUi.make_drag_scrollable(scroll) # v12.8 touch-drag scroll
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 12)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	for bot in WorldTour.BOTS:
		list.add_child(_bot_card(bot))
	var note := UiKit.muted_label("Stakes like a real match: winner takes the pot.\nChampions play hard — sometimes you win, sometimes you lose.\nThink with your brain.", 18)
	root.add_child(note)
	var back := UiKit.dark_button("←  BACK", 24)
	back.custom_minimum_size = Vector2(0, 64)
	back.pressed.connect(func() -> void: go_back.emit())
	root.add_child(back)

func _bot_card(bot: Dictionary) -> Button:
	var b := UiKit.dark_button("", 26)
	b.custom_minimum_size = Vector2(0, 128)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiKit.full_rect(row)
	row.add_theme_constant_override("separation", 14)
	b.add_child(row)
	var av := BotAvatar.new()
	av.level = int(bot.get("level", 1))
	var rng := RandomNumberGenerator.new()
	rng.seed = absi((String(bot.get("name", "?")) + str(av.level)).hash())
	av.avatar_id = AvatarCatalog.random_unlocked_id(av.level, rng)
	av.custom_minimum_size = Vector2(84, 84)
	av.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(av)
	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 2)
	row.add_child(vb)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(top)
	var nm := Label.new()
	nm.text = String(bot.get("name", "?"))
	nm.add_theme_font_size_override("font_size", 26)
	nm.add_theme_color_override("font_color", UiKit.TEXT)
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(nm)
	var tag := Label.new()
	tag.text = WorldTour.skill_name(int(bot.get("skill", 3)))
	tag.add_theme_font_size_override("font_size", 20)
	tag.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(tag)
	var meta := Label.new()
	meta.text = "%s  •  %s  •  Lv %d" % [String(bot.get("country", "?")), WorldTour.skill_name(int(bot.get("skill", 3))), int(bot.get("level", 1))]
	meta.add_theme_font_size_override("font_size", 18)
	meta.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	meta.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(meta)
	var blurb := Label.new()
	blurb.text = String(bot.get("blurb", ""))
	blurb.add_theme_font_size_override("font_size", 16)
	blurb.add_theme_color_override("font_color", UiKit.MUTED)
	blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	blurb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(blurb)
	var bot_copy: Dictionary = bot
	b.pressed.connect(func() -> void: bot_chosen.emit(bot_copy))
	return b
