extends Node
## Dec 21 verify: ghost opponent / VS-hang fixes.
##  - queue_failed while found-connecting: elapsed >= 10 s -> bot
##    on the same VS; elapsed < 10 s -> VS searching + requeue
##    with elapsed preserved; 2 requeues used -> bot; user
##    cancel -> home (decision).
##  - 10 s bot gate only fires in VS searching state (timer no
##    longer consumed by a found match); claim abort resets flag.
##  - Relay hello/game accepted in mesh mode (downgrade), ICE
##    FAILED -> relay attempt, not immediate queue_failed.
##  - Ghost presence (>90 s) at match_found fails fast.
##  - Queue heartbeat PATCH, realtime assert, random-row
##    stake/group joinable, bot-race live-match check.
## Run: godot --headless --path . res://tests/dec21_online_ghost_verify.tscn

var _pass := 0
var _fail := 0

const USER_A := "user-a-dec21"
const USER_B := "user-b-dec21"
var _players: Array = [
	{"id": USER_A, "name": "Ana", "level": 5, "stake": 100, "seat": 0},
	{"id": USER_B, "name": "Ben", "level": 5, "stake": 100, "seat": 1},
]

class FakeConn:
	extends RefCounted
	var state := 4 # FAILED
	func get_connection_state() -> int:
		return state
	func close() -> void:
		pass

class FakeSupabase:
	extends Node
	signal broadcast_received(msg: Dictionary)
	signal match_channel_failed(reason: String)
	var configured := true
	var user_id := ""
	var sent: Array = []
	var channels_joined: Array = []
	var http_calls: Array = []
	var queue_inserts: Array = []
	var queue_insert_fail_first := false
	var presence_rows: Array = []
	var leave_res: Dictionary = {"ok": false, "status": 404, "data": {}, "error": "not deployed"}
	var poll_rows: Array = []
	var poll_calls := 0
	var realtime_open := false
	var realtime_connects: Array = []
	func join_match_channel(match_id: String) -> void:
		channels_joined.append(match_id)
	func leave_match_channel() -> void:
		pass
	func queue_delete(_my_id: String) -> Dictionary:
		return {"ok": true, "status": 200, "data": {}, "error": ""}
	func queue_insert(row: Dictionary) -> Dictionary:
		queue_inserts.append(row.duplicate())
		if queue_insert_fail_first and queue_inserts.size() == 1:
			return {"ok": false, "status": 400, "data": {}, "error": "column last_seen_at does not exist"}
		return {"ok": true, "status": 201, "data": row, "error": ""}
	func expire_match(_match_id: String) -> Dictionary:
		return {"ok": true, "status": 200, "data": {}, "error": ""}
	func ice_servers() -> Array:
		return []
	func send_broadcast(msg: Dictionary) -> bool:
		sent.append(msg.duplicate(true))
		return true
	func poll_matches_for_me(_my_id: String) -> Array:
		poll_calls += 1
		return poll_rows.duplicate(true)
	func get_match_by_id(_match_id: String) -> Dictionary:
		return {}
	func realtime_is_open() -> bool:
		return realtime_open
	func connect_realtime(uid: String) -> void:
		realtime_connects.append(uid)
		realtime_open = true
	func _http(method: int, path: String, body: Dictionary = {}, _auth: bool = true) -> Dictionary:
		http_calls.append({"method": method, "path": path, "body": body.duplicate()})
		if path.begins_with("/rest/v1/presence"):
			return {"ok": true, "status": 200, "data": presence_rows.duplicate(true), "error": ""}
		if path == "/rest/v1/rpc/leave_queue_for_bot":
			return leave_res.duplicate(true)
		if path == "/rest/v1/rpc/expire_match":
			return {"ok": true, "status": 200, "data": {"ok": true, "expired": true}, "error": ""}
		return {"ok": true, "status": 200, "data": [], "error": ""}

func _check(nm: String, ok: bool, detail: String = "") -> void:
	if ok:
		_pass += 1
		print("PASS: ", nm)
	else:
		_fail += 1
		print("FAIL: ", nm, " ", detail)

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame

func _make_net(force_relay: bool = false) -> Array:
	var stub := FakeSupabase.new()
	stub.user_id = USER_A
	add_child(stub)
	var net := NetClient.new()
	net._sb_override = stub
	net._force_relay_transport = force_relay
	net._p2p_my_id = USER_A
	add_child(net)
	return [net, stub]

