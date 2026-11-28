extends Node

## Match-start fix test (2026-11-28): the 18:36 retest proved pairing
## works (find_match created match 031aa133) but the match never
## starts — one phone sat at FINDING OPPONENT at 15 s. Two defects
## are proven here with a fake Supabase (REST stubs) + the REAL
## NetClient + REAL WebRTC SDP (no live server, no real peer):
##   (a) SELF-HEAL ORDER: on "You are not in the queue." the tick
##       re-inserts the loser's queue row BEFORE polling for the match
##       the winner already created — the loser is re-queued while
##       already matched (a third player can pair it away).
##   (b) LOST FIRST OFFER (root cause): the winner's single offer is
##       broadcast before the loser has joined the match channel, and
##       nothing ever re-offers — the mesh can never connect, so the
##       phone sits at FINDING OPPONENT until the 20 s timeout.
## The test models Broadcast faithfully: the stub RECORDS every
## send_broadcast, but a message only reaches a peer when the test
## explicitly emits it (i.e. after that peer joined the channel).
## The mesh itself never connects in the sandbox (UDP blocked) — the
## assertions are at the signalling level: offer sent, offer
## received, answer sent, answer received.
## Run: godot --headless --path . res://tests/match_start_test.tscn
## Exit 0 = all pass, 1 = any fail.

var _passed := 0
var _failed := 0
var _done := false
var _wait := 0.0

var _stub: FakeSupabase = null
var _live_row := {}
var _found_payloads := {}

## Fake Supabase: the REST surface Net touches on the match path.
## Synchronous stubs — Net awaits them, the values land at once.
class FakeSupabase:
	extends Node
	signal broadcast_received(msg: Dictionary)
	var configured := true
	var user_id := ""
	var sent: Array = []
	var queue_insert_calls: Array = []
	var queue_delete_calls: Array = []
	var channels_joined: Array = []
	var poll_rows: Array = []
	var find_match_res: Dictionary = {"ok": true, "status": 200, "data": {"matched": false}}
	var expire_calls: Array = []

	func join_match_channel(match_id: String) -> void:
		channels_joined.append(match_id)

	func leave_match_channel() -> void:
		pass

	func queue_delete(my_id: String) -> Dictionary:
		queue_delete_calls.append(my_id)
		return {"ok": true, "status": 200, "data": {}, "error": ""}

	func ice_servers() -> Array:
		return P2PSignalling.DEFAULT_ICE_SERVERS

	## Records the message. Delivery is NOT automatic: Broadcast only
	## reaches peers subscribed at send time, and the test emits
	## broadcast_received explicitly to model exactly that.
	func send_broadcast(msg: Dictionary) -> bool:
		sent.append(msg.duplicate(true))
		return true

	func poll_matches_for_me(my_id: String) -> Array:
		return poll_rows.duplicate()

	func call_find_match(mode: String, widen: bool, strict: bool = false) -> Dictionary:
		return find_match_res

	func queue_insert(row: Dictionary) -> Dictionary:
		queue_insert_calls.append(row.duplicate(true))
		return {"ok": true, "status": 200, "data": row, "error": ""}

	func get_match_by_id(match_id: String) -> Dictionary:
		return {}

	func expire_match(match_id: String) -> Dictionary:
		expire_calls.append(match_id)
		return {"ok": true, "status": 200, "data": {}, "error": ""}

func _ready() -> void:
	# Scene runs load the project autoloads, so /root/Supabase is the
	# REAL client: park it (path lookup then finds the fake) and reuse
	# the real MatchState autoload (same script). Nothing else in the
	# test drives the real client — Friends only polls after login,
	# the real Net never searches — so no live traffic happens.
	await get_tree().process_frame
	var root := get_tree().root
	var real_sb := root.get_node_or_null("Supabase")
	if real_sb != null and not (real_sb is FakeSupabase):
		real_sb.name = "SupabaseReal"
	_stub = FakeSupabase.new()
	_stub.name = "Supabase"
	root.add_child(_stub)
	if root.get_node_or_null("MatchState") == null:
		var MatchStateScript: GDScript = load("res://scripts/match_state.gd")
		var ms: Node = MatchStateScript.new()
		ms.name = "MatchState"
		root.add_child(ms)
	_run()

func _process(delta: float) -> void:
	if _done:
		return
	_wait += delta
	if _wait > 90.0:
		print("[MatchStartTest] TIMEOUT")
		_failed += 1
		print("FAIL: ms: test timed out before finishing")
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

