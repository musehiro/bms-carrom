class_name ProfileScreen
extends Control

## Profile screen — rebuilt Dec 15 from the user's OWN supplied
## design (sample 6259_7_yrxe.jpg + his page code
## Royal_Carrom_Profile_UI_13_md1f.html + his separate elements:
## ornate frame 6260, gold/maroon pill buttons + plaque 6261,
## edit/none/coin/gem icons 6264, XP star + stat segments 6262).
## Layout, letters and numbers follow his sample/HTML exactly;
## every value is wired to real Save / ShopData / EquipmentData
## state (the sample numbers are design data only).
##
## PROFILE banner on his maroon pill, avatar in his gold frame,
## name / ID / RANK, royal ruby-and-gold XP bar (Dec 19 premium
## pass: the plain blue bar and squashed plain star he called
## out are gone — animated shimmer fill, diamond leading edge,
## XP text centred inside the bar, big faceted gold star
## medallion with ruby gems + enamel centre for the level,
## velvet/gold card plates, his pill plates on the short rows,
## lossless+mipmapped art so text/patterns stay sharp), working
## INFO / AVATARS / FRAMES tabs (Dec 17: avatar = one of his 80
## cartoon icons — 20 cute free for anyone, 60 epic unlocking
## ONE per 10 levels to Lv600 — or the kept Google/uploaded
## photo; choice stored in Save, frame tint in profile_ui.cfg),
## NO CLUB, striker + board cards with his edit buttons and
## FORCE / AIM / TIME segmented bars, EQUIPMENT SET, MEDALS,
## ALBUM TOKENS, TOTAL WINNINGS, BALANCE coin/gem, career stats.
## His back button (6038_13_njly.png) top-left, Cinzel, every
## element animates in separately, click/back/scroll sounds via
## the global Sfx hook, safe area below the status bar, tab
## content scrolls INSIDE the ornate frame, nothing cut at
## 720x1640 or 720x1280.
##
## Honest empty states: no medals, no album tokens, no clubs and
## no world/country ranking exist yet, so those read plainly
## ("NO MEDALS YET", "—"). The edit pencil renames for real via
## the claim RPC (rename_supported); striker/board pencils open
## Equipment (Main wires the signals). Pure UI: emits signals.

signal closed
signal rename_name_requested
signal open_strikers_requested
signal open_boards_requested

const TEX_BACK := preload("res://art/profile_user/back_btn.png")
const TEX_TAB_GOLD := preload("res://art/profile_user/tab_gold.png")
const TEX_TAB_MAROON := preload("res://art/profile_user/tab_maroon.png")
const TEX_PLAQUE := preload("res://art/profile_user/plaque_gold.png")
const TEX_EDIT := preload("res://art/profile_user/icon_edit.png")
const TEX_NONE := preload("res://art/profile_user/icon_none.png")
const TEX_COIN := preload("res://art/profile_user/icon_coin.png")
const TEX_GEM := preload("res://art/profile_user/icon_gem.png")
const TEX_STAR := preload("res://art/profile_user/xp_star_royal.png")
const TEX_CARD := preload("res://art/profile_user/card_velvet.png")
const TEX_SEG_ON := preload("res://art/profile_user/seg_green.png")
const TEX_SEG_OFF := preload("res://art/profile_user/seg_empty.png")
const TEX_AVATAR_FRAME := preload("res://art/profile_user/avatar_frame.png")
const TEX_VELVET := preload("res://art/profile_user/velvet.png")
const TEX_CORNER_TL := preload("res://art/profile_user/frame_corner_tl.png")
const TEX_CORNER_TR := preload("res://art/profile_user/frame_corner_tr.png")
const TEX_CORNER_BL := preload("res://art/profile_user/frame_corner_bl.png")
const TEX_CORNER_BR := preload("res://art/profile_user/frame_corner_br.png")
const TEX_EDGE_T := preload("res://art/profile_user/frame_edge_top.png")
const TEX_EDGE_B := preload("res://art/profile_user/frame_edge_bottom.png")
const TEX_EDGE_L := preload("res://art/profile_user/frame_edge_left.png")
const TEX_EDGE_R := preload("res://art/profile_user/frame_edge_right.png")
## His supplied window elements, composed for nine-patch use:
## window_frame = the 6260 ornate gold frame (corners + rails +
## maroon velvet), window_pill = the 6261 maroon pill plate.
## EVERY section sits inside one of these windows with its text
## centred on top — no plain/floating boxes (user, Dec 15 16:24).
const TEX_WINDOW := preload("res://art/profile_user/window_frame.png")
const TEX_PILL := preload("res://art/profile_user/window_pill.png")

const CREAM := Color(0.98, 0.93, 0.82)
const GOLD_TXT := Color(1.0, 0.90, 0.58)
const GOLD_DIM := Color(0.90, 0.76, 0.45)
const DARK_TXT := Color(0.16, 0.04, 0.02)
const CFG_PATH := "user://profile_ui.cfg"

const FRAMES := [
	["ruby", "RUBY SOVEREIGN", Color(1, 1, 1)],
	["emerald", "EMERALD DUKE", Color(0.72, 1.18, 0.82)],
	["sapphire", "SAPPHIRE ASTRAL", Color(0.70, 0.88, 1.30)],
	["imperial", "IMPERIAL GOLD", Color(1.28, 1.06, 0.68)],
]

## The claim RPC supports renaming (claim_display_name UPDATEs the
## caller's own profile row), so the pencil really renames. If
## that ever stops being true, flip to false: the pencil then
## opens a read-only name/ID view — never a dead button.
static func rename_supported() -> bool:
	return true

## Stable display number for "ID: <name>_<number>": first 5 digits
## of the account id, else a 5-digit hash of it. Pure.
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

## Best win streak: stored best when present, else at least the
## current streak (a best below current is impossible).
static func best_win_streak_display() -> int:
	var stored = Save.get("best_win_streak")
	var best := int(stored) if stored != null else 0
	return maxi(best, Save.win_streak)

## Total match winnings: the stored field when present, else 0.
static func total_winnings_display() -> int:
	var v = Save.get("total_match_winnings")
	return int(v) if v != null else 0

