class_name BmsPassScreen
extends Control

## BMS Pass screen (v10, neon v10.4): TWO rewards tracks, same win
## thresholds, separate claims. FREE track — coins, Bronze chests and
## 5 gems at 20 wins. PREMIUM track — roughly double rewards plus
## gems, unlocked by buying the Premium Pass for the season
## (BmsPass.PREMIUM_PRICE). Until Play Billing is wired the Upgrade
## button says so plainly — never a dead button, never a fake
## purchase. The season line shows the real month and the REAL days
## left in it (BmsPass counts from the system date — never a fake
## countdown).
##
## Neon (reference bms-pass.png): navy #080D1B background, free cards
## #14223D with blue accents, premium cards #211344 with purple
## accents, progress bar bg #1B2742 with gold fill, unlocked borders
## green #00D68F, locked borders #39445A, Upgrade in gold.
##
## Claim flow grants exactly once: BmsPass.claim_milestone /
## claim_premium_milestone checks the state, grants, and records the
## claim in Save — a second tap on the same milestone is refused
## ("Already claimed").

signal go_back

var _claim_buttons: Array = [] # free track [{card, button, index}] — tests press these
var _premium_claim_buttons: Array = [] # premium track [{card, button, index}]
var _status_labels: Dictionary = {} # free milestone index -> status Label
var _premium_status_labels: Dictionary = {} # premium milestone index -> status Label
var _status_line: Label = null
var _progress_label: Label = null
var _progress_bar: ProgressBar = null
var _upgrade_button: Button = null
var _premium_state_label: Label = null

# Neon card colours (reference bms-pass.png).
const FREE_BG := Color(0.35,0.05,0.08) # #14223D
const PREMIUM_BG := Color(0.45,0.08,0.12) # #211344
const BORDER_BLUE := Color(0.086, 0.549, 1.0) # #168CFF
const BORDER_PURPLE := Color(0.522, 0.173, 1.0) # #852CFF
const BORDER_GREEN := Color(0.0, 0.839, 0.561) # #00D68F
const BORDER_LOCKED := Color(0.224, 0.267, 0.353) # #39445A
const PROGRESS_BG := Color(0.2,0.02,0.04) # #1B2742

func _ready() -> void:
	BmsPass.ensure_season()
	UiKit.full_rect(self)
	var bg := TextureRect.new()
	bg.texture = preload("res://art/royal/gameplay_bg.jpg")
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	UiKit.full_rect(bg)
	add_child(bg)
	RoyalUi.back_button(self, func() -> void: go_back.emit())
	var root := VBoxContainer.new()
	UiKit.full_rect(root)
	root.offset_left = 24
	root.offset_right = -24
	root.offset_top = 48
	root.offset_bottom = -32
	root.add_theme_constant_override("separation", 12)
	add_child(root)
	var title := UiKit.gold_title("BMS PASS", 44)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(title)
	var sub := UiKit.muted_label("FREE rewards track — win matches, claim rewards.\nPremium track: bigger rewards + gems, one purchase per season.", 19)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	root.add_child(sub)
	var today := Time.get_date_dict_from_system()
	var season := UiKit.body_label("%s  •  %d %s left in the season" % [
		BmsPass.season_label(today),
		BmsPass.days_left_in_season(today),
		"day" if BmsPass.days_left_in_season(today) == 1 else "days"], 20)
	season.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	season.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	root.add_child(season)
	_progress_label = UiKit.body_label("", 20)
	_progress_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(_progress_label)
	_progress_bar = ProgressBar.new()
	_progress_bar.min_value = 0
	_progress_bar.max_value = 100
	_progress_bar.show_percentage = false
	_progress_bar.custom_minimum_size = Vector2(0, 26)
	var bg_style := StyleBoxFlat.new()
	bg_style.bg_color = PROGRESS_BG
	bg_style.set_corner_radius_all(8)
	_progress_bar.add_theme_stylebox_override("background", bg_style)
	var fill := StyleBoxFlat.new()
	fill.bg_color = UiKit.GOLD
	fill.set_corner_radius_all(8)
	_progress_bar.add_theme_stylebox_override("fill", fill)
	root.add_child(_progress_bar)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 10)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	var free_head := UiKit.title_label("FREE TRACK", 24)
	free_head.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	list.add_child(free_head)
	for i in range(BmsPass.MILESTONES.size()):
		list.add_child(_milestone_row(i, false))
	var prem_head_row := HBoxContainer.new()
	prem_head_row.add_theme_constant_override("separation", 12)
	list.add_child(prem_head_row)
	var prem_head := UiKit.title_label("PREMIUM TRACK", 24)
	prem_head.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	prem_head.add_theme_color_override("font_color", Color(0.690, 0.431, 0.910)) # #B06EE8 purple
	prem_head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prem_head_row.add_child(prem_head)
	_upgrade_button = UiKit.gold_button("UPGRADE — %s" % BmsPass.PREMIUM_PRICE, 20)
	_upgrade_button.custom_minimum_size = Vector2(220, 56)
	_upgrade_button.pressed.connect(_on_upgrade_pressed)
	prem_head_row.add_child(_upgrade_button)
	_premium_state_label = UiKit.muted_label("", 18)
	_premium_state_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	prem_head_row.add_child(_premium_state_label)
	for i in range(BmsPass.PREMIUM_MILESTONES.size()):
		list.add_child(_milestone_row(i, true))
	_status_line = UiKit.body_label("", 20)
	_status_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_line.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	root.add_child(_status_line)
	var back := RoyalUi.button("BACK", 30)
	# Dec 7 (boss): thin long buttons -> the Disc Pool size, 420x96 centred.
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.custom_minimum_size = Vector2(420, 96)
	back.pressed.connect(func() -> void: go_back.emit())
	root.add_child(back)
	refresh()

