class_name LeaderboardDec13
extends Control
signal closed
func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	size = get_viewport_rect().size
	var bg := ColorRect.new(); bg.color = Color(0.25,0.02,0.05); bg.set_anchors_preset(Control.PRESET_FULL_RECT); add_child(bg)
	var t := Label.new(); t.text = "LEADERBOARD"; t.add_theme_font_size_override("font_size",52); t.position = Vector2(size.x*0.5-200,60); add_child(t)
	var x := TextureButton.new(); x.texture_normal = load("res://art/shop_dec12/btn5.png"); x.ignore_texture_size = true; x.stretch_mode = TextureButton.STRETCH_SCALE; x.position = Vector2(size.x-110,40); x.size = Vector2(80,80); x.pressed.connect(func() -> void: emit_signal("closed")); add_child(x)
	var names := ["You","Player 2","Player 3","Player 4","Player 5"]
	for i in range(5):
		var l := Label.new(); l.text = "%d.  %s   %d" % [i+1, names[i], 5000-i*700]; l.add_theme_font_size_override("font_size",40); l.position = Vector2(80, 220+i*110); add_child(l)
