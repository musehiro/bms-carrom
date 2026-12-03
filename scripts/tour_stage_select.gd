class_name TourStageSelectScreen
extends Control

## World Tour stage select (v10): pick a stage, pay its entry fee as
## your stake, win and take the whole pot (your fee + the bot's
## mirrored stake). Stages are OUR OWN places with OUR OWN art —
## code-drawn scenes (sunset, harbour, palm, mountain). No landmark
## art of any kind: no arches, no towers, no pagodas, no copied
## stage names.
##
## A locked stage shows its requirement honestly and refuses to
## start when tapped (the notice line says why) — it never takes
## coins and never fakes a start. A stage the player cannot afford
## is still tappable; the entry check refuses it plainly at tap time.

signal stage_chosen(stage: Dictionary)
signal go_back

## One stage's art, drawn in code. Each motif is a simple scene —
## sky, sun/water/palms/peaks — in the stage's own colours.
class StageArt:
	extends Control
	var motif := "sunset"

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		# Clip to the art rect: the palm fronds must never spill into
		# the neighbouring card (first render: green lines crossed
		# two cards). The drawing itself also stays in bounds now.
		clip_contents = true

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w <= 0.0 or h <= 0.0:
			return
		match motif:
			"sunset":
				# Orange sky bands, a low sun, a dark sea line.
				draw_rect(Rect2(0, 0, w, h * 0.45), Color(0.98, 0.62, 0.20))
				draw_rect(Rect2(0, h * 0.45, w, h * 0.20), Color(0.95, 0.42, 0.25))
				draw_rect(Rect2(0, h * 0.65, w, h * 0.35), Color(0.35, 0.16, 0.35))
				draw_circle(Vector2(w * 0.5, h * 0.58), h * 0.22, Color(1.0, 0.90, 0.45))
				draw_rect(Rect2(0, h * 0.66, w, 3), Color(1.0, 0.85, 0.40))
			"harbour":
				# Night water, lantern lights, two masts + hulls.
				draw_rect(Rect2(0, 0, w, h), Color(0.10, 0.16, 0.32))
				draw_rect(Rect2(0, h * 0.60, w, h * 0.40), Color(0.05, 0.10, 0.22))
				for i in range(5):
					var lx := w * (0.15 + 0.17 * float(i))
					draw_circle(Vector2(lx, h * 0.30), 7, Color(1.0, 0.80, 0.30))
					draw_rect(Rect2(lx - 1, h * 0.30, 2, h * 0.30), Color(1.0, 0.80, 0.30, 0.35))
				for m in [0.30, 0.68]:
					var mx: float = w * float(m)
					draw_line(Vector2(mx, h * 0.18), Vector2(mx, h * 0.72), Color(0.75, 0.60, 0.40), 4.0)
					draw_colored_polygon(PackedVector2Array([
						Vector2(mx - w * 0.10, h * 0.72), Vector2(mx + w * 0.10, h * 0.72),
						Vector2(mx, h * 0.80)]), Color(0.55, 0.35, 0.20))
			"palm":
				# Garden green, sand, one palm: trunk + five fronds.
				# Frond length is tied to the art HEIGHT (not width):
				# the first version sized them by width and the tips
				# spilled far above the art into the card above.
				draw_rect(Rect2(0, 0, w, h * 0.62), Color(0.35, 0.65, 0.30))
				draw_rect(Rect2(0, h * 0.62, w, h * 0.38), Color(0.90, 0.78, 0.50))
				draw_circle(Vector2(w * 0.80, h * 0.20), h * 0.13, Color(1.0, 0.90, 0.45))
				var base := Vector2(w * 0.42, h * 0.95)
				var top := Vector2(w * 0.50, h * 0.50)
				draw_line(base, top, Color(0.45, 0.30, 0.15), 10.0)
				for a in [-70.0, -35.0, 0.0, 35.0, 70.0]:
					var rad := deg_to_rad(a - 90.0)
					var tip := top + Vector2(cos(rad), sin(rad)) * h * 0.45
					draw_line(top, tip, Color(0.20, 0.50, 0.20), 6.0)
			"mountain":
				# Blue sky, three peaks with snow caps, a lodge roof.
				draw_rect(Rect2(0, 0, w, h), Color(0.45, 0.65, 0.85))
				draw_circle(Vector2(w * 0.82, h * 0.18), h * 0.11, Color(1.0, 0.95, 0.70))
				var peaks := [
					[Vector2(w * 0.05, h * 0.85), Vector2(w * 0.30, h * 0.25), Vector2(w * 0.55, h * 0.85)],
					[Vector2(w * 0.40, h * 0.85), Vector2(w * 0.65, h * 0.35), Vector2(w * 0.90, h * 0.85)],
					[Vector2(w * 0.70, h * 0.85), Vector2(w * 0.88, h * 0.45), Vector2(w * 1.02, h * 0.85)]]
				for pk in peaks:
					draw_colored_polygon(PackedVector2Array(pk), Color(0.35, 0.42, 0.55))
					var apex: Vector2 = pk[1]
					draw_colored_polygon(PackedVector2Array([
						apex, apex + Vector2(-w * 0.05, h * 0.14), apex + Vector2(w * 0.05, h * 0.14)]),
						Color(0.95, 0.95, 0.98))
				draw_colored_polygon(PackedVector2Array([
					Vector2(w * 0.30, h * 0.85), Vector2(w * 0.50, h * 0.68),
					Vector2(w * 0.70, h * 0.85)]), Color(0.45, 0.28, 0.15))
				draw_rect(Rect2(w * 0.36, h * 0.85, w * 0.28, h * 0.15), Color(0.55, 0.35, 0.18))

