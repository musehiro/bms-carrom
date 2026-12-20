class_name UiKit
extends RefCounted

## Shared gold-on-dark UI helpers (design doc 7).


## Fill the parent exactly, deterministically. (set_anchors_preset proved
## unreliable for runtime-created screens: it preserved the zero size.)
static func full_rect(c: Control) -> void:
	c.anchor_left = 0.0
	c.anchor_top = 0.0
	c.anchor_right = 1.0
	c.anchor_bottom = 1.0
	c.offset_left = 0.0
	c.offset_top = 0.0
	c.offset_right = 0.0
	c.offset_bottom = 0.0

const GOLD := Color(1.0, 0.788, 0.290) # NEON ROYAL #FFC94A (was ChatGPT wood #FFD044)
const GOLD_LIGHT := Color(1.0, 0.878, 0.541) # NEON ROYAL #FFE08A (was #FFF0A0)

## NEON ROYAL theme (2026-12-03, user-confirmed — supersedes the
## deep-red theme): midnight navy gradient #10182B -> #060A15.
## The names are kept for the call sites/tests; the values are neon.
const DEEP_RED_TOP := Color(0.35, 0.05, 0.09) # Dec 15: royal deep red (his pages)
const DEEP_RED_BOTTOM := Color(0.16, 0.02, 0.05) # Dec 15: royal deep red
const DEEP_RED_DIM := Color(0.012, 0.024, 0.063, 0.62) # NEON #030610 popup dim (was deep-red)
const GOLD_OUTLINE_DARK := Color(0.012, 0.024, 0.063) # NEON #030610 outline behind gold titles

## NEON ROYAL window look (2026-12-03, user-confirmed — supersedes
## the v10.1 deep-red/brown window family): every popup/window sits
## on a dark navy glass panel (#10182B) with a metallic gold border
## and a royal-purple header, with chunky 3-D colour-coded buttons.
## All windows share these values so the stake picker, Coin Rewards,
## chests, Lucky Shot, shop, equipment, profile, VS and result
## screens read as one family. Own colours, own art — the look, not
## the reference's assets.
const WINDOW_BG := Color(0.23, 0.05, 0.09, 0.98) # Dec 15: royal burgundy panel (his pages)
const WINDOW_BG_DEEP := Color(0.16, 0.02, 0.05, 0.98) # Dec 16: royal burgundy (was navy)
const RIBBON_TOP := Color(0.45, 0.05, 0.10) # Dec 16 (user): his red banner, NEVER purple
const RIBBON_BOTTOM := Color(0.28, 0.03, 0.07) # Dec 16: deep red banner shade
const RIBBON_TAIL := Color(0.85, 0.62, 0.20) # Dec 16: gold ribbon tails
const RIBBON_BORDER := Color(1.0, 0.788, 0.290) # NEON gold #FFC94A

## The video window panel: warm dark brown-red, thick gold border,
## 20 px corners. Used by popup_window and by every hand-built
## window (Coin Rewards, chests, Lucky Shot, quick chat, shop and
## equipment cards, profile cards).
static func window_panel_style(radius: int = 20, border_w: int = 3) -> StyleBoxFlat:
	return panel_style(WINDOW_BG, GOLD, radius, border_w)

## Orange ribbon header, video style: folded-tail chevrons on both
## sides of an orange ribbon panel carrying a white bold title.
## Returns the HBox (named "RibbonHeader"); the title Label inside
## is named "RibbonTitle" and carries `text` verbatim, so tests and
## callers can find it by text.
static func ribbon_header(text: String, font_size: int = 32) -> HBoxContainer:
	var ribbon := HBoxContainer.new()
	ribbon.name = "RibbonHeader"
	ribbon.alignment = BoxContainer.ALIGNMENT_CENTER
	ribbon.add_theme_constant_override("separation", 0)
	var tail_l := title_label("◀", font_size - 4)
	tail_l.add_theme_color_override("font_color", RIBBON_TAIL)
	ribbon.add_child(tail_l)
	var panel := PanelContainer.new()
	panel.name = "RibbonPanel"
	var sb := StyleBoxFlat.new()
	sb.bg_color = RIBBON_TOP
	sb.border_color = RIBBON_BORDER
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 22
	sb.content_margin_right = 22
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	panel.add_theme_stylebox_override("panel", sb)
	ribbon.add_child(panel)
	# Dec 17 UI manager: gold shimmer sweep on the ribbon title
	# (bounded tween, position/modulate only).
	PolishFx.gold_shimmer(panel)
	var header_label := title_label(text, font_size)
	header_label.name = "RibbonTitle"
	header_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header_label.add_theme_color_override("font_color", Color(1, 1, 1))
	panel.add_child(header_label)
	var tail_r := title_label("▶", font_size - 4)
	tail_r.add_theme_color_override("font_color", RIBBON_TAIL)
	ribbon.add_child(tail_r)
	return ribbon

## Big gold amount display, video style: gold title with a dark
## outline, as on the video's pot / fee / reward numbers. Named
## "AmountDisplay" so tests can find it.
static func amount_display(text: String, font_size: int = 44) -> Label:
	var l := gold_title(text, font_size)
	l.name = "AmountDisplay"
	return l

