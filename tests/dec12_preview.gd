extends Node

## Dec 12 preview renders: home / stage carousel / coin rewards / VS.
## xvfb-run -a godot --path . --resolution 720x1640 res://tests/dec12_preview.tscn -- --shot-out-dir=<dir>

var _out := "user://"

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot-out-dir="):
			_out = a.trim_prefix("--shot-out-dir=")
	_run()

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame

func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(_out + "/" + name + ".png")
	print("SHOT ", name, " ", img.get_size())

func _run() -> void:
	var home = preload("res://scripts/home_dec11.gd").new()
	add_child(home)
	await _frames(30)
	await _shot("01-home")
	home.queue_free()
	await _frames(3)
	var car = preload("res://scripts/stage_carousel.gd").new()
	add_child(car)
	await _frames(10)
	await _shot("02-stages")
	car.queue_free()
	await _frames(3)
	var flow = preload("res://scripts/win_lose_flow.gd").new()
	flow.won = true
	add_child(flow)
	flow.show_coin_rewards()
	await _frames(10)
	await _shot("03-coin-rewards")
	flow.show_vs()
	await _frames(10)
	await _shot("04-winner-vs")
	flow.won = false
	flow.show_coin_rewards()
	await _frames(10)
	await _shot("05-refund")
	var eq = preload("res://scripts/equipment_dec12.gd").new()
	add_child(eq)
	await _shot("06-equipment")
	eq.queue_free()
	var shop = preload("res://scripts/shop_dec12.gd").new()
	add_child(shop)
	await _shot("07-shop")
	get_tree().quit()
