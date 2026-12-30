extends Node

## Accounts — fresh native login (Dec 17, 2026). The old login
## implementation is DELETED: no browser authorize URL, no Chrome,
## no custom-scheme deep link, no loopback listener, no PKCE code
## exchange, no pasted codes, no magic-link return. Login is:
##   Google   — Android Credential Manager bottom sheet (all accounts)
##              (in-app account picker) -> ID token -> Supabase
##              grant_type=id_token (provider=google, raw nonce).
##   Facebook — Facebook Android SDK native-app login
##              (NATIVE_ONLY) -> access token -> Supabase
##              grant_type=id_token (provider=facebook).
##   Guest    — anonymous Supabase session, exactly as before.
##   Gmail code — 6-digit email code (home verify), code only.
## Native UI lives in the BmsNativeLogin plugin + scripts/
## native_login.gd; this file owns the Supabase exchange and the
## profile claim/restore tails.
##
## Identity model (unchanged, so existing accounts/saves survive):
## every install has a Supabase Auth session (anonymous first);
## the profile id IS the Auth user id. Linking Google/Facebook
## attaches the identity to the SAME id (link_identity:true), so
## coins/XP/shop carry over untouched. Signing in on another
## install restores that account's cloud profile (the
## prior_user_id guard: an account switch is a restore, never a
## sync). Sign-out never wipes the cloud profile.

signal account_changed
signal otp_sent(email: String)
signal otp_failed(message: String)
signal login_finished(ok: bool, message: String)
signal google_finished(ok: bool, message: String)
signal google_link_finished(ok: bool, message: String)
signal facebook_finished(ok: bool, message: String)
signal facebook_link_finished(ok: bool, message: String)
signal sync_finished(ok: bool)
## A display name was claimed (name sheet) — Main closes the sheet
## and continues into the pending online mode.
signal name_claimed(name: String)
## The native chooser / Facebook sheet has been waiting a while
## (~20 s) — the UI says so early instead of silent staring.
signal google_still_waiting
signal facebook_still_waiting

const OTP_CODE_LEN := 6

## Scale hardening (2026-11-28): how often the mid-session refresh
## check runs (the check itself is cheap — it only calls GoTrue when
## the token is <5 min from expiry). A session open >1 h used to start
## 401-ing on every poll; the check refreshes proactively instead.
const SESSION_REFRESH_CHECK_SECONDS := 60.0

var _refresh_check_timer := 0.0 # accumulates to SESSION_REFRESH_CHECK_SECONDS
var _refresh_check_busy := false # a refresh attempt is in flight

## One native login run at a time (Google sign-in/link, Facebook
## sign-in/link). In-memory only: the native sheet is gone after a
## cold start, so there is nothing to resume and nothing persisted.
var _login_pending := false
var _login_kind := "" # "google" | "google_link" | "facebook" | "facebook_link"
var _login_deadline := 0.0
var _login_started_at := 0.0
var _link_mode := false
## The name sheet should open pre-filled with this suggestion — set
## when a provider name was already taken. Main reads + clears it.
var link_name_suggestion := ""
## The native plugin wrapper (scripts/native_login.gd), owned here
## so the UI talks to one object for both providers. Preloaded (not
## the global class name) so a stale class cache can never break
## the Accounts autoload.
const NativeLoginScript := preload("res://scripts/native_login.gd")
var _native: Node = null
## Generation of the in-flight native run. Bumped every time a
## pending login ends — a runner returning after its generation
## changed was cancelled/timed out and must stay silent.
var _run_id := 0
## True when a saved session existed but its refresh failed — the
## player must sign in again. Never persisted.
var session_refresh_failed := false

func _ready() -> void:
	_native = NativeLoginScript.new()
	add_child(_native)
	_native.google_still_waiting.connect(func() -> void: google_still_waiting.emit())
	_native.facebook_still_waiting.connect(func() -> void: facebook_still_waiting.emit())
	# Every successful refresh rotates BOTH tokens — persist at
	# once. A dead refresh token surfaces separately.
	Supabase.session_refreshed.connect(_persist_session)
	Supabase.session_refresh_invalid.connect(_on_session_refresh_invalid)

func _process(delta: float) -> void:
	# Mid-session token refresh: every 60 s, only calls GoTrue when
	# the access token is <5 min from expiry.
	if Supabase.configured and Supabase.access_token != "" and Supabase.refresh_token != "":
		_refresh_check_timer += delta
		if _refresh_check_timer >= SESSION_REFRESH_CHECK_SECONDS and not _refresh_check_busy:
			_refresh_check_timer = 0.0
			if Supabase.session_needs_refresh():
				_maybe_refresh_session()
	if _login_pending and Time.get_unix_time_from_system() > _login_deadline:
		var kind := _login_kind
		_end_login_pending()
		_emit_finished(false, _timeout_message(kind), kind)

func _timeout_message(kind: String) -> String:
	match kind:
		"google_link":
			return "Linking your Google account timed out — try again from the home screen."
		"facebook_link":
			return "Linking your Facebook account timed out — try again from the home screen."
		"facebook":
			return "Facebook sign-in timed out — try again, or use Google."
		_:
			return "Google sign-in timed out — try again, or play as a guest."

## Emit the finished signal for a login run, by kind. The caller
## passes the kind captured BEFORE _end_login_pending cleared it.
## Dec 23 v14.26: this is the ONE terminal exit for every native
## run — it ends the pending state, guarantees a failure always
## carries a visible non-empty reason (an empty message hid the
## entry error label = silent loop), logs the real reason, and
## drops a stale runner (cancelled/timed out, run_id moved on).
func _emit_finished(ok: bool, message: String, kind: String, run_id: int = -1) -> void:
	if run_id >= 0 and run_id != _run_id:
		return # stale runner: cancel/timeout already resolved the UI
	if not ok and message.strip_edges() == "":
		message = "Google sign-in failed. Please try again, or play as a guest." \
			if kind.begins_with("google") else \
			"Facebook sign-in failed. Please try again, or play as a guest."
	if not ok:
		push_error("[BMS_AUTH] %s finished ok=false reason=%s" % [kind, message])
		print("[BMS_AUTH] %s result=fail reason=%s" % [kind, message])
	if _login_pending and _login_kind == kind:
		_end_login_pending()
	match kind:
		"google_link":
			google_link_finished.emit(ok, message)
		"facebook":
			facebook_finished.emit(ok, message)
		"facebook_link":
			facebook_link_finished.emit(ok, message)
		_:
			google_finished.emit(ok, message)

## End the pending native run: release the wrapper (dismisses the
## Google chooser / drops a late Facebook answer) and invalidate
## any runner still awaiting it.
func _end_login_pending() -> void:
	if _native != null:
		if _login_kind.begins_with("google"):
			_native.cancel_google()
		elif _login_kind.begins_with("facebook"):
			_native.cancel_facebook()
	_login_pending = false
	_login_kind = ""
	_link_mode = false
	_run_id += 1

func is_login_pending() -> bool:
	return _login_pending

func is_google_pending() -> bool:
	return _login_pending and _login_kind.begins_with("google")

