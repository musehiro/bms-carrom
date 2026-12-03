class_name Chests
extends Control

## Victory chests (v9 rewards). On ANY match win a chest goes into one
## of 4 slots (Bronze only in v9). The chest screen shows the slots;
## tapping Start Unlocking starts a 10 s countdown; tapping the ready
## chest opens it for +50 coins — real coins from the chest, this IS
## the feature's reward. One chest per win, only if a slot is free; if
## all 4 slots are full no chest is awarded and the popup says so
## honestly. Chest art is ours — code-drawn (ChestIcon below), gold /
## bronze, never the reference's chest art.
##
## State lives in Save.chest_slots: Array of {tier, state, unlock_at}.
## tier is "Bronze"; state is "locked" | "unlocking" | "ready";
## unlock_at is the unix time the countdown ends (0 while locked).
## The static functions are the rules (unit-tested); the Control part
## is the popup Main shows after a win.

signal closed

const MAX_SLOTS := 4
const UNLOCK_SECONDS := 10
const CHEST_REWARD := 50
const TIERS := ["Bronze"]

# ------------------------------------------------------------ slot rules

## Slots as stored (normalised on load/save by Save).
static func slots() -> Array:
	return Save.chest_slots

static func free_slots() -> int:
	return maxi(0, MAX_SLOTS - Save.chest_slots.size())

static func is_full() -> bool:
	return Save.chest_slots.size() >= MAX_SLOTS

## True when the slot can be opened right now. An "unlocking" slot
## whose countdown has passed counts as ready (the popup's refresh
## flips it to "ready" and persists it).
static func is_ready(slot: Dictionary) -> bool:
	var state := String(slot.get("state", ""))
	if state == "ready":
		return true
	if state == "unlocking":
		return int(Time.get_unix_time_from_system()) >= int(slot.get("unlock_at", 0))
	return false

## Flip every "unlocking" slot whose countdown has passed to "ready".
## Returns true when anything changed (and was saved).
static func refresh_ready() -> bool:
	var changed := false
	for slot in Save.chest_slots:
		if String(slot.get("state", "")) == "unlocking" and is_ready(slot):
			slot["state"] = "ready"
			changed = true
	if changed:
		Save.save()
	return changed

## Award one chest for a match win. Returns false (no chest) when all
## 4 slots are full — the caller must say so honestly.
static func award_win() -> bool:
	if is_full():
		return false
	Save.chest_slots.append({"tier": "Bronze", "state": "locked", "unlock_at": 0})
	Save.save()
	return true

## Start the 10 s unlock countdown on a locked slot. False when the
## slot is not locked (already unlocking / ready / out of range).
static func start_unlock(index: int) -> bool:
	if index < 0 or index >= Save.chest_slots.size():
		return false
	var slot: Dictionary = Save.chest_slots[index]
	if String(slot.get("state", "")) != "locked":
		return false
	slot["state"] = "unlocking"
	slot["unlock_at"] = int(Time.get_unix_time_from_system()) + UNLOCK_SECONDS
	Save.save()
	return true

## Seconds left on an unlocking slot's countdown (0 when not unlocking
## or already done).
static func unlock_seconds_left(index: int) -> int:
	if index < 0 or index >= Save.chest_slots.size():
		return 0
	var slot: Dictionary = Save.chest_slots[index]
	if String(slot.get("state", "")) != "unlocking":
		return 0
	return maxi(0, int(slot.get("unlock_at", 0)) - int(Time.get_unix_time_from_system()))

## Open a ready chest: the slot clears and +50 coins are granted.
## Returns the coins granted (0 when the chest is not ready — opening
## early never pays).
static func open_chest(index: int) -> int:
	if index < 0 or index >= Save.chest_slots.size():
		return 0
	var slot: Dictionary = Save.chest_slots[index]
	if not is_ready(slot):
		return 0
	Save.chest_slots.remove_at(index)
	Save.add_coins(CHEST_REWARD)
	Save.save()
	return CHEST_REWARD

