class_name TourStageSelectScreen
extends Control

## World Tour stage select — Dec 15 night redesign to the user's
## OWN finished design (6285): palace hall background, his ornate
## WORLD TOUR title banner, subtitle, his tall ornate gold frame
## holding 4 stage cards (his scene banners, gold entry pills,
## gold padlock centred on locked stages), his BACK banner at the
## bottom. Every element is his supplied art (art/world_tour/),
## kept separate so each can animate. Lock state, counters and
## fees are wired to real save data (Save.tour_wins / level).
##
## A locked stage shows its requirement honestly and refuses to
## start when tapped (the notice line says why) — it never takes
## coins and never fakes a start. If the cards do not fit a short
## screen they scroll INSIDE the ornate frame only.

signal stage_chosen(stage: Dictionary)
signal go_back

const TITLE_BANNER := preload("res://art/world_tour/banner_title.png")
const BACK_BANNER := preload("res://art/world_tour/banner_back.png")
const FRAME_TALL := preload("res://art/world_tour/frame_tall.png")
const LOCK_TEX := preload("res://art/world_tour/lock_gold.png")
const ENTRY_PILL := preload("res://art/world_tour/entry_pill.png")
const CORNER_TL := preload("res://art/world_tour/corner_tl.png")
const CORNER_TR := preload("res://art/world_tour/corner_tr.png")
const CORNER_BL := preload("res://art/world_tour/corner_bl.png")
const CORNER_BR := preload("res://art/world_tour/corner_br.png")
const SCENES := {
	"sunset": preload("res://art/world_tour/scene_sunset.jpg"),
	"harbour": preload("res://art/world_tour/scene_harbour.jpg"),
	"palm": preload("res://art/world_tour/scene_palm.jpg"),
	"mountain": preload("res://art/world_tour/scene_mountain.jpg"),
}

const CARD_H := 258.0
const MAROON := Color(0.30, 0.03, 0.06, 0.97)

var _stage_buttons: Array = [] # [{button, stage}] — tests press these
var _notice_label: Label = null
var _lock_labels: Dictionary = {} # stage id -> info Label (tests read these)

