extends Node
## Dec 25 (user): bot level skill must TRULY scale — Lv20+ strong
## aim, no intentional-looking fouls, levels above 20 actually
## occur; wooden coin hit natural, not plastic/electronic.
## Run: godot --headless --path . res://tests/dec25_bot_sound_verify.tscn
var _pass := 0
var _fail := 0

func _check(nm: String, ok: bool, detail: String = "") -> void:
	if ok:
		_pass += 1
		print("PASS: ", nm)
	else:
		_fail += 1
		print("FAIL: ", nm, " ", detail)

func _ready() -> void:
	_run()

## Open single-coin probe: pocket rate + striker-foul rate.
func _open_probe(diff: int, bot_level: int, disc_tier: int, reps: int) -> Dictionary:
	var spots := [
		Vector2(360, 590), Vector2(300, 500), Vector2(450, 450),
		Vector2(250, 650), Vector2(500, 650), Vector2(360, 420),
		Vector2(200, 500), Vector2(520, 500), Vector2(300, 720),
		Vector2(430, 720), Vector2(180, 380), Vector2(540, 380),
		# Straight-on near-pocket coins: the classic follow-through foul.
		Vector2(150, 760), Vector2(570, 760), Vector2(360, 800),
		Vector2(140, 300), Vector2(580, 300),
	]
	var pocketed := 0
	var fouls := 0
	var n := 0
	for rep in range(reps):
		for spot in spots:
			var pieces: Array = []
			pieces.append(CarromPhysics.make_piece("black", spot))
			pieces.append(CarromPhysics.make_piece("white", Vector2(120, 850)))
			var q := CarromPhysics.make_piece("queen", Vector2(600, 850))
			q["active"] = false
			pieces.append(q)
			pieces.append(CarromPhysics.make_piece("striker",
				Vector2(CarromPhysics.BOARD_CENTER.x, CarromPhysics.baseline_y(1))))
			var state := CarromRules.fresh_state(1)
			(state["pocketed"] as Array)[1] = 2
			state["queen"] = "covered"
			state["queen_owner"] = 1
			var shot := CarromAI.choose_shot(pieces, "black", diff, state, false, 1, bot_level, disc_tier, false)
			var striker: Dictionary = pieces[pieces.size() - 1]
			striker["pos"] = Vector2(float(shot["striker_x"]), CarromPhysics.baseline_y(1))
			var force_f := 1.0 + 0.01 * float(maxi(0, disc_tier - 1))
			striker["vel"] = (shot["dir"] as Vector2) * float(shot["power"]) * CarromPhysics.MAX_SPEED * force_f
			var res := CarromPhysics.simulate(pieces)
			n += 1
			if (res["pocketed"] as Array).has("black") \
					and not bool(res["striker_pocketed"]):
				pocketed += 1
			if bool(res["striker_pocketed"]):
				fouls += 1
	return {"rate": float(pocketed) / float(n), "foul": float(fouls) / float(n), "n": n}

func _mirror_pieces(pieces: Array) -> Array:
	var out: Array = []
	for p in pieces:
		var q: Dictionary = (p as Dictionary).duplicate()
		var pos: Vector2 = q["pos"]
		q["pos"] = Vector2(pos.x, 2.0 * CarromPhysics.BOARD_CENTER.y - pos.y)
		out.append(q)
	return out

func _reactivate(pieces: Array, kind: String) -> void:
	for p in pieces:
		if p["kind"] == kind and not p["active"]:
			p["active"] = true
			p["pos"] = CarromPhysics.BOARD_CENTER
			p["vel"] = Vector2.ZERO
			return