## v9 theme — rotating loading-screen tips (our own wording: slider /
## aim / queen-rule tips). The reference splash rotates tips at the
## bottom; ours rotate the same way, next to the 0-100 bar.
const LOADING_TIPS := [
	"Tip: Drag the striker along the baseline to line up your shot.",
	"Tip: Use a second finger for precision striker control.",
	"Tip: Cover the queen with one of your own coins on the very next shot.",
	"Tip: Pocket the queen only after you have pocketed one of your own coins.",
	"Tip: Aim with the guide line — tap AIM to switch it on or off.",
	"Tip: Win matches to win chests and coins.",
	"Tip: Practise against the computer in Solo mode.",
]
const TIP_ROTATE_S := 4.0 # a tip stays up a few seconds, then rotates

## Loading tip by index, wrapping around (the loading screen rotates
## through them; tests read this instead of the screen itself).
static func loading_tip(index: int) -> String:
	if LOADING_TIPS.is_empty():
		return ""
	return LOADING_TIPS[posmod(index, LOADING_TIPS.size())]

## Vertical deep-red gradient texture (top -> bottom), shared by the
## screen background helper and the tests (which read the colours back).
static func deep_red_gradient_texture() -> GradientTexture2D:
	var grad := Gradient.new()
	grad.set_color(0, DEEP_RED_TOP)
	grad.set_color(1, DEEP_RED_BOTTOM)
	var tex := GradientTexture2D.new()
	tex.width = 2
	tex.height = 256
	tex.fill_from = Vector2(0, 0)
	tex.fill_to = Vector2(0, 1)
	tex.gradient = grad
	return tex

## Deep-red gradient screen background: a full-rect TextureRect that
## paints the vertical deep-red gradient behind a screen (VS screen,
## result/pause popups' parent screens). Mouse-transparent, so it never
## eats taps meant for the controls above it.
static func red_gradient_background() -> TextureRect:
	var bg := TextureRect.new()
	bg.texture = deep_red_gradient_texture()
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	full_rect(bg)
	return bg

## Gold title: big Baloo 2 Bold in GOLD_LIGHT with a dark outline, so
## it reads on the deep-red gradient (the reference's gold "VS" and
## menu titles, in our own font + colours).
static func gold_title(text: String, font_size: int = 40) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", preload("res://art/royal/Cinzel-Bold.ttf"))
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", GOLD_LIGHT)
	# 3D royal Cinzel (user Dec 15 16:25): shadow + outline depth.
	l.add_theme_color_override("font_shadow_color", Color(0.05, 0.01, 0.02, 0.8))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.add_theme_color_override("font_outline_color", Color(0.10, 0.02, 0.03, 0.85))
	l.add_theme_constant_override("outline_size", 3)
	l.add_theme_color_override("font_outline_color", GOLD_OUTLINE_DARK)
	l.add_theme_constant_override("outline_size", maxi(4, font_size / 8))
	l.add_theme_color_override("font_shadow_color", Color(0.05, 0.01, 0.02, 0.85))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 3)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l
## NEON ROYAL panels (2026-12-03): dark navy glass #141D32 with a
## metallic gold border — the whole game interior is dark glass now;
## white text stays readable on it.
const PANEL := Color(0.23, 0.05, 0.09, 0.97) # Dec 16: royal burgundy panel (was navy)
const PANEL_BORDER := Color(1.0, 0.788, 0.290, 0.55) # NEON gold #FFC94A
const TEXT := Color(0.96, 0.95, 0.92)
const MUTED := Color(0.80, 0.86, 0.84)
const DARK_TEXT := Color(0.10, 0.08, 0.05)
const RED := Color(0.80, 0.15, 0.18)

