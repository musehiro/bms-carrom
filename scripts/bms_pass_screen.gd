class_name BmsPassScreen
extends Control

## BMS Pass screen — Dec 15 rebuild from the user's OWN design
## (6120_0_zyrf.jpg) and his separate elements in art/pass_user/:
## full-frame bg with the title cartouche at the top and the purple
## PREMIUM strip near the bottom, gold progress bar, dark-red row
## plates, medal/trophy medallions, gold CLAIM and dark padlock
## LOCKED buttons. TWO rewards tracks, same win thresholds,
## separate claims. FREE track — coins, Bronze chests and 5 gems
## at 20 wins. PREMIUM track — roughly double rewards plus gems,
## unlocked by buying the Premium Pass for the season
## (BmsPass.PREMIUM_PRICE); its rows live below the free rows in
## the same scroll (tap PREMIUM TRACK in the strip to jump there),
## so the first screen matches his design exactly. Until Play
## Billing is wired the Upgrade button says so plainly — never a
## dead button, never a fake purchase. The season line shows the
## real month and the REAL days left in it.
##
## Claim flow grants exactly once: BmsPass.claim_milestone /
## claim_premium_milestone checks the state, grants, and records
## the claim in Save — a second tap is refused ("Already claimed").
## Click sounds come from the Sfx autoload's global button hook.

signal go_back

var _claim_buttons: Array = [] # free track [{card, button, index}] — tests press these
var _premium_claim_buttons: Array = [] # premium track [{card, button, index}]
var _status_labels: Dictionary = {} # free milestone index -> status Label
var _premium_status_labels: Dictionary = {} # premium milestone index -> status Label
var _medals: Dictionary = {} # "f0"/"p0" -> medallion TextureRect
var _status_line: Label = null
var _progress_label: Label = null
var _upgrade_button: Button = null
var _premium_state_label: Label = null
var _scroll: ScrollContainer = null

# Animated progress fill drawn over his progress.png track (the
# baked fill in the texture is covered, then re-filled to the real
# fraction; his centre ornament + end caps are re-drawn on top).
var _fill_rect: Panel = null
var _fill_shine: ColorRect = null
var _track_rect := Rect2() # inner track the fill runs in
var _fill_frac := 0.0

const TEX_BG := "res://art/pass_user/bg.jpg"
const TEX_MEDAL := "res://art/pass_user/medal.png"
const TEX_TROPHY := "res://art/pass_user/trophy.png"
const TEX_CLAIM := "res://art/pass_user/claim.png"
const TEX_LOCKED := "res://art/pass_user/locked.png"
const TEX_ROW := "res://art/pass_user/row.png"
const TEX_PROGRESS := "res://art/pass_user/progress.png"

const GOLD := Color(0.95, 0.78, 0.38)
const GOLD_LIGHT := Color(1.0, 0.90, 0.58)
const CREAM := Color(0.98, 0.94, 0.86)
const DARK_TEXT := Color(0.30, 0.14, 0.02)
const READY_GREEN := Color(0.40, 0.95, 0.52)

