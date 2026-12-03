class_name AdChrome
extends CanvasLayer

## Simulated-ad player chrome (v9 rewards). Shown ONLY for simulated
## ads on non-Android builds, from Ads._simulate_rewarded /
## Ads._simulate_interstitial. On real Android the AdMob SDK renders
## its own chrome — this never touches the real path.
##
## The overlay is a full-screen fake ad player: a clear close X that
## is ALWAYS visible (unlike the reference, which shows none), a skip
## arrow top-right that shows the countdown number until 5 s have
## passed and is tappable after that, mute + info icons bottom-left,
## a thin progress bar along the bottom, a numbered countdown badge
## in a corner, and a clear "SIMULATED TEST AD" label. Ad audio is
## game volume, never louder — simulated ads make no sound at all.

signal finished
signal closed_early

## Skip becomes tappable after this many seconds of ad play.
const SKIP_AFTER_SEC := 5.0

var duration_sec := 1.2
var elapsed := 0.0
var kind := "rewarded" # rewarded | interstitial
var muted := false
var is_done := false

var close_button: Button = null
var skip_button: Button = null
var mute_button: Button = null
var info_button: Button = null
var info_label: Label = null
var countdown_badge: Label = null
var progress_bar: ProgressBar = null
var simulated_label: Label = null
var _ad_body: PanelContainer = null

## Build the overlay for an ad of duration_sec. Call after add_child.
func show_ad(p_duration_sec: float, p_kind: String = "rewarded") -> void:
	duration_sec = maxf(0.5, p_duration_sec)
	kind = p_kind
	layer = 100
	var root := Control.new()
	# UiKit.full_rect, not set_anchors_preset: the preset preserves
	# the zero size on runtime-created screens (see UiKit).
	UiKit.full_rect(root)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.05, 0.08)
	UiKit.full_rect(bg)
	root.add_child(bg)
	# Fake ad creative: our own flat art, no copied assets.
	_ad_body = PanelContainer.new()
	_ad_body.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ad_body.offset_left = 60
	_ad_body.offset_right = -60
	_ad_body.offset_top = 180
	_ad_body.offset_bottom = -180
	_ad_body.add_theme_stylebox_override("panel", UiKit.panel_style(Color(0.16, 0.28, 0.45), Color(0.9, 0.75, 0.3), 20, 3))
	root.add_child(_ad_body)
	var body_label := UiKit.title_label("TEST AD", 48)
	body_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_ad_body.add_child(body_label)
	# "SIMULATED TEST AD" — unmissable, top centre.
	simulated_label = UiKit.title_label("SIMULATED TEST AD", 30)
	simulated_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	simulated_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	simulated_label.offset_top = 60
	simulated_label.offset_left = -300
	simulated_label.offset_right = 300
	simulated_label.offset_bottom = 110
	simulated_label.add_theme_color_override("font_color", Color(1, 0.85, 0.3))
	root.add_child(simulated_label)
	# Close X — ALWAYS visible, top-left.
	close_button = Button.new()
	close_button.text = "✕"
	close_button.add_theme_font_size_override("font_size", 34)
	close_button.custom_minimum_size = Vector2(64, 64)
	close_button.set_anchors_preset(Control.PRESET_TOP_LEFT)
	close_button.offset_left = 16
	close_button.offset_top = 16
	close_button.pressed.connect(_on_close_pressed)
	root.add_child(close_button)
	# Skip arrow — top-right. Shows the countdown number until the
	# skip gate opens, then becomes a tappable "Skip →".
	skip_button = Button.new()
	skip_button.add_theme_font_size_override("font_size", 26)
	skip_button.custom_minimum_size = Vector2(110, 64)
	skip_button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	skip_button.offset_left = -126
	skip_button.offset_top = 16
	skip_button.offset_right = -16
	skip_button.disabled = true
	skip_button.pressed.connect(_on_skip_pressed)
	root.add_child(skip_button)
	# Mute + info — bottom-left.
	mute_button = Button.new()
	mute_button.text = "♪"
	mute_button.add_theme_font_size_override("font_size", 30)
	mute_button.custom_minimum_size = Vector2(64, 64)
	mute_button.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	mute_button.offset_left = 16
	mute_button.offset_top = -80
	mute_button.offset_bottom = -16
	mute_button.pressed.connect(_on_mute_pressed)
	root.add_child(mute_button)
	info_button = Button.new()
	info_button.text = "i"
	info_button.add_theme_font_size_override("font_size", 30)
	info_button.custom_minimum_size = Vector2(64, 64)
	info_button.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	info_button.offset_left = 96
	info_button.offset_top = -80
	info_button.offset_bottom = -16
	info_button.pressed.connect(_on_info_pressed)
	root.add_child(info_button)
	info_label = UiKit.body_label("Simulated test ad — no real advertiser, no real ad was shown.", 20)
	info_label.visible = false
	info_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	info_label.offset_left = 16
	info_label.offset_top = -140
	info_label.offset_right = 700
	info_label.offset_bottom = -90
	root.add_child(info_label)
	# Countdown badge — bottom-right corner.
	countdown_badge = UiKit.body_label("", 24)
	countdown_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	countdown_badge.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	countdown_badge.offset_left = -220
	countdown_badge.offset_top = -80
	countdown_badge.offset_right = -16
	countdown_badge.offset_bottom = -16
	root.add_child(countdown_badge)
	# Thin progress bar along the bottom — gold fill on a dark track
	# so it reads against the near-black background.
	progress_bar = ProgressBar.new()
	progress_bar.min_value = 0.0
	progress_bar.max_value = 1.0
	progress_bar.value = 0.0
	progress_bar.show_percentage = false
	progress_bar.custom_minimum_size = Vector2(0, 10)
	progress_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	progress_bar.offset_top = -10
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.25, 0.25, 0.28)
	progress_bar.add_theme_stylebox_override("background", track)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.95, 0.76, 0.28)
	progress_bar.add_theme_stylebox_override("fill", fill)
	root.add_child(progress_bar)
	_update_chrome()

