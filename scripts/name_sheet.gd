class_name NameSheet
extends Control

## Name sheet (v8.2, §4.3): the small in-game sheet shown on the first
## tap of an ONLINE play button when the player has no display name
## yet (anonymous guest, name still "Player"). One field + Save —
## after saving, Main drops the player straight into the mode they
## tapped. Pure UI: it only emits signals; Main wires the behaviour
## (the claim RPC, the taken-name suggestion, the pending mode).
## Viewport rule (the v8.1 prompt's layout bug: its panel was wider
## than the 720 px viewport and its buttons were cut off): the panel
## width is clamped to the viewport minus 48 px and the height is
## sized to the content — never a fixed 560×560 popup. UiKit
## .popup_window clamps again as a backstop.

signal name_saved(name: String)
signal cancelled

var _field: LineEdit
var _error_label: Label
var _save_button: Button
var _cancel_button: Button

func _ready() -> void:
	UiKit.full_rect(self)
	# Canvas size, not physical window pixels: on a hi-res phone
	# root.size is 1080+ while the canvas is still 720 wide, so
	# the old clamp never bit (Dec 17 screenshot 6427).
	var vp := get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = Vector2(720, 1280)
	var w := minf(560.0, vp.x - 48.0)
	var pop: Dictionary = UiKit.popup_window("CHOOSE YOUR NAME", Vector2(w, 440))
	add_child(pop["dim"])
	var box: VBoxContainer = pop["box"]
	box.add_child(UiKit.body_label("Pick the name other players see — it has to be unique, so first come, first served.", 20))
	_field = _make_field("Your name (shown to other players)")
	box.add_child(_field)
	_error_label = Label.new()
	_error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_error_label.add_theme_font_size_override("font_size", 18)
	_error_label.add_theme_color_override("font_color", Color(1.0, 0.45, 0.4))
	_error_label.visible = false
	box.add_child(_error_label)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_save_button = UiKit.gold_button("Save", 24)
	_save_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_save_button.pressed.connect(_on_save_pressed)
	row.add_child(_save_button)
	_cancel_button = UiKit.dark_button("Cancel", 24)
	_cancel_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cancel_button.pressed.connect(func() -> void: cancelled.emit())
	row.add_child(_cancel_button)
	box.add_child(row)
	box.add_child(UiKit.muted_label("You can change it later from the home screen. Bot games never need a name.", 16))
	(pop["close"] as Button).pressed.connect(func() -> void: cancelled.emit())
	_field.text_submitted.connect(func(_text: String) -> void: _on_save_pressed())

func _on_save_pressed() -> void:
	clear_error()
	name_saved.emit(_field.text)

## Main pre-fills the field (a taken provider name's suggested
## variant, or the name the player already typed) and selects it, so
## the player can just tap Save — or edit it first.
func set_prefill(p_name: String) -> void:
	_field.text = p_name
	_field.select_all()
	_field.grab_focus()

## While Main is claiming the name, Save is disabled and reads
## "Saving…" so a double tap cannot fire two claims.
func set_saving(saving: bool) -> void:
	_save_button.disabled = saving
	_cancel_button.disabled = saving
	_field.editable = not saving
	_save_button.text = "Saving…" if saving else "Save"

func show_error(msg: String) -> void:
	_error_label.text = msg
	_error_label.visible = msg != ""

func clear_error() -> void:
	_error_label.text = ""
	_error_label.visible = false

## The auth screen's field styling (same gold-bordered dark field),
## duplicated here so the sheet stays self-contained.
func _make_field(placeholder: String) -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = placeholder
	e.max_length = 20
	e.add_theme_font_size_override("font_size", 24)
	e.add_theme_color_override("font_color", Color(0.96, 0.95, 0.92))
	e.custom_minimum_size = Vector2(0, 62)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.08, 0.26, 0.21)
	normal.border_color = UiKit.GOLD
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(12)
	normal.content_margin_left = 14
	normal.content_margin_right = 14
	e.add_theme_stylebox_override("normal", normal)
	var focus := normal.duplicate()
	focus.border_color = UiKit.GOLD_LIGHT
	e.add_theme_stylebox_override("focus", focus)
	return e
