extends Node

## Live client test (v7): drives the REAL Supabase client (autoload),
## Accounts and Friends against tests/mock_supabase.py — a local Python
## mock of GoTrue + PostgREST + Realtime. The test starts the mock
## itself (OS.create_process), waits for /health, then runs the whole
## account + invite flow end to end:
##   anonymous signup -> register (name + Gmail, local only) ->
##   OTP send -> wrong code rejected -> right code verified ->
##   cloud profile created from the local save -> fetch by Gmail ->
##   second player seeded -> search (name only, no Gmail in results)
##   -> 2p invite send -> accept -> 4p group send -> all accept ->
##   group ready -> Realtime: connect + invite broadcast arrives in
##   Friends.incoming -> Google loopback: begin_google_sign_in +
##   GET /callback?code=TESTCODE -> google_finished ok, Gmail linked.
##   Google deep link: begin + write user://auth_callback.txt with the
##   custom-scheme URI -> google_finished ok (file path). Google paste:
##   begin + finish_google_with_pasted_code(full URL / bare code) ->
##   google_finished ok. The Google flow needs NO google_client_id
##   (the mock config sets it to "").
##   Session persistence (v11): OTP sign-in persists its tokens ->
##   simulated restart (in-memory session cleared) restores the
##   session with ROTATED tokens -> bad refresh token fails, needs
##   sign-in again, saved tokens cleared -> restore with no saved
##   session fails fast -> sign-out clears the saved session.
## The local Save file is backed up and restored at the end, so the
## test never touches the real save. No real Supabase project, no
## network beyond localhost.
## Run headless: godot --headless --path . res://tests/supabase_mock_test.tscn
## Exit 0 = all pass, 1 = any fail.

const MOCK_PORT := 18080
const MOCK_URL := "http://127.0.0.1:18080"
const SAVE_PATH := "user://bms_carrom_save.cfg"

var _passed := 0
var _failed := 0
var _failures: Array = []
var _done := false
var _wait := 0.0
var _mock_pid := -1
var _saved_cfg := ""
var _had_save := false
var _signal_seen := false
var _count_server: TCPServer = null # retry test: accepts + instantly drops
var _count_accepted := 0 # connections the counting server has taken
var _counting := false # drain the counting server in _process while set

## Mock native Google plugin (v7): stands in for the real
## GodotGoogleSignIn plugin (same signIn + signals). The ID token is
## "IDTOKEN-<email>" — the mock server accepts that as the id_token
## grant. The token/email/name are configurable so the test can sign
## in as the account that already has a cloud profile.
class MockGooglePlugin:
	extends RefCounted
	signal signInSucceeded(id_token: String, email: String, display_name: String)
	signal signInFailed(message: String)
	signal signInCancelled
	var mode := "success" # success | cancel | fail | deferred
	var token := "IDTOKEN-google-user@gmail.com"
	var email := "google-user@gmail.com"
	var display_name := "Google User"
	var last_client_id := ""
	var calls := 0
	func signIn(server_client_id: String) -> void:
		calls += 1
		last_client_id = server_client_id
		match mode:
			"success":
				signInSucceeded.emit(token, email, display_name)
			"cancel":
				signInCancelled.emit()
			"fail":
				signInFailed.emit("No Google account on this device.")
			"deferred":
				# Answer on the next frame, like a real chooser the
				# player takes a moment to pick from — the dedup test
				# needs a window where the chooser is still showing.
				call_deferred("_emit_success")
	func _emit_success() -> void:
		signInSucceeded.emit(token, email, display_name)

func _ready() -> void:
	_run()

func _process(delta: float) -> void:
	if _done:
		return
	_wait += delta
	if _counting and _count_server != null:
		# Retry test: accept each pending connection and drop it at
		# once (the client sees a transport failure, status 0).
		while _count_server.is_connection_available():
			var peer := _count_server.take_connection()
			_count_accepted += 1
			peer.disconnect_from_host()
	if _wait > 280.0:
		_fail("mock test timed out")
		_finish()

func _check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		_passed += 1
		print("PASS: ", name)
	else:
		_failed += 1
		_failures.append(name + (" — " + detail if detail != "" else ""))
		print("FAIL: ", name, (" — " + detail if detail != "" else ""))

func _collect_button_texts(node: Node, out: Array) -> void:
	for n in node.get_children():
		if n is Button:
			out.append((n as Button).text)
		_collect_button_texts(n, out)

func _fail(name: String) -> void:
	_failed += 1
	_failures.append(name)
	print("FAIL: ", name)

