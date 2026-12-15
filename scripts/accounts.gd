extends Node

## Accounts (v8.2, no-registration entry — v8.1's first-launch
## prompt is DELETED). There is no registration wall any more: every
## install signs in ANONYMOUSLY on first launch (ensure_anonymous_session)
## and goes straight to home; the player claims a unique display name
## the first time they tap an online play button (the name sheet), and
## can link Google later from home ("Save your progress") so the same
## profile survives a reinstall. The profile lives locally (Save) AND,
## when Supabase is configured, in the cloud (profiles table) — the
## profile id IS the Supabase Auth user id (anonymous first, the same
## id after a Google link).
##
## Why anonymous-first (user, 2026-12-01): players must never be asked
## to register to play; progress is saved to the cloud under the
## anonymous id, and linking Google keeps that SAME id — so nothing is
## ever duplicated or overwritten. Signing in with Google on another
## install restores that Google account's cloud profile instead (the
## prior_user_id guard in _complete_sign_in: an account switch is a
## restore, never a sync).
##
## Flows:
##   Register: name + Gmail -> local account -> a 6-digit code is sent
##     to the Gmail -> verify it here -> the OTP sign-in IS the account
##     (Supabase Auth user for that Gmail) -> the local profile is
##     uploaded as the cloud profile. "Verify later" keeps playing
##     with an unverified account; the home screen shows a VERIFY
##     GMAIL reminder until the Gmail is proven, and the cloud profile
##     is created then. Cloud failure never blocks play: the local
##     account is the source of truth on the device.
##   Sign in (returning player): Gmail -> 6-digit code sent to the
##     Gmail -> verify -> fetch the cloud profile -> apply it
##     (resolve_profile: last write wins). No cloud profile yet means
##     the player must register first.
##   Google one-tap: NATIVE first (v7) — the Android Credential
##     Manager account chooser opens IN the app (tap the Gmail icon,
##     pick an account in the small window, done; no browser) and its
##     ID token is exchanged with Supabase (signInWithIdToken). Needs
##     the GodotGoogleSignIn plugin + the Web OAuth client id
##     (backend_config.json google_client_id); while either is missing
##     the button falls back to the BROWSER path below (PKCE, v11) —
##     on Android the browser returns via the custom-scheme deep link
##     com.musehiro.carrom://auth-callback (intent filter in
##     android/build/AndroidManifest.xml + GodotApp.onNewIntent
##     writes the URI to user://auth_callback.txt, which Accounts
##     polls while a return is pending); on desktop/editor it returns
##     via the 127.0.0.1 loopback listener. The Supabase dashboard
##     must allow-list BOTH redirect URLs (see
##     docs/supabase-setup.md). Needs the Google provider enabled in
##     Supabase (a Google Cloud OAuth client — no card); until then
##     the button explains that Guest play is the way in. If the
##     browser does not return within ~60 s, the entry screen shows
##     RETRY + CANCEL (v10 recovery UI).
##   OTP magic link (v10, v11): the code email also carries a "Sign in"
##     link; the OTP request sends the platform redirect +
##     a PKCE challenge, so tapping the link returns ?code= via the
##     same return path and signs the player in — the 6-digit code
##     stays the primary path (the dashboard email template must show
##     the code {{.Token}} big and clear).

signal account_changed
signal otp_sent(email: String)
signal otp_failed(message: String)
signal login_finished(ok: bool, message: String)
signal google_finished(ok: bool, message: String)
signal google_link_finished(ok: bool, message: String)
signal facebook_finished(ok: bool, message: String)
signal facebook_link_finished(ok: bool, message: String)
signal otp_link_finished(ok: bool, message: String)
signal sync_finished(ok: bool)
## v11 P0-3: the loopback listener failed to start while a browser
## return was pending — the auth screen can read the message via
## loopback_listener_error() instead of the player staring at a dead
## screen. (On Android the listener is never started — the custom
## scheme is the return path — so this never fires there.)
signal return_listener_failed(message: String)
## v8.2: a display name was claimed (name sheet) — Main closes the
## sheet and continues into the pending online mode.
signal name_claimed(name: String)
## v8.1: the native Google chooser has been waiting a while
## (GoogleSignIn.still_waiting, ~20 s) — the auth screen says so
## early instead of leaving the player staring in silence.
signal google_still_waiting

const OTP_CODE_LEN := 6

## Scale hardening (2026-11-28): how often the mid-session refresh
## check runs (the check itself is cheap — it only calls GoTrue when
## the token is <5 min from expiry). A session open >1 h used to start
## 401-ing on every poll; the check refreshes proactively instead.
const SESSION_REFRESH_CHECK_SECONDS := 60.0

var _refresh_check_timer := 0.0 # accumulates to SESSION_REFRESH_CHECK_SECONDS
var _refresh_check_busy := false # a refresh attempt is in flight

var _loopback: TCPServer = null
var _loopback_conn: StreamPeerTCP = null
var _loopback_verifier := ""
var _loopback_done := false
## v11 P0-3: "" = the listener is running (or not needed on Android);
## non-empty = listen() failed — a loud, UI-readable failure state.
## Cleared when a listener starts OK or the pending return ends.
var _loopback_error := ""
## v10.4 registration rework — the browser PKCE fallback is allowed
## on Android too: the custom-scheme callback machinery already
## exists in the project, and the native chooser stays the first
## attempt — the browser path runs only when native is unavailable
## or failed, and Guest play stays as the recovery path. (v10.1
## history: the browser trip once showed a BLANK Supabase authorize
## page on the user's phone (2026-12-03 11:50) and never came back —
## if that recurs, the fallback is Guest play, and the native chooser
## is tried first.) test_block_browser_signin is the test seam
## (headless tests prove the refusal without an Android build).
var test_block_browser_signin := false

func browser_signin_allowed() -> bool:
	return not test_block_browser_signin

var _google_pending := false # a browser return is in flight (Google or OTP link)
var _google_deadline := 0.0 # unix time the pending return times out
var _return_kind := "" # "google" | "google_native" | "google_link" | "facebook" | "facebook_link" | "otp_link" — which return is pending
## v8.2: the in-flight Google flow is a LINK (attach Google to the
## current anonymous user), not a sign-in. Threaded through the
## native runner + the browser-return finishers; cleared by
## _end_google_pending(). The finish signal is google_link_finished.
var _link_mode := false
## v8.2: the name sheet should open pre-filled with this suggestion —
## set when a Google sign-in/link adopted a provider name that was
## already taken (the claim RPC returned it). "" = no suggestion
## pending. Main reads + clears it after showing the sheet.
var link_name_suggestion := ""
var _google_started_at := 0.0 # unix time the pending return started; 0 = resumed after a cold start (elapsed unknown)
var _file_poll_accum := 0.0 # throttle for the deep-link file poll
## v7 native Google sign-in: the Credential Manager chooser
## (scripts/google_signin.gd). Owned here so the auth screen talks to
## one object for both Google paths; created in _ready.
var _google_signin: GoogleSignIn = null
## v7: generation of the in-flight native sign-in. Bumped every time
## a pending return ends (cancel, timeout, finish) — a native runner
## that returns after its generation changed was cancelled or timed
## out meanwhile, so it must stay silent instead of emitting a second
## google_finished or completing a sign-in nobody is waiting for.
var _native_run_id := 0
## Session persistence (v11): true when a saved session existed but its
## refresh failed — the player must sign in again. The lobby reads this
## (session_needs_sign_in) and says so instead of a silent empty list.
## Never persisted — a fresh launch re-runs the restore and sets it.
var session_refresh_failed := false

