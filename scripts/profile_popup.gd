class_name ProfilePopup
extends RefCounted

## Dec 16 (user 10:00, reference video): tapping a profile pic in
## the match opens THIS window — the big profile panel exactly
## like his video (avatar + name + ID + RANK + royal ruby/gold XP bar
## with the gold star medallion level, NO CLUB, striker card with FORCE /
## AIM / TIME segments beside the pucks card, MEDALS | ALBUM
## TOKENS, TOTAL WINNINGS with his coin, career stats), built
## from his own supplied elements (6259 sample, 6260 ornate
## frame, 6261 pill plates, 6262 XP star + stat segments,
## 6263/6264 coin / gem / none icons — the same extracted art
## the profile page uses). Content scrolls inside the frame
## like the video; red X top-right, CLOSE at the bottom, tap
## outside closes. Text sits centred inside its window/banner,
## nothing on a border, nothing cut at any phone size.
##
## Data honesty (unchanged): my numbers are the real Save
## counters, a bot persona's are derived stable from its XP,
## and a real online opponent who only shares name + level
## reads "—" instead of invented numbers.

const TEX_COIN := preload("res://art/profile_user/icon_coin.png")
const TEX_GEM := preload("res://art/profile_user/icon_gem.png")
const TEX_NONE := preload("res://art/profile_user/icon_none.png")
const TEX_STAR := preload("res://art/profile_user/xp_star_royal.png")
const TEX_SEG_ON := preload("res://art/profile_user/seg_green.png")
const TEX_SEG_OFF := preload("res://art/profile_user/seg_empty.png")
const TEX_VELVET := preload("res://art/profile_user/velvet.png")
const TEX_CORNER_TL := preload("res://art/profile_user/frame_corner_tl.png")
const TEX_CORNER_TR := preload("res://art/profile_user/frame_corner_tr.png")
const TEX_CORNER_BL := preload("res://art/profile_user/frame_corner_bl.png")
const TEX_CORNER_BR := preload("res://art/profile_user/frame_corner_br.png")
const TEX_EDGE_T := preload("res://art/profile_user/frame_edge_top.png")
const TEX_EDGE_B := preload("res://art/profile_user/frame_edge_bottom.png")
const TEX_EDGE_L := preload("res://art/profile_user/frame_edge_left.png")
const TEX_EDGE_R := preload("res://art/profile_user/frame_edge_right.png")

const CREAM := Color(0.98, 0.93, 0.82)
const GOLD_TXT := Color(1.0, 0.90, 0.58)
const GOLD_DIM := Color(0.90, 0.76, 0.45)

## The pucks cluster from the video's right card: seven pieces
## in a hex, the set's own colours, red queen in the middle.
class PuckCluster:
	extends Control
	var light := Color(0.97, 0.97, 0.95)
	var dark := Color(0.05, 0.05, 0.06)
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.155
		var spots := [Vector2.ZERO]
		for i in range(6):
			var a := TAU * float(i) / 6.0 - PI / 2.0
			spots.append(Vector2(cos(a), sin(a)) * r * 2.08)
		for i in range(spots.size()):
			var p: Vector2 = c + spots[i]
			draw_circle(p + Vector2(2, 3), r, Color(0, 0, 0, 0.4),
				true, -1.0, true)
			var col := Color(0.85, 0.10, 0.14) if i == 0 else \
				(light if i % 2 == 1 else dark)
			draw_circle(p, r, col, true, -1.0, true)
			draw_circle(p + Vector2(-r * 0.32, -r * 0.36), r * 0.30,
				Color(1, 1, 1, 0.35), true, -1.0, true)
			draw_arc(p, r * 0.72, 0, TAU, 32,
				Color(0, 0, 0, 0.18), 2.0, true)

static func _label(text: String, fs: int, col: Color,
		align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := RoyalUi.label(text, fs, col)
	l.horizontal_alignment = align
	return l

static func _img(tex: Texture2D, sz: Vector2) -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_SCALE
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if sz != Vector2.ZERO:
		t.custom_minimum_size = sz
		t.size = sz
	return t

static func _card_style(pill: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.33, 0.05, 0.085, 0.97) if pill \
		else Color(0.29, 0.045, 0.075, 0.97)
	sb.border_color = Color(0.88, 0.67, 0.30)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(16 if pill else 14)
	sb.content_margin_left = 22
	sb.content_margin_right = 22
	sb.content_margin_top = 14
	sb.content_margin_bottom = 14
	sb.shadow_color = Color(0, 0, 0, 0.5)
	sb.shadow_size = 6
	sb.shadow_offset = Vector2(0, 3)
	sb.anti_aliasing = true
	return sb

static func _card(pill: bool = false) -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _card_style(pill))
	return card

