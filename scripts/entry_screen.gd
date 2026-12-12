class_name EntryScreen
extends Control

## Login-choice screen (v9 entry) — the FIRST screen on a fresh
## install, before home and before any anonymous sign-in. Google
## first, Guest second, Facebook third — the ONLY login screen
## (2026-12-06, like the reference video: no codes anywhere — tap
## Google, pick the account, the name + email come into the game;
## tap Facebook, the name comes in; play saves to that account).
## Once the player has chosen (Google linked, Facebook linked, or
## Guest tapped) later launches go straight to home as before; an
## existing local identity (upgrade from v8.5) skips this screen
## entirely.
##
## Look: our own words and art — the deep-red gradient from the
## same family as the home and VS screens (k_5's login-screen
## shape: logo, benefit-led heading, three big chunky 3-D buttons
## with a main label + a smaller yellow sub-label), the golden crown
## "BMS CARROM" logo, and BMS buddhika branding throughout. The
## Google button keeps Google's own white style with the
## four-colour "G" (the same icon the auth screen draws).
##
## Google flow: NATIVE Credential Manager chooser first, browser
## PKCE fallback only on DESKTOP when native genuinely cannot run
## or just failed (one-shot _native_failed_once). v10.1: on Android
## there is NO browser path at all — Accounts refuses it there, so
## a failed native attempt retries the in-app chooser and points
## at Guest. A failure shows a visible error and the button comes
## back as the retry — never a silent hang: google_still_waiting
## (~20 s) says so early, and after 60 s the recovery row offers
## RETRY + CANCEL. While a Google sign-in is pending the Guest
## button is disabled: a late Google finish behind a guest session
## would link the Gmail silently, so the player must resolve or
## cancel Google first.
##
## Pure UI + the Google button flow: it only emits signals; Main
## wires the outcome (name-pick sheet when no name is linked yet,
## straight home when the name was restored).

signal google_signed_in
signal guest_chosen

## After this long with no Google answer, show RETRY + CANCEL.
const RECOVERY_AFTER_SEC := 60.0

