extends Node
## Dec 16 freeze stress: cycle EVERY main screen enter/back many
## times, striker modal open/close, equipment tabs, slider with
## every selected disc. SCRIPT ERROR must stay 0; node count must
## return to baseline (no leaked screens/tweens).
const OUT_DIR := "/home/hatch/workspace/carrom-prep/dec16-stress/shots"
var _pass := 0
var _fail := 0
func _check(n: String, ok: bool, d: String = "") -> void:
	if ok:
		_pass += 1
		print("STRESS PASS: ", n, " ", d)
	else:
		_fail += 1
		print("STRESS FAIL: ", n, " ", d)
func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame
func _shot(n: String) -> void:
	await _frames(45)
	var img := get_viewport().get_texture().get_image()
	print("SHOT: %s err=%d" % [n, img.save_png(OUT_DIR + "/" + n)])
func _nodes() -> int:
	return int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
func _mem() -> float:
	return Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	Save.player_name = "Bm"
	Save.coins = 1840000
	Save.xp = 1200
	_run()
func _cycle(make: Callable, label: String, rounds: int) -> void:
	for r in range(rounds):
		var s = make.call()
		add_child(s)
		await _frames(6)
		remove_child(s)
		s.queue_free()
		await _frames(3)
	print("STRESS CYCLE %s x%d nodes=%d mem=%.1fMB" % [label, rounds, _nodes(), _mem()])
func _run() -> void:
	await _frames(5)
	var base_nodes := _nodes()
	print("STRESS BASE nodes=%d mem=%.1fMB" % [base_nodes, _mem()])
	# Every page enter/back, many cycles.
	await _cycle(func(): return HomeDec11.new(), "home", 8)
	await _cycle(func(): return EquipmentDec12.new(), "equipment", 8)
	await _cycle(func(): return BotChoiceScreen.new(), "bot-choice", 8)
	await _cycle(func(): return ProfileScreen.new(), "profile", 5)
	await _cycle(func(): return BmsPassScreen.new(), "pass", 5)
	await _cycle(func(): return TourStageSelectScreen.new(), "world-tour", 5)
	await _cycle(func(): return StageCarousel.new(), "stages", 5)
	await _cycle(func(): return LeaderboardDec13.new(), "leaderboard", 5)
	await _cycle(func(): return LuckyShot.new(), "lucky-shot", 5)
	await _cycle(func(): return Chests.new(), "chests", 5)
	# Equipment: all 4 tabs + striker modal open/close x20.
	var eq := EquipmentDec12.new()
	add_child(eq)
	await _frames(10)
	for t in range(4):
		eq.tab = t
		eq._rebuild()
		await _frames(8)
	eq.tab = 0
	eq._rebuild()
	await _frames(8)
	await _shot("01-equipment.png")
	for i in range(20):
		eq._striker_modal(ShopData.striker20(i % 20))
		eq._striker_modal(ShopData.striker20((i + 1) % 20)) # guard: no stack
		await _frames(4)
		for c in eq.get_children():
			if c is ColorRect and c.z_index == 80:
				c.queue_free()
		await _frames(3)
	_check("modal guard no stack", not eq._modal_open)
	remove_child(eq)
	eq.queue_free()
	await _frames(5)
	# Slider: every selected disc + golden trial, round + synced.
	var host := Control.new()
	UiKit.full_rect(host)
	var bg := ColorRect.new()
	bg.color = Color(0.16, 0.05, 0.06)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	host.add_child(bg)
	add_child(host)
	var slider := StrikerSlider.new()
	slider.position = Vector2(0, 700)
	slider.size = Vector2(720, 150)
	host.add_child(slider)
	var discs_ok := true
	for i in range(20):
		Save.equipped_striker = "striker%02d" % (i + 1)
		var tex := slider._selected_striker_texture()
		if tex == null or not tex.resource_path.ends_with("striker%02d.png" % (i + 1)):
			discs_ok = false
		slider.set_value_no_signal(float(i) / 19.0)
		await _frames(2)
	_check("slider disc syncs all 20 selected", discs_ok)
	Save.equipped_striker = "golden"
	var gtex := slider._selected_striker_texture()
	_check("slider golden trial syncs (board rule)", gtex != null and gtex.resource_path.ends_with("striker_golden.png"), str(gtex.resource_path if gtex else "null"))
	Save.equipped_striker = "striker03"
	slider.set_value_no_signal(0.5)
	await _shot("02-slider-disc.png")
	# Rapid slider drag redraws: cached texture, no load per draw.
	var cache_before: int = slider._disc_cache.size()
	for i in range(120):
		slider.set_value_no_signal(0.5 + 0.5 * sin(float(i) * 0.3))
		await _frames(1)
	_check("slider drag uses cache only", slider._disc_cache.size() == cache_before, str(slider._disc_cache.size()))
	remove_child(host)
	host.queue_free()
	await _frames(5)
	# Tin-tin removed, other sounds alive.
	var sfx = get_node_or_null("/root/Sfx")
	var playing_before := 0
	for p in sfx._players:
		if p.playing:
			playing_before += 1
	sfx.ui_tick()
	await _frames(2)
	var playing_after := 0
	for p in sfx._players:
		if p.playing:
			playing_after += 1
	_check("tin-tin ui_tick silent", playing_after <= playing_before, "%d->%d" % [playing_before, playing_after])
	# Leak check: back near baseline.
	await _frames(10)
	print("STRESS END nodes=%d base=%d mem=%.1fMB" % [_nodes(), base_nodes, _mem()])
	_check("no leaked nodes", _nodes() <= base_nodes + 30, "%d vs base %d" % [_nodes(), base_nodes])
	print("STRESS_RESULT pass=%d fail=%d" % [_pass, _fail])
	get_tree().quit(0 if _fail == 0 else 1)
