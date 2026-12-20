class_name CoinRewardsPopup
extends Control

## Coin Rewards popup (v9 rewards). After a WIN, on exit-to-home,
## Main shows this over the dimmed board:
##
##   * orange ribbon header ("Coin Rewards")
##   * pot pile + bonus pile with a "+" between them
##   * segmented bonus bar 30 (red) | 50 (orange) | 75 (yellow) |
##     100 (green) | 75 | 50 | 30, with a yellow "%" pointer under
##     the landed segment
##   * "Get extra coins by Watching an ad"
##   * green Collect button with an AD film badge
##   * back arrow bottom-left
##
## Behaviour: tapping Collect changes the button to "Pending..." while
## the ad loads; the spinner visibly animates and LANDS on a segment;
## bonus = pot x landed-% (rounded); then Ads.show_rewarded(
## "coin_rewards"); on rewarded_earned the bonus coins are granted;
## on rewarded_failed the error shows in the popup, it stays open,
## and the player can retry or close — NEVER a grant without the ad.
## All art is ours (code-drawn coin piles, flat colours).

signal closed

const SEGMENTS := [30, 50, 75, 100, 75, 50, 30]
const SEGMENT_COLORS := [
	Color(0.85, 0.25, 0.20), # 30 red
	Color(0.95, 0.55, 0.15), # 50 orange
	Color(0.95, 0.80, 0.20), # 75 yellow
	Color(0.30, 0.75, 0.30), # 100 green
	Color(0.95, 0.80, 0.20), # 75 yellow
	Color(0.95, 0.55, 0.15), # 50 orange
	Color(0.85, 0.25, 0.20), # 30 red
]
const REWARDED_REASON := "coin_rewards"

## Pure math — bonus = pot x landed-% (rounded). Unit-tested.
static func bonus_for_pot(pot: int, pct: int) -> int:
	return int(round(float(pot) * float(pct) / 100.0))

# ------------------------------------------------------------ coin pile
## Our own code-drawn pile of gold coins (no copied art).
class CoinPile:
	extends Control
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var gold := Color(0.95, 0.76, 0.28)
		var gold_dark := Color(0.72, 0.52, 0.14)
		var spots: Array[Vector2] = [
			Vector2(22, 48), Vector2(50, 48), Vector2(78, 48),
			Vector2(36, 24), Vector2(64, 24),
		]
		for pos in spots:
			draw_circle(pos, 15, gold_dark)
			draw_circle(pos, 13, gold)
			draw_arc(pos, 8, 0, TAU, 14, gold_dark, 2.0)

# ------------------------------------------------------------ state

var pot := 0
var state := "idle" # idle | pending | landed | granted
var spinning := false
var landed_index := -1
var landed_pct := 0
var bonus_coins := 0
var granted_coins := 0

var collect_button: Button = null
var back_button: Button = null
var ad_badge: Label = null
var pot_value_label: Label = null
var bonus_value_label: Label = null
var status_label: Label = null
var error_label: Label = null
var segment_panels: Array = []
var pointer_labels: Array = []

var _spin_timer: Timer = null
var _spin_step := 0
var _spin_steps_total := 0
var _spin_target := -1
var _spin_highlight := -1
var _close_timer: Timer = null

