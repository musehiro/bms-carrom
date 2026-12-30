class_name FriendsDec13
extends Control

## Dec 14 night rebuild: Friends page in the approved royal style —
## search bar, Invite Friends, Challenge/Gifts/Inbox tabs, framed
## avatars. Online players come from the Friends autoload when
## present; the invite flow itself stays in main (invite_requested).

signal closed
signal invite_requested
signal challenge_requested(player)
## Dec 17 fix6: Inbox ACCEPT on a real match invite — Main runs its
## normal accept flow (stake picker + join) for THAT invite.
signal invite_accept_requested(invite)

var tab := 0
var _list: VBoxContainer
var _search: LineEdit
var _tab_btns: Array = []
var _search_results: Array = [] # Dec30 RPC search hits
var _search_gen := 0
var _refresh_accum := 0.0
const TABS := ["Challenge", "Gifts", "Inbox"]

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	size = get_viewport_rect().size
	RoyalUi.page_bg(self)
	RoyalUi.back_button(self, func() -> void: emit_signal("closed"))
	RoyalUi.title(self, "FRIENDS")
	# Dec 15 (user design 6105): three big buttons on top
	# (challenge / gifts / inbox), search bar under them, the
	# friend rows in the framed list, INVITE FRIENDS gold
	# button pinned at the bottom. Real data only — no fake
	# friends, no invented points (presence has no pts field).
	var tw := (size.x - 48.0) / 3.0
	for i in range(3):
		var b := RoyalUi.button(TABS[i].to_upper(), 29)
		b.position = Vector2(24 + i * tw, 132 + RoyalUi.SAFE_TOP)
		b.size = Vector2(tw - 10, 76)
		var idx := i
		b.pressed.connect(func() -> void:
			tab = idx
			_rebuild())
		add_child(b)
		_tab_btns.append(b)
	# Search bar.
	var search_panel := RoyalUi.card(self, Rect2(24, 228 + RoyalUi.SAFE_TOP, size.x - 48, 72),
		Color(0.14, 0.03, 0.06, 0.95))
	search_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_search = LineEdit.new()
	_search.placeholder_text = "Search Friends..."
	_search.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_search.position = Vector2(52, 240 + RoyalUi.SAFE_TOP)
	_search.size = Vector2(size.x - 104, 48)
	_search.add_theme_font_override("font", RoyalUi.FONT)
	_search.add_theme_font_size_override("font_size", 32)
	_search.add_theme_color_override("font_color", RoyalUi.CREAM)
	_search.add_theme_color_override("font_placeholder_color", Color(0.85, 0.75, 0.60, 0.7))
	_search.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	_search.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	_search.text_changed.connect(_on_search_changed)
	add_child(_search)
	# List scrolls INSIDE the ornate frame, above the invite
	# button (Dec 15 v126).
	var scroll := RoyalUi.framed_scroll(self, Rect2(12, 318 + RoyalUi.SAFE_TOP,
		size.x - 24, size.y - 318 - RoyalUi.SAFE_TOP - 124))
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_bottom", 30)
	scroll.add_child(margin)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 16)
	_list.custom_minimum_size = Vector2(size.x - 132, 0)
	margin.add_child(_list)
	# Invite Friends — gold, centred, pinned at the bottom.
	var invite := RoyalUi.button("INVITE FRIENDS", 36, RoyalUi.GREEN)
	invite.position = Vector2(60, size.y - 108)
	invite.size = Vector2(size.x - 120, 84)
	invite.pressed.connect(func() -> void: emit_signal("invite_requested"))
	add_child(invite)
	_rebuild()
	# Dec 17 fix6: pull REAL data on open (presence, friends,
	# invites) instead of showing whatever stale lists were in
	# memory, and rebuild live when invites/friends change.
	var fr = get_node_or_null("/root/Friends")
	if fr != null:
		if fr.has_signal("invites_changed") and not fr.invites_changed.is_connected(_rebuild):
			fr.invites_changed.connect(_rebuild)
		if fr.has_signal("friends_changed") and not fr.friends_changed.is_connected(_rebuild):
			fr.friends_changed.connect(_rebuild)
	_refresh_data()