# ------------------------------------------------------------ chest art
## Our own code-drawn chest: bronze body + dome lid, gold band and
## lock. No copied art, no reference image.

class ChestIcon:
	extends Control
	var state := "locked" # locked | unlocking | ready | empty
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		# Look pass (v10.1): an empty slot used to draw the same dimmed
		# chest + padlock as an occupied one, so all four slots read as
		# full. An empty slot now draws only a faint gold outline
		# (no chest) — like the reference's "Chest Slot".
		if state == "empty":
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(0, 0, 0, 0)
			sb.border_color = Color(0.83, 0.69, 0.22, 0.45)
			sb.set_border_width_all(2)
			sb.set_corner_radius_all(14)
			sb.draw_center = false
			draw_style_box(sb, Rect2(Vector2(4, 4), size - Vector2(8, 8)))
			return
		var w := size.x
		var h := size.y
		var bronze := Color(0.62, 0.42, 0.22)
		var bronze_dark := Color(0.45, 0.28, 0.13)
		var gold := Color(0.95, 0.76, 0.28)
		var cx := w * 0.5
		# Dome lid.
		# Look pass (v10.1): the dome lid read as a safe / igloo, not
		# a chest. A trapezoid lid (narrower at the top, slanted
		# sides) + a front panel reads as a chest from the front.
		var lid_top := w * 0.30
		var lid_bot := w - 16.0
		draw_colored_polygon(PackedVector2Array([
			Vector2(cx - lid_top * 0.5, h * 0.10), Vector2(cx + lid_top * 0.5, h * 0.10),
			Vector2(cx + lid_bot * 0.5, h * 0.48), Vector2(cx - lid_bot * 0.5, h * 0.48)]), bronze_dark)
		draw_rect(Rect2(8, h * 0.48, w - 16, h * 0.06), bronze_dark)
		# Body + a darker front panel, gold-trimmed.
		draw_rect(Rect2(8, h * 0.5, w - 16, h * 0.42), bronze)
		draw_rect(Rect2(cx - (w - 16.0) * 0.32, h * 0.56, (w - 16.0) * 0.64, h * 0.30), bronze_dark)
		draw_rect(Rect2(8, h * 0.5, w - 16, 4), gold)
		# Gold band + lock.
		draw_rect(Rect2(cx - 7, h * 0.30, 14, h * 0.58), gold)
		draw_circle(Vector2(cx, h * 0.62), 11, gold)
		draw_circle(Vector2(cx, h * 0.62), 5, Color(0.25, 0.16, 0.07))
		# Ready: a gold glow outline; locked: a grey padlock bar.
		if state == "ready":
			draw_rect(Rect2(3, 3, w - 6, h - 6), gold, false, 4)
		elif state == "locked":
			draw_rect(Rect2(cx - 16, h * 0.30, 32, 22), Color(0.75, 0.75, 0.78))
			draw_arc(Vector2(cx, h * 0.30), 12, PI, TAU, 12, Color(0.75, 0.75, 0.78), 4)

# ------------------------------------------------------------ the popup

var _just_awarded := false
var _slot_boxes: Array = [] # [{icon, status, action}]
var _notice_label: Label = null
var _status_label: Label = null
var _last_second := -1

