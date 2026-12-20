extends Node

## v8.2 anonymous identity tests (scene suite — a -s script cannot
## reference the Save/Supabase/Accounts autoload singletons at all:
## the existing -s suites are pure/static-only for exactly this
## reason, so this drives the REAL autoloads from a scene like the
## mock test does). Run:
## godot --headless --path . res://tests/anon_identity_test.tscn
## Against tests/mock_supabase.py on port 18083 (its own port — the
## scene suites use 18080/18081/18082/18084). Covers the design §8.1
## anon checks:
##   ensure_anonymous_session creates + persists the anon session;
##   a saved anon session restores after a restart (rotated tokens,
##   same uid); claim_display_name free / taken (+ suggestion) /
##   one-shot race retry; two anon upserts with gmail == "" both
##   succeed and the POST body omits the gmail key (the gmail trap);
##   a claim with no session succeeds local-only (v10.4) and writes the name locally;
##   sync_to_cloud skips an unclaimed anon ("Player") with no
##   network call; the link pure helpers (already-linked error,
##   callback error parse, authorize URL builder, unique-violation
##   check) and the display-name validation.
## The local Save file is backed up and restored at the end, like
## the mock scene test. No real Supabase project, no network beyond
## localhost. Exit 0 = all pass, 1 = any fail.

const MOCK_PORT := 18083
const MOCK_URL := "http://127.0.0.1:18083"
const SAVE_PATH := "user://bms_carrom_save.cfg"

var _passed := 0
var _failed := 0
var _failures: Array = []
var _done := false
var _wait := 0.0
var _saved_cfg := ""
var _had_save := false
var _mock_pid := -1

func _ready() -> void:
	_run()

func _process(delta: float) -> void:
	if _done:
		return
	_wait += delta
	if _wait > 120.0:
		print("[AnonIdentityTest] TIMEOUT")
		_done = true
		get_tree().quit(1)

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame

func _check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		_passed += 1
		print("PASS: ", name)
	else:
		_failed += 1
		_failures.append(name + (" — " + detail if detail != "" else ""))
		print("FAIL: ", name, (" — " + detail if detail != "" else ""))

func _fail(name: String) -> void:
	_failed += 1
	_failures.append(name)
	print("FAIL: ", name)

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

func _set_claim_conflict_once(enabled: bool) -> bool:
	var res := await Supabase._http(HTTPClient.METHOD_POST, "/__test__/claim_conflict_once", {"enabled": enabled}, true)
	return bool(res.get("ok", false))

func _last_post() -> Dictionary:
	var res := await Supabase._http(HTTPClient.METHOD_GET, "/__test__/last_post", {}, true)
	return res.get("data", {})

func _run() -> void:
	print("=== BMS Carrom v8.2 anonymous identity tests ===")
	_had_save = FileAccess.file_exists(SAVE_PATH)
	if _had_save:
		_saved_cfg = FileAccess.get_file_as_string(SAVE_PATH)
	# Fresh-install state: no account, no session, default name.
	Save.account_gmail = ""
	Save.account_id = ""
	Save.account_verified = false
	Save.account_created_at = ""
	Save.account_synced_at = 0
	Save.player_name = "Player"
	Save.coins = 1000
	Save.xp = 0
	Save.matches_played = 0
	Save.matches_won = 0
	Save.online_wins = 0
	Save.queens_covered = 0
	Save.session_access_token = ""
	Save.session_refresh_token = ""
	Save.session_saved_at = 0
	Accounts.session_refresh_failed = false
	Save.save()
	Supabase.access_token = ""
	Supabase.user_id = ""
	Supabase.refresh_token = ""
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
	Supabase.set_config(MOCK_URL, "test-anon-key", "")
	await _test_anon_session()
	await _test_claims()
	_test_pure_helpers()
	await _test_two_anon_upserts()
	await _test_offline_claim()
	await _test_unclaimed_sync_skip()
	_finish()