func _ready() -> void:
	UiKit.full_rect(self)
	RoyalUi.page_bg(self)
	var vp := get_viewport_rect().size
	var w := vp.x
	var h := vp.y

	# --- his WORLD TOUR title banner, centred, below status bar ---
	var banner_w := minf(540.0, w - 110.0)
	var banner_h := banner_w * 300.0 / 900.0
	var banner := TextureRect.new()
	banner.texture = TITLE_BANNER
	banner.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	banner.stretch_mode = TextureRect.STRETCH_SCALE
	banner.position = Vector2((w - banner_w) * 0.5, RoyalUi.SAFE_TOP + 6.0)
	banner.size = Vector2(banner_w, banner_h)
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(banner)
	var title := RoyalUi.label("WORLD TOUR", 46, RoyalUi.GOLD_LIGHT)
	title.name = "RibbonTitle"
	title.position = Vector2((w - banner_w) * 0.5, RoyalUi.SAFE_TOP + 6.0)
	title.size = Vector2(banner_w, banner_h)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(title)
	RoyalUi.sparkle(self, Vector2(w * 0.5, RoyalUi.SAFE_TOP + 6.0 + banner_h * 0.5),
		Vector2(banner_w * 0.36, 26), Color(1, 0.85, 0.3), 14)

	# --- subtitle, exactly his design's words ---
	var sub := RoyalUi.label(
		"PICK A STAGE — THE ENTRY FEE IS YOUR STAKE.\nWIN THE MATCH AND TAKE THE WHOLE POT.",
		21, RoyalUi.CREAM)
	sub.position = Vector2(30, RoyalUi.SAFE_TOP + 14.0 + banner_h)
	sub.size = Vector2(w - 60, 62)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(sub)

	# --- his tall ornate frame; cards scroll inside it only ---
	var back_h := 118.0
	var frame_top := RoyalUi.SAFE_TOP + 84.0 + banner_h
	# Dec 17 fix5: frame ends ABOVE the BACK banner (it overlapped
	# the last card on short phones); cards scroll inside it.
	var frame_rect := Rect2(22, frame_top, w - 44, h - frame_top - back_h - 28)
	var frame := TextureRect.new()
	frame.texture = FRAME_TALL
	frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	frame.stretch_mode = TextureRect.STRETCH_SCALE
	frame.position = frame_rect.position
	frame.size = frame_rect.size
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frame)

	var scroll := ScrollContainer.new()
	scroll.position = frame_rect.position + Vector2(32, 52)
	scroll.size = frame_rect.size - Vector2(64, 100)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	scroll.clip_contents = true
	add_child(scroll)
	RoyalUi.make_drag_scrollable(scroll)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 18)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	for stage in TourStages.STAGES:
		list.add_child(_stage_card(stage, scroll.size.x - 18.0))

	# --- notice line (locked / cannot afford), over frame bottom ---
	_notice_label = RoyalUi.label("", 20, RoyalUi.GOLD_LIGHT)
	_notice_label.position = Vector2(50, frame_rect.end.y - 52)
	_notice_label.size = Vector2(w - 100, 48)
	_notice_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_notice_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_notice_label)

	# --- his BACK banner, overlapping the frame bottom like his design ---
	var back_w := minf(400.0, w - 220.0)
	var back := TextureButton.new()
	back.name = "BackButton"
	back.texture_normal = BACK_BANNER
	back.ignore_texture_size = true
	back.stretch_mode = TextureButton.STRETCH_SCALE
	back.position = Vector2((w - back_w) * 0.5, h - back_h - 16)
	back.size = Vector2(back_w, back_h)
	back.focus_mode = Control.FOCUS_NONE
	back.pressed.connect(func() -> void: go_back.emit())
	back.button_down.connect(func() -> void:
		back.pivot_offset = back.size * 0.5
		back.create_tween().tween_property(back, "scale", Vector2(0.94, 0.94), 0.08))
	back.button_up.connect(func() -> void:
		back.create_tween().tween_property(back, "scale", Vector2.ONE, 0.16) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT))
	add_child(back)
	var back_label := RoyalUi.label("←  BACK", 34, RoyalUi.GOLD_LIGHT)
	back_label.position = back.position
	back_label.size = back.size
	back_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	back_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(back_label)

	RoyalUi.animate_in(self)

