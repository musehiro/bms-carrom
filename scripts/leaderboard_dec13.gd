class_name LeaderboardDec13
extends Control

## Dec 14 night rebuild: Leaderboard in the approved royal style —
## GLOBAL / FRIENDS tabs, rank rows with framed avatars, your rank
## pinned at the bottom.
## Dec 17 fix6: REAL standings from Supabase profiles (match_points,
## then XP — see Supabase.list_leaderboard). Global = top 100 synced
## profiles; Friends = me + accepted friends. Your pinned row shows
## your real rank when you are in the loaded standings (and saves it
## as Save.world_rank for the top-3 frames), "100+" when 100 real
## players sit above you, "—" only when it truly is not known yet
## (offline / not signed in / profile not synced). No invented
## names, points or ranks anywhere. Google Play Games rankings stay
## behind their own button below.

signal closed
signal play_games_requested

var tab := 0
var _list: VBoxContainer
var _tab_btns: Array = []
var _rows: Array = [] # real standings for the current tab
var _state := "loading" # loading | ok | error | empty_friends
var _error := ""
var _my_rank_label: Label
var _load_token := 0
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
		b.position = Vector2(24 + i * tw, 138 + RoyalUi.SAFE_TOP)
		b.size = Vector2(tw - 10, 72)
		var idx := i
		b.pressed.connect(func() -> void:
			tab = idx
			_load())
		add_child(b)
		_tab_btns.append(b)
	# Dec 15 v126 (user): list scrolls INSIDE the ornate frame.
	var scroll := RoyalUi.framed_scroll(self, Rect2(12, 232 + RoyalUi.SAFE_TOP,
		size.x - 24, size.y - 232 - 300 - RoyalUi.SAFE_TOP))
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_bottom", 24)
	scroll.add_child(margin)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 14)
	_list.custom_minimum_size = Vector2(size.x - 132, 0)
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
	var my_row := _row("—", my_name, my_level, my_points, true, size.x - 48.0)
	_my_rank_label = my_row.get_node_or_null("RankLabel") as Label
	my_row.position = Vector2(24, size.y - 248)
	my_row.size = Vector2(size.x - 48, 132)
	add_child(my_row)
	var pg := RoyalUi.button("GOOGLE PLAY GAMES RANKINGS", 30, RoyalUi.GREEN)
	pg.position = Vector2(24, size.y - 100)
	pg.size = Vector2(size.x - 48, 76)
	pg.pressed.connect(func() -> void: emit_signal("play_games_requested"))
	add_child(pg)
	_rebuild()
	_load()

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
	if _state == "loading":
		_message("Loading real rankings…")
		return
	if _state == "error":
		_message(_error + "\nYour own points are below.")
		return
	if _state == "empty_friends":
		_message("No friends on the board yet.\nAdd friends and beat their score!")
		return
	if _rows.is_empty():
		_message("No ranked players yet.\nWin online matches to be the first!")
		return
	var sv = get_node_or_null("/root/Save")
	var my_id := String(sv.get("account_id")) if sv else ""
	for r in _rows:
		var row := _row(str(int(r.get("rank", 0))), String(r.get("display_name", "Player")),
			int(r.get("level", 1)), int(r.get("match_points", 0)),
			my_id != "" and String(r.get("id", "")) == my_id)
		_list.add_child(row)
		RoyalUi.animate_in(row)

## Dec 17 fix6: fetch the real standings for the current tab.
## Global also settles Save.world_rank (real rank in top 100, else
## 0 = not in top 100 / unknown — never an invented number) and the
## pinned YOUR RANK label.
func _load() -> void:
	_load_token += 1
	var token := _load_token
	_state = "loading"
	_error = ""
	_rebuild()
	var sb = get_node_or_null("/root/Supabase")
	var sv = get_node_or_null("/root/Save")
	if sb == null or sv == null:
		_state = "error"
		_error = "Rankings are not connected yet."
		_rebuild()
		return
	var res: Dictionary
	if tab == 0:
		res = await sb.call("list_leaderboard", 100)
	else:
		var fr = get_node_or_null("/root/Friends")
		var ids: Array = []
		if String(sv.get("account_id")) != "":
			ids.append(String(sv.get("account_id")))
		var friend_rows: Array = []
		if fr != null:
			friend_rows = fr.get("friends_list")
		if friend_rows.is_empty():
			friend_rows = sv.get("friends_cache")
		for f in friend_rows:
			if f is Dictionary and String(f.get("id", "")) != "":
				ids.append(String(f.get("id", "")))
		if ids.size() <= 1:
			if token != _load_token or not is_inside_tree():
				return
			_state = "empty_friends"
			_rows = []
			_rebuild()
			return
		res = await sb.call("list_leaderboard_for", ids)
	if token != _load_token or not is_inside_tree():
		return # tab switched / page closed while loading
	if not bool(res.get("ok", false)):
		_state = "error"
		_error = String(res.get("error", "Could not load rankings."))
		_rows = []
		_rebuild()
		return
	_state = "ok"
	_rows = res.get("rows", [])
	if tab == 0:
		_update_my_rank(sv)
	_rebuild()