func _run() -> void:
	print("=== BMS Carrom supabase mock tests ===")
	# Back up the real save file.
	_had_save = FileAccess.file_exists(SAVE_PATH)
	if _had_save:
		_saved_cfg = FileAccess.get_file_as_string(SAVE_PATH)
	# v9: the starting-coins / restore assertions need a KNOWN starting
	# state — the sandbox save is dirty from earlier test runs (staked
	# matches left it at 900 coins / 14 matches), so reset the profile
	# fields to a fresh install here. The file is restored at the end.
	Save.coins = 1000
	Save.xp = 0
	Save.matches_played = 0
	Save.matches_won = 0
	Save.solo_wins = 0
	Save.online_wins = 0
	Save.tour_wins = 0
	Save.queens_covered = 0
	Save.owned_boards = ["classic"]
	Save.owned_strikers = ["classic"]
	Save.equipped_board = "classic"
	Save.equipped_striker = "classic"
	Save.ad_count_today = 0
	Save.ad_coins_today = 0
	Save.interstitial_counter = 0
	# F7: a verified account left in the save would make register_player
	# refuse — reset the account too, so the register step is hermetic.
	Save.account_gmail = ""
	Save.account_id = ""
	Save.account_verified = false
	Save.account_created_at = ""
	Save.account_synced_at = 0
	Save.player_name = "Player"
	# v11 session persistence: a stale saved session from an earlier
	# (possibly interrupted) run would make the persist checks vacuous.
	Save.session_access_token = ""
	Save.session_refresh_token = ""
	Save.session_saved_at = 0
	Accounts.session_refresh_failed = false
	Save.save()
	# Start the mock.
	var script_path := ProjectSettings.globalize_path("res://tests/mock_supabase.py")
	_mock_pid = OS.create_process("python3", [script_path, "--port", str(MOCK_PORT)])
	if _mock_pid <= 0:
		_fail("could not start the mock Supabase server")
		_finish()
		return
	if not await _wait_for_health():
		_fail("mock Supabase server did not answer /health")
		_finish()
		return
	Supabase.set_config(MOCK_URL, "test-anon-key", "") # v9: no google_client_id needed at all
	Supabase.access_token = ""
	Supabase.user_id = ""
	# --- Auth: anonymous signup (client capability) ---
	var anon := await Supabase.signup_anonymous()
	_check("mock: anonymous signup returns a session", bool(anon.get("ok", false)) and Supabase.user_id != "" and Supabase.access_token != "")
	# --- v8.3 regression: the client _http POST with {} must put "{}"
	# on the wire, and the mock must reject an empty body like GoTrue
	# (the v8.2 client sent an EMPTY body, GoTrue 400'd bad_json, and
	# the gate misread it as "offline"). Check the wire bytes FIRST:
	# the raw POSTs below overwrite last_post.
	var last_res := await Supabase._http(HTTPClient.METHOD_GET, "/__test__/last_post", {}, true)
	var last: Dictionary = last_res.get("data", {})
	_check("mock v8.3: client signup POST put \"{}\" on the wire", String(last.get("path", "")) == "/auth/v1/signup" and String(last.get("raw_body", "")) == "{}", str(last))
	var empty_post := await _raw_post("/auth/v1/signup", "")
	var empty_data: Dictionary = empty_post.get("data", {})
	_check("mock v8.3: empty POST body is rejected like GoTrue", int(empty_post.get("status", 0)) == 400 and String(empty_data.get("error_code", "")) == "bad_json", str(empty_post))
	var ok_post := await _raw_post("/auth/v1/signup", "{}")
	var ok_data: Dictionary = ok_post.get("data", {})
	_check("mock v8.3: POST with \"{}\" body returns a session", int(ok_post.get("status", 0)) == 200 and String(ok_data.get("access_token", "")) != "", str(ok_post))
	# The raw "{}" signup above created a session server-side; the
	# client state below is the local fresh-install state again.
	Supabase.access_token = ""
	Supabase.user_id = ""
	# --- Register (local only — no session yet) ---
	var reg := await Accounts.register_player("Test Player", "test.player@gmail.com")
	_check("mock: register creates the local account", bool(reg.get("ok", false)) and Accounts.has_account() and Save.account_gmail == "test.player@gmail.com" and Save.player_name == "Test Player")
	_check("mock: register does not claim the cloud yet", not bool(reg.get("cloud", true)))
	# --- OTP: send, resend, wrong code, right code ---
	var sent := await Accounts.request_login_code("test.player@gmail.com")
	_check("mock: OTP code sent", bool(sent.get("ok", false)))
	# L5: resending reuses the pending OTP-link verifier — a fresh one
	# would silently kill the first email's "Sign in" link.
	var v1 := Accounts.pending_return_verifier()
	var sent_again := await Accounts.request_login_code("test.player@gmail.com")
	_check("mock: resend reuses the pending OTP verifier", bool(sent_again.get("ok", false)) and v1 != "" and Accounts.pending_return_verifier() == v1)
	var wrong := await Accounts.verify_code_and_login("test.player@gmail.com", "000000", true)
	_check("mock: wrong code rejected", not bool(wrong.get("ok", false)))
	var right := await Accounts.verify_code_and_login("test.player@gmail.com", "123456", true)
	_check("mock: right code verifies and creates the cloud profile", bool(right.get("ok", false)) and Accounts.is_verified())
	# v10 regression: verifying the code ends the OTP-link pending
	# return (loopback listener) — otherwise a later Google sign-in
	# is told one is "already in flight" and its callback completes
	# as an OTP-link return (wrong signal, wrong PKCE verifier).
	_check("mock: OTP verify ends the pending return", not Accounts.is_return_pending())
	_check("mock: account id is now the Supabase user id", Save.account_id == Supabase.user_id and Save.account_id != "")
	# v11 session persistence: the OTP sign-in persisted its session.
	_check("mock: OTP sign-in persisted the session tokens", Save.session_refresh_token != "" and Save.session_access_token != "" and Supabase.refresh_token == Save.session_refresh_token)
	_check("mock: saved access token matches the live session", Save.session_access_token == Supabase.access_token)
	# --- Profile fetch by Gmail (restore path) ---
	var got := await Supabase.get_profile_by_gmail("test.player@gmail.com")
	var row: Dictionary = got.get("data", {})
	_check("mock: profile fetch by Gmail finds the row", bool(got.get("ok", false)) and String(row.get("display_name", "")) == "Test Player")
	_check("mock: cloud profile has the starting coins", int(row.get("coins", 0)) == 1000)
	# --- Sign-in restore: wipe local, verify again, profile comes back ---
	Save.coins = 0
	Save.xp = 0
	var again := await Accounts.verify_code_and_login("test.player@gmail.com", "123456", false)
	_check("mock: sign-in restores the cloud profile", bool(again.get("ok", false)) and bool(again.get("restored", false)) and Save.coins == 1000)
	# verifyOtp leading-zero check: the 6-digit code must travel as a
	# STRING — "012345" verifies end to end (the mock only accepts it
	# with the zero intact; an int parse anywhere would send "12345").
	var sent_lz := await Accounts.request_login_code("test.player@gmail.com")
	_check("mock: OTP code re-sent for the leading-zero check", bool(sent_lz.get("ok", false)))
	var lz := await Accounts.verify_code_and_login("test.player@gmail.com", "012345", false)
	_check("mock: code with a leading zero verifies (string, never int)", bool(lz.get("ok", false)) and Save.coins == 1000)
	# --- Auth fix (2026-11-27): Google off + OTP redirect fallback ---
	# Google disabled (new project): begin refuses fast — no browser
	# opens, so the player never sees GoTrue's 400 "Unsupported
	# provider" page. Re-enable right away: the Google loopback tests
	# below need it on.
	Supabase.google_enabled = false
	_check("mock: Google sign-in refuses fast while the provider is off", not Accounts.begin_google_sign_in())
	Supabase.google_enabled = true
	# OTP redirect rejected (fresh project, no Redirect URLs
	# allow-listed): the code-only retry still sends the code, starts
	# NO return listener (no magic link will come back), and the code
	# verifies. The flag is turned off again right after.
	await _set_otp_redirect_fail(true)
	var sent_fb := await Accounts.request_login_code("test.player@gmail.com")
	_check("mock: OTP sent via the code-only fallback", bool(sent_fb.get("ok", false)))
	_check("mock: fallback starts no return listener", not Accounts.is_return_pending())
	var right_fb := await Accounts.verify_code_and_login("test.player@gmail.com", "123456", false)
	_check("mock: fallback code verifies", bool(right_fb.get("ok", false)))
	await _set_otp_redirect_fail(false)
	# --- Second player + search (name only) ---
	var p2 := SupabaseClient.profile_row("user-nimal", "nimal@gmail.com", "Nimal Perera", 1500, 1200, 10, 6, 3, 2, ["classic"], ["classic"], "classic", "classic")
	var up2 := await Supabase.upsert_profile(p2)
	_check("mock: second profile upserted", bool(up2.get("ok", false)))
	var search := await Friends.search("nim")
	_check("mock: search finds Nimal by name", bool(search.get("ok", false)) and (search.get("results", []) as Array).size() == 1)
	var hit: Dictionary = (search.get("results", []) as Array)[0] if (search.get("results", []) as Array).size() == 1 else {}
	_check("mock: search result has no Gmail (privacy)", not hit.has("gmail") and not hit.has("coins"))
	_check("mock: search result has id + name + level", String(hit.get("display_name", "")) == "Nimal Perera" and int(hit.get("level", 0)) == 3)
	var nohit := await Friends.search("zzz-no-such-name")
	_check("mock: search with no match returns empty", bool(nohit.get("ok", false)) and (nohit.get("results", []) as Array).is_empty())
	# --- 2p invite: send, list, accept ---
	var sent2 := await Friends.send_invite("user-nimal", "Nimal Perera", 100)
	_check("mock: 2p invite sent", bool(sent2.get("ok", false)) and String(sent2.get("group_id", "")) != "")
	var gid: String = sent2.get("group_id", "")
	var grp := await Supabase.list_group_invites(gid)
	_check("mock: group has the one pending invite", bool(grp.get("ok", false)) and (grp.get("data", []) as Array).size() == 1 and String((grp.get("data", []) as Array)[0].get("status", "")) == "pending")
	var acc := await Friends.accept_invite((grp.get("data", []) as Array)[0])
	_check("mock: invite accepted", bool(acc.get("ok", false)) and String((acc.get("invite", {}) as Dictionary).get("status", "")) == "accepted")
	# --- Round 4 single-flight (2026-11-28 05:18:47): two concurrent
	# ticks called create_match_from_invites for the same group in
	# the same second and made TWO duplicate matches. The cause was
	# start_p2p_invite resetting _p2p_poll_busy while a tick was in
	# flight awaiting HTTP — the next frame started a second tick.
	# Reproduce it: start the invite search, drive a tick manually
	# (it suspends on its first HTTP await with busy=true), then
	# re-enter start_p2p_invite in the SAME frame, as _on_group_ready
	# did while a random search's tick was in flight. On unfixed
	# code the re-entry clears busy, a second tick starts, and the
	# RPC runs twice (the mock's 0.05 s validation window makes the
	# double-insert deterministic). On fixed code exactly one RPC
	# runs and one match forms.
	var counts_before := await Supabase._http(HTTPClient.METHOD_GET, "/__test__/rpc_counts", {}, true)
	var rpc_before: int = int((counts_before.get("data", {}) as Dictionary).get("create_match_from_invites", 0))
	Net.start_p2p_invite(gid, Save.player_name, 1, 100, "2p", 0, true)
	Net._p2p_tick() # runs to its first await (pre-RPC poll), busy=true
	Net.start_p2p_invite(gid, Save.player_name, 1, 100, "2p", 0, true)
	var single_flight := await _wait_for_condition(func() -> bool: return MatchState.match_id != "", 6.0)
	_check("mock: round4 double-tick joins the invite match", single_flight and Net._p2p_match_id == MatchState.match_id)
	var counts_after := await Supabase._http(HTTPClient.METHOD_GET, "/__test__/rpc_counts", {}, true)
	var rpc_after: int = int((counts_after.get("data", {}) as Dictionary).get("create_match_from_invites", 0))
	_check("mock: round4 single-flight — exactly ONE create_match_from_invites call", rpc_after - rpc_before == 1, "before=%d after=%d" % [rpc_before, rpc_after])
	var matches_sf := await Supabase._http(HTTPClient.METHOD_GET, "/rest/v1/matches?select=*", {}, true)
	var mrows_sf: Array = matches_sf.get("data", []) if matches_sf.get("data") is Array else []
	_check("mock: round4 single-flight — exactly ONE match for the group", mrows_sf.size() == 1, str(mrows_sf.size()))
	Net.cancel_p2p_search()
	MatchState.clear()
	# --- join_match (2026-11-28): the accepted group forms a 'waiting'
	# matches row via the RPC, and Net.join_match fetches it, validates
	# it (player_ids + status), stores it in MatchState and begins the
	# mesh — the ONE shared entry into a formed match. The mesh itself
	# cannot connect in the sandbox (UDP blocked), so the test asserts
	# up to the mesh begin, then tears the P2P state down again.
	var rpc := await Supabase.call_create_match_from_invites(gid)
	var mid: String = String((rpc.get("data", {}) as Dictionary).get("match_id", ""))
	_check("mock: create_match_from_invites forms the match", bool(rpc.get("ok", false)) and bool((rpc.get("data", {}) as Dictionary).get("ok", false)) and mid != "")
	# Direct join (explicit match_id; the discovery poll is NOT running
	# yet, so no tick can race this call). _p2p_my_id is set directly
	# — the test never searched, so no search set it.
	Net._p2p_my_id = Supabase.user_id
	var joined: bool = await Net.join_match(mid)
	_check("mock: join_match joins the invite match", joined and MatchState.match_id == mid and MatchState.my_seat == 0 and Net._p2p_match_id == mid)
	_check("mock: MatchState stores the waiting match", MatchState.status == "waiting" and MatchState.mode == "2p" and MatchState.players.size() == 2)
	var fetched := await Supabase.get_match_by_id(mid)
	_check("mock: get_match_by_id fetches the row", String(fetched.get("id", "")) == mid and String(fetched.get("status", "")) == "waiting")
	Net.cancel_p2p_search()
	MatchState.clear()
	_check("mock: cancel tears the P2P state down", Net._p2p_match_id == "" and not Net.is_p2p_searching())
	# Discovery join: the sender-side poll finds the same 'waiting'
	# row (preferring the group) and joins it with no RPC call.
	Net.start_match_discovery(gid, "2p")
	var discovered := await _wait_for_condition(func() -> bool: return MatchState.match_id == mid, 6.0)
	_check("mock: discovery poll finds + joins the waiting match", discovered and Net._p2p_match_id == mid)
	Net.cancel_p2p_search()
	MatchState.clear()
	# --- Invite join fix (2026-11-28 round 3): the two phones sent
	# invites to EACH OTHER, so two matches existed with the same
	# players and each phone joined its own — both waited forever in
	# different channels. These tests prove the tick polls for an
	# existing match BEFORE calling the RPC (no second match is
	# formed), and that while a peer has not connected the client
	# migrates to a strictly newer match with the same players.
	# A second accepted group (sent by me, so the mock's inviter-coin
	# check passes — the mock has no profile for user-nimal).
	var sentB := await Friends.send_invite("user-nimal", "Nimal Perera", 100)
	_check("mock: invitefix second group sent", bool(sentB.get("ok", false)))
	var gidB: String = sentB.get("group_id", "")
	var grpB := await Supabase.list_group_invites(gidB)
	var accB := await Friends.accept_invite((grpB.get("data", []) as Array)[0])
	_check("mock: invitefix second group accepted", bool(accB.get("ok", false)))
	Net.start_p2p_invite(gidB, Save.player_name, 1, 100, "2p", 0, true)
	var joined_existing := await _wait_for_condition(func() -> bool: return MatchState.match_id == mid, 6.0)
	_check("mock: invitefix pre-RPC poll joins the existing match, no RPC", joined_existing and Net._p2p_match_id == mid)
	var matches_after := await Supabase._http(HTTPClient.METHOD_GET, "/rest/v1/matches?select=*", {}, true)
	var mrows: Array = matches_after.get("data", []) if matches_after.get("data") is Array else []
	_check("mock: invitefix pre-RPC poll formed no second match", mrows.size() == 1, str(mrows.size()))
	# Settle migration: a newer match with the same players appears
	# (the other phone's RPC fired before either side discovered the
	# first one) — the client must move to it while the peer has not
	# connected, so both phones converge on the same match.
	var rpcB := await Supabase.call_create_match_from_invites(gidB)
	var midB := String((rpcB.get("data", {}) as Dictionary).get("match_id", ""))
	_check("mock: invitefix second match created for the settle test", bool(rpcB.get("ok", false)) and midB != "" and midB != mid)
	var migrated := await _wait_for_condition(func() -> bool: return Net._p2p_match_id == midB, 8.0)
	_check("mock: invitefix settle tick migrates to the newer same-players match", migrated and MatchState.match_id == midB)
	Net.cancel_p2p_search()
	MatchState.clear()
	# --- Round 4 no-refire (incident 2026-11-28 05:18): the OLD
	# accepted group 7710c914 re-fired _on_group_ready on a later
	# launch because refresh() re-tracked it (never consumed ON THAT
	# PHONE) and the group poll fired it again — starting a second
	# resolution loop over a match that already existed. Both groups
	# here (gid, gidB) are ready, NOT consumed, and already have a
	# live match — refresh() must consume them and NOT re-track them,
	# and the group poll must never fire group_ready for them.
	var refire := [0]
	var refire_cb := func(_gid: String, _inv: Array) -> void: refire[0] += 1
	Friends.group_ready.connect(refire_cb)
	_check("mock: round4 handled groups are tracked before refresh", Friends.groups.has(gid) and Friends.groups.has(gidB))
	var ref := await Friends.refresh()
	_check("mock: round4 refresh succeeds", bool(ref.get("ok", false)))
	_check("mock: round4 refresh does not re-track groups with a live match", not Friends.groups.has(gid) and not Friends.groups.has(gidB))
	_check("mock: round4 refresh consumed both handled groups", Save.consumed_invite_groups.has(gid) and Save.consumed_invite_groups.has(gidB))
	Friends._poll_outgoing_groups()
	await get_tree().create_timer(1.0).timeout
	_check("mock: round4 group poll does not re-fire handled groups", refire[0] == 0, str(refire[0]))
	# The _poll_group layer: a ready group that is STILL tracked
	# (never refreshed) but whose match already exists must also
	# not fire — it is consumed by the poll itself. Fresh group so
	# neither earlier test has consumed it.
	var sentR := await Friends.send_invite("user-nimal", "Nimal Perera", 100)
	_check("mock: round4 refire group sent", bool(sentR.get("ok", false)))
	var gidR: String = sentR.get("group_id", "")
	var grpR := await Supabase.list_group_invites(gidR)
	var accR := await Friends.accept_invite((grpR.get("data", []) as Array)[0])
	_check("mock: round4 refire group accepted", bool(accR.get("ok", false)))
	var rpcR := await Supabase.call_create_match_from_invites(gidR)
	_check("mock: round4 refire group match formed", bool(rpcR.get("ok", false)) and bool((rpcR.get("data", {}) as Dictionary).get("ok", false)))
	_check("mock: round4 refire group is tracked before the poll", Friends.groups.has(gidR))
	Friends._poll_outgoing_groups()
	await get_tree().create_timer(1.0).timeout
	_check("mock: round4 poll consumes a ready group with a live match without firing", refire[0] == 0 and not Friends.groups.has(gidR) and Save.consumed_invite_groups.has(gidR), "refire=%d tracked=%s" % [refire[0], str(Friends.groups.has(gidR))])
	Friends.group_ready.disconnect(refire_cb)
	# --- Queue insert (2026-11-28): the b2706f4 build never joined the
	# queue — its [MATCH] log called String() on the INT table/stake
	# fields, and GDScript 4.3 has no String(int) constructor, so
	# queue_insert threw BEFORE the POST and the caller saw the
	# "(connection failed)" default. These tests prove the POST leaves
	# the phone with the right URL/body/Prefer header, every failure
	# path carries a real non-empty error, and a transport failure
	# retries exactly once then fails fast with the real error.
	var qrow := NetClient.queue_row(Supabase.user_id, Save.player_name, 1, 0, 100, "2p")
	var qins := await Supabase.queue_insert(qrow)
	_check("mock: queue_insert posts the row (regression: String(int) throw)", bool(qins.get("ok", false)))
	var qlast := await Supabase._http(HTTPClient.METHOD_GET, "/__test__/last_post", {}, true)
	var qlp: Dictionary = qlast.get("data", {})
	_check("mock: queue upsert hits the on_conflict URL", String(qlp.get("path", "")).begins_with("/rest/v1/matchmaking_queue?on_conflict=id"), String(qlp.get("path", "")))
	var qlb: Dictionary = qlp.get("body", {})
	_check("mock: queue upsert body has all 7 fields", String(qlb.get("id", "")) == Supabase.user_id and String(qlb.get("user_id", "")) == Supabase.user_id and String(qlb.get("display_name", "")) == Save.player_name and int(qlb.get("level", 0)) == 1 and int(qlb.get("table", -1)) == 0 and int(qlb.get("stake", -1)) == 100 and String(qlb.get("mode", "")) == "2p")
	var qlh: Dictionary = qlp.get("headers", {})
	var qprefer := String(qlh.get("Prefer", qlh.get("prefer", "")))
	_check("mock: queue upsert sends the merge-duplicates Prefer", qprefer.contains("return=representation") and qprefer.contains("resolution=merge-duplicates"), qprefer)
	var qrows := await Supabase._http(HTTPClient.METHOD_GET, "/rest/v1/matchmaking_queue", {}, true)
	_check("mock: queue row landed on the server", (qrows.get("data", []) as Array).size() == 1)
	# Every failure path carries a real non-empty error string.
	var nf := await Supabase._http(HTTPClient.METHOD_GET, "/rest/v1/definitely-not-a-table", {}, true)
	_check("mock: HTTP 404 returns a real non-empty error", not bool(nf.get("ok", false)) and String(nf.get("error", "")) != "", String(nf.get("error", "")))
	Supabase.set_config("http://127.0.0.1:9", "test-anon-key")
	var dead := await Supabase._http(HTTPClient.METHOD_GET, "/rest/v1/profiles", {}, true)
	_check("mock: transport failure returns status 0 + a real error (never the bare default)", not bool(dead.get("ok", false)) and int(dead.get("status", 0)) == 0 and String(dead.get("error", "")) != "" and String(dead.get("error", "")) != "connection failed", String(dead.get("error", "")))
	# Transport failure retries exactly once, then fails fast with the
	# real error. The counting server accepts and instantly drops the
	# connection (status 0 both times); _process drains it. Point the
	# client AT the counting server first (the dead-port config above
	# would never reach it).
	_count_server = TCPServer.new()
	_count_accepted = 0
	_counting = _count_server.listen(18081) == OK
	_check("mock: counting server listens for the retry test", _counting)
	if _counting:
		Supabase.set_config("http://127.0.0.1:18081", "test-anon-key")
		var qdead := await Supabase.queue_insert(qrow)
		await get_tree().create_timer(0.5).timeout
		_check("mock: queue_insert on a dead connection fails fast with the real error", not bool(qdead.get("ok", false)) and String(qdead.get("error", "")).begins_with("Connection failed ("), String(qdead.get("error", "")))
		_check("mock: transport failure retried exactly once (2 attempts)", _count_accepted == 2, str(_count_accepted))
		_counting = false
		_count_server.stop()
		_count_server = null
	Supabase.set_config(MOCK_URL, "test-anon-key", "")
	# Back on the mock: the row is still there (the dead attempts never
	# reached it) — clean it up so later tests see a fresh queue.
	var qdel := await Supabase.queue_delete(Supabase.user_id)
	_check("mock: queue row deleted after the test", bool(qdel.get("ok", false)))
	# Net-level: start_p2p_search against the mock joins the queue and
	# keeps searching (no queue_failed) — the full path the user taps.
	# A FRESH player id: the mock still holds the invite match from
	# the section above, and the search tick's matches poll would
	# legitimately join it (the player IS in it) — that would end the
	# search before the check. The fresh id has no matches, so the
	# search stays searching. Restore the real uid right after.
	var search_uid := Supabase.user_id
	Supabase.user_id = "22222222-3333-4444-5555-666666666666"
	var qfailed: Array = []
	var qfail_cb := func(msg: String) -> void: qfailed.append(msg)
	Net.queue_failed.connect(qfail_cb)
	Net.start_p2p_search(Save.player_name, 1, 0, 100, "2p")
	await get_tree().create_timer(1.0).timeout
	_check("mock: start_p2p_search joins the queue with no failure", qfailed.is_empty() and Net._p2p_searching, JSON.stringify(qfailed))
	# Self-heal (2026-11-28 round 3): the live log showed find_match
	# answering "You are not in the queue." when the tick fired before
	# the async insert landed. The tick now re-inserts the row and
	# keeps searching instead of treating it as a dead end.
	await get_tree().create_timer(0.5).timeout
	await Supabase.queue_delete("22222222-3333-4444-5555-666666666666")
	await get_tree().create_timer(4.0).timeout
	var qafter := await Supabase._http(HTTPClient.METHOD_GET, "/rest/v1/matchmaking_queue?select=*", {}, true)
	var qrows_heal: Array = qafter.get("data", []) if qafter.get("data") is Array else []
	_check("mock: invitefix self-heal re-inserts the queue row", qrows_heal.any(func(r: Dictionary) -> bool: return String(r.get("id", "")) == "22222222-3333-4444-5555-666666666666"), JSON.stringify(qrows_heal))
	_check("mock: invitefix self-heal keeps searching (no queue_failed)", qfailed.is_empty() and Net.is_p2p_searching(), JSON.stringify(qfailed))
	Net.cancel_p2p_search()
	Net.queue_failed.disconnect(qfail_cb)
	Supabase.user_id = search_uid
	await Supabase.queue_delete("22222222-3333-4444-5555-666666666666")
	# RPC ok:false survival (2026-11-28 round 3): a group that is not
	# fully accepted yet answers the RPC with {"ok": false} — the old
	# tick swallowed it with NO log. The tick must log it and keep
	# searching, not fail. A FRESH player id (as above): the pre-RPC
	# poll must find no match for this id, so the RPC actually runs.
	var sentC := await Friends.send_invite("user-nimal", "Nimal Perera", 100)
	_check("mock: invitefix pending group sent", bool(sentC.get("ok", false)))
	var gidC: String = sentC.get("group_id", "")
	var rpc_uid := Supabase.user_id
	Supabase.user_id = "33333333-4444-5555-6666-777777777777"
	Net.start_p2p_invite(gidC, Save.player_name, 1, 100, "2p", 0, true)
	await get_tree().create_timer(3.5).timeout
	_check("mock: invitefix RPC ok:false is survived (still searching)", Net._p2p_invite_searching)
	Net.cancel_p2p_search()
	Supabase.user_id = rpc_uid
	# --- 4p group: send to 3, all accept -> ready ---
	var targets := [
		{"id": "user-nimal", "name": "Nimal Perera"},
		{"id": "user-saman", "name": "Saman"},
		{"id": "user-kasun", "name": "Kasun"},
	]
	var sent4 := await Friends.send_group_invite(targets, 200)
	_check("mock: 4p invite sent to 3 friends", bool(sent4.get("ok", false)))
	var gid4: String = sent4.get("group_id", "")
	var grp4 := await Supabase.list_group_invites(gid4)
	var rows4: Array = grp4.get("data", [])
	_check("mock: 4p group has 3 rows, waiting", rows4.size() == 3 and Friends.group_state(rows4) == "waiting")
	for r in rows4:
		await Supabase.update_invite(String(r.get("id", "")), "accepted")
	var grp4b := await Supabase.list_group_invites(gid4)
	_check("mock: 4p group ready after all accept", Friends.group_state(grp4b.get("data", [])) == "ready")
	var players: Array = Friends.group_players(grp4b.get("data", []), Save.account_id, Save.player_name)
	_check("mock: 4p group players — inviter + 3 invitees", players.size() == 4 and String(players[0].get("name", "")) == "Test Player")
	# --- Realtime: connect, then an invite arrives live ---
	Friends.start_listening()
	var connected := await _wait_for_signal(Supabase.realtime_connected, 5.0)
	_check("mock: Realtime channel joined", connected)
	var live_invite := SupabaseClient.invite_row("grp-live", "user-nimal", Save.account_id, "Nimal Perera", "Test Player", "2p", 50)
	var live_sent := await Supabase.send_invite(live_invite)
	_check("mock: live invite created", bool(live_sent.get("ok", false)))
	var arrived := await _wait_for_condition(func() -> bool: return Friends.pending_count() > 0, 5.0)
	_check("mock: Realtime invite arrived in the invite box", arrived)
	# --- Google loopback: begin sign-in, fake the browser callback ---
	var started := Accounts.begin_google_sign_in()
	_check("mock: Google loopback server started", started)
	if started:
		var http := HTTPRequest.new()
		add_child(http)
		http.request("http://127.0.0.1:8765/callback?code=TESTCODE")
		var gok := await _wait_for_signal(Accounts.google_finished, 5.0)
		_check("mock: Google sign-in finished via loopback", gok)
		_check("mock: Google Gmail linked", Save.account_gmail == "google-user@gmail.com" and Accounts.is_verified())
		http.queue_free()
	# --- Google deep link: begin, then the native side writes the file ---
	var started2 := Accounts.begin_google_sign_in()
	_check("mock: Google deep-link flow started (no client id)", started2)
	if started2:
		var f := FileAccess.open(Supabase.AUTH_CALLBACK_FILE, FileAccess.WRITE)
		f.store_string("com.musehiro.carrom://auth-callback?code=TESTCODE&state=x")
		f.close()
		var gok2 := await _wait_for_signal(Accounts.google_finished, 5.0)
		_check("mock: Google sign-in finished via deep-link file", gok2)
		_check("mock: deep-link Gmail linked", Save.account_gmail == "google-user@gmail.com" and Accounts.is_verified())
	# --- Google paste-code fallback: full URL, then a bare code ---
	var started3 := Accounts.begin_google_sign_in()
	_check("mock: Google paste flow started", started3)
	if started3:
		var pasted := Accounts.finish_google_with_pasted_code("com.musehiro.carrom://auth-callback?code=TESTCODE&state=x")
		_check("mock: paste-code accepted while pending", pasted)
		var gok3 := await _wait_for_signal(Accounts.google_finished, 5.0)
		_check("mock: Google sign-in finished via pasted URL", gok3)
	var started4 := Accounts.begin_google_sign_in()
	_check("mock: Google bare-code flow started", started4)
	if started4:
		var pasted4 := Accounts.finish_google_with_pasted_code("TESTCODE")
		_check("mock: bare code accepted while pending", pasted4)
		var gok4 := await _wait_for_signal(Accounts.google_finished, 5.0)
		_check("mock: Google sign-in finished via pasted bare code", gok4)
	# --- Google paste with nothing pending is refused ---
	var pasted5 := Accounts.finish_google_with_pasted_code("TESTCODE")
	_check("mock: paste-code refused when nothing is pending", not pasted5)
	# --- v7 native Google sign-in: the in-app chooser, no browser ---
	# The mock plugin stands in for the real GodotGoogleSignIn plugin
	# (same signIn + signals); the mock server accepts the test ID
	# token "IDTOKEN-<email>" as the id_token grant. The native path
	# must claim/restore exactly like the browser path — and must
	# NEVER wipe the existing account: give the local profile NEWER
	# progress first (coins 2500 > the cloud's 1000), sign in natively
	# as the same Gmail, and prove the local progress wins and lands
	# in the cloud (no reset to 1000, no sign-out anywhere).
	Supabase.set_config(MOCK_URL, "test-anon-key", "test-web-client-id.apps.googleusercontent.com")
	var native_mock := MockGooglePlugin.new()
	Accounts.set_google_signin_test_plugin(native_mock)
	_check("mock: native chooser is available with a client id", Accounts.native_google_available())
	# The id_token grant itself (Supabase client level): a good token
	# returns a session, a bad one fails with a real error, an empty
	# one refuses without any network.
	var idtok := await Supabase.sign_in_with_id_token("IDTOKEN-google-user@gmail.com")
	_check("mock: id_token grant returns a session", bool(idtok.get("ok", false)) and Supabase.user_id != "" and Supabase.access_token != "")
	var idbad := await Supabase.sign_in_with_id_token("NOT-A-TOKEN")
	_check("mock: bad ID token fails with a real error", not bool(idbad.get("ok", false)) and String(idbad.get("error", "")) != "")
	var idempty := await Supabase.sign_in_with_id_token("")
	_check("mock: empty ID token refuses fast", not bool(idempty.get("ok", false)))
	# Local progress NEWER than the cloud: the native sign-in must
	# keep it (last-write-wins) and push it up — the exact regression
	# the user fears (coins wiped to 1000 on a new sign-in). The last
	# sync is stamped a minute ago first: the F6 guard treats a save
	# within 1 s of the last sync as the sync's own save (no new
	# progress), and this test's sections run seconds apart — without
	# the stamp the local row would carry no updated_at and the cloud
	# would win by design, not by bug.
	Save.account_synced_at = int(Time.get_unix_time_from_system()) - 60
	Save.coins = 2500
	Save.xp = 700
	# v8.2: a unique local name — the loopback sections already made a
	# google-user cloud row named "Test Player", and the upsert below
	# would 409 on the lower(display_name) unique index (live + mock).
	Save.player_name = "Native Tester"
	Save.save()
	var nok := [false]
	var nfired := await _begin_native_and_wait(Accounts.begin_native_google_sign_in, 5.0, nok)
	_check("mock: native Google sign-in finished", nfired)
	_check("mock: native Google sign-in succeeded", bool(nok[0]))
	_check("mock: native plugin received the Web client id", native_mock.last_client_id == "test-web-client-id.apps.googleusercontent.com" and native_mock.calls == 1)
	_check("mock: native Gmail linked", Save.account_gmail == "google-user@gmail.com" and Accounts.is_verified())
	_check("mock: native sign-in kept the local progress (no wipe to 1000)", Save.coins == 2500 and Save.xp == 700)
	var nrow := await Supabase.get_profile_by_gmail("google-user@gmail.com")
	_check("mock: native sign-in pushed the newer local profile to the cloud", int((nrow.get("data", {}) as Dictionary).get("coins", 0)) == 2500)
	_check("mock: native sign-in persisted the session", Save.session_refresh_token != "" and Supabase.refresh_token == Save.session_refresh_token)
	# --- v7 native: a second begin while the chooser is showing does
	# not restart it — one chooser, one plugin call, one finish. The
	# mock answers on the next frame here (mode "deferred"): a
	# synchronous mock would already have returned its token — and
	# ended the pending state — before the second begin, so there
	# would be no chooser-showing window to dedup against at all.
	native_mock.mode = "deferred"
	native_mock.calls = 0
	var dd1 := Accounts.begin_native_google_sign_in()
	var dd2 := Accounts.begin_native_google_sign_in()
	_check("mock: second native begin while one is showing does not restart the chooser", dd1 and dd2 and native_mock.calls == 1, str(native_mock.calls))
	var ddok := await _wait_for_signal(Accounts.google_finished, 5.0)
	_check("mock: deduped native sign-in still finishes", ddok)
	_check("mock: deduped native sign-in kept the account", Save.account_gmail == "google-user@gmail.com" and Save.coins == 2500)
	native_mock.mode = "success"
	# --- v7 native: unavailable without a client id, browser fallback intact ---
	Supabase.set_config(MOCK_URL, "test-anon-key", "")
	_check("mock: native chooser refuses without a client id", not Accounts.native_google_available() and not Accounts.begin_native_google_sign_in())
	var fb_started := Accounts.begin_google_sign_in()
	_check("mock: browser fallback still starts without a client id", fb_started)
	if fb_started:
		Accounts.cancel_pending_return()
	# --- v7 native: cancel + failure surface, account untouched ---
	Supabase.set_config(MOCK_URL, "test-anon-key", "test-web-client-id.apps.googleusercontent.com")
	native_mock.mode = "cancel"
	var cok := [false]
	var cfired := await _begin_native_and_wait(Accounts.begin_native_google_sign_in, 5.0, cok)
	_check("mock: native cancel finishes the signal", cfired)
	_check("mock: native cancel reports failure, not success", not bool(cok[0]))
	_check("mock: native cancel leaves the account alone", Save.account_gmail == "google-user@gmail.com" and Save.coins == 2500 and Accounts.is_verified())
	native_mock.mode = "fail"
	var fok := [false]
	var ffired := await _begin_native_and_wait(Accounts.begin_native_google_sign_in, 5.0, fok)
	_check("mock: native failure finishes the signal", ffired)
	_check("mock: native failure reports failure, not success", not bool(fok[0]))
	_check("mock: native failure leaves the account alone", Save.account_gmail == "google-user@gmail.com" and Save.coins == 2500)
	native_mock.mode = "success"
	# --- v8.1: _complete_sign_in fail-safe — a failed profile lookup
	# must return an error, NEVER fall through to an unconditional
	# _cloud_upsert() of the local profile (that would overwrite the
	# player's real cloud row with a fresh local one).
	native_mock.email = "lookup-fail@gmail.com"
	native_mock.token = "IDTOKEN-lookup-fail@gmail.com"
	native_mock.display_name = "Lookup Fail"
	await _set_fail_profiles(true)
	var lok := [false]
	var lfired := await _begin_native_and_wait(Accounts.begin_native_google_sign_in, 5.0, lok)
	_check("mock v8.1: native sign-in with a failing profile lookup finishes", lfired)
	_check("mock v8.1: failing profile lookup reports failure, not success", not bool(lok[0]))
	_check("mock v8.1: failing lookup leaves the account alone", Save.account_gmail == "google-user@gmail.com" and Save.coins == 2500)
	await _set_fail_profiles(false)
	var lrow := await Supabase.get_profile_by_gmail("lookup-fail@gmail.com")
	_check("mock v8.1: failing lookup created NO cloud profile (no upsert)", bool(lrow.get("ok", false)) and (lrow.get("data", {}) as Dictionary).is_empty())
	# --- v8.1: auth screen — an existing Gmail routes to SIGN IN, and
	# a failed native attempt sends the next Google tap to the browser.
	# The auth screen is built directly (the mock scene has real
	# autoloads, like the home SIGN OUT checks below).
	# A clean local slate first (no account): a fresh registration
	# WOULD have succeeded if the routing had not fired. Session
	# tokens are kept — the restore checks below need them.
	Save.account_gmail = ""
	Save.account_id = ""
	Save.account_verified = false
	Save.account_created_at = ""
	Save.account_synced_at = 0
	Save.player_name = "Player"
	Save.save()
	var auth = load("res://scripts/auth_screen.gd").new()
	add_child(auth)
	await get_tree().create_timer(0.3).timeout
	auth._name_edit.text = "Someone Else"
	auth._gmail_edit.text = "test.player@gmail.com"
	auth._on_action_pressed()
	var routed := await _wait_for_condition(func() -> bool: return auth._mode == "signin", 5.0)
	_check("mock v8.1: existing Gmail routes to the SIGN IN tab", routed)
	_check("mock v8.1: routing keeps the Gmail typed in", auth._gmail_edit.text == "test.player@gmail.com")
	_check("mock v8.1: routing creates no fresh local account", not Accounts.has_account())
	_check("mock v8.1: routing says the account already exists", auth._info_label.text.contains("already exists"))
	_check("mock v8.1: verify-later is never offered for an existing Gmail", not auth._verify_later_button.visible)
	# A brand-new Gmail on the REGISTER tab proceeds to the code row.
	auth._set_mode("register")
	auth._name_edit.text = "Brand New"
	auth._gmail_edit.text = "brand.new@gmail.com"
	auth._on_action_pressed()
	var code_shown := await _wait_for_condition(func() -> bool: return auth._code_row.visible, 5.0)
	_check("mock v8.1: a new Gmail on REGISTER proceeds to the code row", code_shown)
	_check("mock v8.1: verify-later IS offered for a new Gmail", auth._verify_later_button.visible)
	# A native failure through the auth screen arms the browser
	# fallback for the NEXT Google tap.
	native_mock.mode = "fail"
	var gseen := [false]
	var gok := [false]
	var gcb := func(ok: bool, _m: String = "") -> void:
		gseen[0] = true
		gok[0] = ok
	Accounts.google_finished.connect(gcb)
	auth._google_button.pressed.emit()
	var gw := await _wait_for_condition(func() -> bool: return gseen[0], 5.0)
	Accounts.google_finished.disconnect(gcb)
	_check("mock v8.1: native failure through the auth screen finishes", gw)
	_check("mock v8.1: native failure reports failure", not bool(gok[0]))
	_check("mock v8.1: failed native attempt arms the browser fallback", auth._native_failed_once)
	var calls_before := native_mock.calls
	auth._google_button.pressed.emit()
	await get_tree().create_timer(0.3).timeout
	_check("mock v8.1: next Google tap goes to the browser, not native again", native_mock.calls == calls_before, str(native_mock.calls))
	_check("mock v8.1: browser return is pending after the fallback tap", Accounts.is_return_pending())
	Accounts.cancel_pending_return()
	auth._set_google_pending(false)
	# v8.2: the auth screen has NO "Play as Guest" button any more
	# (everyone is already in as an anonymous guest) — its exit is
	# the small BACK TO HOME button, which emits back_chosen and
	# takes the player home without creating an account.
	var auth_btns: Array = []
	_collect_button_texts(auth, auth_btns)
	_check("mock v8.2: auth screen has no Play as Guest button", not ("Play as Guest" in auth_btns))
	var back_seen := [false]
	var gcb2 := func() -> void: back_seen[0] = true
	auth.back_chosen.connect(gcb2)
	auth._back_button.pressed.emit()
	_check("mock v8.2: BACK TO HOME on the auth screen emits back_chosen", back_seen[0])
	auth.queue_free()
	native_mock.mode = "success"
	native_mock.email = "google-user@gmail.com"
	native_mock.token = "IDTOKEN-google-user@gmail.com"
	native_mock.display_name = "Google User"
	Accounts.set_google_signin_test_plugin(null)
	_check("mock: native chooser unavailable after the test plugin is cleared", not Accounts.native_google_available())
	Supabase.set_config(MOCK_URL, "test-anon-key", "")
	# --- v11 session restore: simulated restart (in-memory session
	# cleared, saved tokens kept) -> restore brings it back, rotated ---
	var saved_refresh := Save.session_refresh_token
	var saved_uid := Supabase.user_id
	_check("mock: a saved refresh token exists before the restart", saved_refresh != "" and saved_uid != "")
	Supabase.access_token = ""
	Supabase.user_id = ""
	Supabase.refresh_token = ""
	var restored := await Accounts.restore_session()
	_check("mock: saved session restores after a restart", bool(restored.get("ok", false)) and Supabase.user_id == saved_uid)
	_check("mock: refresh rotated the tokens", Supabase.access_token != "" and Supabase.access_token != "tok-" + saved_uid and Supabase.refresh_token == "ref-refreshed-" + saved_uid)
	_check("mock: rotated tokens persisted", Save.session_refresh_token == Supabase.refresh_token and Save.session_access_token == Supabase.access_token)
	_check("mock: restored account id is the Auth uid", Save.account_id == saved_uid)
	# --- Failed refresh: bad token -> needs sign-in, tokens cleared ---
	Save.session_refresh_token = "ref-no-such-user"
	Save.session_access_token = "tok-no-such-user"
	Save.save()
	Supabase.access_token = ""
	Supabase.user_id = ""
	Supabase.refresh_token = ""
	var bad := await Accounts.restore_session()
	_check("mock: bad refresh token fails the restore", not bool(bad.get("ok", false)))
	_check("mock: failed refresh needs sign-in again", Accounts.session_needs_sign_in())
	_check("mock: failed refresh clears the saved tokens", Save.session_refresh_token == "" and Save.session_access_token == "" and Supabase.user_id == "")
	# --- Restore with no saved session fails fast (no network) ---
	var none := await Accounts.restore_session()
	_check("mock: restore with no saved session fails fast", not bool(none.get("ok", false)))
	# --- v11 re-sign-in entry: the home screen carries a small SIGN OUT
	# button that emits sign_out_requested (Main signs out and shows
	# the auth screen again). Checked here, not in test_runner: in -s
	# script mode home.gd's first compile runs before the autoloads
	# register, so the Friends autoload is a bare Node and HomeScreen
	# _ready dies on Friends.invites_changed — in this scene the
	# autoloads are real, so the screen builds as on the phone. Placed
	# right after the failed-refresh checks: this is the exact moment
	# the player needs the button (lobby says "sign in again").
	var home = load("res://scripts/home.gd").new()
	add_child(home)
	var btn_texts: Array = []
	_collect_button_texts(home, btn_texts)
	_check("mock: home has a SIGN OUT button", "SIGN OUT" in btn_texts)
	_check("mock: sign-out button is visible", home._sign_out_button.visible)
	_check("mock v8.1: home shows SIGN OUT with an account", home._sign_out_button.visible)
	_check("mock v8.2: home hides SIGN IN with an account", not home._sign_in_button.visible)
	_check("mock: home has the sign_out_requested signal", home.has_signal("sign_out_requested"))
	var signout_seen := {"fired": false}
	home.sign_out_requested.connect(func() -> void: signout_seen["fired"] = true)
	home._sign_out_button.pressed.emit()
	_check("mock: pressing SIGN OUT emits sign_out_requested", bool(signout_seen["fired"]))
	home.queue_free()
	# --- Sign-out clears the saved session ---
	# (put a session back first so sign-out has something to clear)
	Save.session_refresh_token = saved_refresh
	Save.save()
	Supabase.access_token = "tok-" + saved_uid
	Supabase.user_id = saved_uid
	Supabase.refresh_token = saved_refresh
	Accounts.sign_out()
	_check("mock: sign-out clears the saved session", Save.session_refresh_token == "" and Save.session_access_token == "" and Supabase.refresh_token == "" and Supabase.user_id == "")
	_check("mock: sign-out clears the needs-sign-in flag", not Accounts.session_needs_sign_in())
	# --- v8.2: home with NO account offers SIGN IN ---
	var home2 = load("res://scripts/home.gd").new()
	add_child(home2)
	var btn_texts2: Array = []
	_collect_button_texts(home2, btn_texts2)
	_check("mock v8.2: home has a SIGN IN button", "SIGN IN" in btn_texts2)
	_check("mock v8.2: sign-in button is visible with no account", home2._sign_in_button.visible)
	_check("mock v8.2: sign-out button is hidden with no account", not home2._sign_out_button.visible)
	# v8.2: with no account AND no identity the banner stays hidden
	# (the footer SIGN IN pill is the entry point; the SAVE banner
	# is only for an anonymous guest — covered by the link sections).
	_check("mock v8.2: no-account banner stays hidden (footer SIGN IN is the entry point)", not home2._verify_box.visible)
	var reg_seen := {"fired": false}
	home2.sign_in_requested.connect(func() -> void: reg_seen["fired"] = true)
	home2._sign_in_button.pressed.emit()
	_check("mock v8.2: pressing SIGN IN emits sign_in_requested", bool(reg_seen["fired"]))
	home2.queue_free()
	# --- v8.1: a never-synced local profile never beats a cloud row ---
	# A guest plays locally (coins 5000, matches played), then signs in
	# with the Gmail that already has a cloud profile — the CLOUD row
	# (1000 coins) must win, not the fresh local progress uploaded
	# over it.
	Save.coins = 5000
	Save.matches_played = 5
	Save.save()
	var gsent := await Accounts.request_login_code("test.player@gmail.com")
	_check("mock v8.1: guest OTP code sent", bool(gsent.get("ok", false)))
	var glogin := await Accounts.verify_code_and_login("test.player@gmail.com", "123456", false)
	_check("mock v8.1: guest sign-in succeeds", bool(glogin.get("ok", false)))
	_check("mock v8.1: never-synced local progress does NOT overwrite the cloud row", Save.coins == 1000, str(Save.coins))
	# --- v8.2: Google LINK (native) — same user id, same profile ---
	# An anonymous guest with a claimed name + progress links Google:
	# the session comes back for the SAME uid, the Gmail is set, the
	# coins/XP carry over, and the cloud row gains the Gmail.
	# The native chooser needs the Web client id back (line 717's
	# set_config cleared it for the no-client-id checks above).
	Supabase.set_config(MOCK_URL, "test-anon-key", "test-web-client-id.apps.googleusercontent.com")
	Accounts.sign_out()
	Save.player_name = "Player"
	Save.save()
	var anon_link := await Accounts.ensure_anonymous_session()
	_check("mock v8.2: anon session created for the link test", bool(anon_link.get("ok", false)) and Accounts.is_anonymous())
	var anon_uid := Supabase.user_id
	Save.coins = 1234
	Save.xp = 700
	Save.save()
	var claim_link := await Accounts.claim_display_name("Anon Hero")
	_check("mock v8.2: anon claims a name before linking", bool(claim_link.get("ok", false)) and Save.player_name == "Anon Hero")
	native_mock.mode = "success"
	native_mock.email = "link-user@gmail.com"
	native_mock.token = "IDTOKEN-link-user@gmail.com"
	native_mock.display_name = "Link User"
	Accounts.set_google_signin_test_plugin(native_mock)
	var link_ok := [false]
	var link_fired := await _begin_native_link_and_wait(Accounts.begin_native_google_link, 5.0, link_ok)
	_check("mock v8.2: native link finished", link_fired)
	_check("mock v8.2: native link succeeded", bool(link_ok[0]))
	_check("mock v8.2: link keeps the SAME user id (no new account)", Supabase.user_id == anon_uid)
	_check("mock v8.2: link sets the Gmail + verified", Save.account_gmail == "link-user@gmail.com" and Accounts.is_verified())
	_check("mock v8.2: link keeps the anon coins/XP (no wipe)", Save.coins == 1234 and Save.xp == 700)
	var idents := await Supabase.get_user_identities()
	var id_list: Array = idents.get("identities", [])
	var has_google := false
	for ident in id_list:
		if ident is Dictionary and String(ident.get("provider", "")) == "google":
			has_google = true
	_check("mock v8.2: link attached a google identity", bool(idents.get("ok", false)) and has_google)
	var link_row := await Supabase.get_profile_by_gmail("link-user@gmail.com")
	_check("mock v8.2: linked cloud row carries the gmail + name + coins", bool(link_row.get("ok", false)) and String((link_row.get("data", {}) as Dictionary).get("display_name", "")) == "Anon Hero" and int((link_row.get("data", {}) as Dictionary).get("coins", 0)) == 1234)
	# Home: a linked account sees no SAVE banner, SIGN OUT not SIGN IN.
	var home_link = load("res://scripts/home.gd").new()
	add_child(home_link)
	_check("mock v8.2: SAVE banner hidden once linked", not home_link._verify_box.visible)
	_check("mock v8.2: SIGN OUT shown once linked", home_link._sign_out_button.visible)
	_check("mock v8.2: SIGN IN hidden once linked", not home_link._sign_in_button.visible)
	home_link.queue_free()
	# --- v8.2: Google LINK (browser PKCE) — same user id via the code ---
	Accounts.sign_out()
	Save.player_name = "Player"
	Save.save()
	var anon_b := await Accounts.ensure_anonymous_session()
	_check("mock v8.2: anon session created for the browser link", bool(anon_b.get("ok", false)))
	var anon_b_uid := Supabase.user_id
	var claim_b := await Accounts.claim_display_name("Browser Hero")
	_check("mock v8.2: anon claims a name before the browser link", bool(claim_b.get("ok", false)))
	# The link authorize URL itself (GoTrue GET, skip_http_redirect).
	var link_fetched := await Supabase.fetch_link_identity_url("test-verifier-xyz")
	_check("mock v8.2: link authorize URL fetched", bool(link_fetched.get("ok", false)) and String(link_fetched.get("url", "")).contains("accounts.google.com"))
	var blink_seen := [false]
	var blink_ok := [false]
	var blink_cb := func(ok: bool, _m: String = "") -> void:
		blink_seen[0] = true
		blink_ok[0] = ok
	Accounts.google_link_finished.connect(blink_cb)
	var blink_started := await Accounts.begin_google_link()
	_check("mock v8.2: browser link started", blink_started)
	if blink_started:
		var bf := FileAccess.open(Supabase.AUTH_CALLBACK_FILE, FileAccess.WRITE)
		bf.store_string("com.musehiro.carrom://auth-callback?code=LINKCODE-" + anon_b_uid + ":browserlink@gmail.com&state=x")
		bf.close()
		var blink_done := await _wait_for_condition(func() -> bool: return blink_seen[0], 5.0)
		_check("mock v8.2: browser link finished via the callback file", blink_done)
		_check("mock v8.2: browser link succeeded", bool(blink_ok[0]))
		_check("mock v8.2: browser link keeps the SAME user id", Supabase.user_id == anon_b_uid)
		_check("mock v8.2: browser link sets the Gmail", Save.account_gmail == "browserlink@gmail.com" and Accounts.is_verified())
	Accounts.google_link_finished.disconnect(blink_cb)
	# --- v8.2: already-linked Google identity -> plain error, anon kept ---
	# Native first: the link seam makes the id_token grant 422.
	Accounts.sign_out()
	Save.player_name = "Player"
	Save.save()
	var anon_al := await Accounts.ensure_anonymous_session()
	_check("mock v8.2: anon session created for the already-linked test", bool(anon_al.get("ok", false)))
	var anon_al_uid := Supabase.user_id
	var claim_al := await Accounts.claim_display_name("Already Linked")
	_check("mock v8.2: anon claims a name before the already-linked test", bool(claim_al.get("ok", false)))
	Accounts.set_google_signin_test_plugin(native_mock)
	native_mock.mode = "success"
	native_mock.email = "someone-else@gmail.com"
	native_mock.token = "IDTOKEN-someone-else@gmail.com"
	native_mock.display_name = "Someone Else"
	await _set_link_already_linked(true)
	var al_ok := [true]
	var al_msg := [""]
	var al_seen := [false]
	var al_cb := func(ok: bool, msg: String = "") -> void:
		al_seen[0] = true
		al_ok[0] = ok
		al_msg[0] = msg
	Accounts.google_link_finished.connect(al_cb)
	var al_started := Accounts.begin_native_google_link()
	_check("mock v8.2: already-linked native link started", al_started)
	var al_done := await _wait_for_condition(func() -> bool: return al_seen[0], 5.0)
	_check("mock v8.2: already-linked link finished", al_done)
	_check("mock v8.2: already-linked reports failure, not success", not bool(al_ok[0]))
	_check("mock v8.2: already-linked message is the plain already_linked outcome", al_msg[0] == "already_linked", al_msg[0])
	_check("mock v8.2: already-linked keeps the SAME anon session", Supabase.user_id == anon_al_uid and Accounts.is_anonymous())
	_check("mock v8.2: already-linked sets no Gmail", Save.account_gmail == "")
	Accounts.google_link_finished.disconnect(al_cb)
	await _set_link_already_linked(false)
	var al_rows := await Supabase._http(HTTPClient.METHOD_GET, "/rest/v1/profiles?id=eq." + anon_al_uid, {}, true)
	var al_row: Dictionary = ((al_rows.get("data", []) as Array)[0] if (al_rows.get("data", []) as Array).size() == 1 else {})
	_check("mock v8.2: already-linked wrote no Gmail to the anon row", not str(al_row.get("gmail", "")).contains("someone-else"), str(al_row.get("gmail", "")))
	# Browser flavour: the LINKFAIL code 422s at the exchange, and the
	# same already_linked outcome surfaces (same anon session kept).
	var bl_seen := [false]
	var bl_msg := [""]
	var bl_cb := func(ok: bool, msg: String = "") -> void:
		bl_seen[0] = true
		bl_msg[0] = msg
	Accounts.google_link_finished.connect(bl_cb)
	var bl_started := await Accounts.begin_google_link()
	_check("mock v8.2: browser already-linked flow started", bl_started)
	if bl_started:
		var blf := FileAccess.open(Supabase.AUTH_CALLBACK_FILE, FileAccess.WRITE)
		blf.store_string("com.musehiro.carrom://auth-callback?code=LINKFAIL-x&state=x")
		blf.close()
		var bl_done := await _wait_for_condition(func() -> bool: return bl_seen[0], 5.0)
		_check("mock v8.2: browser already-linked finished", bl_done)
		_check("mock v8.2: browser already-linked message is already_linked", bl_msg[0] == "already_linked", bl_msg[0])
		_check("mock v8.2: browser already-linked keeps the anon session", Accounts.is_anonymous() and Supabase.user_id == anon_al_uid)
	Accounts.google_link_finished.disconnect(bl_cb)
	# --- v8.2: restore — an anon player signs in as a returning Google
	# player (Bm Sirimanna, 900 coins, level 3) and the CLOUD row wins
	# unconditionally; the local anon progress is abandoned, never
	# uploaded, never merged.
	# Phase 1: create the Google account + seed its cloud row.
	Accounts.sign_out()
	Save.player_name = "Player"
	Save.coins = 1000
	Save.xp = 0
	Save.save()
	native_mock.mode = "success"
	native_mock.email = "bmsirimanna@gmail.com"
	native_mock.token = "IDTOKEN-bmsirimanna@gmail.com"
	native_mock.display_name = "Bm Sirimanna"
	Accounts.set_google_signin_test_plugin(native_mock)
	var bm_first_ok := [false]
	var bm_first := await _begin_native_and_wait(Accounts.begin_native_google_sign_in, 5.0, bm_first_ok)
	_check("mock v8.2: first Bm sign-in finished", bm_first)
	_check("mock v8.2: first Bm sign-in succeeded", bool(bm_first_ok[0]))
	var bm_uid := Supabase.user_id
	var bm_row := SupabaseClient.profile_row(bm_uid, "bmsirimanna@gmail.com", "Bm Sirimanna", 900, 1000, 12, 8, 5, 1, ["classic"], ["classic"], "classic", "classic")
	var bm_seed := await Supabase.upsert_profile(bm_row)
	_check("mock v8.2: Bm cloud row seeded (900 coins, level 3)", bool(bm_seed.get("ok", false)))
	# Phase 2: fresh anon guest with LOCAL progress, then sign in as Bm.
	Accounts.sign_out()
	Save.player_name = "Player"
	Save.save()
	var anon_r := await Accounts.ensure_anonymous_session()
	_check("mock v8.2: anon session created for the restore test", bool(anon_r.get("ok", false)))
	var anon_r_uid := Supabase.user_id
	Save.coins = 5000
	Save.xp = 0
	Save.matches_played = 9
	Save.save()
	var claim_r := await Accounts.claim_display_name("Anon Restore")
	_check("mock v8.2: anon claims a name before restoring", bool(claim_r.get("ok", false)))
	var bm_ok := [false]
	var bm_fired := await _begin_native_and_wait(Accounts.begin_native_google_sign_in, 5.0, bm_ok)
	_check("mock v8.2: Bm restore sign-in finished", bm_fired)
	_check("mock v8.2: Bm restore sign-in succeeded", bool(bm_ok[0]))
	_check("mock v8.2: cloud row wins — 900 coins restored", Save.coins == 900, str(Save.coins))
	_check("mock v8.2: cloud row wins — level 3 restored", Save.level() == 3, str(Save.level()))
	_check("mock v8.2: cloud row wins — name restored", Save.player_name == "Bm Sirimanna")
	_check("mock v8.2: cloud row wins — session is the Google user", Supabase.user_id == bm_uid)
	var bm_after := await Supabase.get_profile_by_gmail("bmsirimanna@gmail.com")
	_check("mock v8.2: Bm cloud row still 900 coins (anon never overwrote it)", int((bm_after.get("data", {}) as Dictionary).get("coins", 0)) == 900)
	var bm_rows := await Supabase._http(HTTPClient.METHOD_GET, "/rest/v1/profiles?gmail=eq.bmsirimanna@gmail.com", {}, true)
	_check("mock v8.2: exactly one profile for the Gmail (no duplicate)", (bm_rows.get("data", []) as Array).size() == 1, str((bm_rows.get("data", []) as Array).size()))
	var anon_rows := await Supabase._http(HTTPClient.METHOD_GET, "/rest/v1/profiles?id=eq." + anon_r_uid, {}, true)
	var anon_row: Dictionary = ((anon_rows.get("data", []) as Array)[0] if (anon_rows.get("data", []) as Array).size() == 1 else {})
	_check("mock v8.2: anon row untouched by the restore (still its own progress)", int(anon_row.get("coins", 0)) == 5000, str(anon_row.get("coins", 0)))
	# --- v8.2: first-time Google sign-in — no cloud row, the local
	# profile is claimed as the cloud row (existing behaviour, kept).
	Accounts.sign_out()
	Save.player_name = "Player"
	Save.save()
	var anon_f := await Accounts.ensure_anonymous_session()
	_check("mock v8.2: anon session created for the first-time test", bool(anon_f.get("ok", false)))
	Save.coins = 2500
	Save.xp = 700
	Save.save()
	var claim_f := await Accounts.claim_display_name("First Timer")
	_check("mock v8.2: anon claims a name before the first sign-in", bool(claim_f.get("ok", false)))
	native_mock.email = "first.time@gmail.com"
	native_mock.token = "IDTOKEN-first.time@gmail.com"
	native_mock.display_name = "First Timer"
	var ft_ok := [false]
	var ft_fired := await _begin_native_and_wait(Accounts.begin_native_google_sign_in, 5.0, ft_ok)
	_check("mock v8.2: first-time Google sign-in finished", ft_fired)
	_check("mock v8.2: first-time Google sign-in succeeded", bool(ft_ok[0]))
	_check("mock v8.2: first-time sign-in keeps the local coins", Save.coins == 2500)
	var ft_row := await Supabase.get_profile_by_gmail("first.time@gmail.com")
	_check("mock v8.2: first-time sign-in created the cloud row from the local profile", bool(ft_row.get("ok", false)) and int((ft_row.get("data", {}) as Dictionary).get("coins", 0)) == 2500 and String((ft_row.get("data", {}) as Dictionary).get("display_name", "")) == "First Timer")
	# --- v8.2: provider-name collision — a Google name already taken
	# leaves the suggestion for the name sheet instead of 409-ing.
	var taken_row := SupabaseClient.profile_row("user-taken", "taken@gmail.com", "Taken Name", 1000, 0, 0, 0, 0, 0, ["classic"], ["classic"], "classic", "classic")
	var taken_seed := await Supabase.upsert_profile(taken_row)
	_check("mock v8.2: taken-name profile seeded", bool(taken_seed.get("ok", false)))
	Accounts.sign_out()
	Save.player_name = "Player"
	Save.save()
	var anon_c := await Accounts.ensure_anonymous_session()
	_check("mock v8.2: anon session created for the collision test", bool(anon_c.get("ok", false)))
	native_mock.email = "collision@gmail.com"
	native_mock.token = "IDTOKEN-collision@gmail.com"
	native_mock.display_name = "Taken Name"
	var col_ok := [false]
	var col_fired := await _begin_native_and_wait(Accounts.begin_native_google_sign_in, 5.0, col_ok)
	_check("mock v8.2: collision sign-in finished", col_fired)
	_check("mock v8.2: collision sign-in still succeeds (link held, name pending)", bool(col_ok[0]))
	_check("mock v8.2: collision leaves the suggestion for the name sheet", Accounts.link_name_suggestion == "Taken Name 2", Accounts.link_name_suggestion)
	_check("mock v8.2: collision does not write the taken name locally", Save.player_name == "Player")
	var col_row := await Supabase.get_profile_by_gmail("collision@gmail.com")
	_check("mock v8.2: collision created no cloud row yet (upsert skipped)", bool(col_row.get("ok", false)) and (col_row.get("data", {}) as Dictionary).is_empty())
	Accounts.link_name_suggestion = ""
	# --- v8.4: collect-time cloud sync — a collect credits the local
	# balance and sync_to_cloud() must push that exact balance to the
	# cloud row (the old code only synced silently on the way home,
	# so a failed sync left the cloud row stale with no sign). Here
	# the collect itself is simulated by the coin change (2500 -> 2700,
	# the 100/100 pot from the Dec 2 match), then the sync the win
	# screen now awaits at collect time runs against the mock.
	Save.coins = 2700
	Save.save()
	var sync_res: Dictionary = await Accounts.sync_to_cloud()
	_check("mock v8.4: collect-time sync succeeds", bool(sync_res.get("ok", false)), str(sync_res.get("error", "")))
	_check("mock v8.4: sync never changes the local coins", Save.coins == 2700)
	var sync_row := await Supabase.get_profile_by_gmail("collision@gmail.com")
	_check("mock v8.4: cloud row coins equal the local coins after sync", bool(sync_row.get("ok", false)) and int((sync_row.get("data", {}) as Dictionary).get("coins", 0)) == 2700, str(sync_row.get("data", {})))
	Friends.stop_listening()
	_finish()

