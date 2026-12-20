extends Node
## Dec 16 evening verify (user): disc effect states.
## Idle: sparkle in the disc's OWN colour, each bought disc type
## its own. Aiming/pulling: effect OFF, no red ring around the
## disc (power bar below shows the pull). Release: wave trail
## ripples behind the disc while it moves/hits, never hiding
## pieces. Cancel restores idle. Driven through the real match
## aiming state. Screenshots idle x2 colours / aiming / moving,
## NO APK.
## xvfb-run godot --resolution 720x1640 --path . \
##   res://tests/dec16_disc_ring_verify.tscn -- <outdir>
var OUT := "/tmp/discring"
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

func _shot(nm: String, wait: int = 20) -> void:
	await _frames(wait)
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + "/" + nm)
	print("SHOT: ", nm, " ", img.get_size())

func _disc_crop(m: MatchScreen, nm: String) -> void:
	var img := get_viewport().get_texture().get_image()
	var vp := get_viewport().get_visible_rect().size
	var f := float(img.get_width()) / vp.x
	var centre: Vector2 = m.board_view.get_global_transform() * (m._striker["pos"] as Vector2)
	var c := centre * f
	var half := int(150.0 * f)
	var rect := Rect2i(maxi(0, int(c.x) - half), maxi(0, int(c.y) - half),
		mini(half * 2, img.get_width()), mini(half * 2, img.get_height()))
	img.get_region(rect).save_png(OUT + "/" + nm)
	print("SHOT: ", nm, " centre=", c, " f=", f)

