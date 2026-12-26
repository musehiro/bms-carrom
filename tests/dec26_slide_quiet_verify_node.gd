extends Node
## Dec 26 (user): after the hit, the travelling disc's "so"
## slide sound was too loud — reduce it. Same loop drives the
## striker placement slide, so both must be much quieter and
## duller; approved wooden hit sounds untouched.
## Run: godot --headless --path . res://tests/dec26_slide_quiet_verify.tscn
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
	# Old peak was -10 dB at full shot speed; new peak -22 dB
	# (12 dB cut = quarter amplitude) at every speed quieter.
	_check("slide peak cut to -22dB",
		absf(Sfx.slide_volume_db(1400.0) + 22.0) < 0.1,
		"got %.1f" % Sfx.slide_volume_db(1400.0))
	_check("travelling speeds much quieter",
		Sfx.slide_volume_db(700.0) <= -38.0
		and Sfx.slide_volume_db(1000.0) <= -30.0
		and Sfx.slide_volume_db(300.0) <= -45.0,
		"300=%.1f 700=%.1f 1000=%.1f" % [
			Sfx.slide_volume_db(300.0),
			Sfx.slide_volume_db(700.0),
			Sfx.slide_volume_db(1000.0)])
	_check("striker placement slide quiet",
		Sfx.slide_volume_db(200.0) <= -46.0
		and Sfx.slide_volume_db(80.0) <= -48.0)
	_check("volume still follows speed, silent at rest",
		not Sfx.slide_should_play(0.0)
		and Sfx.slide_volume_db(80.0) < Sfx.slide_volume_db(700.0)
		and Sfx.slide_volume_db(700.0) < Sfx.slide_volume_db(1400.0))
	_check("no bright hiss: pitch/LP tops lowered",
		Sfx.slide_pitch(1400.0) <= 1.11
		and Sfx.slide_lp_hz(1400.0) <= 3050.0)
	# Player actually receives the quiet level while moving.
	Sfx.striker_slide_update(1400.0, 360.0)
	_check("slide player plays at quiet level",
		Sfx.is_striker_sliding()
		and Sfx._slide_player.volume_db <= -21.5,
		"vol=%.1f" % Sfx._slide_player.volume_db)
	Sfx.striker_slide_update(0.0)
	_check("slide stops at rest", not Sfx.is_striker_sliding())
	# Approved wooden hits unchanged: still force-scaled.
	_check("wooden hit volume still scales",
		Sfx.hit_volume_db("piece", 0.1) < Sfx.hit_volume_db("piece", 1.0))
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(1 if _fail > 0 else 0)