## Chunky-3D tile colour pairs (Nana's LingoLand recipe, 2026-11-23 —
## theme.css .game-tiles, two-tone diagonal gradient light -> dark).
## The lip is a darker shade of the dark colour (ThreeDButton.lip_for),
## except BLUE, whose lip is Nana's exact #1558AC.
const TILE_ALPHABET := {"top": Color(0.78, 0.16, 0.20), "bottom": Color(0.45, 0.05, 0.10)} # Dec 16: royal red (was purple)
const TILE_PHONICS := {"top": Color(0.494, 0.827, 0.129), "bottom": Color(0.275, 0.639, 0.008)} # #7ED321 -> #46A302
const TILE_SPELLING := {"top": Color(0.098, 0.760, 0.941), "bottom": Color(0.118, 0.435, 0.851)} # #19C2F0 -> #1E6FD9
const TILE_QUIZ := {"top": Color(1.0, 0.717, 0.012), "bottom": Color(1.0, 0.482, 0.329)} # #FFB703 -> #FF7B54
const TILE_BALLOON := {"top": Color(1.0, 0.419, 0.419), "bottom": Color(1.0, 0.180, 0.619)} # #FF6B6B -> #FF2E9E
const TILE_BLUE := {"top": Color(0.137, 0.608, 1.0), "bottom": Color(0.027, 0.224, 0.659), "lip": Color(0.016, 0.122, 0.396)} # NEON #239BFF -> #0739A8, lip #041F65 (was #1558AC — pin updated in test_runner, neon theme 2026-12-03)
const TILE_GOLD := {"top": Color(1.0, 0.878, 0.541), "bottom": Color(0.780, 0.478, 0.082), "lip": Color(0.455, 0.251, 0.043)} # NEON #FFE08A -> #C77A15, lip #74400B
## NEON ROYAL tiles (2026-12-03, user-confirmed — supersedes the v4
## deepening and the v10.4 vivid lift): DISC POOL blue, Carrom
## emerald, Freestyle PURPLE, Friends blue, 2v2 RUBY RED, WORLD TOUR
## black+gold, second row dark graphite glass. The BLUE lip is now
## the neon #041F65 (the old #1558AC pin is updated in test_runner).
const TILE_RED := {"top": Color(1.0, 0.329, 0.486), "bottom": Color(0.659, 0.055, 0.216), "lip": Color(0.396, 0.031, 0.125)} # NEON ruby #FF547C -> #A80E37, lip #650820
const TILE_GREEN := {"top": Color(0.086, 0.902, 0.627), "bottom": Color(0.0, 0.451, 0.302), "lip": Color(0.0, 0.263, 0.184)} # NEON emerald #16E6A0 -> #00734D, lip #00432F
const TILE_CREAM := {"top": Color(1.0, 0.96, 0.86), "bottom": Color(0.94, 0.85, 0.63), "lip": Color(0.79, 0.66, 0.42)} # #FFF5DB -> #F0D9A1
const TILE_PURPLE := {"top": Color(0.62, 0.10, 0.16), "bottom": Color(0.35, 0.04, 0.09), "lip": Color(0.20, 0.02, 0.05)} # Dec 16 (user): no purple tiles — royal red (name kept for call sites)
## NEON: TILE_TEAL is now the FRIENDS blue (the name is kept for the
## call sites/tests): #398BFF -> #145EEB, lip #06266D. 2v2 moved to
## TILE_RED (ruby). TILE_ORANGE is the old WORLD TOUR orange — unused
## in the neon theme (WORLD TOUR is dark glass + gold text now).
const TILE_TEAL := {"top": Color(0.224, 0.545, 1.0), "bottom": Color(0.078, 0.369, 0.918), "lip": Color(0.024, 0.149, 0.427)} # NEON friends blue #398BFF -> #145EEB, lip #06266D
const TILE_ORANGE := {"top": Color(1.0, 0.46, 0.10), "bottom": Color(0.88, 0.22, 0.04), "lip": Color(0.58, 0.12, 0.02)} # vivid orange #FF751A -> #E0380A (unused in neon)
## NEON: TILE_WOOD is now dark graphite glass (the name is kept for
## the call sites/tests): the info tiles, the chest button and the
## SAME 2 PLAYER / NEARBY row are dark glass with cyan/gold accents,
## like the reference's SAME/NEARBY buttons.
const TILE_WOOD := {"top": Color(0.106, 0.153, 0.259), "bottom": Color(0.043, 0.078, 0.157), "lip": Color(0.012, 0.024, 0.063)} # NEON dark glass #1B2742 -> #0B1428, lip #030610

static func panel_style(bg: Color = PANEL, border: Color = PANEL_BORDER, radius: int = 16, border_w: int = 2) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w)
	s.set_corner_radius_all(radius)
	# Dec 16 polish: soft drop shadow under every code-drawn panel
	# (popup windows, cards) — one extra stylebox quad, no texture.
	s.shadow_color = Color(0, 0, 0, 0.45)
	s.shadow_size = 8
	s.shadow_offset = Vector2(0, 5)
	s.content_margin_left = 16
	s.content_margin_right = 16
	s.content_margin_top = 10
	s.content_margin_bottom = 10
	return s

## Primary action button — chunky 3D gold (v10, Nana's recipe).
## Gold keeps DARK text: white on bright gold reads badly, and dark
## text on gold is the established Carrom look. Returns a ThreeDButton
## (still a Button — .text / .pressed / .disabled all work as before).
static func gold_button(text: String, font_size: int = 30) -> Button:
	# Dec 15: his gold price-button element, dark Cinzel text.
	return RoyalUi.button(text, font_size, RoyalUi.GREEN)

## Secondary button — chunky 3D round blue (v10, Nana's exact recipe:
## #38B6FF -> #1E6FD9, 5 px lip #1558AC), white label.
static func dark_button(text: String, font_size: int = 26) -> Button:
	# Dec 15: his red banner-button element, gold Cinzel text
	# (never the old blue button).
	return RoyalUi.button(text, font_size, RoyalUi.DEEP_RED)

