extends Node
## Dec 16 night verify (user videos ac8b idle + 71b7 pull):
## idle tight glow; small pull arrowhead + white dots + small
## dotted circle; bigger pull glow OFF, big faint shaded
## dotted-outline circle grows, red->orange->yellow arrow
## grows to the coin, white dots past the head, dark dots
## behind the disc; release vanishes + wave trail. Real
## match aiming state, screenshots idle/pull/release, NO APK.
## xvfb-run godot --resolution 720x1640 --path . \
##   res://tests/dec16_disc_video_verify.tscn -- <outdir>
var OUT := "/tmp/discvideo"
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

func _shot(nm: String, wait: int = 12) -> void:
	await _frames(wait)
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + "/" + nm)
	print("SHOT: ", nm, " ", img.get_size())

func _crop(m: MatchScreen, nm: String) -> void:
	var img := get_viewport().get_texture().get_image()
	var vp := get_viewport().get_visible_rect().size
	var f := float(img.get_width()) / vp.x
	var centre: Vector2 = m.board_view.get_global_transform() * (m._striker["pos"] as Vector2)
	var c := centre * f
	var half := int(230.0 * f)
	var rect := Rect2i(maxi(0, int(c.x) - half), maxi(0, int(c.y) - half - int(120.0 * f)),
		mini(half * 2, img.get_width()), mini(half * 2 + int(120.0 * f), img.get_height()))
	img.get_region(rect).save_png(OUT + "/" + nm)
	print("SHOT: ", nm)

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		OUT = args[0]
	DirAccess.make_dir_recursive_absolute(OUT)
	var snap := {}
	for k in ["player_name", "xp", "coins", "tutorial_seen",
			"world_rank", "matches_played", "equipped_striker",
			"equipped_trail"]:
		snap[k] = Save.get(k)
	Save.player_name = "Buddhika"
	Save.xp = 56 * 500 + 100
	Save.coins = 125000
	Save.tutorial_seen = true
	Save.world_rank = 0
	Save.equipped_striker = "striker01" # free Golden Sun, like video disc
	Save.equipped_trail = "none"

	# Pure geometry: circle + arrow + back dots all grow with
	# pull; arrow tip capped at the coin distance.
	var g0 := BoardView.aim_pull_geometry(0.0, 200.0)
	var g1 := BoardView.aim_pull_geometry(0.15, 200.0)
	var g2 := BoardView.aim_pull_geometry(0.5, 200.0)
	var g3 := BoardView.aim_pull_geometry(1.0, 200.0)
	_check("pull circle = Gemini max pull 110 (Dec19)",
		float(g1["circle_r"]) == 110.0 and float(g3["circle_r"]) == 110.0,
		"g=%s %s %s" % [g1, g2, g3])
	# Dec 17: tip stops short of the coin reserving dots
	# past the arrowhead at full pull too (user phone fix).
	_check("arrow tip grows, capped before coin, dots remain",
		float(g0["tip_dist"]) < 50.0
		and float(g1["tip_dist"]) > float(g0["tip_dist"])
		and float(g2["tip_dist"]) > float(g1["tip_dist"]) + 20.0
		and float(g3["tip_dist"]) < 200.0
		and float(g3["dots_len"]) >= 42.0,
		"g=%s %s %s %s" % [g0, g1, g2, g3])
	_check("behind-disc dotted line grows with pull",
		float(g3["back_len"]) > float(g1["back_len"]) + 40.0)

	var BotId = preload("res://scripts/bot_identity.gd")
	var identity: Dictionary = BotId.make_with_index(3, 5, 4 * 500)
	var m := MatchScreen.new()
	m.setup("tour", int(identity["difficulty"]), 1, String(identity["name"]),
		int(identity["level"]), null, 0, 5000, 5000, false, false,
		"classic", identity)
	m.pot_from_pairing = 10000
	m.opponent_is_matchmaking_bot = true
	add_child(m)
	await _frames(25)
	m.turn_time_left = 999.0
	await _frames(240)
	var bv: BoardView = m.board_view
	var sp: Vector2 = m._striker["pos"]
	print("IDLE pos=", sp, " aim=", bv.aim_visible)

	# IDLE (ac8b): glow on, no arrow/circle.
	_check("idle: not aiming, idle effect state",
		not bv.aim_visible
		and BoardView.disc_effect_state(false, 0.0) == "idle")
	await _shot("video-idle.png", 20)
	_crop(m, "video-idle-crop.png")

	# SMALL PULL (71b7 early): arrowhead + dots, small circle.
	m._dragging = true
	m._drag_mode = "aim"
	m._handle_drag(sp + Vector2(0, 42))
	await _frames(8)
	print("SMALL power=", m._aim_power, " aim=", bv.aim_visible)
	_check("small pull: aiming on, power ~0.15, effect off",
		bv.aim_visible and absf(m._aim_power - 0.15) < 0.02
		and BoardView.disc_effect_state(true, 0.0) == "aiming")
	await _shot("video-pull-small.png", 8)
	_crop(m, "video-pull-small-crop.png")

	# MID PULL: arrow + circle grown.
	m._handle_drag(sp + Vector2(0, 140))
	await _frames(8)
	_check("mid pull: power ~0.50", absf(m._aim_power - 0.5) < 0.02,
		"power=%s" % m._aim_power)
	await _shot("video-pull-mid.png", 8)
	_crop(m, "video-pull-mid-crop.png")

	# FULL PULL: arrow to coin, big circle, bar full red, and
	# still NO red ring tight around the disc.
	m._handle_drag(sp + Vector2(0, 280))
	await _frames(8)
	_check("full pull: power 1, bar full red",
		m._aim_power == 1.0 and m._power_bar.value == 100.0
		and m._power_fill.bg_color == MatchScreen.power_bar_color(1.0))
	await _shot("video-pull-full.png", 8)
	_crop(m, "video-pull-full-crop.png")
	var img := get_viewport().get_texture().get_image()
	var vp := get_viewport().get_visible_rect().size
	var f := float(img.get_width()) / vp.x
	var centre: Vector2 = bv.get_global_transform() * sp
	var c := centre * f
	# Arrow shaft pixel ~45 board px above the disc: red/orange
	# (Dec 17: tip stops short of the coin, head sits higher).
	var shaft := c + Vector2(0, -45.0) * f
	var spx := img.get_pixel(int(shaft.x), int(shaft.y))
	print("SHAFT px=", spx, " at=", shaft)
	_check("full pull: red/orange arrow shaft above disc (pixel)",
		spx.r > 0.65 and spx.g < 0.62 and spx.b < 0.35,
		"px=%s" % spx)
	var red_hits := 0
	var sampled := 0
	for i in range(72):
		var a := TAU * float(i) / 72.0
		if absf(wrapf(a + PI / 2.0, -PI, PI)) < 0.45:
			continue
		var p := c + Vector2(cos(a), sin(a)) * (CarromPhysics.STRIKER_R + 8.0) * f
		if p.x < 0 or p.y < 0 or p.x >= img.get_width() or p.y >= img.get_height():
			continue
		sampled += 1
		var px := img.get_pixel(int(p.x), int(p.y))
		if px.r > 0.72 and px.g < 0.38 and px.b < 0.38:
			red_hits += 1
	_check("full pull: NO red ring around disc (pixel)",
		sampled > 40 and red_hits <= 2,
		"sampled=%d red=%d" % [sampled, red_hits])

	# CANCEL restores idle.
	m._handle_drag(sp + Vector2(0, 5))
	await _frames(8)
	_check("cancel: guide gone, idle back, bar reset",
		not bv.aim_visible and m._aim_power == 0.0
		and not m._power_bar.visible)

	# RELEASE: guide vanishes, shot fires, wave trail behind.
	m._dragging = true
	m._drag_mode = "aim"
	m._handle_drag(sp + Vector2(0, 280))
	await _frames(3)
	var rel := InputEventMouseButton.new()
	rel.button_index = MOUSE_BUTTON_LEFT
	rel.pressed = false
	rel.position = sp + Vector2(0, 280)
	m._unhandled_input(rel)
	var trail_seen := 0
	var phase_at := ""
	for i in range(150):
		await get_tree().process_frame
		trail_seen = maxi(trail_seen, bv._trail.size())
		if bv._trail.size() >= 4:
			phase_at = m.phase
			break
	_check("release: guide off, shot fired, wave trail behind",
		not bv.aim_visible and phase_at != "place" and phase_at != ""
		and trail_seen >= 4,
		"phase=%s trail=%d" % [phase_at, trail_seen])
	await _shot("video-release.png", 2)
	_crop(m, "video-release-crop.png")

	m.queue_free()
	await _frames(3)
	for k in snap:
		Save.set(k, snap[k])
	Save.save()
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
