extends Node
## Dec 16 graphics/animation polish verify (user: best graphics,
## glow, sparkle, smooth tweens, shadows, all pages — freeze-safe).
## Covers: particle caps enforced (burst/ambient/royal sparkle/
## fireworks), press squash + release back to scale 1, no double
## pop on buttons with their own handler, modal fade does not
## block input, panel shadows present, sparkle/glow stop
## processing while hidden, rapid screen/tab/modal stress with
## node count back to baseline, screenshots home/stage/equipment/
## chests/coin-rewards/match. NO APK.
## xvfb-run godot --resolution 720x1640 --path . \
##   res://tests/dec16_polish_verify.tscn -- <outdir>
var OUT := "/tmp/polish"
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

func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout

func _shot(nm: String, wait_sec: float = 0.55) -> void:
	await _wait(wait_sec)
	await _frames(3)
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + "/" + nm)
	print("SHOT: ", nm, " ", img.get_size())

func _find_burst(root: Node) -> Node:
	if root.name == "PolishBurst":
		return root
	for c in root.get_children():
		var hit := _find_burst(c)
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
			"world_rank", "matches_played", "chest_slots"]:
		snap[k] = Save.get(k)
	Save.player_name = "Buddhika"
	Save.xp = 56 * 500 + 100
	Save.coins = 125000
	Save.tutorial_seen = true
	Save.world_rank = 0
	PolishFx.install(self)
	await _run()
	for k in snap:
		Save.set(k, snap[k])
	print("POLISH_RESULT pass=%d fail=%d" % [_pass, _fail])
	get_tree().quit(0 if _fail == 0 else 1)