## A chunky 3D TILE (v10, Nana's .game-tiles): big rounded corners
## (24 px, not a pill), white label, gradient `pair` = {"top", "bottom"}
## (one of the TILE_* constants; the lip is a darker shade of "bottom").
## Use for the big mode tiles and the win-screen offers.
static func tile_button(text: String, font_size: int, pair: Dictionary) -> Button:
	var b := ThreeDButton.new()
	b.text = text
	b.add_theme_font_size_override("font_size", font_size)
	var lip: Color = pair.get("lip", ThreeDButton.lip_for(pair["bottom"]))
	b.set_colors(pair["top"], pair["bottom"], lip, Color.WHITE)
	b.pill = false
	b.corner_radius = 24.0
	return b

## Big red pill — the PLAY button (reference home screen).
static func red_button(text: String, font_size: int = 30) -> Button:
	var b := ThreeDButton.new()
	b.text = text
	b.add_theme_font_size_override("font_size", font_size)
	b.set_colors(TILE_RED["top"], TILE_RED["bottom"], TILE_RED["lip"], Color.WHITE)
	b.pill = true
	return b

## Big green pill — REGISTER & PLAY (reference welcome screen).
static func green_button(text: String, font_size: int = 30) -> Button:
	var b := ThreeDButton.new()
	b.text = text
	b.add_theme_font_size_override("font_size", font_size)
	b.set_colors(TILE_GREEN["top"], TILE_GREEN["bottom"], TILE_GREEN["lip"], Color.WHITE)
	b.pill = true
	return b

## Premium royal green button (Dec 19, user screenshot 6572: the
## stake screen's flat green pill looked cheap beside everything
## else). Remade to WATCH AD quality: his ornate emerald plate
## (gold frame, diamond studs, scroll crest — the green twin of
## his gold price button) with ONE sharp Cinzel label centred in
## the plate, gold-light with carved outline + drop shadow, press
## pop like every royal button. Still a plain Button — .text /
## .pressed / .disabled work as before.
static func premium_green_button(text: String, font_size: int = 30) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", preload("res://art/royal/Cinzel-Bold.ttf"))
	b.add_theme_font_size_override("font_size", font_size)
	var fg := Color(1.0, 0.93, 0.72)
	b.add_theme_color_override("font_color", fg)
	b.add_theme_color_override("font_hover_color", fg)
	b.add_theme_color_override("font_pressed_color", fg)
	b.add_theme_color_override("font_disabled_color", fg)
	b.add_theme_color_override("font_outline_color", Color(0.02, 0.16, 0.05, 0.95))
	b.add_theme_constant_override("outline_size", 5)
	b.add_theme_color_override("font_shadow_color", Color(0.0, 0.05, 0.01, 0.85))
	b.add_theme_constant_override("shadow_offset_x", 2)
	b.add_theme_constant_override("shadow_offset_y", 3)
	# Content margins keep the label inside the emerald plate,
	# clear of the diamond studs and the crest scrollwork.
	var sb := RoyalUi.tex_style(RoyalUi.PRICE_GREEN_TEX, 150.0, 90.0, 64.0)
	sb.content_margin_top = 26.0
	sb.content_margin_bottom = 26.0
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb)
	b.add_theme_stylebox_override("pressed", sb)
	b.add_theme_stylebox_override("disabled", sb)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.resized.connect(func() -> void: b.pivot_offset = b.size * 0.5)
	b.button_down.connect(func() -> void:
		b.pivot_offset = b.size * 0.5
		b.create_tween().tween_property(b, "scale", Vector2(0.94, 0.94), 0.08))
	b.button_up.connect(func() -> void:
		var tw := b.create_tween()
		tw.tween_property(b, "scale", Vector2(1.04, 1.04), 0.09)
		tw.tween_property(b, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT))
	return b

## Cream tile — dark text on cream (reference menu tiles: SOLO,
## ONLINE, SHOP, HOW TO PLAY, AIM-ASSIST, LEADERBOARD, ACHIEVEMENTS).
static func cream_tile(text: String, font_size: int = 22) -> Button:
	var b := ThreeDButton.new()
	b.text = text
	b.add_theme_font_size_override("font_size", font_size)
	b.set_colors(TILE_CREAM["top"], TILE_CREAM["bottom"], TILE_CREAM["lip"], DARK_TEXT)
	b.pill = false
	b.corner_radius = 24.0
	return b

## Purple tile — FREE COINS (reference home screen).
static func purple_tile(text: String, font_size: int = 20) -> Button:
	var b := ThreeDButton.new()
	b.text = text
	b.add_theme_font_size_override("font_size", font_size)
	b.set_colors(TILE_PURPLE["top"], TILE_PURPLE["bottom"], TILE_PURPLE["lip"], Color.WHITE)
	b.pill = false
	b.corner_radius = 24.0
	return b

static func title_label(text: String, font_size: int = 40) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", preload("res://art/royal/Cinzel-Bold.ttf"))
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", GOLD_LIGHT)
	# 3D royal Cinzel (Dec 16): carved outline + drop shadow, never plain.
	l.add_theme_color_override("font_outline_color", Color(0.14, 0.04, 0.01, 0.92))
	l.add_theme_constant_override("outline_size", clampi(font_size / 8, 3, 6))
	l.add_theme_color_override("font_shadow_color", Color(0.05, 0.01, 0.02, 0.85))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 3)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l

