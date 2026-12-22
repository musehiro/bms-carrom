extends Node

## Sfx — autoload. Procedural sounds (no audio files needed).
## Dec 17 (user: hit sounds like bottles/glass): board hits are
## a physical wooden knock, not ringing sine partials.
## Dec 22 (user sample video, analysed): his reference hit
## is a BRIGHT wooden "tak" — dominant modes ~1.1-3.4 kHz,
## first-40 ms centroid 2.3-2.9 kHz, almost no energy below
## 500 Hz, decay ~-20 dB by 50 ms — and his striker slide is
## a very quiet bright dry wooden scrape (centroid ~4-5 kHz,
## peak -35..-45 dB under a hard hit), only while it moves.
## Our Dec 17 knock (modes 560-1850 Hz + thump, centroid
## ~0.9 kHz) and v14.19 slide (lowpassed rumble) were far
## too dull/low next to that sample, so both are
## re-synthesised to the measured character. Our own
## synthesis only — no sample audio is copied. Force changes
## loudness, brightness and decay, never a glassy pitch climb.
## The win cheer is the one file-based sound: res://audio/cheer.wav
## (crowd cheer, supplied alongside this code) — played through the same
## 6-player pool on the Master bus, so the mute toggle respects it.

## Dec 17 performance spec (stream music, adapted): the game
## has NO background-music track — every sound is procedural
## except this one cheer file. It is no longer preload()ed in
## the autoload (that decoded it on the main thread at launch);
## it loads on the loader thread from _ready and is collected
## at first cheer. If a BGM track is ever added it must be
## OGG (AudioStreamOggVorbis streams from disk) requested the
## same threaded way — never a preload()ed WAV.
const CHEER_PATH := "res://audio/cheer.wav"
var _cheer: AudioStream = null

var _players: Array = []
var _enabled := true

var _scroll_accum := 0.0
var _scroll_last := {}

# Wooden-hit stream cache: kind|force-bucket|variant. Built
# lazily, common ones prewarmed one per frame after launch so
# a break never pays synthesis cost mid-shot.
var _wood_cache := {}
var _wood_variant := {}
var _wood_prewarm: Array = []
var _last_hit_ms := {}
var _last_hit_force := {}

# Dec 22 (user video): striker sliding side-to-side on the
# baseline = a wooden rubbing sound ONLY while it actually
# moves. One dedicated looping player (never the hit pool, so
# it can never steal a knock); the match feeds it the striker's
# real slide speed every frame in "place" and it stops the
# moment the slider stops. No background loop at rest.
var _slide_player: AudioStreamPlayer = null
var _slide_stream: AudioStreamWAV = null

func _ready() -> void:
	ResourceLoader.load_threaded_request(CHEER_PATH, "", true)
	for i in range(6):
		var p := AudioStreamPlayer.new()
		p.bus = "Master"
		add_child(p)
		_players.append(p)
	_slide_player = AudioStreamPlayer.new()
	_slide_player.bus = "Master"
	add_child(_slide_player)
	# Dec 15 (user): sound on EVERY interaction — any tab/button
	# clicked = click sound, back button = its own sound, every
	# scroll = soft rolling/ticking. Wired globally here so no
	# screen can forget: every BaseButton added to the tree and
	# every ScrollContainer's bars are hooked as they appear.
	get_tree().node_added.connect(_on_node_added)
	# Dec 19 lag fix (user phone: pieces stutter when hit at the
	# start): _wood_stream rotates 3 variants per kind/bucket, but
	# only variant 0 was prewarmed — variants 1 and 2 were
	# SYNTHESIZED on the main thread (44.1 kHz, thousands of
	# samples x modes in GDScript) at the first break hits.
	# Prewarm every variant, still one per frame after launch, so
	# no hit in a match ever pays synthesis cost.
	for kind in ["striker", "piece", "wall"]:
		for bucket in [0.15, 0.4, 0.7, 1.0]:
			for variant in range(3):
				_wood_prewarm.append([kind, bucket, variant])
	for variant in range(3):
		_wood_prewarm.append(["pocket", 0.5, variant])
		_wood_prewarm.append(["pocket_striker", 0.5, variant])
		_wood_prewarm.append(["launch", 0.7, variant])

var _prewarm_delay := 5.0 # Dec 21: synthesis waits past splash + home settle, then 1/frame

