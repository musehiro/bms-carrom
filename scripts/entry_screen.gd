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
## Look (Dec 16, user's design 6356): built EXACTLY from his
## supplied separate elements on the palace background — crown
## logo (6357), Google button (6358), Guest button (6359),
## Facebook button (6360), benefits info panel (6361) — white
## backgrounds cut away, letters already in the elements. Title,
## sub, legal and footer are royal Cinzel 3D gold-bevel text.
## The element buttons are real Buttons (text kept for tests/a11y,
## native text invisible); pressed dims, disabled greys.
##
## Google flow: NATIVE Credential Manager chooser only (fresh
## login, Dec 17 2026 — the browser path is deleted). Facebook:
## native Facebook app login only. A failure shows a visible
## error and the button comes back as the retry — never a silent
## hang: google_still_waiting (~20 s) says so early, and after
## 60 s the recovery row offers RETRY + CANCEL. While a Google
## sign-in is pending the Guest button is disabled: a late Google
## finish behind a guest session would link the Gmail silently,
## so the player must resolve or cancel Google first.
##
## Pure UI + the login button flows: it only emits signals; Main
## wires the outcome (name-pick sheet when no name is linked yet,
## straight home when the name was restored).

signal google_signed_in
signal guest_chosen

## Dec 17 performance spec: threaded preload of the home screen's
## heavy art while the player is on this login screen, so the
## tap -> home build never stalls on synchronous texture loads.
const ThreadedPreload := preload("res://scripts/threaded_preload.gd")
const HOME_PRELOAD := [
	"res://art/home_user/bg.jpg",
	"res://art/bg_home_user.jpg",
	"res://art/royal/banner_red.png",
	"res://art/royal/title_red.png",
	"res://art/play_user/world_tour.png",
	"res://art/play_user/championship.png",
	"res://art/play_user/nearby.png",
	"res://art/play_user/search_friend.png",
	"res://art/play_user/same_level.png",
]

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
var _recovery_shown := false
## Dec 17 performance spec: one login lock for ALL buttons —
## any pending choice (Google / Facebook / Guest tapped) locks
## every login button, so a double-tap or a second button can
## never start a second flow. The loading overlay (dim +
## spinning coin + label) shows while a sign-in is pending and
## swallows taps; it lets taps through only when the 60 s
## RETRY/CANCEL recovery row is up, so recovery stays tappable.
var _guest_chosen := false
var _overlay: ColorRect
var _overlay_label: Label
var _preload = null # Dec 21: always null now (see _ready) — kept for the old refs
var _spinner_tween: Tween = null
var _scroll: ScrollContainer
var _s := 1.0 # element scale for this viewport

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
	# Palace background (his design hall) under a dark veil so the
	# gold elements and title stand out, columns at the sides.
	var bg := TextureRect.new()
	bg.texture = RoyalUi.PALACE_TEX
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	UiKit.full_rect(bg)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var veil := ColorRect.new()
	veil.color = Color(0.10, 0.01, 0.02, 0.48)
	UiKit.full_rect(veil)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(veil)
	var vp := get_viewport_rect().size
	var content_w := vp.x - 48.0
	# One scale for every element: full size on tall phones, shrinks
	# together on shorter/narrower ones so nothing is cut.
	_s = clampf(minf(vp.x / 720.0, vp.y / 1500.0), 0.45, 1.0)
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
	scroll.offset_top = 54.0 * _s + 8.0
	scroll.offset_bottom = -24
	add_child(scroll)
	RoyalUi.make_drag_scrollable(scroll) # v12.8 touch-drag scroll
	var root := VBoxContainer.new()
	root.custom_minimum_size = Vector2(content_w, vp.y - 78.0)
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Look pass (v10.1): 16, not 18 — the top spacer below adds one
	# more separation gap to the stack, and the look test pins the
	# combined height (<= vp.y - 48). v10.4: 15, not 16 — the fourth
	# (Facebook) button joins the stack, and 1 px per gap buys the
	# room back; 2 px per gap is invisible.
	root.add_theme_constant_override("separation", int(15.0 * _s) + 4)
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
	logo.texture = preload("res://art/login_dec16/logo.png")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.custom_minimum_size = Vector2(content_w, 300.0 * _s)
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(logo)
	# Benefit-led heading, exactly his design words, royal Cinzel
	# 3D gold (carved outline + shadow via RoyalUi.label).
	var title := RoyalUi.label("SIGN IN TO SAVE YOUR COINS AND LEVEL",
		maxi(20, int(42.0 * _s)), RoyalUi.GOLD_LIGHT)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(title)
	var sub := RoyalUi.label("KEEP YOUR NAME FOREVER — AND PLAY PLAYERS ALL OVER THE WORLD.",
		maxi(11, int(18.0 * _s)), RoyalUi.CREAM)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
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
	_error_label = RoyalUi.label("", 19, Color(1.0, 0.45, 0.42))
	_error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_error_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_error_label.visible = false
	root.add_child(_error_label)
	_info_label = RoyalUi.label("", 18, RoyalUi.GOLD_LIGHT)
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
	_retry_button.z_index = 10
	_retry_button.z_as_relative = false
	_retry_button.pressed.connect(_on_google_retry_pressed)
	root.add_child(_retry_button)
	_cancel_button = UiKit.dark_button("✕  CANCEL GOOGLE SIGN-IN", 22)
	# Dec 7 (boss): thin long buttons -> the Disc Pool size, 420x96 centred.
	_cancel_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_cancel_button.custom_minimum_size = Vector2(420, 96)
	_cancel_button.visible = false
	_cancel_button.z_index = 10
	_cancel_button.z_as_relative = false
	_cancel_button.pressed.connect(_on_google_cancel_pressed)
	root.add_child(_cancel_button)
	# ---- Spacer + what signing in saves (fills the bottom) ----
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(spacer)
	# His supplied benefits info panel element (6361), exact words
	# already in it: world play / saved coins+level+items / name
	# yours forever / FREE TO PLAY.
	var info := TextureRect.new()
	info.texture = preload("res://art/login_dec16/info.png")
	info.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	info.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var info_w := minf(content_w, 660.0 * _s + 40.0)
	info.custom_minimum_size = Vector2(content_w, info_w * 363.0 / 1200.0)
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(info)
	# Legal line, his design words (plain text, no links: there is
	# no in-app terms page to link to).
	var legal := RoyalUi.label("BY PLAYING, YOU AGREE TO OUR TERMS & CONDITIONS AND PRIVACY POLICY.",
		maxi(10, int(16.0 * _s)), RoyalUi.CREAM)
	legal.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	legal.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(legal)
	var foot := RoyalUi.label("BMS CARROM " + HomeScreen.APP_VERSION + " • FREE TO PLAY • BY BMS BUDDHIKA",
		maxi(10, int(16.0 * _s)), RoyalUi.GOLD_LIGHT)
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(foot)
	_build_loading_overlay()
	# Dec 21 Gmail-exit/power fix: NO home-art preload from here.
	# Home is already built behind this overlay (Main shows home
	# first, entry on top), so preloading its art again only pinned
	# ~9 more textures in RAM while the player registers — memory
	# pressure at the exact moment the Google sheet opens is what
	# got the game killed on the phone. HOME_PRELOAD stays as the
	# record of what home needs; nothing requests it from entry.
	_preload = null
	set_process(false) # _process only watches a pending Google run
	Accounts.google_finished.connect(_on_google_finished)
	Accounts.google_still_waiting.connect(_on_google_still_waiting)
	Accounts.facebook_finished.connect(_on_facebook_finished)
	_apply_google_availability()