static func body_label(text: String, font_size: int = 22) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", TEXT)
	# 3D royal Cinzel (user Dec 15 16:25): shadow + outline depth.
	l.add_theme_color_override("font_shadow_color", Color(0.05, 0.01, 0.02, 0.8))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.add_theme_color_override("font_outline_color", Color(0.10, 0.02, 0.03, 0.85))
	l.add_theme_constant_override("outline_size", 3)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l

static func muted_label(text: String, font_size: int = 18) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", MUTED)
	# 3D royal Cinzel (user Dec 15 16:25): shadow + outline depth.
	l.add_theme_color_override("font_shadow_color", Color(0.05, 0.01, 0.02, 0.8))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.add_theme_color_override("font_outline_color", Color(0.10, 0.02, 0.03, 0.85))
	l.add_theme_constant_override("outline_size", 3)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# Dec 17 (user screenshot 6427): muted lines MUST wrap like
	# body_label. Without autowrap a long muted line in wide
	# Cinzel caps reports its full one-line width as its minimum
	# (668 px for the name sheet footer) and forces its popup
	# panel wider than the phone, cut off on the right.
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l

static func red_x_button() -> Button:
	var b := Button.new()
	b.text = "✕"
	b.add_theme_font_size_override("font_size", 26)
	b.add_theme_color_override("font_color", Color.WHITE)
	b.add_theme_color_override("font_outline_color", Color(0.14, 0.04, 0.01, 0.92))
	b.add_theme_constant_override("outline_size", 3)
	b.add_theme_color_override("font_shadow_color", Color(0.05, 0.01, 0.02, 0.85))
	b.add_theme_constant_override("shadow_offset_x", 1)
	b.add_theme_constant_override("shadow_offset_y", 2)
	var s := StyleBoxFlat.new()
	s.bg_color = RED
	s.set_corner_radius_all(10)
	s.content_margin_left = 12
	s.content_margin_right = 12
	s.content_margin_top = 4
	s.content_margin_bottom = 4
	b.add_theme_stylebox_override("normal", s)
	b.add_theme_stylebox_override("hover", s)
	b.add_theme_stylebox_override("pressed", s)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return b