## Small code-drawn gold emblems for the AVATARS tab + the dashed
## NO CLUB ring (our own shapes, matching his HTML emblem list).
class Emblem:
	extends Control
	var kind := "crown"
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.5
		var gold := Color(0.96, 0.80, 0.38)
		var deep := Color(0.62, 0.42, 0.10)
		match kind:
			"ring":
				for i in range(14):
					var a0 := TAU * float(i) / 14.0
					draw_arc(c, r * 0.82, a0, a0 + TAU / 28.0, 8,
						Color(0.85, 0.68, 0.32, 0.9), 3.5)
			"crown":
				var p := PackedVector2Array([
					c + Vector2(-0.72, 0.42) * r, c + Vector2(-0.58, -0.38) * r,
					c + Vector2(-0.20, 0.02) * r, c + Vector2(0, -0.62) * r,
					c + Vector2(0.20, 0.02) * r, c + Vector2(0.58, -0.38) * r,
					c + Vector2(0.72, 0.42) * r])
				draw_colored_polygon(p, gold)
				draw_rect(Rect2(c + Vector2(-0.72, 0.48) * r,
					Vector2(1.44, 0.20) * r), deep)
				draw_circle(c + Vector2(0, 0.18) * r, r * 0.13,
					Color(0.85, 0.12, 0.22))
			"sun":
				for i in range(8):
					var d := Vector2.RIGHT.rotated(TAU * float(i) / 8.0)
					draw_line(c + d * r * 0.52, c + d * r * 0.88, gold, 5.0)
				draw_circle(c, r * 0.46, gold)
				draw_circle(c, r * 0.30, Color(1.0, 0.88, 0.50))
			"helm":
				var p2 := PackedVector2Array([
					c + Vector2(-0.55, -0.55) * r, c + Vector2(0.55, -0.55) * r,
					c + Vector2(0.55, 0.10) * r, c + Vector2(0, 0.78) * r,
					c + Vector2(-0.55, 0.10) * r])
				draw_colored_polygon(p2, gold)
				draw_line(c + Vector2(-0.38, -0.12) * r,
					c + Vector2(0.38, -0.12) * r, Color(0.30, 0.05, 0.08), 6.0)
				draw_line(c + Vector2(0, -0.12) * r,
					c + Vector2(0, 0.45) * r, Color(0.30, 0.05, 0.08), 6.0)
			"dragon", "phoenix":
				var p3 := PackedVector2Array([
					c + Vector2(0, -0.85) * r, c + Vector2(0.30, -0.25) * r,
					c + Vector2(0.78, -0.42) * r, c + Vector2(0.52, 0.18) * r,
					c + Vector2(0.72, 0.62) * r, c + Vector2(0.18, 0.42) * r,
					c + Vector2(0, 0.85) * r, c + Vector2(-0.18, 0.42) * r,
					c + Vector2(-0.72, 0.62) * r, c + Vector2(-0.52, 0.18) * r,
					c + Vector2(-0.78, -0.42) * r, c + Vector2(-0.30, -0.25) * r])
				draw_colored_polygon(p3, gold if kind == "dragon"
					else Color(0.92, 0.45, 0.18))
				draw_circle(c, r * 0.16, Color(0.85, 0.12, 0.22))

## Twinkling 4-point sparkle (animated, sits on coin/gem/star).
class Sparkle:
	extends Control
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.5
		var pts := PackedVector2Array()
		for i in range(8):
			var a := TAU * float(i) / 8.0
			var rad := r if i % 2 == 0 else r * 0.22
			pts.append(c + Vector2(cos(a), sin(a)) * rad)
		draw_colored_polygon(pts, Color(1.0, 0.92, 0.60, 0.95))
		draw_circle(c, r * 0.16, Color(1, 1, 1, 0.95))