func _process(delta: float) -> void:
	if _prewarm_delay > 0.0:
		_prewarm_delay -= delta
		return
	if _wood_prewarm.is_empty():
		set_process(false)
		return
	for i in range(1):
		if _wood_prewarm.is_empty():
			break
		var job: Array = _wood_prewarm.pop_front()
		_wood_stream(String(job[0]), float(job[1]), int(job[2]))

func _on_node_added(node: Node) -> void:
	if node is BaseButton:
		var b := node as BaseButton
		if not b.pressed.is_connected(_on_any_button_pressed):
			b.pressed.connect(_on_any_button_pressed.bind(b))
	elif node is ScrollContainer:
		var sc := node as ScrollContainer
		# Dec 17 fix5: grey scrollbars removed everywhere; the
		# container still drag-scrolls (SHOW_NEVER only hides bars).
		if sc.vertical_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED:
			sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
		if sc.horizontal_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED:
			sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
		# Bars exist after the container enters the tree.
		sc.ready.connect(func() -> void: _hook_scroll(sc))

func _on_any_button_pressed(b: BaseButton) -> void:
	if not is_instance_valid(b):
		return
	var n := String(b.name).to_lower()
	if n.contains("back"):
		ui_back()
	else:
		ui_click()

func _hook_scroll(sc: ScrollContainer) -> void:
	if not is_instance_valid(sc):
		return
	for bar in [sc.get_v_scroll_bar(), sc.get_h_scroll_bar()]:
		if bar != null and not bar.value_changed.is_connected(_on_scrolled):
			bar.value_changed.connect(_on_scrolled.bind(bar))

func _on_scrolled(value: float, bar: ScrollBar) -> void:
	var last := float(_scroll_last.get(bar, value))
	_scroll_last[bar] = value
	_scroll_accum += absf(value - last)
	# One soft tick per ~90 px of travel — a rolling feel while
	# scrolling, never a machine-gun of ticks.
	if _scroll_accum >= 90.0:
		_scroll_accum = 0.0
		ui_scroll()

## Dec 17 page/button lag: UI tones are identical every tap —
## synthesize once and reuse, never on the tap path itself.
var _ui_tone_cache := {}

func _ui_tone(key: String, freq: float, duration: float,
		decay: float, noise: float) -> AudioStreamWAV:
	if not _ui_tone_cache.has(key):
		_ui_tone_cache[key] = _tone(freq, duration, decay, noise)
	return _ui_tone_cache[key]

## UI click: any tab/button (user Dec 15).
func ui_click() -> void:
	_play(_ui_tone("click", 1400.0, 0.045, 130.0, 0.25), -13.0, 1.0)

## Back button: slightly lower two-tone (user Dec 15).
func ui_back() -> void:
	_play(_ui_tone("back1", 880.0, 0.06, 110.0, 0.2), -13.0, 1.0)
	_play(_ui_tone("back2", 620.0, 0.07, 100.0, 0.15), -15.0, 1.0)

## VS waiting tick REMOVED (user Dec 16: the "tin-tin" on every
## profile switch). Kept as a no-op so callers stay valid; every
## other sound is untouched.
func ui_tick() -> void:
	pass

## Scroll: soft rolling tick (user Dec 15).
func ui_scroll() -> void:
	_play(_ui_tone("scroll", 700.0, 0.035, 140.0, 0.4), -20.0, 0.9 + randf() * 0.2)

## Stage cards sliding left/right (user Dec 15 11:34): same
## family as the scroll sound — a short rolling tick-tick-tick
## as the card travels, not a single click.
func ui_slide() -> void:
	_play(_slide_sound(), -17.0, 0.95 + randf() * 0.1)

func _slide_sound() -> AudioStreamWAV:
	var sample_rate := 22050
	var duration := 0.22
	var frames := int(sample_rate * duration)
	var data := PackedByteArray()
	data.resize(frames * 2)
	# Four soft ticks spaced like a card passing detents.
	for tick_i in range(4):
		var t0 := 0.02 + float(tick_i) * 0.05
		var start := int(t0 * sample_rate)
		for i in range(int(0.035 * sample_rate)):
			var idx := start + i
			if idx >= frames:
				break
			var t := float(i) / sample_rate
			var env := exp(-t * 150.0)
			var v := sin(TAU * 720.0 * t) * env * 0.55
			v += (randf() * 2.0 - 1.0) * 0.22 * env
			var cur := int(data[idx * 2]) | (int(data[idx * 2 + 1]) << 8)
			if cur >= 32768:
				cur -= 65536
			var mixed := clampi(cur + int(clampf(v, -1.0, 1.0) * 20000.0), -32767, 32767)
			data[idx * 2] = mixed & 0xFF
			data[idx * 2 + 1] = (mixed >> 8) & 0xFF
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sample_rate
	stream.stereo = false
	stream.data = data
	return stream