## Small square popup window with a red X, like Shadow Assassin's How to Play.
## v8.2 viewport clamp: the v8.1 first-launch prompt passed a 560×560
## size that overflowed the 720 px viewport and cut its buttons off.
## Every popup is clamped to the viewport minus a 48 px margin on
## each axis (the caller's size is only a request).
## Dec 17 (user screenshot 6427, CHOOSE YOUR NAME cut off right):
## clamping the requested size was NOT enough — a centre-anchored
## PanelContainer still grows right/down when its CONTENT's
## minimum width exceeds the panel (one unwrapped muted line was
## 668 px wide inside a 560 panel on his 720x1640 phone). So now:
##   * the clamp uses the CANVAS size (get_visible_rect), not the
##     physical window pixels (root.size is 1080 on a hi-res phone
##     whose canvas is still 720 wide, so the old clamp never bit);
##   * the caller's box lives in a ScrollContainer (horizontal
##     scrolling disabled, no grey scrollbar) under a fixed title
##     row, so content can never widen or heighten the panel —
##     long content wraps, or scrolls vertically in the worst case;
##   * every button / non-wrapping label added into the box gets
##     clip_text + ellipsis, so a long text in a row shares the
##     row width instead of forcing the row (and panel) wider;
##   * a long title shrinks its ribbon font until it fits one line
##     inside the panel (stake picker's title overflowed by ~27 px).
## v9 theme: `dim_color` (default the current black 0.6) lets a popup
## sit on a deep-red tint instead of plain black — pass
## UiKit.DEEP_RED_DIM for result/pause/settings popups on the
## deep-red theme. The default keeps every existing popup unchanged.
static func popup_window(title: String, size: Vector2, dim_color: Color = Color(0, 0, 0, 0.6)) -> Dictionary:
	var vp := Vector2(720, 1280)
	if Engine.get_main_loop() is SceneTree:
		var vis := (Engine.get_main_loop() as SceneTree).root.get_visible_rect().size
		if vis.x > 0.0 and vis.y > 0.0:
			vp = vis
	# Dec 17 UI manager: safe-area clamp + centre. The modal
	# fits inside canvas minus notch/status/gesture insets and
	# centres in the safe area, never under the status bar.
	var insets := UiManager.safe_insets(vp,
		Vector2(DisplayServer.window_get_size()),
		Rect2(DisplayServer.get_display_safe_area()))
	size = UiManager.clamp_modal_size(size, vp, insets)
	var centre := UiManager.safe_centre(vp, insets)
	var dim := ColorRect.new()
	dim.color = dim_color
	# Dec 17 (user screenshot 6431): a popup must sit ABOVE the
	# whole screen under it. The stage carousel's cards/arrows/
	# buttons carry z 10-40, so the CHOOSE YOUR NAME sheet added
	# after it still drew BEHIND the card (half hidden, SAVE
	# unreachable, ENTER looked broken). Every popup dim is
	# z 100: above cards, HUD, back buttons (60) and toasts.
	dim.z_index = 100
	UiKit.full_rect(dim)
	var win := PanelContainer.new()
	win.name = "PopupWindow"
	win.add_theme_stylebox_override("panel", window_panel_style())
	win.custom_minimum_size = size
	# Centre explicitly: PRESET_CENTER reads the (still zero) size, so set
	# the 0.5 anchors + half-size offsets by hand.
	win.anchor_left = 0.5
	win.anchor_top = 0.5
	win.anchor_right = 0.5
	win.anchor_bottom = 0.5
	# Offsets from the canvas centre to the SAFE-area centre.
	var shift := centre - vp * 0.5
	win.offset_left = shift.x - size.x / 2.0
	win.offset_top = shift.y - size.y / 2.0
	win.offset_right = shift.x + size.x / 2.0
	win.offset_bottom = shift.y + size.y / 2.0
	win.set_meta("popup_shift", shift)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 10)
	win.add_child(outer)
	var top := HBoxContainer.new()
	# v10.1: the video's orange ribbon header carries the title
	# (the ribbon's Label still holds `title` verbatim). Inner
	# width = panel - panel margins (32) - red X (~54) - ribbon
	# tails (~40) - ribbon margins (44); shrink the font to fit.
	var title_fs := 28
	var cinzel: Font = preload("res://art/royal/Cinzel-Bold.ttf")
	while title_fs > 18 and cinzel.get_string_size(title,
			HORIZONTAL_ALIGNMENT_LEFT, -1, title_fs).x > size.x - 170.0:
		title_fs -= 1
	var rib := ribbon_header(title, title_fs)
	rib.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(rib)
	var x := red_x_button()
	top.add_child(x)
	outer.add_child(top)
	# Caller content: scroll-contained so its minimum size can
	# never push the panel off the phone (see header comment).
	var scroll := ScrollContainer.new()
	scroll.name = "PopupScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(scroll)
	var vb := VBoxContainer.new()
	vb.name = "PopupBox"
	vb.add_theme_constant_override("separation", 10)
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(vb)
	# Clip-sweep everything the caller adds, whenever they add it
	# (some callers add dim to the tree before filling the box).
	vb.child_entered_tree.connect(_popup_content_entered)
	# Height grows to fit the content (capped at the canvas):
	# several callers request less height than their buttons need
	# (link sheet, out-of-coins, not-enough-coins) and relied on
	# the old panel growing down — scroll-hiding their buttons
	# would be a regression, so fit first, scroll only past cap.
	win.set_meta("popup_requested", size)
	win.set_meta("popup_vp", vp)
	win.set_meta("popup_insets", insets)
	vb.child_entered_tree.connect(
		func(_n: Node) -> void: _popup_fit_height.call_deferred(win, top, vb))
	vb.minimum_size_changed.connect(
		func() -> void: _popup_fit_height.call_deferred(win, top, vb))
	dim.tree_entered.connect(
		func() -> void: _popup_fit_height.call_deferred(win, top, vb))
	dim.add_child(win)
	# Dec 16 polish: modal fades in smoothly (modulate only).
	PolishFx.fade_in(dim)
	# Dec 17 UI manager: modal entrance tweens scale + modulate
	# only (never size — no relayout per frame), pivot centred.
	var enter := func() -> void:
		if not is_instance_valid(win):
			return
		win.pivot_offset = win.size * 0.5
		win.scale = Vector2(0.92, 0.92)
		var tw := win.create_tween().bind_node(win)
		tw.tween_property(win, "scale", Vector2.ONE, 0.26) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if dim.is_inside_tree():
		enter.call()
	else:
		dim.tree_entered.connect(enter, CONNECT_ONE_SHOT)
	return {"dim": dim, "win": win, "box": vb, "close": x}

## Dec 17 popup-width guard: a button or non-wrapping label inside
## a popup must never force its row/panel wider than the phone.
## clip_text collapses its minimum width; the text ellipsises
## inside whatever width the layout gives it instead of pushing
## the panel off-screen. Wrapping labels keep wrapping. Applied
## to every node entering a popup box, recursively (children
## enter after their parent, so connecting here catches them).
static func _popup_content_entered(node: Node) -> void:
	if node is Button:
		var b := node as Button
		b.clip_text = true
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	elif node is Label:
		var l := node as Label
		if l.autowrap_mode == TextServer.AUTOWRAP_OFF:
			l.clip_text = true
			l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if not node.child_entered_tree.is_connected(_popup_content_entered):
		node.child_entered_tree.connect(_popup_content_entered)