## Dec 30: live refresh while page open (online list was frozen).
func _process(delta: float) -> void:
	_refresh_accum += delta
	if _refresh_accum >= 10.0:
		_refresh_accum = 0.0
		_refresh_data()

## Dec 30: search actually queries the server (name or ID number),
## debounced; local list alone never found Vishan.
func _on_search_changed(_t: String) -> void:
	_rebuild()
	_search_gen += 1
	var gen := _search_gen
	var q := _search.text.strip_edges()
	if q.length() < 2:
		_search_results = []
		return
	await get_tree().create_timer(0.4).timeout
	if gen != _search_gen or not is_inside_tree():
		return
	var fr = get_node_or_null("/root/Friends")
	if fr == null or not fr.has_method("search"):
		return
	var res: Dictionary = await fr.call("search", q)
	if gen != _search_gen or not is_inside_tree():
		return
	_search_results = res.get("results", []) if bool(res.get("ok", false)) else []
	_rebuild()

func _refresh_data() -> void:
	var fr = get_node_or_null("/root/Friends")
	var sb = get_node_or_null("/root/Supabase")
	if fr == null or sb == null:
		return
	if not bool(sb.get("configured")) or String(sb.get("user_id")) == "":
		return # not signed in: honest empty states stay
	if fr.has_method("list_online_players"):
		await fr.call("list_online_players")
	if is_inside_tree():
		_rebuild()
	if fr.has_method("refresh_friends"):
		await fr.call("refresh_friends")
	if is_inside_tree():
		_rebuild()
	if fr.has_method("refresh"):
		await fr.call("refresh")
	if is_inside_tree():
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
		# Dec 17 fix6 honest empty: there is no gift backend yet, so
		# say exactly that instead of promising gifts from wins.
		_empty("No gifts yet.\nGift sending is not open yet.\nGifts from friends will appear\nhere when it opens.")
		return
	if tab == 2:
		_rebuild_inbox()
		return
	var q := _search.text.strip_edges().to_lower()
	var shown := 0
	var seen := {}
	# Online players first (real presence), PLAY challenges THAT
	# player (Main sends the invite to their id).
	for pl in _players():
		var pname := str(pl.get("display_name", "Player"))
		if q != "" and not pname.to_lower().contains(q):
			continue
		seen[String(pl.get("id", ""))] = true
		_list.add_child(_row(pname, int(pl.get("level", 1)), pl))
		shown += 1
	# Then accepted friends who are not online right now (real
	# friends list / cache) — shown honestly as OFFLINE, no PLAY.
	for f in _friends():
		var fid := String(f.get("id", ""))
		if fid == "" or seen.has(fid):
			continue
		var fname := String(f.get("name", "Player"))
		if q != "" and not fname.to_lower().contains(q):
			continue
		seen[fid] = true
		_list.add_child(_friend_row(fname))
		shown += 1
	# Server search hits not already shown. Dec 30 stale ONLINE fix:
	# a search hit is NOT online by itself — status comes only from
	# the fresh presence list above; absent there = OFFLINE, no PLAY.
	var live_status := {}
	for pl in _players():
		live_status[String(pl.get("id", ""))] = String(pl.get("status", "online"))
	for r in _search_results:
		var rid := String(r.get("id", ""))
		if rid == "" or seen.has(rid):
			continue
		seen[rid] = true
		var rname := String(r.get("display_name", "Player"))
		_list.add_child(_row(rname, int(r.get("level", 1)),
			{"id": rid, "display_name": rname, "level": int(r.get("level", 1)),
				"status": String(live_status.get(rid, "offline"))}))
		shown += 1
	if shown == 0:
		_empty("No friends online yet.\nTap INVITE FRIENDS below to challenge a friend." if q == "" else "No player found.\nCheck the name or ID and try again.")

