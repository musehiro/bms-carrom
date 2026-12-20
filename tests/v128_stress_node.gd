extends Node
## v12.8 stress: cycle Home -> each page -> back many times,
## report node/orphan/memory + open time per cycle.
var _stage: Control = null

func _ready() -> void:
	Save.player_name = "Bm"
	Save.coins = 125000
	Save.gems = 25
	Save.xp = 1200
	Save.matches_played = 12
	Save.matches_won = 7
	Save.tutorial_seen = true
	Save.bms_pass_season = BmsPass.current_season_id()
	Save.bms_pass_claimed = []
	Supabase.configured = false
	_stage = Control.new()
	UiKit.full_rect(_stage)
	add_child(_stage)
	_run()

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame

func _stats(tag: String) -> void:
	print("STRESS %s nodes=%d orphans=%d mem_static_mb=%.1f tex_mem_mb=%.1f" % [
		tag,
		int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0])

func _show(node: Node) -> int:
	var t0 := Time.get_ticks_msec()
	for c in _stage.get_children():
		c.queue_free()
	await _frames(3)
	_stage.add_child(node)
	await _frames(10)
	return Time.get_ticks_msec() - t0

func _run() -> void:
	await _frames(10)
	_stats("start")
	var pages := ["home", "shop", "equipment", "pass", "carousel", "friends", "leaderboard", "profile"]
	for cycle in range(6):
		var times := {}
		for page in pages:
			var node: Node = null
			match page:
				"home": node = preload("res://scripts/home_dec11.gd").new()
				"shop": node = preload("res://scripts/shop_dec12.gd").new()
				"equipment": node = preload("res://scripts/equipment_dec12.gd").new()
				"pass": node = BmsPassScreen.new()
				"carousel":
					node = preload("res://scripts/stage_carousel.gd").new()
					node.mode_name = "Carrom"
					node.pieces = 9
				"friends": node = preload("res://scripts/friends_dec13.gd").new()
				"leaderboard": node = preload("res://scripts/leaderboard_dec13.gd").new()
				"profile": node = ProfileScreen.new()
			times[page] = await _show(node)
		print("STRESS cycle %d open_ms %s" % [cycle, str(times)])
		_stats("cycle %d" % cycle)
	for c in _stage.get_children():
		c.queue_free()
	await _frames(30)
	_stats("empty-after-cycles")
	print("STRESS DONE")
	get_tree().quit()
