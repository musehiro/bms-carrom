extends Node
## Dec 19 verify: victory chest ad gate (user screenshot 6570).
## Taking a ready chest's reward FIRST plays a rewarded ad; the
## +50 coins grant only after the ad completes. Skipped/failed ad
## = no reward, honest message, chest remains claimable. Guests
## too. Exactly once: re-tap / other slot / close mid-ad / stale
## earned / reopen can never double-credit.
## Run: xvfb-run -a godot --resolution 720x1640 --path . \
##   res://tests/dec19_chest_ad_verify.tscn -- <out_dir> <tag>
## Headless/desktop ads are the labelled simulated ad (1.2 s).

var _out := "/tmp/chest-ad-shots"
var _tag := "720x1640"
var _stage: Control = null
var _pass := 0
var _fail := 0
var _saved_cfg := ""
var _had_save := false
const SAVE_PATH := "user://bms_carrom_save.cfg"

func _check(name: String, ok: bool, extra: String = "") -> void:
	if ok:
		_pass += 1
		print("PASS: ", name)
	else:
		_fail += 1
		print("FAIL: ", name, " ", extra)

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame

func _wait_secs(s: float) -> void:
	await get_tree().create_timer(s).timeout

func _wait_for(cond: Callable, timeout_s: float) -> bool:
	var waited := 0.0
	while waited < timeout_s:
		if bool(cond.call()):
			return true
		await get_tree().create_timer(0.1).timeout
		waited += 0.1
	return bool(cond.call())

func _shot(page_name: String) -> void:
	await _frames(30)
	var img := get_viewport().get_texture().get_image()
	var path := _out + "/" + _tag + "-" + page_name
	img.save_png(path)
	print("SHOT: %s size=%s" % [path, str(img.get_size())])
	await _frames(2)

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		_out = args[0]
	if args.size() >= 2:
		_tag = args[1]
	DirAccess.make_dir_recursive_absolute(_out)
	_had_save = FileAccess.file_exists(SAVE_PATH)
	if _had_save:
		_saved_cfg = FileAccess.get_file_as_string(SAVE_PATH)
	Save.player_name = "Bm"
	Save.coins = 1000
	Save.gems = 0
	Save.tutorial_seen = true
	# Guest state: no Gmail, not verified — ads must still play.
	Save.account_gmail = ""
	Save.account_verified = false
	Save.chest_slots = [
		{"tier": "Bronze", "state": "ready", "unlock_at": 0},
		{"tier": "Bronze", "state": "ready", "unlock_at": 0},
	]
	Supabase.configured = false
	_stage = Control.new()
	UiKit.full_rect(_stage)
	add_child(_stage)
	_run()