## Full match vs Lv7 human proxy (Hard-tier error). Returns
## {winner, bot_fouls, bot_shots}.
func _play_match(bot_diff: int, bot_level: int, disc_tier: int) -> Dictionary:
	var pieces := CarromPhysics.setup_pieces()
	var state := CarromRules.fresh_state(randi() % 2)
	state["queen_cover_required_team"] = 1
	var striker: Dictionary = pieces[pieces.size() - 1]
	var shots := 0
	var bot_fouls := 0
	var bot_shots := 0
	while not bool(state["over"]) and shots < 300:
		var seat: int = state["turn"]
		striker["active"] = true
		striker["vel"] = Vector2.ZERO
		striker["pos"] = Vector2(CarromPhysics.BOARD_CENTER.x, CarromPhysics.baseline_y(seat))
		var own := CarromRules.own_color(state, seat)
		var shot: Dictionary
		if seat == 1:
			shot = CarromAI.choose_shot(pieces, own, bot_diff, state, shots == 0, 1, bot_level, disc_tier, false)
			bot_shots += 1
		else:
			shot = CarromAI.choose_shot(_mirror_pieces(pieces), own, 2, state, shots == 0, 0, 7, 6, false)
			shot["dir"] = (shot["dir"] as Vector2) * Vector2(1, -1)
		striker["pos"].x = float(shot["striker_x"])
		var tier := disc_tier if seat == 1 else 6
		var force_f := 1.0 + 0.01 * float(maxi(0, tier - 1))
		striker["vel"] = (shot["dir"] as Vector2) * float(shot["power"]) * CarromPhysics.MAX_SPEED * force_f
		var res: Dictionary = CarromPhysics.simulate(pieces, 8.0)
		if seat == 1 and bool(res["striker_pocketed"]):
			bot_fouls += 1
		var events: Dictionary = CarromRules.resolve_shot(state, res["pocketed"], bool(res["striker_pocketed"]))
		for e in events["events"]:
			match String(e["type"]):
				"queen_returned", "queen_early":
					_reactivate(pieces, "queen")
				"coins_returned":
					for i in range(int(e["count"])):
						_reactivate(pieces, own)
				"due_paid":
					_reactivate(pieces, own)
		shots += 1
	return {"winner": int(state["winner"]) if bool(state["over"]) else -1,
		"bot_fouls": bot_fouls, "bot_shots": bot_shots}

