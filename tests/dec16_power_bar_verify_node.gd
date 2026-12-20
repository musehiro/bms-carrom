extends Node
## Dec 16 verify (user): power pull bar colour from the ACTUAL pull
## fraction, continuous — small pull green, growing pull yellow then
## orange, full pull red; fill amount matches the pull; resets on
## release and on cancel. Driven through the real aiming state
## (_handle_drag with real pull lengths), not a staged recolour.
## Also: points row above board + mirrored profiles not regressed
## (geometry spot-checks here; full suites run separately).
## Screenshots low/mid/full, NO APK.
## xvfb-run godot --resolution 720x1640 --path . \
##   res://tests/dec16_power_bar_verify.tscn -- <outdir>
var OUT := "/tmp/powerbar"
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
	await _frames(20)
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + "/" + nm)
	print("SHOT: ", nm, " ", img.get_size())
	# Crop of the bar band (bottom of screen) for a close eye-check.
	var h := img.get_height()
	var crop := img.get_region(Rect2i(0, maxi(0, h - int(h * 0.16)),
		img.get_width(), int(h * 0.16)))
	crop.save_png(OUT + "/" + nm.replace(".png", "-barcrop.png"))
	print("SHOT: ", nm.replace(".png", "-barcrop.png"), " ", crop.get_size())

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
			"world_rank", "matches_played"]:
		snap[k] = Save.get(k)
	Save.player_name = "Buddhika"
	Save.xp = 56 * 500 + 100 # Lv 57
	Save.coins = 125000
	Save.tutorial_seen = true
	Save.world_rank = 0

	# Colour ramp itself: continuous stops green->yellow->orange->red.
	var c0 := MatchScreen.power_bar_color(0.0)
	var c20 := MatchScreen.power_bar_color(0.20)
	var c45 := MatchScreen.power_bar_color(0.45)
	var c60 := MatchScreen.power_bar_color(0.60)
	var c75 := MatchScreen.power_bar_color(0.75)
	var c100 := MatchScreen.power_bar_color(1.0)
	print("RAMP 0=", c0, " .2=", c20, " .45=", c45, " .6=", c60,
		" .75=", c75, " 1=", c100)
	_check("small pull green", c20.g > c20.r + 0.15 and c20.g > c20.b,
		"c20=%s" % c20)
	_check("mid pull yellow", c45.r > 0.9 and c45.g > 0.7 and c45.b < 0.25,
		"c45=%s" % c45)
	_check("growing pull orange", c60.r > 0.9 and c60.g > 0.35
		and c60.g < 0.75 and c75.g < c60.g, "c60=%s c75=%s" % [c60, c75])
	_check("full pull red", c100.r > 0.85 and c100.g < 0.25 and c100.b < 0.2,
		"c100=%s" % c100)
	_check("ramp continuous (every step its own colour)",
		c0 != c20 and c20 != c45 and c45 != c60 and c60 != c75
		and c75 != c100 and c0.r < c20.r and c20.r < c45.r
		and c45.g > c75.g and c75.g > c100.g)

	var BotId = preload("res://scripts/bot_identity.gd")
	var identity: Dictionary = BotId.make_with_index(3, 5, 4 * 500)
	var bot_name := String(identity["name"])
	var m := MatchScreen.new()
	m.setup("tour", int(identity["difficulty"]), 1, bot_name,
		int(identity["level"]), null, 0, 5000, 5000, false, false,
		"classic", identity)
	m.pot_from_pairing = 10000
	m.opponent_is_matchmaking_bot = true # legend shows as online
	add_child(m)
	await _frames(25)
	if m.rules_state.has("pocketed"):
		m.rules_state["pocketed"] = [3, 5]
		m._update_hud()
	await _frames(10)

	# Points row / mirrored-profile regression spot-checks.
	var vp := get_viewport().get_visible_rect().size
	var legend: Control = m._point_legend
	var lr := legend.get_global_rect()
	var board_img := _find(m, "BoardImage") as Control
	var br := board_img.get_global_rect()
	var turn := m._turn_pill.get_global_rect()
	print("GEOM vp=", vp, " legend=", lr, " board=", br, " turn=", turn,
		" striker=", m._striker["pos"], " phase=", m.phase,
		" turn_seat=", m.rules_state.get("turn", -1),
		" local=", m.local_seat)
	_check("points row above board, banner clear, centred",
		legend.visible and lr.end.y <= br.position.y + 1.5
		and not lr.intersects(turn)
		and absf(lr.get_center().x - vp.x * 0.5) <= 1.5,
		"legend=%s board=%s turn=%s" % [lr, br, turn])

	m.turn_time_left = 999.0 # freeze clock so the toast can clear
	await _frames(240) # let the opening toast clear for clean shots
	# Real aiming state: drag pulls of exact lengths (280 = full).
	m._dragging = true
	m._drag_mode = "aim"
	var sp: Vector2 = m._striker["pos"]
	var stages := [
		["low", 56.0, "power-low.png"],   # 0.20 green
		["mid", 154.0, "power-mid.png"],  # 0.55 yellow-orange
		["full", 280.0, "power-full.png"], # 1.00 red
	]
	for st in stages:
		var pull_len := float(st[1])
		m._handle_drag(sp + Vector2(0, pull_len))
		await _frames(5)
		var frac := pull_len / 280.0
		var col: Color = m._power_fill.bg_color
		print("STAGE ", st[0], " pull=", pull_len, " aim_power=",
			m._aim_power, " bar_value=", m._power_bar.value,
			" visible=", m._power_bar.visible, " fill=", col)
		_check(st[0] + " pull: fill matches pull, colour from fraction",
			m._power_bar.visible
			and absf(m._aim_power - frac) < 0.001
			and absf(m._power_bar.value - frac * 100.0) < 0.01
			and col == MatchScreen.power_bar_color(frac),
			"value=%f fill=%s" % [m._power_bar.value, col])
		await _shot(String(st[2]))
	_check("full pull is red on the bar",
		m._power_fill.bg_color.r > 0.85 and m._power_fill.bg_color.g < 0.25)

	# Cancel: push the pull back under the deadzone.
	m._handle_drag(sp + Vector2(0, 5))
	await _frames(5)
	_check("cancel resets bar + aim power (no stale shot)",
		not m._power_bar.visible and m._power_bar.value == 0.0
		and m._aim_power == 0.0
		and m._power_fill.bg_color == MatchScreen.power_bar_color(0.0),
		"value=%f aim=%f" % [m._power_bar.value, m._aim_power])

	# Release below shoot threshold: no shot, bar reset.
	m._handle_drag(sp + Vector2(0, 14)) # 0.05 < 0.08
	await _frames(3)
	var rel := InputEventMouseButton.new()
	rel.button_index = MOUSE_BUTTON_LEFT
	rel.pressed = false
	rel.position = sp + Vector2(0, 14)
	m._unhandled_input(rel)
	await _frames(5)
	_check("release (weak pull) resets, no shot fired",
		not m._power_bar.visible and m._power_bar.value == 0.0
		and m._aim_power == 0.0 and m.phase == "place",
		"phase=%s aim=%f" % [m.phase, m._aim_power])

	# Full pull + release: shot fires, bar resets for the next shot.
	m._dragging = true
	m._drag_mode = "aim"
	m._handle_drag(sp + Vector2(0, 280))
	await _frames(3)
	_check("re-pull after reset starts clean then full red again",
		m._power_bar.visible and m._power_bar.value == 100.0
		and m._power_fill.bg_color == MatchScreen.power_bar_color(1.0))
	m._unhandled_input(rel)
	await _frames(10)
	_check("release (full pull) shoots and resets bar",
		not m._power_bar.visible and m._power_bar.value == 0.0
		and m._aim_power == 0.0 and m.phase != "place",
		"phase=%s aim=%f" % [m.phase, m._aim_power])

	m.queue_free()
	await _frames(3)
	for k in snap:
		Save.set(k, snap[k])
	Save.save()
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