func setup(pot_amount: int) -> void:
	pot = pot_amount
	# UiKit.full_rect, not set_anchors_preset: the preset preserves
	# the zero size on runtime-created screens (see UiKit).
	UiKit.full_rect(self)
	# Dimmed board beneath.
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	UiKit.full_rect(dim)
	add_child(dim)
	var center := CenterContainer.new()
	UiKit.full_rect(center)
	add_child(center)
	var panel := PanelContainer.new()
	# Dec 17 popup-width audit: never wider than the canvas.
	panel.custom_minimum_size = Vector2(
		minf(640.0, get_viewport_rect().size.x - 36.0), 0)
	panel.add_theme_stylebox_override("panel", UiKit.window_panel_style())
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	# Orange ribbon header (v10.1: the shared UiKit ribbon).
	box.add_child(UiKit.ribbon_header("Coin Rewards", 32))
	# Pot pile + bonus pile with a "+" between them.
	var piles := HBoxContainer.new()
	piles.alignment = BoxContainer.ALIGNMENT_CENTER
	piles.add_theme_constant_override("separation", 18)
	box.add_child(piles)
	var pot_pile := VBoxContainer.new()
	pot_pile.add_theme_constant_override("separation", 2)
	piles.add_child(pot_pile)
	var pot_coins := CoinPile.new()
	pot_coins.custom_minimum_size = Vector2(100, 64)
	pot_pile.add_child(pot_coins)
	pot_value_label = UiKit.title_label("◉ %d" % pot, 30)
	pot_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pot_pile.add_child(pot_value_label)
	var plus := UiKit.title_label("+", 44)
	plus.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	piles.add_child(plus)
	var bonus_pile := VBoxContainer.new()
	bonus_pile.add_theme_constant_override("separation", 2)
	piles.add_child(bonus_pile)
	var bonus_coins_icon := CoinPile.new()
	bonus_coins_icon.custom_minimum_size = Vector2(100, 64)
	bonus_pile.add_child(bonus_coins_icon)
	bonus_value_label = UiKit.title_label("?", 30)
	bonus_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bonus_value_label.add_theme_color_override("font_color", Color(1, 0.85, 0.3))
	bonus_pile.add_child(bonus_value_label)
	# Segmented bonus bar: 30 | 50 | 75 | 100 | 75 | 50 | 30, plain
	# numbers like the reference (the "%" lives only on the pointer
	# under the landed segment, never inside the cells).
	# Look pass (v10.1): one continuous bar, not seven separate
	# pills — zero separation, square inner corners, rounded ends —
	# so it reads as the reference's single gold-framed strip.
	var bar := HBoxContainer.new()
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", 0)
	box.add_child(bar)
	segment_panels.clear()
	for i in range(SEGMENTS.size()):
		var seg := PanelContainer.new()
		seg.custom_minimum_size = Vector2(78, 56)
		seg.add_theme_stylebox_override("panel", _segment_style(i, false))
		bar.add_child(seg)
		var seg_label := UiKit.title_label("%d" % SEGMENTS[i], 22)
		seg_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		seg_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		seg_label.add_theme_color_override("font_color", Color(1, 1, 1))
		seg.add_child(seg_label)
		segment_panels.append(seg)
	# Yellow "%" pointer row — the landed segment gets the pointer.
	# Same zero separation as the bar above, so each pointer sits
	# exactly under its own cell.
	var pointers := HBoxContainer.new()
	pointers.alignment = BoxContainer.ALIGNMENT_CENTER
	pointers.add_theme_constant_override("separation", 0)
	box.add_child(pointers)
	pointer_labels.clear()
	for i in range(SEGMENTS.size()):
		var p := UiKit.title_label("", 30)
		p.custom_minimum_size = Vector2(78, 0)
		p.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		p.add_theme_color_override("font_color", Color(1, 0.85, 0.3))
		pointers.add_child(p)
		pointer_labels.append(p)
	var caption := UiKit.body_label("Get extra coins by Watching an ad", 22)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(caption)
	status_label = UiKit.body_label("Tap Collect to spin the bonus wheel!", 22)
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(status_label)
	# Green Collect button with an AD film badge.
	var collect_row := CenterContainer.new()
	box.add_child(collect_row)
	collect_button = UiKit.green_button("Collect", 30)
	collect_button.custom_minimum_size = Vector2(280, 68)
	collect_button.pressed.connect(_on_collect_pressed)
	collect_row.add_child(collect_button)
	ad_badge = Label.new()
	ad_badge.text = "AD"
	ad_badge.add_theme_font_size_override("font_size", 20)
	ad_badge.add_theme_color_override("font_color", Color(1, 1, 1))
	ad_badge.add_theme_stylebox_override("normal", UiKit.panel_style(Color(0.1, 0.1, 0.1), Color(1, 1, 1), 6, 2))
	ad_badge.position = Vector2(232, -14)
	collect_button.add_child(ad_badge)
	error_label = UiKit.body_label("", 20)
	error_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	error_label.add_theme_color_override("font_color", Color(1, 0.45, 0.4))
	box.add_child(error_label)
	# Back arrow, bottom-left.
	var bottom := HBoxContainer.new()
	bottom.alignment = BoxContainer.ALIGNMENT_BEGIN
	box.add_child(bottom)
	back_button = UiKit.dark_button("←", 28)
	back_button.custom_minimum_size = Vector2(72, 56)
	back_button.pressed.connect(_on_back_pressed)
	bottom.add_child(back_button)
	# Dec 16 polish: smooth fade-in + gentle gold twinkles over the
	# popup (capped, code-drawn, stops while hidden).
	PolishFx.fade_in(self)
	var vp := get_viewport_rect().size
	if vp.x <= 0.0:
		vp = Vector2(720, 1280)
	PolishFx.sparkles(self, Rect2(vp * Vector2(0.08, 0.22),
		vp * Vector2(0.84, 0.5)), PolishFx.GOLD, 12, 11)