func _process(_delta: float) -> void:
	# Runs ONLY while a Google sign-in is pending (set_process in
	# _set_google_pending) — an idle login screen costs no frames.
	if _google_pending and not _recovery_shown and Accounts.login_pending_elapsed() > RECOVERY_AFTER_SEC:
		show_recovery_ui()

## Gold arc spinner for the loading overlay (drawn, so no
## texture background can show; rotation tween only).
class _Spinner:
	extends Control
	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.42
		draw_arc(c, r, 0.0, TAU * 0.78, 48, Color(1.0, 0.84, 0.35), 9.0, true)
		draw_arc(c, r, TAU * 0.78, TAU, 16, Color(1.0, 0.84, 0.35, 0.25), 9.0, true)

## Loading overlay: dim + spinning coin + status, built once,
## hidden until a sign-in is pending. Mouse STOP while pending
## (tap lock on top of the disabled buttons); IGNORE once the
## recovery row shows so RETRY/CANCEL stay reachable.
func _build_loading_overlay() -> void:
	_overlay = ColorRect.new()
	_overlay.name = "LoginLoadingOverlay"
	_overlay.color = Color(0.05, 0.02, 0.01, 0.55)
	UiKit.full_rect(_overlay)
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	# Above the buttons (tap lock) but below RETRY/CANCEL, which
	# must stay tappable while Google is pending (z 10 below).
	_overlay.z_index = 5
	_overlay.z_as_relative = false
	_overlay.visible = false
	add_child(_overlay)
	var coin := _Spinner.new() # drawn gold arc, no texture bg
	coin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vp := get_viewport_rect().size
	var sz := 110.0 * _s
	coin.position = Vector2(vp.x * 0.5 - sz * 0.5, vp.y * 0.42 - sz * 0.5)
	coin.size = Vector2(sz, sz)
	coin.pivot_offset = Vector2(sz, sz) * 0.5
	_overlay.add_child(coin)
	var tw := coin.create_tween().set_loops()
	tw.tween_property(coin, "rotation", TAU, 1.1).from(0.0)
	# Dec 21 power fix: the spinner tween must not loop forever
	# behind a hidden overlay — _apply_login_lock plays/pauses it.
	_spinner_tween = tw
	tw.pause()
	_overlay_label = RoyalUi.label("Connecting…", maxi(16, int(26.0 * _s)), RoyalUi.GOLD_LIGHT)
	_overlay_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_overlay_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay_label.position = Vector2(24, vp.y * 0.42 + sz * 0.7)
	_overlay_label.size = Vector2(vp.x - 48, 60)
	_overlay.add_child(_overlay_label)

