extends Node
## Dec 18 verify (user): each player uses ONLY their own bought
## disc in a match — turns show the respective player's disc, the
## opponent never gets ours whatever the levels/prices. Board +
## puck set sharing (higher-level player's set, Dec 16) UNCHANGED.
## NO APK in this job.
## xvfb-run godot --resolution 720x1640 --path . \
##   res://tests/dec18_own_disc_verify.tscn -- <outdir>
const MDS := preload("res://scripts/match_display_set.gd")
var OUT := "/tmp/owndisc"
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

	# --- Pure disc rules ---
	var valid_ok := true
	for n in range(1, 21):
		if MDS.valid_striker_id("striker%02d" % n) != "striker%02d" % n:
			valid_ok = false
	for legacy in ["classic", "ivory", "crimson", "golden", "shadow",
			"bms_gold", "diamond"]:
		if MDS.valid_striker_id(legacy) != legacy:
			valid_ok = false
	for bad in ["", "striker00", "striker21", "striker1", "evil", "../x",
			"striker01.png"]:
		if MDS.valid_striker_id(bad) != "":
			valid_ok = false
	_check("disc ids: 20 bought + legacy valid, junk dropped", valid_ok)
	_check("my turn: my own expensive disc",
		MDS.disc_for_seat(0, 0, "striker17", "striker03") == "striker17")
	_check("opp turn: opponent's own cheap disc, never mine",
		MDS.disc_for_seat(1, 0, "striker17", "striker03") == "striker03")
	_check("opp sent no disc (older build): starter, NEVER mine",
		MDS.disc_for_seat(1, 0, "striker17", "") == "striker01")
	_check("opp sent junk disc: starter, NEVER mine",
		MDS.disc_for_seat(1, 0, "striker17", "../evil") == "striker01")
	_check("bot disc by level: Lv1 starter, Lv21 striker11, Lv100 top",
		String(MDS.bot_set_for_level(1)["striker"]) == "striker01"
		and String(MDS.bot_set_for_level(21)["striker"]) == "striker11"
		and String(MDS.bot_set_for_level(100)["striker"]) == "striker20")
	# Board set rule unchanged while discs stay separate.
	var r := MDS.resolve([
		{"seat": 0, "level": 3, "board": "board01", "puck": "puckset01"},
		{"seat": 1, "level": 21, "board": "board14", "puck": "puckset06"}],
		0, 1, "board01", "puckset01")
	_check("board+puck sharing unchanged (higher level's set)",
		r["board"] == "board14" and r["puck"] == "puckset06"
		and bool(r["borrowed"]), str(r))

	# --- Transport: my disc rides every payload, theirs comes back ---
	var snap := {}
	for k in ["player_name", "xp", "coins", "tutorial_seen",
			"world_rank", "equipped_striker", "equipped_trail",
			"equipped_board", "equipped_puck"]:
		snap[k] = Save.get(k)
	Save.player_name = "Buddhika"
	Save.xp = 2 * 500 # level 3
	Save.coins = 125000
	Save.tutorial_seen = true
	Save.world_rank = 0
	Save.equipped_striker = "striker17"
	Save.equipped_trail = "none"
	Save.equipped_board = "board01"
	Save.equipped_puck = "puckset01"
	_check("queue message carries my disc",
		NetClient.queue_message("Me", 3, 0, 0).get("striker") == "striker17")
	_check("invite join carries my disc",
		NetClient.invite_join_message("g", "Me", 3, 0, "2p", 0, false)
			.get("striker") == "striker17")
	var net := NetClient.new()
	add_child(net)
	_check("P2P join carries my disc",
		net._join_message().get("striker") == "striker17",
		str(net._join_message()))
	net.queue_free()
	var payload: Dictionary = NetClient.p2p_matched_payload([
		{"name": "Me", "level": 3, "stake": 0, "seat": 0,
			"board": "board01", "puck": "puckset01", "striker": "striker17"},
		{"name": "Pro", "level": 21, "stake": 0, "seat": 1,
			"board": "board14", "puck": "puckset06", "striker": "striker03"}],
		0, "m1")
	_check("matched payload carries opponent's own disc",
		payload.get("opp_striker") == "striker03", str(payload))
	var lobby := OnlineLobby.from_matched(
		{"opponent": "Pro", "opp_level": 21, "you_break": false,
			"opp_stake": 0, "opp_board": "board14",
			"opp_puck": "puckset06", "opp_striker": "striker03"},
		"Me", 3, 0)
	_check("lobby roster keeps opponent disc",
		String(lobby.players[0].get("striker", "")) == "striker03",
		str(lobby.players))
	var server_script: GDScript = load("res://server/net_server.gd")
	var claim: Dictionary = server_script.sanitize_claim(
		{"name": "A", "level": 5, "table": 0, "stake": 0,
			"striker": "striker13"})
	_check("server keeps a valid claimed disc",
		claim.get("striker") == "striker13", str(claim))
	claim = server_script.sanitize_claim(
		{"name": "A", "level": 5, "table": 0, "stake": 0,
			"striker": "../evil"})
	_check("server drops a junk claimed disc",
		claim.get("striker") == "", str(claim))
	var sp: Dictionary = server_script.matched_payloads(
		{"name": "A", "level": 5, "striker": "striker17"},
		{"name": "B", "level": 6, "striker": "striker03"}, true)
	_check("server matched payloads swap discs correctly",
		sp["a"].get("opp_striker") == "striker03"
		and sp["b"].get("opp_striker") == "striker17", str(sp))

	# --- Live online match: opp breaks, higher level, cheap disc ---
	var m := MatchScreen.new()
	m.setup("online", 0, 0, "ProPlayer", 21, null, 1, 0, 0, false, true,
		"classic", {"board": "board14", "puck": "puckset06",
			"striker": "striker03"})
	add_child(m)
	await _frames(10)
	_check("opp break: board+pucks borrowed (rule unchanged)",
		m.display_board == "board14" and m.display_puck == "puckset06"
		and m.display_borrowed)
	_check("opp turn shows OPPONENT's disc striker03, not my striker17",
		m.board_view.striker_id == "striker03", m.board_view.striker_id)
	_check("opp aim profile is their disc's (7 dots), not mine (21)",
		int(BoardView.aim_profile(m.board_view.striker_id)["dot_count"]) == 7)
	await _shot("opp-turn-their-disc.png")
	m.rules_state["turn"] = 0
	m._place_striker_for_turn()
	await _frames(5)
	_check("my turn shows MY disc striker17",
		m.board_view.striker_id == "striker17", m.board_view.striker_id)
	await _shot("my-turn-my-disc.png")
	m.rules_state["turn"] = 1
	m._place_striker_for_turn()
	await _frames(5)
	_check("back to opp turn: their disc again",
		m.board_view.striker_id == "striker03", m.board_view.striker_id)
	_check("profile popup shows opponent's own disc",
		String(m._profile_details("opp")["striker"].get("name", ""))
			== String(ShopData.striker_by_id("striker03")["name"]))
	_check("my Save disc/board/puck untouched",
		Save.equipped_striker == "striker17"
		and Save.equipped_board == "board01"
		and Save.equipped_puck == "puckset01")
	m.queue_free()
	await _frames(5)

	# --- Older build opponent: no disc sent ---
	var m2 := MatchScreen.new()
	m2.setup("online", 0, 0, "OldBuild", 21, null, 1, 0, 0, false, true,
		"classic", {"board": "board14", "puck": "puckset06"})
	add_child(m2)
	await _frames(10)
	_check("older-build opp turn: starter disc, NEVER my striker17",
		m2.board_view.striker_id == "striker01", m2.board_view.striker_id)
	m2.queue_free()
	await _frames(5)

	# --- Bot match: bot shoots its own level disc ---
	Save.equipped_striker = "striker20"
	var m3 := MatchScreen.new()
	m3.setup("tour", 2, 0, "TourBot", 21, null, 1, 0, 0, false, false,
		"classic", {})
	add_child(m3)
	await _frames(10)
	_check("bot turn: bot's own Lv21 disc striker11, not my striker20",
		m3.board_view.striker_id == "striker11", m3.board_view.striker_id)
	m3.rules_state["turn"] = 0
	m3._place_striker_for_turn()
	await _frames(5)
	_check("my turn vs bot: my striker20",
		m3.board_view.striker_id == "striker20", m3.board_view.striker_id)
	_check("bot profile disc = disc it shoots with",
		String(m3._persona_equipment("TourBot", 21)["striker"]
			.get("name", ""))
			== String(ShopData.striker_by_id("striker11")["name"]))
	m3.queue_free()
	await _frames(5)

	# --- 4p: every seat its own disc ---
	Save.equipped_striker = "striker09"
	var roster := [
		{"name": "P0", "level": 5, "stake": 0, "seat": 0,
			"board": "board03", "puck": "puckset03", "striker": "striker02"},
		{"name": "Me", "level": 3, "stake": 0, "seat": 1,
			"board": "board01", "puck": "puckset01", "striker": "striker20"},
		{"name": "P2", "level": 21, "stake": 0, "seat": 2,
			"board": "board14", "puck": "puckset06", "striker": "striker13"},
		{"name": "P3", "level": 7, "stake": 0, "seat": 3,
			"board": "board05", "puck": "puckset05"}]
	var m4 := MatchScreen.new()
	m4.setup_4p(roster, 1, 0, null, true, "classic")
	add_child(m4)
	await _frames(10)
	_check("4p board still highest level's (rule unchanged)",
		m4.display_board == "board14" and m4.display_puck == "puckset06",
		"%s %s" % [m4.display_board, m4.display_puck])
	var expect := ["striker02", "striker09", "striker13", "striker01"]
	var seats_ok := true
	var got: Array = []
	for seat in range(4):
		m4.rules_state["turn"] = seat
		m4._place_striker_for_turn()
		got.append(m4.board_view.striker_id)
		if m4.board_view.striker_id != expect[seat]:
			seats_ok = false
	_check("4p each seat own disc (local ignores roster claim, "
		+ "missing = starter, never mine)", seats_ok, str(got))
	m4.queue_free()
	await _frames(5)

	for k in snap:
		Save.set(k, snap[k])
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