## His 6260 ornate frame assembled from its own pieces behind
## the panel content: velvet centre, gold rails, carved corners.
static func _ornate_bg(holder: Control) -> void:
	var velvet := _img(TEX_VELVET, Vector2.ZERO)
	velvet.set_anchors_preset(Control.PRESET_FULL_RECT)
	velvet.offset_left = 20
	velvet.offset_top = 18
	velvet.offset_right = -20
	velvet.offset_bottom = -18
	velvet.modulate = Color(0.82, 0.78, 0.80)
	holder.add_child(velvet)
	var edge_t := _img(TEX_EDGE_T, Vector2.ZERO)
	edge_t.anchor_right = 1.0
	edge_t.offset_left = 84
	edge_t.offset_right = -84
	edge_t.offset_bottom = 38
	holder.add_child(edge_t)
	var edge_b := _img(TEX_EDGE_B, Vector2.ZERO)
	edge_b.anchor_top = 1.0
	edge_b.anchor_bottom = 1.0
	edge_b.anchor_right = 1.0
	edge_b.offset_left = 84
	edge_b.offset_right = -84
	edge_b.offset_top = -38
	holder.add_child(edge_b)
	var edge_l := _img(TEX_EDGE_L, Vector2.ZERO)
	edge_l.anchor_bottom = 1.0
	edge_l.offset_top = 72
	edge_l.offset_bottom = -72
	edge_l.offset_right = 44
	holder.add_child(edge_l)
	var edge_r := _img(TEX_EDGE_R, Vector2.ZERO)
	edge_r.anchor_left = 1.0
	edge_r.anchor_right = 1.0
	edge_r.anchor_bottom = 1.0
	edge_r.offset_left = -44
	edge_r.offset_top = 72
	edge_r.offset_bottom = -72
	holder.add_child(edge_r)
	var corners := [
		[TEX_CORNER_TL, 0.0, 0.0], [TEX_CORNER_TR, 1.0, 0.0],
		[TEX_CORNER_BL, 0.0, 1.0], [TEX_CORNER_BR, 1.0, 1.0]]
	for cn in corners:
		var c := _img(cn[0], Vector2(98, 80))
		c.anchor_left = cn[1]
		c.anchor_right = cn[1]
		c.anchor_top = cn[2]
		c.anchor_bottom = cn[2]
		c.offset_left = -98.0 if cn[1] > 0.5 else 0.0
		c.offset_right = 0.0 if cn[1] > 0.5 else 98.0
		c.offset_top = -80.0 if cn[2] > 0.5 else 0.0
		c.offset_bottom = 0.0 if cn[2] > 0.5 else 80.0
		holder.add_child(c)

static func _icon_sparkle(tex: Texture2D, sz: float,
		delay: float) -> Control:
	var wrap := Control.new()
	wrap.custom_minimum_size = Vector2(sz, sz)
	wrap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(_img(tex, Vector2(sz, sz)))
	var sp := ProfileScreen.Sparkle.new()
	sp.position = Vector2(sz - 8, -8)
	sp.size = Vector2(20, 20)
	sp.pivot_offset = Vector2(10, 10)
	sp.modulate.a = 0.0
	wrap.add_child(sp)
	var tw := sp.create_tween()
	tw.set_loops()
	tw.tween_interval(delay)
	tw.tween_property(sp, "modulate:a", 1.0, 0.35)
	tw.parallel().tween_property(sp, "scale", Vector2(1.25, 1.25), 0.35)
	tw.parallel().tween_property(sp, "rotation", 0.6, 0.7)
	tw.tween_property(sp, "modulate:a", 0.0, 0.35)
	tw.parallel().tween_property(sp, "scale", Vector2(0.5, 0.5), 0.35)
	tw.tween_interval(1.6)
	return wrap

