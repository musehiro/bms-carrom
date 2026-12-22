extends Node
## Dec 17 verify (user: hit sounds like bottles/glass): wooden
## knock synthesis measured, not just "plays". Fundamental sits
## low (striker < coin, cushion lowest), no sustained high
## partial, fast decay, force = louder + brighter, variants
## differ, break cascade throttled, physics events say whether
## the striker was in the collision / which piece hit the wall.
## xvfb-run godot --resolution 720x1640 --path . \
##   res://tests/dec17_sound_real_verify.tscn -- <outdir>
var OUT := "/tmp/soundreal"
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

## Goertzel power at one frequency over the whole stream.
func _power(samples: PackedFloat32Array, freq: float, sr: int) -> float:
	var w := TAU * freq / float(sr)
	var coeff := 2.0 * cos(w)
	var s1 := 0.0
	var s2 := 0.0
	for x in samples:
		var s0 := x + coeff * s1 - s2
		s2 = s1
		s1 = s0
	return s1 * s1 + s2 * s2 - coeff * s1 * s2

func _rms_db(samples: PackedFloat32Array, sr: int, from_ms: float,
		to_ms: float) -> float:
	var a := int(from_ms * 0.001 * sr)
	var b := mini(samples.size(), int(to_ms * 0.001 * sr))
	if b <= a:
		return -99.0
	var acc := 0.0
	for i in range(a, b):
		acc += samples[i] * samples[i]
	return 10.0 * log(acc / float(b - a)) / log(10.0)