func _run() -> void:
	_check("guest: ads allowed for guests", Ads._ads_allowed())
	var ch := Chests.new()
	_stage.add_child(ch)
	ch.setup(false)
	await _frames(10)
	var action0: Button = ch._slot_boxes[0]["action"]
	var action1: Button = ch._slot_boxes[1]["action"]
	_check("ready chest button is the ad prompt",
		action0.text == "WATCH AD  +◉ 50" and not action0.disabled,
		action0.text)
	_check("second ready chest also ad-gated",
		action1.text == "WATCH AD  +◉ 50" and not action1.disabled,
		action1.text)
	await _shot("chest-ad-prompt.png")

	# --- Ad skipped/failed: no reward, chest remains claimable.
	var t0 := Time.get_ticks_msec()
	action0.pressed.emit()
	await _frames(3)
	_check("tap starts ad, grants nothing yet",
		Save.coins == 1000 and Save.chest_slots.size() == 2
		and ch._ad_busy, "coins=%d slots=%d busy=%s" % [
			Save.coins, Save.chest_slots.size(), str(ch._ad_busy)])
	_check("all slot buttons + close disabled during ad",
		action0.disabled and action1.disabled
		and ch._close_button.disabled)
	# Re-tap / other slot / close mid-ad are all refused.
	ch._on_slot_action(1)
	var closed_early := [false]
	ch.closed.connect(func() -> void: closed_early[0] = true)
	ch._on_close()
	_check("close mid-ad refused, popup stays",
		not closed_early[0] and is_instance_valid(ch))
	# The ad is closed early / fails.
	Ads.rewarded_failed.emit(Chests.REWARDED_REASON)
	await _frames(3)
	_check("failed ad: no reward, chest still ready",
		Save.coins == 1000 and Save.chest_slots.size() == 2
		and not ch._ad_busy and not action0.disabled,
		"coins=%d slots=%d" % [Save.coins, Save.chest_slots.size()])
	_check("failed ad: honest message",
		ch._status_label.text.contains("no reward")
		and ch._status_label.text.contains("still here"),
		ch._status_label.text)
	# The simulated ad's late earned (stale, after settling) must
	# not grant anything. Also clears the 1.5 s double-tap guard.
	while Time.get_ticks_msec() - t0 < 1800:
		await _wait_secs(0.1)
	_check("stale earned after failure grants nothing",
		Save.coins == 1000 and Save.chest_slots.size() == 2,
		"coins=%d" % Save.coins)
	await _shot("chest-ad-failed.png")

	# --- Ad completes: exactly the shown reward, exactly once,
	# and only the tapped chest opens (slot 1 here).
	action1.pressed.emit()
	await _frames(3)
	_check("second chest tap starts its own ad, no grant yet",
		Save.coins == 1000 and ch._ad_busy and ch._pending_index == 1)
	var granted := await _wait_for(
		func() -> bool: return Save.coins == 1050, 5.0)
	_check("ad complete grants +50 once", granted,
		"coins=%d" % Save.coins)
	_check("only tapped chest opened, other remains ready",
		Save.chest_slots.size() == 1
		and Chests.is_ready(Save.chest_slots[0]),
		str(Save.chest_slots))
	_check("opened slot button disabled/empty, remaining claimable",
		action1.disabled and not action0.disabled
		and action0.text == "WATCH AD  +◉ 50",
		"a0=%s a1=%s" % [action0.text, action1.text])
	_check("success message shows the reward",
		ch._status_label.text.contains("+◉ 50"),
		ch._status_label.text)
	# Duplicate earned + re-tap of the empty slot: no double-credit.
	Ads.rewarded_earned.emit(Chests.REWARDED_REASON, true)
	action1.pressed.emit()
	await _frames(5)
	_check("duplicate earned / re-tap never double-credits",
		Save.coins == 1050 and Save.chest_slots.size() == 1,
		"coins=%d" % Save.coins)
	await _shot("chest-ad-opened.png")

	# --- Reopen: remaining chest still claimable via ad, the
	# opened one is gone for good.
	ch._on_close()
	await _frames(5)
	var ch2 := Chests.new()
	_stage.add_child(ch2)
	ch2.setup(false)
	await _frames(10)
	var b0: Button = ch2._slot_boxes[0]["action"]
	_check("reopen: one chest left, still ad-gated, no free grant",
		Save.coins == 1050 and Save.chest_slots.size() == 1
		and b0.text == "WATCH AD  +◉ 50" and not b0.disabled,
		b0.text)
	# Respect the Ads 1.5 s double-tap guard between requests.
	await _wait_secs(1.6)
	b0.pressed.emit()
	var granted2 := await _wait_for(
		func() -> bool: return Save.coins == 1100, 5.0)
	_check("reopened chest grants +50 after its ad", granted2,
		"coins=%d" % Save.coins)
	_check("all chests opened, slots empty",
		Save.chest_slots.is_empty() and b0.disabled)
	ch2._on_close()
	await _frames(5)

	# --- Locked chest: Start Unlocking is not taking a reward,
	# so it still works with no ad; opening early pays nothing.
	Save.chest_slots = [{"tier": "Bronze", "state": "locked",
		"unlock_at": 0}]
	var ch3 := Chests.new()
	_stage.add_child(ch3)
	ch3.setup(false)
	await _frames(10)
	var c0: Button = ch3._slot_boxes[0]["action"]
	_check("locked chest offers Start Unlocking",
		c0.text == "Start Unlocking", c0.text)
	c0.pressed.emit()
	await _frames(3)
	_check("unlock starts with no ad and no grant",
		String(Save.chest_slots[0].get("state", "")) == "unlocking"
		and not ch3._ad_busy and Save.coins == 1100)
	ch3._on_close()
	await _frames(5)

	_restore()
	print("CHEST_AD_VERIFY pass=%d fail=%d" % [_pass, _fail])
	get_tree().quit(0 if _fail == 0 else 1)

func _restore() -> void:
	if _had_save:
		var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		if f:
			f.store_string(_saved_cfg)
			f.close()
		Save.load_save()
	elif FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(SAVE_PATH)
		Save.load_save()
