extends SceneTree

## Scale v7 — PATCH-GATED test (2026-12-01).
##
## FAILS on the current code by design: it asserts the pick_match_row
## staleness guard (Patch A in the v7 scale report) that the MERGE
## WORKER applies to scripts/match_state.gd. Do NOT wire this file
## into tests/test_runner.gd until Patch A is applied — run it
## standalone to prove the patch:
##   godot --headless --path . -s tests/scale_v7_patch_gated_test.gd
## Exit 0 = patch applied and working, 1 = guard missing / broken.
## NOTE: the existing matchfix/invitefix fixtures in test_runner.gd
## are ALREADY relative to now (v7 commit 2) — they pass with and
## without the patch, so the merge worker only needs Patch A itself
## plus wiring this file's checks into the runner (or running it
## standalone as the gate).
##
## WHY: a 'waiting'/'playing' matches row older than 10 minutes is
## stale — the opponent crashed before connecting, or cleanup has not
## run yet (cleanup is opportunistic-only, at search start). Today
## pick_match_row has NO age check: it returns the NEWEST joinable
## row, so a re-searching player joins the dead match and waits on a
## dead VS screen. The guard drops rows older than 600 s (the same
## 10-minute bound as cleanup_stale_matchmaking() and the find_match
## ghost filter); rows with a missing/unparseable created_at are kept
## (fail-open — same rule as the mock's "never treated as stale").
##
## FAIL-BEFORE (recorded 2026-12-01, before Patch A): 2 passed,
## 2 failed — the stale-only case returns the dead row, and the
## stale-group case beats the fresh row (group preference with no age
## check). The stale+fresh case passes by luck (newest wins), for the
## wrong reason.

var _passed := 0
var _failed := 0
var _failures: Array = []

const STALE_SECONDS := 600

func _initialize() -> void:
	print("=== BMS Carrom scale v7 patch-gated tests (pick_match_row staleness) ===")
	_test_stale_only()
	_test_stale_plus_fresh()
	_test_fresh_only()
	_test_stale_group_vs_fresh()
	print("=== %d passed, %d failed ===" % [_passed, _failed])
	for f in _failures:
		print("FAIL: ", f)
	quit(0 if _failed == 0 else 1)

func _check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		_passed += 1
		print("PASS: ", name)
	else:
		_failed += 1
		_failures.append(name + (" — " + detail if detail != "" else ""))
		print("FAIL: ", name, (" — " + detail if detail != "" else ""))

func _iso(unix: int) -> String:
	return Time.get_datetime_string_from_unix_time(unix, true).replace(" ", "T") + "+00:00"

func _row(match_id: String, created_unix: int, group_id: String = "", mode: String = "2p") -> Dictionary:
	return {"id": match_id, "group_id": group_id, "mode": mode, "table": 0,
		"player_ids": ["me", "opp"],
		"players": [{"id": "me", "name": "Me", "level": 5, "stake": 0, "seat": 0},
			{"id": "opp", "name": "Opp", "level": 5, "stake": 0, "seat": 1}],
		"status": "waiting", "created_at": _iso(created_unix)}

func _match_state_script() -> GDScript:
	return load("res://scripts/match_state.gd")

func _test_stale_only() -> void:
	var ms: GDScript = _match_state_script()
	var now := int(Time.get_unix_time_from_system())
	var stale := _row("stale-only", now - STALE_SECONDS - 60)
	var picked: Dictionary = ms.pick_match_row([stale], "me", "", "2p")
	_check("stale-only: a match older than 10 min is never picked", picked.is_empty(), str(picked.get("id", "")))

func _test_stale_plus_fresh() -> void:
	var ms: GDScript = _match_state_script()
	var now := int(Time.get_unix_time_from_system())
	var stale := _row("stale", now - STALE_SECONDS - 60)
	var fresh := _row("fresh", now - 30)
	var picked: Dictionary = ms.pick_match_row([stale, fresh], "me", "", "2p")
	_check("stale+fresh: the fresh match wins, not the stale one",
		String(picked.get("id", "")) == "fresh", str(picked.get("id", "")))

func _test_fresh_only() -> void:
	var ms: GDScript = _match_state_script()
	var now := int(Time.get_unix_time_from_system())
	var fresh := _row("fresh-only", now - 30)
	var picked: Dictionary = ms.pick_match_row([fresh], "me", "", "2p")
	_check("fresh-only: a live match is still picked (no regression)",
		String(picked.get("id", "")) == "fresh-only", str(picked.get("id", "")))

func _test_stale_group_vs_fresh() -> void:
	var ms: GDScript = _match_state_script()
	var now := int(Time.get_unix_time_from_system())
	# Group preference must not override staleness: the stale grouped
	# row loses to the fresh ungrouped row.
	var stale_group := _row("stale-group", now - STALE_SECONDS - 60, "group-1")
	var fresh := _row("fresh-plain", now - 30)
	var picked: Dictionary = ms.pick_match_row([stale_group, fresh], "me", "group-1", "2p")
	_check("stale group + fresh plain: fresh wins over the stale group row",
		String(picked.get("id", "")) == "fresh-plain", str(picked.get("id", "")))