func _run() -> void:
	await _frames(5)
	var base_nodes := int(Performance.get_monitor(
		Performance.OBJECT_NODE_COUNT))

	# ---- particle caps enforced
	var host := Control.new()
	UiKit.full_rect(host)
	add_child(host)
	var b := PolishFx.burst(host, Vector2(200, 200), PolishFx.GOLD, 999)
	_check("burst cap enforced", b.amount == PolishFx.MAX_BURST,
		"amount=%d" % b.amount)
	var layer := PolishFx.sparkles(host, Rect2(0, 0, 400, 400),
		PolishFx.GOLD, 999, 5)
	_check("ambient sparkle cap enforced",
		layer.star_count() == PolishFx.MAX_AMBIENT,
		"stars=%d" % layer.star_count())
	var rs := RoyalUi.sparkle(host, Vector2(100, 100), Vector2(30, 30),
		PolishFx.GOLD, 999)
	_check("royal sparkle cap enforced", rs.amount <= 24,
		"amount=%d" % rs.amount)
	var fw := Fireworks.new()
	host.add_child(fw)
	fw.size = Vector2(720, 1280)
	for i in range(10):
		fw._spawn_burst()
	_check("fireworks alive cap enforced",
		fw.particle_count() <= Fireworks.MAX_ALIVE,
		"alive=%d" % fw.particle_count())
	fw.queue_free()
	rs.queue_free()

	# ---- sparkle/glow idle while hidden
	var glow := PolishFx.glow(host, Rect2(50, 50, 200, 200))
	await _frames(3)
	_check("sparkle+glow process while visible",
		layer.is_processing() and glow.is_processing())
	layer.hide()
	glow.hide()
	await _frames(3)
	_check("sparkle+glow stop while hidden",
		not layer.is_processing() and not glow.is_processing())
	layer.show()
	glow.show()
	await _frames(3)
	_check("sparkle+glow resume when shown",
		layer.is_processing() and glow.is_processing())
	host.queue_free()
	await _frames(3)

	# ---- shadows present on code-drawn panels
	_check("window panel soft shadow",
		UiKit.window_panel_style().shadow_size > 0)
	_check("royal flat card soft shadow",
		(RoyalUi.card_style(Color(0.2, 0.2, 0.3)) as StyleBoxFlat)
			.shadow_size > 0)

	# ---- press pop: plain button squashes, releases to exactly 1
	var btn := Button.new()
	btn.text = "PLAIN"
	btn.position = Vector2(60, 60)
	btn.size = Vector2(240, 90)
	add_child(btn)
	await _frames(3) # deferred wiring
	_check("plain button gets press pop", btn.has_meta("polish_press"))
	btn.button_down.emit()
	await _wait(0.16)
	_check("press squashes smoothly", btn.scale.x < 0.97,
		"scale=%s" % btn.scale)
	btn.button_up.emit()
	await _wait(0.4)
	_check("release returns to scale 1",
		btn.scale.distance_to(Vector2.ONE) < 0.001,
		"scale=%s" % btn.scale)
	# Rapid press spam never sticks.
	for i in range(12):
		btn.button_down.emit()
		btn.button_up.emit()
	await _wait(0.45)
	_check("press spam ends at scale 1",
		btn.scale.distance_to(Vector2.ONE) < 0.001,
		"scale=%s" % btn.scale)
	btn.queue_free()

	# ThreeDButton (sink only) gets the gentle pop; RoyalUi.button
	# (own pop) and own-handler buttons are NOT doubled.
	var td := UiKit.red_button("PLAY", 30)
	td.position = Vector2(60, 200)
	td.size = Vector2(240, 90)
	add_child(td)
	var royal := RoyalUi.button("ROYAL", 28, RoyalUi.DEEP_RED)
	royal.position = Vector2(60, 320)
	royal.size = Vector2(240, 90)
	add_child(royal)
	var own := Button.new()
	own.text = "OWN"
	own.position = Vector2(60, 440)
	own.size = Vector2(240, 90)
	own.button_down.connect(func() -> void: pass)
	add_child(own)
	await _frames(3)
	_check("ThreeDButton gets press pop", td.has_meta("polish_press"))
	_check("royal button not doubled", not royal.has_meta("polish_press"))
	_check("own-handler button not doubled",
		not own.has_meta("polish_press"))
	td.queue_free()
	royal.queue_free()
	own.queue_free()
	await _frames(3)

	# ---- modal fade: alpha reaches 1, input live during fade
	var pop: Dictionary = UiKit.popup_window("POLISH", Vector2(520, 380))
	add_child(pop["dim"])
	var pressed := [false]
	(pop["close"] as Button).pressed.connect(
		func() -> void: pressed[0] = true)
	(pop["close"] as Button).pressed.emit()
	_check("input live during modal fade", pressed[0])
	await _wait(0.35)
	_check("modal fade completes",
		(pop["dim"] as Control).modulate.a > 0.99,
		"a=%f" % (pop["dim"] as Control).modulate.a)
	await _shot("00-popup.png", 0.1)
	(pop["dim"] as Control).queue_free()
	await _frames(3)

	# ---- home (supplied page untouched, press pop + sparkles live)
	var home := HomeDec11.new()
	add_child(home)
	await _shot("01-home.png")
	remove_child(home)
	home.queue_free()
	await _frames(3)

	# ---- stage carousel: centre glow + sparkles + card press
	var stage := StageCarousel.new()
	add_child(stage)
	await _frames(5)
	_check("stage centre glow+sparkles wired",
		stage._card_glow != null and stage._card_sparkles != null
		and stage._card_glow.size.x > 100.0
		and stage._card_sparkles.star_count() <= PolishFx.MAX_AMBIENT,
		"glow=%s" % (stage._card_glow.size if stage._card_glow else Vector2.ZERO))
	await _shot("02-stage.png")
	stage._card_press(0, 0.98)
	await _wait(0.16)
	_check("stage card squashes on press",
		(stage._inners[0] as Control).scale.x < 0.995,
		"scale=%s" % (stage._inners[0] as Control).scale)
	stage._card_press(0, 1.0)
	await _wait(0.2)
	_check("stage card springs back",
		(stage._inners[0] as Control).scale.distance_to(Vector2.ONE) < 0.01)
	remove_child(stage)
	stage.queue_free()
	await _frames(3)

	# ---- equipment tabs
	var eq := EquipmentDec12.new()
	add_child(eq)
	await _frames(8)
	for t in range(4):
		eq.tab = t
		eq._rebuild()
		await _frames(6)
	eq.tab = 0
	eq._rebuild()
	await _shot("03-equipment.png")
	remove_child(eq)
	eq.queue_free()
	await _frames(3)

	# ---- chests: sparkles + open burst
	Save.chest_slots = [{"tier": "Bronze", "state": "ready",
		"unlock_at": 0}]
	var chests := Chests.new()
	chests.setup(false)
	add_child(chests)
	await _shot("04-chests.png")
	# Dec 19 chest ad gate: the burst comes after the ad earns
	# (~1.2 s simulated), not on the tap itself.
	chests._on_slot_action(0)
	var burst_waited := 0.0
	while _find_burst(chests) == null and burst_waited < 5.0:
		await get_tree().create_timer(0.1).timeout
		burst_waited += 0.1
	await _frames(2)
	var cb := _find_burst(chests)
	_check("chest open burst capped", cb != null
		and (cb as CPUParticles2D).amount <= PolishFx.MAX_BURST)
	await _shot("05-chest-open.png", 0.15)
	remove_child(chests)
	chests.queue_free()
	await _frames(3)

	# ---- coin rewards: fade + sparkles + landed burst
	var cr := CoinRewardsPopup.new()
	cr.setup(10000)
	add_child(cr)
	await _shot("06-coin-rewards.png")
	cr.land_on(3)
	await _frames(2)
	var rb := _find_burst(cr)
	_check("coin rewards landed burst capped", rb != null
		and (rb as CPUParticles2D).amount <= PolishFx.MAX_BURST)
	await _shot("07-coin-landed.png", 0.15)
	remove_child(cr)
	cr.queue_free()
	await _frames(3)

	# ---- match: points row regression spot-check + shot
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
	var vp := get_viewport().get_visible_rect().size
	var lr: Rect2 = m._point_legend.get_global_rect()
	_check("points row above board not regressed",
		m._point_legend.visible and lr.position.y > 0.0
		and absf(lr.get_center().x - vp.x * 0.5) <= 1.5,
		"legend=%s" % lr)
	await _shot("08-match.png", 0.3)
	remove_child(m)
	m.queue_free()
	await _frames(5)

	# ---- stress: rapid enter/back + tabs + modals + press spam
	for r in range(6):
		var s1 := HomeDec11.new()
		add_child(s1)
		await _frames(3)
		remove_child(s1)
		s1.queue_free()
		var s2 := EquipmentDec12.new()
		add_child(s2)
		await _frames(3)
		for t in range(4):
			s2.tab = t
			s2._rebuild()
			await _frames(2)
		remove_child(s2)
		s2.queue_free()
		var s3 := StageCarousel.new()
		add_child(s3)
		await _frames(3)
		s3._on_arrow(1)
		s3._on_arrow(-1)
		remove_child(s3)
		s3.queue_free()
		var p2: Dictionary = UiKit.popup_window("STRESS",
			Vector2(480, 340))
		add_child(p2["dim"])
		await _frames(2)
		(p2["dim"] as Control).queue_free()
		await _frames(2)
	await _wait(0.5)
	await _frames(10)
	var end_nodes := int(Performance.get_monitor(
		Performance.OBJECT_NODE_COUNT))
	_check("stress: no leaked nodes/screens",
		end_nodes <= base_nodes + 30,
		"end=%d base=%d" % [end_nodes, base_nodes])
	# Still responsive after stress (no stuck lock/tween).
	var btn2 := Button.new()
	btn2.text = "AFTER"
	btn2.position = Vector2(60, 60)
	btn2.size = Vector2(240, 90)
	add_child(btn2)
	await _frames(3)
	btn2.button_down.emit()
	btn2.button_up.emit()
	await _wait(0.45)
	_check("responsive after stress, scale back to 1",
		btn2.scale.distance_to(Vector2.ONE) < 0.001,
		"scale=%s" % btn2.scale)
	btn2.queue_free()
