extends Node

## Double-fire dedupe test (v8 merge, 2026-12-01): the Dec 1 live phone
## test created the SAME 2p match TWICE, 30 s apart (rows 53f344a1 +
## 64f3aa75, both vishan seat 0 / Bm seat 1, stakes 100/100, both
## status "waiting"). Root cause, from code: a matches row is NEVER
## expired when a match ends (nothing ever sets status to 'playing' /
## 'finished' — rows sit at 'waiting' until the 10-min cleanup), and
## the result-screen HOME / REMATCH paths never tear Net down, so
## Net still holds the old _p2p_match_id when the next search starts.
## The next search queue-inserts and find_match pairs the same two
## players AGAIN — a second live row for the same pair.
## The fix under test (scripts/net_client.gd + scripts/match.gd):
##   (a) start_p2p_search expires a lingering previous match row
##       before queueing, so a finished match can never be re-paired;
##   (b) start_p2p_search polls for a live match row containing me
##       FIRST and joins it instead of queueing, so a row the peer
##       formed (or a row from a crashed session) is reused, never
##       duplicated — the poll skips rows of another mode, stale rows
##       (>600 s, via pick_match_row), and the row just expired in (a)
##       (the PATCH/GET race: the poll may run before the PATCH lands);
##   (c) a match that ends expires its row: _show_result (any online
##       result) and _cancel_unstarted_match (never-started match)
##       both call Net.expire_current_match_row(), so the peer's next
##       search cannot re-join a dead row either.
## Run: godot --headless --path . res://tests/v8_match_dedupe_test.tscn
## Exit 0 = all pass, 1 = any fail.

var _passed := 0
var _failed := 0
var _done := false
var _wait := 0.0

const USER_A := "user-a-dedupe"
const USER_B := "user-b-dedupe"
const ROW_1 := "53f344a1-0000-4000-8000-000000000001"
const ROW_2 := "64f3aa75-0000-4000-8000-000000000002"

var _sv := {}

func _ready() -> void:
	await get_tree().process_frame
	_run()

func _process(delta: float) -> void:
	if _done:
		return
	_wait += delta
	if _wait > 120.0:
		print("[DedupeTest] TIMEOUT")
		_failed += 1
		print("FAIL: dedupe: test timed out before finishing")
		_finish()

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame

func _check(test_name: String, cond: bool, detail: String = "") -> void:
	if cond:
		_passed += 1
		print("PASS: ", test_name)
	else:
		_failed += 1
		print("FAIL: ", test_name, (" — " + detail if detail != "" else ""))