## Fire-and-forget wrapper for the proactive mid-session refresh
## (called from _process WITHOUT await — _process itself must never
## suspend on a network call). The busy flag stops a second attempt
## starting while one is in flight; ensure_fresh_session handles the
## backoff, and _persist_session runs via the session_refreshed signal.
func _maybe_refresh_session() -> void:
	if _refresh_check_busy:
		return
	_refresh_check_busy = true
	var _ok := await Supabase.ensure_fresh_session()
	_refresh_check_busy = false

## The refresh token itself is dead (GoTrue invalid_grant) — no retry
## will fix it. The player must sign in again: flag it (the lobby says
## so instead of showing a silent empty list) and log it. The
## in-memory tokens are left alone — the next launch's restore fails
## the same way and clears them then; signing the player out
## mid-session here would be worse than the flag.
func _on_session_refresh_invalid(message: String) -> void:
	session_refresh_failed = true
	push_warning("Session refresh failed (%s) — the player must sign in again." % message)

## Seconds since the pending native login started. -1 when
## nothing is pending.
func login_pending_elapsed() -> float:
	if not _login_pending:
		return -1.0
	return Time.get_unix_time_from_system() - _login_started_at

## Cancel a pending native login (RETRY/CANCEL buttons).
func cancel_login_pending() -> void:
	_end_login_pending()

## Test / screenshot helper: mark a native login as pending
## WITHOUT opening the chooser (the entry screen then shows the
## pending + recovery UI). Never used in the real flow.
func debug_begin_login_pending(kind: String) -> void:
	_login_kind = kind
	_login_pending = true
	_login_deadline = Time.get_unix_time_from_system() + 300.0
	_login_started_at = Time.get_unix_time_from_system() - 61.0

# ------------------------------------------------------------------ state

func has_account() -> bool:
	return Save.account_gmail != ""

func is_verified() -> bool:
	return Save.account_verified

func display_name() -> String:
	return Save.player_name

## The account's cloud id (Supabase Auth user id). "" when the account
## was created locally and has not synced yet.
func account_id() -> String:
	return Save.account_id

# ------------------------------------------- v8.2 anonymous identity
# Every install has a Supabase Auth session from the first launch —
# anonymous until the player links Google. `has_account()` keeps its
# exact v7 meaning ("a Gmail is on file") because home/auth branch
# on it; these two predicates say what the SESSION is.

## True when an Auth session exists at all — anonymous or linked.
## Used by the name gate and by sync.
func has_identity() -> bool:
	return Supabase.user_id != ""

## True when the session is anonymous: an identity exists, but no
## Gmail is on file. An anonymous player never sees SIGN OUT (signing
## out would orphan their profile row — there is no Gmail to sign back
## in with) and sees the SAVE YOUR PROGRESS banner instead.
func is_anonymous() -> bool:
	return has_identity() and Save.account_gmail == ""

## Create (or keep) the anonymous session — the v8.2 entry identity.
## If a session already exists (restored, or in-memory) this is a
## no-op success. Otherwise it calls the existing
## Supabase.signup_anonymous() (POST /auth/v1/signup, {}), persists
## the tokens exactly like restore_session does, and records the Auth
## uid as the account id. On failure (offline, or anonymous sign-ins
## still disabled in the dashboard) it returns {ok:false, error} and
## the caller continues local-only — home is NEVER blocked on this
## call. Save.account_gmail stays "", player_name stays "Player"
## until the name sheet claims one. The failure dict also carries
## "status" (the HTTP status, 0 = transport failure) so the caller
## can name a server refusal instead of blaming the network (v8.3).
func ensure_anonymous_session() -> Dictionary:
	if Supabase.user_id != "":
		return {"ok": true, "error": ""}
	if not Supabase.configured:
		return {"ok": false, "error": "Supabase is not configured yet."}
	var res := await Supabase.signup_anonymous()
	if not bool(res.get("ok", false)):
		push_warning("Anonymous sign-in failed (%s) — continuing local-only." % String(res.get("error", "unknown error")))
		# v8.3: carry the HTTP status so the caller can tell a server
		# refusal (status != 0, e.g. 400) from a transport failure
		# (status 0 — offline/timeout) instead of blaming the network
		# for a server error.
		return {"ok": false, "status": int(res.get("status", 0)), "error": String(res.get("error", "Could not sign in anonymously."))}
	Save.account_id = Supabase.user_id
	_persist_session()
	Save.save()
	return {"ok": true, "error": ""}

## Claim a unique display name (v8.2, the name-sheet flow). Validates
## with the existing valid_display_name, requires an Auth session
## (the gate guarantees it; without one this returns the offline
## error and writes nothing locally), then calls the claim RPC. On
## success the name is saved locally, the profile syncs under the
## same id, and name_claimed fires (Main closes the sheet and
## continues into the pending online mode). On "taken" nothing is
## written locally — Save.player_name stays "Player" until a claim
## wins — and the suggested variant comes back for the sheet to
## pre-fill.
func claim_display_name(raw_name: String) -> Dictionary:
	var err := valid_display_name(raw_name)
	if err != "":
		return {"ok": false, "error": err, "suggested": ""}
	var name := raw_name.strip_edges()
	# v10.4 registration rework — offline/local-only guest fallback:
	# with no session the name is saved locally (it reaches the
	# cloud on the next sync — _cloud_upsert carries display_name),
	# so a Guest is never stuck on the name sheet without a
	# connection. A session means the server-side unique-name claim
	# below runs as before.
	if Supabase.user_id == "":
		Save.player_name = name
		Save.save()
		account_changed.emit()
		name_claimed.emit(name)
		return {
			"ok": true,
			"name": name,
			"error": "",
			"suggested": "",
			"local_only": true
		}
	var res := await Supabase.claim_display_name(name)
	if not bool(res.get("ok", false)):
		if String(res.get("error", "")) == "taken":
			return {"ok": false, "error": "taken", "suggested": String(res.get("suggested", ""))}
		if String(res.get("error", "")) == "invalid":
			return {"ok": false, "error": valid_display_name(raw_name), "suggested": ""}
		return {"ok": false, "error": String(res.get("error", "Could not claim that name — try again.")), "suggested": ""}
	Save.player_name = String(res.get("name", name))
	Save.save()
	# The claim RPC already created/updated the profile row with the
	# name; this uploads the coins/XP/etc. under the same id.
	await sync_to_cloud()
	name_claimed.emit(Save.player_name)
	return {"ok": true, "error": "", "suggested": "", "name": Save.player_name}

# -------------------------------------------------------------- validation

static func valid_display_name(raw_name: String) -> String:
	var n := raw_name.strip_edges()
	if n.length() < 2:
		return "Enter a name (at least 2 characters)."
	if n.length() > 20:
		return "Keep the name to 20 characters or fewer."
	return ""

static func valid_gmail(raw_gmail: String) -> String:
	var g := raw_gmail.strip_edges().to_lower()
	if g == "":
		return "Enter your Gmail address."
	if g.find("@") < 1 or g.ends_with("@"):
		return "That does not look like an email address."
	var domain := g.split("@", false, 1)[1] if g.contains("@") else ""
	if domain != "gmail.com" and domain != "googlemail.com":
		return "Use a Gmail address (…@gmail.com)."
	if g.find(" ") >= 0:
		return "The Gmail address must not contain spaces."
	return ""

