class_name FriendsDec13
extends Control
signal closed
var tab := 0
func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	size = get_viewport_rect().size
	var bg := ColorRect.new(); bg.color = Color(0.25,0.02,0.05); bg.set_anchors_preset(Control.PRESET_FULL_RECT); add_child(bg)
	var t := Label.new(); t.text = "FRIENDS"; t.add_theme_font_size_override("font_size",52); t.position = Vector2(size.x*0.5-130,60); add_child(t)
	var x := TextureButton.new(); x.texture_normal = load("res://art/shop_dec12/btn5.png"); x.ignore_texture_size = true; x.stretch_mode = TextureButton.STRETCH_SCALE; x.position = Vector2(size.x-110,40); x.size = Vector2(80,80); x.pressed.connect(func() -> void: emit_signal("closed")); add_child(x)
	var tabs := ["Challenge","Gifts","Inbox"]
	for i in range(3):
		var b := Button.new(); b.text = tabs[i]; b.position = Vector2(24+i*(size.x-48)/3.0,150); b.size = Vector2((size.x-48)/3.0-8,80); b.add_theme_font_size_override("font_size",34); b.pressed.connect(func() -> void: tab = i); add_child(b)
	var l := Label.new(); l.text = "No friends yet"; l.add_theme_font_size_override("font_size",40); l.position = Vector2(80,320); add_child(l)