func _on_match_found(payload: Dictionary, net: Node) -> void:
	_found_payloads[String(net.name)] = payload.duplicate(true)

func _count_sent(msg_type: String, from_id: String) -> int:
	var n := 0
	for m in _stub.sent:
		if m is Dictionary and String(m.get("type", "")) == msg_type and String(m.get("from", "")) == from_id:
			n += 1
	return n

func _latest_sent(msg_type: String, from_id: String) -> Dictionary:
	for i in range(_stub.sent.size() - 1, -1, -1):
		var m: Dictionary = _stub.sent[i]
		if String(m.get("type", "")) == msg_type and String(m.get("from", "")) == from_id:
			return m
	return {}

## Latest sent message of a type, sent at or after `after_index` in
## the stub log (i.e. after the late joiner subscribed). An offer
## sent BEFORE the peer joined the channel is never delivered — that
## is the lost-offer defect, so the test must not deliver it.
func _latest_sent_after(msg_type: String, from_id: String, after_index: int) -> Dictionary:
	for i in range(_stub.sent.size() - 1, after_index - 1, -1):
		var m: Dictionary = _stub.sent[i]
		if String(m.get("type", "")) == msg_type and String(m.get("from", "")) == from_id:
			return m
	return {}

func _live_row_dict() -> Dictionary:
	# The exact 18:36 live row shape: group_id NULL, status waiting,
	# player_ids + players with stakes 100 each, seats 0/1. No "stake"
	# key — the matches.stake column is 0 and nothing reads it.
	return {"id": "031aa133-8ca8-4a0a-8e47-24966d82e1dc", "group_id": null,
		"mode": "2p", "table": 0, "player_ids": ["id-me", "id-opp"],
		"players": [{"id": "id-me", "name": "Bm", "level": 2, "stake": 100, "seat": 0},
			{"id": "id-opp", "name": "vishan", "level": 1, "stake": 100, "seat": 1}],
		"status": "waiting", "created_at": "2026-11-28T13:06:28+00:00"}