## Royal XP bar (Dec 19 premium pass, user screenshot 6571:
## the plain BLUE bar is gone). Deep burgundy track in a double
## gold rim, ruby-to-gold gradient fill with segment ticks, a
## glowing diamond on the leading edge, a shimmer sweep and a
## fill-in animation on show — level-up feel, same royal
## red/gold as his WATCH AD button. XP text centred INSIDE.
class GlossBar:
	extends Control
	var frac := 0.0
	var label_text := ""
	var _shown := 0.0
	var _t := 0.0
	var _accum := 0.0
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _ready() -> void:
		_shown = 0.0
		var tw := create_tween()
		tw.tween_method(_set_shown, 0.0, clampf(frac, 0.0, 1.0), 0.85) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	func _set_shown(v: float) -> void:
		_shown = v
		queue_redraw()
	func _process(delta: float) -> void:
		_t += delta
		_accum += delta
		if _accum >= QualityManager.anim_step(): # tier-stepped shimmer
			_accum = 0.0
			queue_redraw()
	func _rounded(rect: Rect2, col: Color, radius: int) -> void:
		var sb := StyleBoxFlat.new()
		sb.bg_color = col
		sb.set_corner_radius_all(radius)
		sb.anti_aliasing = true
		draw_style_box(sb, rect)
	func _draw() -> void:
		var h := size.y
		var r := int(h * 0.5)
		# soft shadow + outer bright gold rim + bronze inner rim
		_rounded(Rect2(Vector2(0, 3), size), Color(0, 0, 0, 0.55), r)
		_rounded(Rect2(Vector2.ZERO, size), Color(0.98, 0.80, 0.38), r)
		_rounded(Rect2(Vector2(2, 2), size - Vector2(4, 4)),
			Color(0.55, 0.36, 0.10), maxi(2, r - 2))
		# burgundy velvet track, darker at the bottom
		var track := Rect2(Vector2(4, 4), size - Vector2(8, 8))
		_rounded(track, Color(0.16, 0.02, 0.05), maxi(2, r - 4))
		for i in range(5):
			var tt := float(i) / 5.0
			draw_line(Vector2(h * 0.5, track.position.y + 2.0
					+ track.size.y * tt),
				Vector2(size.x - h * 0.5, track.position.y + 2.0
					+ track.size.y * tt),
				Color(0.30, 0.04, 0.08, 0.35 * (1.0 - tt)),
				track.size.y / 5.0)
		var fw := track.size.x * clampf(_shown, 0.0, 1.0)
		if fw > 6.0:
			var fill := Rect2(track.position, Vector2(fw, track.size.y))
			# ruby fill: crimson body, gold-hot top, deep base
			_rounded(fill, Color(0.72, 0.08, 0.14), maxi(2, r - 4))
			var stops := [Color(1.0, 0.80, 0.36), Color(0.97, 0.45, 0.18),
				Color(0.86, 0.13, 0.17), Color(0.48, 0.04, 0.09)]
			for i in range(12):
				var tt := float(i) / 11.0
				var seg := mini(2, int(tt * 3.0))
				var col: Color = stops[seg].lerp(stops[seg + 1],
					tt * 3.0 - float(seg))
				var y := fill.position.y + fill.size.y * (float(i) + 0.5) / 12.0
				draw_line(Vector2(fill.position.x + h * 0.34, y),
					Vector2(fill.position.x + fw - h * 0.30, y),
					col, fill.size.y / 12.0 + 1.0)
			# segment ticks every tenth, like a royal gauge
			for i in range(1, 10):
				var tx := track.position.x + track.size.x * float(i) / 10.0
				if tx < fill.position.x + fw - 3.0:
					draw_line(Vector2(tx, fill.position.y + 3.0),
						Vector2(tx, fill.position.y + fill.size.y - 3.0),
						Color(0.30, 0.02, 0.05, 0.55), 2.0)
			# shimmer sweep travelling along the fill
			var sweep := fmod(_t * 0.42, 1.6) - 0.3
			var sx := fill.position.x + fw * sweep
			if sweep >= 0.0 and sweep <= 1.0:
				var sw := 26.0
				var x0 := fill.position.x + 3.0
				var x1 := fill.position.x + fw - 3.0
				var pts := PackedVector2Array([
					Vector2(clampf(sx - sw, x0, x1), fill.position.y + fill.size.y - 2.0),
					Vector2(clampf(sx, x0, x1), fill.position.y + 2.0),
					Vector2(clampf(sx + sw * 0.55, x0, x1), fill.position.y + 2.0),
					Vector2(clampf(sx - sw * 0.45, x0, x1), fill.position.y + fill.size.y - 2.0)])
				draw_colored_polygon(pts, Color(1.0, 0.94, 0.72, 0.30))
			# glowing diamond on the leading edge
			var edge := Vector2(fill.position.x + fw, size.y * 0.5)
			var pulse := 0.75 + 0.25 * sin(_t * 3.2)
			draw_circle(edge, h * 0.34, Color(1.0, 0.72, 0.28, 0.30 * pulse))
			var dr := h * 0.30
			draw_colored_polygon(PackedVector2Array([
				edge + Vector2(0, -dr), edge + Vector2(dr * 0.72, 0),
				edge + Vector2(0, dr), edge + Vector2(-dr * 0.72, 0)]),
				Color(1.0, 0.84, 0.40))
			draw_colored_polygon(PackedVector2Array([
				edge + Vector2(0, -dr * 0.55), edge + Vector2(dr * 0.40, 0),
				edge + Vector2(0, dr * 0.55), edge + Vector2(-dr * 0.40, 0)]),
				Color(0.78, 0.10, 0.18))
			draw_circle(edge + Vector2(-dr * 0.14, -dr * 0.20), dr * 0.13,
				Color(1, 1, 1, 0.9))
		# quarter diamonds studding the gold rim
		for i in range(1, 4):
			var qx := size.x * float(i) / 4.0
			for qy in [2.5, size.y - 2.5]:
				draw_colored_polygon(PackedVector2Array([
					Vector2(qx, qy - 3.2), Vector2(qx + 3.2, qy),
					Vector2(qx, qy + 3.2), Vector2(qx - 3.2, qy)]),
					Color(0.62, 0.08, 0.14))
		# XP text centred inside the bar, sharp cream on ruby
		if label_text != "":
			var font := RoyalUi.FONT
			var fs := int(clampf(h * 0.52, 15.0, 22.0))
			var ts := font.get_string_size(label_text,
				HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			var pos := Vector2((size.x - ts.x) * 0.5,
				size.y * 0.5 + ts.y * 0.36)
			for off in [Vector2(1.5, 0), Vector2(-1.5, 0),
					Vector2(0, 1.5), Vector2(0, -1.5), Vector2(1.5, 2.0)]:
				draw_string(font, pos + off, label_text,
					HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs,
					Color(0.10, 0.01, 0.02, 0.9))
			draw_string(font, pos, label_text,
				HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs,
				Color(1.0, 0.95, 0.84))

var _tab := "info"
var _avatar_id := "" # Save.avatar_id mirror: "" auto / google / uploaded / icon id
var _avatar_cells: Dictionary = {} # id -> {button, status} for in-place USING refresh
var _frame_id := "ruby"
var _content: VBoxContainer
var _tab_buttons: Dictionary = {}
var _header_box: Control
var _toast: Label

func _ready() -> void:
	UiKit.full_rect(self)
	_load_choice()
	RoyalUi.page_bg(self)
	_build_banner()
	_build_frame()
	_build_header()
	_build_tabs()
	_build_scroll()
	_rebuild_content()
	RoyalUi.apply_cinzel(self)

# ----------------------------------------------------------------
# Fixed chrome: banner, back, outer frame, header card, tabs
# ----------------------------------------------------------------

func _build_banner() -> void:
	var back := TextureButton.new()
	back.name = "BackButton" # Sfx global hook plays the back sound
	back.texture_normal = TEX_BACK
	back.ignore_texture_size = true
	back.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	back.position = Vector2(14, 10 + RoyalUi.SAFE_TOP)
	back.size = Vector2(92, 92)
	back.focus_mode = Control.FOCUS_NONE
	back.z_index = 60
	back.pressed.connect(func() -> void: closed.emit())
	_press_pop(back)
	add_child(back)
	var banner := _img(TEX_TAB_MAROON, Vector2(470, 96))
	banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	banner.position = Vector2(-235, 6 + RoyalUi.SAFE_TOP)
	banner.size = Vector2(470, 96)
	add_child(banner)
	var title := _label("PROFILE", 52, GOLD_TXT, HORIZONTAL_ALIGNMENT_CENTER)
	title.set_anchors_preset(Control.PRESET_CENTER_TOP)
	title.position = Vector2(-235, 6 + RoyalUi.SAFE_TOP)
	title.size = Vector2(470, 96)
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(title)
	_pop_in(banner, 0.0)
	_pop_in(title, 0.05)
	_pop_in(back, 0.08)

## His ornate frame (6260) assembled from its own pieces: velvet
## centre, plain gold rails stretched, carved corners fixed — so
## nothing smears at any phone height.
func _build_frame() -> void:
	var holder := Control.new()
	holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.offset_left = 28
	holder.offset_top = 150
	holder.offset_right = -28
	holder.offset_bottom = -22
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	var velvet := _img(TEX_VELVET, Vector2.ZERO)
	velvet.set_anchors_preset(Control.PRESET_FULL_RECT)
	velvet.offset_left = 26
	velvet.offset_top = 24
	velvet.offset_right = -26
	velvet.offset_bottom = -24
	velvet.modulate = Color(0.82, 0.78, 0.80)
	holder.add_child(velvet)
	var edge_t := _img(TEX_EDGE_T, Vector2.ZERO)
	edge_t.anchor_right = 1.0
	edge_t.offset_left = 96
	edge_t.offset_right = -96
	edge_t.offset_bottom = 44
	holder.add_child(edge_t)
	var edge_b := _img(TEX_EDGE_B, Vector2.ZERO)
	edge_b.anchor_top = 1.0
	edge_b.anchor_bottom = 1.0
	edge_b.anchor_right = 1.0
	edge_b.offset_left = 96
	edge_b.offset_right = -96
	edge_b.offset_top = -44
	holder.add_child(edge_b)
	var edge_l := _img(TEX_EDGE_L, Vector2.ZERO)
	edge_l.anchor_bottom = 1.0
	edge_l.offset_top = 84
	edge_l.offset_bottom = -84
	edge_l.offset_right = 50
	holder.add_child(edge_l)
	var edge_r := _img(TEX_EDGE_R, Vector2.ZERO)
	edge_r.anchor_left = 1.0
	edge_r.anchor_right = 1.0
	edge_r.anchor_bottom = 1.0
	edge_r.offset_left = -50
	edge_r.offset_top = 84
	edge_r.offset_bottom = -84
	holder.add_child(edge_r)
	var corners := [
		[TEX_CORNER_TL, 0.0, 0.0], [TEX_CORNER_TR, 1.0, 0.0],
		[TEX_CORNER_BL, 0.0, 1.0], [TEX_CORNER_BR, 1.0, 1.0]]
	for cn in corners:
		var c := _img(cn[0], Vector2(112, 92))
		c.anchor_left = cn[1]
		c.anchor_right = cn[1]
		c.anchor_top = cn[2]
		c.anchor_bottom = cn[2]
		c.offset_left = -112.0 if cn[1] > 0.5 else 0.0
		c.offset_right = 0.0 if cn[1] > 0.5 else 112.0
		c.offset_top = -92.0 if cn[2] > 0.5 else 0.0
		c.offset_bottom = 0.0 if cn[2] > 0.5 else 92.0
		holder.add_child(c)

func _build_header() -> void:
	_header_box = Control.new()
	_header_box.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_header_box.offset_left = 64
	_header_box.offset_right = -64
	_header_box.offset_top = 192
	_header_box.offset_bottom = 192 + 228
	_header_box.offset_right = -84
	add_child(_header_box)
	_fill_header()
	var divider := Panel.new()
	var dsb := StyleBoxFlat.new()
	dsb.bg_color = Color(0.85, 0.64, 0.28, 0.85)
	dsb.set_corner_radius_all(2)
	divider.add_theme_stylebox_override("panel", dsb)
	divider.set_anchors_preset(Control.PRESET_TOP_WIDE)
	divider.offset_left = 72
	divider.offset_right = -72
	divider.offset_top = 434
	divider.offset_bottom = 437
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(divider)

func _fill_header() -> void:
	for c in _header_box.get_children():
		c.queue_free()
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override("separation", 18)
	_header_box.add_child(row)
	row.add_child(_avatar_holder(140.0))
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_theme_constant_override("separation", 2)
	row.add_child(mid)
	var name_label := _label(Save.player_name, 38, Color(1.0, 0.96, 0.86))
	name_label.clip_text = true
	mid.add_child(name_label)
	var pencil := _edit_button(46.0)
	pencil.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	pencil.position = Vector2(-60, 6)
	pencil.size = Vector2(46, 46)
	pencil.pressed.connect(_on_pencil_pressed)
	_header_box.add_child(pencil)
	mid.add_child(_label("ID: %s_%s" % [Save.player_name,
		profile_number(Save.account_id)], 23, GOLD_DIM))
	mid.add_child(_label("RANK: %s" % Save.rank_name().to_upper(),
		23, GOLD_DIM))
	var xp_row := HBoxContainer.new()
	xp_row.add_theme_constant_override("separation", 6)
	mid.add_child(xp_row)
	var bar := GlossBar.new()
	bar.name = "ProfileXpBar"
	bar.frac = float(Save.xp_into_level()) / float(maxi(1, Save.XP_PER_LEVEL))
	bar.label_text = "%d / %d XP" % [Save.xp_into_level(), Save.XP_PER_LEVEL]
	bar.custom_minimum_size = Vector2(0, 40)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	xp_row.add_child(bar)
	# Dec 19 premium star: faceted gold medallion, ruby gems,
	# enamel centre — square, never squashed like the old star.
	var star_wrap := Control.new()
	star_wrap.custom_minimum_size = Vector2(90, 90)
	star_wrap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	star_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var star := _img(TEX_STAR, Vector2(90, 90))
	star.name = "ProfileLevelStar"
	star.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	star_wrap.add_child(star)
	var lvl := _label(str(Save.level()), 36, Color(1.0, 0.95, 0.84),
		HORIZONTAL_ALIGNMENT_CENTER)
	lvl.name = "ProfileLevelText"
	lvl.add_theme_constant_override("outline_size", 3)
	lvl.add_theme_color_override("font_outline_color",
		Color(0.25, 0.02, 0.05, 0.9))
	lvl.position = Vector2.ZERO
	lvl.size = Vector2(90, 90)
	lvl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	star_wrap.add_child(lvl)
	_add_sparkle(star_wrap, Vector2(70, -2), 22.0, 0.0)
	xp_row.add_child(star_wrap)
	mid.add_child(_label("%d XP TO LEVEL %d" % [
		Save.XP_PER_LEVEL - Save.xp_into_level(), Save.level() + 1],
		21, GOLD_DIM))
	RoyalUi.animate_in(_header_box, 0.04)

## Avatar in his gold frame: velvet disc, chosen emblem (or the
## name initial), frame tinted by the chosen frame.
func _avatar_holder(sz: float) -> Control:
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(sz, sz)
	holder.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var disc := Panel.new()
	disc.name = "FramePhoto" # centred in the frame hole by overlay
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.32, 0.05, 0.09)
	sb.set_corner_radius_all(int(sz * 0.5))
	disc.add_theme_stylebox_override("panel", sb)
	var pr := ProfileFrame.photo_rect(Save.level(), Save.world_rank,
		Vector2(sz, sz))
	disc.position = pr.position
	disc.size = pr.size
	holder.add_child(disc)
	# Dec 17: chosen cartoon icon / Google / uploaded photo in
	# the frame hole (auto = Google, else uploaded, else cute_01).
	var pic := _img(RoyalUi.avatar_texture(Save.effective_avatar_id()), pr.size)
	pic.name = "FramePhoto"
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	pic.position = pr.position
	pic.size = pr.size
	holder.add_child(pic)
	var frame := _img(TEX_AVATAR_FRAME, Vector2(sz, sz))
	# Dec 16 (user): his exact supplied frame by real level/world
	# rank, never tinted; sparkle grows with tier.
	holder.add_child(frame)
	ProfileFrame.apply(frame, holder, Save.level(), Save.world_rank)
	return holder

