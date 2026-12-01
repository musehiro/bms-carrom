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
## R3 (2026-11-30): the matchfix build STILL stalls on real phones,
## so three more defects are proven here:
##   (c) LOST ICE + LOST ANSWER: only the OFFER is retried — the
##       answer and the trickle ICE candidates are sent once and
##       lost the same way. The TURN relay candidate (the only one
##       that can connect two phones on carrier NATs) is allocated
##       LATE, exactly when the peer may not be subscribed yet.
##   (d) WATCHDOG RESET ON MIGRATION: _clear_p2p resets the 20 s
##       match budget (directly, and by clearing _p2p_migrating so
##       _begin_p2p_match resets it too) — a match that keeps
##       migrating never fails, no toast, VS screen forever.
##   (e) STALE MATCH-CHANNEL JOIN: a dropped Realtime socket never
##       resets _ws_match_joined, so the re-opened socket never
##       re-joins the match channel while send_broadcast keeps
##       returning true — all signalling silently lost.
##   (f) CANCEL (2026-12-01, Issue 2): cancelling the VS screen must
##       delete the queue row, tell the peer (bye) + expire the match
##       row when a match was already found (VS path only — a plain
##       cancel leaves the row so invite flows can re-join it), and
##       never let a join in flight at the cancel / a late mesh
##       connect open the board afterwards; a fresh search after a
##       cancel must work immediately (t15/t16/t17).
## Run: godot --headless --path . res://tests/match_start_test.tscn
## Exit 0 = all pass, 1 = any fail.

var _passed := 0
var _failed := 0
var _done := false
var _wait := 0.0

var _stub: FakeSupabase = null
var _live_row := {}
var _found_payloads := {}
var _fail_msgs: Array = [] # queue_failed messages captured by _on_fail_capture (t12d)
var _notice_msgs: Array = [] # match_notice messages captured by _on_notice_capture (t13c)
var _matched_count := 0 # `matched` emissions captured by _on_matched_capture (t16)

func _on_matched_capture(_payload: Dictionary) -> void:
	_matched_count += 1

func _on_fail_capture(msg: String) -> void:
	_fail_msgs.append(msg)

func _on_notice_capture(msg: String) -> void:
	_notice_msgs.append(msg)

## Fake Supabase: the REST surface Net touches on the match path.
## Synchronous stubs — Net awaits them, the values land at once.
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
		# One-frame fetch, like the real client's HTTP round-trip:
		# this is what lets a test cancel WHILE the fetch is in
		# flight (t16's race check). Returns the configured row when
		# it matches, {} otherwise (same as before).
		await Engine.get_main_loop().process_frame
		if not match_by_id_row.is_empty() and String(match_by_id_row.get("id", "")) == match_id:
			return match_by_id_row.duplicate(true)
		return {}

	func call_cleanup_stale_matchmaking() -> Dictionary:
		return {"ok": true, "status": 200, "data": {}, "error": ""}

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

## FIRST sent message of a type, sent at or after `after_index` — the
## counterpart of _latest_sent_after, for pinning a NEW offerer's
## first offer before any other peer re-offers in the same window.
func _first_sent_after(msg_type: String, from_id: String, after_index: int) -> Dictionary:
	for i in range(after_index, _stub.sent.size()):
		var m: Dictionary = _stub.sent[i]
		if String(m.get("type", "")) == msg_type and String(m.get("from", "")) == from_id:
			return m
	return {}

## R3 storage checks, read defensively: on unfixed code the members
## do not exist at all, and a direct access would abort _run with a
## script error instead of failing the check cleanly (Object.get
## returns null for a missing property — no error, no abort).
func _stored_ice_count(net: Node, peer_id: int) -> int:
	var my_ice = net.get("_p2p_my_ice")
	if my_ice is Dictionary:
		return (my_ice.get(peer_id, []) as Array).size()
	return 0

func _stored_answer_sdp(net: Node, peer_id: int) -> String:
	var ans = net.get("_p2p_answer_sdp")
	if ans is Dictionary:
		return String(ans.get(peer_id, ""))
	return ""

## R4 candidate-type counts for a peer, read defensively: on unfixed
## code the member does not exist at all, and a direct access would
## abort _run — Object.get returns null, so the counts read as zero
## and the delta checks fail cleanly instead.
func _ice_counts(net: Node, peer_id: int) -> Dictionary:
	var types = net.get("_p2p_ice_types")
	if types is Dictionary and (types as Dictionary).has(peer_id):
		# Duplicate: the stored dict is mutated by later candidates,
		# so a "before" snapshot must be a copy, not a reference.
		return ((types as Dictionary).get(peer_id, {}) as Dictionary).duplicate()
	return {"host": 0, "srflx": 0, "relay": 0, "other": 0}

## V7 scale (2026-12-01, merge): the live-row fixture uses a timestamp
## relative to NOW — pick_match_row drops rows older than 10 min
## (Patch A), so the old hardcoded 2026-11-28 date read as stale and
## the t1 loser-tick checks failed. Same pattern as the scale worker's
## test_runner fixtures (commit 405a9e9). The row is the exact 18:36
## live shape; only its age is "just now", as the test intends.
static func _match_iso_now(offset_seconds: int) -> String:
	return Time.get_datetime_string_from_unix_time(int(Time.get_unix_time_from_system()) + offset_seconds, true).replace(" ", "T") + "+00:00"