func _ready() -> void:
	# v7 native Google sign-in: the wrapper around the
	# GodotGoogleSignIn plugin (no-op where the plugin is absent).
	_google_signin = GoogleSignIn.new()
	add_child(_google_signin)
	# v8.1: forward the wrapper's still-waiting signal so the auth
	# screen can say early that the chooser is still working.
	_google_signin.still_waiting.connect(func() -> void: google_still_waiting.emit())
	# Scale hardening (2026-11-28): every successful refresh — the
	# startup restore, the proactive mid-session check below, or the
	# 401-retry inside Supabase._http — rotates BOTH tokens, so the
	# rotated values must be persisted at once (a restart restores
	# with the NEW refresh token; GoTrue revokes the old one). A dead
	# refresh token surfaces separately: the player must sign in again.
	Supabase.session_refreshed.connect(_persist_session)
	Supabase.session_refresh_invalid.connect(_on_session_refresh_invalid)
	# Resume a browser return that was interrupted by the app being
	# killed while the browser was open: the PKCE verifier was
	# persisted in Save, and the deep link (if it arrived) is waiting
	# in the file GodotApp.java wrote. v10 reads the unified
	# pending_return_* slot first, then the v9 google_pkce_* slot (a
	# v9 install's pending Google sign-in). Started-at is unknown
	# after a cold start, so the recovery UI shows at once (elapsed()
	# returns 999).
	# v11 P0-3: on desktop/editor the loopback listener is RESTARTED
	# here while the return is still pending — the v10 code restored
	# the pending state but never re-listened, so a browser return
	# after a cold start hit a dead port (ERR_CONNECTION_REFUSED).
	# The restart reuses the PERSISTED verifier and the PERSISTED
	# deadline — it never mints a fresh verifier (that would kill the
	# in-flight code) and never extends the deadline. On Android
	# there is no loopback listener to restart: the custom-scheme
	# deep-link file poll is the return path there. The callback file
	# is checked BEFORE the restart, so a code that already arrived
	# is consumed (and ends the pending return) instead of the
	# restart deleting it.
	if Save.pending_return_verifier != "" and Save.pending_return_deadline > int(Time.get_unix_time_from_system()):
		_loopback_verifier = Save.pending_return_verifier
		_return_kind = Save.pending_return_kind
		_google_pending = true
		_google_deadline = float(Save.pending_return_deadline)
		_google_started_at = 0.0
		_check_pending_callback_file()
	elif Save.google_pkce_verifier != "" and Save.google_pkce_deadline > int(Time.get_unix_time_from_system()):
		_loopback_verifier = Save.google_pkce_verifier
		_return_kind = "google"
		_google_pending = true
		_google_deadline = float(Save.google_pkce_deadline)
		_google_started_at = 0.0
		_check_pending_callback_file()
	if _google_pending and not OS.has_feature("android"):
		_restart_loopback_listener()

func _process(delta: float) -> void:
	# Scale hardening (2026-11-28): mid-session token refresh. The
	# check runs every 60 s and only calls GoTrue when the access
	# token is <5 min from expiry (Supabase.session_needs_refresh) —
	# a session open >1 h used to 401 on every poll until the next
	# restart. ensure_fresh_session never loops (single-flight +
	# 60 s backoff inside Supabase); a failed refresh just retries
	# at the next check, and a dead refresh token sets
	# session_refresh_failed via _on_session_refresh_invalid.
	if Supabase.configured and Supabase.access_token != "" and Supabase.refresh_token != "":
		_refresh_check_timer += delta
		if _refresh_check_timer >= SESSION_REFRESH_CHECK_SECONDS and not _refresh_check_busy:
			_refresh_check_timer = 0.0
			if Supabase.session_needs_refresh():
				_maybe_refresh_session()
	if _loopback != null:
		if _loopback_conn == null and _loopback.is_connection_available():
			_loopback_conn = _loopback.take_connection()
		if _loopback_conn != null:
			var avail := _loopback_conn.get_available_bytes()
			if avail > 0:
				var data: Array = _loopback_conn.get_data(avail)
				var text := (data[1] as PackedByteArray).get_string_from_utf8()
				var code := _parse_loopback_code(text)
				var body := "<html><body><h1>Signed in — you can close this tab and return to BMS Carrom.</h1></body></html>"
				var resp := "HTTP/1.1 200 OK\r\nContent-Type: text/html\r\nContent-Length: %d\r\nConnection: close\r\n\r\n%s" % [body.length(), body]
				_loopback_conn.put_data(resp.to_utf8_buffer())
				_loopback_conn.disconnect_from_host()
				_loopback_conn = null
				_stop_loopback()
				if code != "":
					_finish_return(code)
				else:
					# Defensive: an implicit-flow redirect carries the
					# tokens in the query (fragments never reach a
					# server, but GoTrue may answer with ?access_token=).
					var target := text.split("\n")[0].trim_prefix("GET ").split(" ")[0]
					# v8.2: the return may carry ?error= instead
					# (already-linked on a link return) — handle it
					# before treating the target as a code/tokens.
					if _handle_callback_error("http://127.0.0.1" + target):
						pass
					else:
						var tokens := Supabase.parse_fragment_tokens("http://127.0.0.1" + target)
						if not tokens.is_empty():
							_finish_return_with_tokens(tokens)
						else:
							var kind := _return_kind
							_end_google_pending()
							_emit_return_finished(false, "Sign-in failed — the browser came back without a code. Try again, or play as a guest.", kind)
	if _google_pending:
		if Time.get_unix_time_from_system() > _google_deadline:
			var kind2 := _return_kind
			_end_google_pending()
			if kind2 == "otp_link":
				_emit_return_finished(false, "The sign-in link expired — enter the 6-digit code from your Gmail instead, or tap RESEND CODE.", kind2)
			elif kind2 == "google_link":
				_emit_return_finished(false, "Linking your Google account timed out — try again from the home screen.", kind2)
			else:
				_emit_return_finished(false, "Google sign-in timed out — try again, or play as a guest.", kind2)
			return
		_file_poll_accum += delta
		if _file_poll_accum >= 0.5:
			_file_poll_accum = 0.0
			_check_pending_callback_file()

