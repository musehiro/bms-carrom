class_name ProfileScreen
extends Control

## Profile screen (v9-home). Layout from reference frame
## ~/workspace/carrom-prep/reference/key/k_684.jpg — LAYOUT only,
## never its art or text: header "Profile"; a card with avatar
## (initial) + display name + "ID: <name>_<number>" + "Rank: <rank>"
## + gold XP bar + star level badge + blue edit pencil; tabs
## Info / Avatars / Frames; a "No Club" row; equipment cards with
## pencil icons; Medals + Album Tokens cards; a "Total Winnings"
## row; a stats block. Every value is real Save / ShopData state —
## nothing is invented.
##
## Honest empty states, never fakes: we collect no country, so there
## is NO country flag and the rank records read "—". We have no
## medals, no album tokens and no clubs, so those cards say so
## plainly. There is NO "Ads are Currently Active!" banner (that text
## is theirs). Avatars / Frames tabs show the EQUIPPED striker +
## board from ShopData — we have no separate avatar/frame inventory
## to pretend about. The equipment pencils are real buttons: they
## open the shop at the strikers / boards tab (Main wires the
## signals). The edit pencil opens the name sheet in rename mode —
## the claim RPC supports updating the name (see
## rename_supported()), so a rename really renames; if that ever
## stops being true, the pencil falls back to a read-only name/ID
## view instead of a dead button. No BMS Pass anywhere, no
## level-gating anywhere.
##
## Pure UI: it only emits signals; Main wires the behaviour (mount,
## rename sheet, shop tabs). Mounted directly in tests, no Main
## needed.

signal closed
signal rename_name_requested
signal open_strikers_requested
signal open_boards_requested

## The claim RPC supports renaming: claim_display_name() UPDATEs
## the caller's own profile row (supabase/migrations/
## 2026-12-01-name-claim.sql — UPDATE public.profiles SET
## display_name = v_name ... WHERE id = v_uid, and the taken-check
## excludes id <> v_uid, so re-claiming a different free name moves
## the caller's row to it). Accounts.claim_display_name() already
## routes through it, so the name sheet in rename mode (pre-filled
## with the current name) really renames. If the RPC ever stops
## supporting updates, flip this to false: the pencil then opens a
## read-only name/ID view instead — never a dead button, never a
## fake rename.
static func rename_supported() -> bool:
	return true

## The stable display number for "ID: <name>_<number>", from the
## account id: the first 5 digits of the id when it has that many,
## else a 5-digit hash of the id (10000-99999). Stable for the same
## id, and never a real identifier beyond the display. Pure.
static func profile_number(account_id: String) -> String:
	var digits := ""
	for ch in account_id:
		if ch >= "0" and ch <= "9":
			digits += ch
	if digits.length() >= 5:
		return digits.substr(0, 5)
	var h := 0
	for ch in account_id:
		h = (h * 31 + ch.unicode_at(0)) % 100000
	return str(10000 + (h % 90000))

## Best win streak to display: the stored best when the v9-match
## workstream has landed it, else at least the current streak (a
## best below the current streak is impossible). Defensive read —
## the field does not exist yet, so this is the current streak today.
static func best_win_streak_display() -> int:
	var stored = Save.get("best_win_streak")
	var best := int(stored) if stored != null else 0
	return maxi(best, Save.win_streak)

## Total match winnings to display: the v9-match workstream's field
## when it lands, 0 until then. Defensive read, never a crash.
static func total_winnings_display() -> int:
	var v = Save.get("total_match_winnings")
	return int(v) if v != null else 0

