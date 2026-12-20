class_name BotChoiceScreen
extends Control

## v12.8 (user Dec 15 night): tapping BOT on home shows THIS
## screen — Easy or Hard, nothing else. Before, the Bot tile was
## wired to the Disc Pool stage carousel, so city/stage cards
## (Kandy etc.) appeared over the VS screen and choosing never
## entered a bot game. No stage cards here, no entry fee: a free
## practice match against the computer at the chosen strength.
## Hard is genuinely hard (CarromAI difficulty 3: near-perfect
## aim, queen chase + cover, bank shots — see main._show_bot_choice).

signal easy_chosen
signal hard_chosen
signal go_back

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	size = get_viewport_rect().size
	var vp := size
	RoyalUi.page_bg(self)
	RoyalUi.back_button(self, func() -> void: go_back.emit())
	RoyalUi.title(self, "PLAY vs BOT", 40, 46)
	var sub := RoyalUi.label("Choose how strong the computer plays.\nFree practice — no coins needed.", 22, RoyalUi.CREAM)
	sub.position = Vector2(40, 150 + RoyalUi.SAFE_TOP)
	sub.size = Vector2(vp.x - 80, 76)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(sub)
	# His home BOT medallion, big and centred, gently bobbing.
	var icon := TextureRect.new()
	icon.texture = load("res://art/home_user/bot.png")
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var icon_w := minf(vp.x * 0.52, 380.0)
	icon.size = Vector2(icon_w, icon_w * 0.9)
	icon.position = Vector2((vp.x - icon_w) * 0.5, vp.y * 0.20)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(icon)
	RoyalUi.bob(icon, 7.0, 1.8)
	RoyalUi.sparkle(self, Vector2(vp.x * 0.5, vp.y * 0.20 + icon.size.y * 0.5),
		Vector2(icon_w * 0.55, 60), Color(1, 0.85, 0.3), 22)
	var btn_w := minf(vp.x - 120.0, 520.0)
	var btn_x := (vp.x - btn_w) * 0.5
	var easy_y := vp.y * 0.20 + icon.size.y + 46.0
	_choice("EasyButton", "EASY", "A gentle computer — good for learning.",
		RoyalUi.GREEN, Rect2(btn_x, easy_y, btn_w, 118),
		func() -> void: easy_chosen.emit())
	_choice("HardButton", "HARD", "A strong computer — it chases the queen and rarely misses.",
		RoyalUi.DEEP_RED, Rect2(btn_x, easy_y + 196.0, btn_w, 118),
		func() -> void: hard_chosen.emit())
	RoyalUi.animate_in(self, 0.07)

## One difficulty choice: his button element (text styled inside)
## with a plain description line under it. The whole button is
## the tap target; click sound comes from the Sfx global hook.
func _choice(btn_name: String, text: String, desc: String, bg: Color,
		rect: Rect2, cb: Callable) -> void:
	var b := RoyalUi.button(text, 44, bg)
	b.name = btn_name
	b.position = rect.position
	b.size = rect.size
	b.pressed.connect(cb)
	add_child(b)
	var d := RoyalUi.label(desc, 20, RoyalUi.CREAM)
	d.position = Vector2(rect.position.x - 30.0, rect.position.y + rect.size.y + 8.0)
	d.size = Vector2(rect.size.x + 60.0, 44)
	d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	d.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(d)
