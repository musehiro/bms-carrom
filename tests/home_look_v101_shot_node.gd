extends Node

## v101-home render check (manual eyes-on verification, NOT part of
## the test runner): mounts the REAL home screen under Xvfb at
## 720x1280 and saves two PNGs — home.png (top view, as the player
## sees it: top bar, hero, tiles, pass banner, hero buttons, fixed
## nav) and home-scrolled.png (scrolled to the bottom: lower modes,
## ladder, version, fixed nav) — plus the control rects.
## Run: xvfb-run -a godot --path . --resolution 720x1280
##   res://tests/home_look_v101_shot.tscn -- --shot-out-dir=<dir>
## Exit 0 when both PNGs are written.

var _out_dir := "user://"

var _orig_name := ""
var _orig_coins := 0
var _orig_xp := 0
var _orig_gmail := ""
var _orig_verified := false
var _orig_supabase_configured := false
var _orig_last_daily := ""
var _orig_points := 0
var _orig_chest_slots: Array = []
var _orig_last_spin := 0

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot-out-dir="):
			_out_dir = a.trim_prefix("--shot-out-dir=")
	_orig_name = Save.player_name
	_orig_coins = Save.coins
	_orig_xp = Save.xp
	_orig_gmail = Save.account_gmail
	_orig_verified = Save.account_verified
	_orig_supabase_configured = Supabase.configured
	_orig_last_daily = Save.last_daily_claim
	_orig_points = Save.match_points
	_orig_chest_slots = Save.chest_slots.duplicate()
	_orig_last_spin = Save.last_lucky_spin_at
	# Fresh-player baseline, in memory only (never Save.save()):
	# verified account + coins, daily claimable, so neither banner
	# shows and the layout is the no-banner one the phone shows.
	Save.player_name = "Test Player"
	Save.coins = 5432
	Save.xp = 1200
	Save.account_gmail = "test.player@gmail.com"
	Save.account_verified = true
	Supabase.configured = false
	Save.last_daily_claim = ""
	Save.match_points = 42
	Save.chest_slots = []
	Save.last_lucky_spin_at = 0
	_run()

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame

func _dump_rects(home: Control) -> void:
	var stack: Array = [home]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Control:
			var c := n as Control
			if n is Button or n is Label or n is TextureRect or n is ProgressBar:
				var label := ""
				if n is Button:
					label = " text=" + JSON.stringify((n as Button).text)
				elif n is Label:
					label = " text=" + JSON.stringify((n as Label).text)
				elif n is TextureRect:
					var t := (n as TextureRect).texture
					label = " tex=" + (t.resource_path if t != null else "null")
				print("RECT ", n.get_class(), " ", n.name, " ", c.get_global_rect(), label, " visible=", c.visible)
		for ch in n.get_children():
			stack.append(ch)

func _snap(path: String) -> void:
	var img: Image = null
	var tex := get_viewport().get_texture()
	if tex != null:
		img = tex.get_image()
	if img == null:
		print("SHOT_SKIPPED headless has no viewport texture: ", path)
		return
	var err := img.save_png(path)
	print("SHOT_SAVED ", path, " err=", err, " size=", img.get_size())

func _run() -> void:
	var home := HomeScreen.new()
	add_child(home)
	await _frames(10)
	_dump_rects(home)
	_snap(_out_dir + "/home.png")
	# Scrolled to the bottom: the lower modes + ladder + version,
	# with the fixed footer still in place.
	var bar := home._scroll.get_v_scroll_bar()
	home._scroll.scroll_vertical = int(bar.max_value)
	await _frames(5)
	_snap(_out_dir + "/home-scrolled.png")
	_restore_and_quit()

func _restore_and_quit() -> void:
	Save.player_name = _orig_name
	Save.coins = _orig_coins
	Save.xp = _orig_xp
	Save.account_gmail = _orig_gmail
	Save.account_verified = _orig_verified
	Supabase.configured = _orig_supabase_configured
	Save.last_daily_claim = _orig_last_daily
	Save.match_points = _orig_points
	Save.chest_slots = _orig_chest_slots
	Save.last_lucky_spin_at = _orig_last_spin
	get_tree().quit()
