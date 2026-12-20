extends Node
## Dec 16 night (user): ONLY in-match, higher-level player's bought
## board + puck set shown to lower-level player; both same board/
## pucks; own Save selection never changes. NO APK.
## xvfb-run godot --resolution 720x1640 --path . res://tests/dec16_bought_sets_verify.tscn -- <outdir>
const MDS := preload("res://scripts/match_display_set.gd")
var OUT := "/tmp/boughtsets"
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
	await _frames(25)
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + "/" + nm)
	print("SHOT: ", nm, " ", img.get_size())
func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		OUT = args[0]
	DirAccess.make_dir_recursive_absolute(OUT)
	# Pure resolver
	var r := MDS.resolve([
		{"seat": 0, "level": 3, "board": "board01", "puck": "puckset01"},
		{"seat": 1, "level": 21, "board": "board14", "puck": "puckset06"}], 0, 1, "board01", "puckset01")
	_check("lower level sees higher player's board+pucks", r["board"] == "board14" and r["puck"] == "puckset06" and bool(r["borrowed"]), str(r))
	r = MDS.resolve([
		{"seat": 0, "level": 30, "board": "board02", "puck": "puckset02"},
		{"seat": 1, "level": 5, "board": "board14", "puck": "puckset06"}], 0, 1, "board02", "puckset02")
	_check("higher level keeps own set", r["board"] == "board02" and r["puck"] == "puckset02" and not bool(r["borrowed"]), str(r))
	r = MDS.resolve([
		{"seat": 0, "level": 9, "board": "board03", "puck": "puckset03"},
		{"seat": 1, "level": 9, "board": "board14", "puck": "puckset06"}], 0, 1, "board03", "puckset03")
	_check("equal levels: breaker's set (both agree)", r["board"] == "board14", str(r))
	r = MDS.resolve([
		{"seat": 0, "level": 3, "board": "board01", "puck": "puckset01"},
		{"seat": 1, "level": 21, "board": "evil", "puck": "../x"}], 0, 1, "board01", "puckset01")
	_check("invalid opp ids fall back to own set", r["board"] == "board01" and r["puck"] == "puckset01", str(r))
	r = MDS.resolve([
		{"seat": 0, "level": 4, "board": "board01", "puck": "puckset01"},
		{"seat": 1, "level": 18, "board": "board10", "puck": "puckset10"},
		{"seat": 2, "level": 7, "board": "board05", "puck": "puckset05"},
		{"seat": 3, "level": 12, "board": "board08", "puck": "puckset08"}], 0, 2, "board01", "puckset01")
	_check("4p: highest level of four wins", r["board"] == "board10" and int(r["source_seat"]) == 1, str(r))
	# Every bought puck set: light vs dark unmistakable
	var worst := 9.0
	for n in range(1, 21):
		var pk: Dictionary = EquipmentData.puck_by_id("puckset%02d" % n)
		var gap: float = absf((pk["white"] as Color).get_luminance() - (pk["black"] as Color).get_luminance())
		worst = minf(worst, gap)
	_check("all 20 puck sets light/dark distinct (worst gap %.2f)" % worst, worst > 0.35)
	# Transport payloads carry the set
	var snap := {}
	for k in ["player_name", "xp", "coins", "tutorial_seen", "world_rank",
			"equipped_striker", "equipped_trail", "equipped_board", "equipped_puck"]:
		snap[k] = Save.get(k)
	Save.player_name = "Buddhika"
	Save.coins = 125000
	Save.tutorial_seen = true
	Save.world_rank = 0
	Save.equipped_striker = "striker01"
	Save.equipped_trail = "none"
	Save.equipped_board = "board01"
	Save.equipped_puck = "puckset01"
	Save.xp = 2 * 500 # level 3
	var payload: Dictionary = NetClient.p2p_matched_payload([
		{"name": "Me", "level": 3, "stake": 0, "seat": 0, "board": "board01", "puck": "puckset01"},
		{"name": "Pro", "level": 21, "stake": 0, "seat": 1, "board": "board14", "puck": "puckset06"}], 0, "m1")
	_check("matched payload carries opp board+puck",
		payload.get("opp_board") == "board14" and payload.get("opp_puck") == "puckset06", str(payload))
	var qm: Dictionary = NetClient.queue_message("Me", 3, 0, 0)
	_check("queue message carries my set", qm.get("board") == "board01" and qm.get("puck") == "puckset01", str(qm))
	# Live match: Lv3 me vs Lv21 opponent with Galaxy board + Gold pucks
	var m := MatchScreen.new()
	m.setup("online", 0, 0, "ProPlayer", 21, null, 1, 0, 0, false, true, "classic",
		{"board": "board14", "puck": "puckset06"})
	add_child(m)
	await _frames(10)
	_check("in-match display = higher player's set",
		m.display_board == "board14" and m.display_puck == "puckset06" and m.display_borrowed,
		"%s %s" % [m.display_board, m.display_puck])
	_check("board view + image on borrowed board",
		m.board_view.board_id == "board14" and m.board_view.puck_id == "puckset06"
		and "board14" in m._board_image_rect.texture.resource_path)
	_check("my Save selection untouched in match",
		Save.equipped_board == "board01" and Save.equipped_puck == "puckset01")
	await _shot("borrowed-set-match.png")
	m.queue_free()
	await _frames(5)
	# Reverse: I am higher level -> my own set shows, still untouched
	Save.xp = 29 * 500 # level 30
	Save.equipped_board = "board02"
	Save.equipped_puck = "puckset02"
	var m2 := MatchScreen.new()
	m2.setup("online", 0, 0, "NewPlayer", 5, null, 0, 0, 0, false, true, "classic",
		{"board": "board14", "puck": "puckset06"})
	add_child(m2)
	await _frames(10)
	_check("higher level: own set displayed",
		m2.display_board == "board02" and m2.display_puck == "puckset02" and not m2.display_borrowed,
		"%s %s" % [m2.display_board, m2.display_puck])
	await _shot("own-set-match.png")
	m2.queue_free()
	await _frames(5)
	_check("Save still own selection after matches",
		Save.equipped_board == "board02" and Save.equipped_puck == "puckset02")
	for k in snap:
		Save.set(k, snap[k])
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
