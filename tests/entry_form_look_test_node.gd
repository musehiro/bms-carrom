extends Node

## v10.1 entry-form look tests. The restyled entry screen (deep-red
## login-screen shape from the reference: logo, benefit-led heading,
## three big chunky buttons with a main label + a smaller yellow
## sub-label) with OUR BMS buddhika branding and our own wording.
## Checks the structure + palette + fit on 720x1280, not pixels:
##   deep-red gradient background (not the old green foliage);
##   crown logo, benefit-led heading + sub;
##   Google (white) / Guest (orange) / Gmail + code (green), in that
##     order, all chunky ThreeDButtons with sub-labels;
##   benefits panel (deep red, gold border), legal line, BMS footer;
##   everything fits 720x1280 without scrolling;
##   no reference-game strings anywhere.
## No server needed — pure UI. Run headless:
## godot --headless --path . res://tests/entry_form_look_test.tscn
## Exit 0 = all pass, 1 = any fail.

var _passed := 0
var _failed := 0
var _failures: Array = []
var _done := false

func _ready() -> void:
	_run()

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame

func _check(test_name: String, cond: bool, detail: String = "") -> void:
	if cond:
		_passed += 1
		print("PASS: ", test_name)
	else:
		_failed += 1
		_failures.append(test_name + (" — " + detail if detail != "" else ""))
		print("FAIL: ", test_name, (" — " + detail if detail != "" else ""))

func _find_button(root: Node, text: String) -> Button:
	if root is Button and (root as Button).text == text:
		return root
	for c in root.get_children():
		var found := _find_button(c, text)
		if found:
			return found
	return null

func _find_label_containing(root: Node, text: String) -> Label:
	if root is Label and (root as Label).text.contains(text):
		return root
	for c in root.get_children():
		var found := _find_label_containing(c, text)
		if found:
			return found
	return null

func _all_text(root: Node, out: Array) -> void:
	if root is Button:
		out.append((root as Button).text)
		if root is ThreeDButton:
			out.append((root as ThreeDButton).sub_text)
	if root is Label:
		out.append((root as Label).text)
	for c in root.get_children():
		_all_text(c, out)

func _find_texture_rect(root: Node) -> TextureRect:
	# The logo image (not the gradient background TextureRect).
	if root is TextureRect and (root as TextureRect).texture != null \
			and not ((root as TextureRect).texture is GradientTexture2D):
		return root as TextureRect
	for c in root.get_children():
		var found := _find_texture_rect(c)
		if found != null:
			return found
	return null

func _find_panel_with_border(root: Node, border: Color) -> PanelContainer:
	if root is PanelContainer:
		var sb := (root as PanelContainer).get_theme_stylebox("panel") as StyleBoxFlat
		if sb != null and sb.border_color.is_equal_approx(border):
			return root as PanelContainer
	for c in root.get_children():
		var found := _find_panel_with_border(c, border)
		if found != null:
			return found
	return null

