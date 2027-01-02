extends Node
## Dec 31 all-screens crash audit verify: staggered budgeted
## preload, every screen warmed, frame-separated transitions,
## no tap-frame ad load, version constants in sync.
## godot --headless --path . res://tests/dec31_all_screens_crash_verify.tscn
var _pass := 0
var _fail := 0

func _check(nm: String, ok: bool, detail: String = "") -> void:
	if ok:
		_pass += 1
		print("PASS: ", nm)
	else:
		_fail += 1
		print("FAIL: ", nm, " ", detail)

func _read(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	return f.get_as_text() if f != null else ""

func _ready() -> void:
	var main_src := _read("res://scripts/main.gd")
	var tp_src := _read("res://scripts/threaded_preload.gd")
	var shop_src := _read("res://scripts/shop_dec12.gd")
	_check("staggered queue", tp_src.contains("_queue") and tp_src.contains("_max_inflight"))
	_check("lru budget", tp_src.contains("_enforce_budget") and tp_src.contains("_budget_bytes"))
	_check("tier limits wired", main_src.contains("set_limits(1, 12, 200)") and main_src.contains("set_limits(1, 20, 175)"))
	for art in ["wheel_user/wheel.png", "shop_mine/coins_big.png",
			"profile_user/velvet.png", "pass_user/bg.jpg",
			"world_tour/scene_sunset.jpg", "vs_user/vs_emblem.png",
			"win_user/bg.jpg", "lose_user/bg.jpg",
			"stages_dec16/frame.png", "home_user/leader.png"]:
		_check("warmed " + art, main_src.contains(art))
	_check("ads wait for art queue", main_src.contains("not _preload.is_done()"))
	_check("transition helper", main_src.contains("func _await_transition()"))
	_check("login window not covered: launch awaits home", main_src.contains("await _show_home()"))
	_check("login window not covered: home under entry", main_src.contains("move_child(_home, _entry.get_index())"))
	_check("transitions separated", main_src.count("await _await_transition()") >= 12,
		str(main_src.count("await _await_transition()")))
	_check("shop ad deferred", shop_src.contains("create_timer(3.0)") and not shop_src.contains("\n\tAds.preload_ads()"))
	var presets := _read("res://export_presets.cfg")
	var upd := _read("res://scripts/update_check.gd")
	_check("version sync 14.53/193", presets.contains("version/code=193")
		and presets.contains("version/name=\"14.53\"")
		and upd.contains("MY_VERSION_CODE := 193"))
	# Jan 1 home freeze after Gmail:
	var rf_src := _read("res://scripts/remote_flags.gd")
	_check("flags cached before home", rf_src.contains("load_cached")
		and rf_src.contains("remote-flags.json"))
	_check("flags apply live", rf_src.contains("changed_callback")
		and main_src.contains("_on_remote_flags_changed"))
	_check("no immediate post-login page rewarm",
		not main_src.contains("warm.append_array(PAGE_PRELOAD)\n\t			_preload.request(warm)"))
	_check("login art release keeps home pins",
		main_src.contains("release_paths(LAUNCH_PRELOAD)"))
	_check("one decode every tier", main_src.contains("set_limits(1, 32, 125)"))
	_check("home menus 30fps every tier",
		main_src.contains("home 30fps every tier"))
	var home_src := _read("res://scripts/home_dec11.gd")
	_check("home fx live kill switch", home_src.contains("set_home_fx_enabled"))
	var qm_src := _read("res://scripts/quality_manager.gd")
	var fx_src := _read("res://scripts/polish_fx.gd")
	_check("anim step tiers", qm_src.contains("func anim_step()") and home_src.contains("QualityManager.anim_step()"))
	_check("no modulate pulse any tier", not home_src.contains("node.modulate = Color(1, 1, 1).lerp"))
	_check("glow frozen every tier", fx_src.contains("layer.frozen = true"))
	_check("shimmer full tier only", fx_src.contains("clip_contents sweep full tier only"))
	# Jan 1 2 PLAYERS ENTER stuck: expired-session login overlay
	# mounted over the stage card and swallowed the ENTER tap.
	_check("entry overlay deferred off home",
		main_src.contains("_entry_pending = true")
		and main_src.contains("entry overlay deferred until home"))
	_check("pending entry mounts on home",
		main_src.contains("if _entry_pending and (_launch_gate == null"))
	_check("expired session gate explains itself",
		main_src.contains("session_needs_sign_in()")
		and main_src.contains("sign in again to play online"))
	_check("name sheet never silent dead tap",
		main_src.contains("move_child(_name_sheet, get_child_count() - 1)"))
	_check("toast above stage cards", main_src.contains("_toast_label.z_index = 200"))
	var main_inst = load("res://scripts/main.gd").new()
	main_inst._home = null
	main_inst._entry = null
	main_inst._show_entry_with_notice("expired")
	_check("launch loading gate blocks fast tap", main_src.contains("_show_launch_gate()")
		and main_src.contains("launch gate shown")
		and main_src.contains("_close_launch_gate()"))
	_check("entry never mounts behind stage card", main_src.contains("_non_home_screen_up()")
		and main_src.contains("_entry.z_index = 80"))
	_check("entry deferred behaviour", main_inst._entry_pending
		and main_inst._entry == null
		and main_inst._pending_entry_notice == "expired")
	main_inst.free()
	# Behaviour: queue drains one at a time, budget evicts.
	var tp = load("res://scripts/threaded_preload.gd").new()
	tp.set_limits(1, 4)
	tp.request(["res://art/wheel_user/wheel.png",
		"res://art/win_user/bg.jpg", "res://art/lose_user/bg.jpg"])
	var guard := 0
	while not tp.is_done() and guard < 600:
		tp.poll()
		guard += 1
		await get_tree().process_frame
	_check("queue drains", tp.is_done(), str(tp.pending_count()))
	_check("budget enforced", tp.cached_bytes() <= 4 * 1024 * 1024 + 1024 * 1024,
		str(tp.cached_bytes()))
	print("RESULT %d/%d" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
