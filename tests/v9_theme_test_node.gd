extends Node

## v9 theme test (deep-red + gold): UiKit gradient/gold-title/popup-dim
## helpers, the restyled VS screen (gradient background, shield stage
## badge, gold VS, tip line + mode label), the 2v2 Invite slots + their
## signal, the rotating loading-screen tips, the ThreeDButton sub-label,
## the light-wood board backdrop, and the forbidden-names check (no
## copied names anywhere in the new code).
## Run: godot --headless --path . res://tests/v9_theme_test.tscn
## Exit 0 = all pass, 1 = any fail.

var _passed := 0
var _failed := 0
var _done := false
var _wait := 0.0
var _invite_seats: Array = []

func _on_invite_capture(seat: int) -> void:
	_invite_seats.append(seat)

func _ready() -> void:
	_run()

func _process(delta: float) -> void:
	if _done:
		return
	_wait += delta
	if _wait > 60.0:
		print("[V9ThemeTest] TIMEOUT")
		_done = true
		get_tree().quit(1)

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame

func _check(test_name: String, cond: bool, detail: String = "") -> void:
	if cond:
		_passed += 1
		print("PASS: ", test_name)
	else:
		_failed += 1
		print("FAIL: ", test_name, (" — " + detail if detail != "" else ""))

func _count_labels(node: Node, text_want: String) -> int:
	var n := 0
	if node is Label and String((node as Label).text) == text_want:
		n += 1
	for c in node.get_children():
		n += _count_labels(c, text_want)
	return n

func _find_label(node: Node, text_want: String) -> Label:
	if node is Label and String((node as Label).text) == text_want:
		return node
	for c in node.get_children():
		var found := _find_label(c, text_want)
		if found != null:
			return found
	return null

func _find_named(node: Node, node_name: String) -> Node:
	if node.name == node_name:
		return node
	for c in node.get_children():
		var found := _find_named(c, node_name)
		if found != null:
			return found
	return null

func _payload_4p() -> Dictionary:
	return {"mode": "4p", "your_seat": 0, "breaker_seat": 0, "match_id": "match-v9-4p",
		"players": [{"id": "a", "name": "Bm", "level": 2, "stake": 100, "seat": 0},
			{"id": "b", "name": "vishan", "level": 1, "stake": 100, "seat": 1},
			{"id": "c", "name": "Nimal", "level": 3, "stake": 100, "seat": 2},
			{"id": "d", "name": "Saman", "level": 5, "stake": 100, "seat": 3}]}