# ------------------------------------------------------------ registration

## Register a new player (v8.2: everyone is already in as an
## anonymous guest — this is the email-code registration path,
## backend only: no UI calls it since the 2026-12-06 login rework
## removed the Gmail + code button; kept for the mock tests).
## Creates the local account immediately so play is never blocked.
## The cloud profile is created when the Gmail is verified (OTP): the
## OTP sign-in IS the account — the Supabase Auth user id for that
## Gmail becomes the profile id, so there is exactly one account per
## Gmail and the profile can always be restored by signing in with the
## same Gmail. (Note the ids differ from the anonymous session's id:
## the prior_user_id guard in _complete_sign_in / verify_code_and_login
## makes a sign-in to an existing cloud row a restore, never an
## overwrite of it.)
## Returns {ok, error, cloud} — `cloud` is true only when the profile
## was uploaded (only after verification).
func register_player(raw_name: String, raw_gmail: String) -> Dictionary:
	var name_err := valid_display_name(raw_name)
	if name_err != "":
		return {"ok": false, "error": name_err, "cloud": false}
	var gmail_err := valid_gmail(raw_gmail)
	if gmail_err != "":
		return {"ok": false, "error": gmail_err, "cloud": false}
	var display_name := raw_name.strip_edges()
	var gmail := raw_gmail.strip_edges().to_lower()
	# F7: never silently overwrite an existing VERIFIED account — a new
	# registration would inherit the old player's coins, level and shop
	# and then upload them as the new account's cloud profile. The
	# player must sign out first (which resets local progress), or sign
	# in with the existing Gmail instead.
	if has_account() and is_verified():
		return {"ok": false, "error": "You're already signed in as %s — sign out first to register a different account." % Save.account_gmail, "cloud": false}
	Save.player_name = display_name
	Save.account_gmail = gmail
	Save.account_id = generate_uuid()
	Save.account_verified = false
	Save.account_created_at = Save.today_str()
	Save.account_synced_at = 0
	Save.save()
	account_changed.emit()
	return {"ok": true, "error": "", "cloud": false}

## Upload the local profile to Supabase. v8.2: needs a SESSION, not
## a Gmail — an anonymous session syncs under the anon id (the gmail
## key is omitted for anonymous rows, see _cloud_upsert). A linked
## Google / verified Gmail account syncs as before. Silent no-op when
## there is no session at all. An anonymous player who has not claimed
## a name yet does NOT sync: the default "Player" is not unique, so
## uploading it would 409 on the lower(display_name) index the moment
## a second "Player" exists — the claim RPC creates the row instead,
## and sync starts once a name is claimed. Returns {ok, error}.
func sync_to_cloud() -> Dictionary:
	if not has_identity():
		return {"ok": false, "error": "No session to sync."}
	if not Supabase.configured:
		return {"ok": false, "error": "Supabase is not configured yet."}
	if Supabase.user_id == "":
		return {"ok": false, "error": "No session to sync."}
	if is_anonymous() and (Save.player_name == "" or Save.player_name == "Player"):
		return {"ok": false, "error": "Claim a name first to sync."}
	var up := await _cloud_upsert()
	if not bool(up.get("ok", false)) and Supabase.user_id != "":
		# A real failure WITH a session (not the "no session" early
		# return above) — surface it in the log instead of failing
		# silently; local progress is kept and sync retries.
		push_warning("Cloud sync failed (%s) — local progress is kept and sync will retry." % String(up.get("error", "unknown error")))
	sync_finished.emit(bool(up.get("ok", false)))
	return up

# ------------------------------------------------------ session persistence
# (v11) The Supabase session used to live in memory only, so every app
# restart lost the sign-in: the lobby showed "No players online right
# now" without any network call, the presence heartbeat ran as `anon`
# (RLS denied it — the phone never appeared in anyone else's lobby)
# and profile sync refused outright. The session is now persisted in
# the app-private save file (Save.session_*, never the cloud profile,
# never logged) and restored on startup before Friends listens.

## True when a saved session existed but its refresh failed — the
## player must sign in again (the lobby shows this instead of a silent
## empty list).
func session_needs_sign_in() -> bool:
	return session_refresh_failed

## Write the current Supabase session (access + refresh tokens) to the
## local save. Called after every successful sign-in and after every
## successful refresh (GoTrue rotates both tokens, so the stored values
## are rewritten each time). No-op when there is no session to store.
## A successful sign-in also clears the stale-refresh flag.
func _persist_session() -> void:
	session_refresh_failed = false
	if Supabase.access_token == "" or Supabase.user_id == "":
		return
	Save.session_access_token = Supabase.access_token
	Save.session_refresh_token = Supabase.refresh_token
	Save.session_saved_at = int(Time.get_unix_time_from_system())
	Save.save()

## Restore the saved Supabase session on startup: exchange the stored
## refresh token for a fresh session (GoTrue rotates both tokens).
## Must run BEFORE Friends.start_listening() — Friends uses the Auth
## uid for Realtime/presence, and without a session the lobby shows an
## empty list and this phone never appears in anyone else's lobby. On
## success the local account id becomes the Auth uid (the profile id
## IS the Auth uid) and the rotated tokens are persisted. On failure
## the saved tokens are cleared and session_refresh_failed is set —
## the player must sign in again; play still works locally and the
## lobby says so instead of showing a silent empty list.
## Returns {ok, error}. Never throws.
func restore_session() -> Dictionary:
	if not Supabase.configured:
		return {"ok": false, "error": "Supabase is not configured yet."}
	if Save.session_refresh_token == "":
		return {"ok": false, "error": "No saved session."}
	var res := await Supabase.refresh_session(Save.session_refresh_token)
	if not bool(res.get("ok", false)):
		_clear_saved_session()
		session_refresh_failed = true
		push_warning("Session restore failed (%s) — the player must sign in again." % String(res.get("error", "refresh failed")))
		return {"ok": false, "error": String(res.get("error", "Session refresh failed."))}
	if Supabase.user_id != "":
		Save.account_id = Supabase.user_id
	_persist_session()
	return {"ok": true, "error": ""}

## Clear the saved + in-memory session (failed refresh / sign out).
func _clear_saved_session() -> void:
	Save.session_access_token = ""
	Save.session_refresh_token = ""
	Save.session_saved_at = 0
	Save.save()
	Supabase.access_token = ""
	Supabase.user_id = ""
	Supabase.refresh_token = ""

