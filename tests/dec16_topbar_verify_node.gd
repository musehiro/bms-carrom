extends Node
## Dec 16 verify (user, arrow 6386): the yellow timer bar under
## the YOUR TURN pill / above the board is GONE (turn clock still
## runs internally), the bottom power bar STAYS (full pull = full
## red), and pulling the disc NEVER shows a red ring around it.
## Driven through the real match aiming state. NO APK.
## xvfb-run godot --resolution 720x1640 --path . \
##   res://tests/dec16_topbar_verify.tscn -- <outdir>
var OUT := "/tmp/topbar"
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

func _find(root: Node, nm: String) -> Node:
	if root.name == nm:
		return root
	for c in root.get_children():
		var hit := _find(c, nm)
		if hit != null:
			return hit
	return null

func _progress_bars(root: Node, acc: Array) -> void:
	if root is ProgressBar:
		acc.append(root)
	for c in root.get_children():
		_progress_bars(c, acc)

## Bright-yellow (old timer fill UiKit.GOLD) pixels in the band
## directly under the YOUR TURN pill, centre strip where the
## yellow bar used to sit (logical coords scaled to pixels).
func _yellow_under_pill(m: MatchScreen) -> int:
	var img := get_viewport().get_texture().get_image()
	var vp := get_viewport().get_visible_rect().size
	var f := float(img.get_width()) / vp.x
	var pill: Rect2 = m._turn_pill.get_global_rect()
	var hits := 0
	var x0 := int((vp.x * 0.5 - 130.0) * f)
	var x1 := int((vp.x * 0.5 + 130.0) * f)
	var y0 := int((pill.end.y + 2.0) * f)
	var y1 := int((pill.end.y + 20.0) * f)
	for y in range(maxi(0, y0), mini(img.get_height(), y1)):
		for x in range(maxi(0, x0), mini(img.get_width(), x1)):
			var px := img.get_pixel(x, y)
			if px.r > 0.88 and px.g > 0.66 and px.g < 0.88 and px.b < 0.42:
				hits += 1
	print("YELLOWBAND pill=", pill, " hits=", hits, " f=", f)
	return hits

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

	var BotId = preload("res://scripts/bot_identity.gd")
	var identity: Dictionary = BotId.make_with_index(3, 5, 4 * 500)
	var m := MatchScreen.new()
	m.setup("tour", int(identity["difficulty"]), 1,
		String(identity["name"]), int(identity["level"]), null, 0,
		5000, 5000, false, false, "classic", identity)
	m.pot_from_pairing = 10000
	m.opponent_is_matchmaking_bot = true
	add_child(m)
	await _frames(25)
	if m.rules_state.has("pocketed"):
		m.rules_state["pocketed"] = [3, 5]
		m._update_hud()
	await _frames(10)

	# No timer bar node at all; the ONLY ProgressBar in the match
	# is the bottom power bar.
	_check("no _timer_bar on the match screen",
		m.get("_timer_bar") == null)
	var bars: Array = []
	_progress_bars(m, bars)
	_check("only ProgressBar is the bottom power bar",
		bars.size() == 1 and bars[0] == m._power_bar,
		"bars=%d" % bars.size())
	_check("YOUR TURN pill still shows",
		m._turn_pill.visible and m._turn_label.text.contains("TURN"),
		"text=%s" % m._turn_label.text)

	# Points row regression spot-check.
	var vp := get_viewport().get_visible_rect().size
	var lr: Rect2 = m._point_legend.get_global_rect()
	var br: Rect2 = (_find(m, "BoardImage") as Control).get_global_rect()
	_check("points row above board not regressed",
		m._point_legend.visible and lr.end.y <= br.position.y + 1.5
		and absf(lr.get_center().x - vp.x * 0.5) <= 1.5,
		"legend=%s board=%s" % [lr, br])

	# Turn clock still runs internally with no visible bar.
	m.turn_time_left = 15.0
	await _frames(30)
	_check("turn clock still ticks (no visible bar)",
		m.turn_time_left < 15.0 and m.turn_time_left > 10.0,
		"left=%s" % m.turn_time_left)
	m.turn_time_left = 999.0
	await _frames(240) # opening toast clears
	# The low-clock toast ("CLOCK IS TICKING", gold text) from the
	# tick check above can still be up at 360x640 — wait it out so
	# the yellow-band pixel check reads the board, not the toast.
	for i in range(600):
		if m._msg_timer <= 0.0 and m._toast_queue.is_empty():
			break
		await get_tree().process_frame
	await _frames(10)

	await _shot("topbar-idle.png", 10)
	_check("idle: no yellow bar under YOUR TURN (pixel check)",
		_yellow_under_pill(m) <= 4)

	# AIMING full pull: bottom power bar full red, no yellow top
	# bar, and NO red ring around the pulling disc, ever.
	var bv: BoardView = m.board_view
	m._dragging = true
	m._drag_mode = "aim"
	var sp: Vector2 = m._striker["pos"]
	m._handle_drag(sp + Vector2(0, 280))
	await _frames(10)
	print("AIM aim_visible=", bv.aim_visible, " power=", m._aim_power,
		" bar=", m._power_bar.value, " fill=", m._power_fill.bg_color)
	_check("aiming full: bottom power bar stays, full red",
		bv.aim_visible and m._power_bar.visible
		and m._power_bar.value == 100.0
		and m._power_fill.bg_color == MatchScreen.power_bar_color(1.0))
	await _shot("topbar-aiming-full.png", 10)
	_check("aiming: no yellow bar under YOUR TURN (pixel check)",
		_yellow_under_pill(m) <= 4)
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
	_check("pulling disc: NO red ring around it (pixel check)",
		sampled > 40 and red_hits <= 2,
		"sampled=%d red=%d" % [sampled, red_hits])

	# Top crop for his eye-check: pill + board top, no yellow bar.
	var pill: Rect2 = m._turn_pill.get_global_rect()
	var crop := Rect2i(0, maxi(0, int((pill.position.y - 90.0) * f)),
		img.get_width(), int(190.0 * f))
	img.get_region(crop).save_png(OUT + "/topbar-crop.png")
	print("SHOT: topbar-crop.png pill=", pill)

	# CANCEL: idle back, power bar reset/hidden.
	m._handle_drag(sp + Vector2(0, 5))
	await _frames(10)
	_check("cancel: aiming off, bottom power bar reset",
		not bv.aim_visible and m._aim_power == 0.0
		and not m._power_bar.visible)

	m.queue_free()
	await _frames(3)
	for k in snap:
		Save.set(k, snap[k])
	Save.save()
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