## The one login lock (Dec 17): any pending choice disables
## Google + Guest + Facebook together and shows the overlay;
## clearing every pending flag unlocks and hides it. Retry/
## cancel visibility stays owned by the Google flow below.
func _apply_login_lock() -> void:
	var locked := _google_pending or _facebook_pending or _guest_chosen
	_google_button.disabled = locked
	_guest_button.disabled = locked
	if _facebook_button != null:
		_facebook_button.disabled = locked
	if _spinner_tween != null and _spinner_tween.is_valid():
		if locked:
			_spinner_tween.play()
		else:
			_spinner_tween.pause()
	if _overlay != null:
		_overlay.visible = locked
		_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
		if _google_pending:
			_overlay_label.text = "Connecting to Google…"
		elif _facebook_pending:
			_overlay_label.text = "Connecting to Facebook…"
		elif _guest_chosen:
			_overlay_label.text = "Loading…"

## The 60 s watchdog fired (or the test calls it directly): show
## RETRY + CANCEL and say so. Public on purpose.
func show_recovery_ui() -> void:
	_recovery_shown = true
	_apply_login_lock() # RETRY/CANCEL sit above the overlay (z 10)
	_retry_button.visible = true
	_cancel_button.visible = true
	_set_message(_info_label, "Still waiting for Google? Tap RETRY below to pick your account again, or CANCEL to play as a guest.")

func _set_message(label: Label, text: String) -> void:
	if label == null:
		return
	label.text = text
	label.visible = text != ""

## Notice from Main (e.g. an expired session at launch): shown in
## the info line under the buttons — the entry screen is the one
## login screen, so re-sign-in notices live here now.
func show_notice(text: String) -> void:
	_set_message(_info_label, text)

