extends Node

## v10-social test (2026-12-03). Covers the two v10-social features:
##   (1) QUICK-CHAT SENDING: a tapped line travels over the relay
##       (mock relay: sender's last_sent delivered to the receiver's
##       _handle_remote_message) and renders as a speech bubble near
##       the opponent's side on the receiver's board; chat never
##       changes game state; sends are rate-limited to one per 2 s;
##       only the 6 lines + 8 symbols are ever sent or rendered.
##   (2) ADD-FRIEND THAT WORKS: the Winner screen's add-friend badge
##       sends a real friend request (mock friends server shared by
##       two Friends nodes); the Friends tab lists friends + pending
##       requests with accept/decline; a missing server side fails
##       plainly with no crash and no fake success.
## The friends server side (supabase/migrations/2026-12-03-friends.sql)
## is NOT applied live yet, so the live path is covered by the mock
## here and by the graceful-missing test below; two-phone verification
## still needs the user's phones (see the worker report).
## Run: godot --headless --path . res://tests/v10_social_test.tscn
## Exit 0 = all pass, 1 = any fail.

const USER_A := "uid-ana"
const USER_B := "uid-bee"
const NAME_A := "Ana"
const NAME_B := "Bee"

var _passed := 0
var _failed := 0
var _done := false
var _wait := 0.0
var _save0 := {}
var _friends0 := {}
var _supabase_configured := false

# Mock relay capture: texts received via Net.chat_received.
var _chat_b: Array = []
var _chat_a: Array = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_save0 = {"name": Save.player_name, "account_id": Save.account_id,
		"friends_cache": Save.friends_cache.duplicate(true),
		"coins": Save.coins, "matches_played": Save.matches_played,
		"matches_won": Save.matches_won, "win_streak": Save.win_streak,
		"best_win_streak": Save.best_win_streak,
		"total_match_winnings": Save.total_match_winnings,
		"xp": Save.xp, "tutorial_seen": Save.tutorial_seen}
	_friends0 = {"incoming": Friends.incoming.duplicate(),
		"outgoing": Friends.outgoing.duplicate(),
		"friends_list": Friends.friends_list.duplicate(true),
		"req_in": Friends.friend_requests_incoming.duplicate(true),
		"req_out": Friends.friend_requests_outgoing.duplicate(true),
		"available": Friends.friends_available, "error": Friends.friends_error}
	_supabase_configured = Supabase.configured
	Save.player_name = NAME_A
	Save.account_id = USER_A
	Save.friends_cache = []
	Friends.friends_list = []
	Friends.friend_requests_incoming = []
	Friends.friend_requests_outgoing = []
	Friends.friends_available = true
	Friends.friends_error = ""
	_run()