## Dec 18 graphics quality: modal exit animation. Closing was an
## instant queue_free; now the window shrinks 1 -> 0.94 while the
## dim fades, 0.14 s, then frees. Input passes through from the
## first frame (dim + window IGNORE) so the caller's next action
## (open screen / emit) is never blocked by the fading popup, and
## double-close is guarded by meta. Safe on a dim that never
## entered the tree (plain queue_free). Tween scale/modulate only.
static func close_popup(dim: Control) -> void:
	if dim == null or not is_instance_valid(dim):
		return
	if dim.has_meta("popup_closing"):
		return
	dim.set_meta("popup_closing", true)
	if not dim.is_inside_tree():
		dim.queue_free()
		return
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var win := dim.get_node_or_null("PopupWindow") as Control
	if win != null:
		win.mouse_filter = Control.MOUSE_FILTER_IGNORE
		win.pivot_offset = win.size * 0.5
	var tw := dim.create_tween().bind_node(dim)
	tw.set_parallel(true)
	tw.tween_property(dim, "modulate:a", 0.0, 0.14) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if win != null:
		tw.tween_property(win, "scale", Vector2(0.94, 0.94), 0.14) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.set_parallel(false)
	tw.tween_callback(dim.queue_free)

## Grow (never shrink below the requested size) a popup panel's
## height to fit its content, capped at canvas height - 48; past
## the cap the inner ScrollContainer takes over. Width is never
## touched — content wraps/clips inside it (Dec 17, 6427).
static func _popup_fit_height(win: PanelContainer, top: Control,
		vb: VBoxContainer) -> void:
	if not is_instance_valid(win) or not win.is_inside_tree():
		return
	var requested: Vector2 = win.get_meta("popup_requested")
	var vp: Vector2 = win.get_meta("popup_vp")
	var insets: Vector4 = win.get_meta("popup_insets",
		Vector4(0, UiManager.MIN_SAFE_TOP, 0, 0))
	var shift: Vector2 = win.get_meta("popup_shift", Vector2.ZERO)
	# Panel margins 10+10, outer separation 10.
	var needed := top.get_combined_minimum_size().y \
		+ vb.get_combined_minimum_size().y + 30.0
	var cap := vp.y - insets.y - insets.w - 48.0
	var h := clampf(maxf(requested.y, needed), 0.0, cap)
	if absf(h - win.size.y) > 1.0:
		win.offset_top = shift.y - h / 2.0
		win.offset_bottom = shift.y + h / 2.0
		win.custom_minimum_size = Vector2(requested.x, h)

## 2-or-4 player choice (2026-11-27, user request): after tapping an
## online player, the player FIRST chooses 2 or 4 players — the match is
## only set once the choice is confirmed. Tapping INVITE must never send
## a 2p invite straight away. Returns the popup_window dict plus "btn2"
## (2 PLAYERS — 1 VS 1) and "btn4" (4 PLAYERS — DOUBLES); the caller
## adds pop["dim"] to its own screen and wires the buttons + close.
static func choose_player_count(display_name: String) -> Dictionary:
	var pop: Dictionary = popup_window("HOW MANY PLAYERS?", Vector2(560, 400))
	var box: VBoxContainer = pop["box"]
	box.add_child(body_label("Invite %s — how many people play? The match is set only after you choose." % display_name, 20))
	var b2 := gold_button("2 PLAYERS — 1 VS 1", 24)
	b2.custom_minimum_size = Vector2(0, 72)
	box.add_child(b2)
	pop["btn2"] = b2
	var b4 := dark_button("4 PLAYERS — DOUBLES", 24)
	b4.custom_minimum_size = Vector2(0, 72)
	box.add_child(b4)
	pop["btn4"] = b4
	box.add_child(body_label("4 players: pick 2 more friends after this — you are the fourth player.", 16))
	return pop

