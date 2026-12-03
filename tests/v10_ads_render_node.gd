extends Node

## v10 ads renders (manual eyes-on verification, NOT part of the test
## runner): three 720x1280 PNGs under
## ~/workspace/carrom-prep/v10-renders/ads/ —
##   1. coin-rewards-pending.png — Coin Rewards popup mid-spin, the
##      Collect button reading "Pending...".
##   2. ad-chrome-interstitial.png — the simulated interstitial chrome:
##      close X, skip countdown, mute + info, countdown badge, gold
##      progress bar, SIMULATED TEST AD label.
##   3. interstitial-after-match.png — a match-result screen with the
##      simulated interstitial chrome over it (the after-match slot).
## Run: xvfb-run -a godot --resolution 720x1280 --path . res://tests/v10_ads_render.tscn
## Exit 0 when all three PNGs are written.

const SAVE_PATH := "user://bms_carrom_save.cfg"
const OUT_DIR := "/home/hatch/workspace/carrom-prep/v10-renders/ads"

var _saved_cfg := ""
var _had_save := false

func _ready() -> void:
	_had_save = FileAccess.file_exists(SAVE_PATH)
	if _had_save:
		_saved_cfg = FileAccess.get_file_as_string(SAVE_PATH)
	Save.account_gmail = "test.player@gmail.com"
	Save.interstitial_counter = 0
	Save.save()
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	await _phase_coin_rewards_pending()
	await _phase_ad_chrome()
	await _phase_interstitial_after_match()
	_restore_save()
	get_tree().quit(0)

func _restore_save() -> void:
	if _had_save:
		var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		if f:
			f.store_string(_saved_cfg)
			f.close()
		Save.load_save()
	elif FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(SAVE_PATH)
		Save.load_save()

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame

func _shot(path: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png(path)
	print("SHOT: %s err=%d size=%s" % [path, err, str(img.get_size())])

func _backdrop(color: Color) -> ColorRect:
	var bg := ColorRect.new()
	bg.color = color
	UiKit.full_rect(bg)
	add_child(bg)
	return bg

func _free_chrome() -> void:
	for c in get_tree().root.get_children():
		if c is AdChrome:
			c.queue_free()
	await _frames(2)

# Phase 1: Coin Rewards, Collect pressed, spinner running, "Pending...".
func _phase_coin_rewards_pending() -> void:
	var bg := _backdrop(Color(0.23, 0.12, 0.08))
	var pop := CoinRewardsPopup.new()
	add_child(pop)
	pop.setup(400)
	await _frames(30)
	pop._on_collect_pressed()
	await get_tree().create_timer(0.6).timeout
	print("RENDER phase1: collect='", pop.collect_button.text, "' spinning=", pop.spinning, " state=", pop.state)
	await _shot(OUT_DIR + "/coin-rewards-pending.png")
	pop.queue_free()
	bg.queue_free()
	await _free_chrome()
	await _frames(5)

# Phase 2: the interstitial ad chrome, ~2 s in (progress ~25%, skip gated).
func _phase_ad_chrome() -> void:
	var bg := _backdrop(Color(0.05, 0.05, 0.08))
	var chrome := AdChrome.new()
	add_child(chrome)
	chrome.show_ad(8.0, "interstitial")
	await _frames(5)
	chrome.advance(2.0)
	print("RENDER phase2: progress=", chrome.progress_bar.value, " skip='", chrome.skip_button.text, "' countdown='", chrome.countdown_badge.text, "'")
	await _shot(OUT_DIR + "/ad-chrome-interstitial.png")
	chrome.queue_free()
	bg.queue_free()
	await _frames(5)

# Phase 3: a match-result screen, then the after-match interstitial chrome.
func _phase_interstitial_after_match() -> void:
	var bg := _backdrop(Color(0.43, 0.08, 0.13))
	var title := UiKit.title_label("Winner", 64)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.set_anchors_preset(Control.PRESET_CENTER_TOP)
	title.offset_top = 220
	title.offset_left = -360
	title.offset_right = 360
	title.offset_bottom = 300
	title.add_theme_color_override("font_color", Color(1, 0.85, 0.3))
	add_child(title)
	var pot := UiKit.title_label("◉ 400  •  Match complete", 28)
	pot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pot.set_anchors_preset(Control.PRESET_CENTER_TOP)
	pot.offset_top = 320
	pot.offset_left = -360
	pot.offset_right = 360
	pot.offset_bottom = 370
	add_child(pot)
	await _frames(20)
	Save.interstitial_counter = 3
	var shown := Ads.maybe_show_interstitial()
	print("RENDER phase3: interstitial shown=", shown, " chrome=", _find_chrome() != null)
	# Render-only: hold the chrome up for the shot. Under Xvfb the
	# software renderer runs at a few fps, so the simulated ad's real
	# 1.0 s lifetime can expire during a multi-frame wait before the
	# screenshot lands. Stretching the chrome's own clock keeps it
	# visible; the Ads 1.0 s timer still fires underneath (it only
	# emits interstitial_closed — it never frees the chrome).
	var chrome3 := _find_chrome()
	if chrome3:
		chrome3.duration_sec = 8.0
	await _frames(2)
	await _shot(OUT_DIR + "/interstitial-after-match.png")
	await _free_chrome()
	title.queue_free()
	pot.queue_free()
	bg.queue_free()

func _find_chrome() -> AdChrome:
	for c in get_tree().root.get_children():
		if c is AdChrome:
			return c
	return null
