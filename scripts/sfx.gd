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
## Dec 22 Gemini spec applied then, SUPERSEDED Dec 25 (user:
## plastic/electronic): coin/striker/wall are now low
## inharmonic wooden modes + board body + broadband contact
## (see WOOD_PARAMS), pitch jitter +-2.5%. Kept from Dec 22:
## pocket 160 ms double knock; pan by board x; pooled
## players. Slide
## loop 1.8 s, BP 2100 Hz Q0.9 + 850 Hz peak + LP 5200,
## volume pow(speed) -42..-10 dB, mute <15 px/s, pitch
## 0.72..1.38, dynamic LP 900..5200 Hz. Sample check: the
## coin/striker modes sit inside his sample's measured
## 1.1-3.4 kHz hit band (4120 top mode is the one brighter
## edge) and 55/75 ms matches its -20 dB-by-50 ms decay.
## Gemini gave noise centres only, so noise level/Q are
## calibrated to the sample centroid (first-40 ms measured
## piece ~3.0 kHz, striker ~2.7 kHz vs sample 2.3-2.9 kHz);
## the
## slide BP centre 2100 Hz is duller than the sample slide's
## 4-5 kHz centroid, and -10 dB is only reached at full shot
## speed (1400 px/s) — at placement speeds the pow curve
## keeps it at the sample's quiet -31..-42 dB balance.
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
var _panners: Array = [] # one AudioEffectPanner per pool player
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
var _slide_lp: AudioEffectLowPassFilter = null
var _slide_panner: AudioEffectPanner = null

## One runtime bus per pooled player (panner -> Master) plus
## one slide bus (dynamic lowpass + panner -> Master), so pan
## and the slide cutoff never touch the Master mute truth.
func _make_bus(bus_name: String) -> int:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx >= 0:
		return idx
	AudioServer.add_bus()
	idx = AudioServer.bus_count - 1
	AudioServer.set_bus_name(idx, bus_name)
	AudioServer.set_bus_send(idx, "Master")
	return idx

func _ready() -> void:
	ResourceLoader.load_threaded_request(CHEER_PATH, "", true)
	for i in range(6):
		var bus_idx := _make_bus("SfxPool%d" % i)
		var panner := AudioEffectPanner.new()
		AudioServer.add_bus_effect(bus_idx, panner)
		_panners.append(panner)
		var p := AudioStreamPlayer.new()
		p.bus = "SfxPool%d" % i
		add_child(p)
		_players.append(p)
	var slide_bus := _make_bus("SfxSlide")
	_slide_lp = AudioEffectLowPassFilter.new()
	_slide_lp.cutoff_hz = 900.0
	AudioServer.add_bus_effect(slide_bus, _slide_lp)
	_slide_panner = AudioEffectPanner.new()
	AudioServer.add_bus_effect(slide_bus, _slide_panner)
	_slide_player = AudioStreamPlayer.new()
	_slide_player.bus = "SfxSlide"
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
	# Dec 22: the 1.8 s slide loop was synthesized lazily on the
	# first in-match slide (a main-thread hitch mid-match);
	# prewarm it last, still 1 job/frame.
	_wood_prewarm.append(["slide_loop", 0.0, 0])

var _prewarm_delay := 10.0 # Dec 22: synthesis waits past splash + home settle + first tap window, then 1/frame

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
		if String(job[0]) == "slide_loop":
			if _slide_stream == null:
				_slide_stream = make_slide_stream()
		else:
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
var _ui_slide_stream: AudioStreamWAV = null

