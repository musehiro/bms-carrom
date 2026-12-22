extends Node
## Dec 22 v14.24 Gemini 1GB RAM/power verify: tier thresholds
## (1 GB -> minimal), particle scaling, project settings
## (physics 60/max steps 4/MSAA 0/no S3TC), solver fixed-step
## determinism unchanged at 60 ticks, Quality autoload present.
## Entry paths (home/shop/profile/2P search/freestyle/match)
## run via --shot modes in the same session.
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
	var gb := 1024 * 1024 * 1024
	_check("1GB tier minimal", QualityManager.tier_for_ram(gb) == "minimal")
	_check("2GB tier minimal", QualityManager.tier_for_ram(2 * gb) == "minimal")
	_check("3GB tier low", QualityManager.tier_for_ram(3 * gb) == "low")
	_check("8GB tier full", QualityManager.tier_for_ram(8 * gb) == "full")
	_check("unknown tier full", QualityManager.tier_for_ram(0) == "full")
	var saved := QualityManager.tier
	QualityManager.tier = "minimal"
	_check("minimal particles 110->39", QualityManager.particle_amount(110) == 39,
		str(QualityManager.particle_amount(110)))
	_check("minimal particles floor 4", QualityManager.particle_amount(6) == 4)
	QualityManager.tier = "low"
	_check("low particles 110->66", QualityManager.particle_amount(110) == 66)
	QualityManager.tier = "full"
	_check("full particles untouched", QualityManager.particle_amount(110) == 110)
	QualityManager.tier = saved
	_check("physics ticks 60", int(ProjectSettings.get_setting(
		"physics/common/physics_ticks_per_second", 0)) == 60)
	_check("max physics steps 4", int(ProjectSettings.get_setting(
		"physics/common/max_physics_steps_per_frame", 0)) == 4)
	_check("msaa_2d 0", int(ProjectSettings.get_setting(
		"rendering/anti_aliasing/quality/msaa_2d", -1)) == 0)
	_check("s3tc off", bool(ProjectSettings.get_setting(
		"rendering/textures/vram_compression/import_s3tc_bptc", true)) == false)
	_check("etc2 on", bool(ProjectSettings.get_setting(
		"rendering/textures/vram_compression/import_etc2_astc", false)) == true)
	_check("gl_compatibility", String(ProjectSettings.get_setting(
		"rendering/renderer/rendering_method.mobile", "")) == "gl_compatibility")
	_check("Quality autoload live", get_node_or_null("/root/Quality") != null)
	_check("viewport MSAA disabled",
		get_viewport().msaa_2d == Viewport.MSAA_DISABLED)
	# Solver: fixed 1/120 steps, same result regardless of tick
	# rate — two identical runs must match exactly.
	var a := _run_solver()
	var b := _run_solver()
	_check("solver deterministic", a == b, "%s vs %s" % [a, b])
	_check("solver moved pieces", a != Vector2.ZERO, str(a))
	print("MEM static=%.1fMB tex=%.1fMB nodes=%d tier=%s" % [
		Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0,
		int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		QualityManager.tier])
	print("RESULT %d/%d" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)

func _run_solver() -> Vector2:
	var pieces: Array = []
	for i in range(9):
		pieces.append(CarromPhysics.make_piece(
			"white" if i % 2 == 0 else "black",
			Vector2(360 + (i % 3 - 1) * 40, 640 + (i / 3 - 1) * 40)))
	var striker := CarromPhysics.make_piece("striker", Vector2(360, 900))
	striker["vel"] = Vector2(0, -1100)
	pieces.append(striker)
	var events: Array = []
	for step in range(240):
		CarromPhysics.step(pieces, CarromPhysics.FIXED_DT, events)
	var total := Vector2.ZERO
	for p in pieces:
		total += p["pos"]
	return total
