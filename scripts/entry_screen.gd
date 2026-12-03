class_name EntryScreen
extends Control

## Login-choice screen (v9 entry) — the FIRST screen on a fresh
## install, before home and before any anonymous sign-in. Google
## first, Guest second, never a hard wall: the guest button always
## reaches home. Once the player has chosen (Google linked, signed
## in via Gmail + code, or Guest tapped) later launches go straight
## to home as before; an existing local identity (upgrade from
## v8.5) skips this screen entirely.
##
## Look: our own words and art — the deep-red gradient from the
## same family as the home and VS screens (k_5's login-screen
## shape: logo, benefit-led heading, three big chunky 3-D buttons
## with a main label + a smaller yellow sub-label), the golden crown
## "BMS CARROM" logo, and BMS buddhika branding throughout. The
## Google button keeps Google's own white style with the
## four-colour "G" (the same icon the auth screen draws).
##
## Google flow (mirrors AuthScreen): NATIVE Credential Manager
## chooser first, browser PKCE fallback only on DESKTOP when native
## genuinely cannot run or just failed (one-shot
## _native_failed_once). v10.1: on Android there is NO browser path
## at all — Accounts refuses it there, so a failed native attempt
## retries the in-app chooser and points at Guest / Gmail + code.
## failure shows a visible error and the button comes back as the
## retry — never a silent hang: google_still_waiting (~20 s) says
## so early, and after 60 s the recovery row offers RETRY + CANCEL.
## While a Google sign-in is pending the Guest button is disabled:
## a late Google finish behind a guest session would link the Gmail
## silently, so the player must resolve or cancel Google first.
##
## Pure UI + the Google button flow: it only emits signals; Main
## wires the outcome (name-pick sheet when no name is linked yet,
## straight home when the name was restored).

signal google_signed_in
signal guest_chosen
signal gmail_code_chosen

## After this long with no Google answer, show RETRY + CANCEL.
const RECOVERY_AFTER_SEC := 60.0

var _google_button: Button
var _guest_button: Button
var _gmail_code_button: Button
var _retry_button: Button
var _cancel_button: Button
var _error_label: Label
var _info_label: Label
var _google_pending := false
var _google_native_pending := false
var _native_failed_once := false
var _recovery_shown := false
var _scroll: ScrollContainer

## True only when the player has no established identity yet:
## fresh install — no saved session, no claimed name, no linked
## Gmail, and no prior entry choice. Anyone with any of those goes
## straight to home as before. Pure (Save reads only) — tested.
static func needs_entry_screen() -> bool:
	if Save.session_refresh_token != "":
		return false
	if Save.account_gmail != "":
		return false
	if Save.player_name != "" and Save.player_name != "Player":
		return false
	if Save.entry_choice_made:
		return false
	return true