func _finish() -> void:
	_done = true
	print("=== v8 dedupe: %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)

func _snap_save() -> void:
	_sv = {
		"coins": Save.coins, "xp": Save.xp, "played": Save.matches_played,
		"won": Save.matches_won, "online_wins": Save.online_wins,
		"points": Save.match_points, "streak": Save.win_streak,
		"pending_stake": Save.pending_stake, "pending_pot": Save.pending_pot,
		"interstitial": Save.interstitial_counter,
	}

func _restore_save() -> void:
	Save.coins = int(_sv["coins"])
	Save.xp = int(_sv["xp"])
	Save.matches_played = int(_sv["played"])
	Save.matches_won = int(_sv["won"])
	Save.online_wins = int(_sv["online_wins"])
	Save.match_points = int(_sv["points"])
	Save.win_streak = int(_sv["streak"])
	Save.pending_stake = int(_sv["pending_stake"])
	Save.pending_pot = int(_sv["pending_pot"])
	Save.interstitial_counter = int(_sv["interstitial"])
	Save.save()

## Fake Supabase: the REST surface Net touches on the match path.
## Synchronous stubs — Net awaits them, the values land at once.
## expire_match RECORDS only: it deliberately does NOT remove the row
## from poll_rows, modelling the live PATCH/GET race (the poll may run
## before the PATCH lands) — the client must exclude the expired id
## itself (d5), not trust the poll to hide it.
class FakeSupabase:
	extends Node
	signal broadcast_received(msg: Dictionary)
	signal match_channel_failed(reason: String)
	var configured := true
	var user_id := ""
	var sent: Array = []
	var queue_insert_calls: Array = []
	var queue_delete_calls: Array = []
	var channels_joined: Array = []
	var poll_rows: Array = []
	var find_match_res: Dictionary = {"ok": true, "status": 200, "data": {"matched": false}}
	var expire_calls: Array = []
	var match_by_id_row: Dictionary = {}

	func join_match_channel(match_id: String) -> void:
		channels_joined.append(match_id)

	func leave_match_channel() -> void:
		pass

	func queue_delete(my_id: String) -> Dictionary:
		queue_delete_calls.append(my_id)
		return {"ok": true, "status": 200, "data": {}, "error": ""}

	func ice_servers() -> Array:
		return P2PSignalling.DEFAULT_ICE_SERVERS

	func send_broadcast(msg: Dictionary) -> bool:
		sent.append(msg.duplicate(true))
		return true

	func poll_matches_for_me(_my_id: String) -> Array:
		return poll_rows.duplicate(true)

	func call_find_match(mode: String, widen: bool, strict: bool = false) -> Dictionary:
		return find_match_res

	func queue_insert(row: Dictionary) -> Dictionary:
		queue_insert_calls.append(row.duplicate(true))
		return {"ok": true, "status": 200, "data": row, "error": ""}

	func get_match_by_id(match_id: String) -> Dictionary:
		if not match_by_id_row.is_empty() and String(match_by_id_row.get("id", "")) == match_id:
			return match_by_id_row.duplicate(true)
		return {}

	func call_cleanup_stale_matchmaking() -> Dictionary:
		return {"ok": true, "status": 200, "data": {}, "error": ""}

	func expire_match(match_id: String) -> Dictionary:
		expire_calls.append(match_id)
		return {"ok": true, "status": 200, "data": {}, "error": ""}

func _iso_now_minus(seconds: int) -> String:
	var stamp := int(Time.get_unix_time_from_system()) - seconds
	return Time.get_datetime_string_from_unix_time(stamp, true)

func _row(match_id: String, mode: String, age_seconds: int) -> Dictionary:
	return {
		"id": match_id, "group_id": null, "mode": mode, "table": 0,
		"player_ids": [USER_A, USER_B],
		"players": [
			{"id": USER_A, "name": "Ana", "level": 5, "stake": 100, "seat": 0},
			{"id": USER_B, "name": "Ben", "level": 5, "stake": 100, "seat": 1},
		],
		"status": "waiting", "created_at": _iso_now_minus(age_seconds),
	}

func _make_net(stub: FakeSupabase) -> Node:
	var net := NetClient.new()
	net._sb_override = stub
	net._p2p_my_id = USER_A
	add_child(net)
	return net

func _free_net(net: Node, stub: FakeSupabase) -> void:
	if net != null and is_instance_valid(net):
		net.queue_free()
	if stub != null and is_instance_valid(stub):
		stub.queue_free()
	await _frames(2)

## A bare NetClient for a MatchScreen's `net` — the screen's timer
## and result paths run without any network.
func _bare_net(stub: FakeSupabase) -> Node:
	var net := NetClient.new()
	net._sb_override = stub
	net._p2p_my_id = USER_A
	add_child(net)
	return net

func _make_online_screen(stub: FakeSupabase) -> MatchScreen:
	_snap_save()
	Save.coins = 800
	Save.pending_stake = 0
	Save.pending_pot = 0
	Save.interstitial_counter = 1 # after +1: 2 % 3 != 0, no interstitial here
	var net := _bare_net(stub)
	var ms := MatchScreen.new()
	ms.setup("online", 0, Stakes.band_for_stake(100), "Ben", 1, net, 1, 100, 100, false)
	add_child(ms)
	await _frames(3)
	return ms

func _free_screen(ms: MatchScreen, stub: FakeSupabase) -> void:
	if ms != null and is_instance_valid(ms):
		if ms.net != null and is_instance_valid(ms.net):
			ms.net.queue_free()
		ms.queue_free()
	if stub != null and is_instance_valid(stub):
		stub.queue_free()
	await _frames(2)
	_restore_save()

# --------------------------------------------------------------------- run

func _run() -> void:
	await _test_no_row_searches_normally()
	await _test_live_row_joined_not_queued()
	await _test_other_mode_row_ignored()
	await _test_stale_row_ignored()
	await _test_lingering_match_expired_not_rejoined()
	await _test_lingering_match_other_row_joined()
	await _test_cancel_unstarted_expires_row()
	await _test_show_result_expires_row()
	_finish()

# --------------------------------------------------------------------- d1

func _test_no_row_searches_normally() -> void:
	var stub := FakeSupabase.new()
	stub.user_id = USER_A
	add_child(stub)
	var net := _make_net(stub)
	net.start_p2p_search("Ana", 5, 0, 100, "2p")
	await _frames(8)
	_check("dedupe d1: no live row -> queue insert runs once", stub.queue_insert_calls.size() == 1, str(stub.queue_insert_calls.size()))
	_check("dedupe d1: no live row -> searching starts", bool(net.get("_p2p_searching")))
	_check("dedupe d1: no live row -> no match joined", String(net.get("_p2p_match_id")) == "")
	_check("dedupe d1: no live row -> no row expired", stub.expire_calls.is_empty(), str(stub.expire_calls))
	await _free_net(net, stub)

# --------------------------------------------------------------------- d2

func _test_live_row_joined_not_queued() -> void:
	# The Dec 1 replay: row 1 already exists (peer formed it / a
	# previous search formed it) when a new search starts. The search
	# must JOIN row 1 — queueing again is what created row 2.
	var stub := FakeSupabase.new()
	stub.user_id = USER_A
	stub.poll_rows = [_row(ROW_1, "2p", 30)]
	add_child(stub)
	var net := _make_net(stub)
	net.start_p2p_search("Ana", 5, 0, 100, "2p")
	await _frames(8)
	_check("dedupe d2: live row -> joined, not queued (no queue insert)", stub.queue_insert_calls.is_empty(), str(stub.queue_insert_calls.size()))
	_check("dedupe d2: live row -> match id is row 1", String(net.get("_p2p_match_id")) == ROW_1, String(net.get("_p2p_match_id")))
	_check("dedupe d2: live row -> not left searching", not bool(net.get("_p2p_searching")))
	await _free_net(net, stub)

# --------------------------------------------------------------------- d3

func _test_other_mode_row_ignored() -> void:
	var stub := FakeSupabase.new()
	stub.user_id = USER_A
	stub.poll_rows = [_row(ROW_1, "4p", 30)]
	add_child(stub)
	var net := _make_net(stub)
	net.start_p2p_search("Ana", 5, 0, 100, "2p")
	await _frames(8)
	_check("dedupe d3: 4p row ignored by a 2p search -> queue insert runs", stub.queue_insert_calls.size() == 1, str(stub.queue_insert_calls.size()))
	_check("dedupe d3: 4p row ignored -> searching starts", bool(net.get("_p2p_searching")))
	_check("dedupe d3: 4p row ignored -> no match joined", String(net.get("_p2p_match_id")) == "")
	await _free_net(net, stub)

# --------------------------------------------------------------------- d4

func _test_stale_row_ignored() -> void:
	var stub := FakeSupabase.new()
	stub.user_id = USER_A
	stub.poll_rows = [_row(ROW_1, "2p", 700)] # older than STALE_MATCH_SECONDS (600)
	add_child(stub)
	var net := _make_net(stub)
	net.start_p2p_search("Ana", 5, 0, 100, "2p")
	await _frames(8)
	_check("dedupe d4: stale row ignored -> queue insert runs", stub.queue_insert_calls.size() == 1, str(stub.queue_insert_calls.size()))
	_check("dedupe d4: stale row ignored -> searching starts", bool(net.get("_p2p_searching")))
	_check("dedupe d4: stale row ignored -> no match joined", String(net.get("_p2p_match_id")) == "")
	await _free_net(net, stub)

# --------------------------------------------------------------------- d5

func _test_lingering_match_expired_not_rejoined() -> void:
	# The exact Dec 1 shape: my previous match (row 1) finished but
	# Net still holds its id (no teardown ran on the result screen),
	# and the row is still 'waiting' on the server. The new search
	# must EXPIRE row 1 and must NOT re-join it — even though the
	# poll still returns it (the PATCH may not have landed yet).
	var stub := FakeSupabase.new()
	stub.user_id = USER_A
	stub.poll_rows = [_row(ROW_1, "2p", 30)]
	add_child(stub)
	var net := _make_net(stub)
	net.set("_p2p_match_id", ROW_1) # lingering finished match
	net.start_p2p_search("Ana", 5, 0, 100, "2p")
	await _frames(8)
	_check("dedupe d5: lingering match -> row expired", stub.expire_calls.has(ROW_1), str(stub.expire_calls))
	_check("dedupe d5: lingering match -> expired row NOT re-joined", String(net.get("_p2p_match_id")) == "", String(net.get("_p2p_match_id")))
	_check("dedupe d5: lingering match -> fresh search queues", stub.queue_insert_calls.size() == 1, str(stub.queue_insert_calls.size()))
	_check("dedupe d5: lingering match -> searching starts", bool(net.get("_p2p_searching")))
	await _free_net(net, stub)

# --------------------------------------------------------------------- d6

func _test_lingering_match_other_row_joined() -> void:
	# Lingering finished row 1 (expired) + a DIFFERENT live row 2
	# (the peer formed it while I was away): join row 2, never row 1.
	var stub := FakeSupabase.new()
	stub.user_id = USER_A
	stub.poll_rows = [_row(ROW_1, "2p", 30), _row(ROW_2, "2p", 5)]
	add_child(stub)
	var net := _make_net(stub)
	net.set("_p2p_match_id", ROW_1) # lingering finished match
	net.start_p2p_search("Ana", 5, 0, 100, "2p")
	await _frames(8)
	_check("dedupe d6: lingering row 1 expired", stub.expire_calls.has(ROW_1), str(stub.expire_calls))
	_check("dedupe d6: live row 2 joined instead", String(net.get("_p2p_match_id")) == ROW_2, String(net.get("_p2p_match_id")))
	_check("dedupe d6: live row 2 joined -> no queue insert", stub.queue_insert_calls.is_empty(), str(stub.queue_insert_calls.size()))
	await _free_net(net, stub)

# --------------------------------------------------------------------- d7

func _test_cancel_unstarted_expires_row() -> void:
	# A never-started match's row must die with the cancel, or the
	# next search re-joins the dead row instead of finding a new
	# opponent.
	var stub := FakeSupabase.new()
	stub.user_id = USER_A
	add_child(stub)
	var ms := await _make_online_screen(stub)
	var net: Node = ms.net
	net.set("_p2p_match_id", ROW_1)
	ms._cancel_unstarted_match()
	await _frames(3)
	_check("dedupe d7: cancel-unstarted expires the match row", stub.expire_calls.has(ROW_1), str(stub.expire_calls))
	await _free_screen(ms, stub)

# --------------------------------------------------------------------- d8

func _test_show_result_expires_row() -> void:
	# A finished online match's row must die at the result, or the
	# PEER's next search re-joins it (same duplicate, other side).
	var stub := FakeSupabase.new()
	stub.user_id = USER_A
	add_child(stub)
	var ms := await _make_online_screen(stub)
	var net: Node = ms.net
	net.set("_p2p_match_id", ROW_1)
	ms.set("_any_real_shot", true) # a real match: no cancel redirect
	ms.rules_state["winner"] = 0 # local seat wins
	var played_before := Save.matches_played
	ms._show_result()
	await _frames(3)
	_check("dedupe d8: result expires the match row", stub.expire_calls.has(ROW_1), str(stub.expire_calls))
	_check("dedupe d8: result still counted once", Save.matches_played == played_before + 1, "%d -> %d" % [played_before, Save.matches_played])
	await _free_screen(ms, stub)