func _ready() -> void:
	BmsPass.ensure_season()
	UiKit.full_rect(self)
	var vp := get_viewport_rect().size
	var w := vp.x
	var h := vp.y
	var u := clampf(h / 1640.0, 0.78, 1.0) # shrink type/rows on short phones
	# His full frame: cartouche top, purple premium strip at
	# 0.838–0.905 of the height (measured on bg.jpg).
	var bg := TextureRect.new()
	bg.texture = load(TEX_BG)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	# Back button: his 6038 button top-left on every page (rule
	# wins over the design's blue BACK pill).
	RoyalUi.back_button(self, func() -> void: go_back.emit())
	var pop_i := 0
	# Title centred inside the top cartouche (interior centre
	# ~0.065 of the height on bg.jpg).
	var title := _centred_label("BMS PASS", 42, GOLD_LIGHT, h * 0.065, 64.0)
	_pop(title, pop_i); pop_i += 1
	var sub := _centred_label(
		"FREE rewards track — win matches, claim rewards.\nPremium track: bigger rewards + gems, one purchase per season.",
		17, CREAM, h * 0.118, h * 0.052)
	sub.add_theme_constant_override("line_spacing", 4)
	_pop(sub, pop_i); pop_i += 1
	# Season line on a red ribbon like his design.
	var ribbon := TextureRect.new()
	ribbon.texture = RoyalUi.TITLE_RED_TEX
	ribbon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ribbon.stretch_mode = TextureRect.STRETCH_SCALE
	ribbon.size = Vector2(540, 56)
	ribbon.position = Vector2(w * 0.5 - 270, h * 0.162 - 28)
	ribbon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(ribbon)
	_pop(ribbon, pop_i); pop_i += 1
	var today := Time.get_date_dict_from_system()
	var days := BmsPass.days_left_in_season(today)
	var season := _centred_label("%s  •  %d %s left in the season" % [
		BmsPass.season_label(today), days, "day" if days == 1 else "days"],
		20, GOLD_LIGHT, h * 0.162, 44.0)
	_pop(season, pop_i); pop_i += 1
	_progress_label = _centred_label("", 21, CREAM, h * 0.196, 40.0)
	_pop(_progress_label, pop_i); pop_i += 1
	_build_progress(Rect2(64, h * 0.212, w - 128, h * 0.034))
	# FREE TRACK centred with gold rules either side.
	var free_head := _centred_label("FREE TRACK", 29, GOLD_LIGHT, h * 0.262, 48.0)
	_pop(free_head, pop_i); pop_i += 1
	for side in [-1.0, 1.0]:
		var rule := ColorRect.new()
		rule.color = Color(GOLD, 0.85)
		var inner: float = w * 0.5 + side * 158.0
		var outer: float = w * 0.5 + side * (w * 0.5 - 66.0)
		rule.position = Vector2(minf(inner, outer), h * 0.262 - 1.5)
		rule.size = Vector2(absf(outer - inner), 3)
		rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(rule)
		_pop(rule, pop_i)
	pop_i += 1
	# Rows scroll between the FREE TRACK head and the purple strip;
	# the 6 free rows exactly fill it, premium rows sit below.
	var row_w := w - 112.0
	var row_h := h * 0.080
	_scroll = ScrollContainer.new()
	_scroll.position = Vector2(56, h * 0.282)
	_scroll.size = Vector2(row_w, h * 0.815 - h * 0.282)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	add_child(_scroll)
	RoyalUi.make_drag_scrollable(_scroll) # v12.8 touch-drag scroll
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", int(h * 0.010))
	list.custom_minimum_size = Vector2(row_w, 0)
	_scroll.add_child(list)
	for i in range(BmsPass.MILESTONES.size()):
		var row := _milestone_row(i, false, row_w, row_h, u)
		list.add_child(row)
		_pop(row, pop_i); pop_i += 1
	var prem_head := RoyalUi.label("PREMIUM TRACK", 27, GOLD_LIGHT)
	prem_head.custom_minimum_size = Vector2(row_w, 48)
	prem_head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prem_head.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	list.add_child(prem_head)
	for i in range(BmsPass.PREMIUM_MILESTONES.size()):
		list.add_child(_milestone_row(i, true, row_w, row_h, u))
	# Claim feedback, just above the purple strip (empty = invisible).
	_status_line = _centred_label("", 19, GOLD_LIGHT, h * 0.826, 36.0)
	# Purple premium strip (baked into bg at 0.838–0.905H):
	# PREMIUM TRACK left, gold UPGRADE button right.
	var strip_c := h * 0.871
	var prem_label := RoyalUi.label("PREMIUM TRACK", int(29.0 * u) + 4, GOLD_LIGHT)
	prem_label.position = Vector2(88, strip_c - 26) # Dec 17 fix5: clear of the frame ornament
	prem_label.size = Vector2(300, 52)
	prem_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(prem_label)
	_pop(prem_label, pop_i); pop_i += 1
	# Tapping the strip label jumps the scroll to the premium rows.
	var jump := Button.new()
	jump.flat = true
	jump.focus_mode = Control.FOCUS_NONE
	jump.position = prem_label.position
	jump.size = prem_label.size
	jump.pressed.connect(_jump_to_premium)
	add_child(jump)
	_upgrade_button = _tex_button(load(TEX_CLAIM),
		"UPGRADE — %s" % BmsPass.PREMIUM_PRICE, 19, DARK_TEXT, 18.0)
	_upgrade_button.position = Vector2(w - 88 - 258, strip_c - 31) # Dec 17 fix5: inside the frame
	_upgrade_button.size = Vector2(258, 62)
	_upgrade_button.pressed.connect(_on_upgrade_pressed)
	add_child(_upgrade_button)
	_pop(_upgrade_button, pop_i); pop_i += 1
	_premium_state_label = RoyalUi.label("", 22, GOLD_LIGHT)
	_premium_state_label.position = Vector2(w - 88 - 258, strip_c - 26)
	_premium_state_label.size = Vector2(258, 52)
	_premium_state_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_premium_state_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_premium_state_label)
	refresh()
	RoyalUi.apply_cinzel(self)