func ui_slide() -> void:
	# Dec 22 RAM/CPU audit: this synthesized a fresh stream on
	# every stage-card slide — allocation churn on the exact
	# 2P entry path. Synthesize once, reuse.
	if _ui_slide_stream == null:
		_ui_slide_stream = _slide_sound()
	_play(_ui_slide_stream, -17.0, 0.95 + randf() * 0.1)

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
## Dec 25 (user: coin hit sounds plastic/electronic, wants
## natural wood). The Dec 22 Gemini modes were the problem:
## clean sine partials at 1240/2680/4120 Hz are exactly how
## a plastic disc / synth blip reads — no board body, a
## >4 kHz ringing sine, narrowband noise. Real wooden coins
## on a plywood board: a broadband contact knock, a LOW
## inharmonic body (coin ~680 Hz, striker ~470 Hz, ratios
## deliberately non-integer like real wood), upper modes
## that die in a few ms, and the board answering underneath
## (~190-260 Hz, quiet, very short). Brightness on hard hits
## comes from the contact noise, not from sine partials.
const WOOD_PARAMS := {
	"striker": {"dur": 0.085, "noise": 1.60, "noise_bp": 1900.0, "noise_q": 0.7,
		"body": [185.0, 0.34, 130.0],
		"modes": [[472.0, 0.62, 95.0], [1093.0, 0.34, 130.0],
			[1987.0, 0.16, 230.0]]},
	"piece": {"dur": 0.070, "noise": 1.10, "noise_bp": 2400.0, "noise_q": 0.7,
		"body": [238.0, 0.32, 105.0],
		"modes": [[683.0, 0.60, 82.0], [1517.0, 0.32, 150.0],
			[2671.0, 0.14, 260.0]]},
	"wall": {"dur": 0.095, "noise": 0.85, "noise_bp": 850.0, "noise_q": 0.8,
		"body": [132.0, 0.45, 70.0],
		"modes": [[214.0, 0.60, 52.0], [487.0, 0.36, 95.0],
			[913.0, 0.16, 170.0]]},
}


## Dec 25 evening (user approved sample "sound is fine"): the
## chart-matching synthesis he OK'd replaces the v14.27 knock
## he rejected. Recipe ported exactly from the approved
## sample synth: filtered-noise bands are the BODY (wood
## surface/air, not a tone), short inharmonic wooden modes
## heavily damped (tau 3.5-11 ms, no electronic ring), 3 ms
## broadband contact snap. Single hit decays to -40 dB in
## ~41 ms; energy 650 Hz-7 kHz. Striker = same recipe
## pitched down (bigger disc), cushion pitched down more
## and duller; force changes brightness, never pitch climb.
const CHART_BANDS := [
	[650.0, 1400.0, 0.42, 0.012], [1400.0, 2600.0, 0.90, 0.010],
	[2600.0, 4500.0, 1.00, 0.008], [4500.0, 7000.0, 0.78, 0.006],
	[7000.0, 11000.0, 0.40, 0.0035]]
const CHART_MODES := [
	[430.0, 0.08, 0.010], [670.0, 0.13, 0.009], [890.0, 0.24, 0.011],
	[1510.0, 0.40, 0.009], [2240.0, 0.55, 0.0075], [3190.0, 0.46, 0.006],
	[4410.0, 0.36, 0.0045], [5730.0, 0.24, 0.0035]]
const CHART_KIND := {
	"piece": [1.0, 1.0, 0.14],
	"striker": [0.85, 0.92, 0.15],
	"wall": [0.55, 0.55, 0.16],
}

## RBJ biquad coefficients [b0,b1,b2,a1,a2] (a0 normalised).
## kind: "bp" (constant 0 dB peak), "peak", "lp".
static func biquad_coeffs(kind: String, freq: float, q: float,
		gain_db: float = 0.0) -> Array:
	var w := TAU * freq / float(WOOD_SR)
	var alpha := sin(w) / (2.0 * q)
	var cw := cos(w)
	var b0 := 0.0
	var b1 := 0.0
	var b2 := 0.0
	var a0 := 1.0 + alpha
	var a1 := -2.0 * cw
	var a2 := 1.0 - alpha
	match kind:
		"bp":
			b0 = alpha
			b2 = -alpha
		"peak":
			var amp := pow(10.0, gain_db / 40.0)
			b0 = 1.0 + alpha * amp
			b1 = -2.0 * cw
			b2 = 1.0 - alpha * amp
			a0 = 1.0 + alpha / amp
			a2 = 1.0 - alpha / amp
		"lp":
			b0 = (1.0 - cw) * 0.5
			b1 = 1.0 - cw
			b2 = (1.0 - cw) * 0.5
	return [b0 / a0, b1 / a0, b2 / a0, a1 / a0, a2 / a0]

## Board x (54..666 surface) -> stereo pan, never hard-panned.
static func pan_for_x(x: float) -> float:
	return clampf((x - 360.0) / 306.0, -1.0, 1.0) * 0.7

const PITCH_JITTER := 0.025 # Dec 25: +-2.5% — real coins vary
# slightly; +-7% read as electronic warble (user)

func hit_pitch() -> float:
	return randf_range(1.0 - PITCH_JITTER, 1.0 + PITCH_JITTER)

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
func piece_hit(force: float = 0.5, striker: bool = false,
		pan_x: float = 360.0) -> void:
	var kind := "striker" if striker else "piece"
	var f := clampf(force, 0.03, 1.0)
	if not _should_play(kind, f, Time.get_ticks_msec()):
		return
	_play(_wood_stream(kind, f), hit_volume_db(kind, f),
		hit_pitch(), pan_for_x(pan_x))

func striker_hit(force: float = 0.5, pan_x: float = 360.0) -> void:
	piece_hit(force, true, pan_x)

## Cushion/frame: dull wooden knock, force-scaled (was a fixed
## 320 Hz sine at one volume for every wall touch).
func cushion(force: float = 0.5, pan_x: float = 360.0) -> void:
	var f := clampf(force, 0.03, 1.0)
	if not _should_play("wall", f, Time.get_ticks_msec()):
		return
	_play(_wood_stream("wall", f), hit_volume_db("wall", f),
		hit_pitch(), pan_for_x(pan_x))

## Pocket: rim knock, fabric/net rustle, then the piece lands
## on the stack with damped wooden knocks. No chime, no
## pitch-fall cartoon sink. Striker falls heavier/lower.
func pocket(kind: String = "piece", pan_x: float = 360.0) -> void:
	var key := "pocket_striker" if kind == "striker" else "pocket"
	if not _should_play(key, 0.6, Time.get_ticks_msec()):
		return
	_play(_wood_stream(key, 0.5), hit_volume_db(key, 0.5),
		hit_pitch(), pan_for_x(pan_x))

## Striker launch (name kept for callers): a finger flick tick
## and the striker sliding on the board — NOT a piece clack
## before anything has been hit.
func click(force: float = 0.7, pan_x: float = 360.0) -> void:
	var f := clampf(force, 0.05, 1.0)
	if not _should_play("launch", f, Time.get_ticks_msec()):
		return
	_play(_wood_stream("launch", f), hit_volume_db("launch", f),
		hit_pitch(), pan_for_x(pan_x))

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
	# Approved chart recipe (see CHART_BANDS). Band noise is
	# generated per band through a bandpass biquad centred on
	# the band, normalised roughly like the sample synth.
	var spec: Array = CHART_KIND.get(kind, CHART_KIND["piece"])
	var scale := float(spec[0]) * freq_scale
	var bright := float(spec[1]) * (0.72 + 0.38 * force)
	var frames := int(WOOD_SR * float(spec[2]))
	var out := PackedFloat32Array()
	out.resize(frames)
	var jitter := rng.randf_range(0.97, 1.03)
	var bands: Array = []
	for b in CHART_BANDS:
		var lo := float(b[0]) * scale
		var hi := float(b[1]) * scale
		var centre := sqrt(lo * hi)
		var q := clampf(centre / maxf(hi - lo, 1.0), 0.5, 2.0)
		var amp := float(b[2])
		if lo >= 2600.0 * scale:
			amp *= bright
		bands.append([biquad_coeffs("bp", centre, q), amp,
			float(b[3]), 0.0, 0.0, 0.0, 0.0])
	var modes: Array = []
	for m in CHART_MODES:
		modes.append([float(m[0]) * scale * jitter, float(m[1]),
			float(m[2]), rng.randf_range(0.0, TAU)])
	# Contact transient: highpassed noise, ~3 ms decay.
	var hp := _hp_coeffs(2500.0 * scale)
	var hx1 := 0.0
	var hy1 := 0.0
	var fade := int(WOOD_SR * 0.01)
	for i in range(frames):
		var t := float(i) / WOOD_SR
		var attack := 1.0 - exp(-t / 0.0007)
		var s := 0.0
		var noise := rng.randf_range(-1.0, 1.0)
		for bi in range(bands.size()):
			var bd: Array = bands[bi]
			var c: Array = bd[0]
			var y := float(c[0]) * noise + float(c[1]) * float(bd[3]) \
				+ float(c[2]) * float(bd[4]) - float(c[3]) * float(bd[5]) \
				- float(c[4]) * float(bd[6])
			bd[4] = bd[3]
			bd[3] = noise
			bd[6] = bd[5]
			bd[5] = y
			bands[bi] = bd
			s += float(bd[1]) * y * 2.2 * exp(-t / float(bd[2])) * attack
		var mattack := 1.0 - exp(-t / 0.0005)
		for m in modes:
			s += float(m[1]) * sin(TAU * float(m[0]) * t + float(m[3])) \
				* exp(-t / float(m[2])) * mattack
		var hy := float(hp[0]) * (noise - hx1) - float(hp[1]) * hy1
		hx1 = noise
		hy1 = hy
		s += 0.75 * bright * hy * exp(-t / 0.0028)
		if i >= frames - fade:
			s *= float(frames - i) / float(fade)
		out[i] = s
	return out

## First-order highpass [b, a1] for the contact snap.
static func _hp_coeffs(freq: float) -> Array:
	var rc := 1.0 / (TAU * freq)
	var dt := 1.0 / float(WOOD_SR)
	var a := rc / (rc + dt)
	return [a, -(1.0 - a)]

func _mix_into(buf: PackedFloat32Array, src: PackedFloat32Array,
		at_sec: float, gain: float) -> void:
	var start := int(at_sec * WOOD_SR)
	for i in range(src.size()):
		var idx := start + i
		if idx >= buf.size():
			break
		buf[idx] += src[i] * gain

func _pocket_samples(striker: bool, rng: RandomNumberGenerator) -> PackedFloat32Array:
	# Gemini: 160 ms double knock — rim knock as it tips over
	# the edge, landing knock on the stack ~75 ms later, soft
	# net rustle between. No chime, no cartoon sink.
	var buf := PackedFloat32Array()
	buf.resize(int(WOOD_SR * 0.160))
	var disc := "striker" if striker else "piece"
	var scale := 0.85 if striker else 1.0
	_mix_into(buf, _knock_samples(disc, 0.45, rng, scale), 0.0, 0.55)
	_mix_into(buf, _knock_samples(disc, 0.65, rng, scale * 0.92), 0.075, 0.95)
	var lp := 0.0
	for i in range(buf.size()):
		var t := float(i) / WOOD_SR
		lp += 0.06 * (rng.randf_range(-1.0, 1.0) - lp)
		if t > 0.02 and t < 0.11:
			buf[i] += lp * 0.35 * sin(PI * (t - 0.02) / 0.09)
	return buf

func _launch_samples(force: float, rng: RandomNumberGenerator) -> PackedFloat32Array:
	# Finger flick tick on the striker edge, quiet. The travel
	# scrape is the speed-driven slide loop now (Dec 22 Gemini),
	# so no baked slide tail here — the two would double up.
	var buf := PackedFloat32Array()
	buf.resize(int(WOOD_SR * 0.09))
	_mix_into(buf, _knock_samples("striker", 0.2 + 0.3 * force, rng), 0.0, 0.30)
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
const SLIDE_MIN_SPEED := 15.0 # board px/s, Gemini mute below this
const SLIDE_MAX_SPEED := 1400.0 # full-power shot speed = top of range

static func slide_should_play(speed: float) -> bool:
	return speed >= SLIDE_MIN_SPEED

static func slide_t(speed: float) -> float:
	return clampf((speed - SLIDE_MIN_SPEED)
		/ (SLIDE_MAX_SPEED - SLIDE_MIN_SPEED), 0.0, 1.0)

## Dec 26 (user): after the hit, the travelling disc's
## "so" slide sound was too loud. Cut hard: -50..-22 dB
## (12 dB below the old -10 dB peak = quarter amplitude),
## placement-speed slides under -40 dB, and the pitch /
## lowpass tops lowered so fast pieces stay a dull wooden
## rub, never a bright hiss. Same loop drives striker
## placement slide, so that quiets too. Hit sounds
## (approved chart knock) untouched.
static func slide_volume_db(speed: float) -> float:
	return -50.0 + 28.0 * pow(slide_t(speed), 1.5)

static func slide_pitch(speed: float) -> float:
	return 0.72 + 0.38 * slide_t(speed)

static func slide_lp_hz(speed: float) -> float:
	return 900.0 + 2100.0 * slide_t(speed)

## Feed the striker's current slide speed (board px/s) while
## placing. Starts the wooden rub when it moves, tracks its
## volume/pitch, and stops it as soon as movement stops.
func striker_slide_update(speed: float, pan_x: float = 360.0) -> void:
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
	if _slide_lp != null:
		_slide_lp.cutoff_hz = slide_lp_hz(speed)
	if _slide_panner != null:
		_slide_panner.pan = pan_for_x(pan_x)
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
	# Gemini chain, baked into the loop: white noise ->
	# bandpass 2100 Hz Q0.9 -> peaking 850 Hz (+4 dB) ->
	# lowpass 5200 Hz, 1.8 s, ends crossfaded for a clean
	# loop. A slow stick-slip grain envelope keeps it wooden,
	# never a steady hiss. The dynamic 900..5200 Hz lowpass
	# runs live on the slide bus (slide_lp_hz).
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261222
	var frames := int(WOOD_SR * 1.8)
	var buf := PackedFloat32Array()
	buf.resize(frames)
	var chain := [biquad_coeffs("bp", 2100.0, 0.9),
		biquad_coeffs("peak", 850.0, 1.0, 4.0),
		biquad_coeffs("lp", 5200.0, 0.707)]
	var xs := [0.0, 0.0, 0.0]
	var x2s := [0.0, 0.0, 0.0]
	var ys := [0.0, 0.0, 0.0]
	var y2s := [0.0, 0.0, 0.0]
	var grain_env := 0.8
	# Warm the filters up first so the loop head is settled.
	for warm in range(int(WOOD_SR * 0.25)):
		var wn: float = rng.randf_range(-1.0, 1.0)
		for f in range(3):
			var c: Array = chain[f]
			var wy: float = float(c[0]) * wn + float(c[1]) * xs[f] \
				+ float(c[2]) * x2s[f] - float(c[3]) * ys[f] \
				- float(c[4]) * y2s[f]
			x2s[f] = xs[f]
			xs[f] = wn
			y2s[f] = ys[f]
			ys[f] = wy
			wn = wy
	for i in range(frames):
		var t := float(i) / WOOD_SR
		var v: float = rng.randf_range(-1.0, 1.0)
		for f in range(3):
			var c: Array = chain[f]
			var y: float = float(c[0]) * v + float(c[1]) * xs[f] \
				+ float(c[2]) * x2s[f] - float(c[3]) * ys[f] \
				- float(c[4]) * y2s[f]
			x2s[f] = xs[f]
			xs[f] = v
			y2s[f] = ys[f]
			ys[f] = y
			v = y
		grain_env += 0.0012 * (rng.randf_range(0.45, 1.15) - grain_env)
		var wobble := 0.88 + 0.12 * sin(TAU * 2.3 * t) * sin(TAU * 0.9 * t + 1.3)
		buf[i] = v * 2.4 * grain_env * wobble
	# Crossfade the last 0.2 s into the head: clean loop.
	var fade := int(WOOD_SR * 0.2)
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

func _play(stream: AudioStream, volume_db: float = 0.0,
		pitch: float = 1.0, pan: float = 0.0) -> void:
	if not _enabled:
		return
	var chosen := -1
	for i in range(_players.size()):
		if not _players[i].playing:
			chosen = i
			break
	if chosen < 0:
		# Pool full (break cascade): steal the longest-playing
		# voice, never always player 0.
		var longest := -1.0
		for i in range(_players.size()):
			var pos: float = _players[i].get_playback_position()
			if pos > longest:
				longest = pos
				chosen = i
	if chosen < _panners.size() and _panners[chosen] != null:
		_panners[chosen].pan = clampf(pan, -1.0, 1.0)
	_players[chosen].stream = stream
	_players[chosen].volume_db = volume_db
	_players[chosen].pitch_scale = pitch
	_players[chosen].play()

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
