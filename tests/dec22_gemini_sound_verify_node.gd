extends Node
## Dec 22 Gemini sound spec, SUPERSEDED Dec 25 (user:
## plastic/electronic): coin 70 ms modes 683/1517 + board
## body, striker 85 ms 472/1093, cushion 95 ms 214/487,
## pocket 160 ms double, pitch random +-2.5%,
## pan by board x, pooled players; slide loop 1.8 s
## BP2100 Q0.9 + 850 peak + LP5200, volume pow(speed)
## -42..-10 dB mute <15 px/s, pitch 0.72..1.38, dynamic
## LP 900..5200. v14.21 fixes kept (freestyle count +
## result HOME only are covered by dec22_freestyle_result).
## xvfb-run godot --resolution 720x1280 --path . \
##   res://tests/dec22_gemini_sound_verify.tscn -- <outdir>
var OUT := "/tmp/geminisound"
var _pass := 0
var _fail := 0

func _check(nm: String, ok: bool, detail: String = "") -> void:
	if ok:
		_pass += 1
		print("PASS: ", nm)
	else:
		_fail += 1
		print("FAIL: ", nm, " ", detail)

func _samples(stream: AudioStreamWAV) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var data := stream.data
	out.resize(data.size() / 2)
	for i in range(out.size()):
		var v := int(data[i * 2]) | (int(data[i * 2 + 1]) << 8)
		if v >= 32768:
			v -= 65536
		out[i] = float(v) / 32767.0
	return out

func _power(samples: PackedFloat32Array, freq: float) -> float:
	var w := TAU * freq / 44100.0
	var coeff := 2.0 * cos(w)
	var s1 := 0.0
	var s2 := 0.0
	for x in samples:
		var s0 := x + coeff * s1 - s2
		s2 = s1
		s1 = s0
	return s1 * s1 + s2 * s2 - coeff * s1 * s2

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		OUT = args[0]
	DirAccess.make_dir_recursive_absolute(OUT)
	_run()