func _ready() -> void:
	UiKit.full_rect(self)
	# v10.1: full-screen deep-red gradient (the login-screen shape
	# from the reference: deep red, logo, benefit heading, three
	# chunky buttons) — the green foliage background is gone, so
	# this screen reads as the same game as home, not a plain form.
	add_child(UiKit.red_gradient_background())
	var vp := get_viewport_rect().size
	var content_w := vp.x - 48.0
	var scroll := ScrollContainer.new()
	_scroll = scroll
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.follow_focus = true
	UiKit.full_rect(scroll)
	scroll.offset_left = 24
	scroll.offset_right = -24
	scroll.offset_top = 24
	scroll.offset_bottom = -24
	add_child(scroll)
	var root := VBoxContainer.new()
	root.custom_minimum_size = Vector2(content_w, vp.y - 48.0)
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Look pass (v10.1): 16, not 18 — the top spacer below adds one
	# more separation gap to the stack, and the look test pins the
	# combined height (<= vp.y - 48). 16 keeps the total at 1212 px
	# with the spacer in; 2 px per gap is invisible.
	root.add_theme_constant_override("separation", 16)
	scroll.add_child(root)
	# Look pass (v10.1): the stack (logo + heading + 3 buttons) ended
	# ~300 px above the benefits panel, leaving a big empty red void
	# in the middle of the screen. A top spacer shares the slack with
	# the bottom spacer, so the whole stack centres instead.
	var top_spacer := Control.new()
	top_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	top_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top_spacer)
	# Logo: the golden crown "BMS CARROM" + "PLAY & ENJOY" ribbon
	# (the same artwork family as the loading and auth screens).
	# Capped at 240 px tall: at full content width the logo alone
	# is ~640 px and pushes the benefits panel below the fold on a
	# 1280 px screen (seen on the first render). KEEP_ASPECT keeps
	# it undistorted at the smaller height. v10.1: 240, not 300 —
	# with the three chunky buttons the screen must fit 720x1280
	# without scrolling (the look test pins the total height).
	var logo := TextureRect.new()
	logo.texture = preload("res://art/logo_carrom_loading.png")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.custom_minimum_size = Vector2(content_w, 240.0)
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(logo)
	# Benefit-led heading, in our own words (the reference's
	# "Login to get bonus gems and coins — Save your stats!" shape).
	var title := UiKit.title_label("Sign in to save your coins and level", 38)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(title)
	var sub := UiKit.body_label("Keep your name forever — and play players all over the world.", 20)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_color_override("font_color", Color(0.96, 0.95, 0.92))
	root.add_child(sub)
	# ---- Google first (white, chunky, main + yellow sub) ----
	_google_button = _make_google_button()
	root.add_child(_google_button)
	# ---- Guest second, always offered (orange, chunky, main + sub) ----
	_guest_button = _make_guest_button()
	root.add_child(_guest_button)
	# ---- Gmail + code third (green, chunky, main + sub — the
	# in-app fallback when Google cannot run; never a dead screen) ----
	_gmail_code_button = _make_gmail_code_button()
	root.add_child(_gmail_code_button)
	# ---- Messages (right under the buttons — always visible) ----
	_error_label = Label.new()
	_error_label.add_theme_font_size_override("font_size", 18)
	_error_label.add_theme_color_override("font_color", UiKit.RED)
	_error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_error_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_error_label.visible = false
	root.add_child(_error_label)
	_info_label = UiKit.muted_label("", 17)
	_info_label.visible = false
	_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(_info_label)
	# ---- Recovery row (RETRY + CANCEL — shown when a Google
	# sign-in has been pending too long, or after a failure the
	# Google button itself is the retry) ----
	_retry_button = UiKit.gold_button("↻  RETRY GOOGLE SIGN-IN", 26)
	_retry_button.custom_minimum_size = Vector2(0, 68)
	_retry_button.visible = false
	_retry_button.pressed.connect(_on_google_retry_pressed)
	root.add_child(_retry_button)
	_cancel_button = UiKit.dark_button("✕  CANCEL GOOGLE SIGN-IN", 22)
	_cancel_button.custom_minimum_size = Vector2(0, 60)
	_cancel_button.visible = false
	_cancel_button.pressed.connect(_on_google_cancel_pressed)
	root.add_child(_cancel_button)
	# ---- Spacer + what signing in saves (fills the bottom) ----
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(spacer)
	# v10.1: deep-red panel with a gold border (was dark green) —
	# the benefits sit on the same red as the rest of the screen.
	var benefits := PanelContainer.new()
	var bstyle := StyleBoxFlat.new()
	bstyle.bg_color = Color(0.35, 0.06, 0.10, 0.96)
	bstyle.border_color = Color(0.83, 0.69, 0.22, 0.55)
	bstyle.set_border_width_all(1)
	bstyle.set_corner_radius_all(16)
	bstyle.content_margin_left = 18
	bstyle.content_margin_right = 18
	bstyle.content_margin_top = 14
	bstyle.content_margin_bottom = 14
	benefits.add_theme_stylebox_override("panel", bstyle)
	root.add_child(benefits)
	var bcols := VBoxContainer.new()
	bcols.add_theme_constant_override("separation", 10)
	benefits.add_child(bcols)
	bcols.add_child(_benefit_row("◉", "Play players all over the world, any time"))
	bcols.add_child(_benefit_row("★", "Your coins, level and shop items are saved to your account"))
	bcols.add_child(_benefit_row("◆", "Your name is yours forever — no one else can take it"))
	var free := UiKit.muted_label("Free to play", 17)
	free.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	free.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	bcols.add_child(free)
	# Legal line (the reference's "By playing our game, you confirm
	# you accept our privacy policy and terms" shape — plain text,
	# no links: there is no in-app terms page to link to).
	var legal := UiKit.muted_label("By playing, you agree to our Terms & Conditions and Privacy Policy.", 15)
	legal.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	legal.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(legal)
	var foot := UiKit.muted_label("BMS Carrom " + HomeScreen.APP_VERSION + " • Free to play • by BMS buddhika", 16)
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(foot)
	Accounts.google_finished.connect(_on_google_finished)
	Accounts.google_still_waiting.connect(_on_google_still_waiting)
	_apply_google_availability()