func _run() -> void:
	var BotId = preload("res://scripts/bot_identity.gd")
	print("=== Dec25 bot level + wooden sound verify ===")

	# --- Levels above 20 actually occur (high stake, low player) ---
	seed(20251225)
	var levels: Array = []
	for i in range(400):
		var idn: Dictionary = BotId.make_with_index(i % 40, 7, 6 * 500, true, 5000, false, 99)
		levels.append(int(idn["level"]))
	var above20 := 0
	var maxlv := 0
	var minlv := 999
	for lv in levels:
		if lv > 20:
			above20 += 1
		maxlv = maxi(maxlv, lv)
		minlv = mini(minlv, lv)
	print("LEVELS player7 stake5000 min=", minlv, " max=", maxlv,
		" above20=", above20, "/400")
	_check("high-stake bot level always >=20", minlv >= 20, str(minlv))
	_check("levels above 20 occur often (>50%)", above20 > 200, str(above20))
	_check("high-stake levels reach 28+", maxlv >= 28, str(maxlv))
	# Bigger stake -> higher ceiling.
	seed(20251225)
	var big_max := 0
	var big_above := 0
	for i in range(400):
		var idn2: Dictionary = BotId.make_with_index(i % 40, 7, 6 * 500, true, 300000, false, 99)
		big_max = maxi(big_max, int(idn2["level"]))
		if int(idn2["level"]) > 30:
			big_above += 1
	print("LEVELS player7 stake300000 max=", big_max, " above30=", big_above, "/400")
	_check("top stake reaches Lv40+", big_max >= 40, str(big_max))
	_check("top stake often above Lv30", big_above > 80, str(big_above))
	# Normal stake still near player; strict still exact.
	seed(7)
	var near_ok := true
	for i in range(200):
		var idn3: Dictionary = BotId.make_with_index(i % 40, 7, 6 * 500, false, 100, false, 99)
		if int(idn3["level"]) < 4 or int(idn3["level"]) > 12:
			near_ok = false
	_check("normal-stake bot stays near player level", near_ok)
	var strict_ok := true
	for i in range(40):
		var idn4: Dictionary = BotId.make_with_index(i % 40, 7, 6 * 500, true, 300000, true, 99)
		if int(idn4["level"]) != 7:
			strict_ok = false
	_check("SAME LEVEL still exact at any stake", strict_ok)
	# Shown level = played difficulty, monotonic, Lv20+ Expert/Master.
	_check("difficulty Lv20 Expert Lv30 Master Lv45 Master",
		BotId.difficulty_for(20, 20) == 4 and BotId.difficulty_for(30, 30) == 5
		and BotId.difficulty_for(45, 45) == 5)
	_check("error scale keeps shrinking past Lv30 (floor >0)",
		CarromAI.level_error_scale(45) < CarromAI.level_error_scale(30)
		and CarromAI.level_error_scale(45) >= 0.45
		and CarromAI.level_error_scale(20) < CarromAI.level_error_scale(10))

	# --- Skill truly scales: open-coin pocket + foul rates ---
	var probes := {}
	for lv in [5, 10, 20, 30, 45]:
		seed(9911)
		var tier := clampi(1 + (lv - 1) / 2, 1, 20)
		probes[lv] = _open_probe(BotId.difficulty_for(lv, lv), lv, tier, 20)
		print("OPEN lv=", lv, " rate=", probes[lv]["rate"], " foul=", probes[lv]["foul"])
	_check("Lv20 pockets open coins strongly (>=70%)",
		float(probes[20]["rate"]) >= 0.70, str(probes[20]["rate"]))
	_check("Lv45 stronger than Lv20",
		float(probes[45]["rate"]) >= float(probes[20]["rate"]),
		"%f vs %f" % [probes[45]["rate"], probes[20]["rate"]])
	_check("Lv20 much stronger than Lv5",
		float(probes[20]["rate"]) > float(probes[5]["rate"]) + 0.15,
		"%f vs %f" % [probes[20]["rate"], probes[5]["rate"]])
	_check("Lv20+ rarely fouls on open shots (<=3%)",
		float(probes[20]["foul"]) <= 0.03 and float(probes[30]["foul"]) <= 0.03
		and float(probes[45]["foul"]) <= 0.03,
		"20:%f 30:%f 45:%f" % [probes[20]["foul"], probes[30]["foul"], probes[45]["foul"]])
	_check("Lv45 still misses sometimes (beatable)",
		float(probes[45]["rate"]) <= 0.985, str(probes[45]["rate"]))

	# --- Full matches: Lv25 bot vs Lv7 player proxy ---
	seed(31337)
	var bot_wins := 0
	var done := 0
	var fouls := 0
	var bshots := 0
	for i in range(20):
		var r := _play_match(BotId.difficulty_for(25, 25), 25, 13)
		if int(r["winner"]) >= 0:
			done += 1
			if int(r["winner"]) == 1:
				bot_wins += 1
		fouls += int(r["bot_fouls"])
		bshots += int(r["bot_shots"])
	print("MATCHES Lv25 bot wins=", bot_wins, "/", done,
		" bot fouls=", fouls, " bot shots=", bshots)
	_check("Lv25 bot mostly beats Lv7 proxy (>=11/20)",
		done >= 16 and bot_wins >= 11, "%d/%d" % [bot_wins, done])
	_check("Lv25 bot foul rate low (<=6% of its shots)",
		bshots > 0 and float(fouls) / float(bshots) <= 0.06,
		"%d/%d" % [fouls, bshots])

	# --- Wooden hit sound: natural, not plastic/electronic ---
	var SfxScript: GDScript = load("res://scripts/sfx.gd")
	var sfx = SfxScript.new()
	add_child(sfx)
	for kind in ["piece", "striker", "wall"]:
		var stream: AudioStreamWAV = sfx.make_wood_stream(kind, 0.7, 0)
		var data := stream.data
		var frames := data.size() / 2
		var peak := 0.0
		var energy := 0.0
		var late_energy := 0.0
		var zc := 0
		var prev := 0.0
		for i in range(frames):
			var v := float(data.decode_s16(i * 2)) / 32767.0
			peak = maxf(peak, absf(v))
			energy += v * v
			if i > frames * 3 / 4:
				late_energy += v * v
			if i > 0 and signf(v) != signf(prev) and absf(v) > 0.01:
				zc += 1
			prev = v
		var dur_ms := 1000.0 * float(frames) / 44100.0
		print("SOUND ", kind, " dur_ms=", dur_ms, " peak=", peak,
			" late_frac=", late_energy / maxf(energy, 0.000001), " zc=", zc)
		_check(kind + " hit is a short knock (25-170ms)",
			dur_ms >= 25.0 and dur_ms <= 170.0, str(dur_ms))
		_check(kind + " hit decays (no ringing tail)",
			late_energy / maxf(energy, 0.000001) < 0.08,
			str(late_energy / maxf(energy, 0.000001)))
	# Pitch jitter small (big jitter = electronic warble).
	_check("hit pitch jitter <=3%",
		float(SfxScript.PITCH_JITTER) <= 0.03, str(SfxScript.PITCH_JITTER))
	# Approved chart recipe (Dec 25 evening, user OK'd sample):
	# noise bands are the body, modes heavily damped tau<=11ms.
	var chart_modes: Array = SfxScript.CHART_MODES
	var max_tau := 0.0
	for m in chart_modes:
		max_tau = maxf(max_tau, float(m[2]))
	_check("chart modes heavily damped (tau<=11ms, no ring)",
		max_tau <= 0.011, str(max_tau))
	_check("chart noise bands present (650Hz-11kHz body)",
		SfxScript.CHART_BANDS.size() == 5
		and float(SfxScript.CHART_BANDS[0][0]) == 650.0,
		str(SfxScript.CHART_BANDS.size()))

	print("RESULT pass=", _pass, " fail=", _fail)
	get_tree().quit(1 if _fail > 0 else 0)
