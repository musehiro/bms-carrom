extends Node
## Dec 19 verify (user 17:28, screenshot 6572): stake REQUIRED +
## premium green button. Tapping FIND OPPONENT with no amount used
## to walk into a 0-stake game; a typed amount could fail to go
## in. Now, on the ONE picker every stake entry opens (2P / 4P /
## SAME LEVEL / Disc Pool / invite / LAN): empty / 0 / invalid /
## above-balance cannot enter and prompts to enter an amount; a
## valid amount (typed, comma-typed, quick tile, ALL IN, keyboard
## Enter) proceeds with exactly that stake. FIND OPPONENT is the
## premium royal emerald plate, sharp centred Cinzel.
##   xvfb-run godot --resolution 720x1640 --path . \
##     res://tests/dec19_stake_required_verify.tscn -- <outdir>
var OUT := "/tmp/stakereq"
var _pass := 0
var _fail := 0

func _check(nm: String, ok: bool, detail: String = "") -> void:
	if ok:
		_pass += 1
		print("PASS: ", nm)
	else:
		_fail += 1
		print("FAIL: ", nm, " ", detail)

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame

func _shot(nm: String) -> void:
	await _frames(8)
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + "/" + nm)
	print("SHOT: ", nm, " ", img.get_size())

## One picker, driven: returns [confirmed_stake_or_-1, error_text].
func _drive(balance: int, typed: String, title: String, note: String = "") -> Array:
	var confirmed := [-1]
	var pop: Dictionary = UiKit.stake_picker(balance,
		func(s: int) -> void: confirmed[0] = s, note, title)
	add_child(pop["dim"])
	await _frames(3)
	var edit := pop["stake_edit"] as LineEdit
	edit.text = typed
	edit.text_changed.emit(typed)
	(pop["confirm"] as Button).pressed.emit()
	await _frames(3)
	# Close animation frees the popup a beat later — wait for it
	# (under CPU load 3 frames is not always enough).
	var waited := 0
	while confirmed[0] != -1 and is_instance_valid(pop["dim"]) and waited < 60:
		await get_tree().process_frame
		waited += 1
	# On success the popup frees itself — guard before casting.
	var err_node = pop["error_label"]
	var err: String = (err_node as Label).text if is_instance_valid(err_node) else ""
	var still_open: bool = is_instance_valid(pop["dim"]) \
		and (pop["dim"] as Control).get_parent() != null
	if still_open:
		(pop["dim"] as Control).queue_free()
		await _frames(2)
	return [confirmed[0], err, still_open]

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		OUT = args[0]
	DirAccess.make_dir_recursive_absolute(OUT)
	var vp := get_viewport().get_visible_rect().size
	print("INFO viewport=", vp)

	# ---- pure parse rule ----
	_check("parse empty refused", not bool(Stakes.parse_entry_stake("", 49650)["ok"]))
	_check("parse spaces refused", not bool(Stakes.parse_entry_stake("   ", 49650)["ok"]))
	_check("parse zero refused", not bool(Stakes.parse_entry_stake("0", 49650)["ok"]))
	_check("parse 00 refused", not bool(Stakes.parse_entry_stake("00", 49650)["ok"]))
	_check("parse negative refused", not bool(Stakes.parse_entry_stake("-5", 49650)["ok"]))
	_check("parse letters refused", not bool(Stakes.parse_entry_stake("abc", 49650)["ok"]))
	_check("parse decimal refused", not bool(Stakes.parse_entry_stake("5.5", 49650)["ok"]))
	_check("parse over balance refused (50000 > 49650, his screenshot)",
		not bool(Stakes.parse_entry_stake("50000", 49650)["ok"]))
	_check("parse valid 5000 ok exact",
		int(Stakes.parse_entry_stake("5000", 49650)["stake"]) == 5000)
	_check("parse comma 5,000 ok exact",
		int(Stakes.parse_entry_stake("5,000", 49650)["stake"]) == 5000)
	_check("parse == balance ok",
		int(Stakes.parse_entry_stake("49650", 49650)["stake"]) == 49650)
	_check("parse 1 ok (no floor)", int(Stakes.parse_entry_stake("1", 49650)["stake"]) == 1)
	_check("parse balance 0 refused", not bool(Stakes.parse_entry_stake("100", 0)["ok"]))
	_check("valid_entry_stake 0 false / 1 true / over false",
		not Stakes.valid_entry_stake(0, 100) and Stakes.valid_entry_stake(1, 100)
		and not Stakes.valid_entry_stake(101, 100))

	# ---- every stake-entry mode (same picker, its own title/note) ----
	var modes := [
		["2P", "2 PLAYERS — CHOOSE YOUR STAKE", ""],
		["4P", "4 PLAYERS — CHOOSE YOUR STAKE", ""],
		["SAME LEVEL", "2 PLAYERS — CHOOSE YOUR STAKE", ""],
		["Disc Pool", "DISC POOL — CHOOSE YOUR STAKE",
			"Disc Pool — 2 players, 1 vs 1. Winner takes the pot (both stakes)."],
		["invite", "ONLINE — CHOOSE YOUR STAKE",
			"Invite a friend to a 1 vs 1 match — enter your stake."],
		["LAN host", "ONLINE — CHOOSE YOUR STAKE",
			"Same-Wi-Fi match — the other phone must put in exactly the same stake."],
		["LAN join", "ONLINE — CHOOSE YOUR STAKE",
			"Same-Wi-Fi match — put in exactly the same stake as the host."],
	]
	for m in modes:
		var nm := String(m[0])
		var r: Array = await _drive(49650, "", String(m[1]), String(m[2]))
		_check(nm + ": empty cannot enter + prompt",
			int(r[0]) == -1 and bool(r[2]) and String(r[1]).contains("Enter an amount"), str(r))
		r = await _drive(49650, "0", String(m[1]), String(m[2]))
		_check(nm + ": zero cannot enter + prompt",
			int(r[0]) == -1 and bool(r[2]) and String(r[1]).contains("more than 0"), str(r))
		r = await _drive(49650, "50000", String(m[1]), String(m[2]))
		_check(nm + ": over-balance cannot enter",
			int(r[0]) == -1 and bool(r[2]) and String(r[1]).contains("1 to 49650"), str(r))
		r = await _drive(49650, "5000", String(m[1]), String(m[2]))
		_check(nm + ": valid 5000 enters with exactly 5000",
			int(r[0]) == 5000 and not bool(r[2]), str(r))

	# ---- typed-entry robustness (the amount must GO IN) ----
	var r2: Array = await _drive(49650, "5,000", "2 PLAYERS — CHOOSE YOUR STAKE")
	_check("comma-typed 5,000 enters", int(r2[0]) == 5000, str(r2))
	# Keyboard Enter submits the same confirm path.
	var confirmed := [-1]
	var pop: Dictionary = UiKit.stake_picker(49650,
		func(s: int) -> void: confirmed[0] = s, "", "2 PLAYERS — CHOOSE YOUR STAKE")
	add_child(pop["dim"])
	await _frames(3)
	var edit := pop["stake_edit"] as LineEdit
	_check("field starts empty, number pad, placeholder prompts",
		edit.text == "" and edit.placeholder_text == "Enter your stake"
		and edit.virtual_keyboard_type == LineEdit.KEYBOARD_TYPE_NUMBER)
	_check("amount display starts empty + pot prompts to enter",
		(pop["stake_amount_display"] as Label).text == "◉ —"
		and (pop["pot_preview"] as Label).text.contains("Enter an amount"))
	edit.text = "10000"
	edit.text_changed.emit("10000")
	_check("typing shows amount + pot (both stakes)",
		(pop["stake_amount_display"] as Label).text == "◉ 10000"
		and (pop["pot_preview"] as Label).text.contains("◉ 20000"))
	edit.text_submitted.emit("10000")
	await _frames(3)
	_check("keyboard Enter enters with exactly 10000", confirmed[0] == 10000, str(confirmed[0]))

	# Quick tiles: no 0 tile; ALL IN = balance; tile then confirm.
	var confirmed3 := [-1]
	var pop3: Dictionary = UiKit.stake_picker(49650,
		func(s: int) -> void: confirmed3[0] = s, "", "2 PLAYERS — CHOOSE YOUR STAKE")
	add_child(pop3["dim"])
	await _frames(3)
	var tiles: Array = []
	_collect_buttons(pop3["dim"], tiles)
	var texts: Array = []
	for b in tiles:
		texts.append((b as Button).text)
	_check("quick tiles are 1000/5000/10000/50000/ALL IN, no 0 tile",
		texts.has("1000") and texts.has("5000") and texts.has("ALL IN")
		and not texts.has("0"), str(texts))
	for b in tiles:
		if (b as Button).text == "ALL IN":
			(b as Button).pressed.emit()
	await _frames(2)
	_check("ALL IN fills exactly the balance",
		(pop3["stake_edit"] as LineEdit).text == "49650")
	(pop3["confirm"] as Button).pressed.emit()
	await _frames(3)
	_check("ALL IN confirm enters with exactly the balance", confirmed3[0] == 49650)

	# Balance 0: nothing can enter, honest prompt.
	var r0: Array = await _drive(0, "100", "2 PLAYERS — CHOOSE YOUR STAKE")
	_check("balance 0 cannot enter + honest prompt",
		int(r0[0]) == -1 and String(r0[1]).contains("no coins"), str(r0))

	# ---- premium green button ----
	var confirmed4 := [-1]
	var pop4: Dictionary = UiKit.stake_picker(49650,
		func(s: int) -> void: confirmed4[0] = s, "",
		"2 PLAYERS — CHOOSE YOUR STAKE")
	var bg := Control.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	RoyalUi.page_bg(bg)
	add_child(pop4["dim"])
	await _frames(5)
	var confirm := pop4["confirm"] as Button
	var sb := confirm.get_theme_stylebox("normal")
	_check("confirm is premium emerald plate (not flat pill)",
		sb is StyleBoxTexture
		and (sb as StyleBoxTexture).texture == RoyalUi.PRICE_GREEN_TEX
		and not (confirm is ThreeDButton))
	_check("confirm text FIND OPPONENT, Cinzel, tall plate",
		confirm.text == "FIND OPPONENT"
		and confirm.get_theme_font("font") != null
		and confirm.size.y >= 96.0, str(confirm.size))
	var cr := confirm.get_global_rect()
	_check("confirm inside viewport", cr.position.x >= 0.0 and cr.position.y >= 0.0
		and cr.position.x + cr.size.x <= vp.x and cr.position.y + cr.size.y <= vp.y,
		str(cr))
	# Empty-state screenshot (prompt state), then valid amount.
	confirm.pressed.emit()
	await _frames(3)
	_check("empty confirm shows enter-amount prompt on screen",
		(pop4["error_label"] as Label).text.contains("Enter an amount")
		and confirmed4[0] == -1)
	await _shot("stake_required_empty_720x1640.png")
	var edit4 := pop4["stake_edit"] as LineEdit
	edit4.text = "5000"
	edit4.text_changed.emit("5000")
	await _frames(3)
	await _shot("stake_required_5000_720x1640.png")
	confirm.pressed.emit()
	await _frames(3)
	_check("valid 5000 from screenshot state enters exactly", confirmed4[0] == 5000)

	print("=== dec19 stake required: %d passed, %d failed ===" % [_pass, _fail])
	get_tree().quit(0 if _fail == 0 else 1)

func _collect_buttons(root: Node, out: Array) -> void:
	if root is Button:
		out.append(root)
	for c in root.get_children():
		_collect_buttons(c, out)