func _cloud_upsert() -> Dictionary:
	if Supabase.user_id == "":
		return {"ok": false, "error": "No Supabase session — verify your Gmail first."}
	var row := Supabase.profile_row(Save.account_id, Save.account_gmail, Save.player_name,
		Save.coins, Save.xp, Save.matches_played, Save.matches_won, Save.online_wins,
		Save.queens_covered, Save.owned_boards, Save.owned_strikers,
		Save.equipped_board, Save.equipped_striker, Save.match_points, Save.gems)
	# v8.2 gmail rule (the gmail trap, §3.4): profiles_gmail_unique_idx
	# is unique on gmail, and "" IS a value — two anonymous users
	# upserting with gmail "" would 409-collide forever. So the gmail
	# key is sent ONLY for the account that owns this session: a
	# verified Gmail AND the local account id IS the session's user
	# id. Everything else (anonymous, local-only/unverified, or a
	# stale account id after a restore) omits the key entirely — never
	# send gmail: null on UPDATE either, or merge-duplicates would
	# null out a linked account's real Gmail. Live gmail is nullable,
	# so the insert succeeds; the later link fills it in.
	if not (Save.account_gmail != "" and Save.account_verified and Save.account_id == Supabase.user_id):
		row.erase("gmail")
	# The profile id IS the Supabase Auth user id — so the row must use
	# the session's user id, not the local uuid (they match after the
	# first successful sync; before that the local uuid is a placeholder).
	row["id"] = Supabase.user_id
	var res := await Supabase.upsert_profile(row)
	if not bool(res.get("ok", false)):
		return {"ok": false, "error": String(res.get("error", "Profile upload failed."))}
	Save.account_id = Supabase.user_id
	Save.account_synced_at = int(Time.get_unix_time_from_system())
	Save.save()
	return {"ok": true, "error": ""}

# ------------------------------------------------------------------- login

## Send the 6-digit login code to a Gmail (code only — the old
## magic-link browser return is deleted with the old login).
func request_login_code(gmail: String) -> Dictionary:
	var gmail_err := valid_gmail(gmail)
	if gmail_err != "":
		return {"ok": false, "error": gmail_err}
	if not Supabase.configured:
		return {"ok": false, "error": "Sign-in with Gmail is not connected yet — register on this device for now."}
	var res := await Supabase.send_otp(gmail.strip_edges().to_lower())
	if bool(res.get("ok", false)):
		otp_sent.emit(gmail.strip_edges().to_lower())
		return {"ok": true, "error": ""}
	otp_failed.emit(String(res.get("error", "Could not send the code.")))
	return {"ok": false, "error": String(res.get("error", "Could not send the code."))}

## Verify the code and restore the cloud profile for that Gmail.
## Returns {ok, error, restored} — restored=false means no cloud
## profile existed yet. `allow_create` is true only for the REGISTER
## tab: a first verification uploads the local profile as the cloud
## profile (the account is new). On the SIGN IN tab it is false: a
## Gmail with no profile means the player must register first.
func verify_code_and_login(gmail: String, code: String, allow_create: bool = false) -> Dictionary:
	var g := gmail.strip_edges().to_lower()
	var c := code.strip_edges()
	# F6: capture the local profile row FIRST — any save below
	# would make the local profile look brand-new and always win
	# the last-write-wins comparison.
	var local_row := local_profile_row()
	# v8.2: capture the session's user id BEFORE the verify — an
	# anonymous session that signs into a Gmail account is an ACCOUNT
	# SWITCH (restore), never a sync (see the guard below).
	var prior_user_id := Supabase.user_id
	if c.length() != OTP_CODE_LEN or not c.is_valid_int():
		return {"ok": false, "error": "Enter the 6-digit code from your Gmail.", "restored": false}
	if not Supabase.configured:
		return {"ok": false, "error": "Sign-in with Gmail is not connected yet.", "restored": false}
	var ver := await Supabase.verify_otp(g, c)
	if not bool(ver.get("ok", false)):
		return {"ok": false, "error": String(ver.get("error", "Wrong code — try again.")), "restored": false}
	# The code won — persist the session now, so a restart restores the
	# sign-in instead of losing it (v11 session persistence).
	# v8.2: the session user IS the account — record it before any
	# upsert, so the gmail rule in _cloud_upsert includes the Gmail.
	Save.account_id = Supabase.user_id
	_persist_session()
	# A native login sheet left pending is over now.
	if _login_pending:
		_end_login_pending()
	var got := await Supabase.get_profile_by_gmail(g)
	if not bool(got.get("ok", false)):
		return {"ok": false, "error": String(got.get("error", "Could not load the profile.")), "restored": false}
	var row: Dictionary = got.get("data", {})
	if row.is_empty():
		if not allow_create:
			return {"ok": false, "error": "No account found for that Gmail yet — register first.", "restored": false}
		# First verification: this Gmail has no cloud profile yet — the
		# local profile IS the account, so upload it as the cloud row.
		Save.account_verified = true
		Save.save()
		# v8.2: adopt the prior anonymous row first (same 409 trap as
		# _complete_sign_in — a guest who claimed a name then registers
		# with Gmail would otherwise collide with their own anon row).
		if prior_user_id != "" and prior_user_id != Supabase.user_id:
			await Supabase.adopt_anon_profile(prior_user_id)
		var up := await _cloud_upsert()
		login_finished.emit(true, "")
		if bool(up.get("ok", false)):
			return {"ok": true, "error": "", "restored": false}
		return {"ok": true, "error": "Verified — cloud sync will retry.", "restored": false}
	# F6: last-write-wins via _local_profile_wins (v8.1) — a local
	# profile that was NEVER cloud-synced must never beat an existing
	# cloud row: a guest who played locally then signs in gets their
	# cloud progress back, not a fresh local profile uploaded over
	# it. Once synced, normal last-write-wins applies (see
	# local_profile_row / _local_modified_iso).
	# v8.2 account-switch guard (§5.3): the sign-in landed on a
	# DIFFERENT Auth user id than the session had before (an anonymous
	# id -> this Gmail's id) — the cloud row wins UNCONDITIONALLY.
	# The Google account's cloud row is the older, verified progress;
	# the anonymous session was a fresh guest, and its local progress
	# is abandoned (its profile row stays orphaned in the DB; local
	# Save is replaced by apply_cloud_profile below).
	if prior_user_id != "" and prior_user_id != Supabase.user_id:
		apply_cloud_profile(row, true)
		login_finished.emit(true, "")
		return {"ok": true, "error": "", "restored": true}
	if _local_profile_wins(local_row, row):
		Save.account_verified = true
		Save.save()
		await _cloud_upsert()
		login_finished.emit(true, "")
		return {"ok": true, "error": "", "restored": true}
	apply_cloud_profile(row, true)
	login_finished.emit(true, "")
	return {"ok": true, "error": "", "restored": true}

## Write a cloud profile row into the local Save (coins, XP, stats,
## shop, name). `verified` marks the Gmail as proven.
func apply_cloud_profile(row: Dictionary, verified: bool) -> void:
	Save.account_id = String(row.get("id", Save.account_id))
	Save.account_gmail = String(row.get("gmail", Save.account_gmail))
	Save.player_name = String(row.get("display_name", Save.player_name))
	Save.coins = int(row.get("coins", Save.coins))
	Save.gems = int(row.get("gems", Save.gems))
	Save.xp = int(row.get("xp", Save.xp))
	Save.matches_played = int(row.get("matches_played", Save.matches_played))
	Save.matches_won = int(row.get("matches_won", Save.matches_won))
	Save.online_wins = int(row.get("online_wins", Save.online_wins))
	Save.queens_covered = int(row.get("queens_covered", Save.queens_covered))
	# Dec 17 fix6: match_points syncs now; max() so a cloud row from
	# before the sync existed (0) never wipes real local points.
	Save.match_points = maxi(Save.match_points, int(row.get("match_points", 0)))
	var boards: Array = row.get("owned_boards", Save.owned_boards)
	if boards is Array and not boards.is_empty():
		Save.owned_boards = boards
	var strikers: Array = row.get("owned_strikers", Save.owned_strikers)
	if strikers is Array and not strikers.is_empty():
		Save.owned_strikers = strikers
	Save.equipped_board = String(row.get("equipped_board", Save.equipped_board))
	Save.equipped_striker = String(row.get("equipped_striker", Save.equipped_striker))
	Save.account_verified = verified
	Save.account_synced_at = int(Time.get_unix_time_from_system())
	Save.save()
	account_changed.emit()