func _run() -> void:
	# ---- 1. UiKit deep-red gradient helpers ----
	var tex := UiKit.deep_red_gradient_texture()
	_check("theme 1: gradient top is our neon navy #10182B",
		tex.gradient.get_color(0).is_equal_approx(UiKit.DEEP_RED_TOP)
		and tex.gradient.get_color(0).is_equal_approx(Color(0.063, 0.094, 0.169)),
		str(tex.gradient.get_color(0)))
	_check("theme 1: gradient bottom is our neon navy #060A15",
		tex.gradient.get_color(1).is_equal_approx(UiKit.DEEP_RED_BOTTOM)
		and tex.gradient.get_color(1).is_equal_approx(Color(0.024, 0.039, 0.082)),
		str(tex.gradient.get_color(1)))
	_check("theme 1: gradient runs vertically (top -> bottom)",
		tex.fill_from == Vector2(0, 0) and tex.fill_to == Vector2(0, 1),
		"from=%s to=%s" % [str(tex.fill_from), str(tex.fill_to)])
	_check("theme 1: gradient top is lighter than the bottom (reads as a gradient)",
		UiKit.DEEP_RED_TOP.get_luminance() > UiKit.DEEP_RED_BOTTOM.get_luminance())
	var bg := UiKit.red_gradient_background()
	_check("theme 1: screen background is a TextureRect with the gradient",
		bg is TextureRect and (bg as TextureRect).texture is GradientTexture2D)
	_check("theme 1: screen background never eats taps",
		bg.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	bg.free()

	# ---- 2. Gold title helper ----
	var gt := UiKit.gold_title("VS", 88)
	_check("theme 2: gold title uses GOLD_LIGHT",
		gt.get_theme_color("font_color").is_equal_approx(UiKit.GOLD_LIGHT))
	_check("theme 2: gold title has a dark outline",
		gt.get_theme_constant("outline_size") >= 4
		and gt.get_theme_color("font_outline_color").is_equal_approx(UiKit.GOLD_OUTLINE_DARK),
		"outline=%d" % gt.get_theme_constant("outline_size"))
	_check("theme 2: gold title is Baloo 2 Bold",
		String(gt.get_theme_font("font").resource_path).contains("Baloo2-Bold"),
		String(gt.get_theme_font("font").resource_path))
	_check("theme 2: gold title is centred",
		gt.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER)
	gt.free()

	# ---- 3. Popup dim variant ----
	var pop_default: Dictionary = UiKit.popup_window("TEST", Vector2(400, 300))
	_check("theme 3: popup dim defaults to the old black 0.6",
		(pop_default["dim"] as ColorRect).color.is_equal_approx(Color(0, 0, 0, 0.6)),
		str((pop_default["dim"] as ColorRect).color))
	(pop_default["dim"] as ColorRect).queue_free()
	var pop_red: Dictionary = UiKit.popup_window("TEST", Vector2(400, 300), UiKit.DEEP_RED_DIM)
	_check("theme 3: popup dim takes the deep-red variant",
		(pop_red["dim"] as ColorRect).color.is_equal_approx(UiKit.DEEP_RED_DIM),
		str((pop_red["dim"] as ColorRect).color))
	_check("theme 3: neon dim is navy-tinted, not plain black",
		(UiKit.DEEP_RED_DIM.b > UiKit.DEEP_RED_DIM.r and UiKit.DEEP_RED_DIM.get_luminance() < 0.1))
	(pop_red["dim"] as ColorRect).queue_free()

	# ---- 4. Loading-screen tips (UiKit list — the screen rotates it) ----
	_check("theme 4: loading tips exist (several, not one)",
		UiKit.LOADING_TIPS.size() >= 5, str(UiKit.LOADING_TIPS.size()))
	var tips_ok := true
	var seen := {}
	for t in UiKit.LOADING_TIPS:
		if not String(t).begins_with("Tip:"):
			tips_ok = false
		if seen.has(t):
			tips_ok = false
		seen[t] = true
	_check("theme 4: every loading tip starts with 'Tip:' and is unique", tips_ok)
	_check("theme 4: tips wrap around",
		UiKit.loading_tip(UiKit.LOADING_TIPS.size()) == UiKit.loading_tip(0))
	_check("theme 4: tips cover the slider, the queen rule and aim",
		UiKit.loading_tip(0).contains("striker") and UiKit.loading_tip(2).contains("queen")
		and UiKit.loading_tip(4).contains("AIM"),
		" / ".join(UiKit.LOADING_TIPS))
	_check("theme 4: tips never promise the reference login wall",
		not " ".join(UiKit.LOADING_TIPS).contains("Facebook")
		and not " ".join(UiKit.LOADING_TIPS).contains("Login with"))

	# ---- 5. VS screen restyle (2p) ----
	var vs := VsPairingScreen.new()
	vs.setup_search("Bm", 2, 2, 1)
	add_child(vs)
	await _frames(3)
	var bg_child: Node = vs.get_child(0)
	_check("theme 5: VS background is the red gradient, not the wood photo",
		bg_child is TextureRect and (bg_child as TextureRect).texture is GradientTexture2D)
	_check("theme 5: VS screen has no wood-photo background",
		_find_named(vs, "ArenaBanner") != null and not _uses_wood_photo(vs))
	_check("theme 5: stage badge shows the table name once",
		_count_labels(vs, "SILVER TABLE") == 1)
	var badge := _find_named(vs, "ArenaBanner")
	_check("theme 5: stage badge is our shield badge control",
		badge != null and badge.has_method("set_stage_name")
		and (badge as Control).custom_minimum_size == Vector2(440, 150),
		badge.get_class() if badge != null else "null")
	_check("theme 5: VS letters are the big gold title (88pt, gold)",
		vs._vs_label != null and vs._vs_label.get_theme_font_size("font_size") == 88
		and vs._vs_label.get_theme_color("font_color").is_equal_approx(UiKit.GOLD_LIGHT),
		vs._vs_label.text if vs._vs_label != null else "null")
	_check("theme 5: mode label says 1 VS 1",
		vs._mode_label != null and vs._mode_label.text == "1 VS 1",
		vs._mode_label.text if vs._mode_label != null else "null")
	_check("theme 5: tip line is present with our tip",
		vs._tip_label != null and String(vs._tip_label.text).begins_with("Tip:"),
		vs._tip_label.text if vs._tip_label != null else "null")
	_check("theme 5: tip line sits above the pot label, clear of BACK",
		vs._tip_label != null and vs._pot_label != null
		and float(vs._tip_label.offset_bottom) <= float(vs._pot_label.offset_top),
		"tip bottom=%s pot top=%s" % [str(float(vs._tip_label.offset_bottom)) if vs._tip_label != null else "?", str(float(vs._pot_label.offset_top)) if vs._pot_label != null else "?"])
	_check("theme 5: 2p has no Invite buttons at all",
		_find_named(vs, "InviteButton") == null or not (_find_named(vs, "InviteButton") as Button).visible)
	_check("theme 5: coin burst still spawns (restyle did not touch it)",
		vs._coin_layer != null)
	vs.queue_free()
	await _frames(2)

	# ---- 6. 2v2 Invite slots ----
	var vs4 := VsPairingScreen.new()
	vs4.setup_search("Bm", 2, 4, 2)
	add_child(vs4)
	await _frames(3)
	_check("theme 6: 4p mode label says 2 VS 2 — DOUBLES",
		vs4._mode_label != null and vs4._mode_label.text == "2 VS 2 — DOUBLES",
		vs4._mode_label.text if vs4._mode_label != null else "null")
	_check("theme 6: invite slots OFF by default (random search fills the seat)",
		vs4.invite_slots == false)
	var partner_inv_hidden := true
	for card in vs4._left_cards:
		if int(card["seat"]) != vs4.my_seat:
			partner_inv_hidden = not (card["invite_button"] as Button).visible
			_check("theme 6: partner slot says Searching while invites are off",
				String((card["name_label"] as Label).text) == "Searching",
				String((card["name_label"] as Label).text))
	_check("theme 6: no Invite button shows while invites are off", partner_inv_hidden)
	vs4.set_invite_slots_enabled(true)
	var partner_inv: Button = null
	for card in vs4._left_cards:
		if int(card["seat"]) != vs4.my_seat:
			partner_inv = card["invite_button"]
			_check("theme 6: empty partner slot reads as an invitation",
				String((card["name_label"] as Label).text) == "Invite a friend",
				String((card["name_label"] as Label).text))
	_check("theme 6: empty partner slot shows its Invite button",
		partner_inv != null and partner_inv.visible and partner_inv.text == "+ INVITE",
		partner_inv.text if partner_inv != null else "null")
	var opp_inv_visible := false
	for card in vs4._right_cards:
		if (card["invite_button"] as Button).visible:
			opp_inv_visible = true
	_check("theme 6: opponent slots never get an Invite button", not opp_inv_visible)
	_invite_seats.clear()
	vs4.invite_slot_chosen.connect(_on_invite_capture)
	partner_inv.pressed.emit()
	_check("theme 6: tapping Invite emits invite_slot_chosen with the partner seat",
		_invite_seats == [2], str(_invite_seats))
	# A filled partner loses the button.
	vs4.show_found(_payload_4p())
	var partner_inv_after := true
	for card in vs4._left_cards:
		if int(card["seat"]) == 2:
			partner_inv_after = (card["invite_button"] as Button).visible
	_check("theme 6: Invite button disappears once the partner arrives",
		not partner_inv_after)
	_check("theme 6: 4p names still all four players after the restyle",
		vs4.my_team_names() == ["Bm", "Nimal"] and vs4.opponent_names() == ["vishan", "Saman"],
		"mine=%s theirs=%s" % [str(vs4.my_team_names()), str(vs4.opponent_names())])
	vs4.queue_free()
	await _frames(2)

	# ---- 7. Loading screen rotates its tips ----
	var MainScript: GDScript = load("res://scripts/main.gd")
	var ls = MainScript.LoadingScreen.new("LOADING GAME", "Starting…")
	add_child(ls)
	await _frames(3)
	var tip_label: Label = _find_named(ls, "TipLabel") as Label
	_check("theme 7: loading screen has a tip label",
		tip_label != null)
	if tip_label != null:
		_check("theme 7: loading screen starts on the first tip",
			tip_label.text == UiKit.loading_tip(0), tip_label.text)
		ls._process(UiKit.TIP_ROTATE_S + 0.5)
		_check("theme 7: tip rotates after a few seconds",
			tip_label.text == UiKit.loading_tip(1), tip_label.text)
		ls._process(UiKit.TIP_ROTATE_S + 0.5)
		_check("theme 7: tip rotates again",
			tip_label.text == UiKit.loading_tip(2), tip_label.text)
		_check("theme 7: the 0-100 bar is still there alongside the tip",
			ls.get("_bar") != null)
	ls.queue_free()
	await _frames(2)

	# ---- 8. ThreeDButton sub-label ----
	var b0 := ThreeDButton.new()
	b0.text = "PLAY"
	b0.add_theme_font_size_override("font_size", 30)
	var ms0 := b0._get_minimum_size()
	_check("theme 8: empty sub_text leaves the old minimum (30pt -> 84px tall)",
		ms0.y == 84.0, str(ms0))
	b0.sub_text = "Play with your friends!"
	var ms1 := b0._get_minimum_size()
	_check("theme 8: a sub-label grows the minimum height",
		ms1.y > ms0.y, "before=%s after=%s" % [str(ms0), str(ms1)])
	_check("theme 8: a longer sub-label widens the minimum",
		ms1.x > ms0.x, "before=%s after=%s" % [str(ms0), str(ms1)])
	var b1 := ThreeDButton.new()
	b1.text = "PLAY"
	b1.add_theme_font_size_override("font_size", 30)
	b1.sub_text = "x"
	var ms_short := b1._get_minimum_size()
	_check("theme 8: a short sub-label still adds its line height",
		ms_short.y > ms0.y and ms_short.x == ms0.x,
		"before=%s short-sub=%s" % [str(ms0), str(ms_short)])
	b0.sub_text = ""
	_check("theme 8: clearing sub_text restores the old minimum",
		b0._get_minimum_size() == ms0, str(b0._get_minimum_size()))
	b0.queue_free()
	b1.queue_free()

	# ---- 9. Light-wood board backdrop ----
	var bv := BoardView.new()
	_check("theme 9: board draws its backdrop by default",
		bv.draw_backdrop == true)
	_check("theme 9: light-wood fallback top is pale (luminance > 0.8)",
		BoardView.LIGHT_WOOD_TOP.get_luminance() > 0.8,
		str(BoardView.LIGHT_WOOD_TOP.get_luminance()))
	_check("theme 9: light-wood fallback bottom is warm sand, still light",
		BoardView.LIGHT_WOOD_BOTTOM.get_luminance() > 0.55
		and BoardView.LIGHT_WOOD_BOTTOM.get_luminance() < BoardView.LIGHT_WOOD_TOP.get_luminance(),
		str(BoardView.LIGHT_WOOD_BOTTOM.get_luminance()))
	bv.free()

	# ---- 10. No copied names in the new code ----
	var files := ["res://scripts/ui_kit.gd", "res://scripts/vs_pairing.gd",
		"res://scripts/three_d_button.gd", "res://scripts/main.gd"]
	var forbidden_ok := true
	var forbidden_where := ""
	for f in files:
		var text := FileAccess.get_file_as_string(f).to_lower()
		# Built by concatenation so this file itself holds no
		# literal of the forbidden strings (v10 launch).
		if text.contains("mini" + "clip") or text.contains("carrom" + " pool"):
			forbidden_ok = false
			forbidden_where += f + " "
	_check("theme 10: no reference-game strings in the new code",
		forbidden_ok, forbidden_where)

	_finish()

## True when any TextureRect under the node uses the wood photo.
func _uses_wood_photo(node: Node) -> bool:
	if node is TextureRect:
		var t := (node as TextureRect).texture
		if t != null and String(t.resource_path).contains("bg_home_wood"):
			return true
	for c in node.get_children():
		if _uses_wood_photo(c):
			return true
	return false

func _finish() -> void:
	if _done:
		return
	_done = true
	print("=== v9 theme test: %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