## --- Real wooden board hits (Dec 17) ---
## Why the old sound read as bottles/glass: pure sine partials
## at 1500-6300 Hz ringing ~90 ms, pitch climbing with force.
## A wooden disc on a plywood board is the opposite: the
## contact itself is a few-ms noise "tak", the disc body modes
## sit low (coin ~820 Hz, bigger striker ~560 Hz, frame
## ~340 Hz) and die in tens of ms, and the board answers with
## a short low thump. Harder hits are louder, brighter (more
## transient/upper modes) and ring a little longer — the
## fundamental stays put, as on a real board.
const WOOD_SR := 44100
const WOOD_PARAMS := {
	"striker": {"dur": 0.18, "noise": 2.8, "hp": 0.92,
		"lp": 0.32, "tail": 0.45,
		"modes": [[980.0, 0.42, 64.0], [1480.0, 0.38, 102.0],
			[2080.0, 0.32, 160.0], [2780.0, 0.18, 240.0]],
		"thump": [175.0, 0.10, 55.0]},
	"piece": {"dur": 0.18, "noise": 2.6, "hp": 0.93,
		"lp": 0.35, "tail": 0.45,
		"modes": [[1240.0, 0.42, 70.0], [1820.0, 0.38, 115.0],
			[2560.0, 0.34, 175.0], [3350.0, 0.20, 260.0]],
		"thump": [205.0, 0.08, 62.0]},
	"wall": {"dur": 0.18, "noise": 1.5, "hp": 0.90,
		"lp": 0.26, "tail": 0.35,
		"modes": [[640.0, 0.46, 60.0], [1020.0, 0.40, 98.0],
			[1580.0, 0.30, 160.0], [2150.0, 0.14, 230.0]],
		"thump": [150.0, 0.12, 48.0]},
}

## Loudness from impact force: soft touches stay soft, a full
## break is the loudest thing on the board. Continuous even
## though the stream itself is force-bucketed.
func hit_volume_db(kind: String, force: float) -> float:
	var f := clampf(force, 0.0, 1.0)
	match kind:
		"striker":
			return -17.0 + 16.0 * pow(f, 0.7)
		"wall":
			return -18.0 + 14.0 * pow(f, 0.7)
		"pocket", "pocket_striker":
			return -6.0
		"launch":
			return -17.0 + 9.0 * f
		_:
			return -19.0 + 15.0 * pow(f, 0.7)

## A break is many collisions a few ms apart; playing every
## one stacks into a ringing chorus (and steals the 6-player
## pool). Same-kind hits closer than ~30 ms are masked by the
## ear anyway — skip them unless clearly stronger.
func _should_play(kind: String, force: float, now_ms: int) -> bool:
	var interval := 30
	if kind == "wall":
		interval = 50
	elif kind.begins_with("pocket"):
		interval = 80
	elif kind == "launch":
		interval = 0
	var last_ms := int(_last_hit_ms.get(kind, -100000))
	var last_force := float(_last_hit_force.get(kind, 0.0))
	var elapsed := now_ms - last_ms
	if elapsed < interval and not (elapsed >= 12 and force > last_force * 1.7):
		return false
	_last_hit_ms[kind] = now_ms
	_last_hit_force[kind] = force
	return true

## Piece-on-piece (striker=true for the bigger, lower striker
## disc). force 0..1 from the physics impact speed.
func piece_hit(force: float = 0.5, striker: bool = false) -> void:
	var kind := "striker" if striker else "piece"
	var f := clampf(force, 0.03, 1.0)
	if not _should_play(kind, f, Time.get_ticks_msec()):
		return
	_play(_wood_stream(kind, f), hit_volume_db(kind, f), 1.0)

func striker_hit(force: float = 0.5) -> void:
	piece_hit(force, true)