## v8.3: raw POST bypassing the client, so the mock's own body
## strictness can be tested directly (an empty body must 400 like
## GoTrue; "{}" must succeed). Returns {status, data}.
func _raw_post(path: String, body: String) -> Dictionary:
	var http := HTTPRequest.new()
	add_child(http)
	http.request(MOCK_URL + path, ["Content-Type: application/json"], HTTPClient.METHOD_POST, body)
	var res: Array = await http.request_completed
	http.queue_free()
	var raw: PackedByteArray = res[3]
	var data: Variant = JSON.parse_string(raw.get_string_from_utf8()) if raw.size() > 0 else null
	return {"status": int(res[1]), "data": data if data is Dictionary else {}}

## Test seam: toggle the mock's fresh-project OTP behaviour (reject
## OTP requests that carry redirect_to). Returns true on a 200.
func _set_otp_redirect_fail(enabled: bool) -> bool:
	var http := HTTPRequest.new()
	add_child(http)
	http.request(MOCK_URL + "/__test__/otp_redirect_fail", ["Content-Type: application/json"], HTTPClient.METHOD_POST, JSON.stringify({"enabled": enabled}))
	var res: Array = await http.request_completed
	http.queue_free()
	return int(res[1]) == 200

## Test seam (v8.2): toggle the mock's already-linked behaviour
## (the Google-link id_token grant answers 422
## identity_already_exists). Returns true on a 200.
func _set_link_already_linked(enabled: bool) -> bool:
	var http := HTTPRequest.new()
	add_child(http)
	http.request(MOCK_URL + "/__test__/link_already_linked", ["Content-Type: application/json"], HTTPClient.METHOD_POST, JSON.stringify({"enabled": enabled}))
	var res: Array = await http.request_completed
	http.queue_free()
	return int(res[1]) == 200