## Last-write-wins between a local profile row and a cloud row (both in
## Supabase profile shape, with updated_at ISO strings). Pure — tested.
## Missing/empty side loses; a tie goes to the cloud row.
static func resolve_profile(local_row: Dictionary, cloud_row: Dictionary) -> Dictionary:
	if local_row.is_empty():
		return cloud_row
	if cloud_row.is_empty():
		return local_row
	var local_at := String(local_row.get("updated_at", ""))
	var cloud_at := String(cloud_row.get("updated_at", ""))
	if local_at == "" and cloud_at == "":
		return cloud_row
	if local_at == "":
		return cloud_row
	if cloud_at == "":
		return local_row
	return cloud_row if cloud_at >= local_at else local_row

## v8.1: does the local profile win over an existing cloud row?
## Normal last-write-wins (resolve_profile) — EXCEPT a local profile
## that was NEVER cloud-synced (account_synced_at == 0) never wins:
## a fresh install's save file is always "new" (see
## _local_modified_iso), and a guest who played locally then signs in
## would otherwise upload fresh local coins over their real cloud
## progress. An empty cloud row is not a win to contest — the local
## profile claims the Gmail (the caller's first-sign-in path).
## Pure except for the Save read — tested via the mock server.
func _local_profile_wins(local_row: Dictionary, cloud_row: Dictionary) -> bool:
	if cloud_row.is_empty():
		return true
	if Save.account_synced_at == 0:
		return false
	return resolve_profile(local_row, cloud_row) == local_row

## The local profile as a Supabase-shaped row, with updated_at = the
## local profile's REAL last-modified time as an ISO string (F6) — or
## no updated_at at all when the local profile carries nothing newer
## than the cloud (see _local_modified_iso). Callers must capture this
## BEFORE any save in the login flow: a save during login would bump
## the file's mtime and make the local profile look brand-new.
static func local_profile_row() -> Dictionary:
	var row := Supabase.profile_row(Save.account_id, Save.account_gmail, Save.player_name,
		Save.coins, Save.xp, Save.matches_played, Save.matches_won, Save.online_wins,
		Save.queens_covered, Save.owned_boards, Save.owned_strikers,
		Save.equipped_board, Save.equipped_striker, Save.match_points, Save.gems)
	var stamp := _local_modified_iso()
	if stamp != "":
		row["updated_at"] = stamp
	return row

## ISO last-modified time of the local profile, or "" when the local
## profile has nothing newer than the cloud (so resolve_profile lets
## the cloud row win). Every coin/XP/stat/shop change saves the file
## immediately, so the save file's mtime IS the local profile's
## last-modified time — with two guards:
## - synced before: the sync itself saves the file, so a mtime within
##   1 s of the last sync is the sync's own save, not new progress;
##   only a later save means the player played offline since syncing.
## - never synced: a fresh install's save file is always "new", so
##   mtime alone would let 1,000 starting coins overwrite real cloud
##   progress on a reinstall — only count it when the local profile
##   actually holds progress beyond the fresh-install defaults.
static func _local_modified_iso() -> String:
	var mtime := FileAccess.get_modified_time(Save.SAVE_PATH)
	if mtime <= 0:
		return ""
	if Save.account_synced_at > 0:
		if mtime <= Save.account_synced_at + 1:
			return ""
	elif not _local_has_progress():
		return ""
	return Time.get_datetime_string_from_unix_time(mtime, true).replace(" ", "T") + "+00:00"

## True when the local profile holds anything beyond a fresh install
## (non-starting coins, any XP/matches, or shop items beyond classic).
static func _local_has_progress() -> bool:
	return Save.coins != Save.STARTING_COINS or Save.xp > 0 \
		or Save.matches_played > 0 or Save.matches_won > 0 \
		or Save.online_wins > 0 or Save.tour_wins > 0 \
		or Save.queens_covered > 0 \
		or (Save.owned_boards as Array).size() > 1 \
		or (Save.owned_strikers as Array).size() > 1

# ------------------------------------------------------- native login
# Google: Credential Manager bottom sheet (in-app, all accounts).
# Facebook: Facebook SDK native-app login (NATIVE_ONLY).
# No browser fallback exists any more — when a native path cannot
# run, the tap refuses with the exact reason and Guest stays open.

## WHY native Google cannot run — "" when it can.
func native_google_unavailable_reason() -> String:
	if not Supabase.configured:
		return "backend not configured"
	if not Supabase.google_enabled:
		return "Google provider off"
	if Supabase.google_client_id == "":
		return "no Web client id (backend_config.json google_client_id is empty)"
	if _native == null:
		return "native wrapper missing"
	var google_reason: String = _native.google_unavailable_reason()
	if google_reason != "":
		return google_reason
	return ""

func native_google_available() -> bool:
	return native_google_unavailable_reason() == ""

## WHY native Facebook cannot run — "" when it can.
func native_facebook_unavailable_reason() -> String:
	if not Supabase.configured:
		return "backend not configured"
	if not Supabase.facebook_enabled:
		return "Facebook provider off"
	if Supabase.facebook_app_id == "":
		return "no Facebook app id (backend_config.json facebook_app_id is empty)"
	if Supabase.facebook_client_token == "":
		return "no Facebook client token (backend_config.json facebook_client_token is empty)"
	if _native == null:
		return "native wrapper missing"
	var facebook_reason: String = _native.facebook_unavailable_reason()
	if facebook_reason != "":
		return facebook_reason
	return ""

func native_facebook_available() -> bool:
	return native_facebook_unavailable_reason() == ""

## Test seam: inject a mock native plugin (same methods + signals
## as BmsNativeLogin) so the native paths run headless.
func set_native_login_test_plugin(plugin: Object) -> void:
	if _native != null:
		_native.set_test_plugin(plugin)

## Shared pending-run setup. Returns false when the same run is
## already showing (caller treats that as started).
func _begin_login_run(kind: String, link: bool) -> bool:
	if _login_pending:
		if _login_kind == kind:
			return false
		_end_login_pending()
	_link_mode = link
	_login_kind = kind
	_login_pending = true
	_login_deadline = Time.get_unix_time_from_system() + 300.0
	_login_started_at = Time.get_unix_time_from_system()
	return true

## Start native Google sign-in (in-app bottom sheet). True once
## the chooser is showing; google_finished fires when it resolves.
## On refusal google_finished(false, reason) fires and false
## returns — never a browser, never silent.
func begin_google_sign_in() -> bool:
	return _begin_google_flow(false)