# ------------------------------------------------------- anon session
func _test_anon_session() -> void:
	var anon := await Accounts.ensure_anonymous_session()
	_check("anon: ensure_anonymous_session creates a session", bool(anon.get("ok", false)) and Supabase.user_id != "" and Supabase.access_token != "")
	_check("anon: session persists the tokens", Save.session_refresh_token != "" and Save.session_access_token != "" and Save.session_refresh_token == Supabase.refresh_token)
	_check("anon: account id is the anon user id", Save.account_id == Supabase.user_id)
	_check("anon: has_identity + is_anonymous", Accounts.has_identity() and Accounts.is_anonymous())
	var uid := Supabase.user_id
	var old_access := Supabase.access_token
	# Simulated restart: in-memory session cleared, saved tokens kept.
	Supabase.access_token = ""
	Supabase.user_id = ""
	Supabase.refresh_token = ""
	var restored := await Accounts.restore_session()
	_check("anon: saved anon session restores after a restart", bool(restored.get("ok", false)) and Supabase.user_id == uid)
	_check("anon: restore rotated the tokens", Supabase.access_token != "" and Supabase.access_token != old_access and Supabase.refresh_token == "ref-refreshed-" + uid)
	_check("anon: restored session is still anonymous", Accounts.is_anonymous() and Save.account_gmail == "")

# ------------------------------------------------------- name claims
func _test_claims() -> void:
	var free := await Accounts.claim_display_name("Anon Hero")
	_check("anon: free name claims ok", bool(free.get("ok", false)) and String(free.get("name", "")) == "Anon Hero")
	_check("anon: claimed name saved locally", Save.player_name == "Anon Hero")
	# Seed another player with the taken name first.
	var taken_row := SupabaseClient.profile_row("user-taken-anon", "taken-anon@gmail.com", "Taken Name", 1000, 0, 0, 0, 0, 0, ["classic"], ["classic"], "classic", "classic")
	var seeded := await Supabase.upsert_profile(taken_row)
	_check("anon: taken-name profile seeded", bool(seeded.get("ok", false)))
	var taken := await Accounts.claim_display_name("Taken Name")
	_check("anon: taken name returns taken + a suggested variant", not bool(taken.get("ok", false)) and String(taken.get("error", "")) == "taken" and String(taken.get("suggested", "")) == "Taken Name 2", str(taken))
	_check("anon: taken name writes nothing locally", Save.player_name == "Anon Hero")
	# The suggestion itself is free — claiming it works.
	var sug := await Accounts.claim_display_name(String(taken.get("suggested", "")))
	_check("anon: suggested variant claims ok", bool(sug.get("ok", false)) and Save.player_name == "Taken Name 2")
	# One-shot race: the mock 409s the first claim RPC, the client
	# retries once and wins.
	await _set_claim_conflict_once(true)
	var raced := await Accounts.claim_display_name("Race Name")
	_check("anon: one-shot race retries once and claims the name", bool(raced.get("ok", false)) and Save.player_name == "Race Name", str(raced))
	# Validation: 1 char and 21 chars are refused locally, no network.
	var short := await Accounts.claim_display_name("A")
	_check("anon: 1-char name refused with the validation message", not bool(short.get("ok", false)) and String(short.get("error", "")) == "Enter a name (at least 2 characters).")
	var long := await Accounts.claim_display_name("ABCDEFGHIJKLMNOPQRSTU")
	_check("anon: 21-char name refused with the validation message", not bool(long.get("ok", false)) and String(long.get("error", "")) == "Keep the name to 20 characters or fewer.")
	_check("anon: validation refusals write nothing locally", Save.player_name == "Race Name")