## Small code-drawn glyphs (our own art — no copied icons): pencil,
## empty (prohibited circle), dashed ring (no club), striker disc,
## mini board, back arrow.
class GlyphIcon:
	extends Control
	var kind := "pencil"
	var col_a := Color.WHITE
	var col_b := Color(0.85, 0.68, 0.25)

	func _draw() -> void:
		match kind:
			"pencil":
				_draw_pencil()
			"empty":
				_draw_empty()
			"ring":
				_draw_ring()
			"disc":
				_draw_disc()
			"board":
				_draw_board()
			"back":
				_draw_back()

	func _draw_pencil() -> void:
		var c := size * 0.5
		var d := Vector2(1, -1).normalized() * size.x * 0.28
		var n := Vector2(1, 1).normalized() * size.x * 0.11
		# Body: white diagonal bar.
		draw_colored_polygon(PackedVector2Array([c - d + n, c + d + n, c + d - n, c - d - n]), Color.WHITE)
		# Tip: wood triangle + graphite point, bottom-left.
		draw_colored_polygon(PackedVector2Array([c - d - n, c - d + n, c - d * 1.9]), Color(0.85, 0.65, 0.35))
		draw_colored_polygon(PackedVector2Array([c - d * 1.45 - n * 0.45, c - d * 1.45 + n * 0.45, c - d * 1.9]), Color(0.15, 0.12, 0.10))
		# Eraser: pink cap, top-right.
		draw_colored_polygon(PackedVector2Array([c + d - n, c + d + n, c + d * 1.35 + n, c + d * 1.35 - n]), Color(0.95, 0.5, 0.55))

	func _draw_empty() -> void:
		var c := size * 0.5
		var r := size.x * 0.34
		draw_arc(c, r, 0, TAU, 32, col_a, 4.0, true)
		draw_line(c + Vector2(-r, r) * 0.7071, c + Vector2(r, -r) * 0.7071, col_a, 4.0, true)

	func _draw_ring() -> void:
		var c := size * 0.5
		var r := size.x * 0.36
		for i in range(8):
			var a0 := TAU * float(i) / 8.0
			draw_arc(c, r, a0, a0 + 0.45, 8, col_a, 3.0, true)

	func _draw_disc() -> void:
		var c := size * 0.5
		var r := size.x * 0.42
		draw_circle(c, r, col_a)
		draw_arc(c, r, 0, TAU, 32, col_b, 4.0, true)
		draw_circle(c, r * 0.28, col_b)

	func _draw_board() -> void:
		var sb := StyleBoxFlat.new()
		sb.bg_color = col_a
		sb.border_color = col_b
		sb.set_border_width_all(3)
		sb.set_corner_radius_all(8)
		draw_style_box(sb, Rect2(Vector2.ZERO, size))
		# Corner pockets.
		var m := 9.0
		for p in [Vector2(m, m), Vector2(size.x - m, m), Vector2(m, size.y - m), Vector2(size.x - m, size.y - m)]:
			draw_circle(p, 4.0, Color(0.08, 0.06, 0.05))
		draw_circle(size * 0.5, 4.0, col_b)

	func _draw_back() -> void:
		var p1 := Vector2(size.x * 0.68, size.y * 0.20)
		var p2 := Vector2(size.x * 0.30, size.y * 0.50)
		var p3 := Vector2(size.x * 0.68, size.y * 0.80)
		draw_line(p1, p2, col_a, 5.0, true)
		draw_line(p2, p3, col_a, 5.0, true)

var _root: VBoxContainer = null
var _name_label: Label
var _id_label: Label
var _rank_value_label: Label
var _xp_bar: ProgressBar
var _xp_text_label: Label
var _level_star_label: Label
var _content: VBoxContainer
var _tab_buttons: Dictionary = {}
var _tab := "info"

