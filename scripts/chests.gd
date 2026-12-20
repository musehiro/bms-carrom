class_name Chests
extends Control

## Victory chests (v9 rewards). On ANY match win a chest goes into one
## of 4 slots (Bronze only in v9). The chest screen shows the slots;
## tapping Start Unlocking starts a 10 s countdown; taking the ready
## chest's reward (+50 coins) FIRST plays a rewarded ad (Dec 19,
## user screenshot 6570) — the coins are granted only after the ad
## completes; a skipped/failed/early-closed ad grants nothing and
## the chest stays ready to claim. Guests watch too (Ads gate).
## One chest per win, only if a slot is free; if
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
## Rewarded-ad reason for taking a chest reward. Main must NOT pay
## the ad ladder for this reason — the popup grants exactly the
## chest reward, once, and only when the ad earns.
const REWARDED_REASON := "victory_chest"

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
## early never pays). The popup calls this ONLY after the rewarded
## ad earns (Dec 19); it is not a tap-to-take path any more.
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

## Dec 15 night (user): the purple/pink ribbon banner is GONE.
## Title sits centred inside his own ornate red/gold banner
## element (art/world_tour/banner_title.png); slots are his ornate
## card frame with his chest element inside; action buttons are
## his gold price button; CLOSE is his red banner button. Text
## centred inside its window, nothing plain or floating.

const TITLE_BANNER := preload("res://art/world_tour/banner_title.png")
const CHEST_TEX := preload("res://art/royal/vs_chest.png")
const LOCK_TEX := preload("res://art/world_tour/lock_gold.png")

var _just_awarded := false
var _slot_boxes: Array = [] # [{icon, chest, lock, status, action}]
var _notice_label: Label = null
var _status_label: Label = null
var _close_button: Button = null
var _last_second := -1
# Dec 19 chest ad gate: one rewarded ad at a time for the pending
# slot; every slot button + CLOSE are disabled while it runs, so a
# re-tap, another slot, or closing mid-ad can never double-credit
# or lose the reward. Settled only by Ads earned/failed (or the
# no-start watchdog) — a stale outcome after settling is ignored.
var _ad_busy := false
var _ad_started := false
var _pending_index := -1