# ------------------------------------------------------- pure helpers
func _test_pure_helpers() -> void:
	_check("anon: is_already_linked_error matches the GoTrue message", Supabase.is_already_linked_error("Identity is already linked to a user"))
	_check("anon: is_already_linked_error matches the code", Supabase.is_already_linked_error("identity_already_exists"))
	_check("anon: is_already_linked_error rejects other errors", not Supabase.is_already_linked_error("Invalid ID token."))
	# Native token grant bodies (Dec 17, 2026 — no authorize URLs).
	var gbody := Supabase.id_token_grant_body("google", "tok", "raw-nonce")
	_check("anon: Google id_token body carries provider+token+nonce",
		gbody.get("provider") == "google" and gbody.get("id_token") == "tok" and gbody.get("nonce") == "raw-nonce")
	var fbody := Supabase.id_token_grant_body("facebook", "fb-token")
	_check("anon: Facebook id_token body carries provider+token, no nonce",
		fbody.get("provider") == "facebook" and fbody.get("id_token") == "fb-token" and not fbody.has("nonce"))
	_check("anon: sha256_hex matches the known empty-string digest",
		Supabase.sha256_hex("") == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
	_check("anon: random_nonce is long and fresh",
		Supabase.random_nonce().length() == 64 and Supabase.random_nonce() != Supabase.random_nonce())
	_check("anon: unique-violation check spots a 409", Supabase._looks_like_unique_violation({"ok": false, "status": 409, "error": "conflict"}))
	_check("anon: unique-violation check spots duplicate key text", Supabase._looks_like_unique_violation({"ok": false, "status": 500, "error": "duplicate key value violates unique constraint"}))
	_check("anon: unique-violation check rejects other errors", not Supabase._looks_like_unique_violation({"ok": false, "status": 500, "error": "boom"}))
	_check("anon: valid_display_name accepts a good name", Accounts.valid_display_name("Bm Sirimanna") == "")
	_check("anon: valid_display_name trims before measuring", Accounts.valid_display_name("  Ab  ") == "")

# ------------------------------------------------------- the gmail trap
func _test_two_anon_upserts() -> void:
	# The first anon user already claimed "Race Name" above (its row
	# has no gmail key). A SECOND anon user claims a different name
	# and upserts: if either side sent gmail:"" the live unique
	# gmail index would 409 — both must succeed, and the POST body
	# must omit the gmail key entirely.
	Accounts.sign_out()
	Save.player_name = "Player"
	Save.save()
	var anon2 := await Accounts.ensure_anonymous_session()
	_check("anon: second anon session created", bool(anon2.get("ok", false)) and Accounts.is_anonymous())
	var claim2 := await Accounts.claim_display_name("Second Hero")
	_check("anon: second anon claims a different name", bool(claim2.get("ok", false)) and Save.player_name == "Second Hero")
	var last := await _last_post()
	var last_body: Dictionary = last.get("body", {})
	_check("anon: the anon upsert POST omits the gmail key", not last_body.has("gmail"), str(last_body))
	_check("anon: the anon upsert POST carries the claimed name", String(last_body.get("display_name", "")) == "Second Hero")
	var rows := await Supabase._http(HTTPClient.METHOD_GET, "/rest/v1/profiles", {}, true)
	var found := 0
	for r in (rows.get("data", []) as Array):
		if r is Dictionary and not str((r as Dictionary).get("gmail", "")).contains("@"):
			if str((r as Dictionary).get("display_name", "")) in ["Race Name", "Second Hero"]:
				found += 1
	_check("anon: both anon rows exist with no Gmail", found == 2, str(found))

# ------------------------------------------------------- offline claim
func _test_offline_claim() -> void:
	# v10.4 registration rework: no session at all — the claim
	# succeeds LOCAL-ONLY (the name is saved locally and reaches
	# the cloud on the next sync) instead of failing offline, so a
	# Guest is never stuck on the name sheet without a connection.
	Supabase.access_token = ""
	Supabase.user_id = ""
	Supabase.refresh_token = ""
	var before := Save.player_name
	var res := await Accounts.claim_display_name("No Session")
	_check("anon: claim with no session succeeds local-only", bool(res.get("ok", false)) and bool(res.get("local_only", false)), str(res))
	_check("anon: offline claim writes the name locally", Save.player_name == "No Session")
	_check("anon: offline claim returns the claimed name", String(res.get("name", "")) == "No Session")
	# Restore the name so later tests see the pre-test value.
	Save.player_name = before
	Save.save()

# ------------------------------------------------------- unclaimed sync skip
func _test_unclaimed_sync_skip() -> void:
	# A fresh anon session with the default "Player" name: sync is
	# skipped BEFORE any network call (the default name is not
	# unique and would 409 on the lower(display_name) index once a
	# second "Player" exists — the claim RPC creates the row instead).
	var anon := await Accounts.ensure_anonymous_session()
	_check("anon: fresh anon session for the sync-skip test", bool(anon.get("ok", false)))
	Save.player_name = "Player"
	Save.save()
	var before := await _last_post()
	var res := await Accounts.sync_to_cloud()
	var after := await _last_post()
	_check("anon: unclaimed anon sync returns the claim-first error", not bool(res.get("ok", false)) and String(res.get("error", "")).contains("Claim a name first"), str(res))
	_check("anon: unclaimed anon sync made no network call", JSON.stringify(before) == JSON.stringify(after))

func _finish() -> void:
	if _had_save:
		var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		if f:
			f.store_string(_saved_cfg)
			f.close()
		Save.load_save()
	elif FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(SAVE_PATH)
		Save.load_save()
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