func _ready() -> void:
	UiKit.full_rect(self)
	# v10.4 NEON: navy background (the old deep-red menu bg is gone).
	var bg := ColorRect.new()
	bg.color = Color(0.031, 0.051, 0.106) # #080D1B navy
	UiKit.full_rect(bg)
	add_child(bg)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UiKit.full_rect(scroll)
	scroll.offset_left = 20
	scroll.offset_right = -20
	scroll.offset_top = 14
	scroll.offset_bottom = -14
	add_child(scroll)
	var root := VBoxContainer.new()
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_theme_constant_override("separation", 12)
	scroll.add_child(root)
	_root = root
	_fit_root_height()
	resized.connect(_fit_root_height)
	# ---- Header (v10.1: orange ribbon header, video profile style) ----
	root.add_child(UiKit.ribbon_header("PROFILE", 36))
	# ---- Card: avatar + name + ID + rank + XP bar + star + pencil ----
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiKit.window_panel_style(14, 2))
	root.add_child(card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	card.add_child(row)
	var avatar := PanelContainer.new()
	avatar.add_theme_stylebox_override("panel", UiKit.panel_style(Color(0.83, 0.69, 0.22), Color(0.83, 0.69, 0.22), 24, 2))
	avatar.custom_minimum_size = Vector2(110, 110)
	# Look pass (v10.1): the avatar stretched to the full row height
	# (~165 px) and read as a tall gold slab — the reference's avatar
	# is square. Pin it to its 110x110 minimum, centred in the row.
	avatar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(avatar)
	var av_label := Label.new()
	av_label.text = Save.player_name.substr(0, 1).to_upper()
	av_label.add_theme_font_size_override("font_size", 48)
	av_label.add_theme_color_override("font_color", UiKit.DARK_TEXT)
	av_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	av_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	avatar.add_child(av_label)
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_theme_constant_override("separation", 2)
	row.add_child(mid)
	_name_label = Label.new()
	_name_label.add_theme_font_size_override("font_size", 26)
	_name_label.add_theme_color_override("font_color", UiKit.TEXT)
	mid.add_child(_name_label)
	_id_label = Label.new()
	_id_label.add_theme_font_size_override("font_size", 18)
	_id_label.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	mid.add_child(_id_label)
	var rank_row := HBoxContainer.new()
	rank_row.add_theme_constant_override("separation", 6)
	mid.add_child(rank_row)
	var rank_key := Label.new()
	rank_key.text = "Rank:"
	rank_key.add_theme_font_size_override("font_size", 20)
	rank_key.add_theme_color_override("font_color", UiKit.TEXT)
	rank_row.add_child(rank_key)
	_rank_value_label = Label.new()
	_rank_value_label.add_theme_font_size_override("font_size", 20)
	_rank_value_label.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	rank_row.add_child(_rank_value_label)
	var xp_row := HBoxContainer.new()
	xp_row.add_theme_constant_override("separation", 8)
	mid.add_child(xp_row)
	_xp_bar = ProgressBar.new()
	_xp_bar.min_value = 0
	_xp_bar.max_value = Save.XP_PER_LEVEL
	_xp_bar.show_percentage = false
	_xp_bar.custom_minimum_size = Vector2(0, 16)
	_xp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_xp_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var bg_style2 := StyleBoxFlat.new()
	bg_style2.bg_color = Color(0.106, 0.153, 0.259) # #1B2742 (spec: XP bg)
	bg_style2.set_corner_radius_all(8)
	_xp_bar.add_theme_stylebox_override("background", bg_style2)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.086, 0.549, 1.0) # #168CFF (spec: XP fill)
	fill.set_corner_radius_all(8)
	_xp_bar.add_theme_stylebox_override("fill", fill)
	xp_row.add_child(_xp_bar)
	var star_wrap := Control.new()
	star_wrap.custom_minimum_size = Vector2(36, 36)
	xp_row.add_child(star_wrap)
	var star := PlayIcon.new()
	star.kind = "star"
	star.icon_color = UiKit.GOLD_LIGHT
	star.position = Vector2(0, 0)
	star.size = Vector2(36, 36)
	star_wrap.add_child(star)
	_level_star_label = Label.new()
	_level_star_label.add_theme_font_size_override("font_size", 15)
	_level_star_label.add_theme_color_override("font_color", UiKit.DARK_TEXT)
	_level_star_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_level_star_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_level_star_label.position = Vector2(0, 0)
	_level_star_label.size = Vector2(36, 36)
	_level_star_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	star_wrap.add_child(_level_star_label)
	_xp_text_label = Label.new()
	_xp_text_label.add_theme_font_size_override("font_size", 15)
	_xp_text_label.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	mid.add_child(_xp_text_label)
	# Blue edit pencil (reference card, top-right). Never a dead
	# button: rename mode when the claim RPC supports updating the
	# name, else a read-only name/ID view (see _on_pencil_pressed).
	var pencil := _pencil_button()
	pencil.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	pencil.pressed.connect(_on_pencil_pressed)
	row.add_child(pencil)
	# ---- Tabs: Info / Avatars / Frames ----
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 10)
	root.add_child(tabs)
	for tab_id in ["info", "avatars", "frames"]:
		var b := UiKit.dark_button(tab_id.capitalize(), 20)
		b.custom_minimum_size = Vector2(0, 56)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var captured: String = tab_id
		b.pressed.connect(func() -> void: _set_tab(captured))
		tabs.add_child(b)
		_tab_buttons[tab_id] = b
	# ---- Tab content ----
	_content = VBoxContainer.new()
	_content.add_theme_constant_override("separation", 12)
	root.add_child(_content)
	# ---- Back arrow, bottom-left ----
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(spacer)
	var back_row := HBoxContainer.new()
	back_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	root.add_child(back_row)
	var back := UiKit.dark_button("", 20)
	back.custom_minimum_size = Vector2(64, 56)
	var back_glyph := GlyphIcon.new()
	back_glyph.kind = "back"
	back_glyph.col_a = Color.WHITE
	back_glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# The glyph fills the button (a Button is not a container, so
	# anchors position it) and its own _draw centres on its size.
	UiKit.full_rect(back_glyph)
	back.add_child(back_glyph)
	back.pressed.connect(func() -> void: closed.emit())
	back_row.add_child(back)
	refresh()