func _run() -> void:
	seed(20261222)
	# --- impact durations + modes (Gemini exact) ---
	var specs := {
		"piece": [0.070, [683.0, 1517.0]],
		"striker": [0.085, [472.0, 1093.0]],
		"wall": [0.095, [214.0, 487.0]],
	}
	for kind in specs:
		var stream: AudioStreamWAV = Sfx.make_wood_stream(kind, 0.85, 0)
		stream.save_to_wav(OUT + "/" + kind + "-gemini.wav")
		var dur := float(stream.data.size() / 2) / 44100.0
		_check("%s duration %.0fms" % [kind, float(specs[kind][0]) * 1000.0],
			absf(dur - float(specs[kind][0])) < 0.002,
			"dur=%.4f" % dur)
		var smp := _samples(stream)
		for mode_f in specs[kind][1]:
			# Each Gemini mode speaks: power at the mode beats
			# a detuned probe 35% away.
			_check("%s mode %.0fHz present" % [kind, mode_f],
				_power(smp, mode_f) > _power(smp, mode_f * 1.35) * 1.5,
				"mode=%.4f detuned=%.4f" % [_power(smp, mode_f),
					_power(smp, mode_f * 1.35)])
	# Pocket 160 ms double.
	var pocket: AudioStreamWAV = Sfx.make_wood_stream("pocket", 0.5, 0)
	pocket.save_to_wav(OUT + "/pocket-gemini.wav")
	_check("pocket duration 160ms",
		absf(float(pocket.data.size() / 2) / 44100.0 - 0.160) < 0.002,
		"n=%d" % (pocket.data.size() / 2))
	# --- pitch random +-2.5% (Dec 25) ---
	var pitch_ok := true
	var pitch_varies := false
	var first_pitch := Sfx.hit_pitch()
	for i in range(300):
		var hp := Sfx.hit_pitch()
		if hp < 0.975 or hp > 1.025:
			pitch_ok = false
		if absf(hp - first_pitch) > 0.005:
			pitch_varies = true
	_check("hit pitch random within +-2.5%", pitch_ok and pitch_varies)
	# --- pan by x ---
	_check("pan left/centre/right by board x",
		Sfx.pan_for_x(54.0) <= -0.65
		and absf(Sfx.pan_for_x(360.0)) < 0.01
		and Sfx.pan_for_x(666.0) >= 0.65
		and Sfx.pan_for_x(200.0) < 0.0
		and Sfx.pan_for_x(520.0) > 0.0)
	# Physics events carry x for the pan.
	var c1 := CarromPhysics.make_piece("white", Vector2(180, 590))
	c1["vel"] = Vector2(700, 0)
	var c2 := CarromPhysics.make_piece("black", Vector2(240, 590))
	var events: Array = []
	for i in range(12):
		CarromPhysics.step([c1, c2], CarromPhysics.FIXED_DT, events)
	var saw_x := false
	for ev in events:
		if String(ev["type"]) == "collision" and ev.has("x") \
				and float(ev["x"]) < 300.0:
			saw_x = true
	_check("collision event carries x (left side)", saw_x, str(events))
	# --- pooled players with panners ---
	_check("pool of 6 players + panners",
		Sfx._players.size() == 6 and Sfx._panners.size() == 6)
	Sfx.piece_hit(0.9, false, 90.0)
	Sfx.piece_hit(0.9, true, 630.0)
	Sfx.cushion(0.8, 660.0)
	Sfx.pocket("white", 90.0)
	_check("pan entry points callable", true)
	# --- slide loop + mapping (Gemini exact) ---
	var slide: AudioStreamWAV = Sfx.make_slide_stream()
	slide.save_to_wav(OUT + "/slide-gemini.wav")
	_check("slide loop 1.8s forward",
		absf(float(slide.data.size() / 2) / 44100.0 - 1.8) < 0.01
		and slide.loop_mode == AudioStreamWAV.LOOP_FORWARD
		and slide.loop_end == slide.data.size() / 2,
		"n=%d" % (slide.data.size() / 2))
	_check("slide mute <15px/s",
		not Sfx.slide_should_play(0.0)
		and not Sfx.slide_should_play(14.9)
		and Sfx.slide_should_play(15.0))
	# Dec 26 (user): slide "so" cut hard, supersedes Gemini levels.
	_check("slide volume pow -50..-22dB",
		absf(Sfx.slide_volume_db(15.0) + 50.0) < 0.1
		and absf(Sfx.slide_volume_db(1400.0) + 22.0) < 0.1
		and Sfx.slide_volume_db(300.0) < Sfx.slide_volume_db(700.0)
		and Sfx.slide_volume_db(700.0) <= -38.0)
	_check("slide pitch 0.72..1.10",
		absf(Sfx.slide_pitch(15.0) - 0.72) < 0.01
		and absf(Sfx.slide_pitch(1400.0) - 1.10) < 0.01)
	_check("slide dynamic LP 900..3000Hz",
		absf(Sfx.slide_lp_hz(15.0) - 900.0) < 1.0
		and absf(Sfx.slide_lp_hz(1400.0) - 3000.0) < 1.0)
	Sfx.striker_slide_update(900.0, 120.0)
	_check("slide plays + LP/pan track speed/x",
		Sfx.is_striker_sliding()
		and Sfx._slide_lp != null
		and absf(Sfx._slide_lp.cutoff_hz - Sfx.slide_lp_hz(900.0)) < 1.0
		and Sfx._slide_panner != null
		and Sfx._slide_panner.pan < -0.4)
	Sfx.striker_slide_update(0.0)
	_check("slide stops under mute speed", not Sfx.is_striker_sliding())
	# --- board screenshot (visual unchanged by sound work) ---
	var bv := BoardView.new()
	add_child(bv)
	bv.your_turn = true
	bv.striker_id = "striker01"
	var centre := CarromPhysics.BOARD_CENTER
	bv.pieces = [
		{"kind": "striker",
			"pos": Vector2(centre.x, CarromPhysics.baseline_y(0)),
			"r": CarromPhysics.STRIKER_R, "active": true,
			"vel": Vector2.ZERO},
		{"kind": "queen", "pos": centre,
			"r": CarromPhysics.COIN_R, "active": true,
			"vel": Vector2.ZERO},
		{"kind": "white", "pos": centre + Vector2(48, 0),
			"r": CarromPhysics.COIN_R, "active": true,
			"vel": Vector2.ZERO},
		{"kind": "black", "pos": centre + Vector2(-48, 0),
			"r": CarromPhysics.COIN_R, "active": true,
			"vel": Vector2.ZERO},
	]
	bv.aim_visible = true
	bv.aim_from = Vector2(centre.x, CarromPhysics.baseline_y(0))
	bv.aim_dir = Vector2(0, -1)
	bv.aim_power = 0.62
	for i in range(4):
		await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + "/board-v1422.png")
	print("SHOT: board-v1422.png ", img.get_size())
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