## Start native Google LINK ("Save your progress"): same chooser,
## token exchanged with link_identity:true so Google attaches to
## the CURRENT (anonymous) user. google_link_finished resolves it.
func begin_google_link() -> bool:
	if not has_identity():
		google_link_finished.emit(false, "A guest account must be created before linking Google.")
		return false
	return _begin_google_flow(true)

func _begin_google_flow(link: bool) -> bool:
	var kind := "google_link" if link else "google"
	if not native_google_available():
		var reason := native_google_unavailable_reason()
		print("[GOOGLE] native chooser unavailable (%s)" % reason)
		# Exact reason ON SCREEN (Dec 18, screenshot 6456): the
		# generic red text hid which gate tripped on his phone.
		_emit_finished(false,
			"Google sign-in is not available right now (%s) — play as a guest, or try again." % reason, kind)
		return false
	if not _begin_login_run(kind, link):
		return true # same chooser already showing
	print("[GOOGLE] native chooser opening (in-app, no browser)%s" % (" — linking" if link else ""))
	_run_google_flow()
	return true

## The Google runner: chooser -> ID token -> Supabase exchange ->
## sign-in claim/restore tail, or link tail. Generation guard:
## a runner returning after cancel/timeout stays silent.
func _run_google_flow() -> void:
	var run_id := _run_id
	var local_row := local_profile_row()
	var prior_user_id := Supabase.user_id
	var link := _link_mode
	var kind := _login_kind
	var raw_nonce := Supabase.random_nonce()
	var res: Dictionary = await _native.google_sign_in(
		Supabase.google_client_id, Supabase.sha256_hex(raw_nonce))
	if run_id != _run_id:
		return
	# Dec 23 v14.26: do NOT end pending here. The old code cleared
	# it before the Supabase exchange, killing the deadline
	# watchdog + entry recovery timer for the whole exchange/tail
	# (a hang there spun forever with no way out). Pending now
	# ends in _emit_finished, the one terminal exit.
	if res is not Dictionary or not bool(res.get("ok", false)):
		var msg := "Google sign-in did not answer — try again, or play as a guest."
		if res is Dictionary and String(res.get("error", "")) != "":
			msg = String(res.get("error", ""))
		_emit_finished(false, msg, kind, run_id)
		return
	var id_token := String(res.get("id_token", ""))
	if link:
		var lex := await Supabase.link_identity_with_id_token("google", id_token, raw_nonce)
		if run_id != _run_id:
			return
		if not bool(lex.get("ok", false)):
			if Supabase.is_already_linked_error(String(lex.get("error", ""))):
				_emit_finished(false, "already_linked", kind, run_id)
			else:
				_emit_finished(false,
					String(lex.get("error", "Linking your Google account failed.")), kind, run_id)
			return
		_persist_session()
		var luser: Dictionary = (lex.get("data", {}) as Dictionary).get("user", {})
		var lgmail := String(luser.get("email", "")).strip_edges().to_lower()
		if lgmail == "":
			lgmail = String(res.get("email", "")).strip_edges().to_lower()
		if lgmail == "":
			_emit_finished(false, "Linking did not return an email address.", kind, run_id)
			return
		var lmeta: Dictionary = luser.get("user_metadata", {})
		var lgname := String(lmeta.get("full_name", lmeta.get("name", ""))).strip_edges()
		if lgname == "":
			lgname = String(res.get("display_name", "")).strip_edges()
		var lres := await _complete_link(lgmail, lgname)
		_emit_finished(bool(lres.get("ok", false)),
			"" if bool(lres.get("ok", false)) else String(lres.get("error", "Linking your Google account failed.")), kind, run_id)
		return
	var ex := await Supabase.sign_in_with_id_token("google", id_token, raw_nonce)
	if run_id != _run_id:
		return
	if not bool(ex.get("ok", false)):
		_emit_finished(false, String(ex.get("error", "Google sign-in failed.")), kind, run_id)
		return
	_persist_session()
	var user: Dictionary = (ex.get("data", {}) as Dictionary).get("user", {})
	var gmail := String(user.get("email", "")).strip_edges().to_lower()
	if gmail == "":
		gmail = String(res.get("email", "")).strip_edges().to_lower()
	if gmail == "":
		_emit_finished(false, "Sign-in did not return an email address.", kind, run_id)
		return
	var meta: Dictionary = user.get("user_metadata", {})
	var gname := String(meta.get("full_name", meta.get("name", ""))).strip_edges()
	Save.set_avatar_url(String(meta.get("picture", meta.get("avatar_url", ""))))
	if gname == "":
		gname = String(res.get("display_name", "")).strip_edges()
	await _complete_sign_in(gmail, gname, "google", local_row, prior_user_id, run_id)

## Start native Facebook sign-in (Facebook app SSO, never a
## browser). True once the Facebook sheet is showing;
## facebook_finished fires when it resolves. Refusals emit
## facebook_finished(false, reason) and return false.
func begin_facebook_sign_in() -> bool:
	return _begin_facebook_flow(false)

## Start native Facebook LINK: same sheet, access token exchanged
## with link_identity:true so Facebook attaches to the CURRENT
## (anonymous) user — same Auth UID, same profile, coins kept.
func begin_facebook_link() -> bool:
	if not has_identity():
		facebook_link_finished.emit(false, "A guest account must be created before linking Facebook.")
		return false
	return _begin_facebook_flow(true)

func _begin_facebook_flow(link: bool) -> bool:
	var kind := "facebook_link" if link else "facebook"
	if not native_facebook_available():
		var reason := native_facebook_unavailable_reason()
		print("[FACEBOOK] native login unavailable (%s)" % reason)
		_emit_finished(false,
			"Facebook sign-in is not configured yet. Please use Google for now."
			if reason.contains("client token") or reason.contains("app id") or reason.contains("provider")
			else "Facebook sign-in is not available right now (%s) — use Google, or play as a guest." % reason, kind)
		return false
	if not _begin_login_run(kind, link):
		return true
	print("[FACEBOOK] native app login opening (no browser)%s" % (" — linking" if link else ""))
	_run_facebook_flow()
	return true