func _centred_label(text: String, fs: int, col: Color, centre_y: float, height: float) -> Label:
	var w := get_viewport_rect().size.x
	var l := RoyalUi.label(text, fs, col)
	l.position = Vector2(40, centre_y - height * 0.5)
	l.size = Vector2(w - 80, height)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(l)
	return l

## Gentle staggered entrance, one element at a time (his rule:
## every element animates separately).
func _pop(node: Control, index: int) -> void:
	node.modulate.a = 0.0
	var tw := node.create_tween()
	tw.tween_interval(0.035 * float(index))
	tw.tween_callback(func() -> void:
		node.pivot_offset = node.size * 0.5
		node.scale = Vector2(0.92, 0.92))
	tw.tween_property(node, "scale", Vector2.ONE, 0.32) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(node, "modulate:a", 1.0, 0.22)

func _jump_to_premium() -> void:
	if _scroll == null:
		return
	var bar := _scroll.get_v_scroll_bar()
	var tw := create_tween()
	tw.tween_property(_scroll, "scroll_vertical", int(bar.max_value), 0.45) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

## His gold progress bar with a REAL animated fill: the texture's
## baked fill is covered by a dark track, a gold fill tweens to
## the true fraction, and his centre ornament + end caps are
## re-drawn on top so they stay visible.
func _build_progress(rect: Rect2) -> void:
	var tex: Texture2D = load(TEX_PROGRESS)
	var bar := TextureRect.new()
	bar.texture = tex
	bar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bar.stretch_mode = TextureRect.STRETCH_SCALE
	bar.position = rect.position
	bar.size = rect.size
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bar)
	# Inner track measured on progress.png: x 0.05–0.95,
	# y 0.33–0.67 of the texture.
	_track_rect = Rect2(rect.position + Vector2(rect.size.x * 0.05, rect.size.y * 0.33),
		Vector2(rect.size.x * 0.90, rect.size.y * 0.34))
	var track := Panel.new()
	var tsb := StyleBoxFlat.new()
	tsb.bg_color = Color(0.16, 0.09, 0.05)
	tsb.set_corner_radius_all(int(_track_rect.size.y * 0.5))
	track.add_theme_stylebox_override("panel", tsb)
	track.position = _track_rect.position
	track.size = _track_rect.size
	track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(track)
	_fill_rect = Panel.new()
	var fsb := StyleBoxFlat.new()
	fsb.bg_color = Color(0.98, 0.72, 0.20)
	fsb.set_corner_radius_all(int(_track_rect.size.y * 0.5))
	_fill_rect.add_theme_stylebox_override("panel", fsb)
	_fill_rect.position = _track_rect.position
	_fill_rect.size = Vector2(0, _track_rect.size.y)
	_fill_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fill_rect)
	_fill_shine = ColorRect.new()
	_fill_shine.color = Color(1.0, 0.92, 0.60, 0.75)
	_fill_shine.position = _track_rect.position + Vector2(4, 2)
	_fill_shine.size = Vector2(0, _track_rect.size.y * 0.36)
	_fill_shine.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fill_shine)
	# His ornament + caps back on top (atlas slices of the same art).
	for slice in [Rect2(0, 0, 110, 268), Rect2(1060, 0, 300, 268), Rect2(1802, 0, 110, 268)]:
		var atlas := AtlasTexture.new()
		atlas.atlas = tex
		atlas.region = slice
		var part := TextureRect.new()
		part.texture = atlas
		part.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		part.stretch_mode = TextureRect.STRETCH_SCALE
		part.position = rect.position + Vector2(rect.size.x * slice.position.x / 1912.0, 0)
		part.size = Vector2(rect.size.x * slice.size.x / 1912.0, rect.size.y)
		part.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(part)