## v8.2 native Google LINK: begin a native link and wait for its
## google_link_finished (the _begin_native_and_wait twin — that one
## waits on google_finished, which a link never emits). Connects
## BEFORE the begin call for the same synchronous-emit reason.
## Returns true only when the begin started AND the signal fired.
## `ok_seen` (a one-element Array) receives the signal's ok.
func _begin_native_link_and_wait(begin_callable: Callable, timeout_sec: float, ok_seen: Array) -> bool:
	_signal_seen = false
	var set_flag := func(ok: bool, _msg: String = "") -> void:
		_signal_seen = true
		ok_seen[0] = ok
	Accounts.google_link_finished.connect(set_flag)
	var started: bool = begin_callable.call()
	var fired := false
	if started:
		var deadline := Time.get_unix_time_from_system() + timeout_sec
		while Time.get_unix_time_from_system() < deadline:
			if _signal_seen:
				fired = true
				break
			await get_tree().create_timer(0.1).timeout
		fired = _signal_seen
	Accounts.google_link_finished.disconnect(set_flag)
	return started and fired

## Test seam (v8.1): toggle the mock's failing-profiles behaviour
## (GET /rest/v1/profiles answers 500). Returns true on a 200.
func _set_fail_profiles(enabled: bool) -> bool:
	var http := HTTPRequest.new()
	add_child(http)
	http.request(MOCK_URL + "/__test__/fail_profiles", ["Content-Type: application/json"], HTTPClient.METHOD_POST, JSON.stringify({"enabled": enabled}))
	var res: Array = await http.request_completed
	http.queue_free()
	return int(res[1]) == 200