func _build_tabs() -> void:
	var tabs := HBoxContainer.new()
	tabs.set_anchors_preset(Control.PRESET_TOP_WIDE)
	tabs.offset_left = 64
	tabs.offset_right = -64
	tabs.offset_top = 444
	tabs.offset_bottom = 444 + 58
	tabs.add_theme_constant_override("separation", 12)
	add_child(tabs)
	for tab_id in ["info", "avatars", "frames"]:
		var b := Button.new()
		b.text = tab_id.to_upper()
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, 58)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_override("font", RoyalUi.FONT)
		b.add_theme_font_size_override("font_size", 27)
		b.add_theme_constant_override("outline_size", 3)
		b.add_theme_color_override("font_outline_color",
			Color(0.16, 0.03, 0.02, 0.75))
		var captured: String = tab_id
		b.pressed.connect(func() -> void: _set_tab(captured))
		_press_pop(b)
		tabs.add_child(b)
		_tab_buttons[tab_id] = b
	_style_tabs()
	RoyalUi.animate_in(tabs, 0.06)

func _style_tabs() -> void:
	for tab_id in _tab_buttons.keys():
		var b: Button = _tab_buttons[tab_id]
		var active: bool = tab_id == _tab
		var sb := _tex_style(TEX_TAB_GOLD if active else TEX_TAB_MAROON)
		for state in ["normal", "hover", "pressed", "disabled"]:
			b.add_theme_stylebox_override(state, sb)
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		var fg := DARK_TXT if active else GOLD_TXT
		for col in ["font_color", "font_hover_color",
				"font_pressed_color", "font_disabled_color"]:
			b.add_theme_color_override(col, fg)

