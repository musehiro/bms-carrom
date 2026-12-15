class_name LeaderboardDec13
extends Control

## Dec 14 night rebuild: Leaderboard in the approved royal style —
## GLOBAL / FRIENDS tabs, rank rows with framed avatars, your rank
## pinned at the bottom. Real global standings open with Google
## Play Games (button below); until then the board shows your own
## standing honestly instead of invented names.

signal closed
signal play_games_requested

var tab := 0
var _list: VBoxContainer
var _tab_btns: Array = []
const TABS := ["Global", "Friends"]

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	size = get_viewport_rect().size
	RoyalUi.page_bg(self)
	RoyalUi.back_button(self, func() -> void: emit_signal("closed"))
	RoyalUi.title(self, "LEADERBOARD", 34, 46)
	var tw := (size.x - 48.0) / 2.0
	for i in range(2):
		var b := RoyalUi.button(TABS[i].to_upper(), 32)
		b.position = Vector2(24 + i * tw, 138)
		b.size = Vector2(tw - 10, 72)
		var idx := i
		b.pressed.connect(func() -> void:
			tab = idx
			_rebuild())
		add_child(b)
		_tab_btns.append(b)
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(0, 232)
	scroll.size = Vector2(size.x, size.y - 232 - 300)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_bottom", 24)
	scroll.add_child(margin)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 14)
	_list.custom_minimum_size = Vector2(size.x - 48, 0)
	margin.add_child(_list)
	# Your rank, pinned.
	var sv = get_node_or_null("/root/Save")
	var my_name := str(sv.player_name) if sv else "You"
	var my_level := int(sv.level()) if sv else 1
	var my_points := int(sv.match_points) if sv else 0
	var rank_l := RoyalUi.label("YOUR RANK", 28, RoyalUi.GOLD)
	rank_l.position = Vector2(24, size.y - 292)
	rank_l.size = Vector2(size.x - 48, 40)
	rank_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(rank_l)
	var my_row := _row("—", my_name, my_level, my_points, true)
	my_row.position = Vector2(24, size.y - 248)
	my_row.size = Vector2(size.x - 48, 132)
	add_child(my_row)
	var pg := RoyalUi.button("GOOGLE PLAY GAMES RANKINGS", 30, RoyalUi.GREEN)
	pg.position = Vector2(24, size.y - 100)
	pg.size = Vector2(size.x - 48, 76)
	pg.pressed.connect(func() -> void: emit_signal("play_games_requested"))
	add_child(pg)
	_rebuild()

func _rebuild() -> void:
	for i in range(2):
		var b: Button = _tab_btns[i]
		var bg := RoyalUi.GREEN if i == tab else RoyalUi.DEEP_RED
		var fg := RoyalUi.DARK_TEXT if i == tab else RoyalUi.GOLD_LIGHT
		b.add_theme_stylebox_override("normal", RoyalUi.card_style(bg, 22, 3))
		b.add_theme_stylebox_override("hover", RoyalUi.card_style(bg, 22, 3))
		b.add_theme_stylebox_override("pressed", RoyalUi.card_style(bg, 22, 3))
		b.add_theme_color_override("font_color", fg)
		b.add_theme_color_override("font_hover_color", fg)
		b.add_theme_color_override("font_pressed_color", fg)
	for c in _list.get_children():
		c.queue_free()
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(size.x - 48, 310)
	var panel := Panel.new()
	panel.add_theme_stylebox_override("panel", RoyalUi.card_style())
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.add_child(panel)
	var trophy := TextureRect.new()
	trophy.texture = load("res://art/home_user/leader.png")
	trophy.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	trophy.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	trophy.position = Vector2((size.x - 48) * 0.5 - 70, 18)
	trophy.size = Vector2(140, 120)
	trophy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(trophy)
	var text := "Global rankings open with\nGoogle Play Games.\nWin online matches to climb!" if tab == 0 \
		else "No friends on the board yet.\nInvite friends and beat their score!"
	var l := RoyalUi.label(text, 32)
	l.position = Vector2(24, 146)
	l.size = Vector2(size.x - 96, 150)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	holder.add_child(l)
	_list.add_child(holder)

func _row(rank: String, pname: String, level: int, points: int, mine: bool) -> Control:
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(size.x - 48, 132)
	var panel := Panel.new()
	panel.add_theme_stylebox_override("panel",
		RoyalUi.card_style(RoyalUi.CARD_BG2 if mine else RoyalUi.CARD_BG, 26, 4 if mine else 3))
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.add_child(panel)
	var rank_l := RoyalUi.label(rank, 44, RoyalUi.GOLD_LIGHT)
	rank_l.position = Vector2(10, 40)
	rank_l.size = Vector2(76, 56)
	rank_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	holder.add_child(rank_l)
	RoyalUi.framed_avatar(holder, Rect2(92, 14, 104, 104),
		pname.substr(0, 1).to_upper(), 42)
	var name_l := RoyalUi.label(pname.to_upper(), 32, RoyalUi.GOLD_LIGHT)
	name_l.position = Vector2(216, 24)
	name_l.size = Vector2(size.x - 520, 44)
	name_l.clip_text = true
	holder.add_child(name_l)
	var sub := RoyalUi.label("LVL %d" % level, 26)
	sub.position = Vector2(216, 74)
	sub.size = Vector2(200, 38)
	holder.add_child(sub)
	var pts := RoyalUi.label(RoyalUi.fmt_full(points) + " PTS", 30, RoyalUi.GOLD_LIGHT)
	pts.position = Vector2(size.x - 48 - 276, 44)
	pts.size = Vector2(212, 46)
	pts.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	holder.add_child(pts)
	return holder
