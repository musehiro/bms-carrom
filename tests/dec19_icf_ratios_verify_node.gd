extends Node
## Dec 19 ICF completeness gate (ratios supplied by the user
## himself that afternoon — pocket 4.45cm, striker 4.13cm,
## coin 3.1cm on a 74cm surface, striker mass 2.8-3.0x coin;
## Nana had honestly not asked Gemini). Applied as ratios on
## the approved coin size: coin d32, striker d44 (1.375x),
## pocket d46 (1.44x coin, 1.05x striker), striker mass 2.9,
## MAX_SPEED 1500 -> 1210 so the same pull sends a struck
## coin at the same speed as before the mass change.
## Screenshots: classic board AND a bought board, 720x1640.
## xvfb-run godot --resolution 720x1640 --path . \
##   res://tests/dec19_icf_ratios_verify.tscn -- <outdir>
var OUT := "/tmp/icfratios"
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
	await _frames(20)
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + "/" + nm)
	print("SHOT: ", nm, " ", img.get_size())

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		OUT = args[0]
	DirAccess.make_dir_recursive_absolute(OUT)

	var coin_d := CarromPhysics.COIN_R * 2.0
	var disc_d := CarromPhysics.STRIKER_R * 2.0
	var pocket_d := CarromPhysics.POCKET_R * 2.0
	print("SIZES coin_d=%.0f disc_d=%.0f pocket_d=%.0f" % [coin_d, disc_d, pocket_d])
	_check("coin d32 unchanged (approved Dec 19 morning)", coin_d == 32.0)
	_check("disc clearly bigger, not abnormal (1.3-1.45x coin, ICF 1.33)",
		disc_d / coin_d >= 1.3 and disc_d / coin_d <= 1.45,
		"ratio %.3f" % (disc_d / coin_d))
	_check("pocket 1.44x coin (ICF 4.45/3.1)",
		absf(pocket_d / coin_d - 1.44) < 0.02,
		"ratio %.3f" % (pocket_d / coin_d))
	_check("pocket bigger than disc, about 1.08x (ICF)",
		pocket_d > disc_d and pocket_d / disc_d >= 1.0
			and pocket_d / disc_d <= 1.15,
		"ratio %.3f" % (pocket_d / disc_d))

	var striker := CarromPhysics.make_piece("striker", Vector2.ZERO)
	var coin := CarromPhysics.make_piece("white", Vector2.ZERO)
	_check("striker mass 2.9 vs coin 1.0 (ICF 2.8-3.0)",
		absf(float(striker["mass"]) - 2.9) < 0.001
			and absf(float(coin["mass"]) - 1.0) < 0.001,
		"striker %s coin %s" % [str(striker["mass"]), str(coin["mass"])])

	# Head-on at full power: struck coin must leave at the same
	# speed as the old mass-1.5 / 1500 build (1.14 x 1500 =
	# 1710), so the approved shot feel survives the mass change.
	var s2 := CarromPhysics.make_piece("striker",
		CarromPhysics.BOARD_CENTER + Vector2(0, 200))
	var c2 := CarromPhysics.make_piece("white", CarromPhysics.BOARD_CENTER)
	s2["vel"] = Vector2(0, -CarromPhysics.MAX_SPEED)
	var coin_peak := 0.0
	for i in range(240):
		CarromPhysics.step([s2, c2], CarromPhysics.FIXED_DT)
		coin_peak = maxf(coin_peak, (c2["vel"] as Vector2).length())
		if coin_peak > 0.0 and i > 60:
			break
	print("COIN_EXIT peak=%.0f old_build=1710" % coin_peak)
	_check("full-power coin exit speed matches old build (+/-6%)",
		coin_peak > 1710.0 * 0.94 and coin_peak < 1710.0 * 1.06,
		"peak %.0f" % coin_peak)

	# Full-power break: settles, and replaying the identical
	# shot gives bit-identical end positions (online determinism
	# with the new mass).
	var ends: Array = []
	for run in range(2):
		var pieces := CarromPhysics.setup_pieces()
		for p in pieces:
			if String(p["kind"]) == "striker":
				p["vel"] = Vector2(0.12, -1).normalized() \
					* CarromPhysics.MAX_SPEED
		var res := CarromPhysics.simulate(pieces, 8.0)
		_check("break run %d settles" % run,
			CarromPhysics.all_stopped(pieces), str(res))
		var sig := ""
		for p in pieces:
			sig += "%s:%.3f,%.3f,%s;" % [String(p["kind"]),
				(p["pos"] as Vector2).x, (p["pos"] as Vector2).y,
				str(bool(p["active"]))]
		ends.append(sig)
	_check("break replay identical (online determinism)", ends[0] == ends[1])

	# Baseline lane fit for the bigger disc (both extremes).
	_check("disc fits baseline extremes on the surface",
		CarromPhysics.BASELINE_HALF_LEN + CarromPhysics.STRIKER_R
			< CarromPhysics.SURFACE_HALF
			and CarromPhysics.BASELINE_OFFSET - CarromPhysics.STRIKER_R
			> 0.0)

	# Screenshots: classic board, then a bought board — same
	# shared constants, disc clearly bigger, two piece colours,
	# top indicators, nothing clipped (eyed by Nana).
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
	Save.equipped_puck = "puckset01"

	Save.equipped_board = "board01"
	var m := MatchScreen.new()
	m.setup("online", 0, 0, "Vishan", 5, null, 0, 100, 100, false,
		true, "classic", {"board": "board01", "puck": "puckset01",
		"striker": "striker01"})
	add_child(m)
	await _frames(10)
	await _shot("match-classic-icf.png")
	m.queue_free()
	await _frames(5)

	Save.equipped_board = "board14"
	var m2 := MatchScreen.new()
	m2.setup("online", 0, 0, "Vishan", 5, null, 0, 100, 100, false,
		true, "classic", {"board": "board14", "puck": "puckset01",
		"striker": "striker01"})
	add_child(m2)
	await _frames(10)
	await _shot("match-bought-board14-icf.png")
	_check("bought board uses same disc/coin radii",
		CarromPhysics.STRIKER_R == 22.0 and CarromPhysics.COIN_R == 16.0)
	m2.queue_free()
	await _frames(5)

	for k in snap:
		Save.set(k, snap[k])
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