## Cushion/frame: dull wooden knock, force-scaled (was a fixed
## 320 Hz sine at one volume for every wall touch).
func cushion(force: float = 0.5) -> void:
	var f := clampf(force, 0.03, 1.0)
	if not _should_play("wall", f, Time.get_ticks_msec()):
		return
	_play(_wood_stream("wall", f), hit_volume_db("wall", f), 1.0)

## Pocket: rim knock, fabric/net rustle, then the piece lands
## on the stack with damped wooden knocks. No chime, no
## pitch-fall cartoon sink. Striker falls heavier/lower.
func pocket(kind: String = "piece") -> void:
	var key := "pocket_striker" if kind == "striker" else "pocket"
	if not _should_play(key, 0.6, Time.get_ticks_msec()):
		return
	_play(_wood_stream(key, 0.5), hit_volume_db(key, 0.5), 1.0)

## Striker launch (name kept for callers): a finger flick tick
## and the striker sliding on the board — NOT a piece clack
## before anything has been hit.
func click(force: float = 0.7) -> void:
	var f := clampf(force, 0.05, 1.0)
	if not _should_play("launch", f, Time.get_ticks_msec()):
		return
	_play(_wood_stream("launch", f), hit_volume_db("launch", f), 1.0)

func _force_bucket(force: float) -> float:
	var best := 0.15
	for b in [0.15, 0.4, 0.7, 1.0]:
		if absf(force - b) < absf(force - best):
			best = b
	return best

func _wood_stream(kind: String, force: float, variant: int = -1) -> AudioStreamWAV:
	var bucket := _force_bucket(force)
	var v := variant
	if v < 0:
		v = int(_wood_variant.get(kind, 0))
		_wood_variant[kind] = (v + 1) % 3
	var key := "%s|%.2f|%d" % [kind, bucket, v]
	if _wood_cache.has(key):
		return _wood_cache[key]
	var stream := make_wood_stream(kind, bucket, v)
	_wood_cache[key] = stream
	return stream

## Deterministic synthesis (seeded by kind/bucket/variant) so
## variants differ slightly hit to hit — no machine-gun same
## sample — while tests can measure the exact stream.
func make_wood_stream(kind: String, force: float, variant: int = 0) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(abs(hash("%s|%.2f|%d" % [kind, force, variant]))) + 7
	var f := clampf(force, 0.03, 1.0)
	var samples: PackedFloat32Array
	match kind:
		"pocket", "pocket_striker":
			samples = _pocket_samples(kind == "pocket_striker", rng)
		"launch":
			samples = _launch_samples(f, rng)
		_:
			samples = _knock_samples(kind, f, rng)
	# Normalize to a fixed peak; loudness lives in volume_db.
	var peak := 0.0
	for x in samples:
		peak = maxf(peak, absf(x))
	if peak > 0.0:
		var g := 0.9 / peak
		for i in range(samples.size()):
			samples[i] *= g
	return _encode(samples)

func _encode(samples: PackedFloat32Array) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in range(samples.size()):
		var v := int(clampf(samples[i], -1.0, 1.0) * 32767.0)
		data[i * 2] = v & 0xFF
		data[i * 2 + 1] = (v >> 8) & 0xFF
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = WOOD_SR
	stream.stereo = false
	stream.data = data
	return stream