func _fit_root_height() -> void:
	if _root == null:
		return
	var vp := get_viewport()
	if vp == null:
		return
	_root.custom_minimum_size = Vector2(0, maxf(0.0, vp.get_visible_rect().size.y - 28.0))

## Re-read Save / ShopData into every label and rebuild the tab
## content (called after a rename, and on mount).
func refresh() -> void:
	_name_label.text = Save.player_name
	_id_label.text = "ID: %s_%s" % [Save.player_name, profile_number(Save.account_id)]
	_rank_value_label.text = Save.rank_name()
	_xp_bar.value = Save.xp_into_level()
	_xp_bar.max_value = Save.XP_PER_LEVEL
	_xp_text_label.text = "%d/%d" % [Save.xp_into_level(), Save.XP_PER_LEVEL]
	_level_star_label.text = str(Save.level())
	_rebuild_content()

func _set_tab(tab_id: String) -> void:
	_tab = tab_id
	_style_tabs()
	_rebuild_content()

func _style_tabs() -> void:
	for tab_id in _tab_buttons.keys():
		var b: Button = _tab_buttons[tab_id]
		var bg := RoyalUi.GREEN if tab_id == _tab else RoyalUi.DEEP_RED
		var fg := RoyalUi.DARK_TEXT if tab_id == _tab else RoyalUi.GOLD_LIGHT
		b.add_theme_stylebox_override("normal", RoyalUi.card_style(bg, 22, 3))
		b.add_theme_stylebox_override("hover", RoyalUi.card_style(bg, 22, 3))
		b.add_theme_stylebox_override("pressed", RoyalUi.card_style(bg, 22, 3))
		b.add_theme_color_override("font_color", fg)
		b.add_theme_color_override("font_hover_color", fg)
		b.add_theme_color_override("font_pressed_color", fg)

func _rebuild_content() -> void:
	for c in _content.get_children():
		c.queue_free()
	_style_tabs()
	if _tab == "avatars":
		_content.add_child(_striker_card())
		_content.add_child(UiKit.muted_label("Your equipped striker — change it in the Store.", 16))
	elif _tab == "frames":
		_content.add_child(_board_card())
		_content.add_child(UiKit.muted_label("Your equipped board — change it in Equipment.", 16))
	else:
		_content.add_child(_no_club_row())
		var equip := HBoxContainer.new()
		equip.add_theme_constant_override("separation", 12)
		_content.add_child(equip)
		equip.add_child(_striker_card())
		equip.add_child(_board_card())
		# v10-equipment: the rest of the equipped set, honestly from
		# Save / EquipmentData — change it in Equipment.
		_content.add_child(_equipment_set_row())
		var medals := HBoxContainer.new()
		medals.add_theme_constant_override("separation", 12)
		_content.add_child(medals)
		medals.add_child(_empty_card("Medals", "No medals yet"))
		medals.add_child(_empty_card("Album Tokens", "No album tokens yet"))
		_content.add_child(_total_winnings_row())
		_content.add_child(_balance_row())
		_content.add_child(_stats_block())

func _on_pencil_pressed() -> void:
	if rename_supported():
		rename_name_requested.emit()
	else:
		_show_readonly_name_view()

## Fallback when the claim RPC cannot update a name: a read-only
## view of the name + ID — never a dead button, never a fake rename.
func _show_readonly_name_view() -> void:
	var pop: Dictionary = UiKit.popup_window("YOUR NAME", Vector2(560, 360))
	add_child(pop["dim"])
	var box: VBoxContainer = pop["box"]
	box.add_child(UiKit.body_label("Name: %s" % Save.player_name, 22))
	box.add_child(UiKit.body_label("ID: %s_%s" % [Save.player_name, profile_number(Save.account_id)], 22))
	box.add_child(UiKit.muted_label("Names cannot be changed right now — your name and ID above are read-only.", 16))
	pop["close"].pressed.connect(func() -> void: pop["dim"].queue_free())

