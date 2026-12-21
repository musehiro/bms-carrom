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
## Dec 21 (user, refined): a bot opponent sometimes reacts with
## ONE short word/phrase + smiley in a bubble near its profile —
## only in roughly one match in two, only when it is clearly
## winning or about to lose, never every pocket/turn, no routine
## greeting, never rude, never revealing it is a bot. Phrases
## rotate by personality (name) so different opponents feel
## different. Symbols are the font-safe ones above (no colour
## emoji font is bundled, colour emoji would be tofu boxes).
const BOT_WIN_LINES: Array = ["Yes! \u263a", "Got it! \u2605", "Hehe \u263a", "Nice one! \u2726", "Come on! \u2600", "Mine! \u2665"]
const BOT_LOSE_LINES: Array = ["Oh no \u2639", "Oops! \u2639", "Too good! \u2605", "Wait wait \u263a", "Ohh! \u2726", "Well played \u2665"]
const BOT_CHAT_MAX_PER_MATCH := 2
const BOT_CHAT_MIN_GAP_SHOTS := 5

## Roughly one match in two is chatty. Pure on the match nonce
## the match rolls at setup, so the same opponent is not chatty
## every time and different matches feel different.
static func bot_chatty(nonce: int) -> bool:
	return absi(nonce) % 2 == 0

## The reaction for this mood/personality/count — rotated so a
## fixed pattern never repeats. Pure.
static func bot_reaction(mood: String, personality: int, count: int) -> String:
	var pool: Array = BOT_WIN_LINES if mood == "winning" else BOT_LOSE_LINES
	return String(pool[absi(personality + count * 2) % pool.size()])

## Should the bot react to this settled shot? Only a chatty
## match, only a clear winning/about-to-lose moment created by
## a pocket this shot, at most twice a match and never twice
## close together. mood is "winning"/"losing"/"" (computed by
## the match from remaining pieces). Pure.
static func bot_should_react(chatty: bool, mood: String, already: int, shots_since_last: int) -> bool:
	if not chatty or mood == "":
		return false
	if already >= BOT_CHAT_MAX_PER_MATCH:
		return false
	if already > 0 and shots_since_last < BOT_CHAT_MIN_GAP_SHOTS:
		return false
	return true

static func is_allowed_chat(text: String) -> bool:
	return text in LINES or text in EMOJIS or text in BOT_WIN_LINES or text in BOT_LOSE_LINES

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


## Dec 21: the bot reaction bubble — small, premium, right under
## the opponent profile (top-right of the HUD), with a little
## tail pointing up at the picture. Pops in, holds ~2.5 s,
## fades, frees itself. Mouse-transparent, never blocks a drag.
static func show_profile_bubble(parent: Control, text: String) -> Control:
	var bubble := PanelContainer.new()
	bubble.name = "BotReactionBubble"
	bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := UiKit.panel_style(Color(0.10, 0.05, 0.03, 0.96), UiKit.GOLD, 16, 2)
	style.content_margin_left = 16
	style.content_margin_right = 16
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	bubble.add_theme_stylebox_override("panel", style)
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 24)
	l.add_theme_color_override("font_color", Color(1.0, 0.92, 0.70))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bubble.add_child(l)
	parent.add_child(bubble)
	var w := clampf(float(text.length()) * 14.0 + 44.0, 110.0, 300.0)
	bubble.custom_minimum_size = Vector2(w, 52)
	bubble.size = Vector2(w, 52)
	# Under the opponent picture (top-right, panel bottom ~150):
	# right edge aligned with the HUD, tail at the top-right.
	bubble.position = Vector2(704.0 - w, 156.0)
	var tail := Polygon2D.new()
	tail.polygon = PackedVector2Array([Vector2(-9, 2), Vector2(9, 2), Vector2(2, -13)])
	tail.color = Color(0.10, 0.05, 0.03, 0.96)
	tail.position = Vector2(w - 34.0, 0.0)
	bubble.add_child(tail)
	bubble.pivot_offset = Vector2(w - 34.0, 0.0)
	bubble.scale = Vector2(0.6, 0.6)
	var tw := bubble.create_tween()
	tw.tween_property(bubble, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(2.3)
	tw.tween_property(bubble, "modulate:a", 0.0, 0.5)
	tw.tween_callback(bubble.queue_free)
	return bubble