## Build the popup. just_awarded is true when this win put a chest in
## a slot; false (slots were already full) shows the honest full note.
func setup(just_awarded: bool) -> void:
	_just_awarded = just_awarded
	UiKit.full_rect(self)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.65)
	UiKit.full_rect(dim)
	add_child(dim)
	var center := CenterContainer.new()
	UiKit.full_rect(center)
	add_child(center)
	var vp := get_viewport_rect().size
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(minf(648.0, vp.x - 36.0), 0)
	panel.add_theme_stylebox_override("panel", UiKit.window_panel_style())
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	# His ornate banner element with VICTORY CHESTS centred inside.
	var title_holder := Control.new()
	title_holder.custom_minimum_size = Vector2(0, 138)
	title_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(title_holder)
	var banner_w := minf(480.0, vp.x - 150.0)
	var banner := TextureRect.new()
	banner.texture = TITLE_BANNER
	banner.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	banner.stretch_mode = TextureRect.STRETCH_SCALE
	banner.size = Vector2(banner_w, banner_w / 3.0)
	banner.set_anchors_preset(Control.PRESET_CENTER)
	banner.position = Vector2(-banner_w * 0.5, -banner_w / 6.0)
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_holder.add_child(banner)
	var title := RoyalUi.label("VICTORY CHESTS", 38, RoyalUi.GOLD_LIGHT)
	title.name = "RibbonTitle"
	title.set_anchors_preset(Control.PRESET_FULL_RECT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title_holder.add_child(title)
	_notice_label = RoyalUi.label("", 21, RoyalUi.CREAM)
	_notice_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_notice_label)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	_slot_boxes.clear()
	for i in range(MAX_SLOTS):
		var slot_box := VBoxContainer.new()
		slot_box.custom_minimum_size = Vector2(142, 0)
		slot_box.add_theme_constant_override("separation", 6)
		row.add_child(slot_box)
		# His ornate card frame as the slot window.
		var frame := Panel.new()
		frame.custom_minimum_size = Vector2(142, 134)
		frame.add_theme_stylebox_override("panel",
			RoyalUi.tex_style(RoyalUi.CARD_FRAME_TEX, 110.0, 110.0, 10.0))
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot_box.add_child(frame)
		var chest := TextureRect.new()
		chest.texture = CHEST_TEX
		chest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		chest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		chest.position = Vector2(19, 14)
		chest.size = Vector2(104, 106)
		chest.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(chest)
		var lock := TextureRect.new()
		lock.texture = LOCK_TEX
		lock.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		lock.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		lock.position = Vector2(51, 62)
		lock.size = Vector2(40, 56)
		lock.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lock.visible = false
		frame.add_child(lock)
		var status := RoyalUi.label("", 17, RoyalUi.CREAM)
		status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		# Dec 17 popup-width audit: slot text wraps inside its
		# 142 slot instead of widening the row/panel.
		status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		slot_box.add_child(status)
		# 13, not 16: "START UNLOCKING" must sit inside the
		# ornate button's plate in a 142-wide slot (Dec 17).
		var action := RoyalUi.button("—", 13, RoyalUi.GREEN)
		action.custom_minimum_size = Vector2(142, 56)
		var idx := i
		action.pressed.connect(func() -> void: _on_slot_action(idx))
		slot_box.add_child(action)
		_slot_boxes.append({"icon": frame, "chest": chest, "lock": lock,
			"status": status, "action": action})
	_status_label = RoyalUi.label("", 21, RoyalUi.GOLD_LIGHT)
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_status_label)
	var close := RoyalUi.button("CLOSE", 28, RoyalUi.DEEP_RED)
	close.custom_minimum_size = Vector2(0, 78)
	close.pressed.connect(_on_close)
	box.add_child(close)
	_close_button = close
	# Dec 19 chest ad gate: handlers connected ONCE here, before any
	# ad request (a guest failure can arrive synchronously inside
	# show_rewarded — connect-after would lose it and wedge busy).
	if not Ads.rewarded_started.is_connected(_on_chest_ad_started):
		Ads.rewarded_started.connect(_on_chest_ad_started)
	if not Ads.rewarded_earned.is_connected(_on_chest_ad_earned):
		Ads.rewarded_earned.connect(_on_chest_ad_earned)
	if not Ads.rewarded_failed.is_connected(_on_chest_ad_failed):
		Ads.rewarded_failed.connect(_on_chest_ad_failed)
	_refresh()
	RoyalUi.animate_in(box)
	# Dec 16 polish: gold twinkles over the chest panel (capped).
	PolishFx.sparkles(self, Rect2(vp * Vector2(0.06, 0.24),
		vp * Vector2(0.88, 0.42)), PolishFx.GOLD, 12, 23)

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
		_notice_label.text = "A Bronze chest is yours! Unlocking takes %ds." % UNLOCK_SECONDS
	elif is_full():
		_notice_label.text = "Chest slots are full — no chest this time. Open a chest to make room!"
	else:
		_notice_label.text = "Win matches to earn chests. Watch an ad to open one for +◉ %d coins." % CHEST_REWARD
	if _close_button != null and is_instance_valid(_close_button):
		_close_button.disabled = _ad_busy
	for i in range(MAX_SLOTS):
		var ui: Dictionary = _slot_boxes[i]
		var chest: TextureRect = ui["chest"]
		var lock: TextureRect = ui["lock"]
		var status: Label = ui["status"]
		var action: Button = ui["action"]
		if i >= Save.chest_slots.size():
			chest.visible = false
			lock.visible = false
			status.text = "Empty slot"
			action.text = "—"
			action.disabled = true
			continue
		var slot: Dictionary = Save.chest_slots[i]
		var state := String(slot.get("state", ""))
		chest.visible = true
		chest.modulate = Color(1, 1, 1, 1)
		lock.visible = state == "locked"
		if state == "locked":
			status.text = "Bronze chest"
			action.text = "Start Unlocking"
			action.disabled = _ad_busy
		elif state == "unlocking":
			var left := unlock_seconds_left(i)
			status.text = "%d:%02d left" % [left / 60, left % 60]
			action.text = "Unlocking…"
			action.disabled = true
		elif _ad_busy and i == _pending_index:
			# This chest's ad is loading/playing — reward only
			# after it finishes; nothing here is tappable.
			status.text = "Ad playing…" if _ad_started else "Loading ad…"
			action.text = "WATCH AD  +◉ %d" % CHEST_REWARD
			action.disabled = true
		else:
			status.text = "Ready to open!"
			action.text = "WATCH AD  +◉ %d" % CHEST_REWARD
			action.disabled = _ad_busy