func _live_row_dict() -> Dictionary:	# The exact 18:36 live row shape: group_id NULL, status waiting,
	# player_ids + players with stakes 100 each, seats 0/1. No "stake"
	# key — the matches.stake column is 0 and nothing reads it.
	return {"id": "031aa133-8ca8-4a0a-8e47-24966d82e1dc", "group_id": null,
		"mode": "2p", "table": 0, "player_ids": ["id-me", "id-opp"],
		"players": [{"id": "id-me", "name": "Bm", "level": 2, "stake": 100, "seat": 0},
			{"id": "id-opp", "name": "vishan", "level": 1, "stake": 100, "seat": 1}],
		"status": "waiting", "created_at": _match_iso_now(-120)}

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
	# (t4) The retry must re-send the SAME offer SDP on the SAME
	# connection — a fresh connection/offer deadlocks the mesh
	# (2026-11-30 probe: Godot 4.3 rejects a new ufrag on a
	# connection that already has a remote offer).
	var first_offer := _latest_sent("offer", "id-me")
	var winner_conn_before = winner._p2p_conns.get(2)
	# No answer arrives — the peer has not joined the channel yet.
	# Drive the connect watch past two retry intervals (2 s each).
	winner._p2p_poll_connections(2.1)
	await _frames(30)
	winner._p2p_poll_connections(2.1)
	await _frames(30)
	_check("ms t2: winner re-offers while the peer has not answered",
		_count_sent("offer", "id-me") >= 2,
		"offers=%d" % _count_sent("offer", "id-me"))
	var second_offer := _latest_sent("offer", "id-me")
	_check("ms t4: retry re-sends the SAME offer SDP (no fresh ufrag)",
		String(second_offer.get("sdp", "")) != ""
		and String(second_offer.get("sdp", "")) == String(first_offer.get("sdp", "")),
		"first_len=%d second_len=%d" % [String(first_offer.get("sdp", "")).length(), String(second_offer.get("sdp", "")).length()])
	_check("ms t4: retry keeps the SAME connection (no fresh conn built)",
		winner._p2p_conns.get(2) == winner_conn_before)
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
	# ---- (t5a) Re-deliver the SAME offer: harmless, and the peer
	# regenerates an answer (this is what heals a lost answer when
	# the retry re-sends the stored SDP — probed 2026-11-30).
	var answers_before_a := _count_sent("answer", "id-opp")
	_stub.broadcast_received.emit(offer)
	multiplayer.multiplayer_peer = late._mesh
	await _frames(30)
	_check("ms t5a: same offer re-applied regenerates an answer",
		_count_sent("answer", "id-opp") == answers_before_a + 1,
		"answers before=%d after=%d" % [answers_before_a, _count_sent("answer", "id-opp")])
	_check("ms t5a: same offer re-applied keeps the remote desc set",
		bool(late._p2p_remote_desc_set.get(1, false)))
	# ---- (t5b) A FRESH offer (the old-build retry behaviour — a new
	# ufrag) must REBUILD the answerer's connection instead of being
	# rejected ("Invalid ICE settings from remote SDP", probed).
	var late_conn_before = late._p2p_conns.get(1)
	var winner2: Node = NetClient.new()
	winner2.name = "NetWinner2"
	add_child(winner2)
	winner2._p2p_my_id = "id-me"
	var sent_before_w2 := _stub.sent.size()
	winner2.join_match(String(_live_row["id"]), _live_row)
	await _frames(10)
	multiplayer.multiplayer_peer = winner2._mesh
	await _frames(30)
	var fresh_offer := _first_sent_after("offer", "id-me", sent_before_w2)
	_check("ms t5b: second offerer makes a fresh offer (new ufrag)",
		not fresh_offer.is_empty() and String(fresh_offer.get("sdp", "")) != ""
		and String(fresh_offer.get("sdp", "")) != String(offer.get("sdp", "")),
		"fresh==first? %s" % str(String(fresh_offer.get("sdp", "")) == String(offer.get("sdp", ""))))
	var answers_before_b := _count_sent("answer", "id-opp")
	_stub.broadcast_received.emit(fresh_offer)
	multiplayer.multiplayer_peer = late._mesh
	await _frames(30)
	_check("ms t5b: fresh offer rebuilds the answerer connection",
		late._p2p_conns.get(1) != late_conn_before)
	_check("ms t5b: fresh offer applies on the rebuilt connection",
		bool(late._p2p_remote_desc_set.get(1, false)))
	_check("ms t5b: fresh offer gets a new answer",
		_count_sent("answer", "id-opp") > answers_before_b,
		"answers before=%d after=%d" % [answers_before_b, _count_sent("answer", "id-opp")])
	winner2._clear_p2p()
	winner2.queue_free()
	await _frames(2)
	# The answer the winner gets is the latest one (after the
	# re-applied offer + the fresh offer, both answered).
	answer = _latest_sent("answer", "id-opp")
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
	# ---- (t6) Re-deliver the SAME answer: ignored — the winner must
	# not reset its answered state (Godot 4.3 rejects a second remote
	# answer, "Unexpected remote answer description", probed).
	var offers_before_dup := _count_sent("offer", "id-me")
	_stub.broadcast_received.emit(answer)
	await _frames(10)
	_check("ms t6: duplicate answer is ignored (no new offer)",
		_count_sent("offer", "id-me") == offers_before_dup,
		"offers before=%d after=%d" % [offers_before_dup, _count_sent("offer", "id-me")])
	_check("ms t6: duplicate answer keeps the remote desc set",
		bool(winner._p2p_remote_desc_set.get(2, false)))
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
	# The t2 pair is done — tear it down so its _on_p2p_signal
	# cannot see the t9 messages (its late joiner would re-answer
	# them and pollute the t9 answer counts).
	winner._clear_p2p()
	winner.queue_free()
	late._clear_p2p()
	late.queue_free()
	await _frames(2)

	# ---- (t3) 2p payload carries your_seat (2026-11-30 seat-1 bug:
	# Bm, seat 1, saw his own name on both VS cards) ----
	var players_seat1 := [
		{"id": "id-opp", "name": "Damith Dinesha", "level": 1, "stake": 100, "seat": 0},
		{"id": "id-me", "name": "Bm Sirimanna", "level": 2, "stake": 100, "seat": 1}]
	var payload_seat1: Dictionary = NetClient.p2p_matched_payload(players_seat1, 1, "match-seat1")
	_check("ms t3: 2p payload carries your_seat=1",
		int(payload_seat1.get("your_seat", -1)) == 1,
		JSON.stringify(payload_seat1))
	_check("ms t3: 2p payload opponent is the seat-0 player for seat 1",
		String(payload_seat1.get("opponent", "")) == "Damith Dinesha")

	# ---- (t7) match-level watchdog (2026-11-30): a match whose mesh
	# is gone (or that keeps migrating) must fail at 20 s, never
	# stall on the VS screen with the coin pile showing and no game.
	var watch: Node = NetClient.new()
	watch.name = "NetWatch"
	add_child(watch)
	watch._p2p_my_id = "id-me"
	watch.join_match(String(_live_row["id"]), _live_row)
	await _frames(30)
	_check("ms t7: watchdog net joined the match",
		String(watch._p2p_match_id) == String(_live_row["id"]))
	# Simulate the mesh being torn down (a settle migration that
	# never completed): the per-connection timer cannot run without
	# a mesh, so only the watchdog can fail the match.
	var watch_mesh = watch._mesh
	watch._mesh = null
	for i in range(21):
		watch._process(1.0)
	_check("ms t7: watchdog fails the match at 20 s without a mesh",
		bool(watch._p2p_failed),
		"failed=%s match_id=%s" % [str(watch._p2p_failed), String(watch._p2p_match_id)])
	if watch_mesh != null:
		watch_mesh.close()
	watch.queue_free()
	await _frames(2)

	# ---- (t8) match-channel join rejection fails fast (2026-11-30):
	# a rejected join drops ALL signalling, so the match must fail
	# at once instead of sitting on the VS screen until the watchdog.
	var watch2: Node = NetClient.new()
	watch2.name = "NetWatch2"
	add_child(watch2)
	watch2._p2p_my_id = "id-me"
	watch2.join_match(String(_live_row["id"]), _live_row)
	await _frames(30)
	watch2._on_match_channel_failed("channel not found")
	_check("ms t8: rejected match channel fails the match fast",
		bool(watch2._p2p_failed))
	_check("ms t8: rejected match channel clears the match",
		String(watch2._p2p_match_id) == "")
	watch2.queue_free()
	await _frames(2)
	# A rejection with no match in progress (stale reply from an
	# earlier match) must be ignored, not fail a future search.
	var idle: Node = NetClient.new()
	idle.name = "NetIdle"
	add_child(idle)
	idle._on_match_channel_failed("stale")
	_check("ms t8: rejected channel with no match is ignored",
		not bool(idle._p2p_failed))
	idle.queue_free()
	await _frames(2)

	# ---- (t9) R3: the retry must re-send MY ICE candidates and MY
	# answer too — Broadcast only delivers to clients subscribed at
	# send time, so the first answer and the early (esp. late TURN
	# relay) candidates are lost exactly like the first offer was.
	_stub.sent.clear()
	_stub.poll_rows = []
	var ice_win: Node = NetClient.new()
	ice_win.name = "NetIceWin"
	add_child(ice_win)
	ice_win._p2p_my_id = "id-me"
	ice_win.join_match(String(_live_row["id"]), _live_row)
	await _frames(30)
	_check("ms t9: ice retry net joined the match",
		String(ice_win._p2p_match_id) == String(_live_row["id"]))
	# Drive one synthetic candidate through the real handler (the
	# sandbox may or may not gather a real one — the retry must
	# re-send whatever was stored; the 10.99.99.99 address marks
	# the synthetic one so a real loopback candidate cannot be
	# mistaken for it).
	var sent_before_drive := _stub.sent.size()
	ice_win._on_p2p_ice_created("0", 0, "candidate:9 1 udp 2122260223 10.99.99.99 59999 typ host", 2)
	var drove := false
	for i in range(sent_before_drive, _stub.sent.size()):
		var dm: Dictionary = _stub.sent[i]
		if String(dm.get("type", "")) == "ice" and String(dm.get("sdp", "")).contains("10.99.99.99"):
			drove = true
	_check("ms t9: ICE candidate is stored for the retry",
		_stored_ice_count(ice_win, 2) >= 1)
	_check("ms t9: ICE candidate is broadcast once on creation",
		drove,
		"ice sent total=%d" % _count_sent("ice", "id-me"))
	# The peer never got that candidate (sent before it joined).
	# One retry drive must re-send it.
	var sent_before_retry := _stub.sent.size()
	multiplayer.multiplayer_peer = ice_win._mesh
	ice_win._p2p_poll_connections(2.1)
	await _frames(30)
	var resent := false
	for i in range(sent_before_retry, _stub.sent.size()):
		var m: Dictionary = _stub.sent[i]
		if String(m.get("type", "")) == "ice" and String(m.get("from", "")) == "id-me" and String(m.get("sdp", "")).contains("10.99.99.99"):
			resent = true
	_check("ms t9: retry re-sends the stored ICE candidate",
		resent,
		"ice sent total=%d" % _count_sent("ice", "id-me"))
	# Answer retry (answerer side): the late joiner answers, the
	# offerer never receives it — the retry must re-send the answer.
	var ice_late: Node = NetClient.new()
	ice_late.name = "NetIceLate"
	add_child(ice_late)
	ice_late._p2p_my_id = "id-opp"
	ice_late.join_match(String(_live_row["id"]), _live_row)
	await _frames(10)
	var offer9 := _latest_sent("offer", "id-me")
	_stub.broadcast_received.emit(offer9)
	multiplayer.multiplayer_peer = ice_late._mesh
	await _frames(30)
	var first_answer := _latest_sent("answer", "id-opp")
	_check("ms t9: late joiner answers the offer",
		not first_answer.is_empty() and String(first_answer.get("sdp", "")) != "")
	_check("ms t9: answer is stored for the retry",
		_stored_answer_sdp(ice_late, 1) != "")
	var answers_before := _count_sent("answer", "id-opp")
	ice_late._p2p_poll_connections(2.1)
	await _frames(30)
	_check("ms t9: retry re-sends the stored answer",
		_count_sent("answer", "id-opp") >= answers_before + 1,
		"answers before=%d after=%d" % [answers_before, _count_sent("answer", "id-opp")])
	var resent_answer := _latest_sent("answer", "id-opp")
	_check("ms t9: re-sent answer is the SAME SDP",
		String(resent_answer.get("sdp", "")) == String(first_answer.get("sdp", "")))
	# A duplicate ICE candidate must not tear the connection down
	# (the retry re-sends candidates the peer may already have).
	var ice_msg := _latest_sent("ice", "id-me")
	_check("ms t9: an ICE message exists to re-deliver",
		not ice_msg.is_empty())
	if not ice_msg.is_empty():
		_stub.broadcast_received.emit(ice_msg)
		await _frames(10)
		_stub.broadcast_received.emit(ice_msg)
		await _frames(10)
	_check("ms t9: duplicate ICE candidate keeps the remote desc set",
		bool(ice_late._p2p_remote_desc_set.get(1, false)))
	ice_win._clear_p2p()
	ice_win.queue_free()
	ice_late._clear_p2p()
	ice_late.queue_free()
	await _frames(2)

	# ---- (t10) R3: the 20 s watchdog is a MATCH-level budget — a
	# settle migration must NOT give the match a fresh 20 s, or the
	# VS screen can stall forever with no toast.
	_stub.poll_rows = []
	var watch3: Node = NetClient.new()
	watch3.name = "NetWatch3"
	add_child(watch3)
	watch3._p2p_my_id = "id-me"
	watch3.join_match(String(_live_row["id"]), _live_row)
	await _frames(30)
	_check("ms t10: migration net joined the match",
		String(watch3._p2p_match_id) == String(_live_row["id"]))
	# 15 s elapse with no mesh progress.
	for i in range(15):
		watch3._process(1.0)
	_check("ms t10: no failure at 15 s",
		not bool(watch3._p2p_failed))
	# A settle migration, exactly as _p2p_settle_tick does it: flag,
	# tear down, re-join the (same) match.
	watch3._p2p_migrating = true
	watch3._clear_p2p()
	_check("ms t10: migration keeps the running watchdog total",
		watch3._p2p_match_watchdog_elapsed >= 15.0,
		"watchdog=%s" % str(watch3._p2p_match_watchdog_elapsed))
	watch3.join_match(String(_live_row["id"]), _live_row)
	await _frames(30)
	_check("ms t10: migration re-joined the match",
		String(watch3._p2p_match_id) == String(_live_row["id"]))
	# 5 more seconds — 20 s total in this match — must fail now.
	for i in range(5):
		watch3._process(1.0)
	_check("ms t10: watchdog fails at 20 s total across the migration",
		bool(watch3._p2p_failed),
		"failed=%s watchdog=%s" % [str(watch3._p2p_failed), str(watch3._p2p_match_watchdog_elapsed)])
	watch3.queue_free()
	await _frames(2)

	# ---- (t11) R3: a dropped Realtime socket must not strand the
	# match channel — the join is gone with the socket, so the flag
	# must reset or the re-opened socket never re-joins while
	# send_broadcast keeps returning true (silent signalling loss).
	var SupabaseScript: GDScript = load("res://scripts/supabase.gd")
	var sb11: Node = SupabaseScript.new()
	sb11.name = "SupabaseT11"
	add_child(sb11)
	# (a) disconnect_realtime resets the flag.
	sb11._ws_match_channel = "carrom-match-t11"
	sb11._ws_match_joined = true
	sb11.disconnect_realtime()
	_check("ms t11: disconnect_realtime resets the match join flag",
		not bool(sb11._ws_match_joined))
	# (b) the STATE_CLOSED branch of _process resets the flag too:
	# a fresh socket that was never connected is CLOSED, and
	# _ws_want=true makes _process take the close path.
	sb11._ws = WebSocketPeer.new()
	sb11._ws_want = true
	sb11._ws_match_channel = "carrom-match-t11"
	sb11._ws_match_joined = true
	sb11._process(0.1)
	_check("ms t11: socket close resets the match join flag",
		not bool(sb11._ws_match_joined))
	_check("ms t11: socket close clears the socket",
		sb11._ws == null)
	sb11.queue_free()
	await _frames(2)

	# ---- (t12) R4: the 2026-11-30 phone stalls — pairing works, the
	# VS screen shows, the board never opens, and the game could not
	# say why. Three defects plus the diagnostics that make the next
	# phone test decisive.
	# (t12a) Stub detection: without the webrtc-native plugin,
	# ClassDB.instantiate("WebRTCPeerConnection") returns a
	# WebRTCPeerConnectionExtension STUB whose methods return OK but
	# do nothing — no SDP, no ICE, state stays NEW (proven with the
	# ice/mesh probes in an un-imported worktree). The old
	# webrtc_available() (class_exists only) returned true for the
	# stub, so every guard passed and the phone stalled silently
	# for 20 s. The new check must agree with the actual class.
	var probe_conn = ClassDB.instantiate("WebRTCPeerConnection")
	var impl_class := String(probe_conn.get_class()) if probe_conn != null else ""
	_check("ms t12a: webrtc_available agrees with the real impl class",
		NetClient.webrtc_available() == (impl_class != "" and impl_class != "WebRTCPeerConnectionExtension"),
		"available=%s impl=%s" % [str(NetClient.webrtc_available()), impl_class])
	# The pure helper, reached defensively (Callable.is_valid is
	# false on unfixed code — no abort, the check fails cleanly).
	var is_real_call := Callable(NetClient.new(), "webrtc_impl_is_real")
	_check("ms t12a: webrtc_impl_is_real exists",
		is_real_call.is_valid())
	if is_real_call.is_valid():
		_check("ms t12a: stub class is not a real impl",
			is_real_call.call("WebRTCPeerConnectionExtension") == false)
		_check("ms t12a: real impl class is a real impl",
			is_real_call.call("WebRTCLibPeerConnection") == true)
		_check("ms t12a: empty class name is not a real impl",
			is_real_call.call("") == false)

	# (t12b) ICE arriving before the remote description must be
	# BUFFERED, not dropped. The old code appended to a fresh
	# temporary array from .get(peer_id, []) when the key was
	# missing, so the candidate vanished silently. The answerer
	# (seat 1) has no connection for peer 1 until the offer
	# arrives, so an early ICE message from the offerer is the
	# exact case.
	_stub.sent.clear()
	_stub.poll_rows = []
	var buf: Node = NetClient.new()
	buf.name = "NetBuf"
	add_child(buf)
	buf._p2p_my_id = "id-opp"
	buf.join_match(String(_live_row["id"]), _live_row)
	await _frames(10)
	_check("ms t12b: answerer joined the match",
		String(buf._p2p_match_id) == String(_live_row["id"]))
	_check("ms t12b: answerer has no connection for peer 1 yet",
		not (buf._p2p_conns as Dictionary).has(1))
	_stub.broadcast_received.emit({"type": "ice", "from": "id-me", "mid": "0", "index": 0, "sdp": "candidate:7 1 udp 2122260223 10.88.88.88 59998 typ host"})
	await _frames(5)
	var pending_buf = buf.get("_p2p_pending_ice")
	var buffered := 0
	if pending_buf is Dictionary and (pending_buf as Dictionary).has(1):
		buffered = ((pending_buf as Dictionary).get(1, []) as Array).size()
	_check("ms t12b: early ICE is buffered, not dropped",
		buffered >= 1,
		"buffered=%d" % buffered)
	buf._clear_p2p()
	buf.queue_free()
	await _frames(2)

	# (t12c) ICE candidate types are counted and summarised for the
	# failure toast — the one fact the phone stalls never reported.
	# The live plugin gathers REAL host candidates in this sandbox
	# too, so the checks assert DELTAS over whatever is already
	# counted, never absolute totals.
	_stub.sent.clear()
	_stub.poll_rows = []
	var ice_sum: Node = NetClient.new()
	ice_sum.name = "NetIceSum"
	add_child(ice_sum)
	ice_sum._p2p_my_id = "id-me"
	ice_sum.join_match(String(_live_row["id"]), _live_row)
	await _frames(10)
	var sum_call := Callable(ice_sum, "p2p_ice_summary")
	_check("ms t12c: p2p_ice_summary exists",
		sum_call.is_valid())
	# The empty case, on a net that never joined a match (no
	# connection, no gathering at all).
	var fresh_sum: Node = NetClient.new()
	fresh_sum.name = "NetFreshSum"
	add_child(fresh_sum)
	var fresh_call := Callable(fresh_sum, "p2p_ice_summary")
	if fresh_call.is_valid():
		_check("ms t12c: summary is 'no candidates yet' before gathering",
			String(fresh_call.call()) == "no candidates yet",
			"summary=%s" % String(fresh_call.call()))
	fresh_sum.queue_free()
	await _frames(2)
	if sum_call.is_valid():
		var before := _ice_counts(ice_sum, 2)
		ice_sum._on_p2p_ice_created("0", 0, "candidate:1 1 udp 2122260223 10.1.1.1 50000 typ host", 2)
		ice_sum._on_p2p_ice_created("0", 0, "candidate:2 1 udp 2122260223 10.1.1.2 50001 typ host", 2)
		ice_sum._on_p2p_ice_created("0", 0, "candidate:3 1 udp 41885439 203.0.113.5 60000 typ srflx raddr 10.1.1.1 rport 50000", 2)
		ice_sum._on_p2p_ice_created("0", 0, "candidate:4 1 udp 41885439 198.51.100.9 60001 typ relay raddr 203.0.113.5 rport 60000", 2)
		var after := _ice_counts(ice_sum, 2)
		_check("ms t12c: summary counts +2 host",
			int(after.get("host", 0)) == int(before.get("host", 0)) + 2,
			"before=%s after=%s" % [JSON.stringify(before), JSON.stringify(after)])
		_check("ms t12c: summary counts +1 srflx",
			int(after.get("srflx", 0)) == int(before.get("srflx", 0)) + 1)
		_check("ms t12c: summary counts +1 relay",
			int(after.get("relay", 0)) == int(before.get("relay", 0)) + 1)
		_check("ms t12c: summary string reflects the counts",
			String(sum_call.call()) == "host %d, srflx %d, relay %d" % [int(after.get("host", 0)), int(after.get("srflx", 0)), int(after.get("relay", 0))],
			"summary=%s" % String(sum_call.call()))
		var type_call := Callable(NetClient.new(), "ice_candidate_type")
		_check("ms t12c: ice_candidate_type exists",
			type_call.is_valid())
		if type_call.is_valid():
			_check("ms t12c: ICE type classifier spots a relay",
				String(type_call.call("candidate:4 1 udp 41885439 198.51.100.9 60001 typ relay raddr 203.0.113.5 rport 60000")) == "relay")
			_check("ms t12c: ICE type classifier spots a host",
				String(type_call.call("candidate:1 1 udp 2122260223 10.1.1.1 50000 typ host")) == "host")
	ice_sum._clear_p2p()
	ice_sum.queue_free()
	await _frames(2)

	# (t12d) The 20 s watchdog toast carries the ICE summary, so the
	# next phone test reports the layer that failed instead of
	# "still stalls".
	_stub.sent.clear()
	_stub.poll_rows = []
	_fail_msgs.clear()
	var fail_net: Node = NetClient.new()
	fail_net.name = "NetFailMsg"
	add_child(fail_net)
	fail_net._p2p_my_id = "id-me"
	fail_net.queue_failed.connect(_on_fail_capture)
	fail_net.join_match(String(_live_row["id"]), _live_row)
	await _frames(30)
	_check("ms t12d: watchdog net joined the match",
		String(fail_net._p2p_match_id) == String(_live_row["id"]))
	# A RELAY synthetic: the sandbox never gathers a real relay
	# candidate (UDP blocked, no TURN), so "relay 1" is exact.
	fail_net._on_p2p_ice_created("0", 0, "candidate:4 1 udp 41885439 198.51.100.9 60001 typ relay raddr 203.0.113.5 rport 60000", 2)
	for i in range(21):
		fail_net._process(1.0)
	_check("ms t12d: watchdog fails the match at 20 s",
		bool(fail_net._p2p_failed))
	var fail_text := String(_fail_msgs[0]) if not _fail_msgs.is_empty() else ""
	_check("ms t12d: watchdog toast carries the ICE summary",
		fail_text.contains("relay 1"),
		"toast=%s" % fail_text)
	fail_net.queue_free()
	await _frames(2)

	# ---- (t13) V6 PAIRING (2026-12-01): the Dec 1 retest sat on the
	# VS "Searching" screen for ~24 min with no toast and no way out
	# — both phones searching, neither ever seeing the other. The
	# v2->v5 code diff touches nothing in queue entry / find_match /
	# Main / VS / SQL (only post-match WebRTC + board gestures), and
	# every KNOWN failure in that path already fails loud (queue
	# insert failure, webrtc fail-fast, 20 s mesh watchdog all emit
	# queue_failed -> Main closes the VS screen + toast). What the
	# path lacked was a BOUND on a search that never matches and any
	# surfacing of find_match's own error text — so a search that
	# cannot pair (stake check deleting a row every tick, RPC
	# errors, level gap) spun forever, silently.
	# (t13a) The pure helpers exist and classify correctly. Reached
	# defensively (Callable.is_valid is false on unfixed code — no
	# abort, the checks fail cleanly instead).
	var NetScript: GDScript = load("res://scripts/net_client.gd")
	var net_consts: Dictionary = NetScript.get_script_constant_map()
	_check("ms t13a: P2P_SEARCH_TIMEOUT is 120 s",
		float(net_consts.get("P2P_SEARCH_TIMEOUT", -1)) == 120.0,
		"consts=%s" % JSON.stringify(net_consts))
	var fme_call := Callable(NetClient.new(), "find_match_error")
	_check("ms t13a: find_match_error exists",
		fme_call.is_valid())
	if fme_call.is_valid():
		_check("ms t13a: matched=true has no error to surface",
			String(fme_call.call({"matched": true, "match_id": "m1", "error": "x"})) == "")
		_check("ms t13a: matched=false with no error is silent (no opponent yet)",
			String(fme_call.call({"matched": false})) == "")
		_check("ms t13a: not-in-queue error is the self-heal's job, not a notice",
			String(fme_call.call({"matched": false, "error": "You are not in the queue."})) == "")
		_check("ms t13a: stake error is surfaced",
			String(fme_call.call({"matched": false, "error": "A player staked more coins than they own."})) == "A player staked more coins than they own.")
		_check("ms t13a: null error is silent, never a String(null) abort",
			String(fme_call.call({"matched": false, "error": null})) == "")
	var sto_call := Callable(NetClient.new(), "search_timed_out")
	_check("ms t13a: search_timed_out exists",
		sto_call.is_valid())
	if sto_call.is_valid():
		_check("ms t13a: 119.9 s has not timed out",
			bool(sto_call.call(119.9)) == false)
		_check("ms t13a: 120.0 s has timed out",
			bool(sto_call.call(120.0)) == true)
		_check("ms t13a: custom timeout bound is honoured",
			bool(sto_call.call(60.0, 60.0)) == true and bool(sto_call.call(59.9, 60.0)) == false)

	# (t13b) A random search that never matches ENDS at 120 s: the
	# failure is surfaced (queue_failed "No opponent found…") and
	# the search stops — the VS screen can never trap the player
	# forever again. Driven from 119 s so the check is fast.
	_stub.sent.clear()
	_stub.poll_rows = []
	_stub.find_match_res = {"ok": true, "status": 200, "data": {"matched": false}}
	_stub.queue_delete_calls.clear()
	_fail_msgs.clear()
	var tout: Node = NetClient.new()
	tout.name = "NetTimeout"
	add_child(tout)
	tout._p2p_my_id = "id-me"
	tout._p2p_searching = true
	tout._p2p_search_starting = false
	tout._p2p_search = {"name": "Bm", "level": 2, "table": 0, "stake": 100, "mode": "2p", "strict": false}
	tout._p2p_search_elapsed = 119.0
	tout._p2p_poll_accum = 0.0
	tout.queue_failed.connect(_on_fail_capture)
	tout._process(0.5)
	_check("ms t13b: no failure at 119.5 s",
		not bool(tout._p2p_failed) and bool(tout._p2p_searching))
	tout._process(0.5)
	_check("ms t13b: search fails at 120 s",
		bool(tout._p2p_failed),
		"failed=%s searching=%s" % [str(tout._p2p_failed), str(tout._p2p_searching)])
	_check("ms t13b: search stops polling at the timeout",
		not bool(tout._p2p_searching))
	var tout_text := String(_fail_msgs[0]) if not _fail_msgs.is_empty() else ""
	_check("ms t13b: timeout toast says no opponent was found",
		tout_text.contains("No opponent found"),
		"toast=%s" % tout_text)
	_check("ms t13b: timeout deletes the queue row",
		_stub.queue_delete_calls.has("id-me"),
		"deletes=%s" % JSON.stringify(_stub.queue_delete_calls))
	tout.queue_free()
	await _frames(2)

	# (t13c) find_match's own error is SURFACED, not swallowed: the
	# stake-check error toasts once (match_notice, search keeps
	# polling — the bad row may be the opponent's), never spams, and
	# never fails the search outright on that tick.
	_stub.sent.clear()
	_stub.poll_rows = []
	_stub.queue_insert_calls.clear()
	_stub.find_match_res = {"ok": true, "status": 200,
		"data": {"matched": false, "error": "A player staked more coins than they own."}}
	_fail_msgs.clear()
	_notice_msgs.clear()
	var serr: Node = NetClient.new()
	serr.name = "NetStakeErr"
	add_child(serr)
	serr._p2p_my_id = "id-me"
	serr._p2p_searching = true
	serr._p2p_search = {"name": "Bm", "level": 2, "table": 0, "stake": 100, "mode": "2p", "strict": false}
	serr._p2p_widened = false
	serr.match_notice.connect(_on_notice_capture)
	serr.queue_failed.connect(_on_fail_capture)
	serr._p2p_tick()
	await _frames(10)
	_check("ms t13c: stake error is toasted once",
		_notice_msgs.size() == 1 and String(_notice_msgs[0]).contains("staked more coins"),
		"notices=%s" % JSON.stringify(_notice_msgs))
	_check("ms t13c: stake error does NOT fail the search",
		bool(serr._p2p_searching) and _fail_msgs.is_empty())
	_check("ms t13c: stake error does NOT blindly re-queue on that tick",
		_stub.queue_insert_calls.is_empty(),
		"queue_insert calls=%d" % _stub.queue_insert_calls.size())
	serr._p2p_tick()
	await _frames(10)
	_check("ms t13c: same stake error does not toast-spam on the next tick",
		_notice_msgs.size() == 1,
		"notices=%d" % _notice_msgs.size())
	serr._clear_p2p()
	serr.queue_free()
	await _frames(2)

	# (t13d) Queue insert with no Supabase client at all fails LOUD:
	# the old bare `return false` left the search starting and the
	# VS screen on "Searching" forever with no toast. A bare node
	# (never added to the tree) has no _sb(), so it is the exact case.
	_fail_msgs.clear()
	var bare: Node = NetClient.new()
	bare._p2p_search_starting = true
	bare.queue_failed.connect(_on_fail_capture)
	var bare_ok: bool = await bare._queue_insert_async("Bm", 1, 0, 100, "2p")
	_check("ms t13d: queue insert with no client returns false",
		bare_ok == false)
	_check("ms t13d: queue insert with no client emits queue_failed",
		not _fail_msgs.is_empty() and String(_fail_msgs[0]).contains("matchmaking queue"),
		"fails=%s" % JSON.stringify(_fail_msgs))
	_check("ms t13d: queue insert with no client clears the starting flag",
		not bool(bare._p2p_search_starting))
	bare.queue_free()
	await _frames(2)

	# ---- (t14) V6 PAIRING coin loss (2026-12-01): Sulaga lost 800
	# coins (1000 -> 200) with 5 wins, 0 online wins and NO match
	# rows today. The only coin deduction in the game is
	# _lock_entry_stake (match.gd): setup() deducts the stake the
	# moment a MatchScreen is built (online OR tour), and the ONLY
	# refund/credit paths live inside _show_result — so a staked
	# match that never reaches a result (app killed mid-match) loses
	# the stake with no record. Online locks need a match row (none
	# today), so the 8x100 came from tour matches abandoned mid-match
	# (the same unexplained 100/player loss from the Nov 28 stake
	# tests). The fix mirrors the F9 pending_pot pattern: the lock
	# records Save.pending_stake, the result clears it, and a launch
	# refunds any stake left over from an unfinished match.
	# Snapshot the real Save (scene tests share the developer save —
	# the coin_loop test does the same snapshot/restore) so t14 never
	# changes it. pending_stake is read defensively (Object.get
	# returns null on unfixed code — no abort, the checks fail
	# cleanly instead).
	var sv_coins := Save.coins
	var sv_xp := Save.xp
	var sv_played := Save.matches_played
	var sv_won := Save.matches_won
	var sv_solo := Save.solo_wins
	var sv_online := Save.online_wins
	var sv_tour := Save.tour_wins
	var sv_streak := Save.win_streak
	var sv_pocketed := Save.total_coins_pocketed
	var sv_mp := Save.match_points
	var sv_draws := Save.online_draws
	var sv_inter := Save.interstitial_counter
	var sv_pot := Save.pending_pot
	var sv_stake := _save_pending_stake()
	var rec_call := Callable(Save, "recover_pending_stake")
	_check("ms t14a: recover_pending_stake exists",
		rec_call.is_valid())
	if rec_call.is_valid():
		Save.pending_stake = 0
		Save.coins = 1000
		Save.save()
		# (t14a) Recovery is a no-op when nothing is held.
		_check("ms t14a: recovery refunds 0 when nothing is held",
			int(rec_call.call()) == 0 and Save.coins == 1000 and _save_pending_stake() == 0)
		# (t14b) A tour setup LOCKS the stake and RECORDS it: the exact
		# Dec 1 shape — coins drop at setup, before any shot is taken.
		# A bare screen (never added — setup runs before _ready in
		# production, and _update_hud early-returns pre-ready).
		var lock_screen := MatchScreen.new()
		lock_screen.setup("tour", 3, 0, "BOT", 1, null, -1, 100, 100, false)
		_check("ms t14b: tour setup locks the 100 stake at once",
			Save.coins == 900,
			"coins=%d" % Save.coins)
		_check("ms t14b: tour setup records the unsettled stake",
			_save_pending_stake() == 100,
			"pending_stake=%d" % _save_pending_stake())
		# The match is abandoned without a result (app killed): free the
		# screen — _show_result never runs, so the stake stays held.
		lock_screen.queue_free()
		await _frames(2)
		_check("ms t14b: abandoned match keeps the stake held (the bug)",
			Save.coins == 900 and _save_pending_stake() == 100)
		# (t14c) The next launch recovers it: the killed match's stake
		# comes back in full, exactly once.
		_check("ms t14c: recovery refunds the killed-match stake",
			int(rec_call.call()) == 100 and Save.coins == 1000 and _save_pending_stake() == 0,
			"coins=%d pending=%d" % [Save.coins, _save_pending_stake()])
		_check("ms t14c: recovery is a no-op the second time (no double refund)",
			int(rec_call.call()) == 0 and Save.coins == 1000)
		# (t14d) A match that DOES finish clears the record: lock again,
		# then drive the loss path on a real added screen — the stake is
		# settled (lost), so no recovery may fire afterwards.
		var fin := MatchScreen.new()
		add_child(fin)
		await _frames(5)
		fin.setup("tour", 3, 0, "BOT", 1, null, -1, 100, 100, false)
		_check("ms t14d: second tour setup locks again",
			Save.coins == 900 and _save_pending_stake() == 100,
			"coins=%d pending=%d" % [Save.coins, _save_pending_stake()])
		Save.interstitial_counter = 1 # after +1: 2 % 3 != 0, no interstitial here
		fin.rules_state["over"] = true
		fin.rules_state["winner"] = 1 # opponent seat wins -> loss path
		fin._show_result()
		await _frames(3)
		_check("ms t14d: finished match clears the unsettled stake",
			_save_pending_stake() == 0,
			"pending=%d" % _save_pending_stake())
		_check("ms t14d: finished match does not refund the lost stake",
			Save.coins == 900,
			"coins=%d" % Save.coins)
		_check("ms t14d: no recovery after a settled match",
			int(rec_call.call()) == 0 and Save.coins == 900)
		fin.queue_free()
		await _frames(2)
	# Restore the developer save exactly.
	Save.coins = sv_coins
	Save.xp = sv_xp
	Save.matches_played = sv_played
	Save.matches_won = sv_won
	Save.solo_wins = sv_solo
	Save.online_wins = sv_online
	Save.tour_wins = sv_tour
	Save.win_streak = sv_streak
	Save.total_coins_pocketed = sv_pocketed
	Save.match_points = sv_mp
	Save.online_draws = sv_draws
	Save.interstitial_counter = sv_inter
	Save.pending_pot = sv_pot
	if rec_call.is_valid():
		Save.pending_stake = sv_stake
	Save.save()

	# ---- (t15) Cancel-during-search: queue row deleted, state clean ----
	var c1: Node = NetClient.new()
	c1.name = "NetCancelSearch"
	add_child(c1)
	c1._p2p_my_id = "id-me"
	c1._p2p_searching = true
	_stub.queue_delete_calls.clear()
	var epoch_before: Variant = c1.get("_p2p_epoch")
	c1.cancel_p2p_search()
	_check("ms t15: cancel-during-search deletes the queue row",
		_stub.queue_delete_calls == ["id-me"],
		"deletes=%s" % str(_stub.queue_delete_calls))
	_check("ms t15: cancel-during-search stops the search",
		not bool(c1._p2p_searching) and not c1.is_p2p_searching())
	_check("ms t15: cancel-during-search leaves no match behind",
		String(c1._p2p_match_id) == "")
	_check("ms t15: cancel bumps the epoch (stale joins abort)",
		epoch_before != null and int(c1.get("_p2p_epoch")) == int(epoch_before) + 1,
		"epoch=%s" % str(c1.get("_p2p_epoch")))
	c1.queue_free()
	await _frames(2)

	# ---- (t16) Cancel-after-match-found: peer told, row expired
	# (VS path), a join in flight at cancel + a late connect must NOT
	# open the board ----
	_stub.sent.clear()
	_stub.expire_calls.clear()
	_stub.queue_delete_calls.clear()
	_matched_count = 0
	var c2: Node = NetClient.new()
	c2.name = "NetCancelFound"
	add_child(c2)
	c2._p2p_my_id = "id-me"
	if c2.has_signal("match_found"):
		c2.match_found.connect(_on_match_found.bind(c2))
	if c2.has_signal("matched"):
		c2.matched.connect(_on_matched_capture)
	c2.join_match(String(_live_row["id"]), _live_row)
	await _frames(30)
	_check("ms t16: cancel-after-found setup joined the match",
		String(c2._p2p_match_id) == String(_live_row["id"]),
		"match_id=%s" % String(c2._p2p_match_id))
	_matched_count = 0
	# The VS cancel path (expire_match_row=true): the matches row is
	# expired, exactly like Main._cancel_vs_search does it.
	c2.cancel_p2p_search(true)
	_check("ms t16: cancel-after-found sends a bye to the peer",
		_count_sent("bye", "id-me") >= 1,
		"byes=%d" % _count_sent("bye", "id-me"))
	_check("ms t16: cancel-after-found expires the match row",
		_stub.expire_calls.has(String(_live_row["id"])),
		"expires=%s" % str(_stub.expire_calls))
	_check("ms t16: cancel-after-found deletes the queue row",
		_stub.queue_delete_calls.has("id-me"),
		"deletes=%s" % str(_stub.queue_delete_calls))
	_check("ms t16: cancel-after-found tears the mesh down",
		String(c2._p2p_match_id) == "" and c2._mesh == null,
		"match_id=%s mesh=%s" % [String(c2._p2p_match_id), str(c2._mesh)])
	# The race that must lose: a join that STARTED before the cancel
	# (its row fetch in flight) must abort when the fetch returns.
	# A brand-new explicit join after a cancel is a new attempt and
	# is allowed (epoch model) — the mock test's cancel -> direct
	# join_match of a formed invite match relies on that.
	var c4: Node = NetClient.new()
	c4.name = "NetCancelRace"
	add_child(c4)
	c4._p2p_my_id = "id-me"
	_stub.match_by_id_row = _live_row
	# Start the join, then cancel while its row fetch is in flight.
	# A direct call without await is a script error in GDScript 4.3,
	# so both go through call_deferred: deferred calls run in queue
	# order in the same idle phase — the join starts and suspends at
	# its one-frame fetch, then the cancel lands in the same frame,
	# before the fetch returns.
	c4.call_deferred("join_match", String(_live_row["id"]))
	c4.call_deferred("cancel_p2p_search", true)
	await _frames(10)
	_check("ms t16: join in flight at cancel aborts — no mesh",
		String(c4._p2p_match_id) == "" and c4._mesh == null,
		"match_id=%s mesh=%s" % [String(c4._p2p_match_id), str(c4._mesh)])
	_stub.match_by_id_row = {}
	c4.queue_free()
	await _frames(2)
	c2._p2p_maybe_connected()
	_check("ms t16: late mesh connect after cancel emits no matched",
		_matched_count == 0, "matched=%d" % _matched_count)
	c2.queue_free()
	await _frames(2)

	# ---- (t17) Search-again-after-cancel: a fresh search works ----
	_stub.find_match_res = {"ok": true, "status": 200, "data": {"matched": false}}
	_stub.poll_rows = []
	_stub.user_id = "id-me"
	_stub.queue_insert_calls.clear()
	_stub.queue_delete_calls.clear()
	var c3: Node = NetClient.new()
	c3.name = "NetCancelResearch"
	add_child(c3)
	c3._p2p_my_id = "id-me"
	c3.start_p2p_search("Bm", 2, 0, 100, "2p")
	await _frames(10)
	_check("ms t17: fresh search after cancel starts searching",
		bool(c3._p2p_searching), "searching=%s" % str(c3._p2p_searching))
	_check("ms t17: fresh search re-inserts the queue row",
		not _stub.queue_insert_calls.is_empty(),
		"inserts=%d" % _stub.queue_insert_calls.size())
	var epoch_after_start: Variant = c3.get("_p2p_epoch")
	_check("ms t17: fresh search starts a new epoch",
		epoch_after_start != null and int(epoch_after_start) >= 1,
		"epoch=%s" % str(epoch_after_start))
	c3.cancel_p2p_search()
	var epoch_cancelled: Variant = c3.get("_p2p_epoch")
	_check("ms t17: second cancel deletes the queue row again",
		_stub.queue_delete_calls.has("id-me"),
		"deletes=%s" % str(_stub.queue_delete_calls))
	_stub.queue_insert_calls.clear()
	c3.start_p2p_search("Bm", 2, 0, 100, "2p")
	await _frames(10)
	_check("ms t17: second fresh search after cancel works too",
		bool(c3._p2p_searching) and not _stub.queue_insert_calls.is_empty(),
		"searching=%s inserts=%d" % [str(c3._p2p_searching), _stub.queue_insert_calls.size()])
	# A join carrying the cancelled search's epoch is refused, even
	# though the match row itself is still joinable.
	var stale_refused := false
	if epoch_cancelled != null:
		var joined_stale: bool = await c3.join_match(String(_live_row["id"]), _live_row, int(epoch_cancelled))
		stale_refused = not joined_stale and String(c3._p2p_match_id) == ""
	_check("ms t17: join with the cancelled search's epoch is refused",
		stale_refused,
		"match_id=%s" % String(c3._p2p_match_id))
	c3.cancel_p2p_search()
	c3.queue_free()
	await _frames(2)
	_finish()

## Save.pending_stake, read defensively: -1 when the field does not
## exist (unfixed code) — Object.get returns null for a missing
## property instead of aborting the run.
func _save_pending_stake() -> int:
	var v = Save.get("pending_stake")
	if v == null:
		return -1
	return int(v)

func _finish() -> void:
	if _done:
		return
	_done = true
	print("=== %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