func _build_scroll() -> void:
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.offset_left = 64
	scroll.offset_right = -64
	scroll.offset_top = 510
	scroll.offset_bottom = -52
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER # Dec 17 fix5: no grey bar
	scroll.clip_contents = true
	add_child(scroll)
	RoyalUi.make_drag_scrollable(scroll) # v12.8 touch-drag scroll
	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 12)
	scroll.add_child(_content)

# ----------------------------------------------------------------
# Tab content
# ----------------------------------------------------------------

func _set_tab(tab_id: String) -> void:
	if _tab == tab_id:
		return
	_tab = tab_id
	_style_tabs()
	_rebuild_content()

func _rebuild_content() -> void:
	for c in _content.get_children():
		c.queue_free()
	match _tab:
		"avatars":
			_content.add_child(_avatars_tab())
		"frames":
			_content.add_child(_frames_tab())
		_:
			_build_info()
	RoyalUi.animate_in(_content, 0.05)
	RoyalUi.apply_cinzel(_content)

func _build_info() -> void:
	_content.add_child(_no_club_row())
	var equip := HBoxContainer.new()
	equip.add_theme_constant_override("separation", 12)
	equip.add_child(_striker_card())
	equip.add_child(_board_card())
	_content.add_child(equip)
	_content.add_child(_equipment_set_card())
	_content.add_child(_powers_card()) # Dec31: owned powers in one place
	var medals := HBoxContainer.new()
	medals.add_theme_constant_override("separation", 12)
	medals.add_child(_empty_card("MEDALS", "NO MEDALS YET"))
	medals.add_child(_empty_card("ALBUM TOKENS", "NO ALBUM TOKENS YET"))
	_content.add_child(medals)
	_content.add_child(_total_winnings_row())
	_content.add_child(_balance_row())
	_content.add_child(_stats_block())

func _powers_card() -> PanelContainer:
	var card := _card()
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	card.add_child(vb)
	var head := _label("MY POWERS", 25, GOLD_TXT)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(head)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	vb.add_child(grid)
	for pw in ShopData.POWERS:
		var id := String(pw["id"])
		var n := Save.power_count(id)
		var cell := VBoxContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var icon := TextureRect.new()
		icon.texture = load("res://art/royal/powers/%s.png" % id)
		icon.custom_minimum_size = Vector2(72, 72)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.modulate = Color(1,1,1,1) if n > 0 else Color(0.45,0.45,0.45,0.55)
		var wrap := CenterContainer.new(); wrap.add_child(icon); cell.add_child(wrap)
		var name_l := _label(String(pw["name"]).to_upper(), 18, CREAM if n > 0 else GOLD_DIM)
		name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; cell.add_child(name_l)
		var count_text := ("x%d" % n) if n > 0 else "NOT OWNED"
		if Save.equipped_power == id and n > 0: count_text += " · EQUIPPED"
		var count_l := _label(count_text, 16, GOLD_TXT if n > 0 else GOLD_DIM)
		count_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; cell.add_child(count_l)
		grid.add_child(cell)
	return card

func _no_club_row() -> PanelContainer:
	var card := _card(true)
	card.custom_minimum_size = Vector2(0, 70)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	card.add_child(row)
	var ring := Emblem.new()
	ring.kind = "ring"
	ring.custom_minimum_size = Vector2(42, 42)
	ring.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(ring)
	var l := _label("NO CLUB", 26, CREAM)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(l)
	var tap := Button.new()
	tap.flat = true
	tap.focus_mode = Control.FOCUS_NONE
	tap.set_anchors_preset(Control.PRESET_FULL_RECT)
	tap.pressed.connect(_on_club_pressed)
	card.add_child(tap)
	return card

func _on_club_pressed() -> void:
	var pop: Dictionary = UiKit.popup_window("ROYAL CARROM CLUBS",
		Vector2(560, 340))
	add_child(pop["dim"])
	var box: VBoxContainer = pop["box"]
	box.add_child(UiKit.body_label(
		"You are not in a club yet. Clubs are coming soon — " +
		"your NO CLUB crest stays until they open.", 22))
	pop["close"].pressed.connect(func() -> void: UiKit.close_popup(pop["dim"]))
	RoyalUi.apply_cinzel(pop["dim"])

func _striker_card() -> PanelContainer:
	var striker: Dictionary = ShopData.striker_by_id(Save.equipped_striker)
	var card := _card()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size = Vector2(0, 272)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	card.add_child(vb)
	vb.add_child(_card_head(String(striker.get("name", "Striker")).to_upper(),
		func() -> void: open_strikers_requested.emit()))
	var art_path := String(striker.get("art", ""))
	if art_path == "":
		art_path = "res://art/striker_%s.png" % Save.equipped_striker
	if ResourceLoader.exists(art_path):
		var img := _img(load(art_path), Vector2(88, 88))
		img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		img.custom_minimum_size = Vector2(88, 88)
		img.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		vb.add_child(img)
	vb.add_child(_stat_row("FORCE", int(striker.get("force", 100)), 100))
	vb.add_child(_stat_row("AIM", int(striker.get("aim", 100)), 100))
	vb.add_child(_stat_row("TIME", int(striker.get("time", 20)), 100))
	return card

func _board_card() -> PanelContainer:
	var board: Dictionary = ShopData.board_by_id(Save.equipped_board)
	var card := _card()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size = Vector2(0, 272)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	card.add_child(vb)
	vb.add_child(_card_head(String(board.get("name", "Board")).to_upper(),
		func() -> void: open_boards_requested.emit()))
	var art_path := String(board.get("art", ""))
	if art_path == "":
		art_path = "res://art/board_%s.png" % Save.equipped_board
	if ResourceLoader.exists(art_path):
		var img := _img(load(art_path), Vector2(112, 112))
		img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		img.custom_minimum_size = Vector2(112, 112)
		img.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		vb.add_child(img)
	var plaque := Control.new()
	plaque.custom_minimum_size = Vector2(186, 48)
	plaque.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	plaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pimg := _img(TEX_PLAQUE, Vector2.ZERO)
	pimg.set_anchors_preset(Control.PRESET_FULL_RECT)
	plaque.add_child(pimg)
	var pl := _label("EQUIPPED", 24, DARK_TXT, HORIZONTAL_ALIGNMENT_CENTER)
	pl.set_anchors_preset(Control.PRESET_FULL_RECT)
	pl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	plaque.add_child(pl)
	vb.add_child(plaque)
	return card

func _card_head(title: String, on_edit: Callable) -> HBoxContainer:
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	var l := _label(title, 21, GOLD_TXT)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.clip_text = true
	head.add_child(l)
	var pencil := _edit_button(44.0)
	pencil.pressed.connect(on_edit)
	head.add_child(pencil)
	return head