func _friends() -> Array:
	var fr = get_node_or_null("/root/Friends")
	if fr != null:
		var live: Array = fr.get("friends_list")
		if not live.is_empty():
			return live
	var sv = get_node_or_null("/root/Save")
	if sv != null:
		return sv.get("friends_cache")
	return []

## Dec 17 fix6: Inbox is REAL — pending match invites addressed to
## me (ACCEPT runs Main's accept flow for that invite, DECLINE
## declines it) plus pending friend requests (accept/decline via
## Friends). Empty only when there truly is nothing waiting.
func _rebuild_inbox() -> void:
	var fr = get_node_or_null("/root/Friends")
	var shown := 0
	if fr != null:
		for inv in fr.get("incoming"):
			if not (inv is Dictionary):
				continue
			if String(inv.get("status", "pending")) != "pending":
				continue
			_list.add_child(_inbox_invite_row(inv))
			shown += 1
		for req in fr.get("friend_requests_incoming"):
			if not (req is Dictionary):
				continue
			_list.add_child(_inbox_request_row(req))
			shown += 1
	if shown == 0:
		_empty("No messages yet.\nMatch invites and friend requests will appear here.")

func _inbox_shell(title: String, sub_text: String) -> Array:
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(size.x - 132, 156)
	var panel := Panel.new()
	panel.add_theme_stylebox_override("panel", RoyalUi.card_style())
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.add_child(panel)
	RoyalUi.framed_avatar(holder, Rect2(14, 14, 104, 104),
		title.substr(0, 1).to_upper(), 42, 1, 0)
	var name_l := RoyalUi.label(title.to_upper(), 28, RoyalUi.GOLD_LIGHT)
	name_l.position = Vector2(140, 16)
	name_l.size = Vector2(size.x - 132 - 140 - 24, 40)
	name_l.clip_text = true
	holder.add_child(name_l)
	var sub := RoyalUi.label(sub_text, 23)
	sub.position = Vector2(140, 58)
	sub.size = Vector2(size.x - 132 - 140 - 24, 34)
	sub.clip_text = true
	holder.add_child(sub)
	return [holder]

func _inbox_buttons(holder: Control, accept_text: String, on_accept: Callable, on_decline: Callable) -> void:
	var accept := RoyalUi.button(accept_text, 26, RoyalUi.GREEN)
	accept.position = Vector2(size.x - 132 - 340, 104)
	accept.size = Vector2(160, 42)
	accept.pressed.connect(on_accept)
	holder.add_child(accept)
	var decline := RoyalUi.button("DECLINE", 26)
	decline.position = Vector2(size.x - 132 - 168, 104)
	decline.size = Vector2(156, 42)
	decline.pressed.connect(on_decline)
	holder.add_child(decline)

func _inbox_invite_row(inv: Dictionary) -> Control:
	var from_name := String(inv.get("from_name", "A friend"))
	var mode_text := "4-player match" if String(inv.get("mode", "2p")) == "4p" else "1 vs 1 match"
	var stake := int(inv.get("stake", 0))
	var holder: Control = _inbox_shell(from_name,
		"%s invite%s" % [mode_text, " • stake %s" % RoyalUi.fmt_full(stake) if stake > 0 else ""])[0]
	var invite_copy := inv.duplicate(true)
	_inbox_buttons(holder, "ACCEPT",
		func() -> void: emit_signal("invite_accept_requested", invite_copy),
		func() -> void:
			var fr = get_node_or_null("/root/Friends")
			if fr != null and fr.has_method("decline_invite"):
				await fr.call("decline_invite", invite_copy)
			if is_inside_tree():
				_rebuild())
	return holder