func _find(root: Node, nm: String) -> Node:
	if root.name == nm:
		return root
	for c in root.get_children():
		var hit := _find(c, nm)
		if hit != null:
			return hit
	return null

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
	Save.xp = 56 * 500 + 100 # Lv 57
	Save.coins = 125000
	Save.tutorial_seen = true
	Save.world_rank = 0
	Save.equipped_striker = "striker10" # Sapphire Crystal (bought, blue)
	Save.equipped_trail = "none"

	# Pure state rule.
	_check("state idle when placed, not aiming",
		BoardView.disc_effect_state(false, 0.0) == "idle")
	_check("state aiming while pulling (effect off)",
		BoardView.disc_effect_state(true, 0.0) == "aiming"
		and BoardView.disc_effect_state(true, 900.0) == "aiming")
	_check("state moving after release",
		BoardView.disc_effect_state(false, 300.0) == "moving")
	# Dec 18 (user): NO static ring — the effect is a swaying
	# tail behind the disc. Spine sits behind the travel
	# direction, tip sways between moments, width tapers.
	var tprof := BoardView.tail_profile("striker10")
	var spine_a := BoardView.tail_spine(Vector2.ZERO, PI, 90.0,
		0.0, tprof, 0, 20.0)
	var spine_b := BoardView.tail_spine(Vector2.ZERO, PI, 90.0,
		0.45, tprof, 0, 20.0)
	_check("tail streams behind disc, tip sways, never a ring",
		spine_a[spine_a.size() - 1].x < -70.0
		and spine_a[spine_a.size() - 1].distance_to(
			spine_b[spine_b.size() - 1]) > 6.0
		and BoardView.tail_half_width(0.0, tprof)
			> BoardView.tail_half_width(1.0, tprof) + 4.0,
		"tip_a=%s tip_b=%s" % [spine_a[spine_a.size() - 1],
			spine_b[spine_b.size() - 1]])

	# Own colour per bought disc type; free disc not bought.
	var probe := BoardView.new()
	var colours := {}
	var all_bought := true
	for i in range(1, 21):
		probe.striker_id = "striker%02d" % i
		colours[probe.striker_effect_colour()] = i
		if i == 1 and probe.disc_is_bought():
			all_bought = false
		if i > 1 and not probe.disc_is_bought():
			all_bought = false
	_check("disc01 free, disc02-20 bought types", all_bought)
	_check("each disc type its own effect colour (20 distinct)",
		colours.size() == 20, "distinct=%d" % colours.size())
	probe.striker_id = "striker10"
	var sap := probe.striker_effect_colour()
	probe.striker_id = "striker09"
	var eme := probe.striker_effect_colour()
	probe.striker_id = "striker04"
	var rub := probe.striker_effect_colour()
	_check("sapphire blue / emerald green / ruby red own colours",
		sap.b > sap.r and sap.b > sap.g
		and eme.g > eme.r and eme.g > eme.b
		and rub.r > rub.g and rub.r > rub.b,
		"sap=%s eme=%s rub=%s" % [sap, eme, rub])
	probe.free()

	var BotId = preload("res://scripts/bot_identity.gd")
	var identity: Dictionary = BotId.make_with_index(3, 5, 4 * 500)
	var bot_name := String(identity["name"])
	var m := MatchScreen.new()
	m.setup("tour", int(identity["difficulty"]), 1, bot_name,
		int(identity["level"]), null, 0, 5000, 5000, false, false,
		"classic", identity)
	m.pot_from_pairing = 10000
	m.opponent_is_matchmaking_bot = true
	add_child(m)
	await _frames(25)
	if m.rules_state.has("pocketed"):
		m.rules_state["pocketed"] = [3, 5]
		m._update_hud()
	await _frames(10)

	# Points row regression spot-check.
	var vp := get_viewport().get_visible_rect().size
	var lr: Rect2 = m._point_legend.get_global_rect()
	var br: Rect2 = (_find(m, "BoardImage") as Control).get_global_rect()
	_check("points row above board not regressed",
		m._point_legend.visible and lr.end.y <= br.position.y + 1.5
		and absf(lr.get_center().x - vp.x * 0.5) <= 1.5,
		"legend=%s board=%s" % [lr, br])

	m.turn_time_left = 999.0
	await _frames(240) # opening toast clears

	# IDLE: bought sapphire disc sparkles in its own blue.
	var bv: BoardView = m.board_view
	print("IDLE striker_id=", bv.striker_id, " bought=", bv.disc_is_bought(),
		" colour=", bv.striker_effect_colour(), " aim=", bv.aim_visible,
		" pos=", m._striker["pos"])
	_check("idle: bought disc, own blue colour, not aiming",
		bv.striker_id == "striker10" and bv.disc_is_bought()
		and bv.striker_effect_colour() == sap and not bv.aim_visible)
	await _shot("disc-idle-sapphire.png", 30)
	_disc_crop(m, "disc-idle-sapphire-crop.png")
	# Same idle state, emerald disc: sparkle colour follows type.
	bv.striker_id = "striker09"
	await _frames(30)
	_check("idle emerald: sparkle colour is emerald's own green",
		bv.striker_effect_colour() == eme and bv.disc_is_bought())
	await _shot("disc-idle-emerald.png", 5)
	_disc_crop(m, "disc-idle-emerald-crop.png")
	bv.striker_id = "striker10"
	await _frames(10)

	# AIMING full pull: effect OFF, no red ring, power bar red.
	m._dragging = true
	m._drag_mode = "aim"
	var sp: Vector2 = m._striker["pos"]
	m._handle_drag(sp + Vector2(0, 280))
	await _frames(10)
	print("AIM aim_visible=", bv.aim_visible, " power=", m._aim_power,
		" bar=", m._power_bar.value, " fill=", m._power_fill.bg_color)
	_check("aiming full: aim on, power bar full red (not regressed)",
		bv.aim_visible and m._power_bar.visible
		and m._power_bar.value == 100.0
		and m._power_fill.bg_color == MatchScreen.power_bar_color(1.0))
	await _shot("disc-aiming-full.png", 10)
	_disc_crop(m, "disc-aiming-full-crop.png")
	# Pixel proof: no red ring at the old power-ring radius
	# (STRIKER_R+8) around the disc, arrow sector excluded.
	var img := get_viewport().get_texture().get_image()
	var f := float(img.get_width()) / vp.x
	var centre: Vector2 = bv.get_global_transform() * sp
	var c := centre * f
	var red_hits := 0
	var sampled := 0
	for i in range(72):
		var a := TAU * float(i) / 72.0
		if absf(wrapf(a + PI / 2.0, -PI, PI)) < 0.45:
			continue # aim arrow sector (up)
		var p := c + Vector2(cos(a), sin(a)) * (CarromPhysics.STRIKER_R + 8.0) * f
		if p.x < 0 or p.y < 0 or p.x >= img.get_width() or p.y >= img.get_height():
			continue
		sampled += 1
		var px := img.get_pixel(int(p.x), int(p.y))
		if px.r > 0.72 and px.g < 0.38 and px.b < 0.38:
			red_hits += 1
	print("REDRING sampled=", sampled, " red_hits=", red_hits, " centre=", c)
	_check("aiming: NO red ring around disc (pixel check)",
		sampled > 40 and red_hits <= 2,
		"sampled=%d red=%d" % [sampled, red_hits])

	# CANCEL: pull back under deadzone -> idle sparkle returns.
	m._handle_drag(sp + Vector2(0, 5))
	await _frames(10)
	_check("cancel: aiming off, idle state back, bar reset",
		not bv.aim_visible and m._aim_power == 0.0
		and not m._power_bar.visible
		and BoardView.disc_effect_state(bv.aim_visible, 0.0) == "idle")

	# RELEASE full: tail + motes behind the moving/hitting disc.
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
	var trail_colour_ok := false
	var phase_at_capture := ""
	# Headless llvmpipe runs at a few fps, so the whole shot can
	# resolve in ~5 frames: capture the wave as soon as a few
	# trail points exist, mid-flight (on a phone at 60 fps the
	# trail is far denser).
	for i in range(150):
		await get_tree().process_frame
		trail_seen = maxi(trail_seen, bv._trail.size())
		if bv._trail.size() >= 4:
			trail_colour_ok = Color(bv._trail[0]["color"]) == sap
			phase_at_capture = m.phase
			break
	print("MOVING phase=", m.phase, " capture_phase=", phase_at_capture,
		" trail=", bv._trail.size(), " max=", trail_seen,
		" striker=", m._striker["pos"],
		" vel=", m._striker.get("vel", Vector2.ZERO))
	_check("release: shot fired, tail motes behind disc in own colour",
		phase_at_capture != "place" and phase_at_capture != ""
		and trail_seen >= 4 and trail_colour_ok,
		"phase=%s trail=%d colour_ok=%s" % [phase_at_capture, trail_seen, trail_colour_ok])
	_check("release: aiming effect stays off in flight",
		not bv.aim_visible)
	await _shot("disc-moving-tail.png", 2)
	_disc_crop(m, "disc-moving-tail-crop.png")

	m.queue_free()
	await _frames(3)
	for k in snap:
		Save.set(k, snap[k])
	Save.save()
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