func _ready() -> void:
	await get_tree().process_frame
	_run()

func _run() -> void:
	Save.player_name = "Buddhika"
	var MainScript: GDScript = load("res://scripts/main.gd")

	# --- Pure recovery decision ---
	_check("dec21 decision elapsed>=10 found -> bot",
		MainScript.queue_failed_recovery_action(12.0, 0, true, false) == "bot")
	_check("dec21 decision elapsed<10 found -> requeue",
		MainScript.queue_failed_recovery_action(5.0, 0, true, false) == "requeue")
	# Dec 22 (user): bot ONLY after full 10 s real search — the
	# attempts cap no longer shortcuts the wait.
	_check("dec22 decision attempts cap before 10s -> requeue (no early bot)",
		MainScript.queue_failed_recovery_action(5.0, 2, true, false) == "requeue")
	_check("dec21 decision user cancel -> home",
		MainScript.queue_failed_recovery_action(12.0, 0, true, true) == "home")
	_check("dec21 decision not found-connecting -> home",
		MainScript.queue_failed_recovery_action(12.0, 0, false, false) == "home")
	var main_src := FileAccess.get_file_as_string("res://scripts/main.gd")
	_check("dec21 claim abort resets bot flag",
		main_src.contains("if generation == _search_generation:\n\t\t\t\t\t_bot_fallback_started = false"))
	_check("dec21 bot gate checks VS searching state",
		main_src.contains('if _vs.state_name() != "searching" or _bot_fallback_started:'))

	# --- Main recovery: elapsed >= 10 -> bot, VS stays ---
	var main = MainScript.new()
	var vs := VsPairingScreen.new()
	add_child(vs)
	await _frames(3)
	vs.setup_search("Buddhika", 5, 2, 0, "classic", 0)
	vs.show_found({"mode": "2p", "opponent": "Ben", "opp_level": 5,
		"you_break": true, "your_seat": 0, "opp_stake": 100,
		"match_id": "dead-1", "players": _players})
	main._vs = vs
	main._vs_active = true
	main._vs_found_connecting = true
	main._vs_found_match_id = "dead-1"
	main._search_elapsed = 14.0
	main._search_stake = 100
	main._search_players = 2
	main._searching_active = true
	var bot_calls := [0]
	main._bot_start_override = func() -> void: bot_calls[0] += 1
	main._on_queue_failed("Opponent didn't join in 20 seconds — stake refunded.")
	_check("dec21 recovery elapsed>=10 starts bot immediately", bot_calls[0] == 1, str(bot_calls))
	_check("dec21 recovery bot keeps VS searching roster state",
		main._vs_active and vs.state_name() == "searching", vs.state_name())
	_check("dec21 recovery preserves elapsed", main._search_elapsed == 14.0)

	# --- Main recovery: elapsed < 10 -> requeue, elapsed preserved ---
	vs.show_found({"mode": "2p", "opponent": "Ben", "opp_level": 5,
		"you_break": true, "your_seat": 0, "opp_stake": 100,
		"match_id": "dead-2", "players": _players})
	main._vs_found_connecting = true
	main._vs_found_match_id = "dead-2"
	main._vs_recovery_attempts = 0
	main._bot_fallback_started = false
	main._search_elapsed = 5.0
	var net_fails: Array = []
	var fail_cb := func(m: String) -> void: net_fails.append(m)
	Net.queue_failed.connect(fail_cb)
	main._on_queue_failed("Opponent didn't join — stake refunded.")
	Net.queue_failed.disconnect(fail_cb)
	_check("dec21 recovery elapsed<10 returns VS to searching",
		main._vs_active and vs.state_name() == "searching", vs.state_name())
	_check("dec21 recovery requeue attempt counted, elapsed preserved",
		main._vs_recovery_attempts == 1 and main._search_elapsed == 5.0,
		"attempts=%d elapsed=%s" % [main._vs_recovery_attempts, str(main._search_elapsed)])
	_check("dec21 recovery requeue restarted Net search (sign-in fail captured, no home)",
		net_fails.size() >= 1 and main._vs_active, str(net_fails))
	_check("dec21 recovery no bot on requeue", bot_calls[0] == 1)

	# --- Bot gate: found state blocks, searching state fires ---
	vs.show_found({"mode": "2p", "opponent": "Ben", "opp_level": 5,
		"you_break": true, "your_seat": 0, "opp_stake": 100,
		"match_id": "live-1", "players": _players})
	main._search_elapsed = 11.0
	main._bot_fallback_started = false
	main._bot_claim_retry_elapsed = 0.0
	_check("dec21 bot gate blocked while VS found (timer not consumed)",
		not main._maybe_start_bot_fallback() and not main._bot_fallback_started)
	vs.setup_search("Buddhika", 5, 2, 0, "classic", 0)
	_check("dec21 bot gate fires in VS searching at >=10s",
		main._maybe_start_bot_fallback() and bot_calls[0] == 2)
	vs.queue_free()
	main.free()

	# --- Relay hello accepted in mesh mode -> downgrade + gate ---
	var pair := _make_net(false)
	var net = pair[0]
	var stub = pair[1]
	var matched: Array = []
	var fails: Array = []
	net.matched.connect(func(p: Dictionary) -> void: matched.append(p))
	net.queue_failed.connect(func(m: String) -> void: fails.append(m))
	net._p2p_match_id = "m-hello"
	net._p2p_players = _players.duplicate(true)
	net._p2p_my_seat = 0
	net._relay_mode = false
	net._p2p_match_watchdog_elapsed = 6.0
	net._on_p2p_signal({"type": "hello", "from": USER_B})
	_check("dec21 relay hello in mesh mode downgrades to relay",
		net.using_relay_transport() and net._relay_downgraded)
	_check("dec21 downgrade keeps 20s total VS cap", absf(net._p2p_watchdog_deadline - 20.0) < 0.01,
		str(net._p2p_watchdog_deadline))
	_check("dec21 downgrade sends hello + join, no queue_failed",
		stub.sent.size() >= 2 and fails.is_empty(), str(stub.sent))
	net._on_p2p_signal({"type": "game", "from": USER_B,
		"data": {"type": "join", "game_mode": "classic", "transport": "relay"}})
	_check("dec21 relay join completes both-joined gate (matched)",
		matched.size() == 1 and fails.is_empty(), str(matched))
	net.queue_free()
	stub.queue_free()
	await _frames(2)

	# --- ICE FAILED -> relay attempt, not queue_failed ---
	pair = _make_net(false)
	net = pair[0]
	stub = pair[1]
	fails = []
	net.queue_failed.connect(func(m: String) -> void: fails.append(m))
	net._p2p_match_id = "m-ice"
	net._p2p_players = _players.duplicate(true)
	net._p2p_my_seat = 0
	net._relay_mode = false
	net._p2p_match_watchdog_elapsed = 3.0
	net._p2p_conns = {2: FakeConn.new()}
	net._p2p_poll_connections(0.1)
	_check("dec21 ICE fail downgrades to relay, no immediate queue_failed",
		net.using_relay_transport() and fails.is_empty(), str(fails))
	_check("dec21 ICE downgrade keeps 20s total VS cap",
		absf(net._p2p_watchdog_deadline - 20.0) < 0.01, str(net._p2p_watchdog_deadline))
	net.queue_free()
	stub.queue_free()
	await _frames(2)

	# --- Ghost presence stale -> fast fail; fresh -> proceeds ---
	pair = _make_net(true)
	net = pair[0]
	stub = pair[1]
	fails = []
	net.queue_failed.connect(func(m: String) -> void: fails.append(m))
	var stale_iso := Time.get_datetime_string_from_unix_time(
		int(Time.get_unix_time_from_system()) - 200, true).replace(" ", "T") + "+00:00"
	stub.presence_rows = [{"id": USER_B, "updated_at": stale_iso, "status": "online"}]
	net._p2p_searching = true
	net._p2p_search = {"mode": "2p", "stake": 100}
	net._begin_p2p_match("m-ghost", _players.duplicate(true))
	await _frames(4)
	_check("dec21 ghost stale presence fails fast (no 20s hang)",
		fails.size() == 1 and net._p2p_match_id == "", str(fails))
	_check("dec21 ghost match id marked dead", net._p2p_dead_match_ids.has("m-ghost"))
	_check("dec21 ghost fail not resurrected by _begin tail", not net.using_relay_transport())
	net.queue_free()
	stub.queue_free()
	await _frames(2)

	_check("dec21 presence pure: stale ghost, fresh/missing not",
		NetClient.presence_rows_have_ghost(
			[{"id": USER_B, "updated_at": stale_iso}], [USER_B])
		and not NetClient.presence_rows_have_ghost([], [USER_B])
		and not NetClient.presence_rows_have_ghost(
			[{"id": USER_B, "updated_at": Time.get_datetime_string_from_system(true, true).replace(" ", "T") + "+00:00"}], [USER_B]))

	# --- Random row joinable: stake + group ---
	pair = _make_net(true)
	net = pair[0]
	stub = pair[1]
	net._p2p_search = {"mode": "2p", "stake": 100}
	_check("dec21 joinable same stake no group",
		net._random_row_joinable({"id": "r1", "mode": "2p", "group_id": null,
			"status": "waiting", "players": _players}, "2p"))
	_check("dec21 joinable rejects invite group row",
		not net._random_row_joinable({"id": "r2", "mode": "2p", "group_id": "g1",
			"status": "waiting", "players": _players}, "2p"))
	_check("dec21 joinable rejects different stake",
		not net._random_row_joinable({"id": "r3", "mode": "2p", "group_id": null,
			"status": "waiting", "players": [
				{"id": USER_A, "stake": 100, "seat": 0},
				{"id": USER_B, "stake": 250, "seat": 1}]}, "2p"))

	# --- Queue heartbeat PATCH + insert fallback + realtime assert ---
	net._p2p_searching = true
	await net._queue_heartbeat_async()
	var patch_ok := false
	for c in stub.http_calls:
		if int(c["method"]) == HTTPClient.METHOD_PATCH and String(c["path"]).contains("matchmaking_queue") \
				and (c["body"] as Dictionary).has("last_seen_at"):
			patch_ok = true
	_check("dec21 queue heartbeat PATCH last_seen_at", patch_ok, str(stub.http_calls))
	stub.queue_insert_fail_first = true
	var ins: Dictionary = await net._queue_insert_with_fallback(stub,
		NetClient.queue_row(USER_A, "Ana", 5, 0, 100, "2p"))
	_check("dec21 queue insert enriched-first, plain retry pre-migration",
		bool(ins.get("ok", false)) and stub.queue_inserts.size() == 2
		and (stub.queue_inserts[0] as Dictionary).has("last_seen_at")
		and not (stub.queue_inserts[1] as Dictionary).has("last_seen_at"),
		str(stub.queue_inserts))
	stub.realtime_open = false
	net._assert_realtime_connected()
	_check("dec21 realtime assert reconnects when down",
		stub.realtime_connects.size() == 1, str(stub.realtime_connects))
	_check("dec21 realtime pure: connecting left alone, closed reconnects",
		not NetClient.realtime_needs_reconnect(false, 0)
		and NetClient.realtime_needs_reconnect(false, 3)
		and not NetClient.realtime_needs_reconnect(true, 3))

	# --- Bot race: live match poll wins over bot ---
	stub.poll_rows = [{"id": "m-race", "mode": "2p", "group_id": null,
		"status": "waiting", "player_ids": [USER_A, USER_B],
		"players": _players,
		"created_at": Time.get_datetime_string_from_system(true, true).replace(" ", "T") + "+00:00"}]
	net._p2p_searching = true
	var joined: bool = await net.check_live_match_before_bot()
	_check("dec21 bot race joins live match instead of bot",
		joined and net._p2p_match_id == "m-race", net._p2p_match_id)
	net.queue_free()
	stub.queue_free()
	await _frames(2)

	# Bot race: leave_queue_for_bot RPC no-match -> bot safe, no poll.
	pair = _make_net(true)
	net = pair[0]
	stub = pair[1]
	stub.leave_res = {"ok": true, "status": 200,
		"data": {"ok": true, "matched": false, "left": true}, "error": ""}
	net._p2p_search = {"mode": "2p", "stake": 100}
	joined = await net.check_live_match_before_bot()
	_check("dec21 leave_queue_for_bot no-match -> bot may proceed",
		not joined and stub.poll_calls == 0)
	net.queue_free()
	stub.queue_free()

	print("RESULT dec21_online_ghost pass=%d fail=%d" % [_pass, _fail])
	get_tree().quit(1 if _fail > 0 else 0)