## v10-equipment: the equipped puck finish, trail and pocket rim —
## the rest of the equipped set beyond the striker + board cards.
func _equipment_set_row() -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiKit.window_panel_style(14, 2))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	card.add_child(vb)
	var t := Label.new()
	t.text = "Equipment Set"
	t.add_theme_font_size_override("font_size", 20)
	t.add_theme_color_override("font_color", UiKit.TEXT)
	vb.add_child(t)
	var s := Label.new()
	s.text = EquipmentData.equipped_summary(Save.equipped_striker, Save.equipped_puck, Save.equipped_trail, Save.equipped_pocket)
	s.add_theme_font_size_override("font_size", 18)
	s.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	s.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(s)
	var hint := UiKit.muted_label("Change it in Equipment.", 16)
	vb.add_child(hint)
	return card

func _no_club_row() -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiKit.window_panel_style(14, 2))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	card.add_child(row)
	var ring := GlyphIcon.new()
	ring.kind = "ring"
	ring.col_a = UiKit.MUTED
	ring.custom_minimum_size = Vector2(56, 56)
	row.add_child(ring)
	var label := Label.new()
	label.text = "No Club"
	label.add_theme_font_size_override("font_size", 24)
	label.add_theme_color_override("font_color", UiKit.TEXT)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	return card

## The equipped striker, honestly from ShopData: name, code-drawn
## disc in its colours, and Force / Aim / Time segmented bars
## (bar = stat / max, value printed beside it). The pencil opens
## the shop at the strikers tab.
func _striker_card() -> PanelContainer:
	var striker: Dictionary = ShopData.striker_by_id(Save.equipped_striker)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiKit.window_panel_style(14, 2))
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	card.add_child(vb)
	var head := HBoxContainer.new()
	vb.add_child(head)
	var name_label := Label.new()
	name_label.text = String(striker.get("name", "Striker"))
	name_label.add_theme_font_size_override("font_size", 22)
	name_label.add_theme_color_override("font_color", UiKit.TEXT)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(name_label)
	var pencil := _pencil_button()
	pencil.pressed.connect(func() -> void: open_strikers_requested.emit())
	head.add_child(pencil)
	var disc := GlyphIcon.new()
	disc.kind = "disc"
	disc.col_a = striker.get("color", Color(0.95, 0.78, 0.28))
	disc.col_b = striker.get("ring", Color(0.85, 0.55, 0.15))
	disc.custom_minimum_size = Vector2(84, 84)
	disc.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vb.add_child(disc)
	vb.add_child(_stat_row("Force", int(striker.get("force", 100)), 115))
	vb.add_child(_stat_row("Aim", int(striker.get("aim", 100)), 115))
	vb.add_child(_stat_row("Time", int(striker.get("time", 20)), 25))
	return card

## The equipped board ("pucks set"), honestly from ShopData: name
## and a code-drawn mini board in its colours. The pencil opens
## the shop at the boards tab.
func _board_card() -> PanelContainer:
	var board: Dictionary = ShopData.board_by_id(Save.equipped_board)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiKit.window_panel_style(14, 2))
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	card.add_child(vb)
	var head := HBoxContainer.new()
	vb.add_child(head)
	var name_label := Label.new()
	name_label.text = String(board.get("name", "Board"))
	name_label.add_theme_font_size_override("font_size", 22)
	name_label.add_theme_color_override("font_color", UiKit.TEXT)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(name_label)
	var pencil := _pencil_button()
	pencil.pressed.connect(func() -> void: open_boards_requested.emit())
	head.add_child(pencil)
	var mini := GlyphIcon.new()
	mini.kind = "board"
	mini.col_a = board.get("surface", Color(0.88, 0.71, 0.47))
	mini.col_b = board.get("frame", Color(0.42, 0.22, 0.11))
	mini.custom_minimum_size = Vector2(120, 120)
	mini.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vb.add_child(mini)
	var equipped := Label.new()
	equipped.text = "Equipped"
	equipped.add_theme_font_size_override("font_size", 16)
	equipped.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	equipped.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(equipped)
	return card