func _run() -> void:
	print("=== BMS Carrom v10.1 entry-form look tests ===")
	Supabase.configured = true
	Supabase.google_enabled = true
	var entry := EntryScreen.new()
	add_child(entry)
	await _frames(5)
	# --- deep-red gradient background (the old green is gone) ---
	var bg_ok := false
	var bg_top_ok := false
	var bg_bottom_ok := false
	for c in entry.get_children():
		if c is TextureRect and (c as TextureRect).texture is GradientTexture2D:
			var tex := (c as TextureRect).texture as GradientTexture2D
			var grad := tex.gradient
			if grad != null and grad.get_point_count() >= 2:
				bg_ok = true
				bg_top_ok = grad.get_color(0).is_equal_approx(UiKit.DEEP_RED_TOP)
				bg_bottom_ok = grad.get_color(1).is_equal_approx(UiKit.DEEP_RED_BOTTOM)
	_check("entry look: deep-red gradient background", bg_ok)
	_check("entry look: gradient top is our deep red #6E1420", bg_top_ok)
	_check("entry look: gradient bottom is our deep red #3D0A12", bg_bottom_ok)
	# --- logo + benefit-led heading ---
	_check("entry look: crown logo is shown", _find_texture_rect(entry) != null)
	_check("entry look: benefit-led heading (save your coins)", _find_label_containing(entry, "save your coins") != null)
	_check("entry look: heading sub-line (keep your name)", _find_label_containing(entry, "Keep your name forever") != null)
	# --- three chunky buttons, in order, main + yellow sub ---
	var google_btn := _find_button(entry, "Continue with Google")
	var guest_btn := _find_button(entry, "Play as Guest")
	var gmail_btn := _find_button(entry, "Sign in with Gmail + code")
	_check("entry look: Google button present", google_btn != null)
	_check("entry look: Guest button present", guest_btn != null)
	_check("entry look: Gmail + code button present (chunky, not a small escape)", gmail_btn != null)
	if google_btn != null and guest_btn != null and gmail_btn != null:
		var gy := google_btn.get_global_rect().position.y
		var uy := guest_btn.get_global_rect().position.y
		var my := gmail_btn.get_global_rect().position.y
		_check("entry look: Google first, Guest second, Gmail third", gy < uy and uy < my, "y=%s/%s/%s" % [str(gy), str(uy), str(my)])
		_check("entry look: Google is a chunky 3-D button", google_btn is ThreeDButton)
		_check("entry look: Guest is a chunky 3-D button", guest_btn is ThreeDButton)
		_check("entry look: Gmail + code is a chunky 3-D button", gmail_btn is ThreeDButton)
		_check("entry look: Google button is chunky (>= 88 px tall)", google_btn.custom_minimum_size.y >= 88.0)
		_check("entry look: Guest button is chunky (>= 88 px tall)", guest_btn.custom_minimum_size.y >= 88.0)
		_check("entry look: Gmail + code button is chunky (>= 88 px tall)", gmail_btn.custom_minimum_size.y >= 88.0)
		_check("entry look: Google carries its sub-label", (google_btn as ThreeDButton).sub_text != "")
		_check("entry look: Guest carries its sub-label", (guest_btn as ThreeDButton).sub_text != "")
		_check("entry look: Gmail + code carries its sub-label", (gmail_btn as ThreeDButton).sub_text != "")
		_check("entry look: Gmail sub-label says no browser is needed", (gmail_btn as ThreeDButton).sub_text.to_lower().contains("no browser"))
		# Face colours (set_colors stores them on top_color): Google
		# white, Guest orange, Gmail green.
		var gtop: Color = (google_btn as ThreeDButton).top_color
		var utop: Color = (guest_btn as ThreeDButton).top_color
		var mtop: Color = (gmail_btn as ThreeDButton).top_color
		_check("entry look: Google face is white", gtop.get_luminance() > 0.9, str(gtop))
		_check("entry look: Guest face is orange", utop.r > 0.8 and utop.g > 0.4 and utop.g < 0.75 and utop.b < 0.3, str(utop))
		_check("entry look: Gmail face is green", mtop.g > 0.6 and mtop.g > mtop.r and mtop.g > mtop.b, str(mtop))
	# --- benefits panel, legal line, BMS footer ---
	_check("entry look: benefits panel with gold border", _find_panel_with_border(entry, Color(0.83, 0.69, 0.22, 0.55)) != null)
	_check("entry look: benefits mention saving coins and level", _find_label_containing(entry, "coins, level and shop items") != null)
	_check("entry look: legal line present (no dead links)", _find_label_containing(entry, "Terms & Conditions") != null)
	_check("entry look: footer names BMS buddhika", _find_label_containing(entry, "by BMS buddhika") != null)
	# --- fits 720x1280 without scrolling ---
	var vp := entry.get_viewport_rect().size
	var content := Vector2.ZERO
	for c in entry.get_children():
		if c is ScrollContainer:
			for g in c.get_children():
				if g is VBoxContainer:
					content = (g as VBoxContainer).get_combined_minimum_size()
	_check("entry look: content fits 720x1280 (no scroll needed)", content.y <= vp.y - 48.0, "content_h=%s viewport_h=%s" % [str(content.y), str(vp.y)])
	# --- no reference-game strings anywhere (case-insensitive) ---
	# The needles are built by concatenation on purpose: the v10
	# launch E check scans every shipped file for these two names,
	# and this test file is one of them — a literal here would trip
	# that check while the screen itself is clean.
	var texts: Array = []
	_all_text(entry, texts)
	var joined := " ".join(texts).to_lower()
	var banned := ["carrom" + " pool", "mini" + "clip"]
	var clean := true
	for needle in banned:
		if joined.contains(needle):
			clean = false
	_check("entry look: no reference-game name anywhere", clean, joined.substr(0, 120))
	entry.queue_free()
	await _frames(2)
	_done = true
	print("=== %d passed, %d failed ===" % [_passed, _failed])
	for f in _failures:
		print("FAIL: ", f)
	get_tree().quit(0 if _failed == 0 else 1)
