class_name BmsPassScreen
extends Control

## BMS Pass screen (v10): our own FREE rewards track. Win matches,
## claim the milestone rewards — coins, or a Bronze chest. No paid
## track, no gem prices, no real money. The season line shows the
## real month and the REAL days left in it (BmsPass counts from the
## system date — never a fake countdown).
##
## Claim flow grants exactly once: BmsPass.claim_milestone checks the
## state, grants, and records the claim in Save — a second tap on
## the same milestone is refused ("Already claimed").

signal go_back

var _claim_buttons: Array = [] # [{button, index}] — tests press these
var _status_labels: Dictionary = {} # milestone index -> status Label
var _status_line: Label = null
var _progress_label: Label = null
var _progress_bar: ProgressBar = null

func _ready() -> void:
	BmsPass.ensure_season()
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
	var title := UiKit.gold_title("BMS PASS", 44)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(title)
	var sub := UiKit.muted_label("FREE rewards track — win matches, claim rewards.\nNo paid track. No gems. No real money.", 19)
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
	_progress_bar.custom_minimum_size = Vector2(0, 16)
	var bg_style := StyleBoxFlat.new()
	bg_style.bg_color = Color(0.03, 0.22, 0.24, 0.9)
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
	for i in range(BmsPass.MILESTONES.size()):
		list.add_child(_milestone_row(i))
	_status_line = UiKit.body_label("", 20)
	_status_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_line.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	root.add_child(_status_line)
	var back := UiKit.dark_button("←  BACK", 24)
	back.custom_minimum_size = Vector2(0, 64)
	back.pressed.connect(func() -> void: go_back.emit())
	root.add_child(back)
	refresh()

func _milestone_row(index: int) -> PanelContainer:
	var milestone: Dictionary = BmsPass.MILESTONES[index]
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiKit.panel_style(Color(0.16, 0.10, 0.06, 0.97), UiKit.GOLD, 14, 1))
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
	_status_labels[index] = status
	var claim := UiKit.gold_button("CLAIM", 22)
	claim.custom_minimum_size = Vector2(150, 64)
	var idx := index
	claim.pressed.connect(func() -> void: _on_claim_pressed(idx))
	row.add_child(claim)
	_claim_buttons.append({"button": claim, "index": index})
	return card

## Rebuild the rows from live Save state (after a claim, or when the
## screen is shown again). The progress line counts to the next
## unclaimed milestone.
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
			_progress_bar.value = 100
	else:
		var need := BmsPass.wins_needed(next, wins)
		var target := int(BmsPass.MILESTONES[next].get("wins", 0))
		_progress_label.text = "%d wins  •  %d more to %s" % [wins, need, String(BmsPass.MILESTONES[next].get("label", ""))]
		if _progress_bar != null:
			_progress_bar.value = 0 if target <= 0 else clampf(float(wins) / float(target) * 100.0, 0.0, 100.0)
	for i in range(BmsPass.MILESTONES.size()):
		var state := BmsPass.milestone_state(i, wins, Save.bms_pass_claimed)
		var entry: Dictionary = _claim_buttons[i]
		var btn: Button = entry["button"]
		var status: Label = _status_labels.get(i)
		if state == "claimed":
			btn.text = "CLAIMED ✓"
			btn.disabled = true
			if status != null:
				status.text = "Claimed — yours!"
		elif state == "ready":
			btn.text = "CLAIM"
			btn.disabled = false
			if status != null:
				status.text = "Ready to claim!"
		else:
			btn.text = "LOCKED"
			btn.disabled = true
			if status != null:
				status.text = "%d more %s" % [BmsPass.wins_needed(i, wins), "win" if BmsPass.wins_needed(i, wins) == 1 else "wins"]

func _on_claim_pressed(index: int) -> void:
	var res: Dictionary = BmsPass.claim_milestone(index)
	if bool(res.get("ok", false)):
		var what := ""
		if int(res.get("coins", 0)) > 0:
			what = "+◉ %d coins!" % int(res.get("coins", 0))
		if bool(res.get("chest", false)):
			what = "a Bronze chest is yours — open it from the chest screen!" if what == "" else what + " + a Bronze chest!"
		_status_line.text = "Claimed! %s" % what
	else:
		_status_line.text = String(res.get("reason", "Could not claim."))
	refresh()

## Status line (tests read this after pressing CLAIM).
func status_text() -> String:
	return _status_line.text if _status_line != null else ""