func _wait_for_health() -> bool:
	var deadline := Time.get_unix_time_from_system() + 10.0
	while Time.get_unix_time_from_system() < deadline:
		var http := HTTPRequest.new()
		add_child(http)
		http.request(MOCK_URL + "/health")
		var res: Array = await http.request_completed
		http.queue_free()
		if int(res[1]) == 200:
			return true
		await get_tree().create_timer(0.3).timeout
	return false

func _wait_for_signal(sig: Signal, timeout_sec: float) -> bool:
	# A lambda capturing a LOCAL bool would capture it by value and the
	# flag would never flip — use the member var instead.
	_signal_seen = false
	var set_flag := func(_a = null, _b = null, _c = null) -> void: _signal_seen = true
	sig.connect(set_flag)
	var deadline := Time.get_unix_time_from_system() + timeout_sec
	while Time.get_unix_time_from_system() < deadline:
		if _signal_seen:
			sig.disconnect(set_flag)
			return true
		await get_tree().create_timer(0.1).timeout
	sig.disconnect(set_flag)
	return _signal_seen

func _wait_for_condition(cond: Callable, timeout_sec: float) -> bool:
	var deadline := Time.get_unix_time_from_system() + timeout_sec
	while Time.get_unix_time_from_system() < deadline:
		if bool(cond.call()):
			return true
		await get_tree().create_timer(0.1).timeout
	return bool(cond.call())

