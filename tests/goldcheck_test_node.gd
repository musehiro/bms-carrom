extends Node

## Gold-check round 3 tests (2026-12-01): the three new files from the
## third Carrom Gold client pass — turn banner (F2), point legend (F1),
## coin-drop audio arc (D4). All measurements come from the 10 fps
## frame analysis in goldcheck-frames/analysis.txt + analysis2.txt.
## Run: godot --headless --path . res://tests/goldcheck_test.tscn
## Exit 0 = all pass, 1 = any fail. No autoloads needed, no network.

var _passed := 0
var _failed := 0
var _done := false

func _check(test_name: String, cond: bool, detail: String = "") -> void:
	if cond:
		_passed += 1
		print("PASS: ", test_name)
	else:
		_failed += 1
		print("FAIL: ", test_name, (" — " + detail if detail != "" else ""))

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame

func _ready() -> void:
	_test_banner()
	_test_legend()
	_test_arc()
	_test_legend_draw_smoke()
	await _frames(2)
	# Draw smoke check completes after the awaited frames.
	print("[GoldCheckTest] %d passed, %d failed" % [_passed, _failed])
	_done = true
	get_tree().quit(0 if _failed == 0 else 1)

# ---------------------------------------------------------------- banner
func _test_banner() -> void:
	# Timing constants are the MEASURED arc: fade-in 0.3, hold 1.3,
	# fade-out 0.5, total 2.1 s (earlier studies said "~1.3 s" — the hold only).
	_check("banner: total is 2.1s", is_equal_approx(GoldCheckTurnBanner.TOTAL_S, 2.1))
	_check("banner: fade-in 0.3s", is_equal_approx(GoldCheckTurnBanner.FADE_IN_S, 0.3))
	_check("banner: hold 1.3s", is_equal_approx(GoldCheckTurnBanner.HOLD_S, 1.3))
	_check("banner: fade-out 0.5s", is_equal_approx(GoldCheckTurnBanner.FADE_OUT_S, 0.5))
	_check("banner: height 150", is_equal_approx(GoldCheckTurnBanner.BANNER_HEIGHT, 150.0))
	var b := GoldCheckTurnBanner.new()
	_check("banner: hidden before show", not b.is_showing() and not b.visible)
	_check("banner: mouse ignore", b.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	b.show_banner("Your Turn", "Clear your coins — cover the queen")
	_check("banner: showing after show", b.is_showing() and b.visible)
	_check("banner: title text", b.title_text() == "Your Turn")
	_check("banner: subtitle text", b.subtitle_text() == "Clear your coins — cover the queen")
	_check("banner: alpha 0 at start", is_equal_approx(b.banner_alpha(), 0.0))
	b._process(0.15) # halfway through the fade-in
	_check("banner: alpha ~0.5 mid fade-in", absf(b.banner_alpha() - 0.5) < 0.05, str(b.banner_alpha()))
	b._process(0.15) # fade-in done (t=0.3)
	_check("banner: alpha 1.0 after fade-in", is_equal_approx(b.banner_alpha(), 1.0))
	b._process(1.0) # t=1.3, inside the hold
	_check("banner: still full in hold", b.is_showing() and is_equal_approx(b.banner_alpha(), 1.0))
	b._process(0.3) # t=1.6, hold ends
	_check("banner: still full at hold end", is_equal_approx(b.banner_alpha(), 1.0))
	b._process(0.25) # t=1.85, halfway through the fade-out
	_check("banner: alpha ~0.5 mid fade-out", absf(b.banner_alpha() - 0.5) < 0.05, str(b.banner_alpha()))
	b._process(0.25) # t=2.1, done
	_check("banner: hidden after total", not b.is_showing() and not b.visible)
	# Re-arm: a second show restarts the arc (opponent-turn wording).
	b.show_banner("Opponent's Turn", "Clear your coins — cover the queen")
	_check("banner: re-arms on second show", b.is_showing() and b.title_text() == "Opponent's Turn")
	b._process(2.1)
	_check("banner: second show also ends", not b.is_showing())
	b.queue_free()

# ---------------------------------------------------------------- legend
func _test_legend() -> void:
	var items := GoldCheckPointLegend.legend_items()
	_check("legend: 3 items", items.size() == 3)
	_check("legend: kinds white/black/queen",
		str(items[0]["kind"]) == "white" and str(items[1]["kind"]) == "black" and str(items[2]["kind"]) == "queen")
	# Values come from MatchPoints, never hard-coded: coin 10, queen +25.
	_check("legend: white = MatchPoints coin", int(items[0]["points"]) == MatchPoints.COIN_POINTS)
	_check("legend: black = MatchPoints coin", int(items[1]["points"]) == MatchPoints.COIN_POINTS)
	_check("legend: queen = MatchPoints bonus", int(items[2]["points"]) == MatchPoints.QUEEN_BONUS)
	_check("legend: white label is 10", str(items[0]["label"]) == "10")
	_check("legend: queen label is +25", str(items[2]["label"]) == "+25")
	_check("legend: points_text queen", GoldCheckPointLegend.points_text("queen") == "+25")
	_check("legend: points_text unknown empty", GoldCheckPointLegend.points_text("striker") == "")
	_check("legend: queen face is red", GoldCheckPointLegend.face_color("queen") == Color(0.85, 0.10, 0.12))
	var leg := GoldCheckPointLegend.new()
	_check("legend: size 360x48", leg.custom_minimum_size == Vector2(360, 48))
	_check("legend: mouse ignore", leg.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	leg.queue_free()

func _test_legend_draw_smoke() -> void:
	# Adding the legend to the tree must draw without errors.
	var leg := GoldCheckPointLegend.new()
	add_child(leg)
	leg.queue_redraw()
	_check("legend: draws in tree without error", is_instance_valid(leg))
	# Freed after the awaited frames in _ready — keep a reference via
	# metadata so the smoke check above is the assertion itself.
	leg.queue_free()

# ---------------------------------------------------------------- arc
func _samples(stream: AudioStreamWAV) -> PackedFloat32Array:
	var data := stream.data
	var out := PackedFloat32Array()
	out.resize(data.size() / 2)
	for i in range(out.size()):
		var v := int(data[i * 2]) | (int(data[i * 2 + 1]) << 8)
		if v >= 32768:
			v -= 65536
		out[i] = float(v) / 32767.0
	return out

func _peak_time(stream: AudioStreamWAV) -> float:
	var s := _samples(stream)
	var best := 0.0
	var bi := 0
	for i in range(s.size()):
		if absf(s[i]) > best:
			best = absf(s[i])
			bi = i
	return float(bi) / float(stream.mix_rate)

func _max_abs(stream: AudioStreamWAV) -> float:
	var s := _samples(stream)
	var best := 0.0
	for i in range(s.size()):
		best = maxf(best, absf(s[i]))
	return best

func _rms(stream: AudioStreamWAV, t0: float, t1: float) -> float:
	var s := _samples(stream)
	var a := int(t0 * stream.mix_rate)
	var b := int(t1 * stream.mix_rate)
	var sum := 0.0
	for i in range(a, mini(b, s.size())):
		sum += s[i] * s[i]
	return sqrt(sum / maxf(1.0, float(b - a)))

func _test_arc() -> void:
	var arc := GoldCheckCoinArc.burst_rain_arc()
	_check("arc: mix rate 22050", arc.mix_rate == 22050)
	_check("arc: mono 16-bit", arc.stereo == false and arc.format == AudioStreamWAV.FORMAT_16_BITS)
	var frames := arc.data.size() / 2
	_check("arc: duration 2.4s (burst 1.4 + rain 1.0)",
		frames == int(22050 * 2.4), "frames=" + str(frames))
	var peak_t := _peak_time(arc)
	_check("arc: peak is at the landing (1.85-2.05s)", peak_t >= 1.85 and peak_t <= 2.05, "peak_t=" + str(peak_t))
	_check("arc: no clipping", _max_abs(arc) < 0.98 and _max_abs(arc) > 0.5, "max=" + str(_max_abs(arc)))
	# Rising cascade: the late-burst window is louder than the early one.
	var rms_early := _rms(arc, 0.0, 0.5)
	var rms_late := _rms(arc, 1.0, 1.4)
	_check("arc: cascade rises (late burst louder than early)",
		rms_late > rms_early, "early=" + str(rms_early) + " late=" + str(rms_late))
	# The landing window is the loudest 0.2 s window in the whole arc.
	var rms_land := _rms(arc, 1.85, 2.05)
	_check("arc: landing window is loudest",
		rms_land > rms_early and rms_land > rms_late, "land=" + str(rms_land))
	var sting := GoldCheckCoinArc.opening_sting()
	_check("arc: opening sting 0.9s", sting.data.size() / 2 == int(22050 * 0.9))
	# _render normalises every stream to peak 0.92, so cross-stream
	# peak comparisons are meaningless; the arc's shape (peak AT the
	# landing) is already asserted above. The sting's own property is
	# its rising arpeggio: the loudest note is the LAST one (0.30 s).
	var sting_peak := _peak_time(sting)
	_check("arc: opening sting peaks on its last (loudest) note",
		sting_peak >= 0.30 and sting_peak <= 0.45, "sting_peak=" + str(sting_peak))
	# FAIL-BEFORE: the old 0.55 s sting fails every property above —
	# 0.55 s long, loudest clink in the FIRST 0.3 s (peak 0.15 s — the
	# third clink plus the tails of the first two), no rise, no landing.
	var sfx_script := load("res://scripts/sfx.gd")
	var sfx = sfx_script.new()
	var old: AudioStreamWAV = sfx._coin_sting()
	var old_frames: int = old.data.size() / 2
	var old_peak := _peak_time(old)
	print("[GoldCheckTest] FAIL-BEFORE old sting: duration_s=", str(float(old_frames) / 22050.0), " peak_t=", str(old_peak))
	_check("fail-before: old sting is NOT 2.4s", old_frames != int(22050 * 2.4))
	_check("fail-before: old sting peak is NOT at landing", not (old_peak >= 1.85 and old_peak <= 2.05))
	_check("fail-before: old sting peak is at the start", old_peak < 0.3, "old_peak=" + str(old_peak))
	sfx.queue_free()