func _run() -> void:
	_live_row = _live_row_dict()
	var MatchStateScript: GDScript = load("res://scripts/match_state.gd")
	# Control: validation is NOT the blocker — the live row validates
	# for both seats (this is what rules out suspect 2 of the brief).
	_check("ms: live 18:36 row validates for seat 0",
		bool(MatchStateScript.validate_match_row(_live_row, "id-me").get("ok", false)))
	_check("ms: live 18:36 row validates for seat 1",
		bool(MatchStateScript.validate_match_row(_live_row, "id-opp").get("ok", false)))

	# ---- (a) loser tick: not-in-queue + a match already exists ----
	var loser: Node = NetClient.new()
	loser.name = "NetLoser"
	add_child(loser)
	loser._p2p_my_id = "id-opp"
	loser._p2p_searching = true
	loser._p2p_search = {"name": "vishan", "level": 1, "table": 0, "stake": 100, "mode": "2p", "strict": false}
	loser._p2p_widened = false
	if loser.has_signal("match_found"):
		loser.match_found.connect(_on_match_found.bind(loser))
	_stub.find_match_res = {"ok": true, "status": 200,
		"data": {"matched": false, "error": "You are not in the queue."}}
	_stub.poll_rows = [_live_row]
	_stub.queue_insert_calls.clear()
	loser._p2p_tick()
	await _frames(10)
	_check("ms t1: loser tick joins the formed match",
		String(loser._p2p_match_id) == String(_live_row["id"]),
		"match_id=%s" % String(loser._p2p_match_id))
	_check("ms t1: loser does NOT blindly re-queue when a match exists",
		_stub.queue_insert_calls.is_empty(),
		"queue_insert calls=%d" % _stub.queue_insert_calls.size())
	var loser_found: Dictionary = _found_payloads.get("NetLoser", {})
	_check("ms t1: match_found fires on the loser with the pairing",
		String(loser_found.get("match_id", "")) == String(_live_row["id"])
		and (_found_payloads.get("NetLoser", {}).get("players", []) as Array).size() == 2,
		"found=%s" % JSON.stringify(loser_found))
	# The loser test Net is done — tear it down so its _on_p2p_signal
	# cannot see the winner/late-joiner messages in part (b).
	loser._clear_p2p()
	loser.queue_free()
	await _frames(2)

	# ---- (b) winner offer: sent once, lost, never retried ----
	_stub.sent.clear()
	_stub.poll_rows = []
	var winner: Node = NetClient.new()
	winner.name = "NetWinner"
	add_child(winner)
	winner._p2p_my_id = "id-me"
	if winner.has_signal("match_found"):
		winner.match_found.connect(_on_match_found.bind(winner))
	winner.join_match(String(_live_row["id"]), _live_row)
	await _frames(30)
	_check("ms t2: winner broadcasts its first offer on begin",
		_count_sent("offer", "id-me") >= 1,
		"offers=%d" % _count_sent("offer", "id-me"))
	# No answer arrives — the peer has not joined the channel yet.
	# Drive the connect watch past two retry intervals (2 s each).
	winner._p2p_poll_connections(2.1)
	await _frames(30)
	winner._p2p_poll_connections(2.1)
	await _frames(30)
	_check("ms t2: winner re-offers while the peer has not answered",
		_count_sent("offer", "id-me") >= 2,
		"offers=%d" % _count_sent("offer", "id-me"))
	# The late joiner discovers the match and begins (seat 1).
	# Anything the winner sent BEFORE this point went out before
	# this peer subscribed — it is lost, never delivered.
	var sent_before_late := _stub.sent.size()
	var late: Node = NetClient.new()
	late.name = "NetLate"
	add_child(late)
	late._p2p_my_id = "id-opp"
	if late.has_signal("match_found"):
		late.match_found.connect(_on_match_found.bind(late))
	late.join_match(String(_live_row["id"]), _live_row)
	await _frames(10)
	# One more retry drive: on fixed code this sends a fresh offer
	# AFTER the late joiner subscribed; on unfixed code nothing new
	# is ever sent, so the late joiner gets nothing at all. The
	# winner's mesh must be the polled multiplayer peer for its
	# offer SDP to be generated (the late joiner's begin replaced
	# it) — restore it for this drive.
	multiplayer.multiplayer_peer = winner._mesh
	winner._p2p_poll_connections(2.1)
	await _frames(30)
	# Deliver the winner's LATEST offer sent after the late joiner
	# subscribed — the first offer went out before this peer joined
	# the channel, so it is never delivered.
	var offer := _latest_sent_after("offer", "id-me", sent_before_late)
	_check("ms t2: a (re-)offer exists for the late joiner",
		not offer.is_empty() and String(offer.get("sdp", "")) != "",
		"total offers from winner=%d" % _count_sent("offer", "id-me"))
	_stub.broadcast_received.emit(offer)
	# The late joiner's answer SDP needs ITS mesh polled — restore it.
	multiplayer.multiplayer_peer = late._mesh
	await _frames(30)
	_check("ms t2: late joiner applies the offer (remote desc set)",
		bool(late._p2p_remote_desc_set.get(1, false)))
	var answer := _latest_sent("answer", "id-opp")
	_check("ms t2: late joiner answers the offer",
		not answer.is_empty() and String(answer.get("sdp", "")) != "",
		"answers=%d" % _count_sent("answer", "id-opp"))
	_stub.broadcast_received.emit(answer)
	await _frames(10)
	_check("ms t2: winner receives the answer (remote desc set)",
		bool(winner._p2p_remote_desc_set.get(2, false)))
	# The retry must stop once answered: restore the winner's mesh as
	# the polled multiplayer peer so a further offer COULD be made.
	multiplayer.multiplayer_peer = winner._mesh
	var offers_before := _count_sent("offer", "id-me")
	winner._p2p_poll_connections(2.1)
	await _frames(30)
	_check("ms t2: winner stops re-offering once answered",
		_count_sent("offer", "id-me") == offers_before,
		"offers before=%d after=%d" % [offers_before, _count_sent("offer", "id-me")])
	_check("ms t2: answerer never offers",
		_count_sent("offer", "id-opp") == 0)
	var winner_found: Dictionary = _found_payloads.get("NetWinner", {})
	var late_found: Dictionary = _found_payloads.get("NetLate", {})
	_check("ms t2: match_found fires on winner + late joiner, stakes 100/100",
		String(winner_found.get("match_id", "")) == String(_live_row["id"])
		and String(late_found.get("match_id", "")) == String(_live_row["id"])
		and int(winner_found.get("opp_stake", 0)) == 100
		and int(late_found.get("opp_stake", 0)) == 100,
		"winner=%s late=%s" % [JSON.stringify(winner_found), JSON.stringify(late_found)])
	_finish()

func _finish() -> void:
	if _done:
		return
	_done = true
	print("=== %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
