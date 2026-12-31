class_name QualityManager
extends Node

## Dec 22 night v14.24 (user order: ask paid Gemini, then apply;
## Gemini 'Godot Android Auth Fix' chat): one RAM-tier authority
## for the whole game, decided ONCE at boot before any screen
## builds, so a 1 GB phone never grabs maximum resources on open
## and normal phones keep the full premium look.
## Tiers match board_view.quality_tier_for_ram thresholds
## (minimal <= 2.6 GB — a 1 GB phone lands here; low <= 3.6 GB;
## 0 = unknown/desktop = full). Gemini's <=1.6 GB LOW_1GB band
## sits inside minimal, so minimal gets the full 1 GB treatment.
## Applied here: MSAA off everywhere (baked art carries the look;
## MSAA only costs framebuffer RAM), physics catch-up capped
## (4 minimal/low, 8 full — Gemini numbers), render scale 0.85
## on minimal only (Gemini: 0.85 if GPU-bound; a 1 GB phone is),
## particle counts scaled per tier. Menu/match fps caps stay in
## main.gd (30 menus / 60 match on minimal, v14.23).

static var tier := "full"
static var ram_mb := 0

static func tier_for_ram(physical_bytes: int) -> String:
	if physical_bytes <= 0:
		return "full"
	if physical_bytes <= 2600 * 1024 * 1024:
		return "minimal"
	if physical_bytes <= 4600 * 1024 * 1024: # Dec30: 4GB phone froze on entry as full
		return "low"
	return "full"

## Gemini particle budget: 4-6 per hit on 1 GB, 12-16 normal.
## Scale every emitter count through here; never below 4 so the
## effect still reads, full tier untouched (premium look kept).
## Dec31 home freeze-then-exit: ambient animation step by tier.
## Full keeps 30 Hz motion; 4 GB steps at 15 Hz and 1 GB at
## 10 Hz, so ~30 large home textures + glow/sparkle redraws
## stop forcing a full-screen recomposite every frame on weak
## GPUs (the freeze) while background preload/ads also run
## (the exit). Motion phase still uses the real clock.
static func anim_step() -> float:
	match tier:
		"minimal":
			return 0.10
		"low":
			return 0.066
		_:
			return 0.033

static func particle_amount(count: int) -> int:
	match tier:
		"minimal":
			return maxi(4, int(round(count * 0.25)))
		"low":
			return maxi(4, int(round(count * 0.45)))
		_:
			return count

func _ready() -> void:
	var physical := int(OS.get_memory_info().get("physical", 0))
	if physical <= 0:
		physical = _meminfo_bytes()
	ram_mb = physical / 1048576
	tier = tier_for_ram(physical)
	Engine.max_physics_steps_per_frame = 8 if tier == "full" else 4
	var vp := get_viewport()
	if vp != null:
		vp.msaa_2d = Viewport.MSAA_DISABLED
	if tier != "full":
		# Render at 0.85x: smaller framebuffer + less fill on the
		# weakest GPUs; layout/input are engine-scaled, look on
		# normal phones is unchanged (factor stays 1.0 there).
		get_window().content_scale_factor = 0.75 if tier == "minimal" else 0.85 # Dec31 1GB/4GB crash
	print("[QUALITY] tier=%s ram=%dMB max_physics_steps=%d" % [
		tier, ram_mb, Engine.max_physics_steps_per_frame])

## Fallback when OS.get_memory_info reports nothing (Gemini:
## read /proc/meminfo MemTotal once at boot on Android).
func _meminfo_bytes() -> int:
	if not FileAccess.file_exists("/proc/meminfo"):
		return 0
	var f := FileAccess.open("/proc/meminfo", FileAccess.READ)
	if f == null:
		return 0
	while not f.eof_reached():
		var line := f.get_line()
		if line.begins_with("MemTotal:"):
			var parts := line.split(" ", false)
			if parts.size() >= 2:
				return int(parts[1]) * 1024
	return 0