func _process(_delta: float) -> void:
	if _google_pending and not _recovery_shown and Accounts.google_pending_elapsed() > RECOVERY_AFTER_SEC:
		show_recovery_ui()

## The 60 s watchdog fired (or the test calls it directly): show
## RETRY + CANCEL and say so. Public on purpose.
func show_recovery_ui() -> void:
	_recovery_shown = true
	_retry_button.visible = true
	_cancel_button.visible = true
	if _google_native_pending:
		_set_message(_info_label, "Still waiting for Google? Tap RETRY below to pick your account again, or CANCEL to play as a guest.")
	else:
		_set_message(_info_label, "Still waiting for Google? The browser sometimes doesn't come back to the game — tap RETRY below, or CANCEL to play as a guest.")

func _benefit_row(glyph: String, text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var g := Label.new()
	g.text = glyph
	g.add_theme_font_size_override("font_size", 20)
	g.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	row.add_child(g)
	var t := Label.new()
	t.text = text
	t.add_theme_font_size_override("font_size", 18)
	t.add_theme_color_override("font_color", Color(0.96, 0.95, 0.92))
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(t)
	return row

func _set_message(label: Label, text: String) -> void:
	label.text = text
	label.visible = text != ""

## Guest button: orange, chunky, main + yellow sub (the
## reference's orange "Play as Guest" shape). ThreeDButton draws
## the sub-label in gold/yellow with a dark outline, so it reads on
## the orange face.
func _make_guest_button() -> Button:
	var b := ThreeDButton.new()
	b.text = "Play as Guest"
	b.custom_minimum_size = Vector2(0, 88)
	b.add_theme_font_size_override("font_size", 26)
	b.set_colors(Color(0.98, 0.58, 0.16), Color(0.85, 0.35, 0.05), Color(0.55, 0.20, 0.02), Color.WHITE)
	b.sub_text = "No sign-in needed • Play right away"
	b.pressed.connect(func() -> void: guest_chosen.emit())
	return b

## Gmail + code button: green, chunky, main + yellow sub (the
## reference's green button shape). The in-app fallback when Google
## cannot run — the full auth screen takes it from here, and the
## code arrives by email, never through a browser.
func _make_gmail_code_button() -> Button:
	var b := ThreeDButton.new()
	b.text = "Sign in with Gmail + code"
	b.custom_minimum_size = Vector2(0, 88)
	b.add_theme_font_size_override("font_size", 26)
	b.set_colors(Color(0.35, 0.78, 0.28), Color(0.15, 0.55, 0.16), Color(0.08, 0.35, 0.08), Color.WHITE)
	b.sub_text = "We email you a 6-digit code • No browser needed"
	b.pressed.connect(func() -> void: gmail_code_chosen.emit())
	return b

## Google-style button: white, dark text, the four-colour "G" at
## the left (the auth screen's icon, reused — one G in the game).
## Chunky 3-D like the home tiles, with a sub-label underneath.
func _make_google_button() -> Button:
	var b := ThreeDButton.new()
	b.text = "Continue with Google"
	b.custom_minimum_size = Vector2(0, 88)
	b.add_theme_font_size_override("font_size", 26)
	b.set_colors(Color.WHITE, Color(0.87, 0.88, 0.90), Color(0.62, 0.63, 0.66), Color(0.12, 0.12, 0.12))
	b.pill = true
	b.sub_text = "Save progress • Keep your name forever"
	# Look pass (v10.1): the pale-gold sub-label is barely readable
	# on the white face — a darker amber with the same dark outline
	# reads like the orange/green buttons' sub-labels do.
	b.sub_color = Color(0.62, 0.38, 0.02)
	b.pressed.connect(_on_google_pressed)
	var gicon := AuthScreen.GoogleGIcon.new()
	gicon.position = Vector2(24, 26)
	gicon.size = Vector2(36, 36)
	b.add_child(gicon)
	return b

## Hide the Google button when the project's Google provider is off
## (google_enabled false): opening the authorize URL would land the
## player on GoTrue's 400 "Unsupported provider" page. Guest play
## stays — the screen is never a wall.
func _apply_google_availability() -> void:
	_google_button.visible = Supabase.google_enabled

func _set_google_pending(pending: bool, native: bool = false) -> void:
	_google_pending = pending
	_google_native_pending = pending and native
	_google_button.disabled = pending
	_google_button.text = "Connecting to Google…" if pending else "Continue with Google"
	# While Google is pending the Guest button is disabled: a late
	# Google finish behind a guest session would link the Gmail
	# silently. The player resolves or cancels Google first.
	_guest_button.disabled = pending
	_gmail_code_button.disabled = pending
	_cancel_button.visible = pending
	if not pending:
		_recovery_shown = false
		_retry_button.visible = false
		_google_native_pending = false

func _on_google_pressed() -> void:
	if _google_pending:
		return
	_set_message(_error_label, "")
	if not Supabase.configured:
		_set_message(_error_label, "Google sign-in is not connected yet — play as a guest for now.")
		return
	if not Supabase.google_enabled:
		_set_message(_error_label, "Google sign-in isn't set up yet — play as a guest for now.")
		return
	# The native chooser failed / timed out / was cancelled last
	# time — do NOT send this tap straight back into the same native
	# path. The browser path is the way in now (one-shot: the flag
	# clears, so the tap after that tries native again) — on
	# DESKTOP only. v10.1: on Android there is no browser path at
	# all (it showed a blank authorize page and never came back), so
	# the tap retries the in-app chooser instead.
	if _native_failed_once:
		_native_failed_once = false
		if not Accounts.browser_signin_allowed():
			_set_message(_info_label, "The in-app Google sign-in didn't respond last time — trying it again.")
		else:
			if not Accounts.begin_google_sign_in():
				_set_message(_error_label, "Google sign-in could not open your browser — play as a guest, or try again later.")
				return
			_set_google_pending(true)
			_set_message(_info_label, "The in-app Google sign-in didn't respond last time — signing in through your browser instead.")
			return
	# Native first — the in-app account chooser (no browser). It
	# refuses fast while the plugin or the Web client id is missing,
	# and the browser path below runs then. Mark the attempt native
	# BEFORE starting it (see AuthScreen: a plugin that answers
	# synchronously finishes inside begin, before any pending flag
	# set after it would run).
	_set_google_pending(true, true)
	if Accounts.begin_native_google_sign_in():
		if _google_pending:
			_set_message(_info_label, "Connecting to Google — pick your account, then you're in.")
		return
	_set_google_pending(false)
	# v10.1: on Android this is never a browser trip — the browser
	# path is refused there, so a false here means the in-app
	# chooser itself is unavailable; say so and point at Guest /
	# Gmail + code, never at a browser.
	if not Accounts.begin_google_sign_in():
		if Accounts.browser_signin_allowed():
			_set_message(_error_label, "Google sign-in could not open your browser — play as a guest, or try again later.")
		else:
			_set_message(_error_label, "The in-app Google sign-in isn't available right now — play as a guest, or try Gmail + code below.")
		return
	_set_google_pending(true)
	_set_message(_info_label, "Connecting to Google — pick your account in the browser, then come back here.")

## The native chooser has been waiting a while (GoogleSignIn's
## still-waiting signal, ~20 s) — say so early instead of leaving
## the player staring at "Connecting to Google…" in silence.
func _on_google_still_waiting() -> void:
	if not _google_pending:
		return
	if _google_native_pending:
		_set_message(_info_label, "Still waiting for Google — the account chooser can take a moment. If nothing appears, tap RETRY below, or CANCEL to play as a guest.")
	else:
		_set_message(_info_label, "Still waiting for Google — the browser sometimes doesn't come back to the game. Tap RETRY below, or CANCEL to play as a guest.")

func _on_google_finished(ok: bool, message: String) -> void:
	if not _google_pending:
		return # not our run (e.g. finished after a cancel) — stay silent
	var was_native := _google_native_pending
	_set_google_pending(false)
	if ok:
		_native_failed_once = false
		google_signed_in.emit()
	else:
		if was_native:
			_native_failed_once = true
		_set_message(_error_label, message)

## RETRY: cancel the dead pending return and open Google again.
func _on_google_retry_pressed() -> void:
	Accounts.cancel_pending_return()
	_set_google_pending(false)
	_set_message(_error_label, "")
	_on_google_pressed()

## CANCEL: drop a pending Google return and go back to choosing —
## the Guest button is live again, nothing is half-signed-in.
func _on_google_cancel_pressed() -> void:
	Accounts.cancel_pending_return()
	_set_google_pending(false)
	_set_message(_error_label, "")
	_set_message(_info_label, "Google sign-in cancelled — play as a guest, or try Google again.")
