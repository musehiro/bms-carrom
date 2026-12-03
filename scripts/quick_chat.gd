class_name QuickChat
extends PanelContainer

## v9-match: quick chat — a dark panel sliding in from the left with an
## emoji grid + one-tap lines. Tapping a line shows it as a SPEECH
## BUBBLE on the board near the sender. v10-social: the line is also
## SENT over the relay (Net.send_chat) so the opponent sees the same
## bubble near the sender's side; incoming chat is validated here
## (is_allowed_chat) before it is ever rendered.
## All art is ours: plain panels, labels and text glyphs — nothing
## copied from any reference.

signal line_chosen(text: String)

const LINES: Array = ["Good luck!", "Thanks", "Well played!", "Great shot!", "What a strike!", "Wow"]
## Reaction symbols (NOT colour emoji): this project bundles no emoji
## font and has no emoji precedent anywhere in its UI, so colour
## emoji render as tofu boxes on the devices that matter. These eight
## are all in the default font's coverage (DejaVu) and render on
## every device: smile, heart, star, flower, music, sad, sun, spark.
const EMOJIS: Array = ["☺", "♥", "★", "✿", "♪", "☹", "☀", "✦"]

## v10-social: the ONLY texts ever sent over the relay or rendered
## from a peer. A peer can only ever send one of these (the receiver
## drops anything else unread) — free text from an opponent is never
## rendered, so no abuse / spoofed text can reach the board.
## One send per interval, so a line cannot be spammed.
const CHAT_SEND_INTERVAL_MS := 2000

## True when this text is one of the sendable quick-chat lines or
## reaction symbols. Pure — unit-tested. The sender and the receiver
## both check it: the sender never transmits anything else, and the
## receiver never renders anything else.
static func is_allowed_chat(text: String) -> bool:
	return text in LINES or text in EMOJIS

## True when a send is allowed right now: never sent, or the last
## send was at least CHAT_SEND_INTERVAL_MS ago. Pure — unit-tested.
static func chat_send_allowed(last_sent_msec: int, now_msec: int) -> bool:
	if last_sent_msec <= 0:
		return true
	return now_msec - last_sent_msec >= CHAT_SEND_INTERVAL_MS

## Slide geometry (720x1280 design size): the panel is 320 wide and
## rests 16 px in from the left edge when open, fully off-screen
## (x = -340) when closed.
const PANEL_W := 320.0
const OPEN_X := 16.0
const CLOSED_X := -340.0
const PANEL_TOP := 380.0
const PANEL_HEIGHT := 520.0

var is_open := false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	# v10.1: the video's quick-chat menu is a deep-red/gold panel
	# with the same window look as every other popup.
	add_theme_stylebox_override("panel", UiKit.window_panel_style(16, 3))
	custom_minimum_size = Vector2(PANEL_W, PANEL_HEIGHT)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	add_child(vb)
	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 8)
	vb.add_child(title_row)
	var title := Label.new()
	title.text = "Quick Chat"
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(title)
	var close_btn := UiKit.dark_button("×", 20)
	close_btn.custom_minimum_size = Vector2(40, 40)
	close_btn.pressed.connect(close)
	title_row.add_child(close_btn)
	var emoji_grid := GridContainer.new()
	emoji_grid.columns = 4
	emoji_grid.add_theme_constant_override("h_separation", 8)
	emoji_grid.add_theme_constant_override("v_separation", 8)
	vb.add_child(emoji_grid)
	for e in EMOJIS:
		var b := Button.new()
		b.text = String(e)
		b.custom_minimum_size = Vector2(64, 56)
		b.add_theme_font_size_override("font_size", 28)
		b.add_theme_stylebox_override("normal", UiKit.panel_style(Color(0.20, 0.15, 0.10, 0.95), Color(0.45, 0.35, 0.20), 12, 1))
		var emoji_text := String(e)
		b.pressed.connect(func() -> void: _choose(emoji_text))
		emoji_grid.add_child(b)
	for line in LINES:
		var lb := UiKit.dark_button(String(line), 20)
		lb.custom_minimum_size = Vector2(0, 48)
		lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var line_text := String(line)
		lb.pressed.connect(func() -> void: _choose(line_text))
		vb.add_child(lb)

func _choose(text: String) -> void:
	line_chosen.emit(text)
	close()

func open() -> void:
	is_open = true
	visible = true
	var tw := create_tween()
	tw.tween_property(self, "position:x", OPEN_X, 0.25).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func close() -> void:
	is_open = false
	var tw := create_tween()
	tw.tween_property(self, "position:x", CLOSED_X, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void: visible = false)

func toggle() -> void:
	if is_open:
		close()
	else:
		open()

## Speech bubble on the board near the sender. sender_side is
## "local" (bottom, near my baseline) or "opponent" (top, near the
## far baseline). Only ever called with an is_allowed_chat() text.
## Auto-fades after ~3 s and frees itself. Returns the bubble node.
static func show_bubble(parent: Control, text: String, sender_side: String) -> Control:
	var bubble := PanelContainer.new()
	bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bubble.add_theme_stylebox_override("panel", UiKit.window_panel_style(18, 2))
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 22)
	l.add_theme_color_override("font_color", Color(1.0, 0.95, 0.80))
	# No autowrap: the bubble width is computed from the text length
	# below, and an autowrapped label inside an explicitly-sized
	# PanelContainer can collapse into a tall thin column.
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bubble.add_child(l)
	parent.add_child(bubble)
	# Width from the text (one line for short lines, capped): the
	# bubble must never overflow the 720 px viewport.
	var w := clampf(float(text.length()) * 13.0 + 48.0, 90.0, 420.0)
	bubble.custom_minimum_size = Vector2(w, 64)
	bubble.size = Vector2(w, 64)
	# Near the sender but never covering the striker: the local
	# baseline is y 799 (striker spans 782-816) and the top baseline
	# is y 381 (spans 364-398), so the local bubble sits at y 700
	# (between the coin cluster and my baseline) and the opponent
	# bubble at y 440 (between the far baseline and the cluster).
	var y := 700.0 if sender_side == "local" else 440.0
	bubble.position = Vector2(360.0 - w * 0.5, y)
	var tw := bubble.create_tween()
	tw.tween_interval(2.5)
	tw.tween_property(bubble, "modulate:a", 0.0, 0.5)
	tw.tween_callback(bubble.queue_free)
	return bubble