func _card_style(bg: Color, border: Color) -> StyleBoxFlat:
	return UiKit.panel_style(bg, border, 14, 2)

func _milestone_row(index: int, premium: bool) -> PanelContainer:
	var milestone: Dictionary = BmsPass.PREMIUM_MILESTONES[index] if premium else BmsPass.MILESTONES[index]
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _card_style(PREMIUM_BG if premium else FREE_BG, BORDER_PURPLE if premium else BORDER_BLUE))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	card.add_child(row)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 2)
	row.add_child(vb)
	var title := UiKit.body_label("Win %d matches" % int(milestone.get("wins", 0)), 22)
	vb.add_child(title)
	var reward := UiKit.body_label("Reward: %s" % String(milestone.get("label", "")), 19)
	reward.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	vb.add_child(reward)
	var status := UiKit.body_label("", 18)
	vb.add_child(status)
	if premium:
		_premium_status_labels[index] = status
	else:
		_status_labels[index] = status
	var claim := UiKit.gold_button("CLAIM", 22)
	claim.custom_minimum_size = Vector2(150, 64)
	var idx := index
	if premium:
		claim.pressed.connect(func() -> void: _on_premium_claim_pressed(idx))
		_premium_claim_buttons.append({"card": card, "button": claim, "index": index})
	else:
		claim.pressed.connect(func() -> void: _on_claim_pressed(idx))
		_claim_buttons.append({"card": card, "button": claim, "index": index})
	row.add_child(claim)
	return card

## Rebuild the rows from live Save state (after a claim, or when the
## screen is shown again). The progress line counts to the next
## unclaimed FREE milestone.
## Dec 14: the progress bar fills from the start every time the
## pass opens (animated 0 -> value, never a dead empty bar).
func _animate_progress(target_value: float) -> void:
	if _progress_bar == null:
		return
	_progress_bar.value = 0
	var tw := create_tween()
	tw.tween_property(_progress_bar, "value", maxf(target_value, 4.0), 0.9) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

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
		if _progress_bar != null:
			_animate_progress(100.0)
	else:
		var need := BmsPass.wins_needed(next, wins)
		var target := int(BmsPass.MILESTONES[next].get("wins", 0))
		_progress_label.text = "%d wins  •  %d more to %s" % [wins, need, String(BmsPass.MILESTONES[next].get("label", ""))]
		if _progress_bar != null:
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
	var card: PanelContainer = entry["card"]
	var btn: Button = entry["button"]
	var labels: Dictionary = _premium_status_labels if premium else _status_labels
	var status: Label = labels.get(index)
	var state := ""
	if premium:
		state = BmsPass.premium_milestone_state(index, wins, Save.bms_pass_premium_claimed)
	else:
		state = BmsPass.milestone_state(index, wins, Save.bms_pass_claimed)
	var bg := PREMIUM_BG if premium else FREE_BG
	var border := BORDER_PURPLE if premium else BORDER_BLUE
	if state == "claimed":
		border = BORDER_GREEN
		btn.text = "CLAIMED ✓"
		btn.disabled = true
		if status != null:
			status.text = "Claimed — yours!"
	elif state == "ready":
		border = BORDER_GREEN
		if premium and not owned:
			btn.text = "UPGRADE"
			btn.disabled = false
		else:
			btn.text = "CLAIM"
			btn.disabled = false
		if status != null:
			status.text = "Ready to claim!"
	else:
		border = BORDER_LOCKED
		var need := BmsPass.premium_wins_needed(index, wins) if premium else BmsPass.wins_needed(index, wins)
		if premium and not owned:
			btn.text = "UPGRADE"
			btn.disabled = false
		else:
			btn.text = "LOCKED"
			btn.disabled = true
		if status != null:
			status.text = "%d more %s" % [need, "win" if need == 1 else "wins"]
	card.add_theme_stylebox_override("panel", _card_style(bg, border))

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