## One wooden knock. freq_scale < 1 for a knock landing in the
## pocket stack (muffled, slightly lower).
func _knock_samples(kind: String, force: float, rng: RandomNumberGenerator,
		freq_scale: float = 1.0) -> PackedFloat32Array:
	var params: Dictionary = WOOD_PARAMS.get(kind, WOOD_PARAMS["piece"])
	var frames := int(WOOD_SR * float(params["dur"]))
	var out := PackedFloat32Array()
	out.resize(frames)
	var bright := 0.30 + 0.70 * force
	var decay_scale := 1.22 - 0.40 * force # harder = rings a bit longer
	# Resolve per-hit variation once, not per sample.
	var modes: Array = []
	var mode_idx := 0
	for m in params["modes"]:
		var freq := float(m[0]) * freq_scale * rng.randf_range(0.97, 1.03)
		# Fundamental (first mode) always speaks; upper modes
		# only join on harder hits — soft = dull, hard = bright.
		var amp := float(m[1]) * (bright if mode_idx > 0
			else 0.75 + 0.25 * force)
		mode_idx += 1
		modes.append([freq, amp, float(m[2]) * decay_scale,
			rng.randf_range(0.0, 0.6)])
	var thump: Array = params["thump"]
	var thump_freq := float(thump[0]) * freq_scale
	var thump_amp := float(thump[1]) * (0.55 + 0.55 * force)
	var noise_amp := float(params["noise"]) * bright
	# Contact "tak": band-limited noise (one-pole highpass +
	# lowpass, ~1-4 kHz like the sample) decaying over
	# ~25 ms, plus a quieter lower board tail (~-20 dB by
	# 50 ms in the sample). Differenced noise measured
	# >8 kHz — glassy, not wood.
	var noise_decay := 210.0 - 60.0 * force
	var hp_a := float(params.get("hp", 0.93))
	var lp_a := float(params.get("lp", 0.35))
	var tail_amp := float(params.get("tail", 0.45)) * bright
	var prev_noise := 0.0
	var hp := 0.0
	var lp := 0.0
	var hp2 := 0.0
	var lp2 := 0.0
	for i in range(frames):
		var t := float(i) / WOOD_SR
		var s := sin(TAU * thump_freq * t) * thump_amp * exp(-t * float(thump[2]))
		for m in modes:
			s += sin(TAU * float(m[0]) * t + float(m[3])) * float(m[1]) \
				* exp(-t * float(m[2]))
		var noise := rng.randf_range(-1.0, 1.0)
		hp = hp_a * (hp + noise - prev_noise)
		hp2 = 0.95 * (hp2 + noise - prev_noise)
		prev_noise = noise
		lp += lp_a * (hp - lp)
		lp2 += 0.20 * (hp2 - lp2)
		s += lp * noise_amp * exp(-t * noise_decay)
		s += lp2 * tail_amp * exp(-t * 42.0)
		# 0.2 ms attack ramp: fast like real contact, no click
		# artifact from a waveform step.
		out[i] = s * minf(1.0, t / 0.0002)
	return out

func _mix_into(buf: PackedFloat32Array, src: PackedFloat32Array,
		at_sec: float, gain: float) -> void:
	var start := int(at_sec * WOOD_SR)
	for i in range(src.size()):
		var idx := start + i
		if idx >= buf.size():
			break
		buf[idx] += src[i] * gain