var _google_button: Button
var _guest_button: Button
var _retry_button: Button
var _cancel_button: Button
var _error_label: Label
var _info_label: Label
var _google_pending := false
var _google_native_pending := false
var _facebook_button: Button
var _facebook_pending := false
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
	# slide up: offset children container only, never the full-rect root
	# (root offset left a black screen on phone, Dec 12)
	modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 1.0, 0.4)
	offset_top = 1700
	offset_bottom = 1700
	var tw2 := create_tween()
	tw2.tween_property(self, "offset_top", 0.0, 0.5)
	tw2.parallel().tween_property(self, "offset_bottom", 0.0, 0.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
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
	# v10.5 top drop (Dec 7, boss — same 30 px as match/home/shop):
	# the phone's top layer hid the top of the entry screen, which
	# started at y=24. It now starts at y=54. The root minimum below
	# is reduced by the same 30 px (vp.y-78) so the content still
	# fits without scrolling.
	scroll.offset_top = 54
	scroll.offset_bottom = -24
	add_child(scroll)
	var root := VBoxContainer.new()
	root.custom_minimum_size = Vector2(content_w, vp.y - 78.0)
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Look pass (v10.1): 16, not 18 — the top spacer below adds one
	# more separation gap to the stack, and the look test pins the
	# combined height (<= vp.y - 48). v10.4: 15, not 16 — the fourth
	# (Facebook) button joins the stack, and 1 px per gap buys the
	# room back; 2 px per gap is invisible.
	root.add_theme_constant_override("separation", 15)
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
	# Capped at 170 px tall: at full content width the logo alone
	# is ~640 px and pushes the benefits panel below the fold on a
	# 1280 px screen (seen on the first render). KEEP_ASPECT keeps
	# it undistorted at the smaller height. v10.1: 240, not 300 —
	# with the three chunky buttons the screen must fit 720x1280
	# without scrolling (the look test pins the total height).
	# v10.4: 170, not 240 — the fourth (Facebook) button joins the
	# stack, so the logo gives back the room. v10.4 login rework
	# (2026-12-06): three buttons again (Google / Guest / Facebook)
	# — the Gmail + code button is gone, no codes anywhere.
	var logo := TextureRect.new()
	logo.texture = preload("res://art/logo_carrom_loading.png")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.custom_minimum_size = Vector2(content_w, 170.0)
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
	# ---- Guest second, always offered (NEON purple, chunky, main + sub) ----
	_guest_button = _make_guest_button()
	root.add_child(_guest_button)
	# ---- Facebook third (NEON Friends blue) ----
	var facebook_button := _make_facebook_button()
	root.add_child(facebook_button)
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
	# Dec 7 (boss): thin long buttons -> the Disc Pool size, 420x96 centred.
	_retry_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_retry_button.custom_minimum_size = Vector2(420, 96)
	_retry_button.visible = false
	_retry_button.pressed.connect(_on_google_retry_pressed)
	root.add_child(_retry_button)
	_cancel_button = UiKit.dark_button("✕  CANCEL GOOGLE SIGN-IN", 22)
	# Dec 7 (boss): thin long buttons -> the Disc Pool size, 420x96 centred.
	_cancel_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_cancel_button.custom_minimum_size = Vector2(420, 96)
	_cancel_button.visible = false
	_cancel_button.pressed.connect(_on_google_cancel_pressed)
	root.add_child(_cancel_button)
	# ---- Spacer + what signing in saves (fills the bottom) ----
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(spacer)
	# v10.4: NEON panel (WINDOW_BG_DEEP + GOLD border) — the
	# benefits sit on the same navy as the rest of the screen.
	var benefits := PanelContainer.new()
	var bstyle := StyleBoxFlat.new()
	bstyle.bg_color = UiKit.WINDOW_BG_DEEP
	bstyle.border_color = UiKit.GOLD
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
	Accounts.facebook_finished.connect(_on_facebook_finished)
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

## Notice from Main (e.g. an expired session at launch): shown in
## the info line under the buttons — the entry screen is the one
## login screen, so re-sign-in notices live here now.
func show_notice(text: String) -> void:
	_set_message(_info_label, text)

## Guest button: NEON purple, chunky, main + sub (v10.4
## registration rework — Guest now leads to the nickname sheet, so
## the sub-label says so). ThreeDButton draws the sub-label in
## gold/yellow with a dark outline, so it reads on the purple face.
func _make_guest_button() -> Button:
	var b := ThreeDButton.new()
	b.text = "Play as Guest"
	# Dec 7 (boss): thin long buttons -> the Disc Pool size, 420x96 centred.
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.custom_minimum_size = Vector2(420, 96)
	b.add_theme_font_size_override("font_size", 26)
	b.set_colors(Color("#852CFF"), Color("#6420C7"), Color("#321078"), Color.WHITE)
	b.sub_text = "Choose your nickname • Play right away"
	b.pressed.connect(func() -> void: guest_chosen.emit())
	return b

## Facebook button (v10.4): a real login now, not Coming Soon.
## NEON Friends blue (#398BFF/#145EEB — the palette's blue, and the
## Facebook brand blue) so it reads as active at a glance; the old
## muted navy was the DISABLED look. Same 68 px as the Coming Soon
## button it replaces, so the 720x1280 fit stays exactly as approved.
func _make_facebook_button() -> Button:
	var b := ThreeDButton.new()
	b.text = "Continue with Facebook"
	# Dec 7 (boss): thin long buttons -> the Disc Pool size, 420x96 centred.
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.custom_minimum_size = Vector2(420, 96)
	b.add_theme_font_size_override("font_size", 22)
	b.set_colors(
		Color("#398BFF"),
		Color("#145EEB"),
		Color("#06266D"),
		Color.WHITE
	)
	b.sub_text = "Save your progress with Facebook"
	b.disabled = false
	b.pressed.connect(_on_facebook_pressed)
	_facebook_button = b
	return b

func _on_facebook_pressed() -> void:
	if _facebook_pending:
		return
	_set_message(_error_label, "")
	_set_message(_info_label, "")
	if not Supabase.configured:
		_set_message(_error_label, "Facebook sign-in is unavailable because the game server is not configured.")
		return
	if not Supabase.facebook_enabled:
		_set_message(_error_label, "Facebook sign-in is not configured yet. Please use Google for now.")
		return
	_facebook_pending = true
	_facebook_button.disabled = true
	_facebook_button.text = "Connecting to Facebook…"
	_set_message(_info_label, "Opening Facebook sign-in…")
	if not Accounts.begin_facebook_sign_in():
		# begin() emits facebook_finished on every refusal, and the
		# handler above already reset the button + showed the
		# specific reason — only fall back here if it somehow did
		# not (never observed; the generic message is the last resort).
		if _facebook_pending:
			_facebook_pending = false
			_facebook_button.disabled = false
			_facebook_button.text = "Continue with Facebook"
			_set_message(_error_label, "Could not start Facebook sign-in. Please try again.")

## Facebook finished: success takes the SAME route as a Google
## success (google_signed_in → Main's entry handler, which shows
## the name sheet when the name still needs claiming) — the signal
## name is Google's, the route is the entry-success route.
func _on_facebook_finished(ok: bool, message: String) -> void:
	if not _facebook_pending:
		return # not our run (e.g. finished after a cancel) — stay silent
	_facebook_pending = false
	_facebook_button.disabled = false
	_facebook_button.text = "Continue with Facebook"
	if ok:
		_set_message(_info_label, "Facebook sign-in successful.")
		google_signed_in.emit()
		return
	_set_message(_error_label, message if message != "" else "Facebook sign-in failed. Please try again.")

## Google-style button: white, dark text, the four-colour "G" at
## the left (drawn here — one G in the game).
## Chunky 3-D like the home tiles, with a sub-label underneath.
func _make_google_button() -> Button:
	var b := ThreeDButton.new()
	b.text = "Continue with Google"
	# Dec 7 (boss): thin long buttons -> the Disc Pool size, 420x96 centred.
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.custom_minimum_size = Vector2(420, 96)
	b.add_theme_font_size_override("font_size", 26)
	b.set_colors(Color.WHITE, Color(0.87, 0.88, 0.90), Color(0.62, 0.63, 0.66), Color(0.12, 0.12, 0.12))
	b.pill = true
	b.sub_text = "Save progress • Keep your name forever"
	# Look pass (v10.1): the pale-gold sub-label is barely readable
	# on the white face — a darker amber with the same dark outline
	# reads like the orange/green buttons' sub-labels do.
	b.sub_color = Color(0.62, 0.38, 0.02)
	b.pressed.connect(_on_google_pressed)
	var gicon := GoogleGIcon.new()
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
	# BEFORE starting it: a plugin that answers synchronously
	# finishes inside begin, before any pending flag set after it
	# would run.
	_set_google_pending(true, true)
	if Accounts.begin_native_google_sign_in():
		if _google_pending:
			_set_message(_info_label, "Connecting to Google — pick your account, then you're in.")
		return
	_set_google_pending(false)
	# v10.1: on Android this is never a browser trip — the browser
	# path is refused there, so a false here means the in-app
	# chooser itself is unavailable; say so and point at Guest,
	# never at a browser.
	if not Accounts.begin_google_sign_in():
		if Accounts.browser_signin_allowed():
			_set_message(_error_label, "Google sign-in could not open your browser — play as a guest, or try again later.")
		else:
			_set_message(_error_label, "The in-app Google sign-in isn't available right now — play as a guest, or try again.")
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

## The Google "G" in its four colours, drawn with arcs + the blue bar.
class GoogleGIcon extends Control:
	func _ready() -> void:
		custom_minimum_size = Vector2(36, 36)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.5 - 1.5
		var w := r * 0.38
		# Clockwise from the top: red (top), blue (right), green
		# (bottom-right), yellow (bottom-left).
		draw_arc(c, r, deg_to_rad(-155), deg_to_rad(-25), 32, Color(0.92, 0.26, 0.21), w, true)
		draw_arc(c, r, deg_to_rad(-25), deg_to_rad(45), 24, Color(0.26, 0.51, 0.96), w, true)
		draw_arc(c, r, deg_to_rad(45), deg_to_rad(135), 24, Color(0.20, 0.66, 0.33), w, true)
		draw_arc(c, r, deg_to_rad(135), deg_to_rad(205), 24, Color(0.98, 0.74, 0.04), w, true)
		# The blue bar from the centre to the right edge.
		draw_rect(Rect2(c.x - 1.0, c.y - w * 0.5, r + 1.0, w), Color(0.26, 0.51, 0.96))