func _update_my_rank(sv: Node) -> void:
	var my_id := String(sv.get("account_id"))
	var found := 0
	for r in _rows:
		if my_id != "" and String(r.get("id", "")) == my_id:
			found = int(r.get("rank", 0))
			break
	if _my_rank_label != null:
		if found > 0:
			_my_rank_label.text = str(found)
		elif _rows.size() >= 100:
			_my_rank_label.text = "100+"
		else:
			_my_rank_label.text = "—"
	# Real world rank for the top-3 frames; 0 = not in the loaded
	# top 100 (unknown), never a guessed rank.
	if int(sv.get("world_rank")) != found:
		sv.set("world_rank", found)
		if sv.has_method("save"):
			sv.call("save")

## Honest state card (loading / error / empty) with the trophy.
func _message(text: String) -> void:
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(size.x - 132, 310)
	var panel := Panel.new()
	panel.add_theme_stylebox_override("panel", RoyalUi.card_style())
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.add_child(panel)
	var trophy := TextureRect.new()
	trophy.texture = load("res://art/home_user/leader.png")
	trophy.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	trophy.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	trophy.position = Vector2((size.x - 132) * 0.5 - 70, 18)
	trophy.size = Vector2(140, 120)
	trophy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(trophy)
	var l := RoyalUi.label(text, 28)
	l.position = Vector2(48, 146)
	l.size = Vector2(size.x - 228, 150)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	holder.add_child(l)
	_list.add_child(holder)
	RoyalUi.bob(trophy, 6.0, 1.8)
	RoyalUi.sparkle(holder, Vector2((size.x - 132) * 0.5, 78), Vector2(80, 46), Color(1, 0.85, 0.3), 22)
	RoyalUi.animate_in(holder)

func _row(rank: String, pname: String, level: int, points: int, mine: bool, row_w: float = -1.0) -> Control:
	if row_w < 0.0:
		row_w = size.x - 132.0
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(row_w, 132)
	var panel := Panel.new()
	panel.add_theme_stylebox_override("panel",
		RoyalUi.card_style(RoyalUi.CARD_BG2 if mine else RoyalUi.CARD_BG, 26, 4 if mine else 3))
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.add_child(panel)
	var rank_l := RoyalUi.label(rank, 44, RoyalUi.GOLD_LIGHT)
	rank_l.name = "RankLabel"
	rank_l.position = Vector2(40, 40)
	rank_l.size = Vector2(48, 56)
	rank_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# added after the avatar below so the digit draws over the
	# frame wing instead of hiding behind it
	# Dec 16 (user): world #1 gold / #2 silver / #3 platinum
	# frame with its number, from the row's real rank; a "—"
	# (not ranked yet) row keeps the level frame. No invented
	# ranks: rows only exist when real standings are live.
	# Dec 17: my own row wears my chosen icon; other players'
	# avatars are not shared by the server yet, so their rows
	# keep the initial (never an invented picture).
	RoyalUi.framed_avatar(holder, Rect2(92, 14, 104, 104),
		pname.substr(0, 1).to_upper(), 42, level,
		int(rank) if rank.is_valid_int() else 0,
		Save.effective_avatar_id() if mine else "")
	holder.add_child(rank_l)
	var name_l := RoyalUi.label(pname.to_upper(), 32, RoyalUi.GOLD_LIGHT)
	name_l.position = Vector2(216, 24)
	name_l.size = Vector2(row_w - 472, 44)
	name_l.clip_text = true
	holder.add_child(name_l)
	var sub := RoyalUi.label("LVL %d" % level, 26)
	sub.position = Vector2(216, 74)
	sub.size = Vector2(200, 38)
	holder.add_child(sub)
	var pts := RoyalUi.label(RoyalUi.fmt_full(points) + " PTS", 30, RoyalUi.GOLD_LIGHT)
	pts.position = Vector2(row_w - 276, 44)
	pts.size = Vector2(212, 46)
	pts.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	holder.add_child(pts)
	return holder
