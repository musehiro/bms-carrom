extends Node

## Dec 15 safeguard test (user 10:40-11:34 instructions):
## - VS searching cycles supplied faces + tick; rings rotate
## - stage card tap enters that stage; swipe slides; back leaves
## - pocket stack: small pieces stack in pocket, queen included,
##   returned piece leaves the stack
## - physics collision/wall events fire for real hit sounds
## - Sfx has click/back/scroll/slide/tick/piece_hit/pocket paths
## - bot identity built for a claimed index (face/flag match)
## Run: godot --headless --path . res://tests/dec15_safeguard_test.tscn

var _passed := 0
var _failed := 0
var _chosen: Array = []
var _closed := false

func _check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		_passed += 1
		print("PASS: ", name)
	else:
		_failed += 1
		print("FAIL: ", name, " ", detail)

func _ready() -> void:
	_run()

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame

func _run() -> void:
	# --- Sfx paths exist ---
	for m in ["ui_click", "ui_back", "ui_scroll", "ui_slide", "ui_tick", "piece_hit", "pocket", "cushion"]:
		_check("sfx has " + m, Sfx.has_method(m))

	# --- Physics collision + wall events ---
	var pieces := CarromPhysics.setup_pieces()
	var striker: Dictionary = pieces[pieces.size() - 1]
	striker["vel"] = Vector2(0, -900)
	var events: Array = []
	var saw_collision := false
	for i in range(240):
		events.clear()
		CarromPhysics.step(pieces, CarromPhysics.FIXED_DT, events)
		for ev in events:
			if String(ev["type"]) == "collision" and float(ev["force"]) > 25.0:
				saw_collision = true
		if CarromPhysics.all_stopped(pieces):
			break
	_check("physics collision event fires", saw_collision)
	var wall_pieces := [CarromPhysics.make_piece("white", CarromPhysics.BOARD_CENTER + Vector2(-290, 0))]
	wall_pieces[0]["vel"] = Vector2(-800, 0)
	events.clear()
	for i in range(60):
		CarromPhysics.step(wall_pieces, CarromPhysics.FIXED_DT, events)
	_check("physics wall event fires", events.any(func(e): return String(e["type"]) == "wall"))

	# --- Pocket stack ---
	var bv := BoardView.new()
	add_child(bv)
	await _frames(2)
	bv.add_to_pocket("white", 0)
	bv.add_to_pocket("queen", 0)
	bv.add_to_pocket("black", 0)
	bv.add_to_pocket("striker", 0)
	_check("pocket stack holds 3 (striker excluded)", bv.pocketed_stack.size() == 3, str(bv.pocketed_stack))
	_check("queen small among colours in stack", String(bv.pocketed_stack[1]["kind"]) == "queen")
	bv.remove_from_pocket("queen")
	_check("returned queen leaves stack", bv.pocketed_stack.size() == 2)
	bv.queue_free()

	# --- Bot identity for claimed index ---
	var ident: Dictionary = preload("res://scripts/bot_identity.gd").make_with_index(25, 3, 1000)
	_check("claimed slot 25 = american name/flag + cartoon icon (Dec 17)",
		String(ident["flag_kind"]) == "usa" and AvatarCatalog.is_unlocked(String(ident["avatar_id"]), int(ident["level"])), String(ident["avatar_id"]))
	_check("claimed identity never labelled Bot", not String(ident["name"]).to_lower().contains("bot"))
	var ident2: Dictionary = preload("res://scripts/bot_identity.gd").make_with_index(3, 3, 1000)
	_check("claimed slot 3 = indian name + india flag + cartoon icon",
		AvatarCatalog.is_icon_id(String(ident2["avatar_id"])) and String(ident2["flag_kind"]) == "india")

	# --- Stage carousel: tap enters, swipe slides, back leaves ---
	var car = preload("res://scripts/stage_carousel.gd").new()
	add_child(car)
	await _frames(3)
	car.stage_chosen.connect(func(id, fee, reward): _chosen = [id, fee, reward])
	car.closed.connect(func(): _closed = true)
	# Tap centre card (index 5 = colombo) via its button.
	var btn: Button = car._card_buttons[5]
	btn.button_down.emit()
	btn.button_up.emit()
	_check("stage card tap enters that stage", _chosen.size() == 3 and String(_chosen[0]) != "", str(_chosen))
	# Swipe left on a card: slides, enters nothing new.
	_chosen = []
	var before: int = car.index
	car._press_pos = get_viewport().get_mouse_position() + Vector2(200, 0)
	car._on_card_released(car.index)
	_check("stage swipe slides + no enter", car.index == before + 1 and _chosen.is_empty(),
		"index %d->%d chosen %s" % [before, car.index, str(_chosen)])
	# Back button present + leaves.
	var back_btn = car.get_node_or_null("BackButton")
	_check("stage back button present", back_btn != null)
	if back_btn != null:
		back_btn.pressed.emit()
	_check("stage back leaves list", _closed)
	car.queue_free()
	await _frames(2)

	# --- VS searching: faces cycle, rings rotate, ad in empty band ---
	var vs := VsPairingScreen.new()
	vs.setup_search("Player", 1, 2, 0)
	add_child(vs)
	await _frames(3)
	var first_face := ""
	for card in vs._right_cards:
		first_face = String((card["view"] as Control).get("_pic").texture.resource_path) if (card["view"] as Control).get("_pic").texture != null else ""
	vs._process(0.75) # one slot step: face changes + tick
	var second_face := ""
	for card in vs._right_cards:
		second_face = String((card["view"] as Control).get("_pic").texture.resource_path) if (card["view"] as Control).get("_pic").texture != null else ""
	_check("VS waiting face cycles", first_face != "" and second_face != "" and first_face != second_face,
		first_face + " -> " + second_face)
	var ring_before: float = vs._left_cards[0]["view"].ring_angle
	vs._process(0.5)
	_check("VS profile rings rotate", vs._left_cards[0]["view"].ring_angle > ring_before)
	_check("VS ad slot at bottom band (Dec 16 design)",
		vs._ad_slot.position.y > vs.size.y * 0.55,
		"ad_y=%f h=%f board_y=%f" % [vs._ad_slot.position.y, vs.size.y, vs._board_strip.position.y])
	# 364 design px at 1640 height; headless viewport is 1280 tall.
	_check("VS emblem bigger than before", vs._emblem.size.x >= 364.0 * clampf(vs.size.y / 1640.0, 0.72, 1.0) - 1.0, str(vs._emblem.size))
	vs.queue_free()

	print("[Dec15Safeguard] %d passed, %d failed" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
