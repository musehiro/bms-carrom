extends Node

## One-off home render check (v8.5 home art): mounts the REAL home
## screen exactly as the home_redesign suite does, dumps the global
## rects of the live controls, and saves one 720x1280 PNG for
## eyeballing. Not a test — it just captures a frame and quits.
## Run under Xvfb:
##   xvfb-run -a godot --path . --resolution 720x1280 \
##     res://tests/home_art_shot.tscn -- --shot-out-dir=<dir>
## Kept in tests/ because the repo already carries its shot scenes there.

var _out_dir := "user://"

var _orig_name := ""
var _orig_coins := 0
var _orig_xp := 0
var _orig_gmail := ""
var _orig_verified := false
var _orig_supabase_configured := false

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
	# Fresh-player baseline, in memory only (never Save.save()):
	# verified account + coins, so neither banner shows and the
	# layout is the no-banner one the phone shows.
	Save.player_name = "Test Player"
	Save.coins = 5432
	Save.xp = 1200
	Save.account_gmail = "test.player@gmail.com"
	Save.account_verified = true
	Supabase.configured = false
	_run()

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame

func _dump_rects(home: Control) -> void:
	# Walk the tree and print every Button / Label / TextureRect /
	# ProgressBar global rect (controls only).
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

func _run() -> void:
	var home := HomeScreen.new()
	add_child(home)
	await _frames(5)
	_dump_rects(home)
	var ambient: HomeAmbient = null
	for n in home.get_children():
		if n is HomeAmbient:
			ambient = n as HomeAmbient
	if ambient != null:
		print("AMBIENT flame_center=", ambient.flame_center(), " flicker=", ambient.flame_flicker(), " ants=", ambient.ant_positions(), " leaf_angles=", ambient.leaf_angles())
	else:
		print("AMBIENT missing")
	var img: Image = null
	var tex := get_viewport().get_texture()
	if tex != null:
		img = tex.get_image()
	if img == null:
		# Headless (no Xvfb) has no viewport texture — the full test
		# runner runs this scene headless, so skip the capture there
		# instead of crashing on a null image and hanging till timeout.
		print("SHOT_SKIPPED headless has no viewport texture")
		_restore_and_quit()
		return
	var path: String = _out_dir + "/shot-home-baseline.png"
	var err := img.save_png(path)
	print("SHOT_SAVED ", path, " err=", err, " size=", img.get_size())
	_restore_and_quit()

func _restore_and_quit() -> void:
	Save.player_name = _orig_name
	Save.coins = _orig_coins
	Save.xp = _orig_xp
	Save.account_gmail = _orig_gmail
	Save.account_verified = _orig_verified
	Supabase.configured = _orig_supabase_configured
	get_tree().quit()