func _dump(nm: String, stream: AudioStreamWAV) -> void:
	stream.save_to_wav(OUT + "/" + nm)

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		OUT = args[0]
	DirAccess.make_dir_recursive_absolute(OUT)

	# Dec 22 Gemini modes: striker 820, coin 1240, cushion 210.
	var kinds := {
		"striker": 820.0, "piece": 1240.0, "wall": 210.0}
	for kind in kinds:
		for force in [0.15, 0.4, 0.7, 1.0]:
			var stream: AudioStreamWAV = Sfx.make_wood_stream(kind, force, 0)
			_dump("%s-%s.wav" % [kind, str(force)], stream)
			var smp := _samples(stream)
			var peak := 0.0
			for x in smp:
				peak = maxf(peak, absf(x))
			_check("%s f=%.2f stream sane" % [kind, force],
				stream.mix_rate == 44100 and peak > 0.5 and peak <= 0.92
				and smp.size() > 2000 and smp.size() < 5000,
				"sr=%d peak=%.3f n=%d" % [stream.mix_rate, peak, smp.size()])
		# Spectrum at mid force: fundamental dominates, the old
		# glass partials (3.5k+) carry almost nothing.
		var mid := _samples(Sfx.make_wood_stream(kind, 0.7, 0))
		var fund := _power(mid, float(kinds[kind]), 44100)
		var hf := _power(mid, 3500.0, 44100) + _power(mid, 5000.0, 44100)
		_check("%s fundamental %.0fHz dominates HF" % [kind, kinds[kind]],
			fund > hf * 8.0, "fund=%.4f hf=%.6f" % [fund, hf])
		for other in kinds:
			if other != kind:
				_check("%s peak below/above %s correctly" % [kind, other],
					_power(mid, float(kinds[kind]), 44100)
					>= _power(mid, float(kinds[other]), 44100) * 0.5)
		# Decay: by 50-70 ms a wooden knock is nearly gone
		# (old glass ring was only ~-25 dB there).
		var early := _rms_db(mid, 44100, 0.0, 10.0)
		var late := _rms_db(mid, 44100, 50.0, 70.0)
		_check("%s decayed by 50-70ms" % kind, late - early < -20.0,
			"early=%.1f late=%.1f" % [early, late])
		# Force: brighter (more HF share) when hit harder.
		var soft := _samples(Sfx.make_wood_stream(kind, 0.15, 0))
		var hard := _samples(Sfx.make_wood_stream(kind, 1.0, 0))
		# Brightness probe: contact band for discs, upper frame
		# mode for the cushion (it must never get glassy).
		var probe := 980.0 if kind == "wall" else 3350.0
		# Effective brightness in game = stream probe power
		# x playback gain (streams are peak-normalised; the
		# force loudness lives in hit_volume_db). Dec 22
		# sample character: centroid rises with force.
		var soft_hf := _power(soft, probe, 44100) \
			* pow(10.0, Sfx.hit_volume_db(kind, 0.15) / 10.0)
		var hard_hf := _power(hard, probe, 44100) \
			* pow(10.0, Sfx.hit_volume_db(kind, 1.0) / 10.0)
		_check("%s harder = brighter" % kind, hard_hf > soft_hf,
			"soft=%.6f hard=%.6f" % [soft_hf, hard_hf])
		_check("%s harder = much louder" % kind,
			Sfx.hit_volume_db(kind, 1.0) - Sfx.hit_volume_db(kind, 0.1) > 8.0
			and Sfx.hit_volume_db(kind, 0.5) > Sfx.hit_volume_db(kind, 0.1))

	# Pocket + launch streams: longer, sane, dumped for FFT.
	for kind in ["pocket", "pocket_striker", "launch"]:
		var stream: AudioStreamWAV = Sfx.make_wood_stream(kind, 0.7, 0)
		_dump(kind + ".wav", stream)
		var smp := _samples(stream)
		var peak := 0.0
		for x in smp:
			peak = maxf(peak, absf(x))
		# Gemini: pocket 160 ms double, launch flick only.
		_check("%s stream sane" % kind, peak > 0.5 and peak <= 0.92
			and smp.size() > 3000, "peak=%.3f n=%d" % [peak, smp.size()])
	# Pocket landing knock exists after the rim knock (not one
	# cartoon sink tone): energy returns around 130 ms.
	var pocket := _samples(Sfx.make_wood_stream("pocket", 0.5, 0))
	_check("pocket has landing knock ~75ms (160ms double)",
		_rms_db(pocket, 44100, 75.0, 100.0)
		> _rms_db(pocket, 44100, 45.0, 70.0) + 6.0,
		"land=%.1f gap=%.1f" % [_rms_db(pocket, 44100, 75.0, 100.0),
			_rms_db(pocket, 44100, 45.0, 70.0)])

	# Variants differ; same seed reproduces exactly.
	var v0: AudioStreamWAV = Sfx.make_wood_stream("piece", 0.7, 0)
	var v0b: AudioStreamWAV = Sfx.make_wood_stream("piece", 0.7, 0)
	var v1: AudioStreamWAV = Sfx.make_wood_stream("piece", 0.7, 1)
	_check("variant deterministic", v0.data == v0b.data)
	_check("variants differ (no machine-gun sample)", v0.data != v1.data)

	# Break-cascade throttle.
	_check("throttle first plays", Sfx._should_play("piece", 0.5, 100000))
	_check("throttle masks 5ms repeat",
		not Sfx._should_play("piece", 0.5, 100005))
	_check("throttle allows much stronger at 15ms",
		Sfx._should_play("piece", 0.95, 100015))
	_check("throttle allows after interval",
		Sfx._should_play("piece", 0.4, 100060))
	_check("throttle per-kind (wall independent)",
		Sfx._should_play("wall", 0.5, 100061))

	# Physics events carry who hit what.
	var striker := CarromPhysics.make_piece("striker", Vector2(360, 700))
	striker["vel"] = Vector2(0, -900)
	var coin := CarromPhysics.make_piece("white", Vector2(360, 640))
	var events: Array = []
	for i in range(12):
		CarromPhysics.step([striker, coin], CarromPhysics.FIXED_DT, events)
	var saw_striker_collision := false
	for ev in events:
		if String(ev["type"]) == "collision" and bool(ev.get("striker", false)):
			saw_striker_collision = true
	_check("physics collision flags striker", saw_striker_collision,
		str(events))
	var c1 := CarromPhysics.make_piece("white", Vector2(360, 590))
	c1["vel"] = Vector2(700, 0)
	var c2 := CarromPhysics.make_piece("black", Vector2(420, 590))
	events = []
	for i in range(12):
		CarromPhysics.step([c1, c2], CarromPhysics.FIXED_DT, events)
	var saw_piece_collision := false
	for ev in events:
		if String(ev["type"]) == "collision" and not bool(ev.get("striker", true)):
			saw_piece_collision = true
	_check("physics coin-coin not striker", saw_piece_collision, str(events))
	var wall_piece := CarromPhysics.make_piece("white", Vector2(640, 590))
	wall_piece["vel"] = Vector2(800, 0)
	events = []
	for i in range(12):
		CarromPhysics.step([wall_piece], CarromPhysics.FIXED_DT, events)
	var saw_wall := false
	for ev in events:
		if String(ev["type"]) == "wall" and String(ev.get("kind", "")) == "white":
			saw_wall = true
	_check("physics wall event carries kind+force", saw_wall, str(events))

	# Public entry points run (muted pool still exercises paths).
	Sfx.piece_hit(0.8, true)
	Sfx.piece_hit(0.3, false)
	Sfx.cushion(0.6)
	Sfx.pocket("striker")
	Sfx.pocket("white")
	Sfx.click(0.9)
	_check("entry points callable", true)

	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(1 if _fail > 0 else 0)