func _pocket_samples(striker: bool, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var buf := PackedFloat32Array()
	buf.resize(int(WOOD_SR * 0.40))
	var disc := "striker" if striker else "piece"
	# Rim knock as it tips over the edge, then the landing
	# knock on the stack and two small settles.
	_mix_into(buf, _knock_samples(disc, 0.45, rng), 0.0, 0.55)
	_mix_into(buf, _knock_samples(disc, 0.65, rng, 0.92), 0.13, 0.9)
	_mix_into(buf, _knock_samples(disc, 0.32, rng, 0.95), 0.23, 0.45)
	_mix_into(buf, _knock_samples(disc, 0.18, rng, 0.97), 0.31, 0.25)
	# Net/fabric rustle while it drops: soft lowpassed noise,
	# no swish whistle.
	var lp := 0.0
	for i in range(buf.size()):
		var t := float(i) / WOOD_SR
		lp += 0.06 * (rng.randf_range(-1.0, 1.0) - lp)
		if t > 0.03 and t < 0.29:
			buf[i] += lp * 0.45 * sin(PI * (t - 0.03) / 0.26)
	return buf

func _launch_samples(force: float, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var buf := PackedFloat32Array()
	buf.resize(int(WOOD_SR * 0.20))
	# Finger flick tick on the striker edge, quiet.
	_mix_into(buf, _knock_samples("striker", 0.2 + 0.3 * force, rng), 0.0, 0.30)
	# Slide: bright dry wooden scrape (same band as the
	# Dec 22 sample slide, centroid ~4-5 kHz), rises then
	# dies as the striker runs away. Quiet — in the sample
	# the slide sits far under the hits.
	var hp := 0.0
	var lp := 0.0
	var prev := 0.0
	for i in range(buf.size()):
		var t := float(i) / WOOD_SR
		var noise := rng.randf_range(-1.0, 1.0)
		hp = 0.92 * (hp + noise - prev)
		prev = noise
		lp += 0.30 * (hp - lp)
		var env := minf(1.0, t / 0.03) * exp(-t * 16.0)
		buf[i] += lp * (0.16 + 0.20 * force) * env
	return buf

## Dec 17 fix6: THE one sound mute. Save.sound_on is the truth;
## every toggle (home Settings, match pause, startup) goes through
## Save.set_sound_on -> here, so the Sfx gate and the Master bus
## can never disagree again (before: Settings muted only the bus,
## match/startup only this gate — OFF in Settings, restart, ON in
## Settings stayed silent until the next restart).
## --- Striker slide rub (Dec 22, user video) ---
## Pure mapping so tests pin it: silent below a real movement
## threshold, volume + pitch following the slide speed.
const SLIDE_MIN_SPEED := 35.0 # board px/s

static func slide_should_play(speed: float) -> bool:
	return speed >= SLIDE_MIN_SPEED

## Sample levels: slide peak 0.012-0.030 against a hard
## hit at ~0.99. This stream peaks at 0.72, hits at 0.9,
## so -42..-26 dB puts the slide peak at ~0.006-0.036 —
## the same quiet-under-the-hits balance as his sample,
## rising with speed. (v14.19 -34..-12 dB was far louder.)
static func slide_volume_db(speed: float) -> float:
	var t := clampf((speed - SLIDE_MIN_SPEED) / 665.0, 0.0, 1.0)
	return -42.0 + 16.0 * pow(t, 0.6)

static func slide_pitch(speed: float) -> float:
	var t := clampf((speed - SLIDE_MIN_SPEED) / 665.0, 0.0, 1.0)
	return 0.92 + 0.26 * t

## Feed the striker's current slide speed (board px/s) while
## placing. Starts the wooden rub when it moves, tracks its
## volume/pitch, and stops it as soon as movement stops.
func striker_slide_update(speed: float) -> void:
	if not _enabled or not slide_should_play(speed):
		striker_slide_stop()
		return
	if _slide_player == null:
		return
	if _slide_stream == null:
		_slide_stream = make_slide_stream()
	if _slide_player.stream != _slide_stream:
		_slide_player.stream = _slide_stream
	_slide_player.volume_db = slide_volume_db(speed)
	_slide_player.pitch_scale = slide_pitch(speed)
	if not _slide_player.playing:
		_slide_player.play()

func striker_slide_stop() -> void:
	if _slide_player != null and _slide_player.playing:
		_slide_player.stop()

func is_striker_sliding() -> bool:
	return _slide_player != null and _slide_player.playing

## Looping wooden rub: lowpassed board noise with a slow grain
## wobble, ends crossfaded into the start so the loop has no
## click. Real wood friction only — no tone, no bottle ring.
func make_slide_stream() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261222
	var frames := int(WOOD_SR * 1.4)
	var buf := PackedFloat32Array()
	buf.resize(frames)
	# Bright dry scrape like the sample: white noise through
	# a one-pole highpass (0.92) and lowpass (0.30) —
	# measured centroid ~5 kHz, energy 500 Hz-16 kHz,
	# matching the sample slide. A slow stick-slip grain
	# envelope keeps it wooden, never a steady hiss.
	var hp := 0.0
	var lp := 0.0
	var prev := 0.0
	var grain_env := 0.8
	for i in range(frames):
		var t := float(i) / WOOD_SR
		var noise := rng.randf_range(-1.0, 1.0)
		hp = 0.92 * (hp + noise - prev)
		prev = noise
		lp += 0.30 * (hp - lp)
		grain_env += 0.0012 * (rng.randf_range(0.45, 1.15) - grain_env)
		var wobble := 0.88 + 0.12 * sin(TAU * 2.3 * t) * sin(TAU * 0.9 * t + 1.3)
		buf[i] = lp * 2.4 * grain_env * wobble
	# Crossfade the last 0.15 s into the head: clean loop.
	var fade := int(WOOD_SR * 0.15)
	for i in range(fade):
		var w := float(i) / float(fade)
		buf[frames - fade + i] = buf[frames - fade + i] * (1.0 - w) + buf[i] * w
	var peak := 0.0
	for x in buf:
		peak = maxf(peak, absf(x))
	if peak > 0.0:
		var g := 0.72 / peak
		for i in range(buf.size()):
			buf[i] *= g
	var stream := _encode(buf)
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = frames
	return stream

func set_enabled(on: bool) -> void:
	_enabled = on
	if not on:
		striker_slide_stop()
	AudioServer.set_bus_mute(0, not on)

func is_enabled() -> bool:
	return _enabled

func _play(stream: AudioStreamWAV, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	if not _enabled:
		return
	for p in _players:
		if not p.playing:
			p.stream = stream
			p.volume_db = volume_db
			p.pitch_scale = pitch
			p.play()
			return
	_players[0].stream = stream
	_players[0].volume_db = volume_db
	_players[0].pitch_scale = pitch
	_players[0].play()

func _tone(freq: float, duration: float, decay: float, noise: float = 0.0, sample_rate: int = 22050) -> AudioStreamWAV:
	var frames := int(sample_rate * duration)
	var data := PackedByteArray()
	data.resize(frames * 2)
	for i in range(frames):
		var t := float(i) / sample_rate
		var env := exp(-t * decay)
		var s := sin(TAU * freq * t) * env
		if noise > 0.0:
			s += (randf() * 2.0 - 1.0) * noise * env
		var v := int(clampf(s, -1.0, 1.0) * 32767.0)
		data[i * 2] = v & 0xFF
		data[i * 2 + 1] = (v >> 8) & 0xFF
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sample_rate
	stream.stereo = false
	stream.data = data
	return stream

func foul() -> void:
	_play(_tone(160.0, 0.3, 12.0, 0.15), -6.0, 0.8)

func win() -> void:
	_play(_tone(523.0, 0.5, 8.0), -4.0, 1.0)
	_play(_tone(784.0, 0.5, 8.0), -6.0, 1.0)

## Win cheer (crowd applause, res://audio/cheer.wav). Same pool, same
## Master bus as every other sound — the mute toggle respects it.
func cheer() -> void:
	if _cheer == null:
		if ResourceLoader.load_threaded_get_status(CHEER_PATH) \
				== ResourceLoader.THREAD_LOAD_LOADED:
			_cheer = ResourceLoader.load_threaded_get(CHEER_PATH)
		else:
			_cheer = load(CHEER_PATH) # fallback: 87 KB, first win only
	if _cheer != null:
		_play(_cheer, -4.0, 1.0)

func tap() -> void:
	_play(_tone(1200.0, 0.04, 120.0, 0.2), -12.0, 1.0)

## Coin-drop sting (VS pairing screen, 2026-11-28): our own
## synthesised sound — a cascade of short metallic clinks as the
## pooled coins land in the pile. No audio file, nothing copied.
func coin_drop() -> void:
	_play(_coin_sting(), -5.0, 1.0)

## Gold-check round 3 (D4): the coin-drop AUDIO ARC — opening sting when
## the VS search starts, and a 2.4 s burst->rain arc (loudest at the pile
## landing) played at burst start. Replaces coin_drop() at pile time (see
## vs_pairing P3-a); coin_drop() stays for back-compat.
func coin_arc() -> void:
	_play(GoldCheckCoinArc.burst_rain_arc(), -5.0, 1.0)

func vs_opening_sting() -> void:
	_play(GoldCheckCoinArc.opening_sting(), -8.0, 1.0)

func _coin_sting() -> AudioStreamWAV:
	var sample_rate := 22050
	var duration := 0.55
	var frames := int(sample_rate * duration)
	var data := PackedByteArray()
	data.resize(frames * 2)
	# Four clinks, staggered, each a bright metallic tone decaying
	# fast — the pile landing, not a single note.
	var clinks := [[0.00, 2093.0], [0.07, 2637.0], [0.15, 1760.0], [0.24, 3136.0]]
	for i in range(frames):
		var t := float(i) / sample_rate
		var s := 0.0
		for cl in clinks:
			var t0: float = cl[0]
			if t >= t0:
				var dt := t - t0
				s += sin(TAU * float(cl[1]) * dt) * exp(-dt * 26.0) * 0.45
				s += sin(TAU * float(cl[1]) * 2.0 * dt) * exp(-dt * 40.0) * 0.15
		var v := int(clampf(s, -1.0, 1.0) * 32767.0)
		data[i * 2] = v & 0xFF
		data[i * 2 + 1] = (v >> 8) & 0xFF
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sample_rate
	stream.stereo = false
	stream.data = data
	return stream