func _process(delta: float) -> void:
	advance(delta)

## Advance the ad clock by dt seconds (called by _process; tests call
## it directly for deterministic checks). Updates the progress bar,
## the countdown badge, the skip gate, and finishes the ad at the end.
func advance(dt: float) -> void:
	if is_done:
		return
	elapsed += dt
	_update_chrome()
	if elapsed >= duration_sec:
		_finish()

func _update_chrome() -> void:
	if progress_bar == null:
		return
	progress_bar.value = clampf(elapsed / duration_sec, 0.0, 1.0)
	var remain := maxi(0, int(ceil(duration_sec - elapsed)))
	countdown_badge.text = "Ad ends in %ds" % remain
	var skip_left := SKIP_AFTER_SEC - elapsed
	if skip_left > 0.0:
		skip_button.disabled = true
		skip_button.text = "→ %ds" % int(ceil(skip_left))
	else:
		skip_button.disabled = false
		skip_button.text = "Skip →"

## Skip is tappable only after SKIP_AFTER_SEC of play.
func skip_available() -> bool:
	return elapsed >= SKIP_AFTER_SEC

## Simulated ads make no sound — the mute button only flips the flag
## (and its look) so the chrome behaves like a real player.
func _on_mute_pressed() -> void:
	muted = not muted
	mute_button.text = "♪̸" if muted else "♪"
	mute_button.modulate = Color(1, 1, 1, 0.5) if muted else Color(1, 1, 1, 1)

func _on_info_pressed() -> void:
	info_label.visible = not info_label.visible

func _on_close_pressed() -> void:
	if is_done:
		return
	is_done = true
	closed_early.emit()
	queue_free()

func _on_skip_pressed() -> void:
	if is_done or not skip_available():
		return
	is_done = true
	closed_early.emit()
	queue_free()

func _finish() -> void:
	if is_done:
		return
	is_done = true
	finished.emit()
	queue_free()