## One FORCE/AIM/TIME row: his green segment element tiled x10,
## filled = value/max, the real value printed beside it.
func _stat_row(stat_name: String, value: int, max_value: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 7)
	var key := _label(stat_name, 19, GOLD_DIM)
	key.custom_minimum_size = Vector2(52, 0)
	key.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(key)
	var segs := HBoxContainer.new()
	segs.add_theme_constant_override("separation", 2)
	segs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	segs.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(segs)
	var filled := clampi(int(roundf(
		float(value) / float(maxi(1, max_value)) * 10.0)), 0, 10)
	for i in range(10):
		var seg := _img(TEX_SEG_ON if i < filled else TEX_SEG_OFF,
			Vector2(0, 20))
		seg.custom_minimum_size = Vector2(0, 20)
		seg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		segs.add_child(seg)
	var val := _label(str(value), 20, CREAM, HORIZONTAL_ALIGNMENT_RIGHT)
	val.custom_minimum_size = Vector2(34, 0)
	val.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(val)
	return row

func _equipment_set_card() -> PanelContainer:
	var card := _card()
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 5)
	card.add_child(vb)
	vb.add_child(_label("EQUIPMENT SET", 25, GOLD_TXT))
	var summary := EquipmentData.equipped_summary(Save.equipped_striker,
		Save.equipped_puck, Save.equipped_trail, Save.equipped_pocket)
	var s := _label(summary.to_upper(), 19, CREAM)
	s.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(s)
	var hint := _label("CHANGE IT IN EQUIPMENT.", 20, GOLD_DIM,
		HORIZONTAL_ALIGNMENT_CENTER)
	vb.add_child(hint)
	var tap := Button.new()
	tap.flat = true
	tap.focus_mode = Control.FOCUS_NONE
	tap.set_anchors_preset(Control.PRESET_FULL_RECT)
	tap.pressed.connect(func() -> void: open_strikers_requested.emit())
	card.add_child(tap)
	return card

func _empty_card(title: String, empty_text: String) -> PanelContainer:
	var card := _card()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size = Vector2(0, 160)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	card.add_child(vb)
	vb.add_child(_label(title, 25, GOLD_TXT, HORIZONTAL_ALIGNMENT_CENTER))
	var icon := _img(TEX_NONE, Vector2(56, 56))
	icon.custom_minimum_size = Vector2(56, 56)
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vb.add_child(icon)
	vb.add_child(_label(empty_text, 20, GOLD_DIM,
		HORIZONTAL_ALIGNMENT_CENTER))
	return card

func _total_winnings_row() -> PanelContainer:
	var card := _card(true)
	card.custom_minimum_size = Vector2(0, 68)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)
	var l := _label("TOTAL WINNINGS: %d" % total_winnings_display(),
		25, CREAM)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(l)
	row.add_child(_icon_sparkle(TEX_COIN, 34.0, 0.4))
	return card

func _balance_row() -> PanelContainer:
	var card := _card(true)
	card.custom_minimum_size = Vector2(0, 68)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)
	var key := _label("BALANCE:", 25, CREAM)
	key.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(key)
	row.add_child(_icon_sparkle(TEX_COIN, 36.0, 0.9))
	var coins := _label(str(Save.coins), 25, GOLD_TXT)
	coins.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(coins)
	row.add_child(_icon_sparkle(TEX_GEM, 36.0, 1.5))
	var gems := _label(str(Save.gems), 25, Color(0.45, 0.82, 1.0))
	gems.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(gems)
	return card

func _stats_block() -> PanelContainer:
	var card := _card()
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 7)
	card.add_child(vb)
	vb.add_child(_label("CAREER", 25, GOLD_TXT,
		HORIZONTAL_ALIGNMENT_CENTER))
	var rows := [
		["GAMES WON", "%d OUT OF %d" % [Save.matches_won,
			Save.matches_played]],
		["WIN RATE", "%d%%" % int(roundf(Save.win_rate()))],
		["CURRENT WIN STREAK", str(Save.win_streak)],
		["BEST WIN STREAK", str(best_win_streak_display())],
		["WORLD RANK RECORD", "—"],
		["COUNTRY RANK RECORD", "—"],
	]
	for entry in rows:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var key := _label(String(entry[0]), 21, GOLD_DIM)
		key.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		key.clip_text = true
		row.add_child(key)
		var val := _label(String(entry[1]), 22, CREAM,
			HORIZONTAL_ALIGNMENT_RIGHT)
		row.add_child(val)
		vb.add_child(row)
	return card

func _avatars_tab() -> PanelContainer:
	var card := _card()
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	card.add_child(vb)
	vb.add_child(_label("SELECT AVATAR", 26, GOLD_TXT,
		HORIZONTAL_ALIGNMENT_CENTER))
	vb.add_child(_label("20 cute icons are FREE for anyone.\nEpic icons unlock ONE every 10 levels — Lv10, Lv20, … Lv600.",
		19, GOLD_DIM, HORIZONTAL_ALIGNMENT_CENTER))
	_avatar_cells.clear()
	# Kept photos first (Google / uploaded), when they exist —
	# choosing a cartoon icon never deletes them.
	var photo_ids: Array = []
	if Save.avatar_url != "":
		photo_ids.append(["google", "GOOGLE PHOTO"])
	if FileAccess.file_exists(Save.avatar_upload_path):
		photo_ids.append(["uploaded", "MY PHOTO"])
	if not photo_ids.is_empty():
		var prow := HBoxContainer.new()
		prow.add_theme_constant_override("separation", 10)
		vb.add_child(prow)
		for entry in photo_ids:
			prow.add_child(_avatar_cell(String(entry[0]), String(entry[1]), 0))
		for _pad in range(4 - photo_ids.size()):
			var spacer := Control.new()
			spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			prow.add_child(spacer)
	# All 80 cartoon icons in unlock order, 4 per row; the tab
	# scrolls inside the ornate frame (profile scroll).
	for r in range(AvatarCatalog.COUNT / 4):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		vb.add_child(row)
		for c in range(4):
			var idx := r * 4 + c
			row.add_child(_avatar_cell(AvatarCatalog.id_at(idx),
				AvatarCatalog.name_at(idx).to_upper(),
				AvatarCatalog.unlock_level_at(idx)))
	return card