func _stage_card(stage: Dictionary, card_w: float) -> Button:
	var unlocked := TourStages.is_unlocked(stage, Save.level(), Save.tour_wins)
	var b := Button.new()
	b.text = ""
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, CARD_H)
	var empty := StyleBoxEmpty.new()
	for state_name in ["normal", "hover", "pressed", "disabled", "focus"]:
		b.add_theme_stylebox_override(state_name, empty)
	b.resized.connect(func() -> void: b.pivot_offset = b.size * 0.5)
	b.button_down.connect(func() -> void:
		b.pivot_offset = b.size * 0.5
		b.create_tween().tween_property(b, "scale", Vector2(0.975, 0.975), 0.08))
	b.button_up.connect(func() -> void:
		b.create_tween().tween_property(b, "scale", Vector2.ONE, 0.16) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT))

	# Maroon card body with gold border (his card frame's colours).
	var body := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = MAROON
	sb.border_color = RoyalUi.GOLD
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(16)
	body.add_theme_stylebox_override("panel", sb)
	body.set_anchors_preset(Control.PRESET_FULL_RECT)
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(body)

	# His scene banner in the top window, gold-rimmed.
	var scene_rect := Rect2(16, 14, card_w - 32, 124)
	var rim := Panel.new()
	var rim_sb := StyleBoxFlat.new()
	rim_sb.bg_color = Color(0, 0, 0, 0)
	rim_sb.border_color = RoyalUi.GOLD
	rim_sb.set_border_width_all(3)
	rim_sb.set_corner_radius_all(10)
	rim_sb.draw_center = false
	rim.add_theme_stylebox_override("panel", rim_sb)
	rim.position = scene_rect.position - Vector2(3, 3)
	rim.size = scene_rect.size + Vector2(6, 6)
	rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rim.z_index = 3
	b.add_child(rim)
	var scene := TextureRect.new()
	scene.texture = SCENES.get(String(stage.get("motif", "sunset")), SCENES["sunset"])
	scene.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	scene.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	scene.clip_contents = true
	scene.position = scene_rect.position
	scene.size = scene_rect.size
	scene.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not unlocked:
		scene.modulate = Color(0.82, 0.82, 0.88)
	b.add_child(scene)

	# His gold padlock, centred on the locked stage image.
	if not unlocked:
		var lock := TextureRect.new()
		lock.texture = LOCK_TEX
		lock.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		lock.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		lock.size = Vector2(56, 78)
		lock.position = scene_rect.get_center() - lock.size * 0.5
		lock.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lock.z_index = 4
		b.add_child(lock)
		RoyalUi.bob(lock, 3.0, 1.8)
		RoyalUi.sparkle(b, scene_rect.get_center(), Vector2(40, 30),
			Color(1, 0.85, 0.3), 5)

	# Ornate gold corners from his stage card frame element.
	var cs := 48.0
	for corner in [[CORNER_BL, Vector2(-6, CARD_H - cs + 6)],
			[CORNER_BR, Vector2(card_w - cs + 6, CARD_H - cs + 6)]]:
		var c := TextureRect.new()
		c.texture = corner[0]
		c.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		c.stretch_mode = TextureRect.STRETCH_SCALE
		c.position = corner[1]
		c.size = Vector2(cs, cs)
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.z_index = 5
		b.add_child(c)

	# Stage name (left) + his gold entry pill (right).
	var nm := RoyalUi.label(String(stage.get("name", "?")).to_upper(), 31, RoyalUi.GOLD_LIGHT)
	nm.position = Vector2(26, 148)
	nm.size = Vector2(card_w - 270, 44)
	nm.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	nm.z_index = 7
	b.add_child(nm)
	var pill := TextureRect.new()
	pill.texture = ENTRY_PILL
	pill.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pill.stretch_mode = TextureRect.STRETCH_SCALE
	pill.size = Vector2(224, 48)
	pill.position = Vector2(card_w - 224 - 20, 146)
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(pill)
	var fee := RoyalUi.label("ENTRY ◉ %d" % TourStages.entry_fee(stage), 23, RoyalUi.DARK_TEXT)
	fee.position = pill.position
	fee.size = pill.size
	fee.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	fee.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	fee.z_index = 7
	b.add_child(fee)
	RoyalUi.sparkle(b, pill.position + pill.size * 0.5, Vector2(90, 14),
		Color(1, 0.88, 0.35), 5)

	# Win line / lock requirement, real counters from save data.
	var info := RoyalUi.label("", 15, RoyalUi.CREAM)
	if unlocked:
		info.text = "WIN ◉ %d  •  %s" % [TourStages.pot_for(stage),
			String(stage.get("blurb", "")).to_upper()]
	else:
		info.text = TourStages.unlock_requirement(stage, Save.level(), Save.tour_wins).to_upper()
		info.add_theme_color_override("font_color", Color(0.92, 0.86, 0.74))
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.clip_text = true
	info.position = Vector2(28, 196)
	info.size = Vector2(card_w - 56, 56)
	info.z_index = 7
	b.add_child(info)
	_lock_labels[String(stage.get("id", ""))] = info

	var stage_copy: Dictionary = stage
	b.pressed.connect(func() -> void: _on_stage_pressed(stage_copy))
	_stage_buttons.append({"button": b, "stage": stage_copy})
	return b

## Tapping a locked stage never starts a match: the notice line
## says what is missing. An unlocked stage the player cannot afford
## is refused the same way (the match would refuse it too).
func _on_stage_pressed(stage: Dictionary) -> void:
	var check: Dictionary = TourStages.entry_check(stage, Save.level(), Save.tour_wins, Save.coins)
	if not bool(check.get("ok", false)):
		_notice_label.text = String(check.get("reason", "That stage is locked.")).to_upper()
		return
	_notice_label.text = ""
	stage_chosen.emit(stage)

## Lock line for a stage (tests read this, not the node tree).
func lock_text_for(stage_id: String) -> String:
	var l: Label = _lock_labels.get(stage_id)
	return l.text if l != null else ""

## Notice line (tests read this after pressing a locked card).
func notice_text() -> String:
	return _notice_label.text if _notice_label != null else ""