func _set_fill(frac: float) -> void:
	_fill_frac = frac
	if _fill_rect == null:
		return
	var fw := _track_rect.size.x * clampf(frac, 0.0, 1.0)
	_fill_rect.size = Vector2(fw, _track_rect.size.y)
	_fill_shine.size = Vector2(maxf(0.0, fw - 8.0), _track_rect.size.y * 0.36)

## The bar fills from empty every time the pass opens (animated
## 0 -> value, never a dead empty bar).
func _animate_progress(target_value: float) -> void:
	_set_fill(0.0)
	var tw := create_tween()
	tw.tween_method(_set_fill, 0.0, clampf(target_value / 100.0, 0.04, 1.0), 0.85) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

## A Button wearing one of his button elements, text styled in.
func _tex_button(tex: Texture2D, text: String, fs: int, fg: Color,
		content_left: float) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", RoyalUi.FONT)
	b.add_theme_font_size_override("font_size", fs)
	b.add_theme_color_override("font_color", fg)
	b.add_theme_color_override("font_hover_color", fg)
	b.add_theme_color_override("font_pressed_color", fg)
	b.add_theme_color_override("font_disabled_color", fg)
	var sb := StyleBoxTexture.new()
	sb.texture = tex
	sb.content_margin_left = content_left
	sb.content_margin_right = 14
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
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
		tw.tween_property(b, "scale", Vector2.ONE, 0.12) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT))
	return b

func _milestone_row(index: int, premium: bool, row_w: float, row_h: float, u: float) -> Control:
	var milestone: Dictionary = BmsPass.PREMIUM_MILESTONES[index] if premium else BmsPass.MILESTONES[index]
	var row := Control.new()
	row.custom_minimum_size = Vector2(row_w, row_h)
	row.size = Vector2(row_w, row_h)
	var plate := TextureRect.new()
	plate.texture = load(TEX_ROW)
	plate.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	plate.stretch_mode = TextureRect.STRETCH_SCALE
	plate.set_anchors_preset(Control.PRESET_FULL_RECT)
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if premium:
		plate.modulate = Color(0.82, 0.72, 1.18) # purple cast for premium
	row.add_child(plate)
	# Medallion left: medal and trophy alternate like his design.
	var medal := TextureRect.new()
	medal.texture = load(TEX_MEDAL if index % 2 == 0 else TEX_TROPHY)
	medal.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	medal.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var ms := row_h * 0.80
	medal.position = Vector2(16, (row_h - ms) * 0.5)
	medal.size = Vector2(ms, ms)
	medal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(medal)
	_medals[("p" if premium else "f") + str(index)] = medal
	# Subtle endless pulse, each medallion its own phase.
	medal.pivot_offset = medal.size * 0.5
	var pulse := medal.create_tween().set_loops()
	pulse.tween_interval(randf() * 0.9)
	pulse.tween_property(medal, "scale", Vector2(1.06, 1.06), 0.8).set_trans(Tween.TRANS_SINE)
	pulse.tween_property(medal, "scale", Vector2.ONE, 0.8).set_trans(Tween.TRANS_SINE)
	var tx := 16.0 + ms + 14.0
	var btn_w := 196.0
	var text_w := row_w - tx - btn_w - 34.0
	var title := RoyalUi.label("Win %d matches" % int(milestone.get("wins", 0)),
		maxi(19, int(25.0 * u)), CREAM)
	title.position = Vector2(tx, row_h * 0.10)
	title.size = Vector2(text_w, row_h * 0.32)
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(title)
	var reward := RoyalUi.label("Reward: %s" % String(milestone.get("label", "")),
		maxi(14, int(16.0 * u)), GOLD_LIGHT)
	reward.position = Vector2(tx, row_h * 0.40)
	reward.size = Vector2(text_w, row_h * 0.28)
	reward.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	reward.clip_text = true
	row.add_child(reward)
	var status := RoyalUi.label("", maxi(15, int(19.0 * u)), CREAM)
	status.position = Vector2(tx, row_h * 0.66)
	status.size = Vector2(text_w, row_h * 0.28)
	status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(status)
	if premium:
		_premium_status_labels[index] = status
	else:
		_status_labels[index] = status
	var claim := _tex_button(load(TEX_CLAIM), "CLAIM", 24, DARK_TEXT, 18.0)
	claim.position = Vector2(row_w - btn_w - 22, (row_h - 64.0) * 0.5)
	claim.size = Vector2(btn_w, 64)
	var idx := index
	if premium:
		claim.pressed.connect(func() -> void: _on_premium_claim_pressed(idx))
		_premium_claim_buttons.append({"card": row, "button": claim, "index": index})
	else:
		claim.pressed.connect(func() -> void: _on_claim_pressed(idx))
		_claim_buttons.append({"card": row, "button": claim, "index": index})
	row.add_child(claim)
	return row

