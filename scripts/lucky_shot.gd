class_name LuckyShot
extends Control

## Lucky Shot (v10-lucky). One FREE spin of our own prize wheel every
## day — real coins AND gems, no ad, no real money. Our own reward
## table (2000 coins / 2 gems / 5000 / 8000 / 12000 coins, Dec 12), our own
## code-drawn wheel (coloured wedges + prize values, no copied art),
## one free shot per 24 hours with a real cooldown and a visible
## countdown.
##
## Rules (static, unit-tested): is_ready() is true when 24 h have
## passed since the last spin (or never spun); claim() grants the
## landed reward through Save.add_coins / Save.add_gems exactly once
## per period and returns {"coins": 0, "gems": 0} when the shot is not
## ready — a second claim inside the cooldown pays nothing. State
## lives in Save.last_lucky_spin_at / Save.lucky_spins_claimed (the
## `# v10-lucky` block in save_data.gd).
##
## The popup: SPIN starts a real tweened spin that lands on the drawn
## target wedge; the grant happens on landing, once (state guard).
## While cooling down the wheel still opens — SPIN disabled, countdown
## ticking once a second — so the state is always honest.
## v10.4 NEON (reference lucky-shot.png): neon wedge colours
## (gold/blue/purple/green/red), gold #FFD978 ring + blue inner ring,
## gold pointer, gold SPIN button.

signal closed
signal ad_requested

# Our own reward table: one prize per wedge, {"coins": n, "gems": m}.
# Never the reference's numbers. Gems are the scarce free earn.
# Dec 12 (boss): free gems 15-20/month. Gem wedge (2 gems) lands
# ~1 spin in 5, daily spin => ~18 gems/month. Coins small, sure.
const REWARDS := [
	{"coins": 2000, "gems": 0},
	{"coins": 0, "gems": 2},
	{"coins": 5000, "gems": 0},
	{"coins": 8000, "gems": 0},
	{"coins": 12000, "gems": 0},
]
const COOLDOWN_SECONDS := 86400 # one free shot per 24 h
const SPIN_TURNS := 5 # full turns before the wheel settles on its wedge

## Our own code-drawn prize wheel: five coloured wedges with prize
## values, a gold rim and a hub. No copied art, no textures.
class WheelView:
	extends Control
	const WEDGE_COLORS := [
		Color(1.0, 0.788, 0.290), # gold #FFC94A
		Color(0.086, 0.549, 1.0), # blue #168CFF
		Color(0.62, 0.10, 0.16), # royal red (Dec 16: no purple)
		Color(0.0, 0.722, 0.471), # green #00B978
		Color(0.902, 0.153, 0.345), # red #E62758
	]
	const STEP := TAU / 5.0
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	# The wheel spins by tweening this Control's `rotation` — the
	# drawn wedges rotate with it, but the LABELS must not: a label
	# is only readable when its SCREEN rotation is upright, and the
	# screen rotation is the local rotation plus this Control's
	# rotation. Re-draw whenever the transform changes so _draw can
	# re-derive each label from its current screen angle.
	func _notification(what: int) -> void:
		if what == NOTIFICATION_TRANSFORM_CHANGED:
			queue_redraw()
	func _draw() -> void:
		var font := preload("res://art/royal/Cinzel-Bold.ttf")
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.5 - 4.0
		for i in range(LuckyShot.REWARDS.size()):
			var a0 := -PI / 2.0 + i * STEP + 0.02
			var a1 := -PI / 2.0 + (i + 1) * STEP - 0.02
			var pts := PackedVector2Array([c])
			for k in range(17):
				var a := lerpf(a0, a1, float(k) / 16.0)
				pts.append(c + Vector2(cos(a), sin(a)) * r)
			draw_colored_polygon(pts, WEDGE_COLORS[i])
			draw_arc(c, r, a0, a1, 16, Color(1.0, 0.851, 0.471), 4.0) # #FFD978 gold ring
			draw_arc(c, r - 9.0, a0, a1, 16, Color(0.086, 0.549, 1.0), 3.0) # blue inner ring
			var am := (a0 + a1) * 0.5
			var tp := c + Vector2(cos(am), sin(am)) * r * 0.62
			# Look pass (v10.1): wedge labels must stay readable at
			# EVERY wheel position, not just at rest — the first fix
			# flipped them in wheel space, so the landed wedge (the
			# one under the pointer, the one the result screen
			# spotlights) came out upside-down ("0S2" for 250). The
			# flip is computed from the wedge's SCREEN mid-angle
			# (am + this Control's rotation) and the Control's
			# rotation is subtracted back out, so the drawn label
			# lands upright on screen at rest, mid-spin and landed.
			draw_set_transform(tp, LuckyShot.label_rotation_for_mid_angle(am + rotation) - rotation, Vector2.ONE)
			var txt := LuckyShot.prize_text(LuckyShot.REWARDS[i])
			var w := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 24).x
			draw_string_outline(font, Vector2(-w / 2.0, 8), txt, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 24, 5, Color(0.14, 0.04, 0.01, 0.92))
			draw_string(font, Vector2(-w / 2.0, 8), txt, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 24, Color.WHITE)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		# Hub: dark disc, gold ring, gold coin.
		draw_circle(c, r * 0.30, Color(0.45, 0.28, 0.05))
		draw_arc(c, r * 0.30, 0, TAU, 32, Color(0.95, 0.80, 0.30), 4.0)
		draw_circle(c, r * 0.17, Color(0.72, 0.52, 0.14))
		draw_circle(c, r * 0.14, Color(0.95, 0.76, 0.28))

