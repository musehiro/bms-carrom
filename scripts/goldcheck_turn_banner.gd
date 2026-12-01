class_name GoldCheckTurnBanner
extends Control

## "Your Turn" full-width intro banner (Carrom Gold look-study, round 3).
##
## Their board cut lands with a dark translucent band across the middle
## of the board — "Your Turn" in large white letters, a thin divider,
## then the mode line ("Score maximum point to win") — measured at 10 fps
## from the user's own recording (goldcheck-frames/analysis.txt):
##   fade-in  ~0.3 s  (band mean 170 -> 119 over t 12.2 -> 12.5)
##   hold     ~1.3 s  (steady 12.5 -> 13.8)
##   fade-out ~0.5 s  (band mean 119 -> 190 over t 13.8 -> 14.3)
##   total visible ~2.1 s; the 14 s audio chime lands on the fade-out.
## The earlier studies timed it as "~1.3 s" — that was the hold only.
##
## This node is the banner only: the parent (MatchScreen, see
## goldcheck-patches.md P1) creates it, positions it across the board
## middle, and calls show_banner() once when the board first appears.
## Nothing here is copied: our own dark-gold panel styling, our own
## mode line ("Clear your coins — cover the queen"), own code.

const FADE_IN_S := 0.3
const HOLD_S := 1.3
const FADE_OUT_S := 0.5
const TOTAL_S := FADE_IN_S + HOLD_S + FADE_OUT_S # 2.1 s
const BANNER_HEIGHT := 150.0
const TITLE_FONT := 64
const SUB_FONT := 28

var _t := 0.0
var _active := false
var _title_label: Label = null
var _sub_label: Label = null

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := UiKit.panel_style(Color(0.10, 0.08, 0.05, 0.92), UiKit.GOLD, 0, 2)
	panel.add_theme_stylebox_override("panel", style)
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(panel)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 6)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(box)
	_title_label = Label.new()
	_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_label.add_theme_font_size_override("font_size", TITLE_FONT)
	_title_label.add_theme_color_override("font_color", UiKit.TEXT)
	_title_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	_title_label.add_theme_constant_override("shadow_offset_x", 2)
	_title_label.add_theme_constant_override("shadow_offset_y", 2)
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_title_label)
	var divider := ColorRect.new()
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	divider.color = UiKit.GOLD
	divider.custom_minimum_size = Vector2(240, 2)
	divider.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(divider)
	_sub_label = Label.new()
	_sub_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sub_label.add_theme_font_size_override("font_size", SUB_FONT)
	_sub_label.add_theme_color_override("font_color", UiKit.TEXT)
	_sub_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_sub_label)

## Show the banner with the given title ("Your Turn" / "Opponent's Turn")
## and mode line. Re-arms if called again mid-flight.
func show_banner(title: String, subtitle: String) -> void:
	_title_label.text = title
	_sub_label.text = subtitle
	_t = 0.0
	_active = true
	visible = true
	modulate.a = 0.0

func hide_now() -> void:
	_active = false
	_t = 0.0
	visible = false
	modulate.a = 0.0

func is_showing() -> bool:
	return _active and visible

func elapsed() -> float:
	return _t

func title_text() -> String:
	return _title_label.text

func subtitle_text() -> String:
	return _sub_label.text

## Alpha for the current elapsed time (pure function of _t — the timing
## curve the tests pin). 0 -> 1 over FADE_IN_S, 1 through the hold,
## 1 -> 0 over FADE_OUT_S, 0 after TOTAL_S.
func banner_alpha() -> float:
	if not _active:
		return 0.0
	if _t < FADE_IN_S:
		return clampf(_t / FADE_IN_S, 0.0, 1.0)
	if _t < FADE_IN_S + HOLD_S:
		return 1.0
	if _t < TOTAL_S:
		return clampf(1.0 - (_t - FADE_IN_S - HOLD_S) / FADE_OUT_S, 0.0, 1.0)
	return 0.0

func _process(delta: float) -> void:
	if not _active:
		return
	_t += delta
	if _t >= TOTAL_S:
		hide_now()
		return
	modulate.a = banner_alpha()
