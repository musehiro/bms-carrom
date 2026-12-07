extends Node
## Diagnostic: reproduce the solo win screen (Practice vs Medium Bot,
## Guest) and check why the result-popup buttons do not respond.
## Walks the control tree, reports each result button's state, and
## finds any STOP control overlapping a button (the input blocker).
## Run: xvfb-run -a godot --display-driver x11 --rendering-driver opengl3
##   --resolution 720x1640 --path . res://tests/result_buttons_diag.tscn
## (prints to stdout, then quits).

var _stage: Control

func _ready() -> void:
	_stage = Control.new()
	_stage.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_stage)
	_run()

func _run() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	# Solo Practice win, like the boss's phone: Guest, Medium Bot.
	var ms := MatchScreen.new()
	ms.setup("solo", 1, 0, "Medium Bot", 2, null, 0, 0, 0, false, false, "classic")
	_stage.add_child(ms)
	for i in range(5):
		await get_tree().process_frame
	ms.rules_state["winner"] = 0
	ms.rules_state["pocketed"] = [9, 0]
	ms._my_coins_pocketed = 9
	ms._any_real_shot = true
	ms._show_result()
	for i in range(5):
		await get_tree().process_frame
	print("=== RESULT POPUP DIAGNOSTIC ===")
	print("result_shown=", ms.result_shown, " phase=", ms.phase)
	var pop: Dictionary = ms._result_pop
	print("pop keys=", pop.keys())
	if pop.is_empty():
		print("FAIL: _result_pop is empty — popup dict not stored")
		get_tree().quit()
		return
	var dim: Control = pop.get("dim")
	var win: Control = pop.get("win")
	var box: Control = pop.get("box")
	var close_btn: Button = pop.get("close")
	print("dim visible=", dim.visible, " dim rect=", dim.get_global_rect(), " mouse_filter=", dim.mouse_filter)
	print("win visible=", win.visible, " win rect=", win.get_global_rect(), " mouse_filter=", win.mouse_filter)
	print("box visible=", box.visible, " box rect=", box.get_global_rect())
	print("close btn: text=", close_btn.text if close_btn else "?",
		" visible=", close_btn.visible if close_btn else false,
		" disabled=", close_btn.disabled if close_btn else "?",
		" rect=", close_btn.get_global_rect() if close_btn else Rect2(),
		" pressed connections=", close_btn.pressed.get_connections().size() if close_btn else 0)
	# Find the WATCH 1 AD / REMATCH / HOME buttons by text.
	var buttons := _find_buttons(_stage)
	for b in buttons:
		print("button '", b.text, "' visible=", b.visible,
			" disabled=", b.disabled,
			" rect=", b.get_global_rect(),
			" mouse_filter=", b.mouse_filter,
			" pressed_conns=", b.pressed.get_connections().size(),
			" parent=", b.get_parent().name if b.get_parent() else "?")
	# Find any STOP control overlapping each button (topmost first).
	for b in buttons:
		var blockers := _find_blockers(b)
		print("button '", b.text, "' blockers=", blockers)
	# Print the ancestor chain of the REMATCH button (to see the dim/win).
	for b in buttons:
		if b.text == "REMATCH":
			var chain := ""
			var pp: Node = b
			while pp:
				chain += str(pp.name) + " < "
				pp = pp.get_parent()
			print("REMATCH ancestors: ", chain)
	# Simulate a press on HOME and see if exit_to_home fires.
	var home_btn: Button = null
	for b in buttons:
		if b.text == "HOME":
			home_btn = b
	if home_btn:
		print("HOME connections: ", home_btn.pressed.get_connections())
		print("ms.exit_to_home connections before: ", ms.exit_to_home.get_connections().size())
		ms.exit_to_home.connect(_on_diag_exit)
		ms.rematch_requested.connect(_on_diag_rematch)
		print("ms.exit_to_home connections after: ", ms.exit_to_home.get_connections().size())
		print("calling home_btn.pressed.emit() ...")
		home_btn.pressed.emit()
		await get_tree().process_frame
		print("calling ms._exit_result_home() directly ...")
		ms._exit_result_home()
		await get_tree().process_frame
		# Also try the REMATCH button the same way.
		var rem_btn: Button = null
		for b in buttons:
			if b.text == "REMATCH":
				rem_btn = b
		if rem_btn:
			print("calling rem_btn.pressed.emit() ...")
			rem_btn.pressed.emit()
			await get_tree().process_frame
	else:
		print("HOME button NOT FOUND in tree")
	get_tree().quit()

func _on_diag_exit() -> void:
	print("DIAG: exit_to_home SIGNAL RECEIVED")

func _on_diag_rematch() -> void:
	print("DIAG: rematch_requested SIGNAL RECEIVED")

func _find_buttons(root: Node) -> Array:
	var out: Array = []
	_collect_buttons(root, out)
	return out

func _collect_buttons(n: Node, out: Array) -> void:
	if n is Button:
		out.append(n)
	for c in n.get_children():
		_collect_buttons(c, out)

## Controls (other than the button itself and its descendants) that
## overlap the button's rect, have MOUSE_FILTER_STOP, and are ABOVE
## the button in the tree (later sibling / higher CanvasLayer).
## A STOP control on top is what eats the tap before the button sees it.
func _find_blockers(btn: Button) -> Array:
	var out: Array = []
	var r := btn.get_global_rect()
	# Walk the whole tree; for each STOP control that is not the button
	# or an ancestor/descendant of it, check overlap + draw order.
	_check_node(get_tree().root, btn, r, out)
	return out

func _check_node(n: Node, btn: Button, r: Rect2, out: Array) -> void:
	if n is Control and n != btn and not _is_ancestor_or_desc(n, btn) and not _is_ancestor_or_desc(btn, n):
		var c := n as Control
		if c.visible and c.mouse_filter == Control.MOUSE_FILTER_STOP:
			if c.get_global_rect().intersects(r):
				# Is it above the button? Compare tree order via canvas item.
				if _is_above(c, btn):
					out.append("%s rect=%s mf=%d" % [c.get_path(), c.get_global_rect(), c.mouse_filter])
	for ch in n.get_children():
		_check_node(ch, btn, r, out)

func _is_ancestor_or_desc(a: Node, b: Node) -> bool:
	var p := b.get_parent()
	while p:
		if p == a:
			return true
		p = p.get_parent()
	return false

func _is_above(a: Control, b: Control) -> bool:
	# Higher CanvasLayer wins; else later in tree order wins.
	var la := _layer_of(a)
	var lb := _layer_of(b)
	if la != lb:
		return la > lb
	# Same layer: compare global tree order (later = on top).
	var order_a := _tree_index(a)
	var order_b := _tree_index(b)
	return order_a > order_b

func _layer_of(c: Control) -> int:
	var n: Node = c
	while n:
		if n is CanvasLayer:
			return (n as CanvasLayer).layer
		n = n.get_parent()
	return 0

func _tree_index(n: Node) -> int:
	# Depth-first index in the scene tree (later = drawn on top).
	var idx := 0
	var found := -1
	_walk(get_tree().root, n, idx, found)
	return found

func _walk(cur: Node, target: Node, idx: int, found: int) -> int:
	if cur == target:
		found = idx
		return idx + 1
	idx += 1
	for ch in cur.get_children():
		idx = _walk(ch, target, idx, found)
	return idx