func _inbox_request_row(req: Dictionary) -> Control:
	var from_name := String(req.get("requester_name", "A player"))
	var holder: Control = _inbox_shell(from_name, "Sent you a friend request")[0]
	var req_copy := req.duplicate(true)
	_inbox_buttons(holder, "ACCEPT",
		func() -> void:
			var fr = get_node_or_null("/root/Friends")
			if fr != null and fr.has_method("accept_friend_request"):
				await fr.call("accept_friend_request", req_copy)
			if is_inside_tree():
				_rebuild(),
		func() -> void:
			var fr = get_node_or_null("/root/Friends")
			if fr != null and fr.has_method("decline_friend_request"):
				await fr.call("decline_friend_request", req_copy)
			if is_inside_tree():
				_rebuild())
	return holder

## Accepted friend who is not online: real name, honest OFFLINE.
func _friend_row(fname: String) -> Control:
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(size.x - 132, 132)
	var panel := Panel.new()
	panel.add_theme_stylebox_override("panel", RoyalUi.card_style())
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.add_child(panel)
	RoyalUi.framed_avatar(holder, Rect2(14, 14, 104, 104),
		fname.substr(0, 1).to_upper(), 42, 1, 0)
	var name_l := RoyalUi.label(fname.to_upper(), 32, RoyalUi.GOLD_LIGHT)
	name_l.position = Vector2(140, 24)
	name_l.size = Vector2(size.x - 504, 44)
	name_l.clip_text = true
	holder.add_child(name_l)
	var sub := RoyalUi.label("FRIEND  •  OFFLINE", 26, Color(0.85, 0.75, 0.60))
	sub.position = Vector2(140, 74)
	sub.size = Vector2(size.x - 504, 38)
	holder.add_child(sub)
	return holder

func _empty(text: String) -> void:
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(size.x - 132, 220)
	var panel := Panel.new()
	panel.add_theme_stylebox_override("panel", RoyalUi.card_style())
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.add_child(panel)
	var l := RoyalUi.label(text, 23) # Dec 15: never clipped
	l.position = Vector2(64, 24)
	l.size = Vector2(size.x - 132 - 128, 172)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	holder.add_child(l)
	_list.add_child(holder)
	RoyalUi.animate_in(holder)

func _row(pname: String, level: int, player: Dictionary) -> Control:
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(size.x - 132, 132)
	var panel := Panel.new()
	panel.add_theme_stylebox_override("panel", RoyalUi.card_style())
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.add_child(panel)
	# Dec 16: world top-3 frame when the row truly carries a
	# world rank; friends data has none yet, so level frame.
	RoyalUi.framed_avatar(holder, Rect2(14, 14, 104, 104),
		pname.substr(0, 1).to_upper(), 42, level,
		int(player.get("world_rank", 0)))
	var name_l := RoyalUi.label(pname.to_upper(), 26, RoyalUi.GOLD_LIGHT)
	name_l.position = Vector2(140, 24)
	name_l.size = Vector2(size.x - 478, 44)
	name_l.clip_text = true
	holder.add_child(name_l)
	var status := str(player.get("status", "offline"))
	var in_match := status == "in_match"
	var is_online := status == "online" or in_match
	var sub := RoyalUi.label("LVL %d  •  %s" % [level,
		"IN MATCH" if in_match else ("ONLINE" if is_online else "OFFLINE")], 26,
		Color(1.0, 0.62, 0.45) if in_match else (Color(0.55, 0.95, 0.60) if is_online else Color(0.85, 0.75, 0.60)))
	sub.position = Vector2(140, 74)
	sub.size = Vector2(size.x - 504, 38)
	holder.add_child(sub)
	if is_online:
		var btn := RoyalUi.button("PLAY", 30, RoyalUi.GREEN)
		btn.position = Vector2(size.x - 132 - 196, 32)
		btn.size = Vector2(172, 68)
		btn.pressed.connect(func() -> void: emit_signal("challenge_requested", player))
		holder.add_child(btn)
	return holder