## One picker cell: icon inside his supplied frame, name, and
## FREE / exact required level. Locked = dimmed + "Lv N" and
## tapping it only explains the level (never equips). Selected
## = gold border + USING. Tap = pop + click sound (global Sfx
## hook), choice saved in Save at once (restart-safe).
func _avatar_cell(avatar_id: String, title: String, unlock_level: int) -> Button:
	var level := Save.level()
	var unlocked := level >= unlock_level
	var b := Button.new()
	b.name = "AvatarCell_" + avatar_id
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 168)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var holder := Control.new()
	holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(holder)
	var disc := Panel.new()
	var dsb := StyleBoxFlat.new()
	dsb.bg_color = Color(0.32, 0.05, 0.09)
	dsb.set_corner_radius_all(44)
	disc.add_theme_stylebox_override("panel", dsb)
	disc.set_anchors_preset(Control.PRESET_CENTER_TOP)
	disc.position = Vector2(-44, 16)
	disc.size = Vector2(88, 88)
	holder.add_child(disc)
	var pic := _img(RoyalUi.avatar_texture(avatar_id), Vector2(88, 88))
	pic.name = "AvatarPic"
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	pic.set_anchors_preset(Control.PRESET_CENTER_TOP)
	pic.position = Vector2(-44, 16)
	pic.size = Vector2(88, 88)
	if not unlocked:
		pic.modulate = Color(0.45, 0.45, 0.50, 0.85)
	holder.add_child(pic)
	# His existing supplied frame around every icon (level tier
	# frame, never tinted — same frame as everywhere else).
	var frame := _img(ProfileFrame.texture_for(level, Save.world_rank),
		Vector2(112, 112))
	frame.set_anchors_preset(Control.PRESET_CENTER_TOP)
	frame.position = Vector2(-56, 4)
	frame.size = Vector2(112, 112)
	if not unlocked:
		frame.modulate = Color(0.55, 0.55, 0.60)
	holder.add_child(frame)
	var name_l := _label(title, 14, CREAM, HORIZONTAL_ALIGNMENT_CENTER)
	name_l.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	name_l.position = Vector2(-70, -62)
	name_l.size = Vector2(140, 22)
	name_l.clip_text = true
	holder.add_child(name_l)
	var status := _label("", 15, GOLD_TXT, HORIZONTAL_ALIGNMENT_CENTER)
	status.name = "AvatarStatus"
	status.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	status.position = Vector2(-70, -40)
	status.size = Vector2(140, 24)
	holder.add_child(status)
	_avatar_cells[avatar_id] = {"button": b, "status": status,
		"unlock_level": unlock_level}
	_style_avatar_cell(avatar_id)
	b.pressed.connect(func() -> void:
		if not unlocked:
			_show_toast("Unlocks at Lv %d" % unlock_level)
			return
		if Save.set_avatar_id(avatar_id):
			_avatar_id = avatar_id
			_fill_header()
			_refresh_avatar_cells()
			# Select pop on the tapped cell itself.
			b.pivot_offset = b.size * 0.5
			var tw := b.create_tween()
			tw.tween_property(b, "scale", Vector2(1.10, 1.10), 0.10)
			tw.tween_property(b, "scale", Vector2.ONE, 0.16) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			_show_toast("Avatar equipped!"))
	_press_pop(b)
	return b

func _style_avatar_cell(avatar_id: String) -> void:
	var cell: Dictionary = _avatar_cells.get(avatar_id, {})
	if cell.is_empty():
		return
	var b: Button = cell["button"]
	var status: Label = cell["status"]
	var unlock_level := int(cell["unlock_level"])
	var selected := Save.effective_avatar_id() == avatar_id
	var sb: StyleBox = _card_style()
	if selected:
		var flat := StyleBoxFlat.new()
		flat.bg_color = Color(0.38, 0.10, 0.05, 0.98)
		flat.border_color = Color(1.0, 0.85, 0.30)
		flat.set_border_width_all(4)
		flat.set_corner_radius_all(16)
		flat.anti_aliasing = true
		sb = flat
	for state in ["normal", "hover", "pressed", "disabled"]:
		b.add_theme_stylebox_override(state, sb)
	if selected:
		status.text = "USING"
		status.add_theme_color_override("font_color", Color(0.55, 1.0, 0.60))
	elif unlock_level <= 0:
		status.text = "FREE"
		status.add_theme_color_override("font_color", GOLD_TXT)
	elif Save.level() >= unlock_level:
		status.text = "Lv %d" % unlock_level
		status.add_theme_color_override("font_color", GOLD_TXT)
	else:
		status.text = "LOCKED · Lv %d" % unlock_level
		status.add_theme_color_override("font_color", Color(0.85, 0.55, 0.45))

func _refresh_avatar_cells() -> void:
	for avatar_id in _avatar_cells.keys():
		_style_avatar_cell(String(avatar_id))


func _frames_tab() -> PanelContainer:
	var card := _card()
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	card.add_child(vb)
	vb.add_child(_label("SELECT ORNATE FRAME", 26, GOLD_TXT,
		HORIZONTAL_ALIGNMENT_CENTER))
	vb.add_child(_label("Tap a royal border to customize your avatar frame",
		20, GOLD_DIM, HORIZONTAL_ALIGNMENT_CENTER))
	for r in range(2):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		vb.add_child(row)
		for c in range(2):
			var entry: Array = FRAMES[r * 2 + c]
			row.add_child(_frame_cell(String(entry[0]), String(entry[1]),
				entry[2]))
	return card

func _frame_cell(frame_id: String, title: String, tint: Color) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 216)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := _card_style()
	for state in ["normal", "hover", "pressed", "disabled"]:
		b.add_theme_stylebox_override(state, sb)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var holder := Control.new()
	holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(holder)
	var disc := Panel.new()
	var dsb := StyleBoxFlat.new()
	dsb.bg_color = Color(0.32, 0.05, 0.09)
	dsb.set_corner_radius_all(58)
	disc.add_theme_stylebox_override("panel", dsb)
	disc.set_anchors_preset(Control.PRESET_CENTER_TOP)
	disc.position = Vector2(-58, 26)
	disc.size = Vector2(116, 116)
	holder.add_child(disc)
	# Dec 17: frame preview wears my chosen avatar, not a letter.
	var pic := _img(RoyalUi.avatar_texture(Save.effective_avatar_id()),
		Vector2(116, 116))
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	pic.set_anchors_preset(Control.PRESET_CENTER_TOP)
	pic.position = Vector2(-58, 26)
	pic.size = Vector2(116, 116)
	holder.add_child(pic)
	var frame := _img(TEX_AVATAR_FRAME, Vector2(156, 156))
	frame.set_anchors_preset(Control.PRESET_CENTER_TOP)
	frame.position = Vector2(-78, 6)
	frame.size = Vector2(156, 156)
	frame.modulate = tint
	holder.add_child(frame)
	var name_l := _label(title, 20, GOLD_TXT if frame_id == _frame_id
		else CREAM, HORIZONTAL_ALIGNMENT_CENTER)
	name_l.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	name_l.position = Vector2(-110, -58)
	name_l.size = Vector2(220, 36)
	holder.add_child(name_l)
	b.pressed.connect(func() -> void:
		_frame_id = frame_id
		_save_choice()
		_fill_header()
		_rebuild_content()
		_show_toast("Frame equipped!"))
	_press_pop(b)
	return b

# ----------------------------------------------------------------
# Behaviour + persistence
# ----------------------------------------------------------------