## The Facebook runner: native sheet -> access token -> Supabase
## exchange (provider=facebook, id_token=<access token>) ->
## sign-in tail by Auth UID, or link tail. Generation-guarded.
func _run_facebook_flow() -> void:
	var run_id := _run_id
	var prior_user_id := Supabase.user_id
	var link := _link_mode
	var kind := _login_kind
	var res: Dictionary = await _native.facebook_sign_in(
		Supabase.facebook_app_id, Supabase.facebook_client_token)
	if run_id != _run_id:
		return
	# Pending stays through exchange+tail (see Google runner).
	if res is not Dictionary or not bool(res.get("ok", false)):
		var msg := "Facebook sign-in did not answer — try again, or use Google."
		if res is Dictionary and String(res.get("error", "")) != "":
			msg = String(res.get("error", ""))
		_emit_finished(false, msg, kind, run_id)
		return
	var access_token := String(res.get("access_token", ""))
	if link:
		var lex := await Supabase.link_identity_with_id_token("facebook", access_token)
		if run_id != _run_id:
			return
		if not bool(lex.get("ok", false)):
			if Supabase.is_already_linked_error(String(lex.get("error", ""))):
				_emit_finished(false, "already_linked", kind, run_id)
			else:
				_emit_finished(false,
					String(lex.get("error", "Linking your Facebook account failed.")), kind, run_id)
			return
		_persist_session()
		var lres := await _complete_facebook_link(prior_user_id)
		_emit_finished(bool(lres.get("ok", false)),
			"" if bool(lres.get("ok", false)) else String(lres.get("error", "Linking your Facebook account failed.")), kind, run_id)
		return
	var ex := await Supabase.sign_in_with_id_token("facebook", access_token)
	if run_id != _run_id:
		return
	if not bool(ex.get("ok", false)):
		_emit_finished(false, String(ex.get("error", "Facebook sign-in failed.")), kind, run_id)
		return
	_persist_session()
	var user: Dictionary = (ex.get("data", {}) as Dictionary).get("user", {})
	var meta: Dictionary = user.get("user_metadata", {})
	var provider_name := String(meta.get("full_name", meta.get("name", ""))).strip_edges()
	Save.set_avatar_url(String(meta.get("picture", meta.get("avatar_url", ""))))
	await _complete_facebook_sign_in(provider_name, prior_user_id, run_id)

## Link success tail. Called after the native link exchange won. Returns {ok, error} — the caller emits
## google_link_finished. Any failure leaves the anon session EXACTLY
## as it was (never sign_out on a link failure — the player keeps
## playing as anon).
##   1. get_user_identities() confirms a google identity is now
##      attached; if not, fail loudly (never claim success on a
##      half-link).
##   2. Save.account_gmail = gmail; verified; save; _persist_session()
##      (tokens may have rotated).
##   3. The row id is UNCHANGED (same anon user id), so _cloud_upsert()
##      now sends gmail and the claimed display_name — the anon
##      progress (coins/XP/shop) is now the Google-linked profile's
##      progress: the same row wins because it IS the same row.
##      Nothing is merged, nothing is overwritten. A provider name is
##      adopted ONLY through the claim (§4.4 guard): a taken name
##      leaves link_name_suggestion for the name sheet instead of
##      409-ing the upsert, and the link still succeeds.
func _complete_link(gmail: String, gname: String) -> Dictionary:
	link_name_suggestion = ""
	var idents := await Supabase.get_user_identities()
	if not bool(idents.get("ok", false)):
		return {"ok": false, "error": "Could not confirm the Google link — try again."}
	var has_google := false
	for ident in (idents.get("identities", []) as Array):
		if ident is Dictionary and String(ident.get("provider", "")) == "google":
			has_google = true
	if not has_google:
		return {"ok": false, "error": "Could not confirm the Google link — try again."}
	Save.account_gmail = gmail
	Save.account_verified = true
	Save.save()
	_persist_session()
	if (Save.player_name == "" or Save.player_name == "Player") and gname != "":
		var claim := await claim_display_name(gname)
		if not bool(claim.get("ok", false)) and String(claim.get("error", "")) == "taken":
			link_name_suggestion = String(claim.get("suggested", ""))
			# Link succeeded; the name is still unset — Main opens
			# the name sheet pre-filled with the suggestion. The
			# profile syncs when the name is claimed (the claim
			# does it), so no upsert here.
			return {"ok": true, "error": ""}
		# Claim won: the name is saved and the profile synced.
		return {"ok": true, "error": ""}
	var up := await _cloud_upsert()
	if not bool(up.get("ok", false)):
		return {"ok": true, "error": "Linked — cloud sync will retry."}
	return {"ok": true, "error": ""}

## Shared tail of every sign-in: claim or restore the cloud profile
## for the Gmail, then emit the finished signal by kind. `local_row`
## is the local profile captured BEFORE the return finished (any save
## since would fake a brand-new local profile) — the same
## last-write-wins rule as the OTP login path (F6, v8.1
## _local_profile_wins): a newer local profile is kept and pushed,
## otherwise the cloud row is applied. v8.1 FAIL-SAFE: a FAILED
## profile lookup returns an error and NEVER falls through to an
## unconditional _cloud_upsert() of the local profile — that would
## overwrite the player's real cloud row with a fresh local one.
## v8.2: `prior_user_id` is the Auth user id the session had BEFORE
## the exchange. When it is non-empty and differs from the session id
## after the exchange, this sign-in is an ACCOUNT SWITCH (the anon
## player signed in as a returning Google player): the cloud row wins
## UNCONDITIONALLY — apply_cloud_profile(row, true), skipping the
## _local_profile_wins comparison entirely. The local anon progress
## is abandoned, never uploaded, never merged (F7's rule, extended
## to switches). The provider name is adopted ONLY through the claim
## (§4.4 guard): a taken name leaves link_name_suggestion for the
## name sheet instead of 409-ing the upsert.
func _complete_sign_in(gmail: String, provider_name: String, kind: String, local_row: Dictionary, prior_user_id: String = "", run_id: int = -1) -> void:
	link_name_suggestion = ""
	# The session user IS the account now — record it before any
	# upsert, so the gmail rule in _cloud_upsert (gmail only when the
	# local account id matches the session id) includes the Gmail on
	# the first sign-in upsert instead of erasing it.
	Save.account_id = Supabase.user_id
	var got := await Supabase.get_profile_by_gmail(gmail)
	if not bool(got.get("ok", false)):
		_emit_finished(false, "Could not load your profile — check your connection and try again.", kind, run_id)
		return
	var row: Dictionary = got.get("data", {})
	# v8.2: adopt the provider name only if the player has none of
	# their own yet — and only THROUGH the claim (a taken name must
	# not be written locally and then 409 on the upsert).
	var adopted := provider_name != "" and (Save.player_name == "" or Save.player_name == "Player")
	if not row.is_empty():
		if prior_user_id != "" and prior_user_id != Supabase.user_id:
			# ACCOUNT SWITCH (v8.2 §5.3): the cloud row wins
			# unconditionally. Bm Sirimanna's 900 coins / level 3
			# are restored exactly; the local anon progress is
			# abandoned, never uploaded.
			apply_cloud_profile(row, true)
			_emit_finished(true, "", kind, run_id)
			return
		if _local_profile_wins(local_row, row):
			Save.account_gmail = gmail
			Save.account_verified = true
			Save.save()
			if adopted:
				var claim := await claim_display_name(provider_name)
				if not bool(claim.get("ok", false)) and String(claim.get("error", "")) == "taken":
					link_name_suggestion = String(claim.get("suggested", ""))
					_emit_finished(true, "", kind, run_id)
					return
			else:
				await _cloud_upsert()
		else:
			apply_cloud_profile(row, true)
		_emit_finished(true, "", kind, run_id)
		return
	# First sign-in with this Gmail: keep the local name/coins, claim it.
	Save.account_gmail = gmail
	Save.account_verified = true
	Save.save()
	# v8.2: adopt the prior anonymous profile row FIRST, when there
	# was one. A guest who claimed a name already has a profile row
	# under the anon id — without the adopt, the upsert below (and a
	# provider-name claim above it) 409s on the lower(display_name)
	# unique index: the name is already taken by the guest's OWN row.
	# The RPC moves that row (gmail IS NULL) onto this Auth id,
	# invites included. A failure here is not fatal: not_found just
	# means there was no anon row, and the plain upsert creates one.
	if prior_user_id != "" and prior_user_id != Supabase.user_id:
		await Supabase.adopt_anon_profile(prior_user_id)
	if adopted:
		var claim2 := await claim_display_name(provider_name)
		if not bool(claim2.get("ok", false)) and String(claim2.get("error", "")) == "taken":
			link_name_suggestion = String(claim2.get("suggested", ""))
			_emit_finished(true, "", kind, run_id)
			return
		_emit_finished(true, "", kind, run_id)
		return
	var up := await _cloud_upsert()
	if bool(up.get("ok", false)):
		_emit_finished(true, "", kind, run_id)
	else:
		_emit_finished(true, "Signed in — cloud sync will retry.", kind, run_id)