## Emit the finished signal for a browser return, by kind. The caller
## passes the kind captured BEFORE _end_google_pending cleared it.
## "google_link" (v8.2) finishes on google_link_finished, never on
## google_finished — a link must never complete as a sign-in.
func _emit_return_finished(ok: bool, message: String, kind: String) -> void:
	if kind == "otp_link":
		otp_link_finished.emit(ok, message)
	elif kind == "google_link":
		google_link_finished.emit(ok, message)
	elif kind == "facebook":
		facebook_finished.emit(ok, message)
	elif kind == "facebook_link":
		facebook_link_finished.emit(ok, message)
	else:
		google_finished.emit(ok, message)

## Deep-link return path: GodotApp.java writes the URI the browser came
## back with (com.musehiro.carrom://auth-callback?code=...) to
## user://auth_callback.txt. Poll for it while a return is pending and
## consume it exactly once. Also accepts an implicit-flow URI
## (...#access_token=...&refresh_token=...) via tokens. Never runs for
## a native return (kind "google_native") — the chooser answers on a
## signal, and a stale callback file from an abandoned browser trip
## must never complete a native sign-in.
func _check_pending_callback_file() -> void:
	if not _google_pending:
		return
	if _return_kind == "google_native":
		return
	if not FileAccess.file_exists(Supabase.AUTH_CALLBACK_FILE):
		return
	var uri := FileAccess.get_file_as_string(Supabase.AUTH_CALLBACK_FILE).strip_edges()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Supabase.AUTH_CALLBACK_FILE))
	# v8.2: the return may carry ?error= instead of ?code= — a link
	# return for a Google identity already linked elsewhere comes
	# back as error=identity_already_exists. That is the already-linked
	# outcome, never a code to exchange.
	if _handle_callback_error(uri):
		return
	var code := Supabase.parse_callback_code(uri)
	if code != "":
		_finish_return(code)
		return
	var tokens := Supabase.parse_fragment_tokens(uri)
	if not tokens.is_empty():
		_finish_return_with_tokens(tokens)

## v8.2: handle a callback URI carrying ?error=... Returns true when
## an error was present (and the pending return was ended with the
## matching failure). A link return with
## error=identity_already_exists finishes as google_link_finished
## (false, "already_linked") — the UI maps that code to the plain
## already-linked words + a "Sign in instead" button. Any other error
## finishes with a plain message on the kind's signal. A URI with no
## error returns false (the caller proceeds to the code/tokens).
func _handle_callback_error(uri: String) -> bool:
	var err := Supabase.parse_callback_error(uri)
	if err == "":
		return false
	var kind := _return_kind
	_end_google_pending()
	if kind == "facebook_link":
		facebook_link_finished.emit(false, "Facebook is already linked to another account, or linking failed.")
	elif kind == "facebook":
		facebook_finished.emit(false, "Facebook sign-in was cancelled or failed. Please try again.")
	elif kind == "google_link" and Supabase.is_already_linked_error(err):
		google_link_finished.emit(false, "already_linked")
	elif kind == "google_link":
		google_link_finished.emit(false, "Linking your Google account failed — try again, or sign in instead.")
	elif kind == "otp_link":
		otp_link_finished.emit(false, "Sign-in failed — the browser came back with an error. Try again, or enter the 6-digit code from your Gmail.")
	else:
		google_finished.emit(false, "Google sign-in failed — the browser came back with an error. Try again, or play as a guest.")
	return true

func _end_google_pending() -> void:
	# v9: a native chooser run may still be waiting inside the
	# wrapper (its 120 s wait outlives a CANCEL / timeout-end here) —
	# release it, or the NEXT tap fails instantly with "already in
	# progress" while the old chooser is still open. cancel() also
	# asks the plugin to dismiss its chooser. A no-op when the run
	# already resolved (the runner calls this after its await).
	if _return_kind == "google_native" and _google_signin != null:
		_google_signin.cancel()
	_google_pending = false
	_return_kind = ""
	_link_mode = false # v8.2: a link flow ends with its return — the next Google tap starts fresh
	_loopback_verifier = ""
	_loopback_error = ""
	_native_run_id += 1 # v7: invalidate any native runner still awaiting the chooser
	_stop_loopback()
	Save.google_pkce_verifier = ""
	Save.google_pkce_deadline = 0
	Save.pending_return_verifier = ""
	Save.pending_return_deadline = 0
	Save.pending_return_kind = ""
	Save.save()

func is_google_pending() -> bool:
	return _google_pending and (_return_kind == "google" or _return_kind == "google_native")

func is_return_pending() -> bool:
	return _google_pending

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

## Test helper: the PKCE verifier of the pending browser return ("" when
## none). Lets tests prove a resend reuses the verifier (L5) instead of
## minting a fresh one that would kill the earlier magic link.
func pending_return_verifier() -> String:
	return _loopback_verifier

## v11 P0-3: the loopback-listener failure state the auth screen can
## read. "" = the listener is running, or no listener is needed
## (Android — the custom scheme is the return path). Non-empty =
## listen() failed while a browser return was pending: the return
## cannot arrive on the loopback, so the UI must say so (and offer
## the paste-the-code recovery) instead of waiting silently.
func loopback_listener_error() -> String:
	return _loopback_error

## Seconds since the pending browser return started. -1 when nothing is
## pending; 999 when the return was resumed after a cold start (the
## start time is unknown — the browser trip already happened, so the
## recovery UI shows at once).
func google_pending_elapsed() -> float:
	if not _google_pending:
		return -1.0
	if _google_started_at <= 0.0:
		return 999.0
	return Time.get_unix_time_from_system() - _google_started_at

## Cancel a pending browser return (RETRY button): the player starts
## over instead of staring at a dead screen.
func cancel_pending_return() -> void:
	_end_google_pending()

## Test / screenshot helper: mark a browser return as pending WITHOUT
## opening a browser (the auth screen then shows the pending + recovery
## UI). Never used in the real flow.
func debug_begin_pending_return(kind: String) -> void:
	_start_return_listener(kind, Supabase.random_verifier())

func _stop_loopback() -> void:
	if _loopback != null:
		_loopback.stop()
		_loopback = null
	_loopback_conn = null
	# NOTE: _loopback_done is NOT reset here — it guards against a
	# duplicate finish (loopback + deep link racing). A new sign-in
	# resets it in begin_google_sign_in().

## Extract the ?code=... from a loopback GET request. Returns "" when
## the request has no code (e.g. a stray probe). Pure — unit-tested.
static func _parse_loopback_code(request_text: String) -> String:
	var first_line := request_text.split("\n")[0].strip_edges()
	# "GET /callback?code=abc&state=x HTTP/1.1"
	if not first_line.begins_with("GET "):
		return ""
	var path := first_line.trim_prefix("GET ").split(" ")[0]
	if not path.begins_with("/callback"):
		return ""
	var query := path.split("?", false, 1)
	if query.size() < 2:
		return ""
	for part in query[1].split("&"):
		var kv := part.split("=", false, 1)
		if kv.size() == 2 and kv[0] == "code":
			return kv[1].uri_decode()
	return ""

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
		Save.equipped_board, Save.equipped_striker)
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