## One segmented stat bar: name + 10 segments (filled = value/max)
## + the value. Honest bars — the value is printed, never hidden.
func _stat_row(stat_name: String, value: int, max_value: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var key := Label.new()
	key.text = stat_name
	key.add_theme_font_size_override("font_size", 16)
	key.add_theme_color_override("font_color", UiKit.TEXT)
	key.custom_minimum_size = Vector2(52, 0)
	row.add_child(key)
	var segs := HBoxContainer.new()
	segs.add_theme_constant_override("separation", 2)
	segs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	segs.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(segs)
	var filled := clampi(int(roundf(float(value) / float(maxi(1, max_value)) * 10.0)), 0, 10)
	for i in range(10):
		var seg := ColorRect.new()
		seg.color = Color(0.35, 0.85, 0.35) if i < filled else Color(0.22, 0.15, 0.10)
		seg.custom_minimum_size = Vector2(0, 12)
		seg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		segs.add_child(seg)
	var val := Label.new()
	val.text = str(value)
	val.add_theme_font_size_override("font_size", 16)
	val.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	val.custom_minimum_size = Vector2(36, 0)
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(val)
	return row

## An honest empty-state card (Medals / Album Tokens): we have
## none, so it says so. No pencil — there is nowhere for one to go.
func _empty_card(title: String, empty_text: String) -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiKit.window_panel_style(14, 2))
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	card.add_child(vb)
	var t := Label.new()
	t.text = title
	t.add_theme_font_size_override("font_size", 20)
	t.add_theme_color_override("font_color", UiKit.TEXT)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(t)
	var glyph := GlyphIcon.new()
	glyph.kind = "empty"
	glyph.col_a = Color(0.80, 0.55, 0.40, 0.7)
	glyph.custom_minimum_size = Vector2(64, 64)
	glyph.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vb.add_child(glyph)
	var e := Label.new()
	e.text = empty_text
	e.add_theme_font_size_override("font_size", 16)
	e.add_theme_color_override("font_color", UiKit.MUTED)
	e.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(e)
	return card

## v10.4: the player's live balances — coins and gems, honestly
## from Save. The gems economy lives here too, so the profile shows
## both currencies side by side.
func _balance_row() -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiKit.window_panel_style(14, 2))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(row)
	var key := Label.new()
	key.text = "Balance:"
	key.add_theme_font_size_override("font_size", 22)
	key.add_theme_color_override("font_color", UiKit.TEXT)
	row.add_child(key)
	var coins := Label.new()
	coins.text = "◉ %d" % Save.coins
	coins.add_theme_font_size_override("font_size", 22)
	coins.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	row.add_child(coins)
	var gems := Label.new()
	gems.text = "◆ %d" % Save.gems
	gems.add_theme_font_size_override("font_size", 22)
	gems.add_theme_color_override("font_color", Color(0.0, 0.898, 1.0)) # cyan #00E5FF
	row.add_child(gems)
	return card

func _total_winnings_row() -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiKit.window_panel_style(14, 2))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(row)
	var key := Label.new()
	key.text = "Total Winnings:"
	key.add_theme_font_size_override("font_size", 22)
	key.add_theme_color_override("font_color", UiKit.TEXT)
	row.add_child(key)
	var val := Label.new()
	val.text = str(total_winnings_display())
	val.add_theme_font_size_override("font_size", 22)
	val.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	row.add_child(val)
	var coin := Label.new()
	coin.text = "◉"
	coin.add_theme_font_size_override("font_size", 22)
	coin.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	row.add_child(coin)
	return card

## Stats from REAL Save fields only, never invented. No country
## flag (we collect no country), and the rank records are "—"
## (we have no world/country ranking).
func _stats_block() -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiKit.window_panel_style(14, 2))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	card.add_child(vb)
	_stats_row(vb, "Games Won:", "%d out of %d" % [Save.matches_won, Save.matches_played])
	_stats_row(vb, "Win Rate:", "%d%%" % int(roundf(Save.win_rate())))
	_stats_row(vb, "Current Win Streak:", str(Save.win_streak))
	_stats_row(vb, "Best Win Streak:", str(best_win_streak_display()))
	_stats_row(vb, "World Rank Record:", "—")
	_stats_row(vb, "Country Rank Record:", "—")
	return card

func _stats_row(parent: VBoxContainer, key_text: String, value_text: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	var key := Label.new()
	key.text = key_text
	key.add_theme_font_size_override("font_size", 18)
	key.add_theme_color_override("font_color", UiKit.TEXT)
	row.add_child(key)
	var val := Label.new()
	val.text = value_text
	val.add_theme_font_size_override("font_size", 18)
	val.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	row.add_child(val)

## A small blue button with a code-drawn pencil glyph (the edit
## pencil of the reference card). The glyph is mouse-transparent,
## so taps hit the button.
func _pencil_button() -> Button:
	var b := UiKit.dark_button("", 20)
	b.custom_minimum_size = Vector2(48, 48)
	var glyph := GlyphIcon.new()
	glyph.kind = "pencil"
	glyph.custom_minimum_size = Vector2(28, 28)
	glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiKit.full_rect(glyph)
	b.add_child(glyph)
	return b