## Shared tail of a native Facebook sign-in: claim or
## restore the cloud profile for the Auth UID — never by email, so a
## Facebook sign-in can never merge into a Google account that shares
## the same email (v1: separate accounts). Mirrors _complete_sign_in's
## §4.4 guard: the provider name goes through claim_display_name, so
## a taken name leaves link_name_suggestion for the name sheet instead
## of 409-ing on the lower(display_name) unique index. A first
## Facebook sign-in adopts the prior anonymous profile row when there
## was one (same as the Google path — the guest keeps their coins).
func _complete_facebook_sign_in(provider_name: String, prior_user_id: String = "", run_id: int = -1) -> void:
	link_name_suggestion = ""
	var facebook_uid := Supabase.user_id
	if facebook_uid == "":
		_emit_finished(false, "Facebook sign-in did not return an account ID.", "facebook", run_id)
		return
	# The session user IS the account now.
	Save.account_id = facebook_uid
	Save.account_gmail = ""
	Save.account_verified = true
	Save.save()
	var got := await Supabase.get_profile_by_id(facebook_uid)
	if not bool(got.get("ok", false)):
		_emit_finished(false, "Could not load your Facebook profile. Please try again.", "facebook", run_id)
		return
	var row: Dictionary = got.get("data", {})
	if not row.is_empty():
		# Existing Facebook account: restore the cloud profile.
		# Never upload local guest progress over this account.
		apply_cloud_profile(row, true)
		_emit_finished(true, "", "facebook", run_id)
		return
	# First Facebook sign-in: adopt the prior anonymous profile row
	# when there was one (same as the Google path). A failure here is
	# not fatal: not_found just means there was no anon row, and the
	# claim below creates one.
	if prior_user_id != "" and prior_user_id != Supabase.user_id:
		await Supabase.adopt_anon_profile(prior_user_id)
	# Adopt the provider name only if the player has none of their
	# own yet — and only THROUGH the claim.
	var adopted := provider_name != "" and (Save.player_name == "" or Save.player_name == "Player")
	if adopted:
		var claim := await claim_display_name(provider_name)
		if not bool(claim.get("ok", false)) and String(claim.get("error", "")) == "taken":
			link_name_suggestion = String(claim.get("suggested", ""))
			_emit_finished(true, "", "facebook", run_id)
			return
		_emit_finished(true, "", "facebook", run_id)
		return
	var up := await _cloud_upsert()
	if bool(up.get("ok", false)):
		_emit_finished(true, "", "facebook", run_id)
	else:
		_emit_finished(true, "Signed in — cloud sync will retry.", "facebook", run_id)

## Completion of a native Facebook link: confirm the session
## is still the SAME anonymous user and the Facebook identity is
## attached to it. Returns {ok, error}.
func _complete_facebook_link(uid_before: String) -> Dictionary:
	if uid_before == "" or Supabase.user_id != uid_before:
		return {"ok": false, "error": "The Facebook link did not return to the original guest account."}
	var identities := await Supabase.get_user_identities()
	if not bool(identities.get("ok", false)):
		return {"ok": false, "error": "Could not verify the Facebook identity."}
	var found := false
	for identity in identities.get("identities", []):
		if String(identity.get("provider", "")) == "facebook":
			found = true
			break
	if not found:
		return {"ok": false, "error": "Facebook was not attached to this guest account."}
	# Same Auth UID, same profile row, same coins/XP/stats.
	Save.account_id = uid_before
	Save.save()
	return {"ok": true, "error": ""}


# ---------------------------------------------------------------- sign out

## Sign out: clears the local account AND all local progress, so the
## next player starts from a fresh install (F7 — the old version kept
## coins, XP, stats, shop ownership and the player name, and the next
## registration inherited them and uploaded them as its own cloud
## profile). Device preferences (aim guide, sound, server host) are
## NOT progress and are kept. The cloud profile is untouched — the
## player can sign back in with the same Gmail to restore it.
func sign_out() -> void:
	_end_login_pending()
	Save.account_gmail = ""
	Save.account_id = ""
	Save.account_verified = false
	Save.account_created_at = ""
	Save.account_synced_at = 0
	Save.player_name = "Player"
	Save.coins = Save.STARTING_COINS
	Save.xp = 0
	Save.matches_played = 0
	Save.matches_won = 0
	Save.solo_wins = 0
	Save.online_wins = 0
	Save.tour_wins = 0
	Save.queens_covered = 0
	Save.match_points = 0
	Save.world_rank = 0
	Save.owned_boards = ["board01"]
	Save.owned_strikers = ["striker01"]
	Save.equipped_board = "board01"
	Save.equipped_striker = "striker01"
	Save.daily_streak = 0
	Save.last_daily_claim = ""
	Save.ad_count_today = 0
	Save.ad_coins_today = 0
	Save.ad_date = ""
	Save.aim_assist_until = 0
	Save.aim_assist_ads_progress = 0
	Save.interstitial_counter = 0
	Save.pending_pot = 0 # F9: a win pot held on the win screen belongs to this player
	Save.pending_stake = 0 # V6 pairing: same rule for an unsettled stake
	# v11 session persistence: sign-out clears the saved session too,
	# or the next launch would silently restore the old account.
	Save.session_access_token = ""
	Save.session_refresh_token = ""
	Save.session_saved_at = 0
	# v9 entry: sign-out is a fresh start for the next player — the
	# login-choice screen shows again on the next launch.
	Save.entry_choice_made = false
	session_refresh_failed = false
	Save.save()
	Supabase.access_token = ""
	Supabase.user_id = ""
	Supabase.refresh_token = ""
	Supabase.disconnect_realtime()
	account_changed.emit()

# ------------------------------------------------------------------ utils

static func generate_uuid() -> String:
	const HEX := "0123456789abcdef"
	var out := ""
	for i in range(32):
		if i == 8 or i == 12 or i == 16 or i == 20:
			out += "-"
		if i == 12:
			out += "4" # version 4
		elif i == 16:
			out += HEX[8 + randi() % 4] # variant 10xx
		else:
			out += HEX[randi() % 16]
	return out