## Build the popup. just_awarded is true when this win put a chest in
## a slot; false (slots were already full) shows the honest full note.
func setup(just_awarded: bool) -> void:
	_just_awarded = just_awarded
	# UiKit.full_rect, not set_anchors_preset: the preset preserves
	# the zero size on runtime-created screens (see UiKit).
	UiKit.full_rect(self)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.65)
	UiKit.full_rect(dim)
	add_child(dim)
	var center := CenterContainer.new()
	UiKit.full_rect(center)
	add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(620, 0)
	panel.add_theme_stylebox_override("panel", UiKit.window_panel_style())
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	panel.add_child(box)
	# v10.1: gold "Victory Chests" title on the shared orange ribbon,
	# like the video's gold-title chest screen.
	box.add_child(UiKit.ribbon_header("VICTORY CHESTS", 34))
	_notice_label = UiKit.body_label("", 22)
	_notice_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_notice_label)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	_slot_boxes.clear()
	for i in range(MAX_SLOTS):
		var slot_box := VBoxContainer.new()
		slot_box.custom_minimum_size = Vector2(140, 0)
		slot_box.add_theme_constant_override("separation", 6)
		row.add_child(slot_box)
		var icon := ChestIcon.new()
		icon.custom_minimum_size = Vector2(140, 120)
		slot_box.add_child(icon)
		var status := UiKit.body_label("", 20)
		status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		slot_box.add_child(status)
		var action := UiKit.gold_button("—", 16)
		action.custom_minimum_size = Vector2(140, 52)
		var idx := i
		action.pressed.connect(func() -> void: _on_slot_action(idx))
		slot_box.add_child(action)
		_slot_boxes.append({"icon": icon, "status": status, "action": action})
	_status_label = UiKit.body_label("", 22)
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_status_label)
	var close := UiKit.dark_button("CLOSE", 26)
	close.pressed.connect(_on_close)
	box.add_child(close)
	_refresh()

func _process(_delta: float) -> void:
	# Countdown text ticks once a second; refresh flips ready slots.
	var sec := int(Time.get_unix_time_from_system())
	if sec != _last_second:
		_last_second = sec
		_refresh()

func _refresh() -> void:
	if _slot_boxes.is_empty():
		return
	refresh_ready()
	if _just_awarded:
		# Look pass (v10.1): the old line wrapped with a lonely
		# "10s." on its own line — shorter, same facts.
		_notice_label.text = "A Bronze chest is yours! Unlocking takes %ds." % UNLOCK_SECONDS
	elif is_full():
		_notice_label.text = "Chest slots are full — no chest this time. Open a chest to make room!"
	else:
		_notice_label.text = "Win matches to earn chests. Open them for +◉ %d coins each." % CHEST_REWARD
	for i in range(MAX_SLOTS):
		var ui: Dictionary = _slot_boxes[i]
		var icon: ChestIcon = ui["icon"]
		var status: Label = ui["status"]
		var action: Button = ui["action"]
		if i >= Save.chest_slots.size():
			icon.state = "empty"
			icon.modulate = Color(1, 1, 1, 1)
			status.text = "Empty slot"
			action.text = "—"
			action.disabled = true
			icon.queue_redraw()
			continue
		icon.modulate = Color(1, 1, 1, 1)
		var slot: Dictionary = Save.chest_slots[i]
		var state := String(slot.get("state", ""))
		icon.state = state
		if state == "locked":
			status.text = "Bronze chest"
			action.text = "Start Unlocking"
			action.disabled = false
		elif state == "unlocking":
			var left := unlock_seconds_left(i)
			status.text = "%d:%02d left" % [left / 60, left % 60]
			action.text = "Unlocking…"
			action.disabled = true
		else:
			status.text = "Ready to open!"
			action.text = "OPEN  +◉ %d" % CHEST_REWARD
			action.disabled = false
		icon.queue_redraw()

func _on_slot_action(index: int) -> void:
	if index < 0 or index >= Save.chest_slots.size():
		return
	var slot: Dictionary = Save.chest_slots[index]
	if String(slot.get("state", "")) == "locked":
		if start_unlock(index):
			_status_label.text = "Unlocking started — back in %d seconds!" % UNLOCK_SECONDS
	elif is_ready(slot):
		var granted := open_chest(index)
		if granted > 0:
			_status_label.text = "Chest opened! +◉ %d coins!" % granted
			_just_awarded = false
		else:
			_status_label.text = "Not ready yet — wait for the countdown."
	_refresh()

func _on_close() -> void:
	closed.emit()
	queue_free()
