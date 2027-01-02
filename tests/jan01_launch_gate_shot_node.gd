extends Node
## Screenshot evidence for the Jan 1 loading gate: real Main
## launch, capture mid-count and at 100 with the button.
## xvfb-run godot --path . res://tests/jan01_launch_gate_shot.tscn -- --out=/abs/dir
var _out := "/tmp"

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.trim_prefix("--out=")
	var main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	# Wait for the gate, capture mid-count.
	var t := 0.0
	while main._launch_gate == null and t < 15.0:
		await get_tree().process_frame
		t += get_process_delta_time()
	await get_tree().create_timer(1.2).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_out + "/gate-mid-count.png")
	print("SHOT mid count=", main._gate_shown)
	# Wait for 100 + button (identity settle or 20 s backstop).
	t = 0.0
	while (main._gate_button == null or not main._gate_button.visible) and t < 35.0:
		await get_tree().process_frame
		t += get_process_delta_time()
	await get_tree().create_timer(0.6).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_out + "/gate-100-button.png")
	print("SHOT at100 count=", main._gate_shown, " button=", main._gate_button != null and main._gate_button.visible)
	get_tree().quit(0)