## Send the 6-digit login code to a Gmail. Fails fast when Supabase is
## not configured yet (the player then registers locally instead).
## The OTP request carries the platform redirect + a PKCE challenge
## (v10/v11): the email's "Sign in" link then returns ?code= via the
## platform return path (custom scheme on Android, loopback listener
## on desktop/editor), so tapping the link signs the player in — the
## 6-digit code in the same email stays the primary path. The listener
## only starts when no Google return is already pending (one pending
## return at a time; the Google verifier must not be clobbered).
func request_login_code(gmail: String) -> Dictionary:
	var gmail_err := valid_gmail(gmail)
	if gmail_err != "":
		return {"ok": false, "error": gmail_err}
	if not Supabase.configured:
		return {"ok": false, "error": "Sign-in with Gmail is not connected yet — register on this device for now."}
	var otp_verifier := ""
	if _google_pending and _return_kind == "otp_link":
		# L5 (resend): reuse the pending OTP-link verifier. The code
		# already emailed carries a PKCE challenge for THIS verifier —
		# sending the resend with a fresh verifier would silently kill
		# the earlier email's "Sign in" link (its code exchange would
		# fail). Both emails' links stay usable.
		otp_verifier = _loopback_verifier
	else:
		otp_verifier = Supabase.random_verifier()
	var res := await Supabase.send_otp(gmail.strip_edges().to_lower(),
		Supabase.auth_redirect_url(), Supabase.pkce_challenge(otp_verifier))
	var sent_with_redirect := false
	if bool(res.get("ok", false)):
		sent_with_redirect = true
	elif Supabase.looks_like_redirect_error(String(res.get("error", ""))):
		# The project's Redirect URLs do not allow the game's return
		# address yet (fresh project, 2026-11-27) — GoTrue rejected
		# the redirect variant. Retry once WITHOUT it: the code email
		# still arrives and the 6-digit code is the primary path; only
		# the magic-link return is lost. No second email is sent when
		# the first request succeeded, and no other failure is retried.
		# If an OTP-link return was already pending, its link is dead
		# too (same redirect) — end it so the code row is the only
		# path and a later Google sign-in is not told one is in flight.
		if _google_pending and _return_kind == "otp_link":
			_end_google_pending()
		res = await Supabase.send_otp_code_only(gmail.strip_edges().to_lower())
	if bool(res.get("ok", false)):
		if not sent_with_redirect:
			# Code-only send: no magic link will come back, so no
			# return listener — the player types the 6-digit code.
			otp_sent.emit(gmail.strip_edges().to_lower())
			return {"ok": true, "error": ""}
		if _google_pending and _return_kind == "otp_link":
			# Same return, still in flight: only extend its deadline
			# — do NOT restart the listener (that would reset the
			# start time, drop the in-flight verifier and delete a
			# callback file that may just have arrived).
			_google_deadline = Time.get_unix_time_from_system() + 300.0
			Save.pending_return_deadline = int(_google_deadline)
			Save.save()
		elif not _google_pending:
			_start_return_listener("otp_link", otp_verifier)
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
	# F6: capture the local profile row FIRST — _end_google_pending()
	# below saves the file, which would make the local profile look
	# brand-new and always win the last-write-wins comparison.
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
	# The magic link is no longer needed. End its pending return
	# pending return (loopback listener + persisted slot) so a later
	# Google sign-in can start its own return instead of being told
	# one is "already in flight".
	_end_google_pending()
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
	Save.xp = int(row.get("xp", Save.xp))
	Save.matches_played = int(row.get("matches_played", Save.matches_played))
	Save.matches_won = int(row.get("matches_won", Save.matches_won))
	Save.online_wins = int(row.get("online_wins", Save.online_wins))
	Save.queens_covered = int(row.get("queens_covered", Save.queens_covered))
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
		Save.equipped_board, Save.equipped_striker)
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

# --------------------------------------------------------- Google one-tap
# v7: TWO paths, one button. The NATIVE path is first: the Android
# Credential Manager account chooser opens IN the app (the other
# apps' pattern — tap the Gmail icon, pick an account in the small
# window, done; no browser). It needs the GodotGoogleSignIn plugin
# (addons/GodotGoogleSignIn/) AND the Web OAuth client id
# (backend_config.json google_client_id — the same Web client already
# configured in Supabase Auth -> Providers -> Google). While either
# is missing, the native path refuses fast and the BROWSER path below
# (PKCE + deep link) runs instead — the button never dies, it just
# signs in the old way. Desktop/editor have no plugin, so the browser
# path is the only one there. The token exchange (id_token grant)
# reuses the same profile claim/restore tail as the browser path
# (_complete_sign_in), so an existing account restores exactly the
# same way on either path — and neither path ever signs out.

## v8: WHY the native chooser cannot run — "" when it can. The browser
## fallback is ONLY for these genuine plugin-unavailable cases, and the
## reason is logged with the fallback (see begin_native_google_sign_in)
## so a phone log says exactly which gate failed instead of silently
## opening a browser.
func native_google_unavailable_reason() -> String:
	if not Supabase.configured:
		return "backend not configured"
	if not Supabase.google_enabled:
		return "Google provider off"
	if Supabase.google_client_id == "":
		return "no Web client id (backend_config.json google_client_id is empty)"
	if _google_signin == null or not _google_signin.is_available():
		return "GodotGoogleSignIn plugin unavailable"
	return ""

## True when the native in-app chooser can run: backend configured,
## Google provider on, a Web client id present, and the plugin
## available (Android + singleton, or a test plugin injected).
func native_google_available() -> bool:
	return native_google_unavailable_reason() == ""

## Test seam: inject a mock native plugin (same signIn + signals as
## the real GodotGoogleSignIn plugin) so the native path runs
## headless. Forwards to the wrapper; pass null to clear it.
func set_google_signin_test_plugin(plugin: Object) -> void:
	if _google_signin != null:
		_google_signin.set_test_plugin(plugin)

## Start the NATIVE Google sign-in (in-app account chooser). Returns
## false immediately when the native path cannot run — the caller
## falls back to begin_google_sign_in() (browser). Returns true once
## the chooser is showing; google_finished fires when it resolves
## (success, cancel, failure, timeout). Never fails silently.
func begin_native_google_sign_in() -> bool:
	return _begin_native_google_flow(false)

## Start the NATIVE Google LINK (v8.2, "Save your progress"): the
## same in-app chooser, but its ID token is exchanged with
## link_identity:true, so Google attaches to the CURRENT (anonymous)
## user instead of signing into a different one. google_link_finished
## fires when it resolves. False when the native path cannot run —
## the caller falls back to begin_google_link() (browser). Never
## signs out, never touches the anon session on failure.
func begin_native_google_link() -> bool:
	if not has_identity():
		return false # nothing to link to — no session yet
	return _begin_native_google_flow(true)