# ------------------------------------------------------------ pure rules

## True when a free shot is available right now (never spun, or the
## 24 h cooldown has passed). Pure over (last_spin_at, now).
static func is_ready_at(last_spin_at: int, now: int) -> bool:
	if last_spin_at <= 0:
		return true
	return now - last_spin_at >= COOLDOWN_SECONDS

static func is_ready() -> bool:
	return is_ready_at(Save.last_lucky_spin_at, int(Time.get_unix_time_from_system()))

## Seconds until the next free shot (0 when ready). Pure.
static func seconds_left_at(last_spin_at: int, now: int) -> int:
	if last_spin_at <= 0:
		return 0
	return maxi(0, last_spin_at + COOLDOWN_SECONDS - now)

static func seconds_left() -> int:
	return seconds_left_at(Save.last_lucky_spin_at, int(Time.get_unix_time_from_system()))

## Prize for a wedge index (clamped — a bad index still pays a real
## table prize, never empty and never outside the table).
static func reward_for_index(index: int) -> Dictionary:
	return REWARDS[clampi(index, 0, REWARDS.size() - 1)]

## Display text for one prize: "◉ 150" for coins, "◆ 5" for gems.
static func prize_text(prize: Dictionary) -> String:
	if int(prize.get("gems", 0)) > 0:
		return "%d GEMS" % int(prize["gems"])
	return "%d COINS" % int(prize["coins"])

## HH:MM:SS for a countdown (same shape as the home tile countdown).
static func format_countdown(total_sec: int) -> String:
	var t := maxi(0, total_sec)
	return "%02d:%02d:%02d" % [t / 3600, (t % 3600) / 60, t % 60]

## Claim the landed wedge: records the spin (last time + count) and
## grants the reward through the existing coin/gem paths. Returns the
## prize granted ({"coins": 0, "gems": 0} when the shot is not ready —
## a second claim inside the cooldown pays nothing). The record and
## the grant happen together, so a claim can never pay twice.
static func claim(index: int) -> Dictionary:
	if not is_ready():
		return {"coins": 0, "gems": 0}
	var reward := reward_for_index(index)
	Save.last_lucky_spin_at = int(Time.get_unix_time_from_system())
	Save.lucky_spins_claimed += 1
	Save.add_coins(int(reward["coins"]))
	Save.add_gems(int(reward["gems"]))
	return reward

# ------------------------------------------------------------ popup state

var state := "idle" # idle | spinning | cooling | granted
var landed_index := -1
var granted_coins := 0
var granted_gems := 0

var wheel: WheelView = null
var spin_button: Button = null
var back_button: Button = null
var status_label: Label = null
var result_label: Label = null
var balance_label: Label = null

