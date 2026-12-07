extends Node
## Render the DISC POOL mode popup (same construction as
## Main._on_discpool_chosen) at 720x1640 to verify the buttons are
## shorter (420 wide, centred) and thicker (96 tall).
## Run: xvfb-run -a godot --display-driver x11 --rendering-driver opengl3
##   --resolution 720x1640 --path . res://tests/discpool_popup_shot.tscn

func _ready() -> void:
	var stage := Control.new()
	stage.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(stage)
	# Dark backdrop like the home screen behind the popup.
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.05, 0.12)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	stage.add_child(bg)
	var pop: Dictionary = UiKit.popup_window("DISC POOL", Vector2(560, 460))
	stage.add_child(pop["dim"])
	var box: VBoxContainer = pop["box"]
	box.add_child(UiKit.body_label("Pot all your pucks to win — no queen. 4 pucks a side in 1 vs 1.", 20))
	var online := UiKit.gold_button("PLAY ONLINE", 24)
	online.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	online.custom_minimum_size = Vector2(420, 96)
	box.add_child(online)
	box.add_child(UiKit.muted_label("Staked match — winner takes the pot.", 16))
	var bot := UiKit.dark_button("PRACTICE VS BOT — FREE", 22)
	bot.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	bot.custom_minimum_size = Vector2(420, 96)
	box.add_child(bot)
	box.add_child(UiKit.muted_label("Free practice vs a random bot — no coins needed.", 16))
	# Report the actual rendered sizes, then capture.
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	print("ONLINE button rect=", online.get_global_rect(), " size_flags_h=", online.size_flags_horizontal)
	print("BOT button rect=", bot.get_global_rect(), " size_flags_h=", bot.size_flags_horizontal)
	var img := get_viewport().get_texture().get_image()
	var path := "user://discpool-popup.png"
	img.save_png(path)
	print("saved ", path)
	get_tree().quit()