## Shared native-chooser entry (sign-in vs link is the `link` flag).
func _begin_native_google_flow(link: bool) -> bool:
	if not native_google_available():
		# v8: the browser fallback is ONLY for a genuinely unavailable
		# native chooser — and it must be VISIBLE in the log as a
		# fallback, never a silent browser trip. (v7 shipped an empty
		# google_client_id, so every Google tap fell back to the
		# browser by design — this line is how that is caught next
		# time, instead of a "still goes through the browser" report.)
		print("[GOOGLE] browser fallback — native chooser unavailable (%s)" % native_google_unavailable_reason())
		return false
	if _google_pending:
		if _return_kind == "google_native" and _link_mode == link:
			return true # the same chooser is already showing — don't restart it
		# An OTP-link return is pending and the player switched to
		# Google. One pending return at a time: cancel the OTP one
		# first (same rule as the browser path below).
		_end_google_pending()
	_link_mode = link
	# Native pending is in-memory only: the chooser is gone after a
	# cold start, so there is nothing to resume — no Save slot, no
	# loopback listener, no PKCE verifier. A stale callback file from
	# an abandoned browser trip is dropped so the file poll can only
	# ever pick up a code for a real browser return.
	_loopback_verifier = ""
	_loopback_done = false
	_loopback_error = ""
	_return_kind = "google_native"
	_google_pending = true
	_google_deadline = Time.get_unix_time_from_system() + 300.0
	_google_started_at = Time.get_unix_time_from_system()
	if FileAccess.file_exists(Supabase.AUTH_CALLBACK_FILE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Supabase.AUTH_CALLBACK_FILE))
	print("[GOOGLE] native chooser opening (in-app, no browser)%s" % (" — linking to the current player" if link else ""))
	_run_native_google_sign_in()
	return true

## The native runner (fire-and-forget from begin_native_google_sign_in
## / begin_native_google_link): show the chooser, exchange its ID token
## with Supabase, then — sign-in: claim or restore the cloud profile
## exactly like the browser path; link: attach Google to the CURRENT
## user (_complete_link). The generation check after the chooser await
## is the cancel/timeout guard — _end_google_pending() (cancel button,
## 300 s deadline) bumps it, so a runner that returns late stays silent
## instead of emitting a second finished signal. Never calls sign_out().
func _run_native_google_sign_in() -> void:
	var run_id := _native_run_id
	# F6: capture the local profile row BEFORE anything saves (the
	# chooser itself saves nothing, but the rule is the rule).
	var local_row := local_profile_row()
	# v8.2: capture the session's user id BEFORE the exchange — a
	# sign-in that lands on a different id is an account switch
	# (restore, never sync). And capture the link mode BEFORE the
	# chooser await: _end_google_pending() below clears _link_mode,
	# and a late runner must still know which flow it was.
	var prior_user_id := Supabase.user_id
	var link := _link_mode
	var res := await _google_signin.sign_in(Supabase.google_client_id)
	if run_id != _native_run_id:
		return # cancelled or timed out while the chooser was open
	# v9: the wrapper promises a Dictionary, but a plugin that dies
	# mid-call must never take the runner down with it (a null res
	# used to error on res.get with no google_finished and the
	# button stuck on "Connecting to Google…") — treat anything
	# else as a loud failure, exactly like a plugin failure.
	if res is not Dictionary:
		var kind0 := _return_kind
		_end_google_pending()
		if link:
			google_link_finished.emit(false, "Google sign-in did not answer — try again, or play as a guest.")
		else:
			_emit_return_finished(false, "Google sign-in did not answer — try again, or play as a guest.", kind0)
		return
	var kind := _return_kind
	_end_google_pending()
	if not bool(res.get("ok", false)):
		if link:
			google_link_finished.emit(false, String(res.get("error", "Google sign-in failed.")))
		else:
			_emit_return_finished(false, String(res.get("error", "Google sign-in failed.")), kind)
		return
	if link:
		# v8.2 link: exchange with link_identity:true — the session
		# comes back for the SAME user id, Google attached.
		var lex := await Supabase.link_identity_with_id_token(String(res.get("id_token", "")))
		if not bool(lex.get("ok", false)):
			# Already linked elsewhere is its own outcome (§5.4):
			# the plain error + "Sign in instead", never a silent
			# sign-in to the other account, never a profile write.
			if Supabase.is_already_linked_error(String(lex.get("error", ""))):
				google_link_finished.emit(false, "already_linked")
			else:
				google_link_finished.emit(false, String(lex.get("error", "Linking your Google account failed.")))
			return
		_persist_session()
		var luser: Dictionary = (lex.get("data", {}) as Dictionary).get("user", {})
		var lgmail := String(luser.get("email", "")).strip_edges().to_lower()
		if lgmail == "":
			# The chooser knows the account even when the session's
			# user record carries no email — fall back to its report.
			lgmail = String(res.get("email", "")).strip_edges().to_lower()
		if lgmail == "":
			google_link_finished.emit(false, "Linking did not return an email address.")
			return
		var lmeta: Dictionary = luser.get("user_metadata", {})
		var lgname := String(lmeta.get("full_name", lmeta.get("name", ""))).strip_edges()
		if lgname == "":
			lgname = String(res.get("display_name", "")).strip_edges()
		var lres := await _complete_link(lgmail, lgname)
		if bool(lres.get("ok", false)):
			google_link_finished.emit(true, "")
		else:
			google_link_finished.emit(false, String(lres.get("error", "Linking your Google account failed.")))
		return
	var ex := await Supabase.sign_in_with_id_token(String(res.get("id_token", "")))
	if not bool(ex.get("ok", false)):
		_emit_return_finished(false, String(ex.get("error", "Google sign-in failed.")), kind)
		return
	# The exchange won — persist the session now, so a restart restores
	# the sign-in instead of losing it (v11 session persistence).
	_persist_session()
	var user: Dictionary = (ex.get("data", {}) as Dictionary).get("user", {})
	var gmail := String(user.get("email", "")).strip_edges().to_lower()
	if gmail == "":
		# The chooser knows the account even when the session's user
		# record carries no email — fall back to its report.
		gmail = String(res.get("email", "")).strip_edges().to_lower()
	if gmail == "":
		_emit_return_finished(false, "Sign-in did not return an email address.", kind)
		return
	var meta: Dictionary = user.get("user_metadata", {})
	var gname := String(meta.get("full_name", meta.get("name", ""))).strip_edges()
	Save.avatar_url = String(meta.get("picture", meta.get("avatar_url", ""))).strip_edges()
	if gname == "":
		gname = String(res.get("display_name", "")).strip_edges()
	await _complete_sign_in(gmail, gname, "google", local_row, prior_user_id)

## Link success tail (v8.2, §5.2). Called after the link exchange
## won (native or browser). Returns {ok, error} — the caller emits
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