## Stake picker popup (v5, virtual-coin staking; v10.1 look):
## before an online match the player ENTERS a stake — Dec 19 (user,
## screenshot 6572) an amount is REQUIRED: the field starts empty,
## and empty / 0 / invalid / above-balance cannot enter (a clear
## prompt says enter an amount), while a valid amount goes straight
## in with exactly that stake. The old pre-filled "0" walked into a
## free game with nothing entered, and a typed amount could bounce
## (commas, keyboard Enter doing nothing). Confirm validates with
## Stakes.parse_entry_stake and calls on_confirm(stake) only on
## success (the popup is freed here); errors show in the popup
## itself. Quick amounts exist so the flow is one tap on a phone
## (and testable). `title` overrides the popup title. This ONE
## picker is every stake entry in the game (2P / 4P / SAME LEVEL /
## Disc Pool / invite send / group invite / LAN host+join), so the
## rule holds in every mode.
##
## Look (deep-red + gold royal family): the ribbon header names the
## window, a big gold amount display shows the stake as it is
## typed/tapped, a pot preview shows what the winner takes
## (2x the stake — both players stake the same, equal-stake rule),
## quick amounts are chunky gold tiles, and FIND OPPONENT is the
## premium royal emerald plate (Dec 19, was a flat green pill).
## Returns {dim, box, close, stake_edit, error_label, confirm,
## stake_amount_display, pot_preview}.
static func stake_picker(balance: int, on_confirm: Callable, note: String = "", title: String = "ONLINE — CHOOSE YOUR STAKE") -> Dictionary:
	var pop: Dictionary = popup_window(title, Vector2(580, 700))
	var box: VBoxContainer = pop["box"]
	var intro := note if note != "" else "Real players worldwide. High stakes (◉ 1,000+) match big-level players (Lv20+) with a paid disc, both sides; smaller stakes match within ±2 levels. Enter your stake — any amount up to your balance. Winner takes the pot (both stakes)."
	box.add_child(body_label(intro, 20))
	var bal := body_label("Your coins: ◉ %d" % balance, 22)
	box.add_child(bal)
	# Big gold amount display — the stake, live as it is typed.
	# Empty until the player enters an amount (no silent 0).
	var amount := amount_display("◉ —", 48)
	amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(amount)
	# Pot preview — what the winner takes (both stakes, equal rule).
	var pot_preview := body_label("Enter an amount to play — your opponent puts in exactly the same.", 20)
	pot_preview.name = "StakePotPreview"
	pot_preview.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pot_preview.add_theme_color_override("font_color", GOLD_LIGHT)
	box.add_child(pot_preview)
	var edit := LineEdit.new()
	edit.name = "StakeEdit"
	edit.text = ""
	edit.placeholder_text = "Enter your stake"
	# Number pad on the phone — a stake is digits, and the pad's
	# Enter submits (text_submitted below), so a typed amount
	# always goes in.
	edit.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	edit.add_theme_font_size_override("font_size", 26)
	edit.custom_minimum_size = Vector2(0, 60)
	var edit_sb := StyleBoxFlat.new()
	edit_sb.bg_color = WINDOW_BG_DEEP
	edit_sb.border_color = GOLD
	edit_sb.set_border_width_all(2)
	edit_sb.set_corner_radius_all(12)
	edit_sb.content_margin_left = 14
	edit_sb.content_margin_right = 14
	edit.add_theme_stylebox_override("normal", edit_sb)
	edit.add_theme_stylebox_override("focus", edit_sb)
	box.add_child(edit)
	var update_amount := func() -> void:
		var parsed := Stakes.parse_entry_stake(edit.text, balance)
		if bool(parsed["ok"]):
			var stake := int(parsed["stake"])
			amount.text = "◉ %d" % stake
			pot_preview.text = "Winner takes ◉ %d — both players stake the same." % (stake * 2)
		elif edit.text.strip_edges() == "":
			amount.text = "◉ —"
			pot_preview.text = "Enter an amount to play — your opponent puts in exactly the same."
		else:
			amount.text = "◉ ?"
			pot_preview.text = String(parsed["error"])
	edit.text_changed.connect(func(_new_text: String) -> void: update_amount.call())
	var quick := HBoxContainer.new()
	quick.add_theme_constant_override("separation", 8)
	box.add_child(quick)
	for amount_text in ["1000", "5000", "10000", "50000", "ALL IN"]:
		var q: Button = gold_button(amount_text, 20)
		q.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		# Dec 17 popup-width: five tiles share the box width
		# equally now, so slim the ornate button's content
		# margins or "ALL IN" ellipsises inside its tile.
		var qsb := q.get_theme_stylebox("normal")
		qsb.content_margin_left = 6
		qsb.content_margin_right = 6
		var val: String = amount_text
		q.pressed.connect(func() -> void:
			edit.text = str(balance) if val == "ALL IN" else val
			update_amount.call())
		quick.add_child(q)
	var err := Label.new()
	err.name = "StakeError"
	err.add_theme_font_size_override("font_size", 18)
	err.add_theme_color_override("font_color", RED)
	err.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(err)
	# Typing again clears the last refusal — a stale red prompt
	# must never sit under a now-valid amount.
	edit.text_changed.connect(func(_t: String) -> void: err.text = "")
	if balance <= 0:
		box.add_child(UiKit.body_label("Out of coins — watch an ad to earn coins to stake, or play vs Bot free.", 17))
	else:
		box.add_child(muted_label("An amount is required — opponent stakes the same.", 17))
	var confirm := premium_green_button("FIND OPPONENT", 30)
	confirm.name = "StakeConfirm"
	confirm.custom_minimum_size = Vector2(0, 100)
	box.add_child(confirm)
	# ONE confirm path for the button and the keyboard Enter key:
	# no amount / 0 / invalid / above balance stays here with the
	# prompt; a valid amount closes and proceeds with that stake.
	var try_confirm := func() -> void:
		var parsed := Stakes.parse_entry_stake(edit.text, balance)
		if not bool(parsed["ok"]):
			err.text = String(parsed["error"])
			return
		err.text = ""
		UiKit.close_popup(pop["dim"])
		on_confirm.call(int(parsed["stake"]))
	confirm.pressed.connect(func() -> void: try_confirm.call())
	edit.text_submitted.connect(func(_t: String) -> void: try_confirm.call())
	pop["close"].pressed.connect(func() -> void: UiKit.close_popup(pop["dim"]))
	return {"dim": pop["dim"], "box": box, "close": pop["close"],
		"stake_edit": edit, "error_label": err, "confirm": confirm,
		"stake_amount_display": amount, "pot_preview": pot_preview}