var _spin_tween: Tween = null
var _spin_target := -1
var _tick_timer: Timer = null

func setup() -> void:
	UiKit.full_rect(self)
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
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	# v10.1: the wheel screen carries the shared orange ribbon header.
	box.add_child(UiKit.ribbon_header("Lucky Shot", 34))
	var sub := UiKit.body_label("One free spin every day! Win COINS or 2 GEMS. Gems also come on Daily Bonus day 5.", 20)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(sub)
	# Gold pointer above the wheel (the wedge under it wins).
	var pointer := UiKit.title_label("▼", 34)
	pointer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pointer.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	box.add_child(pointer)
	var wheel_wrap := CenterContainer.new()
	box.add_child(wheel_wrap)
	wheel = WheelView.new()
	wheel.custom_minimum_size = Vector2(300, 300)
	wheel_wrap.add_child(wheel)
	status_label = UiKit.body_label("", 22)
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(status_label)
	result_label = UiKit.title_label("", 30)
	result_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_label.add_theme_color_override("font_color", Color(1, 0.85, 0.3))
	box.add_child(result_label)
	var spin_row := CenterContainer.new()
	box.add_child(spin_row)
	spin_button = UiKit.gold_button("SPIN — FREE", 28)
	spin_button.custom_minimum_size = Vector2(320, 68)
	spin_button.pressed.connect(_on_spin_pressed)
	spin_row.add_child(spin_button)
	balance_label = UiKit.body_label("Balance: ◉ %d · ◆ %d" % [Save.coins, Save.gems], 20)
	balance_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(balance_label)
	var bottom := HBoxContainer.new()
	bottom.alignment = BoxContainer.ALIGNMENT_BEGIN
	box.add_child(bottom)
	back_button = UiKit.dark_button("←", 28)
	back_button.custom_minimum_size = Vector2(72, 56)
	back_button.pressed.connect(_on_back_pressed)
	bottom.add_child(back_button)
	_refresh_state()
	if not is_ready():
		# Cooling down: tick the countdown once a second.
		_tick_timer = Timer.new()
		_tick_timer.wait_time = 1.0
		_tick_timer.autostart = true
		_tick_timer.timeout.connect(_on_tick)
		add_child(_tick_timer)

func _refresh_state() -> void:
	if is_ready():
		state = "idle"
		status_label.text = "Your free shot is ready — spin the wheel!"
		spin_button.disabled = false
		spin_button.text = "SPIN — FREE"
	else:
		state = "cooling"
		status_label.text = "Next free shot in %s" % format_countdown(seconds_left())
		spin_button.disabled = true
		spin_button.text = "COME BACK LATER"

func _on_tick() -> void:
	if state != "cooling":
		return
	if is_ready():
		_refresh_state()
		if _tick_timer:
			_tick_timer.stop()
			_tick_timer.queue_free()
			_tick_timer = null
		return
	status_label.text = "Next free shot in %s" % format_countdown(seconds_left())

## Wheel-label rotation for a wedge whose centre sits at `mid_angle`
## (radians, SCREEN space — the angle the wedge is actually seen at):
## the radial rotation, flipped by half a turn when it would read
## upside-down. Pure — unit-tested (the bottom wedge at rest and the
## landed wedge under the pointer must both come back upright, never
## PI). The wheel calls it with (am + rotation) and subtracts the
## Control's rotation back out (see WheelView._draw).
static func label_rotation_for_mid_angle(mid_angle: float) -> float:
	var rot := mid_angle + PI / 2.0
	if cos(rot) < 0.0:
		rot += PI
	return rot

## Wheel rotation (radians) that puts wedge `index` under the top
## pointer. Wedge i is centred at -90° + (i + 0.5) * 72°.
static func rotation_for_index(index: int) -> float:
	var target := -float(index + 0.5) * TAU / float(REWARDS.size())
	return fposmod(target, TAU)