## Start Google sign-in (PKCE). Opens the Supabase authorize page in the
## browser; the reply comes back via the platform return path (v11):
## the custom-scheme deep link on Android, the 127.0.0.1 loopback
## listener on desktop/editor — with the deep-link file poll as the
## Android path after a cold start. The PKCE verifier is persisted in
## Save so the exchange can still complete after a cold start. Emits
## google_finished when done. Returns false immediately when the
## backend is not configured — the caller shows Guest play
## instead. Never fails silently: a browser that cannot open, or a
## flow that times out, emits google_finished(false, ...) with a
## message.
func begin_google_sign_in() -> bool:
	if not Supabase.configured:
		return false
	if not Supabase.google_enabled:
		# The project's Google provider is OFF (new project, 2026-11-27):
		# opening the authorize URL would land the player on GoTrue's
		# 400 "Unsupported provider" page with no way back into the
		# game. Refuse here instead — the caller shows Guest play.
		# Flip `google_enabled` in backend_config.json once the
		# provider is enabled in the dashboard.
		return false
	# v10.4: the browser fallback is allowed on Android too (see
	# browser_signin_allowed) — the gate below only fires for the
	# test seam. Callers show Guest play instead when it
	# refuses; Guest always works.
	if not browser_signin_allowed():
		print("[GOOGLE] browser sign-in blocked (test seam) — play as a guest instead")
		return false
	if _google_pending:
		if _return_kind == "google":
			return true # a Google return is already in flight — don't restart it
		# An OTP-link return is pending and the player switched to
		# Google. One pending return at a time: cancel the OTP one
		# first, or the Google callback would complete as an OTP-link
		# return (wrong signal — and on real Supabase the PKCE
		# exchange would fail with the OTP verifier).
		_end_google_pending()
	# NOTE (v9 root cause 1a): the old code returned false here when
	# Supabase.google_client_id was empty. The OAuth client lives
	# server-side in Supabase — the game never needs a client ID — so
	# that gate silently killed the button. It is gone.
	var verifier := Supabase.random_verifier()
	_start_return_listener("google", verifier)
	var url := Supabase.google_authorize_url(Supabase.base_url, verifier, Supabase.auth_redirect_url())
	var open_err := OS.shell_open(url)
	if open_err != OK and OS.has_feature("android"):
		# No browser to open — fail loudly instead of silently nothing.
		_end_google_pending()
		return false
	print("[GOOGLE] browser PKCE fallback started")
	return true

## Start Facebook SIGN-IN, browser PKCE flavour (v10.4): the same
## authorize shape as the Google browser fallback, provider=facebook
## — no native Facebook SDK/plugin. The return comes back via the
## EXISTING pending-return machinery with _return_kind "facebook"
## and completes in _finish_return() by Auth UID (never by email —
## v1 keeps Facebook and Google accounts separate). Emits
## facebook_finished when done. Refuses fast while the Facebook
## provider is OFF (the entry screen says so plainly instead of
## opening GoTrue's 400 "Unsupported provider" page).
## The open-failure gate is Android-only, same as the Google pair:
## on desktop a failed shell_open must NOT fail the flow (the
## pending return + paste-code fallback still work, and headless
## tests prove the return without a browser).
func begin_facebook_sign_in() -> bool:
	if not Supabase.configured:
		facebook_finished.emit(false, "Facebook sign-in is unavailable because the server is not configured.")
		return false
	if not Supabase.facebook_enabled:
		facebook_finished.emit(false, "Facebook sign-in is not configured yet. Please use Google for now.")
		return false
	if not browser_signin_allowed():
		facebook_finished.emit(false, "Facebook sign-in cannot open the browser right now. Please try again later.")
		return false
	if _google_pending:
		if _return_kind == "facebook":
			return true # a Facebook return is already in flight — don't restart it
		_end_google_pending()
	var verifier := Supabase.random_verifier()
	_start_return_listener("facebook", verifier)
	var url := Supabase.facebook_authorize_url(Supabase.base_url, verifier, Supabase.auth_redirect_url())
	var open_err := OS.shell_open(url)
	if open_err != OK and OS.has_feature("android"):
		# No browser to open — fail loudly instead of silently nothing.
		_end_google_pending()
		facebook_finished.emit(false, "Could not open the browser for Facebook sign-in. Please try again.")
		return false
	print("[FACEBOOK] browser PKCE sign-in started")
	return true

## Start Google LINK, browser flavour (v8.2, §5.2 — the fallback when
## the native chooser genuinely cannot run, same rule as the sign-in
## pair). Fetches the link authorize URL from GoTrue (GET
## /auth/v1/user/identities/authorize, skip_http_redirect=true) and
## opens it in the browser; the return comes back via the EXISTING
## pending-return machinery with the new _return_kind "google_link"
## (300 s deadline, loopback listener + deep-link file poll) and the
## code exchange completes the link on the SAME anon user.
## ASYNC: the URL fetch is a network call, so callers must
## `await` this (it returns the bool once the browser is opening).
## Returns false immediately when the backend/Google provider is off
## or there is no session to link to. Emits google_link_finished when
## done. The error=identity_already_exists redirect is detected in
## the callback parsing and surfaces as "already_linked".
func begin_google_link() -> bool:
	if not Supabase.configured:
		return false
	if not Supabase.google_enabled:
		return false
	if not has_identity():
		return false # nothing to link to — no session yet
	# v10.4: the browser fallback is allowed on Android too (see
	# browser_signin_allowed) — the gate below only fires for the
	# test seam. The native chooser is tried first by the caller.
	if not browser_signin_allowed():
		print("[GOOGLE] browser link blocked (test seam) — play as a guest instead")
		return false
	if _google_pending:
		if _return_kind == "google_link":
			return true # a link return is already in flight — don't restart it
		# Another return is pending (OTP link / Google sign-in).
		# One pending return at a time: cancel it first.
		_end_google_pending()
	var verifier := Supabase.random_verifier()
	_start_return_listener("google_link", verifier)
	_link_mode = true
	var fetched := await Supabase.fetch_link_identity_url(verifier)
	if not bool(fetched.get("ok", false)):
		_end_google_pending()
		return false
	var open_err := OS.shell_open(String(fetched.get("url", "")))
	if open_err != OK and OS.has_feature("android"):
		# No browser to open — fail loudly instead of silently nothing.
		_end_google_pending()
		return false
	return true

## Start Facebook LINK, browser flavour (v10.4): attach the Facebook
## identity to the SAME anonymous Auth UID — no new UID, no new
## profile, so Guest coins/XP/stats are preserved. Fetches the link
## authorize URL from GoTrue with provider=facebook and opens it in
## the browser; the return completes in _finish_return() with
## _return_kind "facebook_link". ASYNC: callers must `await` this.
## Returns false when the backend/Facebook provider is off or there
## is no session to link to. Emits facebook_link_finished when done.
## The open-failure gate is Android-only, same as the sign-in pair.
func begin_facebook_link() -> bool:
	if not Supabase.configured:
		facebook_link_finished.emit(false, "Facebook linking is unavailable because the server is not configured.")
		return false
	if not Supabase.facebook_enabled:
		facebook_link_finished.emit(false, "Facebook linking is not configured yet.")
		return false
	if not has_identity():
		facebook_link_finished.emit(false, "A guest account must be created before linking Facebook.")
		return false
	if not browser_signin_allowed():
		facebook_link_finished.emit(false, "Could not open the browser for Facebook linking.")
		return false
	if _google_pending:
		if _return_kind == "facebook_link":
			return true # a Facebook link return is already in flight — don't restart it
		_end_google_pending()
	var verifier := Supabase.random_verifier()
	_start_return_listener("facebook_link", verifier)
	var fetched := await Supabase.fetch_link_identity_url(verifier, "facebook")
	if not bool(fetched.get("ok", false)):
		_end_google_pending()
		facebook_link_finished.emit(false, String(fetched.get("error", "Could not start Facebook linking.")))
		return false
	var open_err := OS.shell_open(String(fetched.get("url", "")))
	if open_err != OK and OS.has_feature("android"):
		# No browser to open — fail loudly instead of silently nothing.
		_end_google_pending()
		facebook_link_finished.emit(false, "Could not open the browser for Facebook linking.")
		return false
	print("[FACEBOOK] identity link started")
	return true