## One of his supplied element buttons (6358/6359/6360) as a real
## Button: the element image is the face (letters already in it),
## native text invisible but kept for tests/a11y, pressed dims,
## disabled greys, tap pops like every royal button.
func _element_button(tex_path: String, text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	var bw := minf(get_viewport_rect().size.x - 48.0, 640.0 * _s + 30.0)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.custom_minimum_size = Vector2(bw, bw * 0.2)
	var clear := Color(0, 0, 0, 0)
	for state in ["font_color", "font_hover_color", "font_pressed_color",
			"font_disabled_color", "font_focus_color", "font_shadow_color",
			"font_outline_color"]:
		b.add_theme_color_override(state, clear)
	b.add_theme_constant_override("outline_size", 0)
	var tex: Texture2D = load(tex_path)
	var normal := StyleBoxTexture.new()
	normal.texture = tex
	var pressed := StyleBoxTexture.new()
	pressed.texture = tex
	pressed.modulate_color = Color(0.82, 0.82, 0.82)
	var disabled := StyleBoxTexture.new()
	disabled.texture = tex
	disabled.modulate_color = Color(0.5, 0.5, 0.5, 0.85)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", normal)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("disabled", disabled)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.resized.connect(func() -> void: b.pivot_offset = b.size * 0.5)
	b.button_down.connect(func() -> void:
		b.pivot_offset = b.size * 0.5
		b.create_tween().tween_property(b, "scale", Vector2(0.96, 0.96), 0.08))
	b.button_up.connect(func() -> void:
		var tw := b.create_tween()
		tw.tween_property(b, "scale", Vector2(1.03, 1.03), 0.09)
		tw.tween_property(b, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT))
	return b

## Guest button: his red element (6359) — PLAY AS GUEST / CHOOSE
## YOUR NICKNAME • PLAY RIGHT AWAY. Leads to the nickname sheet.
func _make_guest_button() -> Button:
	var b := _element_button("res://art/login_dec16/btn_guest.png", "Play as Guest")
	b.pressed.connect(_on_guest_pressed)
	return b

## Guest tapped: lock every login button at once (double-tap
## can never emit twice / stack two name sheets), show the
## loading overlay while Main builds home behind it.
func _on_guest_pressed() -> void:
	if _guest_chosen or _google_pending or _facebook_pending:
		return
	_guest_chosen = true
	_apply_login_lock()
	guest_chosen.emit()

## Facebook button: his blue element (6360) — CONTINUE WITH
## FACEBOOK / SAVE YOUR PROGRESS WITH FACEBOOK. A real login.
func _make_facebook_button() -> Button:
	var b := _element_button("res://art/login_dec16/btn_facebook.png", "Continue with Facebook")
	b.disabled = false
	b.pressed.connect(_on_facebook_pressed)
	_facebook_button = b
	return b

func _on_facebook_pressed() -> void:
	if _facebook_pending or _google_pending or _guest_chosen:
		return
	_set_message(_error_label, "")
	_set_message(_info_label, "")
	if not Supabase.configured:
		_set_message(_error_label, "Facebook sign-in is unavailable because the game server is not configured.")
		return
	if not Accounts.native_facebook_available():
		# Exact reason in the log; plain words on screen. While the
		# Meta client token is unconfigured this is the honest
		# "not configured yet" — Google/Guest stay open.
		print("[FACEBOOK] entry tap refused: %s" % Accounts.native_facebook_unavailable_reason())
		_set_message(_error_label, "Facebook sign-in is not configured yet. Please use Google for now.")
		return
	_facebook_pending = true
	_apply_login_lock()
	_facebook_button.text = "Connecting to Facebook…"
	_set_message(_info_label, "Opening Facebook sign-in…")
	if not Accounts.begin_facebook_sign_in():
		if _facebook_pending:
			_facebook_pending = false
			_apply_login_lock()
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
	_apply_login_lock()
	_facebook_button.text = "Continue with Facebook"
	if ok:
		_set_message(_error_label, "")
		_set_message(_info_label, "Facebook sign-in successful.")
		google_signed_in.emit()
		return
	# Dec 23 v14.26: failure must be VISIBLE and stay — clear the
	# stale "Connecting…" info line, never show an empty error.
	_set_message(_info_label, "")
	_set_message(_error_label, message if message.strip_edges() != "" else "Facebook sign-in failed. Please try again, or play as a guest.")

## Google button: his cream element (6358) — CONTINUE WITH GOOGLE
## / SAVE PROGRESS • KEEP YOUR NAME FOREVER, G already in it.
func _make_google_button() -> Button:
	var b := _element_button("res://art/login_dec16/btn_google.png", "Continue with Google")
	b.pressed.connect(_on_google_pressed)
	return b

## Hide the Google button when the project's Google provider is
## off (google_enabled false). Guest play stays — never a wall.
func _apply_google_availability() -> void:
	_google_button.visible = Supabase.google_enabled

func _set_google_pending(pending: bool, native: bool = false) -> void:
	_google_pending = pending
	set_process(pending) # recovery watchdog only while pending
	_google_native_pending = pending and native
	_google_button.text = "Connecting to Google…" if pending else "Continue with Google"
	# While Google is pending ALL login buttons lock (Dec 17):
	# a late Google finish behind a guest/Facebook session would
	# link the Gmail silently. The player resolves or cancels
	# Google first. _apply_login_lock also drives the overlay.
	_cancel_button.visible = pending
	if not pending:
		_recovery_shown = false
		_retry_button.visible = false
		_google_native_pending = false
	_apply_login_lock()

func _on_google_pressed() -> void:
	if _google_pending or _facebook_pending or _guest_chosen:
		return
	_set_message(_error_label, "")
	if not Supabase.configured:
		_set_message(_error_label, "Google sign-in is not connected yet — play as a guest for now.")
		return
	if not Supabase.google_enabled:
		_set_message(_error_label, "Google sign-in isn't set up yet — play as a guest for now.")
		return
	# Native only — the in-app account chooser. Mark pending BEFORE
	# starting: a plugin that answers synchronously finishes inside
	# begin, before any flag set after it would run. A refusal
	# emits google_finished, which the handler below shows.
	_set_google_pending(true, true)
	if Accounts.begin_google_sign_in():
		if _google_pending:
			_set_message(_info_label, "Connecting to Google — pick your account, then you're in.")
		return
	if _google_pending:
		_set_google_pending(false)
		_set_message(_error_label, "The in-app Google sign-in isn't available right now — play as a guest, or try again.")

## The native chooser has been waiting a while (GoogleSignIn's
## still-waiting signal, ~20 s) — say so early instead of leaving
## the player staring at "Connecting to Google…" in silence.
func _on_google_still_waiting() -> void:
	if not _google_pending:
		return
	_set_message(_info_label, "Still waiting for Google — the account chooser can take a moment. If nothing appears, tap RETRY below, or CANCEL to play as a guest.")

func _on_google_finished(ok: bool, message: String) -> void:
	if not _google_pending:
		return # not our run (e.g. finished after a cancel) — stay silent
	_set_google_pending(false)
	if ok:
		_set_message(_error_label, "")
		_set_message(_info_label, "Signed in — loading your game…")
		google_signed_in.emit()
	else:
		# Dec 23 v14.26 (user video): NEVER a silent loop. Clear the
		# stale "Connecting to Google — pick your account" line and
		# show the real reason, staying until the next tap. An
		# empty message used to hide the error label entirely.
		_set_message(_info_label, "")
		_set_message(_error_label, message if message.strip_edges() != "" else "Google sign-in failed. Please try again, or play as a guest.")

## RETRY: cancel the dead pending return and open Google again.
func _on_google_retry_pressed() -> void:
	Accounts.cancel_login_pending()
	_set_google_pending(false)
	_set_message(_error_label, "")
	_on_google_pressed()

## CANCEL: drop a pending Google return and go back to choosing —
## the Guest button is live again, nothing is half-signed-in.
func _on_google_cancel_pressed() -> void:
	Accounts.cancel_login_pending()
	_set_google_pending(false)
	_set_message(_error_label, "")
	_set_message(_info_label, "Google sign-in cancelled — play as a guest, or try Google again.")