var _stage_buttons: Array = [] # [{button, stage}] — tests press these
var _notice_label: Label = null
var _lock_labels: Dictionary = {} # stage id -> lock Label (tests read these)

func _ready() -> void:
	UiKit.full_rect(self)
	add_child(UiKit.red_gradient_background())
	var dim := ColorRect.new()
	dim.color = Color(0.12, 0.02, 0.03, 0.30)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiKit.full_rect(dim)
	add_child(dim)
	var root := VBoxContainer.new()
	UiKit.full_rect(root)
	root.offset_left = 24
	root.offset_right = -24
	root.offset_top = 48
	root.offset_bottom = -32
	root.add_theme_constant_override("separation", 12)
	add_child(root)
	var title := UiKit.gold_title("WORLD TOUR", 44)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(title)
	var sub := UiKit.muted_label("Pick a stage — the entry fee is your stake.\nWin the match and take the whole pot.", 19)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	root.add_child(sub)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 14)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	for stage in TourStages.STAGES:
		list.add_child(_stage_card(stage))
	_notice_label = UiKit.body_label("", 20)
	_notice_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_notice_label.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	root.add_child(_notice_label)
	var back := UiKit.dark_button("←  BACK", 24)
	back.custom_minimum_size = Vector2(0, 64)
	back.pressed.connect(func() -> void: go_back.emit())
	root.add_child(back)

func _stage_card(stage: Dictionary) -> Button:
	var unlocked := TourStages.is_unlocked(stage, Save.level(), Save.tour_wins)
	# Look pass (v10.1): a PILL card (radius = half the 210 px
	# height) curves away ~50 px at the art's top edge, so the art's
	# square top corners poked past the card's rounded top corners.
	# A rounded-rect tile (24 px corners, like every other card in
	# the game — and like the reference's stage cards) keeps the art
	# inside the silhouette: at the art's top edge the tile's corner
	# arc starts at x ~6, the art at x 14, so no corner can poke out.
	var b := UiKit.tile_button("", 22, UiKit.TILE_BLUE)
	b.custom_minimum_size = Vector2(0, 210)
	if not unlocked:
		b.modulate = Color(1, 1, 1, 0.75)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiKit.full_rect(col)
	# Inset the content: the first render had the "Entry ◉ N" fee
	# clipped at the card's right edge. (The art corners poking past
	# the rounded top corners is fixed by the tile shape above, not
	# by this inset — see _stage_card's header comment.)
	col.offset_left = 14
	col.offset_right = -14
	col.offset_top = 8
	col.offset_bottom = -8
	col.add_theme_constant_override("separation", 2)
	b.add_child(col)
	var art := StageArt.new()
	art.motif = String(stage.get("motif", "sunset"))
	art.custom_minimum_size = Vector2(0, 96)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(art)
	var name_row := HBoxContainer.new()
	name_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_row.add_theme_constant_override("separation", 10)
	col.add_child(name_row)
	var nm := Label.new()
	nm.text = String(stage.get("name", "?"))
	nm.add_theme_font_size_override("font_size", 28)
	nm.add_theme_color_override("font_color", UiKit.TEXT)
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_row.add_child(nm)
	var fee := Label.new()
	fee.text = "Entry ◉ %d" % TourStages.entry_fee(stage)
	fee.add_theme_font_size_override("font_size", 24)
	fee.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	fee.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_row.add_child(fee)
	var info := Label.new()
	if unlocked:
		info.text = "Win ◉ %d  •  %s" % [TourStages.pot_for(stage), String(stage.get("blurb", ""))]
	else:
		info.text = TourStages.unlock_requirement(stage, Save.level(), Save.tour_wins)
	info.add_theme_font_size_override("font_size", 18)
	info.add_theme_color_override("font_color", UiKit.GOLD_LIGHT if unlocked else UiKit.MUTED)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(info)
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
		_notice_label.text = String(check.get("reason", "That stage is locked."))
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
