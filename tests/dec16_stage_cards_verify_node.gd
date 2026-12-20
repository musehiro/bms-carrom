extends Node
## Dec 16 stage cards verify: economy proof table (2P/4P every
## stage), insufficient-balance block, refund rules, click-enters,
## screenshots. xvfb-run godot --resolution 720x1640 --path . \
##   res://tests/dec16_stage_cards_verify.tscn -- <outdir>
var OUT := "/tmp/stagecards"
var _pass := 0
var _fail := 0
var _chosen: Array = []

func _check(name: String, ok: bool, detail: String = "") -> void:
	if ok:
		_pass += 1
		print("PASS: ", name)
	else:
		_fail += 1
		print("FAIL: ", name, " ", detail)

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame

func _shot(nm: String) -> void:
	await _frames(50)
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + "/" + nm)
	print("SHOT: ", nm, " ", img.get_size())

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		OUT = args[0]
	DirAccess.make_dir_recursive_absolute(OUT)
	# --- economy proof table ---
	print("PROOF stage | entry | 2P pot | 2P winner | 4P pot | 4P each winner")
	for st in StageCarousel.STAGES:
		var e := int(st[2])
		print("PROOF %s | %d | %d | %d | %d | %d" % [st[1], e,
			Stakes.stage_pot(e, 2), Stakes.stage_per_winner(e, 2),
			Stakes.stage_pot(e, 4), Stakes.stage_per_winner(e, 4)])
		_check("%s 2P pot=2x winner=pot" % st[0],
			Stakes.stage_pot(e, 2) == 2 * e and Stakes.stage_per_winner(e, 2) == 2 * e)
		_check("%s 4P pot=4x each=half=2x" % st[0],
			Stakes.stage_pot(e, 4) == 4 * e and Stakes.stage_per_winner(e, 4) == 2 * e
			and Stakes.stage_per_winner(e, 4) * 2 == Stakes.stage_pot(e, 4))
		# balance proof: start B, pay entry, win/lose/draw end balance
		var b := 100000
		_check("%s 2P win balance B-entry+pot=B+entry" % st[0],
			b - e + Stakes.payout(e, e, "win") == b + e)
		_check("%s 4P win balance B-entry+share=B+entry" % st[0],
			b - e + Stakes.payout_4p([e, e, e, e], 0, "win") == b + e)
		_check("%s lose balance B-entry" % st[0],
			b - e + Stakes.payout(e, e, "loss") == b - e
			and b - e + Stakes.payout_4p([e, e, e, e], 0, "loss") == b - e)
		# refund: draw returns full entry both modes
		_check("%s draw refund full entry" % st[0],
			Stakes.payout(e, e, "draw") == e
			and Stakes.payout_4p([e, e, e, e], 2, "draw") == e)
	# insufficient balance block
	_check("balance entry-1 blocked", not Stakes.stage_can_enter(500, 499))
	_check("balance == entry allowed", Stakes.stage_can_enter(500, 500))
	_check("balance 0 blocked", not Stakes.stage_can_enter(500, 0))
	# --- UI: 2P card, click enters ---
	Save.coins = 125000
	var car := StageCarousel.new()
	car.players = 2
	car.index = 3 # Colombo 5,000
	add_child(car)
	car.stage_chosen.connect(func(id, fee, reward): _chosen = [id, fee, reward])
	await _shot("stage-2p-colombo.png")
	car._choose(3)
	_check("2P click enters colombo 5000 reward 10000",
		_chosen == ["colombo", 5000, 10000], str(_chosen))
	car.queue_free()
	await _frames(5)
	# --- UI: 4P card ---
	var car4 := StageCarousel.new()
	car4.players = 4
	car4.index = 3
	add_child(car4)
	car4.stage_chosen.connect(func(id, fee, reward): _chosen = [id, fee, reward])
	await _shot("stage-4p-colombo.png")
	car4._choose(3)
	_check("4P click enters colombo 5000 each-winner 10000",
		_chosen == ["colombo", 5000, 10000], str(_chosen))
	car4.queue_free()
	await _frames(5)
	# --- UI: insufficient balance shows block on card ---
	Save.coins = 400
	var car5 := StageCarousel.new()
	car5.players = 2
	car5.index = 0
	add_child(car5)
	await _shot("stage-insufficient.png")
	var plate := ""
	# Dec 17: plate label lives inside its card unit now — search deep.
	for c in car5.find_children("*", "Label", true, false):
		if c.has_meta("overlay") and "ENOUGH" in c.text:
			plate = c.text
	_check("insufficient card shows NOT ENOUGH COINS", plate != "")
	car5.queue_free()
	await _frames(5)
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