func _process(delta: float) -> void:
	if _done:
		return
	_wait += delta
	if _wait > 120.0:
		print("[V10SocialTest] TIMEOUT")
		_failed += 1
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
	Save.player_name = String(_save0["name"])
	Save.account_id = String(_save0["account_id"])
	Save.friends_cache = _save0["friends_cache"]
	Save.coins = int(_save0["coins"])
	Save.matches_played = int(_save0["matches_played"])
	Save.matches_won = int(_save0["matches_won"])
	Save.win_streak = int(_save0["win_streak"])
	Save.best_win_streak = int(_save0["best_win_streak"])
	Save.total_match_winnings = int(_save0["total_match_winnings"])
	Save.xp = int(_save0["xp"])
	Save.tutorial_seen = bool(_save0["tutorial_seen"])
	Save.save()
	Friends.incoming = _friends0["incoming"]
	Friends.outgoing = _friends0["outgoing"]
	Friends.friends_list = _friends0["friends_list"]
	Friends.friend_requests_incoming = _friends0["req_in"]
	Friends.friend_requests_outgoing = _friends0["req_out"]
	Friends.friends_available = bool(_friends0["available"])
	Friends.friends_error = String(_friends0["error"])
	Supabase.configured = _supabase_configured
	_done = true
	print("=== v10_social: %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)

# ---------------------------------------------------------------- harness

## Shared in-memory friends server: the two fake Supabase clients
## (one per Friends node) talk to the same rows, like two phones
## talking to the one live database. Mirrors the SQL RPC rules.
class FakeFriendServer:
	var rows: Array = []
	var users := {}
	var _n := 0

	func send(from_id: String, from_name: String, to_id: String) -> Dictionary:
		if from_id == to_id:
			return {"ok": true, "status": 200,
				"data": {"ok": false, "error": "You cannot add yourself as a friend."}, "error": ""}
		if not users.has(to_id):
			return {"ok": true, "status": 200,
				"data": {"ok": false, "error": "That player could not be found."}, "error": ""}
		for r in rows:
			var pair := (String(r["requester_id"]) == from_id and String(r["addressee_id"]) == to_id) \
				or (String(r["requester_id"]) == to_id and String(r["addressee_id"]) == from_id)
			if pair and String(r["status"]) == "accepted":
				return {"ok": true, "status": 200,
					"data": {"ok": false, "error": "You are already friends with " + String(users[to_id]) + "."}, "error": ""}
		for r in rows:
			if String(r["requester_id"]) == from_id and String(r["addressee_id"]) == to_id and String(r["status"]) == "pending":
				return {"ok": true, "status": 200,
					"data": {"ok": false, "error": "You already sent " + String(users[to_id]) + " a friend request."}, "error": ""}
		for r in rows:
			if String(r["requester_id"]) == to_id and String(r["addressee_id"]) == from_id and String(r["status"]) == "pending":
				return {"ok": true, "status": 200,
					"data": {"ok": false, "error": String(users[to_id]) + " already sent you a friend request — accept it from your Friends tab."}, "error": ""}
		_n += 1
		var row := {"id": "req-%d" % _n, "requester_id": from_id, "addressee_id": to_id,
			"requester_name": from_name, "addressee_name": String(users[to_id]), "status": "pending"}
		rows.append(row)
		return {"ok": true, "status": 200,
			"data": {"ok": true, "request_id": row["id"], "to_name": String(users[to_id])}, "error": ""}

	func respond(request_id: String, accept: bool, me: String) -> Dictionary:
		for r in rows:
			if String(r["id"]) == request_id:
				if String(r["addressee_id"]) != me:
					return {"ok": true, "status": 200,
						"data": {"ok": false, "error": "Only the player who received the request can answer it."}, "error": ""}
				if String(r["status"]) != "pending":
					return {"ok": true, "status": 200,
						"data": {"ok": false, "error": "That request was already answered."}, "error": ""}
				r["status"] = "accepted" if accept else "declined"
				return {"ok": true, "status": 200,
					"data": {"ok": true, "status": String(r["status"]),
						"friend_id": String(r["requester_id"]),
						"friend_name": String(r["requester_name"])}, "error": ""}
		return {"ok": true, "status": 200,
			"data": {"ok": false, "error": "That friend request is gone."}, "error": ""}

	func list_requests(my_id: String) -> Dictionary:
		var out: Array = []
		for r in rows:
			if String(r["status"]) == "pending" and (String(r["requester_id"]) == my_id or String(r["addressee_id"]) == my_id):
				out.append(r)
		return {"ok": true, "status": 200, "data": out, "error": ""}

	func list_friends(my_id: String) -> Dictionary:
		var out: Array = []
		for r in rows:
			if String(r["status"]) == "accepted" and (String(r["requester_id"]) == my_id or String(r["addressee_id"]) == my_id):
				out.append(r)
		return {"ok": true, "status": 200, "data": out, "error": ""}

	func cancel(request_id: String, me: String) -> Dictionary:
		for i in range(rows.size()):
			if String(rows[i]["id"]) == request_id and String(rows[i]["requester_id"]) == me:
				rows.remove_at(i)
				return {"ok": true, "status": 200, "data": {}, "error": ""}
		return {"ok": true, "status": 200, "data": {}, "error": ""}

## Per-phone fake Supabase client (only the friends methods + the
## configured flag Friends reads). Two fakes share one server.
## The fakes return the SAME shape as the real Supabase wrapper
## (scripts/supabase.gd): res["ok"] is the RPC-level ok, NOT the
## HTTP-level ok — Friends trusts res["ok"], so a fake that returned
## HTTP-ok with RPC-fail would fake a success.
class FakeSupabase:
	extends Node
	var configured := true
	var user_id := ""
	var server: FakeFriendServer = null

	func _wrap(r: Dictionary) -> Dictionary:
		var d: Dictionary = r.get("data", {}) if r.get("data") is Dictionary else {}
		return {"ok": bool(d.get("ok", false)), "status": int(r.get("status", 200)),
			"data": d, "error": String(d.get("error", ""))}

	func send_friend_request(to_id: String) -> Dictionary:
		return _wrap(server.send(user_id, _my_name(), to_id))

	func _my_name() -> String:
		return String(server.users.get(user_id, "Player"))

	func respond_friend_request(request_id: String, accept: bool) -> Dictionary:
		return _wrap(server.respond(request_id, accept, user_id))

	func list_friend_requests(my_id: String) -> Dictionary:
		return server.list_requests(my_id)

	func list_friends(my_id: String) -> Dictionary:
		return server.list_friends(my_id)

	func cancel_friend_request(request_id: String) -> Dictionary:
		return server.cancel(request_id, user_id)

## Fake Supabase where the friends migration was never applied: every
## friends call 404s like PostgREST does for a missing table/RPC.
class FakeMissingSupabase:
	extends Node
	var configured := true
	var user_id := ""

	func _missing() -> Dictionary:
		return {"ok": false, "status": 404,
			"error": "Could not find the table 'public.friends' in the schema cache (PGRST205)"}

	func send_friend_request(_to_id: String) -> Dictionary:
		return _missing()

	func respond_friend_request(_request_id: String, _accept: bool) -> Dictionary:
		return _missing()

	func list_friend_requests(_my_id: String) -> Dictionary:
		return _missing()

	func list_friends(_my_id: String) -> Dictionary:
		return _missing()

	func cancel_friend_request(_request_id: String) -> Dictionary:
		return _missing()

func _make_friends_pair() -> Array:
	# A fresh pair is a fresh world: the shared Save friends cache
	# must not leak from an earlier sub-test, or is_friend() would
	# refuse the next send as "already friends".
	Save.friends_cache = []
	var server := FakeFriendServer.new()
	server.users = {USER_A: NAME_A, USER_B: NAME_B}
	var fake_a := FakeSupabase.new()
	fake_a.user_id = USER_A
	fake_a.server = server
	var fake_b := FakeSupabase.new()
	fake_b.user_id = USER_B
	fake_b.server = server
	add_child(fake_a)
	add_child(fake_b)
	var FriendsScript: GDScript = load("res://scripts/friends.gd")
	var fa = FriendsScript.new()
	fa._sb_override = fake_a
	add_child(fa)
	var fb = FriendsScript.new()
	fb._sb_override = fake_b
	add_child(fb)
	return [fa, fb, server, fake_a, fake_b]

func _teardown_pair(pair: Array) -> void:
	for n in pair:
		if n is Node and is_instance_valid(n):
			(n as Node).queue_free()
	await _frames(2)

func _make_board(p_mode: String, breaker: int, your_stake: int = 0, opp_stake: int = 0, net: NetClient = null) -> MatchScreen:
	var ms := MatchScreen.new()
	ms.setup(p_mode, 1, Stakes.band_for_stake(your_stake), "Ben", 5, net, breaker, your_stake, opp_stake)
	add_child(ms)
	ms.set_process(false)
	ms.set_physics_process(false)
	await _frames(3)
	return ms

func _find_label_containing(root: Node, text: String) -> Label:
	for n in root.get_children():
		if n is Label and (n as Label).text.contains(text):
			return n
		var found := _find_label_containing(n, text)
		if found != null:
			return found
	return null

func _find_button(root: Node, text: String) -> Button:
	for n in root.get_children():
		if n is Button and (n as Button).text == text:
			return n
		var found := _find_button(n, text)
		if found != null:
			return found
	return null

func _find_bubble_with_text(root: Node, text: String) -> Control:
	for n in root.get_children():
		if n is PanelContainer:
			var l := _find_label_containing(n, text)
			if l != null:
				return n
		var found := _find_bubble_with_text(n, text)
		if found != null:
			return found
	return null

# ---------------------------------------------------------------- run

func _run() -> void:
	await _test_chat_validation()
	await _test_chat_round_trip()
	await _test_chat_never_changes_state()
	await _test_chat_rate_limit()
	await _test_friend_send_accept()
	await _test_friend_decline_and_cancel()
	await _test_friend_guards()
	await _test_friend_server_missing()
	await _test_winner_add_friend_button()
	await _test_friends_tab()
	_finish()

# ---------------------------------------------------------------- chat

func _test_chat_validation() -> void:
	for line in QuickChat.LINES:
		_check("chat allowed: line '%s'" % line, QuickChat.is_allowed_chat(String(line)))
	for e in QuickChat.EMOJIS:
		_check("chat allowed: symbol '%s'" % String(e), QuickChat.is_allowed_chat(String(e)))
	_check("chat rejected: free text", not QuickChat.is_allowed_chat("hello hacker"))
	_check("chat rejected: empty", not QuickChat.is_allowed_chat(""))
	_check("chat rejected: near-miss 'Good luck' (no !)", not QuickChat.is_allowed_chat("Good luck"))
	_check("chat rejected: long spam", not QuickChat.is_allowed_chat("Well played! Well played! Well played!"))
	_check("chat rate: first send allowed", QuickChat.chat_send_allowed(0, 1000))
	_check("chat rate: 1 s after send blocked", not QuickChat.chat_send_allowed(1000, 2000))
	_check("chat rate: 1999 ms after send blocked", not QuickChat.chat_send_allowed(1000, 2999))
	_check("chat rate: 2000 ms after send allowed", QuickChat.chat_send_allowed(1000, 3000))
	_check("chat rate: interval is 2000 ms", QuickChat.CHAT_SEND_INTERVAL_MS == 2000)

func _test_chat_round_trip() -> void:
	var net_a := NetClient.new()
	var net_b := NetClient.new()
	add_child(net_a)
	add_child(net_b)
	net_b.chat_received.connect(func(d: Dictionary) -> void: _chat_b.append(String(d.get("text", ""))))
	# A sends a real line: it lands in last_sent as a chat message.
	net_a.send_chat("Well played!")
	_check("chat send: last_sent is a chat message",
		String(net_a.last_sent.get("type", "")) == "chat" and String(net_a.last_sent.get("text", "")) == "Well played!",
		str(net_a.last_sent))
	# Mock relay: deliver A's sent message to B's real dispatcher.
	net_b._handle_remote_message((net_a.last_sent as Dictionary).duplicate(), 0)
	_check("chat round-trip: B receives the line", _chat_b == ["Well played!"], str(_chat_b))
	# A sends a symbol: same path.
	net_a.send_chat("♥")
	net_b._handle_remote_message((net_a.last_sent as Dictionary).duplicate(), 0)
	_check("chat round-trip: symbol arrives too", _chat_b == ["Well played!", "♥"], str(_chat_b))
	# A free-text send is refused at the sender: last_sent unchanged.
	var before: Dictionary = net_a.last_sent.duplicate()
	net_a.send_chat("meet me outside")
	_check("chat send: free text never transmits",
		net_a.last_sent == before, str(net_a.last_sent))
	# A spoofed free-text message arriving at B is dropped before
	# any signal fires (defence in depth at the receiver).
	net_b._handle_remote_message({"type": "chat", "text": "meet me outside"}, 0)
	_check("chat receive: free text dropped, no signal", _chat_b == ["Well played!", "♥"], str(_chat_b))
	# The LAN host path relays chat the same way (host's partner is
	# peer 7 here — _handle_host_message drops anyone else).
	var net_host := NetClient.new()
	add_child(net_host)
	net_host._host_partner = 7
	net_host.chat_received.connect(func(d: Dictionary) -> void: _chat_a.append(String(d.get("text", ""))))
	net_host._handle_host_message(7, {"type": "chat", "text": "Great shot!"})
	_check("chat LAN host: relays to the host game", _chat_a == ["Great shot!"], str(_chat_a))
	net_host._handle_host_message(7, {"type": "chat", "text": "not allowed text"})
	_check("chat LAN host: free text dropped", _chat_a == ["Great shot!"], str(_chat_a))
	net_a.queue_free()
	net_b.queue_free()
	net_host.queue_free()
	await _frames(2)

func _test_chat_never_changes_state() -> void:
	var net_b := NetClient.new()
	add_child(net_b)
	var ms := await _make_board("online", 0, 100, 100, net_b)
	# Snapshot everything a chat must never touch.
	var pieces0: Array = ms.pieces.duplicate(true)
	var rules0: Dictionary = ms.rules_state.duplicate(true)
	var turn0: int = int(ms.rules_state.get("turn", -1))
	var coins0: int = Save.coins
	var phase0: String = ms.phase
	# Incoming chat via the real signal wiring (setup connected it).
	net_b.chat_received.emit({"type": "chat", "text": "Great shot!"})
	await _frames(2)
	_check("chat state: pieces untouched", ms.pieces == pieces0)
	_check("chat state: rules untouched", ms.rules_state == rules0)
	_check("chat state: turn untouched", int(ms.rules_state.get("turn", -1)) == turn0)
	_check("chat state: coins untouched", Save.coins == coins0)
	_check("chat state: phase untouched", ms.phase == phase0)
	_check("chat state: bubble renders near the opponent side",
		_find_bubble_with_text(ms._hud_root, "Great shot!") != null)
	var bubble := _find_bubble_with_text(ms._hud_root, "Great shot!")
	_check("chat state: opponent bubble sits on the far half (y < 640)",
		bubble != null and bubble.position.y < 640.0,
		"y=%s" % (str(bubble.position.y) if bubble != null else "?"))
	# A second chat while one bubble shows does not disturb state either.
	net_b.chat_received.emit({"type": "chat", "text": "Wow"})
	await _frames(2)
	_check("chat state: second line also leaves state alone",
		ms.pieces == pieces0 and ms.rules_state == rules0)
	ms.queue_free()
	net_b.queue_free()
	await _frames(2)

func _test_chat_rate_limit() -> void:
	var net_b := NetClient.new()
	add_child(net_b)
	var ms := await _make_board("online", 0, 100, 100, net_b)
	var now := Time.get_ticks_msec()
	# Sent 1 s ago: this tap shows locally but must NOT re-send.
	ms._last_chat_sent_msec = now - 1000
	net_b.last_sent = {}
	ms._on_quick_chat_line("Thanks")
	await _frames(1)
	_check("chat rate: send within 2 s is swallowed",
		String(net_b.last_sent.get("type", "")) != "chat",
		str(net_b.last_sent))
	_check("chat rate: local bubble still shows on a swallowed send",
		_find_bubble_with_text(ms._hud_root, "Thanks") != null)
	# Sent 3 s ago: the same tap sends.
	ms._last_chat_sent_msec = Time.get_ticks_msec() - 3000
	net_b.last_sent = {}
	ms._on_quick_chat_line("Thanks")
	await _frames(1)
	_check("chat rate: send after 2 s goes out",
		String(net_b.last_sent.get("type", "")) == "chat" and String(net_b.last_sent.get("text", "")) == "Thanks",
		str(net_b.last_sent))
	# Solo / bot matches have no peer: nothing is ever sent.
	var ms_solo := await _make_board("solo", 0, 0, 0, null)
	ms_solo._last_chat_sent_msec = 0
	ms_solo._on_quick_chat_line("Well played!")
	_check("chat rate: solo match sends nothing (no net)",
		ms_solo.net == null)
	ms.queue_free()
	ms_solo.queue_free()
	net_b.queue_free()
	await _frames(2)

# -------------------------------------------------------------- friends

func _test_friend_send_accept() -> void:
	var pair := await _make_friends_pair()
	var fa = pair[0]
	var fb = pair[1]
	# A sends to B.
	Save.account_id = USER_A
	Save.player_name = NAME_A
	var sent: Dictionary = await fa.send_friend_request(USER_B, NAME_B)
	_check("friend send: A -> B ok", bool(sent.get("ok", false)), str(sent))
	_check("friend send: A tracks it as outgoing",
		fa.friend_requests_outgoing.size() == 1
		and String(fa.friend_requests_outgoing[0].get("addressee_id", "")) == USER_B)
	# B refreshes and sees the incoming request.
	Save.account_id = USER_B
	Save.player_name = NAME_B
	var ref: Dictionary = await fb.refresh_friends()
	_check("friend refresh: B loads it", bool(ref.get("ok", false)), str(ref))
	_check("friend refresh: B sees one incoming request",
		fb.friend_requests_incoming.size() == 1
		and String(fb.friend_requests_incoming[0].get("requester_name", "")) == NAME_A)
	_check("friend badge: B has 1 pending friend request",
		fb.pending_friend_request_count() == 1 and fb.pending_total_count() == 1)
	# B accepts: both sides become friends.
	var req: Dictionary = fb.friend_requests_incoming[0]
	var acc: Dictionary = await fb.accept_friend_request(req)
	_check("friend accept: B accepts ok", bool(acc.get("ok", false)), str(acc))
	_check("friend accept: B lists A as a friend",
		fb.friends_list.size() == 1 and String(fb.friends_list[0].get("id", "")) == USER_A
		and String(fb.friends_list[0].get("name", "")) == NAME_A)
	_check("friend accept: B's cache saved the friend",
		Save.friends_cache.size() == 1 and String(Save.friends_cache[0].get("id", "")) == USER_A)
	Save.account_id = USER_A
	Save.player_name = NAME_A
	var ref2: Dictionary = await fa.refresh_friends()
	_check("friend accept: A refreshes and lists B",
		bool(ref2.get("ok", false)) and fa.friends_list.size() == 1
		and String(fa.friends_list[0].get("id", "")) == USER_B)
	_check("friend accept: A is_friend(B)", fa.is_friend(USER_B))
	_check("friend accept: no pending requests left on either side",
		fa.friend_requests_outgoing.is_empty() and fb.friend_requests_incoming.is_empty())
	# Pure helpers on the accepted rows.
	var rows: Array = (pair[2] as FakeFriendServer).list_friends(USER_A).get("data", [])
	_check("friend rows: friends_from_rows maps the other party",
		Friends.friends_from_rows(rows, USER_A) == [{"id": USER_B, "name": NAME_B}])
	await _teardown_pair(pair)

func _test_friend_decline_and_cancel() -> void:
	var pair := await _make_friends_pair()
	var fa = pair[0]
	var fb = pair[1]
	# A -> B, B declines: nobody is friends, nothing pending.
	Save.account_id = USER_A
	Save.player_name = NAME_A
	var sent: Dictionary = await fa.send_friend_request(USER_B, NAME_B)
	_check("friend decline: send ok", bool(sent.get("ok", false)))
	Save.account_id = USER_B
	Save.player_name = NAME_B
	await fb.refresh_friends()
	var dec: Dictionary = await fb.decline_friend_request(fb.friend_requests_incoming[0])
	_check("friend decline: B declines ok", bool(dec.get("ok", false)), str(dec))
	_check("friend decline: no friends on either side",
		fb.friends_list.is_empty() and fa.friends_list.is_empty())
	_check("friend decline: request gone from B's inbox",
		fb.friend_requests_incoming.is_empty())
	# A -> B again, A cancels before B answers.
	Save.account_id = USER_A
	Save.player_name = NAME_A
	await fa.send_friend_request(USER_B, NAME_B)
	_check("friend cancel: second send ok after a decline",
		fa.friend_requests_outgoing.size() == 1)
	var can: Dictionary = await fa.cancel_friend_request(fa.friend_requests_outgoing[0])
	_check("friend cancel: A cancels ok", bool(can.get("ok", false)), str(can))
	_check("friend cancel: nothing pending on A", fa.friend_requests_outgoing.is_empty())
	Save.account_id = USER_B
	await fb.refresh_friends()
	_check("friend cancel: nothing arrives on B", fb.friend_requests_incoming.is_empty())
	await _teardown_pair(pair)

func _test_friend_guards() -> void:
	var pair := await _make_friends_pair()
	var fa = pair[0]
	var fb = pair[1]
	Save.account_id = USER_A
	Save.player_name = NAME_A
	# Self-request.
	var self_req: Dictionary = await fa.send_friend_request(USER_A, NAME_A)
	_check("friend guard: cannot add yourself",
		not bool(self_req.get("ok", true)) and String(self_req.get("error", "")).contains("yourself"),
		str(self_req))
	# Duplicate pending.
	var first_send: Dictionary = await fa.send_friend_request(USER_B, NAME_B)
	var dup: Dictionary = await fa.send_friend_request(USER_B, NAME_B)
	_check("friend guard: duplicate pending refused",
		not bool(dup.get("ok", true)) and fa.friend_requests_outgoing.size() == 1,
		str(dup))
	# Reverse pending: B cannot send back while A's is open.
	Save.account_id = USER_B
	Save.player_name = NAME_B
	var rev: Dictionary = await fb.send_friend_request(USER_A, NAME_A)
	_check("friend guard: reverse pending refused with accept hint",
		not bool(rev.get("ok", true)) and String(rev.get("error", "")).contains("accept"),
		str(rev))
	# Accept, then a re-request is refused as already-friends. A's
	# local outgoing list is stale after B accepted (A never
	# refreshed) — refresh first, as the real app does on tab open.
	await fb.refresh_friends()
	var req_copy: Dictionary = fb.friend_requests_incoming[0]
	await fb.accept_friend_request(req_copy)
	Save.account_id = USER_A
	Save.player_name = NAME_A
	await fa.refresh_friends()
	var again: Dictionary = await fa.send_friend_request(USER_B, NAME_B)
	_check("friend guard: already-friends re-request refused",
		not bool(again.get("ok", true)) and String(again.get("error", "")).contains("already friends"),
		str(again))
	# Answering twice is refused (already answered).
	Save.account_id = USER_B
	var twice: Dictionary = await fb.accept_friend_request(req_copy)
	_check("friend guard: answering twice refused",
		not bool(twice.get("ok", true)), str(twice))
	await _teardown_pair(pair)

func _test_friend_server_missing() -> void:
	# Static detector: 404 / PGRST205 / PGRST202 mean "not applied".
	_check("friend missing: 404 is missing",
		SupabaseClient.is_friends_server_missing({"ok": false, "status": 404, "error": "Not Found"}))
	_check("friend missing: PGRST205 table text is missing",
		SupabaseClient.is_friends_server_missing({"ok": false, "status": 400, "error": "Could not find the table 'public.friends' (PGRST205)"}))
	_check("friend missing: PGRST202 function text is missing",
		SupabaseClient.is_friends_server_missing({"ok": false, "status": 404, "error": "function does not exist (PGRST202)"}))
	_check("friend missing: a 500 is NOT missing",
		not SupabaseClient.is_friends_server_missing({"ok": false, "status": 500, "error": "boom"}))
	_check("friend missing: a plain failure is NOT missing",
		not SupabaseClient.is_friends_server_missing({"ok": false, "status": 400, "error": "Bad request"}))
	# Client behaviour against a server without the migration: plain
	# message, no crash, no fake success, flag flips false.
	Save.friends_cache = [] # same leak guard as _make_friends_pair
	var FriendsScript: GDScript = load("res://scripts/friends.gd")
	var missing_fake := FakeMissingSupabase.new()
	missing_fake.user_id = USER_A
	add_child(missing_fake)
	var fm = FriendsScript.new()
	fm._sb_override = missing_fake
	add_child(fm)
	Save.account_id = USER_A
	Save.player_name = NAME_A
	var sent: Dictionary = await fm.send_friend_request(USER_B, NAME_B)
	_check("friend missing: send fails plainly, not switched on",
		not bool(sent.get("ok", true)) and String(sent.get("error", "")).contains("not switched on"),
		str(sent))
	_check("friend missing: no outgoing request faked",
		fm.friend_requests_outgoing.is_empty())
	_check("friend missing: friends_available flips false", not fm.friends_available)
	_check("friend missing: friends_error carries the plain message",
		fm.friends_error.contains("not switched on"))
	var ref: Dictionary = await fm.refresh_friends()
	_check("friend missing: refresh fails the same plain way",
		not bool(ref.get("ok", true)) and String(ref.get("error", "")).contains("not switched on"),
		str(ref))
	fm.queue_free()
	missing_fake.queue_free()
	await _frames(2)

# ------------------------------------------------------- winner + tab UI

func _test_winner_add_friend_button() -> void:
	Supabase.configured = false # no live calls from the autoload path
	Save.account_id = USER_A
	Save.player_name = NAME_A
	Friends.friends_list = []
	Friends.friend_requests_incoming = []
	Friends.friend_requests_outgoing = []
	var net := NetClient.new()
	add_child(net)
	net._p2p_my_id = USER_A
	net._p2p_players = [
		{"id": USER_A, "name": NAME_A, "level": 5, "stake": 100, "seat": 0},
		{"id": USER_B, "name": NAME_B, "level": 5, "stake": 100, "seat": 1},
	]
	_check("winner badge: opponent id resolves to the other seat",
		net.opponent_account_id() == USER_B)
	var ms := await _make_board("online", 0, 100, 100, net)
	ms.rules_state["winner"] = 0
	ms._any_real_shot = true
	ms._show_result()
	await _frames(3)
	var btn := _find_button(ms, "+ ADD FRIEND")
	_check("winner badge: + ADD FRIEND button exists on the Winner screen", btn != null)
	_check("winner badge: button is enabled for a new opponent",
		btn != null and not btn.disabled)
	# Already-friends state labels the button and disables it.
	Friends.friends_list = [{"id": USER_B, "name": NAME_B}]
	ms._refresh_add_friend_button()
	_check("winner badge: already a friend -> FRIENDS, disabled",
		btn != null and btn.disabled and btn.text == "FRIENDS ✓",
		"text=%s" % (btn.text if btn != null else "?"))
	# Request-already-sent state labels it too.
	Friends.friends_list = []
	Friends.friend_requests_outgoing = [{"id": "req-9", "requester_id": USER_A,
		"addressee_id": USER_B, "requester_name": NAME_A, "addressee_name": NAME_B, "status": "pending"}]
	ms._refresh_add_friend_button()
	_check("winner badge: request sent -> REQUEST SENT, disabled",
		btn != null and btn.disabled and btn.text == "REQUEST SENT ✓",
		"text=%s" % (btn.text if btn != null else "?"))
	# Pressing with no live server fails gracefully: no crash, no
	# fake success — the button comes back enabled.
	Friends.friend_requests_outgoing = []
	ms._refresh_add_friend_button()
	_check("winner badge: button back to sendable", btn != null and not btn.disabled)
	btn.pressed.emit()
	await _frames(5)
	_check("winner badge: failed send re-enables the button (no fake success)",
		btn != null and not btn.disabled and btn.text == "+ ADD FRIEND",
		"text=%s disabled=%s" % [btn.text if btn != null else "?", str(btn.disabled) if btn != null else "?"])
	_check("winner badge: no request faked on failure",
		Friends.friend_requests_outgoing.is_empty())
	# 4-player and bot matches have no single opponent id: no button.
	var net4 := NetClient.new()
	add_child(net4)
	net4._p2p_my_id = USER_A
	net4._p2p_players = [
		{"id": USER_A, "name": NAME_A, "level": 5, "stake": 100, "seat": 0},
		{"id": USER_B, "name": NAME_B, "level": 5, "stake": 100, "seat": 1},
		{"id": "uid-c", "name": "Cid", "level": 5, "stake": 100, "seat": 2},
		{"id": "uid-d", "name": "Dee", "level": 5, "stake": 100, "seat": 3},
	]
	_check("winner badge: 4-player has no single opponent id",
		net4.opponent_account_id() == "")
	var ms_bot := await _make_board("solo", 0, 0, 0, null)
	ms_bot.rules_state["winner"] = 0
	ms_bot._any_real_shot = true
	ms_bot._show_result()
	await _frames(3)
	_check("winner badge: bot Winner screen has no add-friend button",
		_find_button(ms_bot, "+ ADD FRIEND") == null)
	ms.queue_free()
	ms_bot.queue_free()
	net.queue_free()
	net4.queue_free()
	await _frames(2)

func _test_friends_tab() -> void:
	Supabase.configured = false # refresh_friends returns early, no network
	Save.account_id = USER_B
	Save.player_name = NAME_B
	Friends.friend_requests_incoming = [{"id": "req-1", "requester_id": USER_A,
		"addressee_id": USER_B, "requester_name": NAME_A, "addressee_name": NAME_B, "status": "pending"}]
	Friends.friend_requests_outgoing = []
	Friends.friends_list = [{"id": "uid-c", "name": "Cid"}]
	Friends.friends_available = true
	Friends.friends_error = ""
	var home := HomeScreen.new()
	add_child(home)
	await _frames(3)
	_check("friends tab: badge counts the pending request",
		home._nav_friends_label.text == "Friends (1)",
		"text=%s" % home._nav_friends_label.text)
	home.open_invite_box()
	await _frames(3)
	_check("friends tab: incoming request shows the sender",
		_find_label_containing(home, "Ana wants to be your friend") != null)
	_check("friends tab: ACCEPT button on the request",
		_find_button(home, "ACCEPT") != null)
	_check("friends tab: DECLINE button on the request",
		_find_button(home, "DECLINE") != null)
	_check("friends tab: accepted friend listed by name",
		_find_label_containing(home, "Cid") != null)
	_check("friends tab: friend row has an INVITE button",
		_find_button(home, "INVITE") != null)
	_check("friends tab: MY FRIENDS section present",
		_find_label_containing(home, "MY FRIENDS") != null)
	home.queue_free()
	await _frames(2)
