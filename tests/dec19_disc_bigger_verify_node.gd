extends Node
## Dec 19 verify (user order): the striker/disc must be a bit
## bigger than the pieces, CLEARLY. Coin r16 unchanged (approved
## Dec 19 morning), striker r19.5 -> r22 (diameter 44 vs 32,
## 1.375x). Pixel proof: rendered striker diameter measured by
## diffing against the same board with pieces hidden, compared
## with a rendered coin the same way — not just the constants.
## xvfb-run godot --resolution 720x1640 --path . \
##   res://tests/dec19_disc_bigger_verify.tscn -- <outdir>
var OUT := "/tmp/discbigger"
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

func _shot(nm: String) -> Image:
	await _frames(20)
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + "/" + nm)
	print("SHOT: ", nm, " ", img.get_size())
	return img

## Width (screen px) of the changed-pixel blob around a board
## point, diffing img against the empty-board img0.
func _blob_width(img: Image, img0: Image, bv: Node2D,
		board_pos: Vector2) -> float:
	var gp: Vector2 = bv.get_global_transform() * board_pos
	var min_x := 99999
	var max_x := -1
	for y in range(int(gp.y) - 40, int(gp.y) + 41):
		for x in range(int(gp.x) - 60, int(gp.x) + 61):
			if x < 0 or y < 0 or x >= img.get_width() \
					or y >= img.get_height():
				continue
			var a := img.get_pixel(x, y)
			var b := img0.get_pixel(x, y)
			if absf(a.r - b.r) + absf(a.g - b.g) \
					+ absf(a.b - b.b) > 0.25:
				min_x = mini(min_x, x)
				max_x = maxi(max_x, x)
	if max_x < 0:
		return 0.0
	return float(max_x - min_x + 1)

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		OUT = args[0]
	DirAccess.make_dir_recursive_absolute(OUT)

	_check("coin r16 unchanged, striker r22",
		CarromPhysics.COIN_R == 16.0
		and CarromPhysics.STRIKER_R == 22.0)
	_check("striker clearly bigger: >=1.3x coin diameter",
		CarromPhysics.STRIKER_R / CarromPhysics.COIN_R >= 1.3,
		"ratio %.3f" % (CarromPhysics.STRIKER_R
			/ CarromPhysics.COIN_R))
	var striker := CarromPhysics.make_piece("striker", Vector2.ZERO)
	var coin := CarromPhysics.make_piece("white", Vector2.ZERO)
	_check("make_piece radii: striker 22, coin 16",
		float(striker["r"]) == 22.0 and float(coin["r"]) == 16.0)
	_check("striker pocket capture scaled to 31",
		absf(CarromPhysics.pocket_capture_radius(striker)
			- 31.0) < 0.001,
		str(CarromPhysics.pocket_capture_radius(striker)))
	# Baseline fit: at both slider extremes the bigger disc stays
	# on the surface and inside the frame.
	var half := CarromPhysics.SURFACE_HALF
	_check("disc fits baseline extremes on the surface",
		CarromPhysics.BASELINE_HALF_LEN + CarromPhysics.STRIKER_R
			< half
		and CarromPhysics.BASELINE_OFFSET - CarromPhysics.STRIKER_R
			> 0.0)

	var snap := {}
	for k in ["player_name", "xp", "coins", "tutorial_seen",
			"world_rank", "equipped_striker", "equipped_trail",
			"equipped_board", "equipped_puck"]:
		snap[k] = Save.get(k)
	Save.player_name = "Buddhika"
	Save.xp = 2 * 500
	Save.coins = 125000
	Save.tutorial_seen = true
	Save.world_rank = 0
	Save.equipped_striker = "striker01"
	Save.equipped_trail = "none"
	Save.equipped_board = "board01"
	Save.equipped_puck = "puckset01"

	var m := MatchScreen.new()
	m.setup("online", 0, 0, "Vishan", 5, null, 0, 100, 100, false,
		true, "classic", {"board": "board01", "puck": "puckset01",
		"striker": "striker01"})
	add_child(m)
	await _frames(10)
	await _shot("match-disc-bigger.png")

	# Pixel proof: one white coin + the striker apart on the
	# board, everything else hidden; then both hidden for the
	# empty-board diff base.
	var bv = m.board_view
	var coin_pos: Vector2 = CarromPhysics.BOARD_CENTER \
		+ Vector2(-130, -60)
	var disc_pos: Vector2 = CarromPhysics.BOARD_CENTER \
		+ Vector2(130, -60)
	var placed_coin := false
	for p in bv.pieces:
		var kind := String(p["kind"])
		if kind == "white" and not placed_coin:
			p["pos"] = coin_pos
			placed_coin = true
		elif kind == "striker":
			p["pos"] = disc_pos
		else:
			p["active"] = false
		p["prev_pos"] = p["pos"]
		p["vel"] = Vector2.ZERO
	bv.queue_redraw()
	var img := await _shot("board-disc-vs-coin.png")
	for p in bv.pieces:
		p["active"] = false
	bv.queue_redraw()
	var img0 := await _shot("board-empty.png")
	var coin_w := _blob_width(img, img0, bv, coin_pos)
	var disc_w := _blob_width(img, img0, bv, disc_pos)
	print("PIXELS coin_w=", coin_w, " disc_w=", disc_w)
	_check("rendered coin ~32 design px wide (shadow incl.)",
		coin_w >= 30.0 and coin_w <= 44.0, str(coin_w))
	_check("rendered disc clearly wider than coin (>=1.25x)",
		disc_w >= coin_w * 1.25,
		"disc %.0f coin %.0f" % [disc_w, coin_w])
	m.queue_free()
	await _frames(5)

	for k in snap:
		Save.set(k, snap[k])
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