## Shared setup for a pending browser return (Google or OTP link):
## fresh verifier, 300 s deadline, persisted so a cold start can
## still finish. A file left over from an abandoned return is stale —
## drop it so the poll can only pick up the code for THIS return.
## The loopback listener only starts on desktop/editor: on Android
## the custom-scheme deep link is the return path (the game is
## backgrounded while the browser is open and Android may kill it,
## so a live socket cannot be relied on). v11 P0-3: when the listener
## IS the return path and listen() fails, that failure is LOUD —
## _loopback_error is set (loopback_listener_error()), push_error
## logs it, and return_listener_failed fires — never the old silent
## "not fatal" path that left the player waiting on a dead port.
func _start_return_listener(kind: String, verifier: String) -> void:
	_loopback_verifier = verifier
	_loopback_done = false
	_loopback_error = ""
	_return_kind = kind
	_google_pending = true
	_google_deadline = Time.get_unix_time_from_system() + 300.0
	_google_started_at = Time.get_unix_time_from_system()
	Save.pending_return_verifier = verifier
	Save.pending_return_deadline = int(_google_deadline)
	Save.pending_return_kind = kind
	Save.save()
	if FileAccess.file_exists(Supabase.AUTH_CALLBACK_FILE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Supabase.AUTH_CALLBACK_FILE))
	if not OS.has_feature("android"):
		_start_loopback()

## v11 P0-3: restart the loopback listener for a return resumed
## after a cold start (_ready()). Reuses the PERSISTED verifier and
## the PERSISTED deadline — it touches neither, writes nothing to
## Save, and does NOT delete the callback file (a code that arrived
## while the app was dead must survive). Never mints a fresh verifier:
## the in-flight code was issued against the persisted one, and a
## fresh verifier would make its exchange fail. Desktop/editor only —
## Android has no loopback listener (custom scheme instead). A failed
## listen() fails LOUD via _start_loopback().
func _restart_loopback_listener() -> void:
	if not _google_pending:
		return
	if OS.has_feature("android"):
		return
	if _loopback != null:
		return
	_start_loopback()

## Bind the loopback TCPServer. Returns OK on success. On failure the
## listener is left null AND the failure is surfaced loudly:
## _loopback_error (readable via loopback_listener_error()), a
## push_error log line, and the return_listener_failed signal — so the
## auth screen can tell the player the automatic return is down and
## offer the paste-the-code recovery instead of waiting silently.
func _start_loopback() -> Error:
	_stop_loopback()
	_loopback = TCPServer.new()
	var err := _loopback.listen(Supabase.LOOPBACK_PORT, "127.0.0.1")
	if err != OK:
		_loopback = null
		_loopback_error = "Could not listen for the browser return (port %d: %s) — the automatic sign-in return is down. Paste the code from your browser address bar instead." % [Supabase.LOOPBACK_PORT, error_string(err)]
		push_error(_loopback_error)
		return_listener_failed.emit(_loopback_error)
		return err
	_loopback_error = ""
	return OK

## Finish a pending browser return with a code the player pasted from
## the browser address bar (fallback when the automatic return failed).
## Accepts a bare code or a full callback URL containing ?code=... — or
## a link carrying #access_token=... (implicit flow). Returns false
## when there is no pending return or nothing pasted.
func finish_google_with_pasted_code(raw: String) -> bool:
	if not _google_pending:
		return false
	var text := raw.strip_edges()
	if text == "":
		return false
	var code := Supabase.parse_callback_code(text)
	if code != "":
		_finish_return(code)
		return true
	var tokens := Supabase.parse_fragment_tokens(text)
	if not tokens.is_empty():
		_finish_return_with_tokens(tokens)
		return true
	_finish_return(text)
	return true

## Finish a pending browser return with a PKCE code (loopback, deep
## link, or pasted). The code exchange gives the session; the account
## email is the identity. Emits google_finished, otp_link_finished or
## (v8.2, kind "google_link") google_link_finished by the pending kind.
func _finish_return(code: String) -> void:
	if _loopback_done:
		return
	_loopback_done = true
	var kind := _return_kind
	var verifier := _loopback_verifier
	# F6: capture the local profile row BEFORE _end_google_pending()
	# saves (that save would make the local profile look brand-new).
	var local_row := local_profile_row()
	# v8.2: capture the session's user id BEFORE the exchange — a
	# sign-in that lands on a different id is an account switch.
	var prior_user_id := Supabase.user_id
	_end_google_pending()
	var res := await Supabase.exchange_pkce_code(code, verifier)
	if not bool(res.get("ok", false)):
		# v8.2: a link code exchange that 422s identity_already_exists
		# is the already-linked outcome (§5.4), not a generic failure.
		if kind == "google_link" and Supabase.is_already_linked_error(String(res.get("error", ""))):
			_emit_return_finished(false, "already_linked", kind)
		else:
			_emit_return_finished(false, String(res.get("error", "Sign-in failed.")), kind)
		return
	# The exchange won — persist the session now, so a restart restores
	# the sign-in instead of losing it (v11 session persistence).
	_persist_session()
	var user: Dictionary = (res.get("data", {}) as Dictionary).get("user", {})
	var gmail := String(user.get("email", "")).strip_edges().to_lower()
	var meta: Dictionary = user.get("user_metadata", {})
	var gname := String(meta.get("full_name", meta.get("name", ""))).strip_edges()
	Save.avatar_url = String(meta.get("picture", meta.get("avatar_url", ""))).strip_edges()
	# v10.4: Facebook returns never need an email — the profile is
	# looked up by Auth UID, never by email, so these branches run
	# BEFORE the gmail check below (a Facebook account without an
	# email permission still signs in).
	if kind == "facebook":
		await _complete_facebook_sign_in(gname, prior_user_id)
		return
	if kind == "facebook_link":
		var facebook_link_result := await _complete_facebook_link()
		if bool(facebook_link_result.get("ok", false)):
			_emit_return_finished(true, "", kind)
		else:
			_emit_return_finished(false, String(facebook_link_result.get("error", "Facebook linking failed.")), kind)
		return
	if gmail == "":
		_emit_return_finished(false, "Sign-in did not return an email address.", kind)
		return
	if kind == "google_link":
		# v8.2 browser link: the session is the SAME anon user with
		# Google attached — complete the link, never a sign-in.
		var lres := await _complete_link(gmail, gname)
		if bool(lres.get("ok", false)):
			_emit_return_finished(true, "", kind)
		else:
			_emit_return_finished(false, String(lres.get("error", "Linking your Google account failed.")), kind)
		return
	await _complete_sign_in(gmail, gname, kind, local_row, prior_user_id)

