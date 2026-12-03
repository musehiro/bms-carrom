extends Node

## v9 home render check (manual eyes-on verification, NOT part of
## the test runner): boots the real Main scene under Xvfb at
## 720x1280 and saves /tmp/v9-home.png — the user's no-blur rule:
## the full home art must be visible everywhere, buttons sitting
## cleanly on top, no blur/panel smearing the art behind any button.
## Run: xvfb-run -a godot --resolution 720x1280 --path . res://tests/v9_home_render.tscn
## Exit 0 when the PNG is written.

const OUT := "/tmp/v9-home.png"

func _ready() -> void:
	var home := HomeScreen.new()
	add_child(home)
	await _frames(30)
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png(OUT)
	print("SHOT: %s err=%d size=%s" % [OUT, err, str(img.get_size())])
	get_tree().quit(0)

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame
