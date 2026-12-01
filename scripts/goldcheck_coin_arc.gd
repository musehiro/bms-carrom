class_name GoldCheckCoinArc
extends RefCounted

## Coin-drop audio ARC (Carrom Gold look-study, rounds 2 + 3).
##
## Their recording's per-second levels (look-study-round2.md §1.5):
##   opening sting at 1 s (max -2.1 dB), quiet bed while searching,
##   burst -> crescendo peaking at the RAIN LANDING at 11 s
##   (mean -13.8 dB, max -0.2 dB — the loudest second in the clip),
##   board-cut event at 12 s, then silence on the idle board.
## Our old Sfx._coin_sting() is a flat 0.55 s, 4-clink sting played once
## at pile formation — too short, too flat, and its loudest clink is
## the FIRST one, the opposite of their arc.
##
## This class synthesises the arc with our own procedural tones (same
## technique as sfx.gd — sine + 2nd harmonic, exponential decay, no
## audio file, nothing copied):
##   opening_sting()  — ~0.9 s bright rising arpeggio, played when the
##                       VS search starts.
##   burst_rain_arc() — 2.4 s = burst 1.4 s + rain 1.0 s: a rising
##                       cascade of clinks, with the LOUDEST accent
##                       exactly on the pile landing (~1.9 s), then a
##                       short decay tail. Played at burst start; it
##                       replaces the pile-time coin_drop() sting.
## Pure static synthesis — no node, no autoload, no playback here;
## sfx.gd wraps these (see goldcheck-patches.md P2).

const SAMPLE_RATE := 22050
const OPENING_S := 0.9
const ARC_S := 2.4
const LANDING_T := 1.9 # loudest accent: the pile landing (burst 1.4 + rain 0.5 into the fall)

## One note: [start_s, freq_hz, amp, decay]. Rendered as sine +
## 2nd harmonic with exponential decay, summed, then normalised so
## the peak is 0.92 (never clips, shape preserved).
static func _render(notes: Array, duration: float) -> AudioStreamWAV:
	var frames := int(SAMPLE_RATE * duration)
	var samples := PackedFloat32Array()
	samples.resize(frames)
	for note in notes:
		var t0: float = float(note[0])
		var freq: float = float(note[1])
		var amp: float = float(note[2])
		var decay: float = float(note[3])
		var start := int(t0 * SAMPLE_RATE)
		for i in range(start, frames):
			var dt := float(i) / SAMPLE_RATE - t0
			var s := sin(TAU * freq * dt) * exp(-dt * decay) * amp
			s += sin(TAU * freq * 2.0 * dt) * exp(-dt * decay * 1.5) * amp * 0.3
			samples[i] += s
	var peak := 0.0
	for i in range(frames):
		peak = maxf(peak, absf(samples[i]))
	var gain := 1.0
	if peak > 0.92:
		gain = 0.92 / peak
	var data := PackedByteArray()
	data.resize(frames * 2)
	for i in range(frames):
		var v := int(clampf(samples[i] * gain, -1.0, 1.0) * 32767.0)
		data[i * 2] = v & 0xFF
		data[i * 2 + 1] = (v >> 8) & 0xFF
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.stereo = false
	stream.data = data
	return stream

## Bright rising arpeggio: E6 -> A6 -> C#7, staggered 0.15 s.
static func opening_sting() -> AudioStreamWAV:
	return _render([
		[0.00, 1319.0, 0.55, 7.0],
		[0.15, 1760.0, 0.60, 7.0],
		[0.30, 2093.0, 0.65, 6.0],
	], OPENING_S)

## Burst cascade (0–1.4 s, clinks rising in amplitude) + landing accent
## (1.9 s, low thump + bright chord — the loudest moment) + tail.
static func burst_rain_arc() -> AudioStreamWAV:
	var freqs := [2093.0, 2637.0, 1760.0, 3136.0, 2349.0, 2950.0, 2093.0, 2637.0, 3136.0]
	var notes: Array = []
	for i in range(freqs.size()):
		var t0 := float(i) * 0.16
		var amp := 0.28 + 0.03 * float(i) # 0.28 -> 0.52, rising cascade
		notes.append([t0, float(freqs[i]), amp, 26.0])
	# Landing accent: the loudest moment, at the pile landing.
	notes.append([LANDING_T, 440.0, 0.40, 5.0])
	notes.append([LANDING_T, 3136.0, 0.50, 18.0])
	notes.append([LANDING_T, 2637.0, 0.40, 18.0])
	# Soft tail clinks as the pile settles.
	notes.append([2.05, 2093.0, 0.30, 20.0])
	notes.append([2.20, 1760.0, 0.20, 20.0])
	return _render(notes, ARC_S)