func _on_slot_action(index: int) -> void:
	# Every chest/reward entry point on this screen is a slot
	# button, and they all funnel through here — the ad gate below
	# covers all four slots, not just one button.
	if _ad_busy:
		return
	if index < 0 or index >= Save.chest_slots.size():
		return
	var slot: Dictionary = Save.chest_slots[index]
	if String(slot.get("state", "")) == "locked":
		if start_unlock(index):
			_status_label.text = "Unlocking started — back in %d seconds!" % UNLOCK_SECONDS
	elif is_ready(slot):
		# Dec 19 (user): taking the chest reward plays an ad
		# FIRST. Nothing is granted here — see _on_chest_ad_earned.
		_request_chest_ad(index)
		return
	else:
		_status_label.text = "Not ready yet — wait for the countdown."
	_refresh()

## Start the rewarded ad for a ready chest. Real test ad first;
## the labelled simulated fallback is Ads' established no-fill /
## non-Android path. Guests watch too (Ads._ads_allowed).
func _request_chest_ad(index: int) -> void:
	_ad_busy = true
	_ad_started = false
	_pending_index = index
	_status_label.text = "Watch the ad to open your chest — +◉ %d coins after it finishes." % CHEST_REWARD
	_refresh()
	Ads.show_rewarded(REWARDED_REASON)
	# Watchdog: Ads settles every request (earned/failed, simulated
	# fallback on no-fill), but if no ad even STARTS in 15 s, settle
	# as failed ourselves — chest stays claimable, never wedged.
	get_tree().create_timer(15.0).timeout.connect(func() -> void:
		if is_instance_valid(self) and _ad_busy and not _ad_started:
			_on_chest_ad_failed(REWARDED_REASON))

func _on_chest_ad_started(reason: String) -> void:
	if reason != REWARDED_REASON or not _ad_busy:
		return
	_ad_started = true
	_status_label.text = "Ad playing… your chest reward comes after it finishes."
	_refresh()

## The ad completed: grant the shown chest reward EXACTLY once.
## Busy/pending clear BEFORE granting, so a duplicate earned
## signal, a re-tap, or reopening the popup can never re-credit —
## the slot itself is gone once opened.
func _on_chest_ad_earned(reason: String, _simulated: bool) -> void:
	if reason != REWARDED_REASON or not _ad_busy or _pending_index < 0:
		return
	var index := _pending_index
	_ad_busy = false
	_ad_started = false
	_pending_index = -1
	var granted := open_chest(index)
	if granted > 0:
		_status_label.text = "Chest opened! +◉ %d coins!" % granted
		# Dec 16 polish: burst out of the opened chest.
		if index < _slot_boxes.size():
			var frame: Control = _slot_boxes[index]["icon"]
			PolishFx.burst(self, frame.get_global_rect().get_center()
				- get_global_rect().position, PolishFx.GOLD,
				PolishFx.MAX_BURST)
		_just_awarded = false
	else:
		_status_label.text = "That chest was not ready — no reward taken."
	_refresh()

## The ad was skipped / closed early / failed: NO reward, honest
## message, and the chest remains ready to claim again.
func _on_chest_ad_failed(reason: String) -> void:
	if reason != REWARDED_REASON or not _ad_busy:
		return
	_ad_busy = false
	_ad_started = false
	_pending_index = -1
	_status_label.text = "Ad didn't finish — no reward. Your chest is still here; tap WATCH AD to try again."
	_refresh()

func _on_close() -> void:
	if _ad_busy:
		_status_label.text = "Wait for the ad to finish — your chest reward comes after it."
		return
	closed.emit()
	queue_free()