## v7 native Google: begin a native sign-in and wait for its
## google_finished. Connects BEFORE the begin call: a cancel or a
## plugin failure emits synchronously inside the begin (no HTTP in
## between), so a wait that connects after would miss it and time
## out. Returns true only when the begin started AND the signal
## fired. `ok_seen` (a one-element Array) receives the signal's ok.
func _begin_native_and_wait(begin_callable: Callable, timeout_sec: float, ok_seen: Array) -> bool:
	_signal_seen = false
	var set_flag := func(ok: bool, _msg: String = "") -> void:
		_signal_seen = true
		ok_seen[0] = ok
	Accounts.google_finished.connect(set_flag)
	var started: bool = begin_callable.call()
	var fired := false
	if started:
		var deadline := Time.get_unix_time_from_system() + timeout_sec
		while Time.get_unix_time_from_system() < deadline:
			if _signal_seen:
				fired = true
				break
			await get_tree().create_timer(0.1).timeout
		fired = _signal_seen
	Accounts.google_finished.disconnect(set_flag)
	return started and fired

func _finish() -> void:
	# Restore the real save file (the test mutated coins/xp/name).
	if _had_save:
		var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		if f:
			f.store_string(_saved_cfg)
			f.close()
		Save.load_save()
	elif FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(SAVE_PATH)
		Save.load_save()
	# Back to the shipped (unconfigured) backend state.
	Supabase.load_config()
	Supabase.access_token = ""
	Supabase.user_id = ""
	if _mock_pid > 0:
		OS.kill(_mock_pid)
		_mock_pid = -1
	_done = true
	print("=== %d passed, %d failed ===" % [_passed, _failed])
	for f in _failures:
		print("FAIL: ", f)
	get_tree().quit(0 if _failed == 0 else 1)