func _segment_style(index: int, highlighted: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = SEGMENT_COLORS[index]
	# Continuous bar: only the two end cells carry rounded outer
	# corners; the inner cells are square so the strip reads as one.
	sb.corner_radius_top_left = 8 if index == 0 else 0
	sb.corner_radius_bottom_left = 8 if index == 0 else 0
	sb.corner_radius_top_right = 8 if index == SEGMENTS.size() - 1 else 0
	sb.corner_radius_bottom_right = 8 if index == SEGMENTS.size() - 1 else 0
	if highlighted:
		sb.set_border_width_all(4)
		sb.border_color = Color(1, 0.9, 0.3)
	else:
		sb.set_border_width_all(1)
		sb.border_color = Color(0, 0, 0, 0.45)
	return sb

func _highlight_segment(index: int) -> void:
	for i in range(segment_panels.size()):
		(segment_panels[i] as PanelContainer).add_theme_stylebox_override("panel", _segment_style(i, i == index))

# ------------------------------------------------------------ spin

func _on_collect_pressed() -> void:
	if state == "pending" or state == "granted":
		return
	error_label.text = ""
	if state == "landed":
		# Retry after a failed ad: the landed bonus stands, go
		# straight back to the ad.
		state = "pending"
		collect_button.text = "Pending..."
		collect_button.disabled = true
		back_button.disabled = true
		Ads.show_rewarded(REWARDED_REASON)
		return
	state = "pending"
	collect_button.text = "Pending..."
	collect_button.disabled = true
	back_button.disabled = true
	_start_spin()

func _start_spin() -> void:
	spinning = true
	_spin_target = randi_range(0, SEGMENTS.size() - 1)
	_spin_step = 0
	# Spin at least twice around, then stop exactly on the target.
	var dist := (_spin_target - _spin_highlight + SEGMENTS.size() * 3) % SEGMENTS.size()
	_spin_steps_total = 14 + dist
	_spin_timer = Timer.new()
	_spin_timer.wait_time = 0.09
	_spin_timer.timeout.connect(_on_spin_tick)
	add_child(_spin_timer)
	_spin_timer.start()

func _on_spin_tick() -> void:
	_spin_step += 1
	_spin_highlight = (_spin_highlight + 1) % SEGMENTS.size()
	_highlight_segment(_spin_highlight)
	if _spin_step > _spin_steps_total - 5:
		_spin_timer.wait_time = 0.18
	if _spin_step >= _spin_steps_total:
		_spin_timer.stop()
		_spin_timer.queue_free()
		_spin_timer = null
		spinning = false
		_land_on(_spin_target, true)

## Land the spinner on a segment. show_ad=true (the real flow) opens
## the rewarded ad right after landing; tests pass false and drive
## on_ad_earned / on_ad_failed themselves.
func _land_on(index: int, show_ad: bool) -> void:
	landed_index = index
	landed_pct = SEGMENTS[index]
	bonus_coins = bonus_for_pot(pot, landed_pct)
	_spin_highlight = index
	_highlight_segment(index)
	for i in range(pointer_labels.size()):
		(pointer_labels[i] as Label).text = "%" if i == index else ""
	bonus_value_label.text = "+◉ %d" % bonus_coins
	state = "landed"
	status_label.text = "Bonus ◉ %d — watch the ad to collect it!" % bonus_coins
	# Dec 16 polish: celebration burst where the wheel landed.
	if is_inside_tree() and collect_button != null:
		PolishFx.burst(self, collect_button.get_global_rect().get_center()
			- get_global_rect().position, PolishFx.GOLD, 22)
	if show_ad:
		Ads.show_rewarded(REWARDED_REASON)

## Test hook: land on a segment without opening an ad.
func land_on(index: int) -> void:
	if _spin_timer:
		_spin_timer.stop()
		_spin_timer.queue_free()
		_spin_timer = null
	spinning = false
	_land_on(index, false)

# ------------------------------------------------------------ ad result

## Called by Main when Ads.rewarded_earned fires for "coin_rewards".
## This is the ONLY place the bonus is granted — never without the ad.
func on_ad_earned(_simulated: bool) -> void:
	if state != "pending" and state != "landed":
		return
	granted_coins = bonus_coins
	Save.add_coins(granted_coins)
	state = "granted"
	collect_button.text = "Collected!"
	collect_button.disabled = true
	status_label.text = "Collected! +◉ %d coins!" % granted_coins
	# Dec 16 polish: bigger burst on the actual grant.
	if is_inside_tree() and collect_button != null:
		PolishFx.burst(self, collect_button.get_global_rect().get_center()
			- get_global_rect().position, PolishFx.GOLD, PolishFx.MAX_BURST)
	_close_timer = Timer.new()
	_close_timer.wait_time = 1.0
	_close_timer.one_shot = true
	_close_timer.timeout.connect(_emit_closed)
	add_child(_close_timer)
	_close_timer.start()

## Called by Main when Ads.rewarded_failed fires for "coin_rewards".
## No grant; the popup stays open, Collect retries, ← closes.
func on_ad_failed() -> void:
	if state != "pending" and state != "landed":
		return
	state = "landed"
	collect_button.text = "Collect"
	collect_button.disabled = false
	back_button.disabled = false
	error_label.text = "Ad failed to load — no coins granted. Try again or tap ← to close."

func _emit_closed() -> void:
	closed.emit()
	queue_free()

func _on_back_pressed() -> void:
	if state == "pending":
		return
	closed.emit()
	queue_free()
