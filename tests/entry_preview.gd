extends Node
func _ready() -> void:
	var e = preload("res://scripts/entry_screen.gd").new()
	add_child(e)
	for i in range(40):
		await get_tree().process_frame
		if i % 4 == 0:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("user:///login-f%02d.png" % i)
	print("DONE")
	get_tree().quit()