## One FORCE / AIM / TIME row: his green segment element tiled
## x10, filled = value / max, the real value beside it.
static func _stat_row(stat_name: String, value: int,
		known: bool) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 7)
	var key := _label(stat_name, 19, GOLD_DIM)
	key.custom_minimum_size = Vector2(54, 0)
	key.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(key)
	var segs := HBoxContainer.new()
	segs.add_theme_constant_override("separation", 2)
	segs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	segs.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(segs)
	var filled := clampi(int(roundf(float(value) / 100.0 * 10.0)),
		0, 10) if known else 0
	for i in range(10):
		var seg := _img(TEX_SEG_ON if i < filled else TEX_SEG_OFF,
			Vector2(0, 20))
		seg.custom_minimum_size = Vector2(0, 20)
		seg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		segs.add_child(seg)
	var val := _label(str(value) if known else "—", 20, CREAM,
		HORIZONTAL_ALIGNMENT_RIGHT)
	val.custom_minimum_size = Vector2(36, 0)
	val.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(val)
	return row

## Build the whole popup. `avatar` is the framed profile pic
## control (match builds it so the level frame + flag match the
## HUD). Returns {dim, win, close, red_x}; the caller owns
## closing (dim tap-outside included via the returned dim).
static func build(d: Dictionary, avatar: Control,
		vp: Vector2) -> Dictionary:
	var known := bool(d.get("known", false))
	var level := int(d.get("level", 1))
	var xp := int(d.get("xp", 0))
	var dim := ColorRect.new()
	dim.name = "ProfilePopup"
	dim.color = Color(0.02, 0.01, 0.02, 0.62)
	UiKit.full_rect(dim)
	# Plain Control, not a container: a PanelContainer would
	# stretch the red X (a direct child) over the whole panel.
	var win := Control.new()
	win.name = "ProfileWindow"
	var w := clampf(vp.x - 20.0, 320.0, 684.0)
	var h := clampf(vp.y * 0.74, 700.0, 1200.0)
	h = minf(h, vp.y - 40.0)
	win.set_anchors_preset(Control.PRESET_CENTER)
	win.offset_left = -w / 2.0
	win.offset_right = w / 2.0
	win.offset_top = -h / 2.0
	win.offset_bottom = h / 2.0
	dim.add_child(win)
	var bg := Control.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	win.add_child(bg)
	_ornate_bg(bg)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 10)
	outer.set_anchors_preset(Control.PRESET_FULL_RECT)
	outer.offset_left = 46
	outer.offset_right = -46
	outer.offset_top = 40
	outer.offset_bottom = -40
	win.add_child(outer)
	# Header, exactly the video's top block: pic left, then
	# name / ID / RANK / blue XP bar + gold star / xp numbers.
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 16)
	outer.add_child(head)
	avatar.name = "ProfilePic"
	avatar.custom_minimum_size = Vector2(124, 124)
	avatar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	# Small left inset so the country flag badge never sits on
	# the ornate frame rail.
	var av_wrap := MarginContainer.new()
	av_wrap.add_theme_constant_override("margin_left", 10)
	av_wrap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	av_wrap.add_child(avatar)
	head.add_child(av_wrap)
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_theme_constant_override("separation", 1)
	head.add_child(mid)
	var name_lab := _label(String(d.get("name", "Player")), 34, CREAM)
	name_lab.name = "ProfileName"
	name_lab.clip_text = true
	mid.add_child(name_lab)
	var country := String(d.get("country", ""))
	var id_lab := _label("ID: %s" % String(d.get("id_text", "—"))
		+ ((" · " + country) if country != "" else ""), 22, GOLD_DIM)
	id_lab.name = "ProfileId"
	id_lab.clip_text = true
	mid.add_child(id_lab)
	# Dec 16: world top-3 also named here (frame carries the
	# number); only when a real world rank is known.
	var wr := int(d.get("world_rank", 0))
	var rank_lab := _label(("WORLD #%d · " % wr if wr >= 1 and wr <= 3 else "")
		+ "RANK: %s · LEVEL %d" % [
		String(d.get("rank", "")).to_upper(), level], 22, GOLD_DIM)
	rank_lab.name = "ProfileLevel"
	# Dec 17 popup-width audit: WORLD #1 + GRAND MASTER + LEVEL
	# 600 is wider than the header column — wrap, never clip.
	rank_lab.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mid.add_child(rank_lab)
	var xp_row := HBoxContainer.new()
	xp_row.add_theme_constant_override("separation", 6)
	mid.add_child(xp_row)
	var bar := ProfileScreen.GlossBar.new()
	bar.name = "ProfileXpBar"
	bar.frac = float(xp % Save.XP_PER_LEVEL) / \
		float(Save.XP_PER_LEVEL) if known else 0.0
	bar.label_text = ("%d / %d XP" % [xp % Save.XP_PER_LEVEL,
		Save.XP_PER_LEVEL]) if known else ""
	bar.custom_minimum_size = Vector2(0, 36)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	xp_row.add_child(bar)
	var star_wrap := Control.new()
	star_wrap.custom_minimum_size = Vector2(72, 72)
	star_wrap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	star_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var star_img := _img(TEX_STAR, Vector2(72, 72))
	star_img.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	star_wrap.add_child(star_img)
	var lvl := _label(str(level), 29, Color(1.0, 0.95, 0.84),
		HORIZONTAL_ALIGNMENT_CENTER)
	lvl.add_theme_constant_override("outline_size", 3)
	lvl.add_theme_color_override("font_outline_color",
		Color(0.25, 0.02, 0.05, 0.9))
	lvl.position = Vector2.ZERO
	lvl.size = Vector2(72, 72)
	lvl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	star_wrap.add_child(lvl)
	xp_row.add_child(star_wrap)
	var xp_lab := _label("%d/%d" % [xp % Save.XP_PER_LEVEL,
		Save.XP_PER_LEVEL] if known else "—/%d" % Save.XP_PER_LEVEL,
		21, GOLD_DIM)
	xp_lab.name = "ProfileXp"
	mid.add_child(xp_lab)
	# Everything below scrolls inside the frame, like the video.
	var scroll := ScrollContainer.new()
	scroll.name = "ProfileScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# No grey scrollbar inside his frame (the video has none);
	# the content still scrolls by finger.
	scroll.get_v_scroll_bar().modulate.a = 0.0
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(scroll)
	var box := VBoxContainer.new()
	box.name = "ProfileContent"
	box.add_theme_constant_override("separation", 12)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(box)
	# NO CLUB pill, centred.
	var club := _card(true)
	club.custom_minimum_size = Vector2(0, 66)
	var club_row := HBoxContainer.new()
	club_row.alignment = BoxContainer.ALIGNMENT_CENTER
	club_row.add_theme_constant_override("separation", 18)
	club.add_child(club_row)
	var ring := ProfileScreen.Emblem.new()
	ring.kind = "ring"
	ring.custom_minimum_size = Vector2(40, 40)
	ring.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	club_row.add_child(ring)
	var club_lab := _label("NO CLUB", 26, CREAM,
		HORIZONTAL_ALIGNMENT_CENTER)
	club_lab.name = "ProfileNoClub"
	club_lab.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	club_row.add_child(club_lab)
	box.add_child(club)
	# Striker card | pucks card.
	var equip := HBoxContainer.new()
	equip.add_theme_constant_override("separation", 12)
	box.add_child(equip)
	var striker: Dictionary = d.get("striker", {})
	var s_card := _card()
	s_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s_card.custom_minimum_size = Vector2(0, 268)
	var s_vb := VBoxContainer.new()
	s_vb.add_theme_constant_override("separation", 6)
	s_card.add_child(s_vb)
	var s_name := _label(String(striker.get("name", "—")).to_upper(),
		22, GOLD_TXT, HORIZONTAL_ALIGNMENT_CENTER)
	s_name.name = "ProfileStrikerName"
	s_name.clip_text = true
	s_vb.add_child(s_name)
	var s_art := String(striker.get("art", ""))
	if s_art != "" and ResourceLoader.exists(s_art):
		var simg := _img(load(s_art), Vector2(92, 92))
		simg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		simg.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		s_vb.add_child(simg)
	else:
		var none1 := _img(TEX_NONE, Vector2(72, 72))
		none1.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		s_vb.add_child(none1)
	s_vb.add_child(_stat_row("FORCE",
		int(striker.get("force", 0)), known))
	s_vb.add_child(_stat_row("AIM", int(striker.get("aim", 0)), known))
	s_vb.add_child(_stat_row("TIME",
		int(striker.get("time", 0)), known))
	equip.add_child(s_card)
	var puck: Dictionary = d.get("puck", {})
	var p_card := _card()
	p_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p_card.custom_minimum_size = Vector2(0, 268)
	var p_vb := VBoxContainer.new()
	p_vb.add_theme_constant_override("separation", 6)
	p_card.add_child(p_vb)
	var p_name := _label(String(puck.get("name", "—")).to_upper(),
		22, GOLD_TXT, HORIZONTAL_ALIGNMENT_CENTER)
	p_name.name = "ProfilePuckName"
	p_name.clip_text = true
	p_vb.add_child(p_name)
	var cluster := PuckCluster.new()
	cluster.name = "ProfilePuckCluster"
	cluster.custom_minimum_size = Vector2(150, 150)
	cluster.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	if puck.has("white"):
		cluster.light = puck["white"]
		cluster.dark = puck["black"]
	p_vb.add_child(cluster)
	var p_sub := _label(String(puck.get("rarity", "STANDARD")).to_upper()
		if known else "NOT SHARED YET", 20, GOLD_DIM,
		HORIZONTAL_ALIGNMENT_CENTER)
	p_vb.add_child(p_sub)
	equip.add_child(p_card)
	# MEDALS (real achievements live here) | ALBUM TOKENS.
	var medals := HBoxContainer.new()
	medals.add_theme_constant_override("separation", 12)
	box.add_child(medals)
	var m_card := _card()
	m_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var m_vb := VBoxContainer.new()
	m_vb.add_theme_constant_override("separation", 5)
	m_card.add_child(m_vb)
	var m_head := _label("MEDALS", 24, GOLD_TXT,
		HORIZONTAL_ALIGNMENT_CENTER)
	m_head.name = "ProfileAchievementsHead"
	m_vb.add_child(m_head)
	var ach: Array = d.get("achievements", [])
	var real_ach: Array = []
	for a in ach:
		if not String(a).begins_with("No achievements") \
				and not String(a).begins_with("Details"):
			real_ach.append(String(a))
	if real_ach.is_empty():
		var m_icon := _img(TEX_NONE, Vector2(54, 54))
		m_icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		m_vb.add_child(m_icon)
		var m_none := _label("NO MEDALS YET" if known
			else "DETAILS NOT SHARED YET", 19, GOLD_DIM,
			HORIZONTAL_ALIGNMENT_CENTER)
		m_none.name = "ProfileAchievement0"
		m_none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		m_vb.add_child(m_none)
	else:
		for i in range(real_ach.size()):
			var al := _label(String(real_ach[i]), 20, CREAM,
				HORIZONTAL_ALIGNMENT_CENTER)
			al.name = "ProfileAchievement%d" % i
			al.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			m_vb.add_child(al)
	medals.add_child(m_card)
	var a_card := _card()
	a_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var a_vb := VBoxContainer.new()
	a_vb.add_theme_constant_override("separation", 5)
	a_card.add_child(a_vb)
	a_vb.add_child(_label("ALBUM TOKENS", 24, GOLD_TXT,
		HORIZONTAL_ALIGNMENT_CENTER))
	var a_icon := _img(TEX_NONE, Vector2(54, 54))
	a_icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	a_vb.add_child(a_icon)
	a_vb.add_child(_label("NO ALBUM TOKENS YET", 19, GOLD_DIM,
		HORIZONTAL_ALIGNMENT_CENTER))
	medals.add_child(a_card)
	# TOTAL WINNINGS pill, coin centred with the text.
	var win_card := _card(true)
	win_card.custom_minimum_size = Vector2(0, 66)
	var win_row := HBoxContainer.new()
	win_row.alignment = BoxContainer.ALIGNMENT_CENTER
	win_row.add_theme_constant_override("separation", 10)
	win_card.add_child(win_row)
	var winnings := int(d.get("winnings", -1))
	var win_lab := _label("TOTAL WINNINGS: %s" % (
		str(winnings) if winnings >= 0 else "—"), 25, CREAM,
		HORIZONTAL_ALIGNMENT_CENTER)
	win_lab.name = "ProfileWinnings"
	win_lab.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	win_row.add_child(win_lab)
	win_row.add_child(_icon_sparkle(TEX_COIN, 34.0, 0.4))
	box.add_child(win_card)
	# BALANCE pill — only my own popup knows my balance.
	var bal_coins := int(d.get("balance_coins", -1))
	if bal_coins >= 0:
		var bal := _card(true)
		bal.custom_minimum_size = Vector2(0, 66)
		var bal_row := HBoxContainer.new()
		bal_row.alignment = BoxContainer.ALIGNMENT_CENTER
		bal_row.add_theme_constant_override("separation", 10)
		bal.add_child(bal_row)
		var bal_key := _label("BALANCE:", 25, CREAM,
			HORIZONTAL_ALIGNMENT_CENTER)
		bal_key.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		bal_row.add_child(bal_key)
		bal_row.add_child(_icon_sparkle(TEX_COIN, 36.0, 0.9))
		var bal_c := _label(str(bal_coins), 25, GOLD_TXT,
			HORIZONTAL_ALIGNMENT_CENTER)
		bal_c.name = "ProfileBalanceCoins"
		bal_c.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		bal_row.add_child(bal_c)
		bal_row.add_child(_icon_sparkle(TEX_GEM, 36.0, 1.5))
		var bal_g := _label(str(int(d.get("balance_gems", 0))), 25,
			Color(0.45, 0.82, 1.0), HORIZONTAL_ALIGNMENT_CENTER)
		bal_g.name = "ProfileBalanceGems"
		bal_g.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		bal_row.add_child(bal_g)
		box.add_child(bal)
	# Career stats, the video's closing block.
	var matches := int(d.get("matches", 0))
	var wins := int(d.get("wins", 0))
	var win_rate := int(roundf(float(wins) /
		float(maxi(1, matches)) * 100.0))
	var stats := _card()
	var st_vb := VBoxContainer.new()
	st_vb.add_theme_constant_override("separation", 5)
	stats.add_child(st_vb)
	var stat_lines := [
		["ProfileMatches", "GAMES WON: %d OUT OF %d" % [wins, matches]
			if known else "GAMES WON: —"],
		["ProfileWins", "WIN RATE: %d%%" % win_rate
			if known else "WIN RATE: —"],
		["ProfileStreak", "CURRENT WIN STREAK: %d" %
			int(d.get("streak_cur", 0)) if known
			else "CURRENT WIN STREAK: —"],
		["ProfileBestStreak", "BEST WIN STREAK: %d" %
			int(d.get("streak_best", 0)) if known
			else "BEST WIN STREAK: —"],
		["ProfileWorldRank", "WORLD RANK RECORD: —"],
		["ProfileCountryRank", "COUNTRY RANK RECORD: —"],
	]
	for entry in stat_lines:
		var sl := _label(String(entry[1]), 22, CREAM)
		sl.name = String(entry[0])
		st_vb.add_child(sl)
	box.add_child(stats)
	# CLOSE stays fixed under the scroll, centred in the frame.
	var close_btn := UiKit.gold_button("CLOSE", 28)
	close_btn.name = "ProfileClose"
	close_btn.custom_minimum_size = Vector2(320, 76)
	close_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	outer.add_child(close_btn)
	# Red X overlapping the top-right corner, like the video.
	var red_x := Button.new()
	red_x.name = "ProfileRedX"
	red_x.text = "✕"
	red_x.focus_mode = Control.FOCUS_NONE
	red_x.add_theme_font_size_override("font_size", 30)
	red_x.add_theme_color_override("font_color", Color.WHITE)
	red_x.add_theme_color_override("font_hover_color", Color.WHITE)
	red_x.add_theme_color_override("font_pressed_color", Color.WHITE)
	var xsb := StyleBoxFlat.new()
	xsb.bg_color = Color(0.85, 0.12, 0.16)
	xsb.border_color = Color(1.0, 0.85, 0.45)
	xsb.set_border_width_all(2)
	xsb.set_corner_radius_all(12)
	xsb.shadow_color = Color(0, 0, 0, 0.5)
	xsb.shadow_size = 5
	xsb.shadow_offset = Vector2(0, 2)
	for state in ["normal", "hover", "pressed", "disabled"]:
		red_x.add_theme_stylebox_override(state, xsb)
	red_x.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	red_x.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	red_x.offset_left = -34
	red_x.offset_right = 14
	red_x.offset_top = -14
	red_x.offset_bottom = 34
	win.add_child(red_x)
	RoyalUi.apply_cinzel(dim)
	# Pop in as one beautiful window.
	win.pivot_offset = Vector2(w, h) * 0.5
	win.scale = Vector2(0.88, 0.88)
	win.modulate.a = 0.0
	var tw := win.create_tween()
	tw.tween_property(win, "scale", Vector2.ONE, 0.32) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(win, "modulate:a", 1.0, 0.2)
	return {"dim": dim, "win": win, "close": close_btn, "red_x": red_x}
