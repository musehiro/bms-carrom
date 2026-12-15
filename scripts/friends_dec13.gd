class_name FriendsDec13
extends Control

## Dec 14 night rebuild: Friends page in the approved royal style —
## search bar, Invite Friends, Challenge/Gifts/Inbox tabs, framed
## avatars. Online players come from the Friends autoload when
## present; the invite flow itself stays in main (invite_requested).

signal closed
signal invite_requested
signal challenge_requested(player)

var tab := 0
var _list: VBoxContainer
var _search: LineEdit
var _tab_btns: Array = []
const TABS := ["Challenge", "Gifts", "Inbox"]

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	size = get_viewport_rect().size
	RoyalUi.page_bg(self)
	RoyalUi.back_button(self, func() -> void: emit_signal("closed"))
	RoyalUi.title(self, "FRIENDS")
	# Search bar.
	var search_panel := RoyalUi.card(self, Rect2(24, 132, size.x - 48, 76),
		Color(0.14, 0.03, 0.06, 0.95))
	search_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_search = LineEdit.new()
	_search.placeholder_text = "Search friends..."
	_search.position = Vector2(52, 146)
	_search.size = Vector2(size.x - 104, 52)
	_search.add_theme_font_override("font", RoyalUi.FONT)
	_search.add_theme_font_size_override("font_size", 32)
	_search.add_theme_color_override("font_color", RoyalUi.CREAM)
	_search.add_theme_color_override("font_placeholder_color", Color(0.85, 0.75, 0.60, 0.7))
	_search.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	_search.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	_search.text_changed.connect(func(_t: String) -> void: _rebuild())
	add_child(_search)
	# Invite Friends.
	var invite := RoyalUi.button("INVITE FRIENDS", 34, RoyalUi.GREEN)
	invite.position = Vector2(24, 228)
	invite.size = Vector2(size.x - 48, 80)
	invite.pressed.connect(func() -> void: emit_signal("invite_requested"))
	add_child(invite)
	# Tabs.
	var tw := (size.x - 48.0) / 3.0
	for i in range(3):
		var b := RoyalUi.button(TABS[i].to_upper(), 29)
		b.position = Vector2(24 + i * tw, 330)
		b.size = Vector2(tw - 10, 68)
		var idx := i
		b.pressed.connect(func() -> void:
			tab = idx
			_rebuild())
		add_child(b)
		_tab_btns.append(b)
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(0, 420)
	scroll.size = Vector2(size.x, size.y - 420)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_bottom", 30)
	scroll.add_child(margin)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 16)
	_list.custom_minimum_size = Vector2(size.x - 48, 0)
	margin.add_child(_list)
	_rebuild()

func _players() -> Array:
	var fr = get_node_or_null("/root/Friends")
	if fr != null and "online_players" in fr:
		return fr.online_players
	return []

func _rebuild() -> void:
	for i in range(3):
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
	if tab == 1:
		_empty("No gifts yet.\nWin matches and gifts will appear here.")
		return
	if tab == 2:
		_empty("No messages yet.\nMatch invites will appear here.")
		return
	var q := _search.text.strip_edges().to_lower()
	var shown := 0
	for p in _players():
		var pname := str(p.get("display_name", "Player"))
		if q != "" and not pname.to_lower().contains(q):
			continue
		_list.add_child(_row(pname, int(p.get("level", 1)), p))
		shown += 1
	if shown == 0:
		_empty("No friends online yet.\nTap INVITE FRIENDS to challenge a friend.")

func _empty(text: String) -> void:
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(size.x - 48, 220)
	var panel := Panel.new()
	panel.add_theme_stylebox_override("panel", RoyalUi.card_style())
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.add_child(panel)
	var l := RoyalUi.label(text, 30)
	l.position = Vector2(52, 24)
	l.size = Vector2(size.x - 48 - 104, 172)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	holder.add_child(l)
	_list.add_child(holder)

func _row(pname: String, level: int, player: Dictionary) -> Control:
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(size.x - 48, 132)
	var panel := Panel.new()
	panel.add_theme_stylebox_override("panel", RoyalUi.card_style())
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.add_child(panel)
	RoyalUi.framed_avatar(holder, Rect2(14, 14, 104, 104),
		pname.substr(0, 1).to_upper(), 42)
	var name_l := RoyalUi.label(pname.to_upper(), 32, RoyalUi.GOLD_LIGHT)
	name_l.position = Vector2(140, 24)
	name_l.size = Vector2(size.x - 420, 44)
	name_l.clip_text = true
	holder.add_child(name_l)
	var sub := RoyalUi.label("LVL %d  •  ONLINE" % level, 26, Color(0.55, 0.95, 0.60))
	sub.position = Vector2(140, 74)
	sub.size = Vector2(size.x - 420, 38)
	holder.add_child(sub)
	var btn := RoyalUi.button("PLAY", 30, RoyalUi.GREEN)
	btn.position = Vector2(size.x - 48 - 196, 32)
	btn.size = Vector2(172, 68)
	btn.pressed.connect(func() -> void: emit_signal("challenge_requested", player))
	holder.add_child(btn)
	return holder