func _on_spin_pressed() -> void:
	if state != "idle" or not is_ready():
		return
	state = "spinning"
	spin_button.disabled = true
	spin_button.text = "SPINNING..."
	back_button.disabled = true
	status_label.text = "Good luck!"
	result_label.text = ""
	_spin_target = randi_range(0, REWARDS.size() - 1)
	# Rotation pivots on pivot_offset, which defaults to the top-left
	# corner — centre it first, or the spin swings the whole wheel
	# off-screen instead of turning it in place.
	_set_wheel_pivot()
	var base: float = floorf(wheel.rotation / TAU) * TAU
	var final_rotation: float = base + TAU * float(SPIN_TURNS) + rotation_for_index(_spin_target)
	_spin_tween = create_tween()
	_spin_tween.tween_property(wheel, "rotation", final_rotation, 2.4).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	_spin_tween.tween_callback(_on_spin_finished)

func _on_spin_finished() -> void:
	_spin_tween = null
	_land_on(_spin_target)

## Land on a wedge and claim it. show path only — tests call land_on().
func _land_on(index: int) -> void:
	if state == "granted":
		return # already paid — a second landing never pays twice
	landed_index = index
	_set_wheel_pivot()
	wheel.rotation = rotation_for_index(index)
	# Look pass (v10.1): the labels are derived from the screen angle
	# (see WheelView._draw) — re-draw now that the rotation is set,
	# so the landed wedge reads upright in the result.
	wheel.queue_redraw()
	granted_coins = 0
	granted_gems = 0
	var prize := claim(index)
	granted_coins = int(prize["coins"])
	granted_gems = int(prize["gems"])
	if granted_coins <= 0 and granted_gems <= 0:
		# The shot was used up between spin and landing (e.g. the day
		# rolled over mid-spin in a test) — say so, pay nothing.
		state = "cooling"
		status_label.text = "That free shot is already used — next one in %s" % format_countdown(seconds_left())
		spin_button.disabled = true
		spin_button.text = "COME BACK LATER"
		back_button.disabled = false
		return
	state = "granted"
	if granted_gems > 0:
		result_label.text = "+◆ %d gems!" % granted_gems
		status_label.text = "You won ◆ %d gems!" % granted_gems
	else:
		result_label.text = "+◉ %d coins!" % granted_coins
		status_label.text = "You won ◉ %d coins!" % granted_coins
	balance_label.text = "Balance: ◉ %d · ◆ %d" % [Save.coins, Save.gems]
	_celebrate()
	emit_signal("ad_requested")
	spin_button.disabled = true
	spin_button.text = "SPIN TOMORROW"
	back_button.disabled = false

## Centre the wheel's rotation pivot (Control rotation pivots on
## pivot_offset, top-left by default — without this the wheel swings
## off-screen instead of turning in place).
func _set_wheel_pivot() -> void:
	if wheel.size.x > 0.0 and wheel.size.y > 0.0:
		wheel.pivot_offset = wheel.size * 0.5
	else:
		wheel.pivot_offset = Vector2(150, 150)

## Test / render hook: land on a wedge at once, no tween.
func land_on(index: int) -> void:
	if state == "granted":
		return # already paid — a second landing never pays twice
	if _spin_tween:
		_spin_tween.kill()
		_spin_tween = null
	state = "idle" if is_ready() else "cooling"
	_spin_target = index
	_land_on(index)

func _on_back_pressed() -> void:
	if state == "spinning":
		return
	closed.emit()
	queue_free()

func _celebrate() -> void:
	var s := get_viewport_rect().size
	for side in [0.08, 0.92]:
		var p := CPUParticles2D.new()
		p.position = Vector2(s.x*side, s.y*0.95)
		p.amount = QualityManager.particle_amount(90) # v14.24 tier scale
		p.lifetime = 2.2
		p.one_shot = true
		p.explosiveness = 0.9
		p.direction = Vector2(0.35 if side < 0.5 else -0.35, -1)
		p.spread = 28.0
		p.initial_velocity_min = 650.0
		p.initial_velocity_max = 950.0
		p.gravity = Vector2(0, 700)
		p.scale_amount_min = 4.0
		p.scale_amount_max = 8.0
		p.color = Color(1, 0.85, 0.25)
		p.z_index = 99
		add_child(p)
		p.emitting = true
	var sfx = get_node_or_null("/root/Sfx")
	if sfx: sfx.win() # Dec 17 fix 4: sfx.play never existed (SCRIPT ERROR on every landing)