## Rebuild the rows from live Save state (after a claim, or when the
## screen is shown again). The progress line counts to the next
## unreached FREE milestone.
func refresh() -> void:
	BmsPass.ensure_season()
	var wins: int = Save.matches_won
	# Progress counts to the next UNREACHED milestone (not the next
	# unclaimed one — a ready-but-unclaimed milestone needs 0 more
	# wins, and "0 more to +150 coins" misleads; see
	# BmsPass.next_unreached_index).
	var next := BmsPass.next_unreached_index(wins)
	if next == -1:
		if BmsPass.next_milestone_index(wins, Save.bms_pass_claimed) == -1:
			_progress_label.text = "All BMS Pass rewards claimed — %d wins!" % wins
		else:
			_progress_label.text = "All milestones reached — claim your rewards!"
		_animate_progress(100.0)
	else:
		var need := BmsPass.wins_needed(next, wins)
		var target := int(BmsPass.MILESTONES[next].get("wins", 0))
		_progress_label.text = "%d wins  •  %d more to %s" % [wins, need, String(BmsPass.MILESTONES[next].get("label", ""))]
		_animate_progress(0.0 if target <= 0 else clampf(float(wins) / float(target) * 100.0, 0.0, 100.0))
	var owned := BmsPass.premium_owned()
	if _upgrade_button != null:
		_upgrade_button.visible = not owned
	if _premium_state_label != null:
		_premium_state_label.text = "PREMIUM ACTIVE ✓" if owned else ""
	for i in range(BmsPass.MILESTONES.size()):
		_refresh_row(i, false, owned)
	for i in range(BmsPass.PREMIUM_MILESTONES.size()):
		_refresh_row(i, true, owned)