## Finish a pending browser return from implicit-flow tokens (a pasted
## link with #access_token=...). The user id comes from the token; the
## email comes from GET /auth/v1/user.
func _finish_return_with_tokens(tokens: Dictionary) -> void:
	if _loopback_done:
		return
	_loopback_done = true
	var kind := _return_kind
	# F6: capture the local profile row BEFORE _end_google_pending()
	# saves (that save would make the local profile look brand-new).
	var local_row := local_profile_row()
	# v8.2: capture the session's user id BEFORE the tokens land —
	# a sign-in that lands on a different id is an account switch.
	var prior_user_id := Supabase.user_id
	_end_google_pending()
	if not Supabase.set_session_from_tokens(String(tokens.get("access_token", "")), String(tokens.get("refresh_token", ""))):
		_emit_return_finished(false, "That sign-in link could not be read — try again, or play as a guest.", kind)
		return
	# The tokens won — persist the session now, so a restart restores
	# the sign-in instead of losing it (v11 session persistence).
	_persist_session()
	var got := await Supabase.get_user()
	var user: Dictionary = (got.get("data", {}) as Dictionary).get("user", got.get("data", {}))
	var gmail := String(user.get("email", "")).strip_edges().to_lower()
	var meta: Dictionary = user.get("user_metadata", {})
	var provider_name := String(meta.get("full_name", meta.get("name", ""))).strip_edges()
	# v10.4: Facebook returns never need an email (see _finish_return).
	if kind == "facebook":
		await _complete_facebook_sign_in(provider_name, prior_user_id)
		return
	if kind == "facebook_link":
		var link_result := await _complete_facebook_link()
		if bool(link_result.get("ok", false)):
			_emit_return_finished(true, "", kind)
		else:
			_emit_return_finished(false, String(link_result.get("error", "Facebook linking failed.")), kind)
		return
	if gmail == "":
		_emit_return_finished(false, "Sign-in did not return an email address.", kind)
		return
	if kind == "google_link":
		var lres := await _complete_link(gmail, "")
		if bool(lres.get("ok", false)):
			_emit_return_finished(true, "", kind)
		else:
			_emit_return_finished(false, String(lres.get("error", "Linking your Google account failed.")), kind)
		return
	await _complete_sign_in(gmail, "", kind, local_row, prior_user_id)

## Shared tail of every browser-return sign-in: claim or restore the
## cloud profile for the Gmail, then emit the finished signal by kind.
## `local_row` is the local profile captured BEFORE the return finished
## (any save since would fake a brand-new local profile) — the same
## last-write-wins rule as the OTP login path (F6, v8.1
## _local_profile_wins): a newer local profile is kept and pushed,
## otherwise the cloud row is applied. v8.1 FAIL-SAFE: a FAILED
## profile lookup returns an error and NEVER falls through to an
## unconditional _cloud_upsert() of the local profile — that would
## overwrite the player's real cloud row with a fresh local one (the
## OTP path already returns on lookup failure; this path did not).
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
func _complete_sign_in(gmail: String, provider_name: String, kind: String, local_row: Dictionary, prior_user_id: String = "") -> void:
	link_name_suggestion = ""
	# The session user IS the account now — record it before any
	# upsert, so the gmail rule in _cloud_upsert (gmail only when the
	# local account id matches the session id) includes the Gmail on
	# the first sign-in upsert instead of erasing it.
	Save.account_id = Supabase.user_id
	var got := await Supabase.get_profile_by_gmail(gmail)
	if not bool(got.get("ok", false)):
		_emit_return_finished(false, "Could not load your profile — check your connection and try again.", kind)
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
			_emit_return_finished(true, "", kind)
			return
		if _local_profile_wins(local_row, row):
			Save.account_gmail = gmail
			Save.account_verified = true
			Save.save()
			if adopted:
				var claim := await claim_display_name(provider_name)
				if not bool(claim.get("ok", false)) and String(claim.get("error", "")) == "taken":
					link_name_suggestion = String(claim.get("suggested", ""))
					_emit_return_finished(true, "", kind)
					return
			else:
				await _cloud_upsert()
		else:
			apply_cloud_profile(row, true)
		_emit_return_finished(true, "", kind)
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
			_emit_return_finished(true, "", kind)
			return
		_emit_return_finished(true, "", kind)
		return
	var up := await _cloud_upsert()
	if bool(up.get("ok", false)):
		_emit_return_finished(true, "", kind)
	else:
		_emit_return_finished(true, "Signed in — cloud sync will retry.", kind)

## Shared tail of a Facebook browser-return sign-in (v10.4): claim or
## restore the cloud profile for the Auth UID — never by email, so a
## Facebook sign-in can never merge into a Google account that shares
## the same email (v1: separate accounts). Mirrors _complete_sign_in's
## §4.4 guard: the provider name goes through claim_display_name, so
## a taken name leaves link_name_suggestion for the name sheet instead
## of 409-ing on the lower(display_name) unique index. A first
## Facebook sign-in adopts the prior anonymous profile row when there
## was one (same as the Google path — the guest keeps their coins).
func _complete_facebook_sign_in(provider_name: String, prior_user_id: String = "") -> void:
	link_name_suggestion = ""
	var facebook_uid := Supabase.user_id
	if facebook_uid == "":
		_emit_return_finished(false, "Facebook sign-in did not return an account ID.", "facebook")
		return
	# The session user IS the account now.
	Save.account_id = facebook_uid
	Save.account_gmail = ""
	Save.account_verified = true
	Save.save()
	var got := await Supabase.get_profile_by_id(facebook_uid)
	if not bool(got.get("ok", false)):
		_emit_return_finished(false, "Could not load your Facebook profile. Please try again.", "facebook")
		return
	var row: Dictionary = got.get("data", {})
	if not row.is_empty():
		# Existing Facebook account: restore the cloud profile.
		# Never upload local guest progress over this account.
		apply_cloud_profile(row, true)
		_emit_return_finished(true, "", "facebook")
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
			_emit_return_finished(true, "", "facebook")
			return
		_emit_return_finished(true, "", "facebook")
		return
	var up := await _cloud_upsert()
	if bool(up.get("ok", false)):
		_emit_return_finished(true, "", "facebook")
	else:
		_emit_return_finished(true, "Signed in — cloud sync will retry.", "facebook")

## Completion of a Facebook link return (v10.4): confirm the session
## is still the SAME anonymous user and the Facebook identity is
## attached to it. Returns {ok, error}.
func _complete_facebook_link() -> Dictionary:
	var uid_before := Save.account_id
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
	_end_google_pending()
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
