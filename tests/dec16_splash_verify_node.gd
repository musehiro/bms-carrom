extends Node
## Dec 16 verify (boss, corrected): splash = ONLY his new
## crown / BMS CARROM / disc-into-pocket video (46c7f07a),
## tap skips, then straight home; no logo/loading screen.
## The wrong gameplay-disc splash must be gone.
## xvfb-run godot --resolution 720x1640 --path . \
##   res://tests/dec16_splash_verify.tscn -- <outdir>
var OUT := "/tmp/splash"
var _pass := 0
var _fail := 0

func _check(nm: String, ok: bool, detail: String = "") -> void:
	if ok:
		_pass += 1
		print("PASS: ", nm)
	else:
		_fail += 1
		print("FAIL: ", nm, " ", detail)

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame

func _shot(nm: String) -> void:
	await _frames(5)
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + "/" + nm)
	print("SHOT: ", nm, " ", img.get_size())

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		OUT = args[0]
	DirAccess.make_dir_recursive_absolute(OUT)
	# --- assets: light, present, wrong/old splashes gone ---
	var f := FileAccess.open("res://art/splash_crown.ogv", FileAccess.READ)
	_check("splash_crown.ogv present", f != null)
	if f != null:
		var sz := f.get_length()
		_check("splash video light (<1.5 MB, was 3.76 MB)",
			sz < 1500000, str(sz))
		print("INFO: splash_crown.ogv bytes=", sz)
	_check("wrong splash_disc.ogv removed",
		not FileAccess.file_exists("res://art/splash_disc.ogv"))
	_check("wrong splash_disc poster removed",
		not FileAccess.file_exists("res://art/splash_disc_poster.jpg"))
	_check("old intro_video.ogv removed",
		not FileAccess.file_exists("res://art/intro_video.ogv"))
	_check("boot splash is plain bg, no logo",
		String(ProjectSettings.get_setting(
			"application/boot_splash/image", "")) == "res://art/splash_bg.png",
		String(ProjectSettings.get_setting(
			"application/boot_splash/image", "")))
	# --- splash plays, poster behind, tap skips once ---
	var Splash = preload("res://scripts/launch_intro_video.gd")
	var sp = Splash.new()
	_check("splash usable (video loaded)", sp.usable())
	add_child(sp)
	var emits := [0]
	sp.finished.connect(func() -> void: emits[0] += 1)
	await _frames(30) # ~0.5 s in: crown + BMS CARROM
	_check("splash playing (not finished early)", not sp.is_finished())
	await _shot("splash-crown.png")
	var tap := InputEventMouseButton.new()
	tap.pressed = true
	tap.button_index = MOUSE_BUTTON_LEFT
	sp._gui_input(tap)
	_check("tap skips splash", sp.is_finished())
	sp._gui_input(tap)
	_check("finished emits once", emits[0] == 1, str(emits[0]))
	sp.queue_free()
	await _frames(5)
	# --- fresh splash plays FULL 4 s, then ends itself ---
	var sp2 = Splash.new()
	add_child(sp2)
	var t0 := Time.get_ticks_msec()
	await get_tree().create_timer(3.6).timeout
	await _shot("splash-pocket.png")
	_check("still playing at 3.6s (full video, not cut)",
		not sp2.is_finished())
	while not sp2.is_finished() and Time.get_ticks_msec() - t0 < 6000:
		await get_tree().process_frame
	var dt := Time.get_ticks_msec() - t0
	_check("splash ends itself after full play (3.5-5s)",
		sp2.is_finished() and dt > 3500 and dt < 5000,
		str(dt) + "ms")
	print("INFO: splash self-end ms=", dt)
	sp2.queue_free()
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