func _refresh_row(index: int, premium: bool, owned: bool) -> void:
	var wins: int = Save.matches_won
	var entries: Array = _premium_claim_buttons if premium else _claim_buttons
	var entry: Dictionary = entries[index]
	var btn: Button = entry["button"]
	var labels: Dictionary = _premium_status_labels if premium else _status_labels
	var status: Label = labels.get(index)
	var medal: TextureRect = _medals.get(("p" if premium else "f") + str(index))
	var state := ""
	if premium:
		state = BmsPass.premium_milestone_state(index, wins, Save.bms_pass_premium_claimed)
	else:
		state = BmsPass.milestone_state(index, wins, Save.bms_pass_claimed)
	btn.modulate = Color.WHITE
	if state == "claimed":
		_set_button_art(btn, load(TEX_CLAIM), DARK_TEXT, 18.0)
		btn.text = "CLAIMED ✓"
		btn.add_theme_font_size_override("font_size", 20)
		btn.disabled = true
		btn.modulate = Color(0.72, 1.0, 0.78) # green cast = done
		if status != null:
			status.text = "Claimed — yours!"
			status.add_theme_color_override("font_color", GOLD_LIGHT)
		if medal != null:
			medal.modulate = Color(0.85, 1.0, 0.88)
	elif state == "ready":
		_set_button_art(btn, load(TEX_CLAIM), DARK_TEXT, 18.0)
		btn.add_theme_font_size_override("font_size", 24)
		if premium and not owned:
			btn.text = "UPGRADE"
		else:
			btn.text = "CLAIM"
		btn.disabled = false
		if status != null:
			status.text = "Ready to claim!"
			status.add_theme_color_override("font_color", READY_GREEN)
		if medal != null:
			medal.modulate = Color.WHITE
	else:
		if premium and not owned:
			_set_button_art(btn, load(TEX_CLAIM), DARK_TEXT, 18.0)
			btn.add_theme_font_size_override("font_size", 24)
			btn.text = "UPGRADE"
			btn.disabled = false
		else:
			# His dark padlock button; text centred right of the lock.
			_set_button_art(btn, load(TEX_LOCKED), CREAM, 58.0)
			btn.add_theme_font_size_override("font_size", 23)
			btn.text = "LOCKED"
			btn.disabled = true
		var need := BmsPass.premium_wins_needed(index, wins) if premium else BmsPass.wins_needed(index, wins)
		if status != null:
			status.text = "%d more %s" % [need, "win" if need == 1 else "wins"]
			status.add_theme_color_override("font_color", CREAM)
		if medal != null:
			medal.modulate = Color(0.55, 0.52, 0.50) # dimmed until reached

func _set_button_art(btn: Button, tex: Texture2D, fg: Color, content_left: float) -> void:
	var sb := StyleBoxTexture.new()
	sb.texture = tex
	sb.content_margin_left = content_left
	sb.content_margin_right = 14
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", sb)
	btn.add_theme_stylebox_override("pressed", sb)
	btn.add_theme_stylebox_override("disabled", sb)
	btn.add_theme_color_override("font_color", fg)
	btn.add_theme_color_override("font_hover_color", fg)
	btn.add_theme_color_override("font_pressed_color", fg)
	btn.add_theme_color_override("font_disabled_color", fg)

func _on_claim_pressed(index: int) -> void:
	var res: Dictionary = BmsPass.claim_milestone(index)
	if bool(res.get("ok", false)):
		_status_line.text = "Claimed! %s" % _reward_text(res)
	else:
		_status_line.text = String(res.get("reason", "Could not claim."))
	refresh()

func _on_premium_claim_pressed(index: int) -> void:
	if not BmsPass.premium_owned():
		_on_upgrade_pressed()
		return
	var res: Dictionary = BmsPass.claim_premium_milestone(index)
	if bool(res.get("ok", false)):
		_status_line.text = "Claimed! %s" % _reward_text(res)
	else:
		_status_line.text = String(res.get("reason", "Could not claim."))
	refresh()

## The Upgrade button: Play Billing is not wired yet (needs Play
## Console sign-in), so it says so plainly — never a dead button,
## never a fake purchase. When billing lands, this opens the real
## Play Store purchase flow for the season pass.
func _on_upgrade_pressed() -> void:
	_status_line.text = "Premium Pass purchases open soon — the store is being set up. The free track is fully playable now."
	_jump_to_premium()

func _reward_text(res: Dictionary) -> String:
	var parts := ""
	if int(res.get("coins", 0)) > 0:
		parts += "+◉ %d coins" % int(res.get("coins", 0))
	if int(res.get("gems", 0)) > 0:
		if parts != "":
			parts += " + "
		parts += "+◆ %d gems" % int(res.get("gems", 0))
	if bool(res.get("chest", false)):
		if parts == "":
			parts = "a Bronze chest is yours — open it from the chest screen!"
		else:
			parts += " + a Bronze chest!"
	return parts

## Status line (tests read this after pressing CLAIM).
func status_text() -> String:
	return _status_line.text if _status_line != null else ""