## Re-read Save into the header + tab content (after a rename).
func refresh() -> void:
	_fill_header()
	_rebuild_content()

func _on_pencil_pressed() -> void:
	if rename_supported():
		rename_name_requested.emit()
	else:
		var pop: Dictionary = UiKit.popup_window("YOUR NAME",
			Vector2(560, 360))
		add_child(pop["dim"])
		var box: VBoxContainer = pop["box"]
		box.add_child(UiKit.body_label("Name: %s" % Save.player_name, 22))
		box.add_child(UiKit.body_label("ID: %s_%s" % [Save.player_name,
			profile_number(Save.account_id)], 22))
		box.add_child(UiKit.muted_label(
			"Names cannot be changed right now — your name and ID " +
			"above are read-only.", 16))
		pop["close"].pressed.connect(
			func() -> void: UiKit.close_popup(pop["dim"]))
		RoyalUi.apply_cinzel(pop["dim"])

func _frame_tint() -> Color:
	for entry in FRAMES:
		if String(entry[0]) == _frame_id:
			return entry[2]
	return Color.WHITE

func _load_choice() -> void:
	# Dec 17: avatar choice lives in Save (restart-safe, shown
	# everywhere); only the frame tint stays in profile_ui.cfg.
	# The old emblem ids in that file are retired, not migrated.
	_avatar_id = Save.avatar_id
	var cfg := ConfigFile.new()
	if cfg.load(CFG_PATH) == OK:
		_frame_id = String(cfg.get_value("profile", "frame", "ruby"))

func _save_choice() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("profile", "frame", _frame_id)
	cfg.save(CFG_PATH)

func _show_toast(text: String) -> void:
	if _toast != null and is_instance_valid(_toast):
		_toast.queue_free()
	_toast = _label("✦ " + text, 24, GOLD_TXT, HORIZONTAL_ALIGNMENT_CENTER)
	_toast.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_toast.position = Vector2(-220, -150)
	_toast.size = Vector2(440, 48)
	_toast.z_index = 80
	add_child(_toast)
	var tw := _toast.create_tween()
	tw.tween_interval(1.4)
	tw.tween_property(_toast, "modulate:a", 0.0, 0.4)
	tw.tween_callback(_toast.queue_free)

# ----------------------------------------------------------------
# Small builders
# ----------------------------------------------------------------

func _label(text: String, fs: int, col: Color,
		align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := RoyalUi.label(text, fs, col)
	l.horizontal_alignment = align
	# Dec 19 premium pass: RoyalUi's heavy outline (fs/7, up to
	# 7) made profile text look blurry/flat — thin outline +
	# soft shadow keeps Cinzel sharp and still royal.
	l.add_theme_constant_override("outline_size", clampi(fs / 11, 2, 4))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.add_theme_color_override("font_shadow_color",
		Color(0.05, 0.01, 0.02, 0.65))
	return l

func _img(tex: Texture2D, sz: Vector2) -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_SCALE
	t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if sz != Vector2.ZERO:
		t.size = sz
	return t

func _tex_style(tex: Texture2D) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = tex
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb

## Dec 19 premium pass: every section card is a velvet/gold
## plate (his velvet, gold double border, ruby corner
## diamonds) as a nine-patch — corners keep their shape at any
## card size, text centred inside the border, never on it.
## The old flat maroon StyleBoxFlat read plain/cheap.
func _card_style() -> StyleBox:
	var sb := StyleBoxTexture.new()
	sb.texture = TEX_CARD
	sb.texture_margin_left = 48
	sb.texture_margin_right = 48
	sb.texture_margin_top = 48
	sb.texture_margin_bottom = 48
	sb.content_margin_left = 34
	sb.content_margin_right = 34
	sb.content_margin_top = 26
	sb.content_margin_bottom = 26
	return sb

## His 6261 maroon pill plate as a nine-patch window for the
## short rows (NO CLUB / TOTAL WINNINGS / BALANCE): ornate
## ends keep their shape, text centred on the velvet.
func _pill_style() -> StyleBox:
	var sb := StyleBoxTexture.new()
	sb.texture = TEX_PILL
	sb.texture_margin_left = 120
	sb.texture_margin_right = 120
	sb.texture_margin_top = 20
	sb.texture_margin_bottom = 20
	sb.content_margin_left = 70
	sb.content_margin_right = 70
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	return sb

func _card(pill: bool = false) -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel",
		_pill_style() if pill else _card_style())
	return card

func _edit_button(sz: float) -> TextureButton:
	var b := TextureButton.new()
	b.texture_normal = TEX_EDIT
	b.ignore_texture_size = true
	b.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	b.custom_minimum_size = Vector2(sz, sz)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.focus_mode = Control.FOCUS_NONE
	_press_pop(b)
	return b

## Icon centred in its box with a twinkling sparkle on its corner.
func _icon_sparkle(tex: Texture2D, sz: float, delay: float) -> Control:
	var wrap := Control.new()
	wrap.custom_minimum_size = Vector2(sz, sz)
	wrap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(_img(tex, Vector2(sz, sz)))
	_add_sparkle(wrap, Vector2(sz - 10, -8), 20.0, delay)
	return wrap

func _add_sparkle(parent: Control, pos: Vector2, sz: float,
		delay: float) -> void:
	var sp := Sparkle.new()
	sp.position = pos
	sp.size = Vector2(sz, sz)
	sp.pivot_offset = Vector2(sz, sz) * 0.5
	sp.modulate.a = 0.0
	parent.add_child(sp)
	var tw := sp.create_tween()
	tw.set_loops()
	tw.tween_interval(delay)
	tw.tween_property(sp, "modulate:a", 1.0, 0.35)
	tw.parallel().tween_property(sp, "scale", Vector2(1.25, 1.25), 0.35)
	tw.parallel().tween_property(sp, "rotation", 0.6, 0.7)
	tw.tween_property(sp, "modulate:a", 0.0, 0.35)
	tw.parallel().tween_property(sp, "scale", Vector2(0.5, 0.5), 0.35)
	tw.tween_interval(1.6)

func _press_pop(b: BaseButton) -> void:
	b.resized.connect(func() -> void: b.pivot_offset = b.size * 0.5)
	b.button_down.connect(func() -> void:
		b.pivot_offset = b.size * 0.5
		b.create_tween().tween_property(b, "scale",
			Vector2(0.92, 0.92), 0.08))
	b.button_up.connect(func() -> void:
		var tw := b.create_tween()
		tw.tween_property(b, "scale", Vector2(1.05, 1.05), 0.09)
		tw.tween_property(b, "scale", Vector2.ONE, 0.14) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT))

func _pop_in(c: Control, delay: float) -> void:
	c.pivot_offset = c.size * 0.5
	c.scale = Vector2(0.86, 0.86)
	c.modulate.a = 0.0
	var tw := c.create_tween()
	tw.tween_interval(delay)
	tw.tween_property(c, "scale", Vector2.ONE, 0.34) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(c, "modulate:a", 1.0, 0.22)
