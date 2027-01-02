extends Node
## Jan 1 evening user spec: after intro, home loads behind a
## 0-100 counting loading window; taps blocked until 100; at
## 100 a highlighted button appears; ONLY tapping it removes
## the window (never auto); expired session then shows login
## on top. godot --headless --path . res://tests/jan01_launch_gate_verify.tscn
var _pass := 0
var _fail := 0

func _check(nm: String, ok: bool, detail: String = "") -> void:
	if ok:
		_pass += 1
		print("PASS: ", nm)
	else:
		_fail += 1
		print("FAIL: ", nm, " ", detail)

func _drive(m, seconds: float) -> void:
	var steps := int(seconds / 0.05)
	for i in range(steps):
		m._update_launch_gate(0.05)

func _ready() -> void:
	var MainScript = load("res://scripts/main.gd")
	# --- counting, blocking, no auto-dismiss, tap dismisses ---
	var m = MainScript.new()
	var home := Control.new()
	home.name = "FakeHome"
	var two_p := Button.new()
	two_p.text = "2 PLAYERS"
	home.add_child(two_p)
	m.add_child(home)
	m._home = home
	m._show_launch_gate()
	_check("gate shown over home", m._launch_gate != null
		and m._launch_gate.get_index() > home.get_index())
	_check("gate blocks taps (STOP, top z)",
		m._launch_gate.mouse_filter == Control.MOUSE_FILTER_STOP
		and m._launch_gate.z_index == 90)
	_check("count starts at 0", m._gate_shown == 0.0 and m._gate_pct.text == "0%")
	_check("button hidden before 100", not m._gate_button.visible)
	# Fast tap during loading: dismiss attempt + gate still up,
	# so a 2 PLAYERS tap lands on the gate, never the button.
	m._dismiss_launch_gate()
	_check("fast-tap during loading does nothing", m._launch_gate != null)
	_drive(m, 1.0)
	_check("count climbs, no jump to 100", m._gate_shown > 30.0 and m._gate_shown < 60.0,
		str(m._gate_shown))
	_check("pct label counts", m._gate_pct.text == "%d%%" % int(m._gate_shown), m._gate_pct.text)
	# Identity still settling: count must not reach 100.
	_drive(m, 10.0)
	_check("unsettled count holds below 100", m._gate_shown < 100.0, str(m._gate_shown))
	_check("button still hidden unsettled", not m._gate_button.visible)
	# Identity settles -> reaches exactly 100, button appears.
	m._gate_settle_home()
	_drive(m, 3.0)
	_check("count reaches 100", m._gate_shown == 100.0 and m._gate_pct.text == "100%")
	_check("highlighted button appears at 100", m._gate_button.visible)
	# No auto-dismiss: time passes, window stays.
	_drive(m, 5.0)
	_check("no auto-dismiss at 100", m._launch_gate != null and is_instance_valid(m._launch_gate))
	m._gate_button.pressed.emit()
	_check("button tap dismisses to home", m._launch_gate == null and m._entry == null)
	m.free()
	# --- expired session: button, then login ON TOP ---
	var m2 = MainScript.new()
	var home2 := Control.new()
	m2.add_child(home2)
	m2._home = home2
	m2._show_launch_gate()
	m2._gate_settle_entry("Your sign-in expired — sign in again to restore your coins and level.")
	_drive(m2, 4.0)
	_check("expired: reaches 100 with button", m2._gate_shown == 100.0 and m2._gate_button.visible)
	_check("expired: login not shown before tap", m2._entry == null)
	_drive(m2, 3.0)
	_check("expired: no auto-dismiss", m2._launch_gate != null and m2._entry == null)
	m2._gate_button.pressed.emit()
	_check("expired: login mounts after tap", m2._entry != null)
	_check("expired: login on top (last child, z80)",
		m2._entry != null and m2._entry.get_index() == m2.get_child_count() - 1
		and m2._entry.z_index == 80)
	_check("expired: gate gone", m2._launch_gate == null)
	m2.free()
	# --- identity failure/timeout still reaches 100 ---
	var m3 = MainScript.new()
	m3.add_child(Control.new())
	m3._show_launch_gate()
	m3._gate_backstop()
	_drive(m3, 4.0)
	_check("backstop: reaches 100, button shown, never trapped",
		m3._gate_shown == 100.0 and m3._gate_button.visible)
	m3._gate_button.pressed.emit()
	_check("backstop: tap dismisses", m3._launch_gate == null)
	m3.free()
	print("RESULT %d/%d" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
