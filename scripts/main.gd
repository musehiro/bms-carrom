extends Control

## Main — screen manager: Home, Solo/Online match, Shop, How to Play,
## Aim-Assist, matchmaking. Also routes AdMob rewarded-ad rewards and
## handles the --shot=... screenshot mode used for verification.

## v10 launch: our brand helper + the animated intro, loaded via
## preload (no class_name — a new global class would need a godot
## --import refresh + the clobbered-file restore dance).
const BmsBrand := preload("res://scripts/bms_brand.gd")
const LaunchIntroScript := preload("res://scripts/launch_intro.gd")
const LaunchIntroVideoScript := preload("res://scripts/launch_intro_video.gd")
## Dec 17 performance spec: threaded preload (see
## threaded_preload.gd) — one scene, code-built screens, so
## the next screen's heavy art loads on loader threads while
## the splash video / login screen is up, never synchronously
## on the main thread at tap time.
const ThreadedPreload := preload("res://scripts/threaded_preload.gd")
const MatchDisplaySet := preload("res://scripts/match_display_set.gd")
## Dec 21 Gmail-exit/power fix: the native-login power governor
## (15 fps + low-processor while a Google/Facebook sheet or any
## other app UI covers the game; 60 fps cap otherwise).
const NativeLoginScript := preload("res://scripts/native_login.gd")
const LAUNCH_PRELOAD := [
	"res://art/royal/palace_bg.jpg",
	"res://art/login_dec16/logo.png",
	"res://art/login_dec16/btn_google.png",
	"res://art/login_dec16/btn_guest.png",
	"res://art/login_dec16/btn_facebook.png",
	"res://art/login_dec16/info.png",
	"res://art/home_user/bg.jpg",
	"res://art/bg_home_user.jpg",
]
## Dec 17 page lag: the heavy art of the pages one tap away
## from home, threaded-loaded while home is up so the first
## open of each page does not decode it on the tap. Shared
## frames/backgrounds only — grid thumbnails stay lazy
## (freeze-safe RAM), equipment cards now build chunked.

## Dec 31 home stuck->exit root cause: home_dec11 _ready loads
## ~28 textures SYNCHRONOUSLY, but launch preload on 4GB/1GB
## warmed only login art — first home build decoded every icon
## on the main thread in one frame (stuck, then LMK/ANR exit).
## Warm the exact home set on loader threads during intro/login
## on EVERY tier so home build is cache hits only.
const HOME_PRELOAD := [
	"res://art/home_user/bg.jpg",
	"res://art/home_user/profile_top.png",
	"res://art/home_user/coins.png",
	"res://art/home_user/gems.png",
	"res://art/home_user/shop.png",
	"res://art/home_user/equip.png",
	"res://art/home_user/friends.png",
	"res://art/home_user/leader.png",
	"res://art/home_user/wheel.png",
	"res://art/home_user/chest.png",
	"res://art/home_user/mail.png",
	"res://art/home_user/settings.png",
	"res://art/home_user/bot.png",
	"res://art/home_user/2p.png",
	"res://art/home_user/4p.png",
	"res://art/home_user/free.png",
	"res://art/home_user/home.png",
	"res://art/home_user/pass.png",
	"res://art/home_user/events.png",
	"res://art/home_user/howto.png",
	"res://art/home_user/profile.png",
	"res://art/play_user/world_tour.png",
	"res://art/play_user/nearby.png",
	"res://art/play_user/search_friend.png",
	"res://art/play_user/same_level.png",
	"res://art/play_user/championship.png",
	"res://art/royal/banner_red.png",
	"res://art/world_tour/lock_gold.png",
]
const PAGE_PRELOAD := [
	# Dec 31 all-screens audit, priority order (one load at a
	# time on 4GB/1GB, LRU-budgeted pins — threaded_preload.gd):
	# home overlays/icons first, then every page one tap away,
	# then VS/result art. Grid thumbnails (20 boards/strikers/
	# pucks, 80 avatars) stay lazy/chunked by design.
	"res://art/wheel_user/wheel.png",
	"res://art/wheel_user/spin.png",
	"res://art/wheel_user/pointer.png",
	"res://art/wheel_user/coins.png",
	"res://art/wheel_user/gem.png",
	"res://art/wheel_user/bag.png",
	"res://art/wheel_user/chest.png",
	"res://art/wheel_user/gems.png",
	"res://art/home_user/chest.png",
	"res://art/royal/vs_chest.png",
	"res://art/world_tour/banner_title.png",
	"res://art/world_tour/lock_gold.png",
	# Shop + equipment first frame
	"res://art/shop_mine/coins_big.png",
	"res://art/shop_mine/gems_big.png",
	"res://art/shop_mine/coins_small.png",
	"res://art/shop_mine/gems_small.png",
	"res://art/royal/powers/time.png",
	"res://art/strikers20c/striker01.png",
	"res://art/pucks20c/set03.png",
	# Profile first frame
	"res://art/profile_user/back_btn.png",
	"res://art/profile_user/velvet.png",
	"res://art/profile_user/window_frame.png",
	"res://art/profile_user/tab_gold.png",
	"res://art/profile_user/tab_maroon.png",
	"res://art/profile_user/card_velvet.png",
	"res://art/profile_user/avatar_frame.png",
	"res://art/profile_user/icon_coin.png",
	"res://art/profile_user/icon_gem.png",
	# Stage carousel + bot choice
	"res://art/stages_dec16/frame.png",
	"res://art/stages_dec16/coins.png",
	"res://art/stages_dec16/ticket.png",
	"res://art/home_user/bot.png",
	# BMS Pass
	"res://art/pass_user/bg.jpg",
	"res://art/pass_user/row.png",
	"res://art/pass_user/claim.png",
	"res://art/pass_user/medal.png",
	"res://art/pass_user/trophy.png",
	"res://art/pass_user/locked.png",
	"res://art/pass_user/progress.png",
	# World Tour select
	"res://art/world_tour/frame_tall.png",
	"res://art/world_tour/banner_back.png",
	"res://art/world_tour/entry_pill.png",
	"res://art/world_tour/scene_sunset.jpg",
	"res://art/world_tour/scene_harbour.jpg",
	"res://art/world_tour/scene_palm.jpg",
	"res://art/world_tour/scene_mountain.jpg",
	# Friends / leaderboard
	"res://art/home_user/leader.png",
	"res://art/home_user/friends.png",
	# VS pairing / lobby
	"res://art/vs_user/vs_emblem.png",
	"res://art/vs_user/vs_board.png",
	"res://art/royal/banner_red.png",
	# Match + result (win/lose/coin rewards)
	"res://art/royal/gameplay_bg.jpg",
	"res://art/win_user/bg.jpg",
	"res://art/lose_user/bg.jpg",
	"res://art/win_user/trophy.png",
	"res://art/win_user/watch_ad_v3.png",
	"res://art/win_user/btn_gold.png",
	"res://art/lose_user/btn_red.png",
	"res://art/winlose_dec12/coin-rewards-panel.png",
]
var _preload = null
var _preload_released_for_match := false # Dec 19 night crash-again
var _preload_released_for_login := false # Dec 21 Gmail-exit fix
var _screen_gen := 0 # Dec 22: bumped by _clear; async entry builds abort if a newer transition took over
var _ram_tier_cache := "" # Dec 22: minimal/low/full by physical RAM (board_view thresholds)

var _home: Control = null  # Dec 12 home (home_dec11.gd)
var _profile: ProfileScreen = null # v9-home: the profile overlay — null when not showing
var _equipment: Control = null # v10: the equipment screen — null when not showing
var _loading: LoadingScreen = null
var _nearby: NearbyScreen = null
var _match: MatchScreen = null
var _entry: EntryScreen = null # v9 entry: the login-choice screen — null when not showing
var _entry_pending := false # Jan 1: re-sign-in overlay waiting for Home (never mount over a stage/match screen)
var _pending_entry_notice := ""
var _launch_gate: Control = null # Jan 1: 0-100 loading gate over Home (see _show_launch_gate)
var _gate_bar: ProgressBar = null
var _gate_pct: Label = null
var _gate_button: Button = null
var _gate_shown := 0.0 # visible count 0..100 (animated, never jumps)
var _gate_elapsed := 0.0
var _gate_settled := false # identity done (or 20 s backstop) -> count may reach 100
var _gate_pending_entry := false # at button tap, show login overlay on top
var _gate_pending_notice := ""
var _gate_tail_done := false
var _name_sheet_entry_flow := false # the open name sheet belongs to the entry flow (cancel goes home, not back to the entry screen)
var _name_sheet: NameSheet = null # v8.2: the choose-your-name sheet — null when not showing
var _pending_online_then: Callable = Callable() # v8.2: the online action waiting for a name (called once the name is claimed)
var _link_sheet: Control = null # v8.2: the "SAVE YOUR PROGRESS" link sheet — null when not showing
var _link_sheet_state: Dictionary = {} # v8.2: its live refs (error label, google button, state) while open
var _searching: Control = null
var _search_table := 0 # matchmaking band for the current search (Stakes.band_for_stake)
var _search_stake := 0 # chosen stake for the current search
var _search_players := 2 # 2 or 4 — how many players this search is for
## v10 Disc Pool: the game mode of the current search ("classic" |
## "discpool"). The queue itself still pairs on "2p"/"4p" only (the
## live DB CHECKs the queue mode to those two values) — this flag is
## the LOCAL intent, carried into the VS screen + the match, so two
## Disc Pool searches that find each other both play Disc Pool.
var _search_game_mode := "classic"
var _search_elapsed := 0.0
var _searching_active := false
var _search_widened := false
var _search_strict := false # SAME-2-PLAYER search: same level only (p_strict)
var _search_mode := "" # "internet" | "host" | "join" | "invite" — which search is running
## Round 4 search-popup watchdog: a visible search popup with no
## active search (or a timer that stopped advancing) is ALWAYS an
## orphan from a stacked popup — it must never sit frozen on screen.
var _search_watchdog_accum := 0.0
var _home_pause_accum := 0.0
var _search_watchdog_last_elapsed := -1.0
var _search_watchdog_still := 0.0
var _lobby: OnlineLobby = null # v11: the post-match lobby (waiting/ready) — null when no lobby is open
var _lobby_active := false
## VS pairing screen (2026-11-28): the random-match flow — full-screen
## VS screen + coin-drop, replacing the FINDING OPPONENT popup. Only
## for random searches; invite/friend matches keep the lobby below.
var _vs: VsPairingScreen = null
var _vs_active := false
var _vs_pot := 0 # pooled pot from the match_found payload (both/all stakes)
var _winlose_flow = null # Dec 15 Win/Lose flow (bonus ad credit)
## Match id the player cancelled out of on the VS screen (2026-12-01):
## a `matched` that arrives LATE for exactly this match (mesh connected
## after the cancel) is ignored — the cancel wins, no board, no lobby.
## Scoped to the id on purpose: a plain bool would also swallow a
## LATER, legitimate match (a new search, an invite discovery). Cleared
## by every new match entry (_start_matchmaking, _show_vs_search,
## _join_invite_room, _show_home, invite send). "" = no cancel pending.
var _vs_cancelled_match_id := ""
var _lobby_data := {} # the server `matched` payload the lobby was opened from
var _lobby_elapsed := 0.0
var _lobby_panel: Control = null
var _lobby_status: Label = null
var _lobby_countdown: Label = null
var _lobby_ready_button: Button = null
var _lobby_row_labels := {} # seat -> Label (refreshed on every ready/leave)
var _invite_group_id := "" # the Supabase invite group being joined
var _invite_is_inviter := false # I sent this invite (seat 0)
var _online_lobby: OnlinePlayerLobby = null # §11 lobby screen (player list) — null when closed
var _online_lobby_stake := 0 # stake chosen before the lobby opened; invites from it use this stake
var _invite_banner: Control = null # §11 instant invite banner (top) — null when hidden
var _invite_banner_invite := {} # the invite the banner is showing
var _last_tour_stake := 0 # the stake of the last World Tour match (rematch reuses it)
# v10-tourpass: the stage of the last World Tour match (rematch
# reuses it and re-searches real players first, Dec 18).
var _last_tour_stage := ""
var _tour_stage_screen: TourStageSelectScreen = null
var _bms_pass_screen: BmsPassScreen = null
var _coin_loop_return := "" # v11 coin loop: "online" while a broke-panel
# ad is in flight — when it pays and the balance covers MIN_STAKE, the
# player is offered the return to matchmaking. "" otherwise.
# v9 rewards: the Coin Rewards popup (open while a win's bonus ad is
# in flight) and the victory-chest popup (open after a win). Null
# otherwise; _clear() frees them with the other children, so these
# refs are nulled in their closed handlers.
var _coin_rewards: CoinRewardsPopup = null
var _chest_popup: Chests = null
# v10-lucky: the Lucky Shot wheel popup and the "Not enough Coins?"
# offer popup. Null otherwise; freed by their closed handlers (the
# offer popup is also freed by its ad/daily handlers, which null it
# themselves — same pattern as _coin_rewards above).
var _lucky_shot: LuckyShot = null
var _not_enough: NotEnoughCoinsPopup = null
var _chest_just_awarded := false # this win put a chest in a slot
var _search_bot_button: Button = null
## Dec 18 (user, supersedes the Dec 16 5 s fast setting): EVERY
## random matchmaking mode/page searches for a REAL player first
## for a full 10 seconds — Classic, Same Level, Disc Pool, stage
## tables, 4-player doubles, World Tour stages, and rematches of
## any of them. No instant match anywhere. Only then does a
## disguised bot fill the empty seat(s), name only, never BOT.
## Direct Bot / Freestyle / practice is unchanged (instant, BOT).
## Named-person flows (friend invite, nearby Wi-Fi) are not random
## matchmaking: they wait for that person, no bot substituted.
const MATCHMAKING_REAL_SEARCH_S := 10.0
var _bot_fallback_started := false # Dec 15 v126 matchmaking bot fallback
## Dec 21 search recovery: a found-but-never-connected match
## (ghost / ICE fail / bye / channel rejected / watchdog) used
## to close VS and go home with no bot ever. Now: elapsed >= 10 s
## (or 2 real requeue attempts used) -> bot on the same VS;
## elapsed < 10 s -> VS back to searching + Net requeue with the
## elapsed preserved. User cancel/back still goes home, no bot.
const VS_RECOVERY_MAX_REAL_ATTEMPTS := 2
var _vs_found_connecting := false
var _vs_found_match_id := ""
var _vs_user_cancelled := false
var _vs_recovery_attempts := 0
var _bot_start_override := Callable() # test seam only
var _claimed_bot_index := -1 # Dec 15: first claimed bot identity (unique)
var _claimed_bot_indices: Array = [] # Dec 18: all claimed seats (4p = 3)
var _bot_claim_retry_elapsed := 0.0 # next claim retry while all 40 busy
var _search_tour_stage := "" # World Tour stage of the current search ("" = not tour)
var _search_generation := 0 # bumped per VS search; stale bot claims die
var _search_status: Label = null
var _lan_hosts_box: VBoxContainer = null # join popup: found-host buttons
var _lan_found_buttons: Dictionary = {} # ip -> Button (no duplicates)
var _toast_label: Label = null
var _shot_mode := ""
var _shot_out := ""
## v10.1 startup watchdog: tap icon -> home must never strand or
## die before a screen is up. _ready stamps the launch start; if
## 20 s pass with NO screen showing (no home, no entry —
## the player is stuck between intro / loading / a hung sign-in
## await), _process forces home (local-only — the online gate
## retries the sign-in on the first online tap). The flag stops the
## suspended launch tail from rebuilding over the forced home.
var _launch_started_msec := 0
var _launch_watchdog_fired := false
const LAUNCH_WATCHDOG_MS := 20000

var _core_init_done := false
# Dec 23 v14.25: in-flight timer guards (NOT once-per-session):
# every home show re-checks the ad/art warm-up, so a no-fill
# failure retries on the next home instead of never. The guard
# only stops duplicate timers stacking while one is pending.
var _ads_preload_timer_pending := false
var _page_preload_timer_pending := false

## Dec 21 (user, v14.11 phone): tapping the app felt stuck/hitchy
## BEFORE the splash video. Everything non-visible now waits
## until the splash is on screen / home is visible: the first
## thing _ready does is put the splash poster+video up; core
## wiring, threaded art preload, sfx prewarm and ads preload all
## run after. Only what is shown runs first.
func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--shot="):
			_shot_mode = a.trim_prefix("--shot=")
		elif a.begins_with("--shot-out="):
			_shot_out = a.trim_prefix("--shot-out=")
	if _shot_mode != "":
		_init_core()
		_run_shot_mode()
		return
	_launch_started_msec = Time.get_ticks_msec()
	# Threaded art loads start a couple of frames after the
	# splash is up (loader threads, never the main thread).
	_start_launch_preload.call_deferred()
	RemoteFlags.changed_callback = _on_remote_flags_changed
	RemoteFlags.fetch(self) # cached first, then live server flags
	await _show_intro()
	_init_core()
	_log_launch("intro done")
	# v10.1: the watchdog may have forced home while the intro was
	# playing (a stuck intro) — the launch tail must not clear it.
	if _launch_watchdog_fired:
		return
	# v9 entry: the loading screen runs on EVERY launch (fresh
	# install included) — crown logo, live mini board, real 0–100
	# gold bar — with sign-in as a step, then home. On a FRESH
	# install (no saved session, no established identity) the
	# login-choice screen comes first — Google or Guest — and the
	# launch continues from the player's choice. The bar moves at
	# real step boundaries, from 0 to a full 100 (held briefly)
	# before home — never a half bar.
	# Boss Dec 16: splash video -> DIRECTLY home. No loading
	# logo screen. Sign-in restore / anonymous guest runs in
	# the background while home is already up; a fresh install
	# still gets the entry choice as an overlay ON home, and
	# an expired session gets the re-sign-in overlay on home.
	# Dec 31 login-window fix: _show_home() now waits a frame
	# when replacing a screen (all-screens audit). It MUST finish
	# before the entry overlay is added — un-awaited, home built
	# itself a frame later ON TOP of the Gmail login window, so
	# the player entered with no login at all.
	await _show_home()
	# Dec 31 (user): NO update popup before login — the check runs
	# only after sign-in/entry completes (_check_update_after_login),
	# and only when a genuinely newer build is published.
	if Save.session_refresh_token == "" and EntryScreen.needs_entry_screen():
		_log_launch("fresh: home first, loading gate, then entry overlay")
		_show_launch_gate()
		_gate_settle_entry("")
		return
	_launch_background()

func _start_launch_preload() -> void:
	if _preload == null:
		_preload = ThreadedPreload.new()
		# Dec31 all-screens audit: one decode at a time +
		# LRU pin budget on 4GB/1GB (threaded_preload.gd).
		match _ram_tier():
			"minimal": _preload.set_limits(1, 12, 200)
			"low": _preload.set_limits(1, 20, 175)
			_: _preload.set_limits(1, 32, 125)
		# Dec31 home stuck->exit: home art FIRST on every tier
		# (threaded, during intro/login), then login art. Home
		# build must never decode its icons synchronously.
		var launch_warm: Array = HOME_PRELOAD.duplicate()
		launch_warm.append_array(LAUNCH_PRELOAD)
		_preload.request(launch_warm)

## Core wiring (styling, signal connects) — runs AFTER the
## splash video, before home is built. Once only.
func _init_core() -> void:
	if _core_init_done:
		return
	_core_init_done = true
	_start_launch_preload()
	# Dec 17 page/button lag: attach the bundled symbol fallback
	# to Cinzel before ANY screen shapes a ◉/●/▶ label (see
	# royal_ui.gd — OS fallback shaping froze page opens).
	RoyalUi.ensure_symbol_fallback()
	# Dec 16 (user): royal Cinzel 3D gold-bevel text on EVERY page -
	# every Label/Button/LineEdit that enters the tree gets the
	# carved outline + shadow treatment, no plain text anywhere.
	get_tree().node_added.connect(RoyalUi.style_text_node)
	# Dec 16 polish: smooth press pop on every button that does
	# not already have its own (freeze-safe, see polish_fx.gd).
	PolishFx.install(self)
	RoyalUi.apply_cinzel(self)
	Sfx.set_enabled(Save.sound_on)
	Ads.rewarded_earned.connect(_on_rewarded_earned)
	Ads.rewarded_failed.connect(_on_rewarded_failed)
	Net.matched.connect(_on_matched)
	Net.match_found.connect(_on_match_found) # VS pairing screen (random matches only)
	Net.mode_mismatch.connect(_on_mode_mismatch) # v10 Disc Pool mode guard — see _on_mode_mismatch
	Net.lobby_ready_received.connect(_on_lobby_ready_received) # v11 lobby
	Net.opponent_left.connect(_on_lobby_opponent_left) # v11 lobby only — guarded on _lobby_active; mid-match drops stay with MatchScreen
	Net.queue_failed.connect(_on_queue_failed)
	Net.match_notice.connect(_toast) # non-fatal matchmaking notices (validation) — toast only, search keeps polling
	Net.connection_lost.connect(_on_connection_lost) # L4
	# F13 Phase 2 (v11): the server's authoritative payout, forwarded
	# to the match screen (ignored when no match is running).
	Net.settlement_received.connect(_on_settlement)
	# v8.4: the authority's result decision, forwarded to the match
	# screen (ignored when no match is running; MatchScreen also
	# connects directly, and its per-sender seq dedupe makes the
	# double delivery harmless).
	Net.auth_result_received.connect(_on_auth_result)
	Net.connected_to_server.connect(_on_net_connected)
	Net.lan_host_found.connect(_on_lan_host_found)
	Net.lan_discovery_failed.connect(_on_lan_discovery_failed)
	Friends.invite_received.connect(_on_invite_received)
	Friends.group_ready.connect(_on_group_ready)
	Friends.group_failed.connect(_on_group_failed)
	# v8.2: the Google link (home SAVE banner) completes here — the
	# link sheet (when open) owns the visible state; a link that
	# completes with no sheet open (e.g. resumed after a cold start)
	# still gets a toast, never silence.
	Accounts.google_link_finished.connect(_on_google_link_finished)
	# v10.4: the Facebook link completes the same way.
	Accounts.facebook_link_finished.connect(_on_facebook_link_finished)

## v10.3: append one launch milestone line to
## user://startup-log.txt and flush it at once, so the log survives
## even if the app exits right after. Never throws: a logging
## failure is swallowed, launch always continues.
func _log_launch(step: String) -> void:
	var f := FileAccess.open("user://startup-log.txt", FileAccess.READ_WRITE)
	if f == null:
		return
	f.seek_end()
	f.store_string("%s %s\n" % [Time.get_datetime_string_from_system(false, true), step])
	f.flush()
	f.close()

## The launch tail after identity is settled (session restored, or
## the entry choice made, or no gate at all): anonymous sign-in when
## there is still no session (the guest identity for this install),
## then the loading bar to 100 and home.
## Dec 16: sign-in work behind the already-showing home.
## Fire-and-forget from _ready; never blocks or replaces home
## except the expired-session re-sign-in overlay.
var _update_checked := false
func _check_update_after_login() -> void:
	if not is_inside_tree():
		return
	if _update_checked:
		return
	_update_checked = true
	preload("res://scripts/update_check.gd").new().check(self)

## Jan 1 evening (user spec, exact): after the intro video the
## home page loads BEHIND a loading window — a bar counting
## 0 to 100, every tap blocked until 100. At 100 a highlighted
## button appears and ONLY tapping it removes the window; it
## never auto-removes. Built from his supplied elements: gold
## bar (same style as LoadingScreen) + his gold price button
## (RoyalUi GREEN = price_gold.png) with Cinzel text.
## The count is tied to real launch work: it climbs to 90 while
## identity (restore / anonymous) is still settling, creeps
## toward 99 on a slow network, and only reaches 100 once
## identity has settled — success, expired (login then shows
## ON TOP after the tap), or failure. A 20 s backstop settles
## it no matter what, so the player is never trapped below 100.
## Minimum visible count ~2.5 s: never a jump straight to 100.
const GATE_MIN_COUNT_S := 2.5
const GATE_BACKSTOP_S := 20.0

func _show_launch_gate() -> void:
	if _launch_gate != null and is_instance_valid(_launch_gate):
		return
	_gate_shown = 0.0
	_gate_elapsed = 0.0
	_gate_settled = false
	_gate_pending_entry = false
	_gate_pending_notice = ""
	_gate_tail_done = false
	var gate := ColorRect.new()
	gate.name = "LaunchLoadingGate"
	gate.color = Color(0.05, 0.01, 0.02, 0.62) # home visible behind
	gate.set_anchors_preset(Control.PRESET_FULL_RECT)
	gate.mouse_filter = Control.MOUSE_FILTER_STOP # blocks every tap
	gate.z_index = 90
	var box := VBoxContainer.new()
	box.name = "GateBox"
	box.add_theme_constant_override("separation", 16)
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.position = Vector2(-260, -150)
	box.size = Vector2(520, 300)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gate.add_child(box)
	var title := RoyalUi.label("LOADING", 40, RoyalUi.GOLD_LIGHT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	_gate_bar = ProgressBar.new()
	_gate_bar.name = "GateBar"
	_gate_bar.min_value = 0
	_gate_bar.max_value = 100
	_gate_bar.value = 0
	_gate_bar.show_percentage = false
	_gate_bar.custom_minimum_size = Vector2(520, 34)
	_gate_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bar_bg := StyleBoxFlat.new()
	bar_bg.bg_color = Color(0.10, 0.05, 0.03, 0.95)
	bar_bg.set_corner_radius_all(17)
	bar_bg.border_color = UiKit.GOLD
	bar_bg.set_border_width_all(2)
	var bar_fill := StyleBoxFlat.new()
	bar_fill.bg_color = UiKit.GOLD_LIGHT
	bar_fill.set_corner_radius_all(15)
	_gate_bar.add_theme_stylebox_override("background", bar_bg)
	_gate_bar.add_theme_stylebox_override("fill", bar_fill)
	box.add_child(_gate_bar)
	_gate_pct = RoyalUi.label("0%", 36, RoyalUi.CREAM)
	_gate_pct.name = "GatePct"
	_gate_pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_gate_pct)
	# His gold button, highlighted (pulsing) once shown at 100.
	# Space reserved from the start so nothing jumps.
	_gate_button = RoyalUi.button("\u25b6  PLAY", 38, RoyalUi.GREEN)
	_gate_button.name = "GatePlayButton"
	_gate_button.custom_minimum_size = Vector2(340, 92)
	_gate_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_gate_button.visible = false
	_gate_button.pressed.connect(_dismiss_launch_gate)
	box.add_child(_gate_button)
	add_child(gate)
	move_child(gate, get_child_count() - 1)
	_launch_gate = gate
	_log_launch("launch gate shown")
	if is_inside_tree():
		get_tree().create_timer(GATE_BACKSTOP_S).timeout.connect(_gate_backstop)

## 20 s with identity still unsettled (dead network / hung
## restore): settle anyway — count reaches 100, button appears,
## player taps through to local play. Never trapped.
func _gate_backstop() -> void:
	if _launch_gate != null and is_instance_valid(_launch_gate) and not _gate_settled:
		_log_launch("launch gate backstop settle")
		_gate_settled = true

## Advance the visible count. Called from _process.
func _update_launch_gate(delta: float) -> void:
	if _launch_gate == null or not is_instance_valid(_launch_gate):
		return
	_gate_elapsed += delta
	var target := 100.0 if _gate_settled else minf(99.0, 90.0 + _gate_elapsed * 0.45)
	if _gate_shown < target:
		_gate_shown = minf(target, _gate_shown + delta * 100.0 / GATE_MIN_COUNT_S)
		if _gate_bar != null:
			_gate_bar.value = _gate_shown
		if _gate_pct != null:
			_gate_pct.text = "%d%%" % int(_gate_shown)
	if _gate_shown >= 100.0 and _gate_button != null and not _gate_button.visible:
		_gate_button.visible = true
		_log_launch("launch gate 100, button shown")
		if _gate_button.is_inside_tree():
			var tw := _gate_button.create_tween().set_loops()
			tw.tween_property(_gate_button, "scale", Vector2(1.07, 1.07), 0.45)
			tw.tween_property(_gate_button, "scale", Vector2.ONE, 0.45)

## Identity settled, home is the destination. If the gate is
## already gone (backstop + tap beat the network), run the
## launch tail now; otherwise the button tap runs it.
func _gate_settle_home() -> void:
	_gate_settled = true
	if _launch_gate == null or not is_instance_valid(_launch_gate):
		_launch_tail()

## Identity settled, re-sign-in needed: login overlay shows
## only AFTER the button tap, mounted on top of Home (never
## behind a stage card — _show_entry_with_notice defers if a
## non-home screen is somehow up).
func _gate_settle_entry(notice: String) -> void:
	_gate_settled = true
	if _launch_gate != null and is_instance_valid(_launch_gate):
		_gate_pending_entry = true
		_gate_pending_notice = notice
	else:
		_show_entry_with_notice(notice)

## The ONLY way the window leaves: the player taps the button
## at 100. No timer ever removes it.
func _dismiss_launch_gate() -> void:
	if _gate_shown < 100.0:
		return
	_close_launch_gate()
	_log_launch("launch gate dismissed by tap")
	if _gate_pending_entry:
		_gate_pending_entry = false
		var notice := _gate_pending_notice
		_gate_pending_notice = ""
		_show_entry_with_notice(notice)
	elif _gate_settled:
		_launch_tail()
	# else: backstop tap before identity settled — the settle
	# call runs the tail / entry when the network answers.

func _launch_tail() -> void:
	if _gate_tail_done:
		return
	_gate_tail_done = true
	Friends.start_listening()
	_check_update_after_login()
	_log_launch("background sign-in done")
	_log_memory("after login") # Dec 22 v14.24 Gemini checkpoint

func _close_launch_gate() -> void:
	if _launch_gate != null and is_instance_valid(_launch_gate):
		# Remove NOW, not next frame: a queued-free gate still in
		# the child list reads as a non-home screen and would
		# defer the login overlay that must mount on top.
		if _launch_gate.get_parent() == self:
			remove_child(_launch_gate)
		_launch_gate.queue_free()
	_launch_gate = null
	_gate_bar = null
	_gate_pct = null
	_gate_button = null

func _launch_background() -> void:
	_show_launch_gate()
	if Save.session_refresh_token != "":
		await Accounts.restore_session()
		if Accounts.session_needs_sign_in():
			_gate_settle_entry("Your sign-in expired — sign in again to restore your coins and level.")
			return
	elif not Accounts.has_identity():
		var anon := await Accounts.ensure_anonymous_session()
		if not bool(anon.get("ok", false)):
			push_warning("Anonymous sign-in failed at startup (%s) — continuing local-only." % String(anon.get("error", "?")))
	_gate_settle_home()

func _continue_launch() -> void:
	if not Accounts.has_identity():
		# No session: sign in ANONYMOUSLY — the guest identity
		# for this install (Supabase anonymous sign-in). A failure is
		# NOT fatal: the player still reaches home and plays locally
		# (bot games need no identity at all); the next online tap
		# retries the sign-in and says so plainly when offline.
		# v10.3: guard — the home-first path (and the v10.1 entry
		# fallback) can reach here with no loading screen at all;
		# never touch a null _loading.
		if is_instance_valid(_loading):
			_loading.set_status("Signing you in…")
		var anon := await Accounts.ensure_anonymous_session()
		# v10.1: the launch watchdog may have forced home while this
		# await was out (slow network) — the loading screen is gone
		# and home is already up, so stop here instead of touching
		# a freed _loading or rebuilding home over home.
		if _launch_watchdog_fired:
			return
		if _loading == null or not is_instance_valid(_loading):
			# Dec 16 home-first: no loading screen — finish here.
			Friends.start_listening()
			if _home == null or not is_instance_valid(_home):
				_show_home()
			return
		if not bool(anon.get("ok", false)):
			push_warning("Anonymous sign-in failed at startup (%s) — continuing local-only." % String(anon.get("error", "?")))
	if _loading == null or not is_instance_valid(_loading):
		Friends.start_listening()
		if _home == null or not is_instance_valid(_home):
			_show_home()
		return
	_loading.set_progress(0.6)
	_loading.set_status("Loading your tables…")
	Friends.start_listening()
	_loading.set_progress(0.9)
	# Finish the bar: target 1.0, then WAIT until it has visibly
	# filled (the 1.5 s minimum pace) + a short hold, so the
	# player actually SEES 0 -> 100 before home — never a jump
	# straight to a full bar.
	_loading.set_progress(1.0)
	_loading.set_status("Ready!")
	if is_instance_valid(_loading):
		await _loading.await_full()
	# v10.1: same watchdog guard as above — home may already be up.
	if _launch_watchdog_fired or _loading == null or not is_instance_valid(_loading):
		return
	await get_tree().create_timer(0.15).timeout
	_show_home()

## Dec 20 (user: only what is shown runs): free the pinned
## page-art preload cache BEFORE the match is constructed, so the
## board/HUD build does not peak on top of shop/pass/tour/profile
## textures. Called at every MatchScreen creation site; the
## _process check above stays as a fallback. Only the match's own
## backdrop/board/striker stay warm; home re-requests the rest on
## its next show, as it already did.
## Dec 23 v14.25: the next-match art set — gameplay backdrop +
## equipped board/striker (same path rules everywhere). Warmed
## while the menu is idle so solo/bot/online entry never decodes
## synchronously on the tap; also the keep-list at match entry.
func _next_match_preload_paths() -> Array:
	var paths: Array = ["res://art/royal/gameplay_bg.jpg"]
	if Save.equipped_board.begins_with("board") and Save.equipped_board.length() == 7:
		paths.append("res://art/boards20h/%s.jpg" % Save.equipped_board)
	if Save.equipped_striker.begins_with("striker") and Save.equipped_striker.length() == 9:
		paths.append("res://art/strikers20c/%s.png" % Save.equipped_striker)
	return paths

func _release_preload_for_match() -> void:
	# Dec 23: match-active ad gate on EVERY entry path (all
	# MatchScreen creation sites + _process fallback call here;
	# Ads.on_match_started is idempotent). Minimal phones also
	# free the cached interstitial here (see ads.gd).
	Ads.set_preload_policy(_ram_tier() != "full")
	Ads.on_match_started()
	if _preload_released_for_match:
		return
	_preload_released_for_match = true
	if _preload == null:
		return
	_preload.release_except(_next_match_preload_paths())
	Engine.max_fps = 30 if _ram_tier() != "full" else 60 # Dec31: 4GB/1GB match 30fps, less heat/RAM pressure
	_log_memory("match entry")

## Dec 22 crash/RAM audit: physical-RAM tier, same thresholds
## as board_view.quality_tier_for_ram (minimal <= 2.6 GB — a
## 1 GB phone lands here; low <= 3.6 GB; 0 = unknown/desktop).
func _ram_tier() -> String:
	# Dec 22 v14.24: Quality autoload is the one tier authority
	# (decided at boot, before any screen builds).
	if _ram_tier_cache != "":
		return _ram_tier_cache
	_ram_tier_cache = QualityManager.tier
	return _ram_tier_cache

## Dec 22: one memory line into startup-log.txt at home / entry /
## match, so if the phone ever kills the game again the log
## shows the footprint it died at instead of leaving us guessing.
func _log_memory(tag: String) -> void:
	var info := OS.get_memory_info()
	_log_launch("mem %s tier=%s physical=%dMB free=%dMB tex=%dMB objects=%d" % [
		tag, _ram_tier(),
		int(info.get("physical", 0)) / 1048576,
		int(info.get("free", 0)) / 1048576,
		int(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)) / 1048576,
		int(Performance.get_monitor(Performance.OBJECT_COUNT))])

## Server flags apply LIVE, not only at next launch: turning a
## flag off cancels queued page art, drops cached ads and stops
## home FX already on screen.
func _on_remote_flags_changed() -> void:
	if not RemoteFlags.page_preload and _preload != null:
		_preload.release_except(HOME_PRELOAD)
	if not RemoteFlags.ads_preload:
		Ads.drop_preloads()
	if not RemoteFlags.home_fx and _home != null \
			and is_instance_valid(_home) \
			and _home.has_method("set_home_fx_enabled"):
		_home.call("set_home_fx_enabled", false)
	_log_launch("remote flags ads=%s page=%s fx=%s" % [
		RemoteFlags.ads_preload, RemoteFlags.page_preload,
		RemoteFlags.home_fx])

## Dec 20: pause home's whole subtree (its _process, looping
## tweens, sparkle particles) while a visible full-screen overlay
## covers it; resume the moment the overlay is gone. The veil and
## toast never count. The searching popup is a child OF home, so
## it never triggers this (pausing home would pause the popup).
func _update_home_pause() -> void:
	if _home == null or not is_instance_valid(_home):
		return
	var covered := false
	var vp := get_viewport_rect().size
	var home_idx := _home.get_index()
	for i in range(home_idx + 1, get_child_count()):
		var c := get_child(i)
		if c == _veil or c == _toast_label:
			continue
		if c is Control and (c as Control).visible:
			var r := (c as Control).get_global_rect()
			if r.size.x * r.size.y >= vp.x * vp.y * 0.4:
				covered = true
				break
	var want := Node.PROCESS_MODE_DISABLED if covered else Node.PROCESS_MODE_INHERIT
	if _home.process_mode != want:
		_home.process_mode = want

func _process(delta: float) -> void:
	_update_launch_gate(delta)
	if _preload != null and not _preload.is_done():
		_preload.poll()
	# Dec 19 night crash-again (board shown, app closes): entering
	# a match releases the pinned page-art cache (shop/pass/tour/
	# profile textures) so the board + HUD get the RAM instead.
	# Only the match's own backdrop/board/striker stay warm; home
	# re-requests the rest on its next show, as it already did.
	if _match != null and not _preload_released_for_match:
		_release_preload_for_match()
	elif _match == null:
		_preload_released_for_match = false
	# Dec 20 (user: only what is shown runs): home's bob/glow/
	# sparkles/particles stop while a full-screen overlay (entry,
	# link sheet, chests, lucky shot, coin rewards...) sits on top
	# of it, and resume when the overlay closes. Checked 4x/s.
	_home_pause_accum += delta
	if _home_pause_accum >= 0.25:
		_home_pause_accum = 0.0
		_update_home_pause()
		# Dec 21 Gmail-exit fix: while a native login sheet is up,
		# drop every pinned preload texture (page art etc.) so the
		# phone has the RAM for Google's sheet — the v14.13 exit
		# was the phone killing the game at that moment. When the
		# login ends and home is showing with no entry overlay,
		# warm the page art again as before.
		if Accounts.is_login_pending():
			if not _preload_released_for_login:
				_preload_released_for_login = true
				Ads.drop_preloads() # Dec31: cached ads freed before Google sheet peak
				if _preload != null:
					_preload.release_except([])
		elif _preload_released_for_login:
			_preload_released_for_login = false
			# Jan 1 ROOT CAUSE: this used to request next-match +
			# ALL page art IMMEDIATELY when the Gmail sheet closed,
			# on every tier, in the same seconds home icons started
			# moving — decode/upload work stacked on the reveal and
			# the phone froze then exited. Re-warm only through the
			# delayed idle scheduler (tier slice + server flag).
			if _preload != null and _entry == null and _match == null \
					and _home != null and is_instance_valid(_home):
				_schedule_page_preload(_home)
	# v10.1 startup watchdog (see _launch_started_msec): 20 s with
	# NO screen up means the launch is stuck — force home now. A
	# showing entry screen is a VALID screen (the player is
	# choosing), so it never fires there; home local-only is always
	# better than a dead loading screen.
	if _launch_started_msec > 0 and not _launch_watchdog_fired \
			and _home == null and _entry == null \
			and Time.get_ticks_msec() - _launch_started_msec > LAUNCH_WATCHDOG_MS:
		_launch_watchdog_fired = true
		push_warning("[LAUNCH] watchdog fired: no screen after %d ms — forcing home (local-only)" % LAUNCH_WATCHDOG_MS)
		_show_home()
		return
	# Round 4 watchdog (runs FIRST, even while a lobby is open):
	# a search popup visible with no active search is an orphan —
	# close it before the player ever has to tap a dead CANCEL.
	_search_watchdog_accum += delta
	if _search_watchdog_accum >= 0.5:
		_search_watchdog_accum = 0.0
		_watchdog_search_popups()
	if _lobby_active:
		# v11 lobby countdown: the match auto-starts after
		# LOBBY_AUTO_START_SECONDS even if someone never taps READY,
		# so a lobby can never stall forever.
		_lobby_elapsed += delta
		if _lobby != null:
			if _lobby_countdown:
				if _lobby.state == OnlineLobby.STATE_WAITING:
					var remain := int(OnlineLobby.LOBBY_AUTO_START_SECONDS - _lobby_elapsed)
					_lobby_countdown.text = "Match starts automatically in %ds — tap READY when you are set." % maxi(0, remain)
				else:
					_lobby_countdown.text = "Starting the match…"
			if _lobby_status:
				_lobby_status.text = _lobby.status_text()
		if _lobby_elapsed >= OnlineLobby.LOBBY_AUTO_START_SECONDS:
			_toast("Starting the match — not everyone tapped READY.")
			_start_match_from_lobby()
		return
	if _searching_active:
		_search_elapsed += delta
		if _search_mode == "host":
			# Hosting: no level widening, no BOT fallback — just wait.
			if _search_status:
				_search_status.text = "Hosting on Wi-Fi… %ds\nWaiting for a nearby player…" % int(_search_elapsed)
			return
		if _search_mode == "join":
			# Discovering: no BOT fallback yet — it applies once a host
			# is chosen and _start_matchmaking takes over (mode internet).
			if _search_status:
				_search_status.text = "Listening for nearby hosts… %ds\nMake sure the other phone taps NEARBY → HOST." % int(_search_elapsed)
			return
		if _search_mode == "invite":
			# Invite room: waiting for the other player(s) to join the
			# game server. No BOT fallback — this is a match with a
			# named friend, not random matchmaking.
			# L4: the server drops an invite room after 180 s
			# (INVITE_ROOM_TIMEOUT), so the popup must time out at
			# the same point instead of spinning forever.
			if _search_elapsed >= 180.0:
				# Stop Net's invite polling too: the popup closing
				# alone used to leave it running, and a match found
				# afterwards was dropped (or its own 180 s timeout
				# fired queue_failed over a dead search).
				Net.cancel_p2p_search()
				_close_search_popup()
				_toast("Not everyone joined in time — ask your friend to send the invite again.")
				return
			if _search_status:
				if _search_players == 4:
					_search_status.text = "Waiting for the other players… %ds\nThe match starts when everyone has joined." % int(_search_elapsed)
				else:
					_search_status.text = "Waiting for the other player… %ds\nThe match starts when they join." % int(_search_elapsed)
			return
		# Dec 18 (user): a bot fills the empty seat(s) ONLY if no
		# real player is found within a full 10 seconds of real
		# searching — every random mode/page, 2p AND 4p, World Tour
		# included. Name only (never "Bot"), flag, cartoon icon,
		# XP equal or +10/12/20 (high stake: random BIG level with a
		# big paid disc, Dec 18 corrected rule).
		if _maybe_start_bot_fallback():
			return
		if _search_elapsed >= 5.0 and not _search_widened:
			_search_widened = true
			# Dec 30: after 5 s any level pairs (same stake always);
			# SAME LEVEL never widens, high stake already qualified.
			if _search_status and not _search_strict and not Stakes.is_high_stake(_search_stake):
				_search_status.text = "Searching… %ds\nNo match yet — searching all levels." % int(_search_elapsed)
		if _search_elapsed >= 12.0 and _search_bot_button:
			# Timeout fallback (v2): never a dead-end popup with only Cancel.
			_search_bot_button.visible = true
		if _search_status and not _search_widened:
			if _search_elapsed >= 12.0:
				if _search_players == 4:
					_search_status.text = "Searching… %ds\nNo players yet — play vs the computer instead." % int(_search_elapsed)
				else:
					_search_status.text = "Searching… %ds\nNo opponent yet — play vs the computer instead." % int(_search_elapsed)
			else:
				var level_line := _search_level_line()
				if _search_players == 4:
					_search_status.text = "Searching for 3 more players… %ds\nDoubles — %s" % [int(_search_elapsed), level_line]
				else:
					_search_status.text = "Searching for an opponent… %ds\n%s" % [int(_search_elapsed), level_line]

# ------------------------------------------------------------------- screens

var _nav_lock_until_msec := 0

## Dec 16 freeze hardening: briefly after a screen change,
## swallow touches. A rapid second tap (double-tap / enter-back
## mashing) otherwise lands on the NEW screen's buttons while it
## is still building and stacks a second screen + texture decode
## on top of the first — the "some clicks freeze/exit" shape.
## Dec 17 page/button lag (user: buttons take time to answer):
## 300 ms swallowed his real next tap too, so the button felt
## dead and he tapped again. The screen now builds in one frame
## (symbol-fallback fix), so 120 ms still eats the accidental
## double-tap echo without eating an intentional tap.
const NAV_LOCK_MS := 120

## Dec 18 graphics quality: screen-transition veil. Screen
## changes were a hard cut. Callers build the next screen
## synchronously right after _clear(), so a true fade-out-old /
## swap / fade-in-new would mean deferring the build (freeze-
## hardening regression risk). Instead _clear() drops this
## reusable royal near-black veil opaque over the swap and
## fades it out (0.16 s QUAD) revealing the new screen — same
## velvet feel, zero build delay, nav lock unchanged. The veil
## never eats input (IGNORE always; the 120 ms nav lock already
## swallows the double-tap echo) and is visible=false when idle
## (Gemini: visible=false, never alpha-0 overdraw). Modals do
## not pass through _clear, so popup destinations skip it.
var _veil: ColorRect = null
var _veil_tween: Tween = null

func _ensure_veil() -> ColorRect:
	if _veil != null and is_instance_valid(_veil):
		return _veil
	_veil = ColorRect.new()
	_veil.name = "TransitionVeil"
	_veil.color = Color(0.063, 0.039, 0.016, 1.0) # boot-splash royal
	_veil.z_index = 200
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiKit.full_rect(_veil)
	_veil.visible = false
	add_child(_veil)
	return _veil

func _veil_reveal() -> void:
	var veil := _ensure_veil()
	# Always on top of whatever the caller just built / will build.
	move_child(veil, get_child_count() - 1)
	if _veil_tween != null and _veil_tween.is_valid():
		_veil_tween.kill()
	veil.visible = true
	veil.modulate.a = 1.0
	_veil_tween = veil.create_tween().bind_node(veil)
	_veil_tween.tween_interval(0.03)
	_veil_tween.tween_property(veil, "modulate:a", 0.0, 0.16) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_veil_tween.tween_callback(func() -> void:
		if is_instance_valid(veil):
			veil.visible = false
			veil.modulate.a = 1.0)

## Dec 21 power fix: another app's UI covering the game (Google
## sheet, Facebook app, an ad, the home button) caps rendering
## through the governor; focus back restores 60 fps. A tap also
## clears it (below), so a missed focus-in can never strand the
## game at 15 fps.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		NativeLoginScript.set_unfocused(true)
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		NativeLoginScript.set_unfocused(false)

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch or event is InputEventMouseButton:
		NativeLoginScript.set_unfocused(false)
	if Time.get_ticks_msec() < _nav_lock_until_msec:
		if event is InputEventScreenTouch or event is InputEventMouseButton:
			get_viewport().set_input_as_handled()

## Dec31 all-screens audit: EVERY transition waits one frame
## after _clear() so the old screen actually frees before the
## new screen decodes its art — old+new textures together was
## the peak on every tap, not just match entry. Returns false
## when a newer transition already won.
func _await_transition() -> bool:
	var gen := _screen_gen
	await get_tree().process_frame
	return gen == _screen_gen and is_inside_tree()

func _clear() -> void:
	_screen_gen += 1
	_nav_lock_until_msec = Time.get_ticks_msec() + NAV_LOCK_MS
	# Dec 18 transition veil: only when a real screen is being
	# replaced (not the first boot build). The veil itself is
	# skipped by the free loop below.
	var had_screen := false
	for c in get_children():
		if c != _veil:
			had_screen = true
			break
	if had_screen:
		_veil_reveal()
	# v10.1 match banner: every screen transition runs through here,
	# BEFORE the next screen is built — so hiding here can never race
	# a new match's show (the old match is freed below, the new one
	# shows its banner from its own _ready).
	Ads.hide_match_banner()
	for c in get_children():
		if c == _veil:
			continue # Dec 18: the transition veil is reusable
		# Dec 16 freeze hardening: detach NOW, free at frame end.
		# queue_free alone left the old screen in the tree for the
		# rest of the frame — still _process-ing, drawing and
		# running its looping tweens underneath the new screen,
		# and rapid enter/back taps stacked several live screens
		# (each holding its textures) at once. remove_child stops
		# all of that immediately; the deferred free stays safe
		# even when _clear runs inside the old screen's own button
		# signal.
		remove_child(c)
		c.queue_free()
	_home = null
	_profile = null # v9-home: freed with the children above, like _home
	_equipment = null # v10: freed with the children above, like _profile
	_loading = null
	_nearby = null
	_match = null
	_entry = null # freed with the children above
	_launch_gate = null # freed with the children above
	_gate_bar = null
	_gate_pct = null
	_gate_button = null
	_name_sheet_entry_flow = false
	_name_sheet = null # freed with the children above
	_pending_online_then = Callable()
	_link_sheet = null
	_link_sheet_state = {}
	_searching = null
	# VS pairing screen is a child too — never leave a dangling ref.
	_vs = null
	_vs_active = false
	_vs_pot = 0
	# v10-tourpass screens are children too — same rule.
	_tour_stage_screen = null
	_bms_pass_screen = null
	# v11: the lobby popup is a child too — never leave a dangling ref
	# to a freed panel (the lobby functions null these themselves, but
	# _clear can also run from paths that never touched the lobby).
	# _lobby_active MUST reset here too (2026-11-28): _clear frees the
	# lobby panel, so a flag left true would be stale — and a stale
	# true blocks every later _join_invite_room forever.
	if _lobby_active:
		print("[MATCH] LOBBY_ACTIVE false via _clear (stale flag reset — panel freed)")
		_lobby_active = false
		_lobby = null
		_lobby_data = {}
	_lobby_panel = null
	_lobby_status = null
	_lobby_countdown = null
	_lobby_ready_button = null
	_lobby_row_labels.clear()
	# §11: the lobby screen + invite banner are children too — never
	# leave dangling refs to freed panels.
	_online_lobby = null
	_invite_banner = null
	_invite_banner_invite = {}
	_toast_label = null # freed with the children above; never queue_free it again
	_searching_active = false
	_search_mode = ""

# ------------------------------------------------------- re-sign-in (v10.4 login rework, 2026-12-06)
# The entry screen is the ONLY login screen now — the auth screen
# (Gmail + code) is gone, like the reference video: no codes
# anywhere. Re-sign-in paths (expired session, sign-out, home
# SIGN IN) all mount the entry overlay on Home, with an optional
# notice line under the buttons.

func _show_entry_with_notice(notice := "") -> void:
	# Jan 1 (user screenshot): the background session restore can
	# fail AFTER the player already tapped 2 PLAYERS. Mounting the
	# login overlay then put it over the stage card — card visible
	# (z 10) but its ENTER tap swallowed by the overlay's scroll
	# container: click sound, no match, stuck. The overlay only
	# ever mounts on Home; anywhere else it waits for Home.
	if _entry == null and (_home == null or not is_instance_valid(_home) or _non_home_screen_up()):
		_entry_pending = true
		_pending_entry_notice = notice
		_log_launch("entry overlay deferred until home")
		return
	_entry_pending = false
	_pending_entry_notice = ""
	if _entry != null:
		_entry.queue_free()
		_entry = null
	_show_entry()
	if notice != "" and _entry != null:
		_entry.show_notice(notice)

# ------------------------------------------- entry screen (v9 entry)
# The login choice on a fresh install. Mounted ON TOP of the loading
# screen (no _clear — the loading bar is still needed by the Guest
# continuation). Google sign-in completes into
# _on_entry_google_signed_in; Guest continues the launch as the
# anonymous guest, exactly as the old straight-to-home flow did.

## True when a screen other than Home (stage card, match, VS…)
## is up — the login overlay must never mount behind/over it.
func _non_home_screen_up() -> bool:
	for c in get_children():
		if c == _veil or c == _home or c == _launch_gate or c == _entry or c == _toast_label or c == _invite_banner:
			continue
		if c is Control and (c as Control).visible:
			return true
	return false

func _show_entry() -> void:
	if _entry != null:
		return
	_close_launch_gate()
	_entry = EntryScreen.new()
	_entry.z_index = 80
	add_child(_entry)
	move_child(_entry, get_child_count() - 1)
	# Dec 21 Gmail-exit/power fix: home is fully built behind this
	# opaque overlay — hide + disable it NOW (not at the 4x/s
	# covered-check), so its sparkles/bobs/tweens stop and it is
	# not drawn under the login screen while the player registers.
	if _home != null and is_instance_valid(_home):
		_home.visible = false
		_home.process_mode = Node.PROCESS_MODE_DISABLED
	_log_launch("entry shown")
	# v10.1: the entry screen is the fresh-install gate — if it
	# did not mount with its Guest button (a build that cannot show
	# it), never leave the player on a dead loading screen: fall
	# through to the guest launch so home is always reachable.
	if _entry._guest_button == null and is_inside_tree(): # _ready builds it on tree entry
		push_warning("[LAUNCH] entry screen mounted without its Guest button — continuing as guest")
		_entry.queue_free()
		_entry = null
		if _home != null and is_instance_valid(_home):
			_home.visible = true
			_home.process_mode = Node.PROCESS_MODE_INHERIT
		_continue_launch()
		return
	_entry.google_signed_in.connect(_on_entry_google_signed_in)
	_entry.guest_chosen.connect(_on_entry_guest_chosen)

## Guest: the choice is remembered (a guest who has not named
## themselves yet is NOT shown the login wall on every launch),
## then the launch continues as the anonymous guest.
func _on_entry_guest_chosen() -> void:
	Save.entry_choice_made = true
	Save.save()
	# v10.3: home-first fresh launch — home is already up behind
	# the entry overlay. The overlay stays up while the anonymous
	# sign-in settles (like the old loading screen did): the player
	# cannot reach home buttons mid-sign-in, so no other identity
	# flow can start under it. A 15 s backstop dismisses it no
	# matter what — the overlay must never strand the player.
	# The old loading-screen tail below is untouched and still
	# runs when home is NOT up.
	if _home != null and is_instance_valid(_home):
		_dismiss_entry_after_anon_or_timeout()
		return
	_continue_launch()

## v10.3: dismiss the entry overlay once the anonymous sign-in
## settles, and start listening for friends then. Called without
## await (fire-and-forget at the call site) but awaited inside:
## the overlay is the modal guard while the sign-in is in flight,
## so the sign-in can never land after the player moved on to
## another identity — the fire-and-forget version let a late anon
## write clobber a later Google sign-in (and the test resets).
func _dismiss_entry_after_anon_or_timeout() -> void:
	# Backstop: dismiss after 15 s even if the sign-in hangs.
	# The timeout remains a backstop. It must never strand the player.
	_dismiss_entry_after_timeout()
	var anon := await Accounts.ensure_anonymous_session()
	_dismiss_entry_overlay()
	if not bool(anon.get("ok", false)):
		push_warning(
			"Anonymous sign-in failed after home (%s) — continuing local-only."
			% String(anon.get("error", "?"))
		)
		_log_launch(
			"anon sign-in failed: %s" % String(anon.get("error", "?"))
		)
	else:
		_log_launch("anon sign-in ok")
		Friends.start_listening()
	# v10.4 registration rework: Guest players choose their own
	# nickname right after the entry overlay dismisses — the name
	# sheet's cancel path returns to Home. Works local-only too
	# (claim_display_name saves the name locally when offline).
	_name_sheet_entry_flow = true
	_show_name_sheet(_finish_entry_to_home)

## v10.3: the 15 s backstop for the Guest overlay — dismisses it
## even if the anonymous sign-in never answers. Idempotent with
## the anon path above: whichever runs first dismisses.
func _dismiss_entry_after_timeout() -> void:
	await get_tree().create_timer(15.0).timeout
	_dismiss_entry_overlay()

## v10.3: dismiss the entry overlay if it is still up. Idempotent
## — safe to call from both the anon path and the timeout path.
func _dismiss_entry_overlay() -> void:
	if _entry != null and is_instance_valid(_entry):
		_entry.queue_free()
		_entry = null
	if _home != null and is_instance_valid(_home):
		_home.visible = true
		_home.process_mode = Node.PROCESS_MODE_INHERIT
	_release_launch_art()

## Dec 22: entry is done — the login art pinned by
## LAUNCH_PRELOAD (logo/buttons) is never shown again this
## session; drop the pins so home/entry peaks stay low.
func _release_launch_art() -> void:
	if _preload != null:
		# Only login art goes. Home pins stay resident for the
		# reveal; release_except(PAGE) dropped them all here.
		_preload.release_paths(LAUNCH_PRELOAD)

## Google sign-in completed (native chooser — the screen
## owns that pair; Accounts already claimed/restored the cloud
## profile via _complete_sign_in). A name already linked to this
## Gmail was restored by that tail, so the player goes straight
## home; otherwise the name-pick sheet opens right here — the name
## is picked ONCE, claimed through the claim RPC (taken names are
## refused with the suggested variant, never written locally).
func _on_entry_google_signed_in() -> void:
	# Sheet done: home comes back (entry/name sheet still on top;
	# _finish_entry_to_home rebuilds home either way).
	if _home != null and is_instance_valid(_home):
		_home.visible = true
		_home.process_mode = Node.PROCESS_MODE_INHERIT
	Save.entry_choice_made = true
	Save.save()
	if Save.player_name == "" or Save.player_name == "Player" or Accounts.link_name_suggestion != "":
		_name_sheet_entry_flow = true
		_show_name_sheet(_finish_entry_to_home, Accounts.link_name_suggestion)
		return
	_finish_entry_to_home()

## Entry flow done: the suggested variant (if any) is consumed —
## the name is claimed now, so home must NOT re-open the sheet for
## it — then home.
func _finish_entry_to_home() -> void:
	_check_update_after_login()
	Accounts.link_name_suggestion = ""
	_name_sheet_entry_flow = false
	Save.entry_choice_made = true
	Save.save()
	_release_launch_art()
	# Dec 22 crash audit: home was already built under the entry
	# overlay — rebuilding it here stacked a second home build
	# (and its texture decodes) seconds after Gmail login, right
	# before the player's first tap. Reuse it: refresh the
	# numbers, show it, and run the same deferred warm-ups
	# _show_home would have scheduled.
	if _home != null and is_instance_valid(_home):
		# Dec 23 v14.26 ROOT-CAUSE fix (user video, v14.24): the
		# reuse path returned WITHOUT dismissing the entry overlay,
		# so a SUCCESSFUL Google sign-in left the opaque login
		# screen on top of home — buttons unlocked, stale
		# "Connecting to Google" line, no error, could never enter
		# (regression from the Dec 22 v14.23 home-reuse change;
		# _show_home/_clear used to free the entry). Dismiss FIRST,
		# before anything that could error.
		_dismiss_entry_overlay()
		_home.refresh()
		Engine.max_fps = 30 # Jan1: menus 30fps every tier
		_schedule_ads_preload() # Dec 23: every home re-checks
		if _preload != null:
			_schedule_page_preload(_home)
		_log_memory("home after entry (reused)")
		return
	_show_home()


## v11 re-sign-in entry (home SIGN OUT button): sign_out() clears the
## saved session AND the local progress (by design — F7: the next
## player must not inherit it); the cloud profile is untouched, and
## signing back in with the same Gmail restores it via last-write-
## wins. Then the entry screen shows again.
func _on_sign_out_requested() -> void:
	Accounts.sign_out()
	_show_entry_with_notice()

## v8.2: an anonymous player taps SIGN IN on home — mount the entry
## screen. A returning Google player must never be steered into
## registering a second account.
func _on_sign_in_requested() -> void:
	_show_entry_with_notice()

# ------------------------------------------- name sheet + link sheet (v8.2)
# The online gate + the choose-your-name sheet (§4.3) and the "SAVE
# YOUR PROGRESS" link sheet (§5.1). Both are overlays on home — never
# a _clear(), never a screen of their own.

## v8.2: the online gate. `then` runs once the player has an identity
## AND a claimed display name. `players` is the mode's player count
## (kept for the design signature; the gate logic does not use it).
## Re-entrant-safe: a second online tap while the sheet is open does
## nothing — the first sheet's `then` still runs on save.
func _ensure_online_identity_and_name(players: int, then: Callable) -> void:
	if _name_sheet != null and is_instance_valid(_name_sheet):
		# Jan 1: never a silent dead tap — the open sheet takes THIS
		# tap's continuation and comes to the front where it can be
		# seen and used (it may sit under a newer screen).
		_pending_online_then = then
		_name_sheet.visible = true
		move_child(_name_sheet, get_child_count() - 1)
		return
	_name_sheet = null # stale ref to a freed sheet never blocks ENTER
	if not Accounts.has_identity() and Accounts.session_needs_sign_in():
		# Expired session: say so and take the player to the login
		# overlay on Home — never silently create a fresh anonymous
		# identity over their Gmail profile, never a dead ENTER tap.
		_toast("Your sign-in expired — sign in again to play online.")
		_entry_pending = true
		_pending_entry_notice = "Your sign-in expired — sign in again to restore your coins and level."
		_show_home()
		return
	if not Accounts.has_identity():
		var anon := await Accounts.ensure_anonymous_session()
		if not Accounts.has_identity():
			# v8.3: a SERVER refusal (status != 0, e.g. HTTP 400 from
			# GoTrue) is not "offline" — say what actually went
			# wrong. Only a transport failure (status 0: connection
			# failed / timeout) keeps the offline wording.
			var status := int(anon.get("status", 0))
			if status != 0:
				var detail := String(anon.get("error", "sign-in failed")).substr(0, 60)
				push_warning("[Gate] anonymous sign-in refused by the server (HTTP %d): %s" % [status, detail])
				_toast("Sign-in failed (HTTP %d): %s" % [status, detail])
			else:
				# Offline (or anonymous sign-in disabled): say so plainly
				# instead of opening a sheet that cannot save.
				_toast("You're offline — connect to play online.")
			return
	if Save.player_name == "" or Save.player_name == "Player":
		_show_name_sheet(then)
		return
	then.call()

func _show_name_sheet(then: Callable, prefill: String = "") -> void:
	if _name_sheet != null and is_instance_valid(_name_sheet):
		_pending_online_then = then
		_name_sheet.visible = true
		move_child(_name_sheet, get_child_count() - 1)
		return
	_name_sheet = null
	_pending_online_then = then
	_name_sheet = NameSheet.new()
	add_child(_name_sheet)
	_name_sheet.name_saved.connect(_on_name_sheet_saved)
	_name_sheet.cancelled.connect(_on_name_sheet_cancelled)
	if prefill != "":
		_name_sheet.set_prefill(prefill)

func _on_name_sheet_saved(p_name: String) -> void:
	if _name_sheet == null:
		return
	_name_sheet.set_saving(true)
	var res := await Accounts.claim_display_name(p_name)
	if _name_sheet == null:
		return # the sheet was closed meanwhile (cancel / _clear)
	_name_sheet.set_saving(false)
	if bool(res.get("ok", false)):
		var then := _pending_online_then
		_close_name_sheet()
		# v9-home: a rename lands here too (then is invalid then) —
		# refresh home and the profile so the new name shows at once.
		if _home != null:
			_home.refresh()
		if _profile != null:
			_profile.refresh()
		if then.is_valid():
			then.call()
		return
	if String(res.get("error", "")) == "taken":
		# Taken: plain message + the suggested variant pre-filled,
		# so the player can just tap Save again.
		_name_sheet.show_error("That name is taken — try another.")
		_name_sheet.set_prefill(String(res.get("suggested", "")))
		return
	_name_sheet.show_error(String(res.get("error", "Could not save that name — try again.")))

func _on_name_sheet_cancelled() -> void:
	if _name_sheet_entry_flow:
		# Entry flow: the player is already signed in with Google —
		# cancelling the name-pick is "not now", not a wall. Home;
		# the online gate asks for a name again on the first online
		# tap. The pending online action is dropped — stay home.
		_close_name_sheet()
		_finish_entry_to_home()
		return
	_close_name_sheet() # the pending online action is dropped — stay home

func _close_name_sheet() -> void:
	if _name_sheet != null:
		_name_sheet.queue_free()
		_name_sheet = null
	_pending_online_then = Callable()

## v9-home: the profile screen, opened from the home avatar.
## v12.8: a real screen switch, not an overlay over home — two
## full screens alive at once (home animating underneath) is
## part of the freeze/exit chain. Back lands on Home. The
## equipment pencils close the profile and open the shop at the
## matching tab; the edit pencil opens the name sheet in rename
## mode (see below).
func _show_profile() -> void:
	if _profile != null:
		return
	_clear()
	if not await _await_transition():
		return
	_profile = ProfileScreen.new()
	add_child(_profile)
	_profile.closed.connect(_show_home)
	_profile.rename_name_requested.connect(_on_profile_rename_requested)
	_profile.open_strikers_requested.connect(func() -> void:
		_close_profile()
		_open_shop_at("strikers"))
	_profile.open_boards_requested.connect(func() -> void:
		_close_profile()
		_open_shop_at("boards"))

func _close_profile() -> void:
	if _profile != null:
		_profile.queue_free()
		_profile = null

## v9-home: rename mode — the name sheet pre-filled with the current
## name. The claim RPC updates the caller's own row (see
## ProfileScreen.rename_supported), so this really renames; a taken
## name shows the sheet's error + suggested variant, exactly like
## the first-claim flow. On save, _on_name_sheet_saved refreshes
## home and the profile, so the new name shows at once.
func _on_profile_rename_requested() -> void:
	_show_name_sheet(Callable(), Save.player_name)

## "SAVE YOUR PROGRESS" — the home banner's sheet. Continue with
## Google / Facebook, both NATIVE only (fresh login, Dec 17 2026).
## The link attaches the identity to the CURRENT anonymous user
## (same user id, same profile) — never another account.
func _show_link_sheet() -> void:
	if _link_sheet != null:
		return
	var pop: Dictionary = UiKit.popup_window("SAVE YOUR PROGRESS", Vector2(560, 420))
	_link_sheet = pop["dim"]
	add_child(_link_sheet)
	var box: VBoxContainer = pop["box"]
	box.add_child(UiKit.body_label("Link your Google or Facebook account once — your coins, level and shop items are saved to it.", 20))
	var err := Label.new()
	err.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	err.add_theme_font_size_override("font_size", 18)
	err.add_theme_color_override("font_color", Color(1.0, 0.45, 0.4))
	err.visible = false
	box.add_child(err)
	var google_btn := UiKit.gold_button("Continue with Google", 24)
	# Dec 7 (boss): thin long buttons -> the Disc Pool size, 420x96 centred.
	google_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	google_btn.custom_minimum_size = Vector2(420, 96)
	google_btn.pressed.connect(_on_link_google_pressed)
	box.add_child(google_btn)
	# The Facebook link — same sheet, native Facebook app login.
	# The sheet grows by one button row
	# (~60 px); label + 3 buttons still fit the 420 px popup.
	var facebook_btn := UiKit.gold_button("Continue with Facebook", 24)
	# Dec 7 (boss): thin long buttons -> the Disc Pool size, 420x96 centred.
	facebook_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	facebook_btn.custom_minimum_size = Vector2(420, 96)
	facebook_btn.pressed.connect(_on_link_facebook_pressed)
	box.add_child(facebook_btn)
	var signin_btn := UiKit.dark_button("Sign in instead", 22)
	# Dec 7 (boss): thin long buttons -> the Disc Pool size, 420x96 centred.
	signin_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	signin_btn.custom_minimum_size = Vector2(420, 96)
	signin_btn.visible = false
	signin_btn.pressed.connect(func() -> void:
		_close_link_sheet()
		_on_sign_in_requested())
	box.add_child(signin_btn)
	var cancel_btn := UiKit.dark_button("Cancel", 24)
	# Dec 7 (boss): thin long buttons -> the Disc Pool size, 420x96 centred.
	cancel_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	cancel_btn.custom_minimum_size = Vector2(420, 96)
	cancel_btn.pressed.connect(_close_link_sheet)
	box.add_child(cancel_btn)
	(pop["close"] as Button).pressed.connect(_close_link_sheet)
	_link_sheet_state = {"error": err, "google": google_btn, "facebook": facebook_btn, "signin": signin_btn, "cancel": cancel_btn, "pending": false}

func _on_link_google_pressed() -> void:
	if _link_sheet == null:
		return
	if bool(_link_sheet_state.get("pending", false)):
		return
	var state: Dictionary = _link_sheet_state
	(state["error"] as Label).visible = false
	(state["signin"] as Button).visible = false
	(state["google"] as Button).disabled = true
	(state["google"] as Button).text = "Linking…"
	_link_sheet_state["pending"] = true
	var started := Accounts.begin_google_link()
	if _link_sheet == null:
		return
	if not started:
		if bool(_link_sheet_state.get("pending", false)):
			(state["google"] as Button).disabled = false
			(state["google"] as Button).text = "Continue with Google"
			_link_sheet_state["pending"] = false
			(state["error"] as Label).text = "Google sign-in is not available right now — try again later."
			(state["error"] as Label).visible = true
		return
	# The flow is in flight; google_link_finished resolves it.

## The Google link resolved (native). Connected once in
## _ready, so a link that completes with no sheet open (e.g. resumed
## after a cold start) still gets a toast, never silence.
func _on_google_link_finished(ok: bool, message: String) -> void:
	if _link_sheet == null:
		if ok:
			_toast("Progress saved to your Google account.")
		elif message == "already_linked":
			_toast("That Google account is already linked to another player. Sign in with it instead.")
		elif message != "":
			_toast(message)
		return
	var state: Dictionary = _link_sheet_state
	if ok:
		_close_link_sheet()
		_toast("Progress saved to your Google account.")
		if _home != null:
			_home.refresh()
		return
	# Failure: restore the button; already-linked gets the plain
	# error + the "Sign in instead" button, never a silent duplicate.
	(state["google"] as Button).disabled = false
	(state["google"] as Button).text = "Continue with Google"
	_link_sheet_state["pending"] = false
	if message == "already_linked":
		(state["error"] as Label).text = "That Google account is already linked to another player. Sign in with it instead — your progress is on that account."
		(state["signin"] as Button).visible = true
	else:
		(state["error"] as Label).text = message
	(state["error"] as Label).visible = true

## Link the Facebook identity to this guest account (native
## Facebook app login, same shape as the Google link). Completes
## via _on_facebook_link_finished.
func _on_link_facebook_pressed() -> void:
	if _link_sheet == null:
		return
	# A second tap while a link is already in flight is a no-op.
	if bool(_link_sheet_state.get("pending", false)):
		return
	var state: Dictionary = _link_sheet_state
	(state["error"] as Label).visible = false
	(state["signin"] as Button).visible = false
	(state["facebook"] as Button).disabled = true
	(state["facebook"] as Button).text = "Linking…"
	_link_sheet_state["pending"] = true
	var started := Accounts.begin_facebook_link()
	if _link_sheet == null:
		return
	if not started:
		# begin() emits facebook_link_finished on every refusal and
		# the handler below already restored the button + showed the
		# specific reason — only fall back here if it somehow did
		# not (never observed).
		if bool(_link_sheet_state.get("pending", false)):
			(state["facebook"] as Button).disabled = false
			(state["facebook"] as Button).text = "Continue with Facebook"
			_link_sheet_state["pending"] = false
			(state["error"] as Label).text = "Facebook linking is not available right now — try again later."
			(state["error"] as Label).visible = true
		return
	# The flow is in flight; facebook_link_finished resolves it.

## The Facebook link resolved (native). Connected once in
## _ready, so a link that completes with no sheet open (e.g. resumed
## after a cold start) still gets a toast, never silence.
func _on_facebook_link_finished(ok: bool, message: String) -> void:
	if _link_sheet == null:
		if ok:
			_toast("Progress saved to your Facebook account.")
		elif message == "already_linked":
			_toast("That Facebook account is already linked to another player. Sign in with it instead.")
		elif message != "":
			_toast(message)
		return
	var state: Dictionary = _link_sheet_state
	if ok:
		_close_link_sheet()
		_toast("Progress saved to your Facebook account.")
		if _home != null:
			_home.refresh()
		return
	# Failure: restore the button; already-linked gets the plain
	# error + the "Sign in instead" button, never a silent duplicate.
	(state["facebook"] as Button).disabled = false
	(state["facebook"] as Button).text = "Continue with Facebook"
	_link_sheet_state["pending"] = false
	if message == "already_linked":
		(state["error"] as Label).text = "That Facebook account is already linked to another player. Sign in with it instead — your progress is on that account."
		(state["signin"] as Button).visible = true
	else:
		(state["error"] as Label).text = message
	(state["error"] as Label).visible = true

func _close_link_sheet() -> void:
	if _link_sheet != null:
		# A link in flight is cancelled with the sheet — the runner
		# stays silent (generation guard) instead of emitting into
		# a closed sheet.
		if bool(_link_sheet_state.get("pending", false)):
			Accounts.cancel_login_pending()
		_link_sheet.queue_free()
		_link_sheet = null
		_link_sheet_state = {}

# ------------------------------------------------------- v9 rewards
## Match exit goes through the rewards chain, then home:
##   1. ANY win awards a victory chest (if a slot is free).
##   2. A win WITH a pot shows the Coin Rewards popup first (bonus
##      spinner + rewarded ad). A win with a 0 pot (solo practice)
##      skips it — there is nothing to multiply.
##   3. After a win, the chest popup shows the slots (and, when all
##      four were already full, says honestly that no chest was won).
##   4. Home. A loss/draw goes straight home — no popups.
## The interstitial policy is untouched: Ads.maybe_show_interstitial
## still runs exactly where it ran before, from the result screen.
func _release_claimed_bot() -> void:
	# Dec 18: release every claimed seat (2p = 1, 4p = 3).
	var indices := _claimed_bot_indices.duplicate()
	if indices.is_empty() and _claimed_bot_index >= 0:
		indices = [_claimed_bot_index]
	_claimed_bot_indices = []
	_claimed_bot_index = -1
	for idx in indices:
		Supabase.release_bot_identity(int(idx))

func _on_match_exit_to_home() -> void:
	# Dec 23: match over — unblock ad preloads (flushes any
	# deferred during the match) before the result window.
	Ads.on_match_ended()
	_release_claimed_bot()
	# Dec 12 win/lose flow (user videos): banner+sound -> Coin Rewards
	# bonus/refund -> Ads Break -> ad -> chest -> Winner VS, both ways.
	var won: bool = false
	var pot := 0
	var stake := 0
	var opp := "Opponent"
	var credited := 0
	var held := 0
	if _match:
		won = _match.last_result_won
		pot = _match.last_result_pot
		stake = _match.your_stake
		opp = _match.opponent_name
		credited = _match.last_result_credited
		held = _match.last_result_held
	var result_info: String = _match.last_result_info if _match else ""
	_chest_just_awarded = false
	if won:
		_chest_just_awarded = Chests.award_win()
	_clear()
	# Dec31: match textures free BEFORE result art decodes.
	if not await _await_transition():
		return
	var flow = preload("res://scripts/win_lose_flow.gd").new()
	_winlose_flow = flow
	flow.won = won
	# Dec 15 tap-to-claim: shown coins = the real pot (or the doubled
	# amount already paid); claimable = the held part only, so the
	# pedestal tap credits exactly what is still owed, never twice.
	flow.win_coins = credited if credited > 0 else pot
	flow.coins_claimable = held
	flow.already_credited = credited
	flow.bonus_base = pot
	flow.win_gems = WinLoseFlow.gems_for_pot(pot) if won else 0
	flow.chest_awarded = _chest_just_awarded
	flow.entry_fee = stake
	flow.result_info = result_info
	flow.player_name = Save.player_name
	flow.opponent_name = opp
	add_child(flow)
	# Dec 23 v14.25: warm the result ads ~2.5 s after the result
	# window is up (NOT the same stack as match teardown / win
	# art — Dec 21 freeze lesson), so WATCH AD and the HOME
	# interstitial are instant from cache. Guarded: only while
	# this result flow is still the live one and no new match
	# has started. preload_ads dedupes cached/loading formats.
	# Dec31 crash: NO ad preload on result for low/minimal (4GB/1GB);
	# native ad load on top of win art was the exit peak. Full only, delayed.
	# Dec31 user: preload in background so the coin tap never loads.
	# All tiers, 3s after result settles (match freed, particles done);
	# low/minimal policy = rewarded only, one native load.
	Ads.set_preload_policy(_ram_tier() != "full")
	get_tree().create_timer(3.0).timeout.connect(func() -> void:
		if _match == null and _winlose_flow == flow and is_instance_valid(flow):
			Ads.preload_ads())
	flow.ad_requested.connect(func(kind: String) -> void:
		# Dec 16 (user): "extra"/"small" = optional rewarded ad on
		# the Win/Lose window (credit handled in _on_rewarded_earned,
		# exactly the shown amount, never the ladder on top).
		# "exit" = HOME (only exit, Dec 22): ALWAYS TWO long ads
		# back-to-back (second starts as the first ends), leave
		# home only after both; failure still leaves.
		if kind == "exit":
			var leave := func() -> void:
				if is_instance_valid(flow):
					flow.exit_after_interstitial()
			var leave_failed := func() -> void:
				if is_instance_valid(flow):
					_toast("Ad didn't load — closing anyway.")
					flow.exit_after_interstitial(true)
			Ads.interstitial_closed.connect(leave, CONNECT_ONE_SHOT)
			Ads.interstitial_failed.connect(leave_failed, CONNECT_ONE_SHOT)
			Ads.interstitial_started.connect(func() -> void:
				if is_instance_valid(flow):
					flow.on_exit_ad_started(), CONNECT_ONE_SHOT)
			Ads.show_interstitial_always(2)
			return
		if kind == "extra" or kind == "small":
			# Dec 17 (user stuck on Lose page, X dead): handlers
			# MUST connect BEFORE show_rewarded — as a Guest the
			# failure can arrive SYNCHRONOUSLY, and the old
			# connect-after order lost that failure forever,
			# leaving the button busy and X blocked.
			var failed := func(_r = "") -> void:
				if is_instance_valid(flow):
					# Dec 18: guests watch ads too — a failure is a
					# real no-fill/early-close, never a sign-in refusal.
					flow.on_optional_ad_failed()
			Ads.rewarded_failed.connect(failed, CONNECT_ONE_SHOT)
			Ads.rewarded_started.connect(func(_r = "") -> void:
				if is_instance_valid(flow):
					flow.on_optional_ad_started(), CONNECT_ONE_SHOT)
			# Dec 21 (user): WATCH AD = TWO long real test ads
			# back-to-back; reward credits once after both.
			Ads.show_rewarded("winlose_" + kind, 2)
			return
		Ads.show_rewarded("winlose_" + kind, 2)
		var done := func(_r = "", _s = false) -> void:
			if is_instance_valid(flow):
				if kind == "chest" or kind == "support":
					flow.finish_flow() # Dec 16: old Winner page REMOVED
				else:
					flow.ad_finished()
		Ads.rewarded_earned.connect(done, CONNECT_ONE_SHOT)
		Ads.rewarded_failed.connect(done, CONNECT_ONE_SHOT))
	flow.finished.connect(func(_w, _c) -> void:
		Save.consume_trial_charges() # Dec 21 Royal pucks/trail x5
		if Save.golden_trial_left > 0:
			Save.golden_trial_left -= 1
			if Save.golden_trial_left == 0 and not ("golden" in Save.owned_strikers):
				Save.equipped_striker = Save.striker_before_trial
			Save.save()
		_show_home())
	# Dec 21 v14.13: NO ad preload on Win/Lose entry. That native
	# load ran in the same stack as the match teardown + win art
	# (memory peak) and is the 4P-win freeze/exit suspect. Ads
	# load lazily on the explicit WATCH AD / exit tap only
	# (single-flight in ads.gd); home preload already warmed SDK.
	# Dec31: let queue_free'd match actually free + drop preload pins
	# BEFORE win art loads (same-frame peak killed 4GB at win window).
	if _preload != null:
		_preload.release_except([])
	Engine.max_fps = 30 # Jan1: result 30fps every tier
	flow.show_banner.call_deferred()

func _show_coin_rewards(pot: int) -> void:
	_coin_rewards = CoinRewardsPopup.new()
	add_child(_coin_rewards)
	_coin_rewards.setup(pot)
	_coin_rewards.closed.connect(_on_coin_rewards_closed)

func _on_coin_rewards_closed() -> void:
	_coin_rewards = null

## v10-lucky: the free daily spin. Opens the Lucky Shot wheel over
## whatever screen is up; closing refreshes home (the spin may have
## granted coins) and syncs the balance to the cloud.
func _show_lucky_shot() -> void:
	if _lucky_shot != null and is_instance_valid(_lucky_shot):
		return
	_lucky_shot = LuckyShot.new()
	add_child(_lucky_shot)
	_lucky_shot.setup()
	_lucky_shot.closed.connect(_on_lucky_shot_closed)
	_lucky_shot.ad_requested.connect(func() -> void: Ads.maybe_show_interstitial())

func _on_lucky_shot_closed() -> void:
	_lucky_shot = null

## v101-home: the home screen's chest icon opens the victory-chest
## screen on demand (same popup as after a win, just_awarded=false).
## Closing it just drops the popup — home is already underneath, so
## unlike the post-win path this does NOT re-show home.
func _show_chests() -> void:
	if _chest_popup != null and is_instance_valid(_chest_popup):
		return
	_chest_popup = Chests.new()
	add_child(_chest_popup)
	_chest_popup.setup(false)
	_chest_popup.closed.connect(_on_chest_popup_closed_ondemand)

func _on_chest_popup_closed_ondemand() -> void:
	_chest_popup = null
	# A chest may have been opened for coins — refresh home so the
	# balance + chest badge are current.
	if _home != null and is_instance_valid(_home):
		_home.refresh()
	if _home:
		_home.refresh()
		Accounts.sync_to_cloud()

## v10-lucky: the "Not enough Coins?" offer for a stake / entry fee
## the player cannot afford. Only ever shown when short (the popup
## re-checks); the two buttons are the only ways back — a rewarded
## ad (normal ladder grant) or the daily bonus (its existing ad
## flow). No cash, no prices, nothing to buy.
func _show_not_enough_coins(fee: int) -> void:
	if _not_enough != null and is_instance_valid(_not_enough):
		return
	if not NotEnoughCoinsPopup.should_show(Save.coins, fee):
		return
	_not_enough = NotEnoughCoinsPopup.new()
	add_child(_not_enough)
	_not_enough.setup(fee)
	_not_enough.watch_ad_chosen.connect(_on_not_enough_watch_ad)
	_not_enough.daily_bonus_chosen.connect(_on_not_enough_daily_bonus)
	_not_enough.closed.connect(_on_not_enough_closed)

func _on_not_enough_closed() -> void:
	_not_enough = null

func _on_not_enough_watch_ad() -> void:
	if is_instance_valid(_not_enough):
		_not_enough.queue_free()
		_not_enough = null
	Ads.show_rewarded("not_enough_coins")

func _on_not_enough_daily_bonus() -> void:
	if is_instance_valid(_not_enough):
		_not_enough.queue_free()
		_not_enough = null
	if Save.can_claim_daily():
		Ads.show_rewarded("daily_bonus")
	else:
		_toast("Daily bonus already claimed today.")
	_show_chest_popup_or_home()

func _show_chest_popup_or_home() -> void:
	var won: bool = _match != null and _match.last_result_won
	if not won:
		_show_home()
		return
	_chest_popup = Chests.new()
	add_child(_chest_popup)
	_chest_popup.setup(_chest_just_awarded)
	_chest_popup.closed.connect(_on_chest_popup_closed)

func _on_chest_popup_closed() -> void:
	_chest_popup = null
	_show_home()

## Dec 21 Gmail-exit/power fix: ads SDK init + ad preloads and
## page-art warming must NEVER run while the entry (register)
## overlay is up — on a fresh install home is built first and the
## entry sits on it, so the old 1 s/4 s timers fired MobileAds
## init + two ad loads + 19 texture decodes while the player was
## tapping Gmail, and the phone killed the game when Google's
## sheet opened on top of all that. Both wait, retrying every
## 5 s, until the entry overlay is gone (guest/Google done) —
## ads still never load before registration, exactly as the v9
## gate always said.
func _schedule_ads_preload(retry: bool = false) -> void:
	# Dec 23 v14.25 TikTok-style preload (user): warm 1 rewarded
	# + 1 interstitial while the MENU is idle so WATCH AD and
	# result HOME play instantly — on minimal-RAM phones too
	# (Dec 22 skipped them, so 1 GB always download-waited).
	# Still never stacked on login/entry: a few seconds of
	# settled home first (minimal 6 s, other tiers 3 s), and
	# while entry / a match / a pending native login blocks,
	# retry every ~5 s. Every home show re-checks (in-flight
	# guard only): preload_ads dedupes cached/loading formats,
	# and a no-fill failure retries on the next home.
	if _ads_preload_timer_pending:
		return
	_ads_preload_timer_pending = true
	Ads.set_preload_policy(_ram_tier() != "full") # Dec31 4GB+1GB rewarded-only preload
	var delay := 5.0 if retry else (45.0 if _ram_tier() != "full" else 20.0) # Jan1: ads never load in first home seconds
	get_tree().create_timer(delay).timeout.connect(func() -> void:
		_ads_preload_timer_pending = false
		if _entry != null or _match != null or Accounts.is_login_pending() \
				or (_preload != null and not _preload.is_done()):
			# Dec31: never stack a native ad load on background
			# art decoding — wait until the queue drains.
			_schedule_ads_preload(true)
			return
		if _home != null and is_instance_valid(_home) and RemoteFlags.ads_preload:
			Ads.preload_ads())

func _schedule_page_preload(home_ref: Control, retry: bool = false) -> void:
	# Dec 23 v14.25: next-screen art warmed on loader threads
	# while the menu is idle. Minimal (1 GB): ONLY the
	# next-match set (gameplay bg + equipped board/striker)
	# after ~10 s idle — never the full page art. Other tiers:
	# PAGE_PRELOAD + equipped board/striker after ~5 s. Guarded
	# at fire time: entry/login-pending retry ~5 s; a match or
	# a replaced home drops it (next home show re-schedules).
	if _page_preload_timer_pending:
		return
	_page_preload_timer_pending = true
	var delay := 5.0 if retry else (35.0 if _ram_tier() != "full" else 15.0) # Jan1: no all-screen warming in first home seconds
	get_tree().create_timer(delay).timeout.connect(func() -> void:
		_page_preload_timer_pending = false
		if _entry != null or Accounts.is_login_pending():
			_schedule_page_preload(home_ref, true)
			return
		if _preload == null or _match != null \
				or _home != home_ref or not is_instance_valid(home_ref):
			return
		# Dec31: EVERY tier warms EVERY screen, one load at
		# a time under an LRU budget — background warming
		# without a simultaneous-decode peak. Match art first.
		if not RemoteFlags.page_preload:
			return
		var warm: Array = _next_match_preload_paths()
		# Dec31: weak phones warm only wheel + next match at home
		# idle; other screens load on tap (frame-separated).
		warm.append_array(PAGE_PRELOAD if _ram_tier() == "full" else PAGE_PRELOAD.slice(0, 8))
		_preload.request(warm))

func _show_home() -> void:
	# v12.8 ROOT CAUSE of "hangs and suddenly exits when going
	# into a screen/game and coming back" (user Dec 15 night):
	# the launch watchdog was never disarmed after a successful
	# launch, so 20 s after start, the FIRST screen that was not
	# home (match, shop, pass, VS search — _home == null) got
	# yanked back to Home by _process, freeing that screen
	# mid-use. Home shown = launch succeeded: disarm it forever.
	_launch_started_msec = 0
	_vs_cancelled_match_id = ""
	var replacing := false
	for c in get_children():
		if c != _veil:
			replacing = true
			break
	_clear()
	if replacing and not await _await_transition():
		return
	_home = preload("res://scripts/home_dec11.gd").new()
	add_child(_home)
	# Dec 31 login-window fix (belt + braces): if the entry /
	# Gmail login overlay was mounted while this home build was
	# waiting its transition frame, home goes UNDER it, hidden
	# and disabled — never on top covering the login window.
	# Entry dismissal restores home visible + inherit.
	if _entry != null and is_instance_valid(_entry):
		move_child(_home, _entry.get_index())
		_home.visible = false
		_home.process_mode = Node.PROCESS_MODE_DISABLED
	_log_launch("home shown")
	# v12 home redesign: the five big mode buttons go straight into
	# their flows — no Play step (Play page removed Dec 15).
	_home.carrom_chosen.connect(func() -> void: _show_stage_carousel("classic"))
	_home.bot_chosen.connect(_show_bot_choice)
	_home.discpool_chosen.connect(func() -> void: _show_stage_carousel("discpool"))
	_home.freestyle_chosen.connect(func() -> void: _show_stage_carousel("freestyle"))
	_home.friends_chosen.connect(_open_friends_page)
	_home.doubles_chosen.connect(func() -> void: _show_stage_carousel("classic", 4)) # Dec 16: 4P uses the same stage cards
	_home.arena_chosen.connect(_on_tour_chosen)
	# v10-tourpass: the BMS Pass banner opens the pass screen.
	_home.pass_requested.connect(_show_bms_pass)
	_home.same_level_chosen.connect(_on_play_same_two_players)
	_home.nearby_chosen.connect(_open_nearby)
	_home.search_friend_chosen.connect(_open_friends_invite)
	# Bottom nav: Friends opens the invite box; Leaderboard opens
	# the Play Games leaderboard (toast when Play Games is
	# unavailable — never a dead button); Home refreshes; Equipment
	# opens the equipment screen; Store opens the shop.
	_home.nav_friends.connect(_open_friends_page)
	# v9-home: tapping the avatar opens the profile screen.
	_home.profile_requested.connect(_show_profile)
	_home.nav_leaderboard.connect(_open_leaderboard_page)
	_home.nav_home.connect(func() -> void: _home.refresh())
	_home.nav_equipment.connect(_open_equipment)
	_home.nav_store.connect(func() -> void: _open_shop_at("currency"))
	_home.achievements_chosen.connect(func() -> void:
		# v10.5 lazy Play Games init (same as the leaderboard above).
		if PlayGames.ensure_available():
			PlayGames.show_achievements()
		else:
			_toast("Achievements need Google Play Games"))
	_home.open_shop.connect(_open_shop)
	_home.open_shop_currency.connect(func() -> void: _open_shop_at("currency"))
	_home.open_howto.connect(_open_howto)
	_home.open_aim_assist.connect(_open_aim_assist)
	_home.watch_ad_coins.connect(_on_watch_ad_coins)
	_home.watch_ad_daily.connect(_on_watch_ad_daily)
	# v10-lucky: the Lucky Shot tile opens the free daily spin.
	_home.lucky_shot_chosen.connect(_show_lucky_shot)
	# v101-home: the chest icon on the home's right edge opens the
	# victory-chest screen on demand.
	_home.chests_chosen.connect(_show_chests)
	_home.adfree_chosen.connect(_show_adfree_popup)
	# v11 re-sign-in entry: sign out (saved session cleared) and show
	# the entry screen again, so the player can sign in again — with
	# the same Gmail (cloud profile restores) or a different one.
	_home.sign_out_requested.connect(_on_sign_out_requested)
	# v8.2 entries: the SAVE banner opens the link sheet (Google
	# attaches to the current anon user); the footer SIGN IN pill
	# mounts the entry screen for a returning Google player.
	_home.save_progress_requested.connect(_show_link_sheet)
	_home.sign_in_requested.connect(_on_sign_in_requested)
	# v11 coin loop: the OUT OF COINS banner's free bot match.
	_home.play_broke_bot.connect(_start_solo_direct)
	_home.invite_accept_chosen.connect(_on_invite_accept_chosen)
	_home.invite_send_chosen.connect(_on_invite_send_chosen)
	_home.group_invite_send_chosen.connect(_on_group_invite_send_chosen)
	_home.refresh()
	# Dec 23 v14.25: EVERY home show re-checks the ad warm-up
	# (settled-home delay + guards in _schedule_ads_preload;
	# cached/loading formats dedupe inside Ads).
	_schedule_ads_preload()
	# Dec 17 page lag: warm the next pages' heavy art on loader
	# threads while home is up (deduped; poll in _process).
	if _preload != null:
		# Dec 23 v14.25: idle-menu warming (see
		# _schedule_page_preload) — minimal warms only the
		# next-match set after ~10 s, other tiers pages +
		# equipped board/striker after ~5 s. Delayed + guarded,
		# never on the tap frame, never during entry/login.
		var home_ref := _home
		_schedule_page_preload(home_ref)
	# Dec 22: minimal-RAM phones render menus at 30 fps (half
	# the GPU/power draw); matches restore 60 in
	# _release_preload_for_match.
	Engine.max_fps = 30 # Jan1: home 30fps every tier, icons still move
	_log_memory("home")
	# v10.5 lazy Ads init (Dec 7): NO Ads init on home, ever. The
	# old deferred warm_up still ran MobileAds.initialize() — a
	# synchronous Play Services bind — right after home's first
	# frame, so on a low-RAM phone home could freeze the same way
	# the intro did (the Dec 7 crash). The SDK now starts only on
	# an explicit ad use (show_rewarded / maybe_show_interstitial
	# call initialize_sdk() first, idempotent). Dec 19 night: the
	# match/VS banners never start it either — that first native
	# call at match entry is the board-shown-then-closes suspect. The interstitial preload that warm_up did is
	# covered by the F12 load-on-demand path in
	# maybe_show_interstitial. No ads are shown before registration
	# either way (the v9 ad gate in ads.gd still applies).
	# v10 ads: no banner ads anywhere (policy) — the home screen shows
	# no banner; rewarded + interstitial only, as wired in ads.gd.
	# §11 presence: back on home = "online" (heartbeat goes out now).
	Friends.set_presence_status("online")
	# v9: ads warm up only now (after login, on the home screen) — never
	# before registration.
	# (warm_up is the deferred call above — not a second call here.)
	# Keep the cloud profile up to date (coins/XP change after matches
	# and ads). Silent no-op when there is no session yet.
	Accounts.sync_to_cloud()
	# Jan 1: a re-sign-in overlay that arrived while the player was
	# on a stage/match screen mounts now, on Home, where it belongs.
	if _entry_pending and (_launch_gate == null or not is_instance_valid(_launch_gate)):
		var notice := _pending_entry_notice
		_entry_pending = false
		_pending_entry_notice = ""
		_show_entry_with_notice(notice)
		return
	# v8.2: a sign-in/link that adopted a provider name already taken
	# by someone else left link_name_suggestion — open the name sheet
	# pre-filled with the suggested variant, so the player picks a
	# name now instead of playing nameless. Consumed once.
	if Accounts.link_name_suggestion != "":
		var suggestion := Accounts.link_name_suggestion
		Accounts.link_name_suggestion = ""
		_show_name_sheet(Callable(), suggestion)

# ------------------------------------------------------ invites (v7)
# Dec 18 FINAL same-stake rule (user 14:20-14:21): EVERY coin-stake
# match pairs exactly the same stake — invites included. Accepting
# mirrors the INVITER's stake exactly (no own-stake picker); if the
# balance cannot cover it, say so plainly and join nothing. Stakes
# lock only at match start, so cancelling costs nothing.

func _on_invite_accept_chosen(invite: Dictionary) -> void:
	# §11: accepting from anywhere clears the banner (if it was showing).
	_hide_invite_banner()
	var stake := maxi(0, int(invite.get("stake", 0)))
	if not Stakes.valid_stake(stake, Save.coins):
		_show_not_enough_coins(stake)
		return
	# F1: accept the Supabase row FIRST — until it flips to "accepted"
	# the inviter's group can never become ready and the match never
	# starts. Only join the server room on success. An already-accepted
	# invite (double tap / re-delivered row) skips the PATCH: the row
	# is already in the state we need, so it must not error the flow.
	if String(invite.get("status", "")) != "accepted":
		var res := await Friends.accept_invite(invite)
		if not bool(res.get("ok", false)):
			_toast(String(res.get("error", "Could not accept the invite.")))
			return
	print("[MATCH] INVITE_ACCEPT_SAME_STAKE group=%s stake=%s" % [
		String(invite.get("group_id", "")), str(stake)])
	_join_invite_room(String(invite.get("group_id", "")),
		String(invite.get("mode", "2p")), stake, false)

func _on_invite_send_chosen(player: Dictionary) -> void:
	_vs_cancelled_match_id = "" # a new invite flow supersedes an old VS cancel
	print("[MATCH] STAKE_PICKER_OPEN_REQUEST flow=invite_send to=%s" % String(player.get("display_name", "?")))
	_show_stake_picker(func(stake: int) -> void:
		print("[MATCH] STAKE_PICKER_CONFIRMED flow=invite_send to=%s stake=%s" % [String(player.get("display_name", "?")), str(stake)])
		var res := await Friends.send_invite(String(player.get("id", "")), String(player.get("display_name", "?")), stake)
		if bool(res.get("ok", false)):
			_toast("Invite sent to %s!" % String(player.get("display_name", "?")))
			# B3: discover the match from here on — the acceptor may
			# form it before the 10 s group poll fires.
			Net.start_match_discovery(String(res.get("group_id", "")), "2p")
		else:
			_toast(String(res.get("error", "Could not send the invite."))),
		"Invite %s to a 1 vs 1 match — enter your stake (any amount up to your balance). Your friend puts in exactly the same stake. Winner takes the pot." % String(player.get("display_name", "?")),
		"",
		func() -> void:
			print("[MATCH] STAKE_PICKER_CANCELLED flow=invite_send to=%s" % String(player.get("display_name", "?"))))

func _on_group_invite_send_chosen(players: Array) -> void:
	_vs_cancelled_match_id = "" # a new invite flow supersedes an old VS cancel
	# 3-player guard (v11): exactly 2 picks can never be a match.
	# The home UI disables the send button at 2 picks; this is the
	# last check before the stake picker, so a stale signal can never
	# send a 3-player group.
	if players.size() == 2:
		_toast("Matches are 2 players (invite 1 friend) or 4 players (invite 3 friends) — 3-player matches are not supported.")
		return
	print("[MATCH] STAKE_PICKER_OPEN_REQUEST flow=group_invite_send players=%d" % players.size())
	_show_stake_picker(func(stake: int) -> void:
		print("[MATCH] STAKE_PICKER_CONFIRMED flow=group_invite_send players=%d stake=%s" % [players.size(), str(stake)])
		var res := await Friends.send_group_invite(players, stake)
		if bool(res.get("ok", false)):
			_toast("4-player invite sent — the match starts when all accept!")
			# B3: discover the match from here on (see 2p above).
			Net.start_match_discovery(String(res.get("group_id", "")), "4p")
		else:
			_toast(String(res.get("error", "Could not send the invites."))),
		"Invite %d friends to a doubles match — enter your stake (any amount up to your balance). Everyone puts in exactly the same stake. The winning TEAM splits the pot." % players.size(),
		"",
		func() -> void:
			print("[MATCH] STAKE_PICKER_CANCELLED flow=group_invite_send players=%d" % players.size()))

func _on_invite_received(invite: Dictionary) -> void:
	_toast("New invite from %s!" % String(invite.get("from_name", "a friend")))
	if _home:
		_home.refresh()
	# §11 instant invite banner (top of screen): ACCEPT joins the
	# inviter's match directly. Shown only when no match is running —
	# mid-match invites stay in the invite box (the fallback).
	if _match == null and _invite_banner == null:
		_show_invite_banner(invite)

## §11: the instant invite banner at the TOP of the screen.
## "You have an invite — play together with <name>" + ACCEPT (joins
## directly via the normal accept flow) / LATER (dismisses; the invite
## stays in the invite box). One banner at a time; a newer invite
## replaces it.
func _show_invite_banner(invite: Dictionary) -> void:
	_hide_invite_banner()
	_invite_banner_invite = invite
	var banner := PanelContainer.new()
	banner.add_theme_stylebox_override("panel", UiKit.panel_style(UiKit.PANEL, UiKit.GOLD, 18, 2))
	banner.set_anchors_preset(Control.PRESET_TOP_WIDE)
	banner.offset_left = 16
	banner.offset_right = -16
	banner.offset_top = 12
	banner.offset_bottom = 168
	_invite_banner = banner
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	banner.add_child(box)
	var label := UiKit.body_label("You have an invite — play together with %s" % String(invite.get("from_name", "a friend")), 24)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(label)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	var accept := UiKit.gold_button("ACCEPT", 26)
	accept.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	accept.custom_minimum_size = Vector2(0, 64)
	accept.pressed.connect(func() -> void:
		var inv: Dictionary = _invite_banner_invite
		_hide_invite_banner()
		_on_invite_accept_chosen(inv))
	row.add_child(accept)
	var later := UiKit.dark_button("LATER", 24)
	later.custom_minimum_size = Vector2(0, 64)
	later.pressed.connect(_hide_invite_banner)
	row.add_child(later)
	add_child(banner)

func _hide_invite_banner() -> void:
	if _invite_banner != null:
		_invite_banner.queue_free()
		_invite_banner = null
	_invite_banner_invite = {}

func _on_group_ready(group_id: String, invites: Array) -> void:
	# Everyone accepted my invite — I join the room as the inviter
	# (seat 0) with the stake I chose when I sent it.
	var stake := 0
	var mode := "2p"
	if not invites.is_empty():
		stake = int(invites[0].get("stake", 0))
		mode = String(invites[0].get("mode", "2p"))
	_toast("Everyone accepted — starting the match!")
	_join_invite_room(group_id, mode, stake, true)

func _on_group_failed(group_id: String, reason: String) -> void:
	# The group is dead — no match can form for it, so the discovery
	# poll started when the invite was sent must stop too, or it
	# would poll matches forever for a dead group.
	Net.stop_match_discovery()
	_toast(reason)

func _join_invite_room(group_id: String, mode: String, stake: int, is_inviter: bool) -> void:
	_vs_cancelled_match_id = "" # joining an invite supersedes an old VS cancel
	# JOIN_INVITE_ENTER (2026-11-28): log every entry with the guard
	# state — the single most useful line for the next phone test is
	# the acceptor's last [MATCH] line, and this is where the invite
	# flow either starts or silently dies.
	var _match_open := _match != null and is_instance_valid(_match)
	print("[MATCH] JOIN_INVITE_ENTER group=%s mode=%s stake=%s is_inviter=%s lobby_active=%s match_open=%s" % [
		group_id, mode, str(stake), str(is_inviter), str(_lobby_active), str(_match_open)])
	# Already in a lobby / match (e.g. discovery found this match
	# first): joining again would start a second resolution loop whose
	# 180 s timeout could kill the live lobby — do nothing. NEVER
	# silent (2026-11-28): the old bare `return` hid the stall.
	if _lobby_active or _match_open:
		# Stale-flag self-heal: the flag says a lobby is open but the
		# panel is gone (a _clear() freed it without resetting the
		# flag) — reset and continue instead of blocking every later
		# invite forever. A live lobby panel means the return is
		# benign (the lobby is already open for this match).
		if _lobby_active and (_lobby_panel == null or not is_instance_valid(_lobby_panel)):
			print("[MATCH] INVITE_BLOCKED stale lobby flag — no live panel, resetting and continuing")
			_close_lobby()
		else:
			print("[MATCH] INVITE_BLOCKED lobby_active=%s match_open=%s — already in a lobby/match, not starting a second resolution loop" % [str(_lobby_active), str(_match_open)])
			_toast("You're already in a lobby — finish or cancel it first.")
			return
	# The invite-resolution loop supersedes the sender-side discovery
	# poll (it polls the same matches rows, plus the RPC) — stop the
	# discovery so only one poll loop runs.
	Net.stop_match_discovery()
	if group_id == "":
		_toast("That invite has no group — ask your friend to send it again.")
		return
	if not Stakes.valid_stake(stake, Save.coins):
		_show_not_enough_coins(stake)
		return
	_invite_group_id = group_id
	_invite_is_inviter = is_inviter
	_search_stake = stake
	_search_players = 4 if mode == "4p" else 2
	_search_table = Stakes.band_for_stake(stake)
	_search_elapsed = 0.0
	_search_widened = false
	_search_mode = "invite"
	_searching_active = true
	# Round 4 single-popup invariant: close any popup from an
	# earlier search FIRST. Creating a second popup without closing
	# the first orphaned it — the visible one froze at "0s" and its
	# CANCEL/X freed the hidden one (incident 2026-11-28 05:18).
	# _close_search_popup clears _searching_active/_search_mode, so
	# set them again right after.
	_close_search_popup()
	_close_vs() # a random VS search is superseded by the invite room
	_searching_active = true
	_search_mode = "invite"
	_searching = Control.new()
	UiKit.full_rect(_searching)
	_tag_search_popup(_searching)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.75)
	UiKit.full_rect(dim)
	_searching.add_child(dim)
	var pop: Dictionary = UiKit.popup_window("WAITING FOR PLAYERS", Vector2(560, 460))
	_searching.add_child(pop["dim"])
	var box: VBoxContainer = pop["box"]
	if _search_players == 4:
		_search_status = UiKit.body_label("Waiting for the other players… 0s\nThe match starts when everyone has joined.", 22)
	else:
		_search_status = UiKit.body_label("Waiting for the other player… 0s\nThe match starts when they join.", 22)
	box.add_child(_search_status)
	box.add_child(UiKit.body_label("Your stake ◉ %d — it is only taken when the match starts." % stake, 18))
	_search_bot_button = null # no BOT fallback for a friend invite
	var cancel := UiKit.dark_button("CANCEL", 24)
	# Dec 7 (boss): thin long buttons -> the Disc Pool size, 420x96 centred.
	cancel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	cancel.custom_minimum_size = Vector2(420, 96)
	cancel.pressed.connect(_cancel_search)
	box.add_child(cancel)
	pop["close"].pressed.connect(_cancel_search)
	if _home:
		_home.add_child(_searching)
	else:
		add_child(_searching)
	if Net.transport == NetClient.TRANSPORT_P2P:
		# v11 P2P: no server room — both sides resolve the match via
		# create_match_from_invites, then connect phone-to-phone.
		# Net emits `matched` when the connection is up (mesh, or
		# Broadcast relay when the WebRTC plugin did not load);
		# the lobby runs as usual. (v7: the old
		# `and NetClient.webrtc_available()` gate sent invites to
		# the dead legacy server on phones without the plugin.)
		print("[MATCH] INVITE_P2P_START group=%s mode=%s stake=%s is_inviter=%s" % [group_id, mode, str(stake), str(is_inviter)])
		Net.start_p2p_invite(group_id, Save.player_name, Save.level(), stake, mode, _search_table, is_inviter)
	elif Net.is_connected_to_server():
		# F13 Phase 2: send the Supabase identity with the invite join
		# so a verifying server can check the stake against the real
		# profile. Empty when not signed in (server falls back to
		# Phase 1 clamps / refuses when verification is enforced).
		Net.join_invite_room(group_id, Save.player_name, Save.level(), stake, mode, _search_table, is_inviter, Supabase.user_id, Supabase.access_token)
	else:
		# LEGACY ENet path (transport switch rollback): the frozen server.
		Net.connect_to_server(Save.online_host, NetClient.DEFAULT_PORT)

## Loading screen (2026-11-27, Buddhika's reference look): the same
## gold/red/wood artwork family as home and entry — wood photo
## background, the golden crown "BMS CARROM" logo block EXACTLY
## centred, a mini carrom board ABOVE it, and at the bottom the title
## with a gold progress bar that fills with REAL progress. The bar
## ALWAYS animates: set_progress() only sets a TARGET; the displayed
## bar climbs toward it at a fixed pace — a full 0 -> 1 takes
## MIN_VISIBLE_S (1.5 s) — so the player SEES the bar fill and only
## then enters. The old behaviour (set_progress jumped the bar
## instantly, so on a fast load it went straight to 100 in one go)
## is the bug Buddhika reported. The old teal screen with animated
## dots is gone. v101: the logo block is centred (it used to sit at
## the top of a full-height column) — the board + bar are arranged
## around it, sized from the real viewport in _ready().
class LoadingScreen:
	extends Control
	var _bar: ProgressBar
	var _status: Label
	var _tip_label: Label # v9 theme: rotating tip line under the bar
	var _tip_index := 0 # which UiKit.LOADING_TIPS entry is showing
	var _tip_t := 0.0 # seconds the current tip has been up
	var _logo_box: VBoxContainer # the centred logo block
	var _bottom: VBoxContainer # title + bar + status + tip, bottom-anchored
	var _target := 1.0 # where the bar is heading (set_progress sets this)
	var _shown := 0.0 # where the bar visibly is (animated toward _target)
	const MIN_VISIBLE_S := 1.5 # a full 0 -> 100 takes at least this long

	func _init(title_text: String, sub_text: String) -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		UiKit.full_rect(self)
		var bg := TextureRect.new()
		bg.texture = preload("res://art/bg_home_wood.jpg")
		bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bg.stretch_mode = TextureRect.STRETCH_SCALE
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UiKit.full_rect(bg)
		add_child(bg)
		# v12.8 (user Dec 15 night): NO board image on the loading
		# screen — the mini board at the top rendered as a big
		# white rectangle with pieces on his phone. Logo centred,
		# title + bar + status + tip below it, background only.
		# Title + gold progress bar + status (bottom).
		_bottom = VBoxContainer.new()
		_bottom.name = "BottomBar"
		_bottom.add_theme_constant_override("separation", 10)
		_bottom.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		_bottom.offset_left = 24
		_bottom.offset_right = -24
		_bottom.offset_top = -190
		_bottom.offset_bottom = -24
		_bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_bottom)
		var title := UiKit.title_label(title_text, 30)
		_bottom.add_child(title)
		_bar = ProgressBar.new()
		_bar.min_value = 0
		_bar.max_value = 100
		_bar.value = 0
		_bar.show_percentage = false
		_bar.custom_minimum_size = Vector2(0, 26)
		_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var bar_bg := StyleBoxFlat.new()
		bar_bg.bg_color = Color(0.10, 0.05, 0.03, 0.95)
		bar_bg.set_corner_radius_all(13)
		bar_bg.border_color = UiKit.GOLD
		bar_bg.set_border_width_all(2)
		var bar_fill := StyleBoxFlat.new()
		bar_fill.bg_color = UiKit.GOLD_LIGHT
		bar_fill.set_corner_radius_all(11)
		_bar.add_theme_stylebox_override("background", bar_bg)
		_bar.add_theme_stylebox_override("fill", bar_fill)
		_bottom.add_child(_bar)
		_status = UiKit.muted_label(sub_text, 18)
		_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_status.add_theme_color_override("font_color", Color(0.96, 0.95, 0.92))
		_bottom.add_child(_status)
		# v9 theme: rotating tip line under the bar (our own slider /
		# aim / queen-rule tips, a new one every few seconds — the
		# loading screen is on screen long enough to read one or two).
		_tip_label = UiKit.muted_label(UiKit.loading_tip(0), 18)
		_tip_label.name = "TipLabel"
		_tip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_tip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_tip_label.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
		_bottom.add_child(_tip_label)
		# Logo (centred): golden crown "BMS CARROM" + "PLAY & ENJOY".
		# 400x380 matches the logo's 1200x1140 aspect exactly.
		var logo_centre := CenterContainer.new()
		logo_centre.name = "LogoCentre"
		logo_centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UiKit.full_rect(logo_centre)
		add_child(logo_centre)
		_logo_box = VBoxContainer.new()
		_logo_box.name = "LogoBlock"
		_logo_box.add_theme_constant_override("separation", 10)
		_logo_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		logo_centre.add_child(_logo_box)
		var logo := TextureRect.new()
		logo.texture = preload("res://art/logo_carrom_loading.png")
		logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		logo.custom_minimum_size = Vector2(400, 380)
		logo.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_logo_box.add_child(logo)
		# v10 launch: the maker's name under the crown logo — the game
		# is BMS CARROM by BMS buddhika, on every launch screen.
		var brand := BmsBrand.brand_label(26)
		brand.name = "BrandLabel"
		_logo_box.add_child(brand)

	## Real progress target: 0.0 empty, 1.0 full. Clamped — never
	## over/under. The bar does NOT jump to it: _process animates the
	## displayed bar toward the target at the 1.5 s pace, so even a
	## fast load shows the fill happening.
	func set_progress(f: float) -> void:
		_target = clampf(f, 0.0, 1.0)
		if _shown > _target:
			_shown = _target
			_bar.value = _shown * 100.0

	## Snap the bar to an exact value at once (screenshot mode only:
	## captures the loading screen at 25 / 60 / 90 %). Never used by
	## the game itself — the real bar only ever animates.
	func snap_progress(f: float) -> void:
		_target = clampf(f, 0.0, 1.0)
		_shown = _target
		_bar.value = _shown * 100.0

	## True once the bar has visibly filled to 100.
	func is_full() -> bool:
		return _shown >= 1.0

	## Wait until the bar has visibly filled to 100 (the 1.5 s
	## minimum pace) — callers must not enter home/the board before
	## this, or the player never sees the fill.
	func await_full() -> void:
		while is_instance_valid(self) and _shown < 1.0:
			await get_tree().process_frame

	func set_status(text: String) -> void:
		_status.text = text

	func _process(delta: float) -> void:
		if _shown < _target:
			_shown = minf(_target, _shown + delta / MIN_VISIBLE_S)
			_bar.value = _shown * 100.0
		# v9 theme: rotate the tip line every few seconds.
		_tip_t += delta
		if _tip_t >= UiKit.TIP_ROTATE_S:
			_tip_t = 0.0
			_tip_index += 1
			if _tip_label != null:
				_tip_label.text = UiKit.loading_tip(_tip_index)

## v10 launch: show the animated intro and wait for it — it ends
## itself at 2.5 s or on tap. Capped at 4 s so a stuck intro can
## never block launch. The intro is freed here; the loading screen
## (_show_loading, with its _clear) takes over from a clean slate.
## v10.8: the boss's intro VIDEO (6 s cartoon logo, his own Flow
## video) plays FIRST when usable; the code-drawn intro is the
## fallback when the video file is missing or unusable. Video cap
## is 7 s (6 s clip + 1 s margin) so a stalled video can never
## block launch either.
func _show_intro() -> void:
	# Boss Dec 16 (corrected): splash = ONLY his new crown /
	# BMS CARROM / disc-into-pocket video (46c7f07a, 4.0 s,
	# tap skips), then straight home. No logo screen before
	# or after, no loading screen. If the video cannot load,
	# go straight home — never a logo fallback. Cap 5 s so a
	# stalled decode can never block launch.
	var video_intro = LaunchIntroVideoScript.new()
	if not video_intro.usable():
		video_intro.queue_free()
		return
	add_child(video_intro)
	var video_deadline := Time.get_ticks_msec() + 4000
	while is_instance_valid(video_intro) and not video_intro.is_finished() and Time.get_ticks_msec() < video_deadline:
		await get_tree().process_frame
	if is_instance_valid(video_intro):
		video_intro.queue_free()

## v10 launch (screenshot mode only): show the intro frozen at `t`
## seconds into its 2.5 s animation — never used by the game itself.
func _show_intro_frozen(t: float) -> void:
	var intro = LaunchIntroScript.new()
	add_child(intro)
	intro.frozen = true
	intro.snap_to(t)

## Show the loading screen (no timer — the caller drives what happens
## next). The screenshot mode uses this to capture the screen itself.
func _show_loading(title_text: String, sub_text: String) -> void:
	_clear()
	_loading = LoadingScreen.new(title_text, sub_text)
	add_child(_loading)

## Show the loading screen, wait until the bar has visibly filled
## (~1.5 s), then run `then`. Tap -> loading -> board: a short
## pause, not a choice — and the player sees the fill, not a flash.
func _show_loading_then(title_text: String, sub_text: String, then: Callable) -> void:
	_show_loading(title_text, sub_text)
	var token := _loading
	await _loading.await_full()
	if _loading != token or not is_instance_valid(token):
		return # the screen went away meanwhile — do not start the match
	_loading = null
	then.call()

## v12.8 (user Dec 15 night): BOT on home -> Easy/Hard choice
## screen (no stage/city cards, no entry fee), choosing enters
## the bot match at once. Easy = CarromAI difficulty 0. Hard =
## difficulty 3 (Advanced: ghost-ball aim, queen chase + cover,
## bank shots, striker safety; Dec 17 calibrated strong but
## beatable) so Hard is genuinely hard,
## while the HUD still plainly reads BOT (Hard). Back -> Home.
func _show_bot_choice() -> void:
	_clear()
	if not await _await_transition():
		return
	var choice := BotChoiceScreen.new()
	add_child(choice)
	choice.go_back.connect(_show_home)
	choice.easy_chosen.connect(func() -> void: _start_solo(0, "classic", true))
	choice.hard_chosen.connect(func() -> void: _start_solo(3, "classic", true))

func _start_solo(difficulty: int, game_mode: String = "classic", keep_difficulty: bool = false) -> void:
	_release_preload_for_match() # Dec 20: free page art before the match build peaks
	_clear()
	# Dec 22 crash audit: _clear() only queue_free()s the old
	# screen — building the next one in the same call peaked at
	# old screen + new screen textures together, every entry.
	# One frame lets the old screen actually free first; the
	# veil covers the gap. Abort if a newer transition won.
	var gen := _screen_gen
	await get_tree().process_frame
	if gen != _screen_gen or not is_inside_tree():
		return
	# F2 layer 1: configure BEFORE add_child — _ready() reads
	# player_count/mode/_breaker_override, so setup() must run first.
	_match = MatchScreen.new()
	# Dec 15 v126: Bot mode plainly shows BOT. Difficulty 3+ is
	# the Hard choice's real strength — still labelled BOT (Hard).
	var names := ["BOT", "BOT", "BOT", "BOT", "BOT", "BOT"] # Dec 16 (user): top shows BOT only, no name
	var diff := clampi(difficulty, 0, names.size() - 1)
	# Dec 22 (user): first ~5 bot matches very easy — random
	# solo/disc-pool practice caps at Easy; an explicit BOT
	# Easy/Hard choice (keep_difficulty) is the player's own
	# pick and is never overridden.
	if not keep_difficulty and Save.bot_matches_played < 5:
		diff = 0
	_match.setup("solo", diff, 0, names[diff], diff + 1, null, -1, 0, 0, false, false, game_mode)
	add_child(_match)
	_match.exit_to_home.connect(_on_match_exit_to_home)
	# v10 Disc Pool: rematch keeps the game mode it started in.
	# v12.8: a chosen Easy/Hard rematches at the SAME strength —
	# never silently re-rolled to a random difficulty.
	var gm := game_mode
	if keep_difficulty:
		_match.rematch_requested.connect(func() -> void: _start_solo(diff, gm, true))
	else:
		_match.rematch_requested.connect(func() -> void: _start_solo(randi_range(0, 2), gm))

## v10 direct Disc Pool solo: a random bot (Easy / Medium / Hard),
## free, no coins — the Disc Pool rules against a bot, playable alone.
func _start_solo_discpool_direct() -> void:
	_show_loading_then("GETTING READY", "Disc Pool — free practice vs a random bot. Pot all your pucks to win.", func() -> void:
		_start_solo(randi_range(0, 2), "discpool"))

## v10 direct Solo: no difficulty choice — a random bot (Easy / Medium /
## Hard), free, no coins, as before. Tap -> loading -> board.
func _start_solo_direct() -> void:
	_show_loading_then("GETTING READY", "Solo — free practice vs a random bot.", func() -> void:
		_start_solo(randi_range(0, 2)))

# ---------------------------------------------------------- mode choice (v3, v10 direct play)

func _open_mode_choice() -> void:
	# Dec 15 16:28 (user): the duplicate Play page is REMOVED —
	# home modes go direct (BOT / 2 PLAYERS / 4 PLAYERS /
	# FREESTYLE, plus WORLD TOUR / NEARBY / SEARCH FRIEND /
	# SAME LEVEL in home's lower space). This name survives
	# only as the VS-back / legacy fallback, and it now lands
	# on HOME, never on a Play page. No navigation anywhere
	# opens PlayMenuScreen any more.
	_show_home()

## World Tour: the stage-select screen first (v10-tourpass). The
## stage's entry fee becomes the stake — no separate stake picker
## any more on this path (the fee IS the stake, and the bot mirrors
## it, so the pot is 2x the fee). Home WORLD TOUR button.
## Dec 12 stage carousel: mode tap -> swipe cards -> entry fee is stake.
func _show_stage_carousel(mode: String, players: int = 2) -> void:
	_clear()
	# Dec 22 crash audit: _clear() only queue_free()s the old
	# screen — building the next one in the same call peaked at
	# old screen + new screen textures together, every entry.
	# One frame lets the old screen actually free first; the
	# veil covers the gap. Abort if a newer transition won.
	var gen := _screen_gen
	await get_tree().process_frame
	if gen != _screen_gen or not is_inside_tree():
		return
	var car = preload("res://scripts/stage_carousel.gd").new()
	car.mode_name = "Disc Pool" if mode == "discpool" else ("Freestyle" if mode == "freestyle" else "Carrom")
	car.pieces = 6 if mode == "discpool" else 9
	car.players = players # Dec 16 stage cards: 2P and 4P both slide here
	car.freestyle = mode == "freestyle" # Dec 21 alternating 2P/4P cards
	add_child(car)
	car.closed.connect(_show_home)
	car.stage_chosen.connect(func(_id, entry_fee, _reward, card_players) -> void:
		if Save.coins < entry_fee:
			_show_not_enough_coins(entry_fee)
			return
		# Dec 21 (user): Freestyle is a real staked match like
		# every other mode — the card's player count (2P/4P) and
		# entry go into matchmaking: 10 s real same-stake search,
		# then disguised bots fill empty seats, turn rightward,
		# 4P pot splits between the winning pair.
		var pl: int = int(card_players) if mode == "freestyle" else players
		_ensure_online_identity_and_name(pl, func() -> void:
			_start_matchmaking(entry_fee, "", pl, false, false, mode)))

func _on_tour_chosen() -> void:
	_show_tour_stage_select()

## v10-tourpass: mount the stage-select screen. A chosen stage is
## entry-checked (locked / broke refuses with a toast, on the
## screen), then starts the tour match with the fee as the stake.
func _show_tour_stage_select() -> void:
	_clear()
	if not await _await_transition():
		return
	_tour_stage_screen = TourStageSelectScreen.new()
	add_child(_tour_stage_screen)
	_tour_stage_screen.stage_chosen.connect(_on_tour_stage_chosen)
	_tour_stage_screen.go_back.connect(_show_home)

func _on_tour_stage_chosen(stage: Dictionary) -> void:
	var check: Dictionary = TourStages.entry_check(stage, Save.level(), Save.tour_wins, Save.coins)
	if not bool(check.get("ok", false)):
		_toast(String(check.get("reason", "That stage is locked.")))
		return
	_start_tour_random(int(check.get("fee", 0)), String(stage.get("id", "")))

## v10-tourpass: mount the BMS Pass screen (FREE track only).
func _show_bms_pass() -> void:
	_clear()
	if not await _await_transition():
		return
	_bms_pass_screen = BmsPassScreen.new()
	add_child(_bms_pass_screen)
	_bms_pass_screen.go_back.connect(_show_home)

## 2026-11-28 Play-screen redesign (user): 2 PLAYERS / 4 PLAYERS
## auto-connect — tap and the player is queued into random
## matchmaking (find_match via _start_matchmaking: "FINDING
## OPPONENT" popup, CANCEL leaves the queue). No invites from these
## buttons. v8.5 fault 5: the stake picker comes FIRST — the player
## chooses ANY stake up to their balance (0 = friendly) and the
## search pairs ONLY with players who staked the EXACT same amount
## (equal-stake rule, user 2026-12-02). The old silent AUTO_STAKE
## 100 is gone: no match ever starts on a stake the player did not
## choose. Cancelling the picker starts nothing. A broke player gets
## the broke panel, same as the old ONLINE path.
func _on_play_two_players() -> void:
	_start_auto_match(2)

func _on_play_four_players() -> void:
	_start_auto_match(4)

## v10 Disc Pool (home tile): two ways in — PLAY ONLINE (stake
## picker -> VS search with the Disc Pool label) or PRACTICE VS BOT
## (free, no coins, same rules, playable alone).
func _on_discpool_chosen() -> void:
	var pop: Dictionary = UiKit.popup_window("DISC POOL", Vector2(560, 460))
	add_child(pop["dim"])
	var box: VBoxContainer = pop["box"]
	box.add_child(UiKit.body_label("Pot all your pucks to win — no queen. 4 pucks a side in 1 vs 1.", 20))
	var online := UiKit.gold_button("PLAY ONLINE", 24)
	# User 2026-12-07: the mode buttons were too long (full-width) and
	# too thin — shorter (centred, 420 wide) and thicker (96 tall).
	online.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	online.custom_minimum_size = Vector2(420, 96)
	online.pressed.connect(func() -> void:
		UiKit.close_popup(pop["dim"])
		_start_discpool_online())
	box.add_child(online)
	box.add_child(UiKit.muted_label("Staked match — winner takes the pot.", 16))
	var bot := UiKit.dark_button("PRACTICE VS BOT — FREE", 22)
	bot.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	bot.custom_minimum_size = Vector2(420, 96)
	bot.pressed.connect(func() -> void:
		UiKit.close_popup(pop["dim"])
		_start_solo_discpool_direct())
	box.add_child(bot)
	box.add_child(UiKit.muted_label("Free practice vs a random bot — no coins needed.", 16))
	pop["close"].pressed.connect(func() -> void: UiKit.close_popup(pop["dim"]))

## v10 Disc Pool online: same gate + stake picker as the Classic
## 1 vs 1 search, then the same matchmaking — only the game-mode
## flag differs (see _start_matchmaking).
func _start_discpool_online() -> void:
	if CoinLoop.is_broke(Save.coins):
		_show_broke_panel("online")
		return
	_ensure_online_identity_and_name(2, func() -> void:
		_show_stake_picker(func(stake: int) -> void:
			_start_matchmaking(stake, "", 2, false, false, "discpool"),
			"Disc Pool — 2 players, 1 vs 1. Pot all your pucks to win — no queen. Winner takes the pot (both stakes).",
			"DISC POOL — CHOOSE YOUR STAKE"))

func _start_auto_match(players: int, widen: bool = false, strict: bool = false) -> void:
	if CoinLoop.is_broke(Save.coins):
		_show_broke_panel("online")
		return
	# v8.5 fault 5: the identity gate runs BEFORE the picker — a
	# player with no identity, or offline, gets the name sheet /
	# offline toast FIRST, never a stake picker for a match they
	# cannot start. (The gate also still runs inside
	# _start_matchmaking after the picker confirms — a no-op once
	# identity + name exist.)
	_ensure_online_identity_and_name(players, func() -> void:
		var mode_text := "4 players — doubles" if players == 4 else "2 players — 1 vs 1"
		var pot_text := "The winning TEAM splits the pot (all four stakes)." if players == 4 else "Winner takes the pot (both stakes)."
		_show_stake_picker(func(stake: int) -> void:
			_start_matchmaking(stake, "", players, widen, strict),
			"%s — enter YOUR stake (any amount up to your balance). Your opponent puts in exactly the same stake. %s" % [mode_text, pot_text],
			"%s — CHOOSE YOUR STAKE" % ("4 PLAYERS" if players == 4 else "2 PLAYERS")))

## SEARCH FRIEND (home lower row, Dec 15; was the Play screen,
## user 2026-11-28) — the Friends page with its search bar, so
## the player can search by name and challenge/invite. The old
## route called _home.open_invite_box(), which the palace home
## (home_dec11.gd) does not have — that was a dead/crashing
## route; the Friends page is the search surface now. The
## 2P/4P auto-connect buttons never touch this.
func _open_friends_invite() -> void:
	# v8.2: inviting a friend is an online action — it needs an
	# identity and a claimed name first (the invite carries the
	# player's name). The gate opens the name sheet when needed and
	# runs the open only once the name is claimed.
	_ensure_online_identity_and_name(2, func() -> void:
		_open_friends_page())

## Dec 18 (user): World Tour is matchmaking like every other
## mode — NO instant match, NO straight-to-board, NO BOT tag.
## Tapping a stage searches for a REAL player first (same queue,
## exact same stake = the stage fee, VS screen with the stage
## badge) for a full 10 seconds; only then does a disguised bot
## fill the seat (claimed identity, name only, random BIG level
## with a big paid disc — every tour fee is high stake, Dec 18
## corrected rule). Cancelling
## the search costs nothing: the stake locks only at board open.
func _start_tour_random(stake: int, stage_id: String = "") -> void:
	if not Stakes.valid_stake(stake, Save.coins):
		_show_not_enough_coins(stake)
		return
	_last_tour_stake = stake
	_last_tour_stage = stage_id
	_start_matchmaking(stake, "", 2, false, false, "classic", stage_id)

## Board half of a tour match against the disguised fallback bot
## (also the demo/shot entry — no player button calls this
## directly; the player entry is _start_tour_random's search).
## Name only, never BOT: the identity carries is_matchmaking_bot,
## so HUD / win / lose / profile treat it as an online opponent
## while the stage badge + tour-win recording stay. Stake locked
## at match start; the bot mirrors it, pot = 2x the fee.
func _start_tour_board(bot: Dictionary, stake: int, stage_id: String = "") -> void:
	_release_preload_for_match() # Dec 20: free page art before the match build peaks
	_clear()
	# Dec 22 crash audit: _clear() only queue_free()s the old
	# screen — building the next one in the same call peaked at
	# old screen + new screen textures together, every entry.
	# One frame lets the old screen actually free first; the
	# veil covers the gap. Abort if a newer transition won.
	var gen := _screen_gen
	await get_tree().process_frame
	if gen != _screen_gen or not is_inside_tree():
		return
	# F2 layer 1: configure BEFORE add_child (see _start_solo).
	_match = MatchScreen.new()
	var opp_stake := WorldTour.mirror_stake(stake)
	var level := int(bot.get("level", 1))
	var identity: Dictionary = bot.get("identity", {})
	if identity.is_empty():
		identity = {"name": String(bot.get("name", "Player")),
			"level": level,
			"xp": (level - 1) * Save.XP_PER_LEVEL + 120,
			"difficulty": int(bot.get("skill", 3)),
			"is_matchmaking_bot": true}
	_match.setup("tour", int(identity.get("difficulty", bot.get("skill", 3))),
		Stakes.band_for_stake(stake), String(identity.get("name", bot.get("name", "Player"))),
		int(identity.get("level", level)), null,
		int(identity.get("breaker", bot.get("breaker", -1))), stake, opp_stake,
		false, false, "classic", identity)
	if stage_id != "":
		_match.set_tour_stage(stage_id)
	_match.pot_from_pairing = stake + opp_stake
	add_child(_match)
	_match.exit_to_home.connect(_on_match_exit_to_home)
	# Rematch: same stake, same stage — and the same 10 s real
	# search first, never an instant bot.
	_match.rematch_requested.connect(func() -> void:
		_release_claimed_bot()
		_start_tour_random(_last_tour_stake, _last_tour_stage))

## Stake picker (v5): before an online match the player chooses ANY
## stake up to their balance — no fixed tables any more. Then (v6) they
## choose 2 players (1 vs 1) or 4 players (doubles, 2 vs 2).
func _show_online_stake() -> void:
	# v11 coin loop: a broke player tapping ONLINE is routed to the
	# broke panel (bot match + ad + friendly 0-stake) instead of a
	# stake picker they cannot use — the loop back to matchmaking.
	if CoinLoop.is_broke(Save.coins):
		_show_broke_panel("online")
		return
	_show_stake_picker(func(stake: int) -> void: _show_online_players(stake))

## v11 coin loop — the broke-state entry point. One panel, three ways
## back: a free bot match (solo pays zero, always open), a rewarded ad
## paying the normal ladder (first ad +150 — always covers MIN_STAKE),
## or a friendly 0-stake match. When the daily ad cap is already
## reached the ad button is replaced by the daily-bonus ad if it is
## still claimable (it pays even at the cap); otherwise the panel says
## so honestly and the free options stay open. `return_to` is where the
## player goes after the ad pays ("online" = back to the stake picker).
func _show_broke_panel(return_to: String) -> void:
	var parent: Control = _home if _home else self
	var plan := CoinLoop.recovery_plan(Save.coins, Save.ad_count_today, Save.ad_coins_today, Save.can_claim_daily(), Save.daily_bonus_amount())
	var pop: Dictionary = UiKit.popup_window("OUT OF COINS", Vector2(580, 620))
	parent.add_child(pop["dim"])
	var box: VBoxContainer = pop["box"]
	box.add_child(UiKit.body_label("You're out of coins — but you're never stuck. Play a free bot match, or watch a short ad to earn coins and get back into staked matches.", 20))
	if not bool(plan.get("can_recover_today", false)):
		box.add_child(UiKit.body_label(String(plan.get("blocked_reason", "")), 18))
	var bot := UiKit.gold_button("PLAY vs BOT — FREE", 24)
	# Same as the Disc Pool popup (user 2026-12-07): shorter
	# (centred, 420 wide) and thicker (96 tall), not full-width.
	bot.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	bot.custom_minimum_size = Vector2(420, 96)
	bot.pressed.connect(func() -> void:
		UiKit.close_popup(pop["dim"])
		_start_solo_direct())
	box.add_child(bot)
	box.add_child(UiKit.muted_label("Free practice vs a random bot — no coins needed. The win screen lets you watch an ad to earn coins.", 16))
	if bool(plan.get("via_daily_bonus", false)):
		var daily := UiKit.gold_button("DAILY BONUS %s — WATCH AD" % Save.daily_bonus_text(), 24)
		# Dec 7 (boss): thin long buttons -> the Disc Pool size, 420x96 centred.
		daily.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		daily.custom_minimum_size = Vector2(420, 96)
		daily.pressed.connect(func() -> void:
			UiKit.close_popup(pop["dim"])
			_coin_loop_return = return_to
			Ads.show_rewarded("daily_bonus"))
		box.add_child(daily)
	elif bool(plan.get("can_recover_today", false)):
		var reward := CoinLoop.next_ad_reward(Save.ad_count_today, Save.ad_coins_today)
		var watch := UiKit.gold_button("WATCH AD  (+%d COINS)" % reward, 24)
		# Dec 7 (boss): thin long buttons -> the Disc Pool size, 420x96 centred.
		watch.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		watch.custom_minimum_size = Vector2(420, 96)
		watch.pressed.connect(func() -> void:
			UiKit.close_popup(pop["dim"])
			_coin_loop_return = return_to
			Ads.show_rewarded(CoinLoop.BROKE_REASON))
		box.add_child(watch)
		box.add_child(UiKit.muted_label("Today: ◉ %d / %d coins from ads" % [Save.ad_coins_today, Save.DAILY_AD_COIN_CAP], 18))
	var friendly := UiKit.dark_button("FRIENDLY MATCH — 0 STAKE", 22)
	# Dec 7 (boss): thin long buttons -> the Disc Pool size, 420x96 centred.
	friendly.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	friendly.custom_minimum_size = Vector2(420, 96)
	friendly.pressed.connect(func() -> void:
		UiKit.close_popup(pop["dim"])
		_show_online_players(0))
	box.add_child(friendly)
	box.add_child(UiKit.muted_label("A friendly online match costs nothing — no coins won or lost.", 16))
	pop["close"].pressed.connect(func() -> void: UiKit.close_popup(pop["dim"]))

func _show_online_players(stake: int) -> void:
	# §11 online lobby: after the stake, the player sees who is online
	# (radar + live list) and either invites someone or taps a big
	# RANDOM button for worldwide queue matchmaking. The old 2P/4P
	# popup is replaced by this screen — its two RANDOM buttons keep
	# the same "2 PLAYERS" / "4 PLAYERS" labels, so the flow (stake →
	# choose → search popup) is unchanged for the player.
	_open_online_lobby(stake)

## §11: open the online lobby screen (radar + live player list +
## random buttons) as an overlay. The stake is already chosen; invites
## sent from here use it (no second stake picker).
func _open_online_lobby(stake: int) -> void:
	_close_online_lobby()
	_online_lobby_stake = stake
	_online_lobby = OnlinePlayerLobby.new(stake)
	_online_lobby.random_chosen.connect(_on_online_lobby_random)
	_online_lobby.invite_chosen.connect(_on_online_lobby_invite)
	_online_lobby.group_invite_chosen.connect(_on_online_lobby_group_invite)
	_online_lobby.refresh_requested.connect(_on_online_lobby_refresh)
	_online_lobby.go_back.connect(_close_online_lobby)
	add_child(_online_lobby)

func _close_online_lobby() -> void:
	if _online_lobby != null:
		_online_lobby.queue_free()
		_online_lobby = null

func _on_online_lobby_random(players: int) -> void:
	var stake := _online_lobby_stake
	_close_online_lobby()
	_start_matchmaking(stake, "", players)

## 2p invite from the lobby (one tap): the lobby stake is used, so
## there is no second stake picker — the invite goes out immediately.
func _on_online_lobby_invite(player: Dictionary) -> void:
	var res := await Friends.send_invite(String(player.get("id", "")), String(player.get("display_name", "?")), _online_lobby_stake)
	if bool(res.get("ok", false)):
		_toast("Invite sent to %s!" % String(player.get("display_name", "?")))
		# B3: discover the match from here on (see _on_invite_send_chosen).
		Net.start_match_discovery(String(res.get("group_id", "")), "2p")
	else:
		_toast(String(res.get("error", "Could not send the invite.")))

## 4p invite from the lobby: same stake, same 3-player guard as the
## home box (exactly 2 picks can never send — the lobby button is
## disabled at 2, this is the last check).
func _on_online_lobby_group_invite(players: Array) -> void:
	if players.size() == 2:
		_toast("Matches are 2 players (invite 1 friend) or 4 players (invite 3 friends) — 3-player matches are not supported.")
		return
	var res := await Friends.send_group_invite(players, _online_lobby_stake)
	if bool(res.get("ok", false)):
		_toast("4-player invite sent — the match starts when all accept!")
		# B3: discover the match from here on (see _on_invite_send_chosen).
		Net.start_match_discovery(String(res.get("group_id", "")), "4p")
	else:
		_toast(String(res.get("error", "Could not send the invites.")))

func _on_online_lobby_refresh() -> void:
	if _online_lobby == null:
		return
	# No signed-in session (tests / logged-out): the lobby shows the
	# empty state and the random buttons still work.
	if not Supabase.configured or Supabase.user_id == "":
		# A saved session that failed to refresh is NOT a silent empty
		# list — the lobby says "sign in again" (v11 session persistence).
		if Accounts.session_needs_sign_in():
			_online_lobby.set_session_expired()
		else:
			_online_lobby.set_players([])
		return
	var res := await Friends.list_online_players()
	if _online_lobby == null:
		return
	if bool(res.get("ok", false)):
		_online_lobby.set_players(res.get("players", []))
	else:
		_online_lobby.set_players(Friends.online_players)

## The same picker with a caller-chosen continuation + intro note, so
## the LAN flows (host/join) can reuse it with their own wording.
## `title` overrides the picker's title (World Tour uses its own).
func _show_stake_picker(on_confirm: Callable, note: String = "", title: String = "", on_cancel: Callable = Callable()) -> void:
	var parent: Control = _home if _home else self
	var pop := UiKit.stake_picker(Save.coins, on_confirm, note, title) if title != "" else UiKit.stake_picker(Save.coins, on_confirm, note)
	# STAKE_PICKER_CANCELLED (2026-11-28): the picker's X dismisses it
	# WITHOUT calling on_confirm — the old code never logged that, so
	# an abandoned picker looked exactly like a stalled join. The
	# close button's own handler (inside UiKit.stake_picker) frees the
	# popup; this second handler only logs + runs the caller's cancel.
	pop["close"].pressed.connect(func() -> void:
		print("[MATCH] STAKE_PICKER_CANCELLED")
		if on_cancel.is_valid():
			on_cancel.call())
	parent.add_child(pop["dim"])

# ------------------------------------------------------- nearby (v6, LAN)

func _open_nearby() -> void:
	_clear()
	if not await _await_transition():
		return
	_nearby = NearbyScreen.new()
	add_child(_nearby)
	_nearby.host_chosen.connect(func() -> void: _show_stake_picker(func(s: int) -> void: _start_lan_host(s), "Same-Wi-Fi match — the other phone joins from the NEARBY screen and must put in exactly the same stake as you. Winner takes the pot."))
	_nearby.join_chosen.connect(func() -> void: _show_stake_picker(func(s: int) -> void: _start_lan_join(s), "Same-Wi-Fi match — find a phone on your Wi-Fi that is hosting. Put in exactly the same stake as the host — different stakes never pair. Winner takes the pot."))
	_nearby.go_back.connect(_show_home)

func _start_lan_host(stake: int) -> void:
	if not Stakes.valid_stake(stake, Save.coins):
		_show_not_enough_coins(stake)
		return
	_search_stake = stake
	_search_table = Stakes.band_for_stake(stake)
	_search_elapsed = 0.0
	_search_widened = false
	_search_mode = "host"
	_searching_active = true
	_searching = Control.new()
	UiKit.full_rect(_searching)
	_tag_search_popup(_searching)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.75)
	UiKit.full_rect(dim)
	_searching.add_child(dim)
	var pop: Dictionary = UiKit.popup_window("HOSTING ON WI-FI", Vector2(560, 520))
	_searching.add_child(pop["dim"])
	var box: VBoxContainer = pop["box"]
	_search_status = UiKit.body_label("Hosting on Wi-Fi… 0s\nWaiting for a nearby player…", 22)
	box.add_child(_search_status)
	var ips := NetClient.lan_local_ips()
	var ip_text := ", ".join(ips) if not ips.is_empty() else "—"
	box.add_child(UiKit.body_label("Your Wi-Fi address: %s\nThe other phone taps NEARBY → JOIN." % ip_text, 18))
	box.add_child(UiKit.body_label("Your stake ◉ %d — winner takes the pot (your stake + opponent's stake)." % stake, 18))
	box.add_child(UiKit.muted_label("Both phones must be on the same Wi-Fi.", 17))
	_search_bot_button = null # no BOT fallback while hosting
	var cancel := UiKit.dark_button("CANCEL", 24)
	# Dec 7 (boss): thin long buttons -> the Disc Pool size, 420x96 centred.
	cancel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	cancel.custom_minimum_size = Vector2(420, 96)
	cancel.pressed.connect(_cancel_search)
	box.add_child(cancel)
	pop["close"].pressed.connect(_cancel_search)
	add_child(_searching)
	Net.start_host(Save.player_name, Save.level(), _search_table, stake)

func _start_lan_join(stake: int) -> void:
	if not Stakes.valid_stake(stake, Save.coins):
		_show_not_enough_coins(stake)
		return
	_search_stake = stake
	_search_table = Stakes.band_for_stake(stake)
	_search_elapsed = 0.0
	_search_widened = false
	_search_mode = "join"
	_searching_active = true
	_lan_found_buttons.clear()
	_searching = Control.new()
	UiKit.full_rect(_searching)
	_tag_search_popup(_searching)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.75)
	UiKit.full_rect(dim)
	_searching.add_child(dim)
	var pop: Dictionary = UiKit.popup_window("NEARBY PLAYERS", Vector2(560, 560))
	_searching.add_child(pop["dim"])
	var box: VBoxContainer = pop["box"]
	_search_status = UiKit.body_label("Listening for nearby hosts… 0s\nMake sure the other phone taps NEARBY → HOST.", 22)
	box.add_child(_search_status)
	_lan_hosts_box = VBoxContainer.new()
	_lan_hosts_box.add_theme_constant_override("separation", 8)
	box.add_child(_lan_hosts_box)
	box.add_child(UiKit.muted_label("Or type the host's Wi-Fi address:", 17))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	var edit := LineEdit.new()
	edit.placeholder_text = "e.g. 192.168.1.5"
	edit.add_theme_font_size_override("font_size", 22)
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	edit.custom_minimum_size = Vector2(0, 56)
	row.add_child(edit)
	var go := UiKit.dark_button("CONNECT", 22)
	go.pressed.connect(func() -> void:
		var ip := edit.text.strip_edges()
		if ip != "":
			_join_lan_host(ip))
	row.add_child(go)
	_search_bot_button = null # no BOT fallback while discovering
	var cancel := UiKit.dark_button("CANCEL", 24)
	cancel.pressed.connect(_cancel_search)
	box.add_child(cancel)
	pop["close"].pressed.connect(_cancel_search)
	add_child(_searching)
	Net.start_discovery()

func _on_lan_host_found(host: Dictionary) -> void:
	if _searching == null or _search_mode != "join" or _lan_hosts_box == null:
		return
	var ip := String(host["ip"])
	if _lan_found_buttons.has(ip):
		return
	var b := UiKit.dark_button("%s — %s" % [String(host["name"]), ip], 22)
	_lan_hosts_box.add_child(b)
	_lan_found_buttons[ip] = b
	b.pressed.connect(func() -> void: _join_lan_host(ip))

func _on_lan_discovery_failed(message: String) -> void:
	_toast(message)

## Join a discovered (or manually typed) LAN host: stop discovering and
## run the normal search flow against that IP.
func _join_lan_host(ip: String) -> void:
	Net.stop_discovery()
	if _searching:
		_searching.queue_free()
		_searching = null
	_searching_active = false
	_search_mode = ""
	_start_matchmaking(_search_stake, ip)

func _open_shop_at(tab: String) -> void:
	_clear()
	if not await _await_transition():
		return
	var shop = preload("res://scripts/shop_dec12.gd").new()
	shop.start_tab = tab
	add_child(shop)
	shop.closed.connect(_show_home)

## v10: the Equipment screen (Strikers / Pucks / Trails / Pockets).
func _open_equipment() -> void:
	_clear()
	if not await _await_transition():
		return
	_equipment = preload("res://scripts/equipment_dec12.gd").new()
	add_child(_equipment)
	_equipment.closed.connect(_show_home)

## Dec 14 night: Friends page (search + Invite Friends); the
## invite flow itself stays in _open_friends_invite.
func _open_friends_page() -> void:
	_clear()
	if not await _await_transition():
		return
	var page = preload("res://scripts/friends_dec13.gd").new()
	add_child(page)
	page.closed.connect(_show_home)
	page.invite_requested.connect(_open_friends_invite)
	# Dec 17 fix6: PLAY challenges the TAPPED player — stake picker
	# naming them, invite sent to their id (was: player discarded,
	# generic invite box reopened).
	page.challenge_requested.connect(func(player) -> void:
		_ensure_online_identity_and_name(2, func() -> void:
			_on_invite_send_chosen(player)))
	page.invite_accept_requested.connect(_on_invite_accept_chosen)

## Dec 14 night: Leaderboard page; Play Games rankings stay behind
## its button (lazy init, never at startup).
func _open_leaderboard_page() -> void:
	_clear()
	if not await _await_transition():
		return
	var page = preload("res://scripts/leaderboard_dec13.gd").new()
	add_child(page)
	page.closed.connect(_show_home)
	page.play_games_requested.connect(func() -> void:
		if PlayGames.ensure_available():
			PlayGames.show_leaderboard()
		else:
			_toast("Leaderboard needs Google Play Games"))

func _open_shop() -> void:
	_open_shop_at("boards")

func _open_howto() -> void:
	if _home:
		var h := HowToScreen.show_on(_home)
		h.closed.connect(func() -> void: _home.refresh())

func _open_aim_assist() -> void:
	var parent: Control = _home if _home else self
	# Dec 7 (boss): buttons now 96 tall (was 72/68), so the popup grows
	# 520 -> 580 to fit them.
	var pop: Dictionary = UiKit.popup_window("AIM-ASSIST — EASY MODE", Vector2(580, 580))
	parent.add_child(pop["dim"])
	var box: VBoxContainer = pop["box"]
	if Save.aim_assist_active():
		var left := Save.aim_assist_remaining_sec()
		box.add_child(UiKit.body_label("ACTIVE — %02d:%02d left.\nExact aim line + pocket glow + 5 extra seconds per shot. Buying or watching again extends it (max 3 hours)." % [left / 60, left % 60], 22))
	else:
		box.add_child(UiKit.body_label("For 1 hour: a longer, exact aim line (with 1 cushion bounce), a glowing pocket when lined up, and +5 s per shot. It never auto-aims — you still take the shot.", 22))
	var buy := UiKit.gold_button("BUY 1 HOUR — ◉ 2,000", 24)
	# Dec 7 (boss): thin long buttons -> the Disc Pool size, 420x96 centred.
	buy.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	buy.custom_minimum_size = Vector2(420, 96)
	buy.pressed.connect(func() -> void:
		if Save.spend_coins(AdsConfig.AIM_ASSIST_COINS_PRICE):
			Save.grant_aim_assist(1.0)
			_toast("Aim-Assist active for 1 hour!")
			UiKit.close_popup(pop["dim"])
			if _home: _home.refresh()
		else:
			_toast("Not enough coins — win matches or watch ads."))
	box.add_child(buy)
	var ads := UiKit.dark_button("WATCH 2 ADS — 1 HOUR  (%d/2 watched)" % Save.aim_assist_ads_progress, 22)
	# Dec 7 (boss): thin long buttons -> the Disc Pool size, 420x96 centred.
	ads.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ads.custom_minimum_size = Vector2(420, 96)
	ads.pressed.connect(func() -> void:
		UiKit.close_popup(pop["dim"])
		Ads.show_rewarded("aim_assist"))
	box.add_child(ads)
	box.add_child(UiKit.body_label("Allowed in online matches too — the line is capped at 1 bounce, so it stays fair.", 16))
	pop["close"].pressed.connect(func() -> void: UiKit.close_popup(pop["dim"]))

# -------------------------------------------------------------- matchmaking

## v8.2 name gate: the single choke point for ONLINE matchmaking.
## A random internet search (host_ip == "") needs an identity AND a
## claimed display name — the name is the player's public identity in
## the queue, the lobby and invites. With no identity, sign in
## anonymously first (retry — this is also the offline path: the
## toast says so plainly); with no name yet, the name sheet opens
## and the search starts the moment the name is claimed. A LAN join
## (host_ip != "") is NOT gated — it is a local game, no identity
## needed. Bot play never passes through here at all.
## Player-facing level rule for the current search (Dec 18
## corrected rule): SAME LEVEL = same level only; high stake =
## big-level (Lv20+) players with a paid disc, both sides;
## smaller stakes = within ±2 levels (±4 after 30 s).
func _search_level_line() -> String:
	if _search_strict:
		return "Same level only."
	if Stakes.is_high_stake(_search_stake):
		return "High stake — big-level players (Lv20+) with a paid disc."
	return "Matched within ±2 levels."

func _start_matchmaking(stake: int, host_ip: String = "", players: int = 2, widen: bool = false, strict: bool = false, game_mode: String = "classic", tour_stage: String = "") -> void:
	if host_ip != "":
		_start_matchmaking_inner(stake, host_ip, players, widen, strict, game_mode, tour_stage)
		return
	# The stake was validated in the picker; re-check defensively
	# (the balance can only have changed via a shop purchase
	# meanwhile) — BEFORE the gate, so a broke player never sees
	# the name sheet for a search they cannot afford.
	if not Stakes.valid_stake(stake, Save.coins):
		_show_not_enough_coins(stake)
		return
	# Dec 18 corrected high-stake rule: SAME LEVEL at a high stake
	# can only honour BOTH promises (same level AND a big-level
	# opponent with a paid disc, bot included) when the player is
	# big-level with an owned paid disc equipped — otherwise say
	# so plainly and start nothing. Other high-stake modes are
	# not gated here: the search runs, real pairing needs both
	# sides qualified (server/SQL), and the 10 s fallback bot is
	# always big-level with a big paid disc.
	if strict and Stakes.is_high_stake(stake) and not Stakes.high_stake_qualified(
			Save.level(), Save.equipped_striker, Save.owned_strikers):
		_toast("High-stake SAME LEVEL needs level %d+ and a paid disc equipped (you are level %d). Play a smaller stake, or level up and equip a bought disc." % [Stakes.BIG_LEVEL_MIN, Save.level()])
		return
	# The SQL pairing reads qualification off the cloud profile
	# (xp + owned/equipped disc) — push the current profile first
	# so a just-bought/equipped disc counts. Fire-and-forget: the
	# search never waits on it, and the bot fallback is unaffected.
	if Stakes.is_high_stake(stake):
		Accounts.sync_to_cloud()
	_ensure_online_identity_and_name(players, func() -> void:
		_start_matchmaking_inner(stake, host_ip, players, widen, strict, game_mode, tour_stage))

func _start_matchmaking_inner(stake: int, host_ip: String = "", players: int = 2, widen: bool = false, strict: bool = false, game_mode: String = "classic", tour_stage: String = "") -> void:
	# Dec 18: World Tour stage context rides the search ("" for
	# every other mode — a fresh non-tour search always clears it).
	_search_tour_stage = tour_stage
	_vs_cancelled_match_id = "" # a fresh search supersedes an old VS cancel
	# v10 Disc Pool: remember the search's game mode — the VS screen
	# and the match read it from here. The QUEUE mode below stays
	# "2p"/"4p": the live DB CHECKs it to those two values, so a
	# distinct queue mode would be rejected server-side.
	_search_game_mode = game_mode if game_mode in ["discpool", "freestyle"] else "classic"
	# v10 Disc Pool mode guard: the join-confirm exchange refuses a
	# peer whose game mode differs from this search — Net needs to
	# know what I searched for. Every other flow leaves Net's
	# default "classic" (invite / LAN matches never carry a Disc
	# Pool intent today).
	Net.expected_game_mode = _search_game_mode
	# The stake was validated in the picker; re-check defensively (the
	# balance can only have changed via a shop purchase meanwhile).
	if not Stakes.valid_stake(stake, Save.coins):
		_show_not_enough_coins(stake)
		return
	_search_stake = stake
	# Dec 22: warm the equipped board/striker on loader threads
	# during the search (they are no longer pinned from home),
	# so match entry never decodes them on the tap frame.
	if _preload != null:
		var warm: Array = []
		if Save.equipped_board.begins_with("board") and Save.equipped_board.length() == 7:
			warm.append("res://art/boards20h/%s.jpg" % Save.equipped_board)
		if Save.equipped_striker.begins_with("striker") and Save.equipped_striker.length() == 9:
			warm.append("res://art/strikers20c/%s.png" % Save.equipped_striker)
		if not warm.is_empty():
			_preload.request(warm)
	_search_players = players
	_search_table = Stakes.band_for_stake(stake)
	_search_elapsed = 0.0
	_search_widened = widen
	_search_strict = strict
	_search_mode = "internet"
	_searching_active = true
	# Round 4 single-popup invariant: close any popup from an
	# earlier search FIRST (same orphan bug as _join_invite_room —
	# a stacked popup froze at "0s" with a dead CANCEL).
	# _close_search_popup clears _searching_active/_search_mode, so
	# set them again right after.
	_close_search_popup()
	_close_vs()
	_searching_active = true
	_search_mode = "internet"
	if host_ip == "":
		# Random internet search (2026-11-28): the full-screen VS
		# pairing screen, NOT the FINDING OPPONENT popup — the popup
		# and its 15 s "play vs computer instead" bot fallback are
		# gone for random matches. No status label, no timer, no bot
		# button: the VS screen is the whole search UI.
		_search_bot_button = null
		_search_status = null
		_show_vs_search()
	else:
		# LAN join (a named host, not a random opponent): the popup
		# stays — this is not a random search.
		_searching = Control.new()
		UiKit.full_rect(_searching)
		_tag_search_popup(_searching)
		var dim := ColorRect.new()
		dim.color = Color(0, 0, 0, 0.75)
		UiKit.full_rect(dim)
		_searching.add_child(dim)
		var pop: Dictionary = UiKit.popup_window("FINDING OPPONENT", Vector2(560, 460))
		_searching.add_child(pop["dim"])
		var box: VBoxContainer = pop["box"]
		if players == 4:
			_search_status = UiKit.body_label("Searching for 3 more players… 0s\nDoubles — %s" % _search_level_line(), 22)
		else:
			_search_status = UiKit.body_label("Searching for an opponent… 0s\n%s" % _search_level_line(), 22)
		box.add_child(_search_status)
		var stake_label := UiKit.body_label("Your stake ◉ %d — winning TEAM splits the pot (all four stakes)." % stake, 18) if players == 4 else UiKit.body_label("Your stake ◉ %d — winner takes the pot (your stake + opponent's stake)." % stake, 18)
		box.add_child(stake_label)
		_search_bot_button = UiKit.dark_button("NO OPPONENT? PLAY vs COMPUTER INSTEAD", 20)
		# Dec 7 (boss): thin long buttons -> the Disc Pool size, 420x96 centred.
		_search_bot_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		_search_bot_button.custom_minimum_size = Vector2(420, 96)
		_search_bot_button.visible = false
		_search_bot_button.pressed.connect(_on_play_bot_from_search)
		box.add_child(_search_bot_button)
		var cancel := UiKit.dark_button("CANCEL", 24)
		# Dec 7 (boss): thin long buttons -> the Disc Pool size, 420x96 centred.
		cancel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		cancel.custom_minimum_size = Vector2(420, 96)
		cancel.pressed.connect(_cancel_search)
		box.add_child(cancel)
		pop["close"].pressed.connect(_cancel_search)
		if _home:
			_home.add_child(_searching)
		else:
			add_child(_searching)
	# V6 pairing: a RANDOM search (host_ip == "") takes the P2P branch
	# — Net.start_p2p_search starts it with no plugin gate (v7: the
	# old round-4 fail-fast is gone; a missing plugin means the match
	# plays over the Broadcast relay, so the search always starts).
	# The old gate fell through to the dead legacy ENet server
	# instead, whose failure toast blamed the connection. A LAN join
	# (host_ip != "") keeps the old behaviour: it still needs WebRTC
	# here, else it falls to the connect_to_server(host_ip) branch
	# below. (That LAN routing is untouched by the v7 relay fix.)
	if Net.transport == NetClient.TRANSPORT_P2P and (host_ip == "" or NetClient.webrtc_available()):
		# v11 P2P: no server — queue in Supabase, pair via find_match,
		# connect phone-to-phone. Net emits `matched` when the
		# connection is up (mesh, or Broadcast relay when the WebRTC
		# plugin did not load), and the lobby flow below runs unchanged.
		Net.start_p2p_search(Save.player_name, Save.level(), _search_table, _search_stake, "4p" if _search_players == 4 else "2p", _search_widened, _search_strict)
	elif Net.is_connected_to_server():
		# F13 Phase 2: Supabase identity rides with the queue request
		# (see _join_invite_room above). Empty when not signed in.
		Net.queue_up(Save.player_name, Save.level(), _search_table, _search_stake, "4p" if _search_players == 4 else "2p", Supabase.user_id, Supabase.access_token)
	elif host_ip != "":
		# LAN join: connect to the discovered host, not the internet server.
		Net.connect_to_server(host_ip, NetClient.DEFAULT_PORT)
	else:
		# LEGACY ENet path (transport switch rollback): the frozen server.
		Net.connect_to_server(Save.online_host, NetClient.DEFAULT_PORT)

func _on_net_connected() -> void:
	if _searching_active:
		if _search_mode == "invite":
			Net.join_invite_room(_invite_group_id, Save.player_name, Save.level(), _search_stake, "4p" if _search_players == 4 else "2p", _search_table, _invite_is_inviter, Supabase.user_id, Supabase.access_token)
		else:
			Net.queue_up(Save.player_name, Save.level(), _search_table, _search_stake, "4p" if _search_players == 4 else "2p", Supabase.user_id, Supabase.access_token)

## v11 random matchmaking — the ONE stable entry point the Play
## screen's "random" button calls (UI worker): pick a stake, then
## queue for a random opponent. `players` is 2 (singles) or 4
## (doubles). This is just _start_matchmaking with the random
## intent named — the server pairs two/four online players who
## staked the exact same amount: at high stake both sides are
## big-level players with a paid disc, within ±2 levels (±4
## after 30 s) below it (Dec 18 corrected rule). Nobody picks a
## name, nobody picks an opponent.
func start_random_match(stake: int, players: int = 2) -> void:
	_start_matchmaking(stake, "", players)

## Random matchmaking entry API (B6, 2026-11-28) —
## THE function the UI agent wires buttons to, including the new
## SAME 2 PLAYER button. `mode` is "2p" or "4p"; `widen` starts the
## search in the ±4 window (default false = ±2, widening to ±4 after
## 30 s on its own — smaller stakes only; high stake pairs only
## big-level paid-disc players, Dec 18 corrected rule); `strict`
## is the SAME-LEVEL search
## (p_strict — same level only, default false). v8.5 fault 5: the stake picker
## comes FIRST (see _start_auto_match) — the search pairs ONLY with
## players who staked the exact same amount; a broke player gets the
## broke panel, same as the old ONLINE path. Existing call sites
## (_start_auto_match, start_random_match) are unchanged — this is
## the new single entry point on top of them.
##   SAME 2 PLAYER button -> start_matchmaking("2p", false, true)
##   2 PLAYERS button     -> start_matchmaking("2p")
##   4 PLAYERS button     -> start_matchmaking("4p")
func start_matchmaking(mode: String, widen: bool = false, strict: bool = false) -> void:
	var players := 4 if mode == "4p" else 2
	_start_auto_match(players, widen, strict)

## SAME 2 PLAYER button handler (B6): strict same-level 1 vs 1. The UI
## home SAME LEVEL plate connects
## that signal to this handler — no other wiring needed.
func _on_play_same_two_players() -> void:
	start_matchmaking("2p", false, true)

## v8.5 equal-stake random matchmaking — client-side guard (user
## rule, 2026-12-02). The server (find_match + the legacy
## _try_match) only pairs equal stakes, but a pre-migration server
## can still hand me an unequal match: NEVER start it. `data` is a
## matched / match_found payload. Players array (P2P + legacy 4p):
## every stake must equal the stake I queued with (_search_stake).
## Flat 2p (legacy server): opp_stake must equal it. No stake info
## at all: agree (nothing to judge — the server filter is the
## guarantee). Applies to RANDOM internet searches ONLY — invite
## matches choose a stake per player by design, and LAN matches are
## a direct challenge with no gate, so neither is ever refused here.
func _random_match_stakes_agree(data: Dictionary) -> bool:
	if data.has("players") and (data["players"] as Array).size() > 0:
		return Stakes.random_match_stakes_agree(data["players"], _search_stake)
	if data.has("opp_stake"):
		return int(data.get("opp_stake", 0)) == _search_stake
	return true

## Dec 18 corrected high-stake rule — client-side guard, same
## shape as the equal-stake guard above: the pairing servers
## (find_match SQL + legacy _try_match) only pair qualified
## players at high stake, but a pre-migration server can still
## hand me a small-level / free-disc opponent: NEVER start it.
## Every OTHER seat must be big level (Lv20+) and, when the
## payload names their disc, that disc must be a paid one. A seat
## with no level/disc in the payload cannot be judged and is not
## refused here — the server filter is the real guarantee.
## Below high stake this always agrees. Random searches only.
func _random_match_opponents_qualified(data: Dictionary) -> bool:
	if not Stakes.is_high_stake(_search_stake):
		return true
	if data.has("players") and (data["players"] as Array).size() > 0:
		var my_seat := int(data.get("your_seat", -1))
		for p in (data["players"] as Array):
			if not (p is Dictionary):
				continue
			if my_seat >= 0 and int(p.get("seat", -1)) == my_seat:
				continue
			if Supabase.user_id != "" and String(p.get("id", "")) == Supabase.user_id:
				continue
			if p.has("level") and not Stakes.is_big_level(int(p.get("level", 1))):
				return false
			var disc := String(p.get("striker", ""))
			if disc != "" and not Stakes.is_paid_disc_id(disc):
				return false
		return true
	if data.has("opp_level") and not Stakes.is_big_level(int(data.get("opp_level", 1))):
		return false
	var opp_disc := String(data.get("opp_striker", ""))
	if opp_disc != "" and not Stakes.is_paid_disc_id(opp_disc):
		return false
	return true

## Refuse a mismatched random match: say so plainly, kill the search
## (expiring the match row so the next search cannot re-pick it),
## back to the menu — never a board, never a lobby. `from_vs` is
## true when the VS screen is up (match_found / matched-on-VS); the
## legacy popup search has no VS screen to close. The refused match
## id is recorded, so a late duplicate `matched` for the same match
## is ignored by the cancelled-id check in _on_matched.
func _refuse_mismatched_random_match(data: Dictionary, from_vs: bool, reason: String = "") -> void:
	var opp_stake := -1
	if data.has("players") and (data["players"] as Array).size() > 0:
		var my_seat := int(data.get("your_seat", -1))
		for p in (data["players"] as Array):
			if p is Dictionary and p.has("stake"):
				if int(p.get("seat", -1)) == my_seat:
					continue # my own stake is not "the other side"
				if int(p.get("stake", 0)) != _search_stake:
					opp_stake = int(p.get("stake", 0))
					break
	if opp_stake < 0 and data.has("opp_stake"):
		opp_stake = int(data.get("opp_stake", 0))
	var refuse_text := reason
	if refuse_text == "" and opp_stake >= 0:
		refuse_text = "Different stake — that player staked ◉ %d, not your ◉ %d, so the match was not started." % [opp_stake, _search_stake]
	elif refuse_text == "":
		refuse_text = "Different stake — that match did not stake your ◉ %d, so it was not started." % _search_stake
	print("[MATCH] STAKE_MISMATCH_REFUSED match=%s your_stake=%d opp_stake=%d" % [String(data.get("match_id", "?")), _search_stake, opp_stake])
	if from_vs:
		_cancel_vs_search()
	else:
		_close_search_popup()
		Net.cancel_p2p_search(true)
		Net.disconnect_client()
	# Dec 19: toast AFTER returning home — _clear() in the return
	# freed the label, so the player never saw why it refused.
	_toast(refuse_text)
	var mid := String(data.get("match_id", ""))
	if mid != "":
		_vs_cancelled_match_id = mid

## v10 Disc Pool mode guard: a random search paired with a player who
## chose the other game mode (Classic vs Disc Pool — the server queue
## cannot tell them apart, so the join-confirm exchange catches it).
## Refuse it exactly like an unequal stake: plain toast, kill the
## search, never a board, never a lobby. Gated like the stake guard
## (VS screen, or an internet search in flight) so a stray late join
## after a cancel is ignored. A match that never opened the board
## took nothing — stakes lock at board open, so there is no refund.
func _on_mode_mismatch(peer_mode: String, match_id: String) -> void:
	if not (_vs_active or (_searching_active and _search_mode == "internet")):
		return
	var mine := "Freestyle" if _search_game_mode == "freestyle" else ("Disc Pool" if _search_game_mode == "discpool" else "Classic")
	var theirs := "Disc Pool" if peer_mode == "discpool" else "Classic"
	print("[MATCH] MODE_MISMATCH_REFUSED match=%s mine=%s theirs=%s" % [match_id, mine, theirs])
	if _vs_active:
		_cancel_vs_search()
	else:
		_close_search_popup()
		Net.cancel_p2p_search(true)
		Net.disconnect_client()
	# Toast after the return home, or _clear() frees it unseen.
	_toast("Different mode — that player chose %s, not your %s, so the match was not started." % [theirs, mine])
	if match_id != "":
		_vs_cancelled_match_id = match_id

## VS pairing screen (2026-11-28) — the random-match flow.
## `match_found` fires the moment a validated match is joined; the VS
## screen shows the pairing + coin-drop while the mesh connects.
## Invite/friend matches never open the VS screen (they keep the
## lobby) — _vs_active is only true for a random search.
func _on_match_found(payload: Dictionary) -> void:
	if not _vs_active or _vs == null or not is_instance_valid(_vs):
		return
	if not _random_match_stakes_agree(payload):
		_refuse_mismatched_random_match(payload, true)
		return
	if not _random_match_opponents_qualified(payload):
		_refuse_mismatched_random_match(payload, true,
			"High stake — that opponent is not a big-level player with a paid disc, so the match was not started.")
		return
	_vs_found_connecting = true
	_vs_found_match_id = String(payload.get("match_id", ""))
	_vs_user_cancelled = false
	_vs.show_found(payload)
	_vs_pot = _vs.pot_total

## Show the VS pairing screen for the current random search.
## v12.8 (user Dec 15 night): the VS screen REPLACES whatever
## launched the search — it is never stacked over it. Before, it
## was added on top of the stage carousel, whose cards/buttons
## carry z_index 10-40, so the Kandy card rendered OVER the
## Silver Table VS screen (his screenshot) and two full screens
## stayed alive at once. _clear() also resets the search flags,
## so they are restored right after; cancelling lands on Home
## via _return_after_vs (no launching screen survives).
func _show_vs_search() -> void:
	_search_generation += 1
	_bot_fallback_started = false
	_bot_claim_retry_elapsed = 0.0
	_vs_found_connecting = false
	_vs_found_match_id = ""
	_vs_user_cancelled = false
	_vs_recovery_attempts = 0
	_vs_cancelled_match_id = ""
	_clear()
	_searching_active = true
	_search_mode = "internet"
	_close_vs()
	if not await _await_transition():
		return
	_vs = VsPairingScreen.new()
	_vs.setup_search(Save.player_name, Save.level(), _search_players, _search_table, _search_game_mode, Save.world_rank)
	if _search_tour_stage != "":
		# Dec 18: World Tour searching screen — stage badge +
		# WORLD TOUR subtitle while the real search runs.
		_vs.set_stage_name(String(TourStages.stage_by_id(_search_tour_stage).get("name", "World Tour")))
		_vs.set_subtitle("WORLD TOUR")
	_vs.back_pressed.connect(_cancel_vs_search)
	# v9 theme: a 2v2 Invite button on the VS screen opens the friend
	# search/invite box (never a dead button).
	_vs.invite_slot_chosen.connect(_on_vs_invite_slot_chosen)
	add_child(_vs)
	_vs_active = true
	_vs_pot = 0

## Free the VS screen (no navigation — the screen underneath shows).
func _close_vs() -> void:
	_vs_active = false
	_vs_found_connecting = false
	_vs_found_match_id = ""
	if _vs != null:
		_vs.queue_free()
		_vs = null

## After the VS screen closes (cancel / failure): if the screen that
## launched the search is still there (mode menu or home), it shows —
## nothing to do. Only when neither survives (e.g. the search started
## from the online lobby, which closed itself) go to mode select.
func _return_after_vs() -> void:
	if _home != null and is_instance_valid(_home):
		return
	_show_home()

## v9 theme: a 2v2 VS Invite button was tapped — the random search (if
## any) is cancelled cleanly first, then the friend search/invite box
## opens so the player can pick a partner. Never a dead button.
func _on_vs_invite_slot_chosen(_seat: int) -> void:
	if _vs_active:
		_cancel_vs_search()
	_open_friends_invite()

## Cancel a random search from the VS BACK button: drop the queue row
## (a cancelled search is never matched), drop the connection, close
## the VS screen, return to mode select. Cancelling costs nothing —
## the stake is only locked when a match starts.
## 2026-12-01: Net.cancel_p2p_search() runs UNCONDITIONALLY here — the
## old `if Net.is_p2p_searching()` gate skipped the cancel entirely
## once a match was found (match_found clears _p2p_searching), so the
## mesh and the matches row survived the cancel and the board/lobby
## could still open afterwards. The cancel also records the match id,
## so a late `matched` for THIS match is ignored in _on_matched.
## expire_match_row=true: this is a RANDOM VS cancel, so the matches
## row is expired too — the next random search's poll must not re-pick
## a match the player escaped from. A plain cancel (invite/discovery
## callers) leaves the row alone so it can still be re-joined.

## Dec 21 recovery decision, pure: what a queue_failed while the
## VS screen is up should do. "bot" / "requeue" / "home".
static func queue_failed_recovery_action(elapsed: float, attempts: int,
		found_connecting: bool, user_cancelled: bool) -> String:
	if user_cancelled:
		return "home"
	# Dec30: both phones kicked home — never home on failure, requeue/bot
	# Dec 22 (user): a bot ONLY after a full 10 s real search —
	# the attempts cap no longer shortcuts the wait; recovery
	# keeps searching and the 10 s timer drops the bot in.
	if elapsed >= MATCHMAKING_REAL_SEARCH_S:
		return "bot"
	return "requeue"

## The 10 s bot gate, shared by _process and Dec 21 recovery.
## Gated on VS state == searching: a match_found that arrived
## first (state found) must never be replaced by a bot, and the
## elapsed timer keeps counting through found-connecting, so
## without this gate the timer fired during VS-found and the
## claim abort consumed it with no bot ever. `force` is the
## recovery cap path (attempts used up before 10 s).
func _maybe_start_bot_fallback(force: bool = false) -> bool:
	if not _vs_active or _vs == null or not is_instance_valid(_vs):
		return false
	if _vs.state_name() != "searching" or _bot_fallback_started:
		return false
	# Dec 22: force (recovery) bypasses only the claim-retry
	# pause, NEVER the 10 s real-search wait.
	if _search_elapsed < MATCHMAKING_REAL_SEARCH_S:
		return false
	if not force and _search_elapsed < _bot_claim_retry_elapsed:
		return false
	_bot_fallback_started = true
	if _bot_start_override.is_valid():
		_bot_start_override.call()
	else:
		_start_bot_fallback_match()
	return true

## Dec 15 + Dec 18 (user): matchmaking fallback bot(s) ONLY after
## a full 10 s real search with no real player found — every
## random mode/page, 2p and 4p, World Tour included. Name only
## (never "Bot"), cartoon icon unlocked at the bot's level +
## small flag (no face pictures), XP equal/+10/12/20 and playing
## at that level. Dec 18 CORRECTED high-stake rule (supersedes
## the random-any-level rule from earlier that day): at a high
## stake (Stakes.HIGH_STAKE_MIN, every World Tour fee included)
## a large-amount opponent is a BIG-LEVEL player with a disc he
## paid for, so the fallback bot is a random big level
## (Lv20..45) with that level's big paid disc — the World Tour
## champion weighting no longer applies there. SAME LEVEL stays
## same-level (its bot sits at the player's level, which the
## strict high-stake entry gate keeps big + paid-disc). Stake
## mirrors like a real opponent;
## normal rewards/XP; one identity one match (claim lock above).
func _start_bot_fallback_match(debug_skip_claim: bool = false) -> void:
	var generation := _search_generation
	var players := 4 if _search_players == 4 else 2
	var needed := players - 1
	# Dec 15 (user 10:57): claim the bot identities server-side
	# first (2p = 1 seat, 4p = 3 seats, one identity one match).
	# Any claim busy/unverifiable = NO bot yet: release partial
	# claims, keep searching for a real player, retry in 5 s.
	# Never a local random pick.
	var indices: Array = []
	if debug_skip_claim:
		while indices.size() < needed:
			var pick := randi_range(0, 39)
			if not indices.has(pick):
				indices.append(pick)
	else:
		for n in range(needed):
			var order: Array = []
			for i in range(40):
				if not indices.has(i):
					order.append(i)
			order.shuffle()
			var claim: Dictionary = await Supabase.claim_bot_identity(order)
			if generation != _search_generation or not _vs_active \
					or _vs == null or not is_instance_valid(_vs) \
					or _vs.state_name() != "searching":
				# Player backed out, or a REAL match arrived while
				# claiming — the real match wins, claims released.
				# Dec 21: reset the started flag (same generation
				# only — a newer search/recovery owns it now), or
				# a later failure of that real match could never
				# fall back to a bot.
				if generation == _search_generation:
					_bot_fallback_started = false
				if bool(claim.get("ok", false)) and int(claim.get("bot_index", -1)) >= 0:
					indices.append(int(claim["bot_index"]))
				for idx in indices:
					Supabase.release_bot_identity(int(idx))
				return
			if not bool(claim.get("ok", false)) or int(claim.get("bot_index", -1)) < 0:
				for idx in indices:
					Supabase.release_bot_identity(int(idx))
				_bot_fallback_started = false
				_bot_claim_retry_elapsed = _search_elapsed + 5.0
				print("[MATCH] bot claim: no free bot identity — keep waiting")
				return
			indices.append(int(claim["bot_index"]))
	_claimed_bot_indices = indices.duplicate()
	_claimed_bot_index = int(indices[0]) if not indices.is_empty() else -1
	var stake := _search_stake
	var gm := _search_game_mode
	var table := _search_table
	var tour_stage := _search_tour_stage
	# One disguised identity per empty seat; display names kept
	# distinct inside the match like real players would be.
	# Dec 18 corrected high-stake rule: random BIG level + big
	# paid disc at high stake (never in SAME LEVEL, where the
	# player asked for their own level — the entry gate already
	# kept that level big and their disc paid).
	var high_stake_bot := Stakes.is_high_stake(stake)
	var identities: Array = []
	var used_names := {Save.player_name: true}
	for idx in indices:
		var identity: Dictionary = preload("res://scripts/bot_identity.gd").make_with_index(int(idx), Save.level(), Save.xp, high_stake_bot, stake, _search_strict, Save.bot_matches_played)
		var tries := 0
		while used_names.has(String(identity["name"])) and tries < 8:
			identity = preload("res://scripts/bot_identity.gd").make_with_index(int(idx), Save.level(), Save.xp, high_stake_bot, stake, _search_strict)
			tries += 1
		if used_names.has(String(identity["name"])):
			identity["name"] = String(identity["name"]) + str(randi_range(2, 99))
		used_names[String(identity["name"])] = true
		identity["is_matchmaking_bot"] = true
		identities.append(identity)
	# Dec 22: in 4P the second identity fills the partner seat
	# (seat 2) — it plays true to its level even during the
	# first-5 onboarding, so it never loses the match for the
	# new player; only the opposing bots are very easy.
	if players == 4 and identities.size() >= 2:
		identities[1] = preload("res://scripts/bot_identity.gd").apply_partner_strength(identities[1])
	# World Tour: the same FINAL rule — the bot carries the exact
	# tour fee, sits in the level band (big-level at these fees)
	# and wears premium items for that fee. No champion override
	# may move it out of the band or change its stake/items.
	# Dec 21 bot race: before cancelling the search to play this
	# bot, re-check for a live real match containing me (formed
	# while claiming). Joining it wins; cancelling would strand
	# that opponent on VS -> home.
	if not debug_skip_claim:
		var joined_real: bool = await Net.check_live_match_before_bot()
		if joined_real or generation != _search_generation or not _vs_active \
				or _vs == null or not is_instance_valid(_vs) \
				or _vs.state_name() != "searching":
			if generation == _search_generation:
				_bot_fallback_started = false
			for idx in indices:
				Supabase.release_bot_identity(int(idx))
			_claimed_bot_indices = []
			_claimed_bot_index = -1
			return
	_vs_found_connecting = false
	_vs_found_match_id = ""
	_searching_active = false
	_search_mode = ""
	Net.cancel_p2p_search(true)
	Net.disconnect_client()
	var breaker := randi() % players
	if _vs != null and is_instance_valid(_vs):
		_vs_pot = stake * players
		var roster: Array = [{"id": "me", "name": Save.player_name,
			"level": Save.level(), "stake": stake, "seat": 0,
			"avatar_id": Save.effective_avatar_id()}]
		for i in range(identities.size()):
			var idn: Dictionary = identities[i]
			roster.append({"id": "opp%d" % (i + 1), "name": idn["name"],
				"level": idn["level"], "stake": stake, "seat": i + 1,
				"avatar_id": idn["avatar_id"], "flag_kind": idn["flag_kind"],
				"flag_stripes": idn["flag_stripes"],
				"flag_vertical": idn["flag_vertical"]})
		_vs.show_found({"mode": "4p" if players == 4 else "2p",
			"opponent": identities[0]["name"],
			"opp_level": identities[0]["level"],
			"you_break": breaker == 0, "breaker_seat": breaker,
			"your_seat": 0, "opp_stake": stake, "players": roster})
		await get_tree().create_timer(1.8).timeout
		if not _vs_active or generation != _search_generation:
			# Backed out, or a real match took the board during the
			# reveal — either way the claimed bots are freed.
			_release_claimed_bot()
			return
	_close_vs()
	if tour_stage != "":
		identities[0]["breaker"] = breaker
		_start_tour_board({"identity": identities[0],
			"skill": int(identities[0]["difficulty"]),
			"level": int(identities[0]["level"])}, stake, tour_stage)
		return
	_release_preload_for_match() # Dec 20: free page art before the match build peaks
	_clear()
	# Dec 22 crash audit: _clear() only queue_free()s the old
	# screen — building the next one in the same call peaked at
	# old screen + new screen textures together, every entry.
	# One frame lets the old screen actually free first; the
	# veil covers the gap. Abort if a newer transition won.
	var gen := _screen_gen
	await get_tree().process_frame
	if gen != _screen_gen or not is_inside_tree():
		return
	_match = MatchScreen.new()
	if players == 4:
		var roster4: Array = [{"id": "me", "name": Save.player_name,
			"level": Save.level(), "stake": stake, "seat": 0,
			"avatar_id": Save.effective_avatar_id(),
			"board": Save.equipped_board, "puck": Save.equipped_puck,
			"striker": Save.equipped_striker}]
		for i in range(identities.size()):
			var idn4: Dictionary = identities[i]
			var set4: Dictionary = {"board": idn4["board"],
				"puck": idn4["puck"], "striker": idn4["striker"]}
			roster4.append({"id": "opp%d" % (i + 1), "name": idn4["name"],
				"level": idn4["level"], "xp": idn4["xp"], "stake": stake,
				"seat": i + 1, "avatar_id": idn4["avatar_id"],
				"country": idn4["country"], "flag_kind": idn4["flag_kind"],
				"flag_stripes": idn4["flag_stripes"],
				"flag_vertical": idn4["flag_vertical"],
				"difficulty": idn4["difficulty"], "disc_tier": int(idn4.get("disc_tier", -1)),
				"onboarding_easy": bool(idn4.get("onboarding_easy", false)),
				"identity_index": idn4["identity_index"],
				"is_matchmaking_bot": true,
				"board": String(set4["board"]), "puck": String(set4["puck"]),
				"striker": String(set4["striker"])})
		_match.setup_4p(roster4, 0, breaker, null, true, gm, true)
	else:
		var identity: Dictionary = identities[0]
		_match.setup("tour", int(identity["difficulty"]), table,
			String(identity["name"]), int(identity["level"]), null, breaker,
			stake, stake, false, false, gm, identity)
	_match.pot_from_pairing = stake * players
	add_child(_match)
	_match.exit_to_home.connect(_on_match_exit_to_home)
	# Rematch: the SAME full search again — real players first for
	# 10 s, never an instant bot (Dec 18).
	_match.rematch_requested.connect(func() -> void:
		_release_claimed_bot()
		_start_matchmaking(stake, "", players, false, false, gm))

func _cancel_vs_search() -> void:
	if not _vs_active:
		return
	_vs_user_cancelled = true # Dec 21: user cancel -> home, no recovery/bot
	_vs_found_connecting = false
	_search_generation += 1 # any bot claim in flight dies here
	_release_claimed_bot()
	_vs_cancelled_match_id = Net.p2p_match_id()
	_searching_active = false
	_search_mode = ""
	Net.cancel_p2p_search(true)
	Net.disconnect_client()
	_close_vs()
	_return_after_vs()

## Random match, mesh up: hard-cut from the VS screen straight to the
## board — the lobby step is SKIPPED for random matches. The pooled
## pot carries into the board top bar (MatchScreen.pot_from_pairing).
func _start_match_from_vs(data: Dictionary) -> void:
	if not _vs_active:
		return
	var pot := _vs_pot
	# v10 Disc Pool: stamp the search's game mode onto the matched
	# payload before the board is built, so _build_match_screen (and
	# the lobby, for non-VS paths) reads it from one place.
	if _search_game_mode in ["discpool", "freestyle"]:
		data["game_mode"] = _search_game_mode
	_close_vs()
	_clear()
	_build_match_screen(data, pot)

func _on_matched(data: Dictionary) -> void:
	# A match that arrived AFTER the player cancelled the VS screen
	# for exactly this match id: the cancel wins — never open the
	# board or the lobby for a match the player escaped. Other match
	# ids (a new search, an invite) are unaffected.
	if _vs_cancelled_match_id != "" and String(data.get("match_id", "")) == _vs_cancelled_match_id:
		print("[MATCH] _on_matched ignored: match %s was cancelled from the VS screen" % _vs_cancelled_match_id)
		return
	# v8.5 equal-stake guard: a RANDOM internet search that was handed
	# an unequal-stake match refuses it here (and in _on_match_found
	# above) — never a board, never a lobby. Invite/discovery/LAN
	# matches are not random searches, so they never reach this check.
	if (_vs_active or _searching_active) and not _random_match_stakes_agree(data):
		_refuse_mismatched_random_match(data, _vs_active)
		return
	if (_vs_active or (_searching_active and _search_mode == "internet")) and not _random_match_opponents_qualified(data):
		_refuse_mismatched_random_match(data, _vs_active,
			"High stake — that opponent is not a big-level player with a paid disc, so the match was not started.")
		return
	_vs_found_connecting = false
	_vs_found_match_id = ""
	# Random search + VS screen: skip the lobby, straight to the board.
	if _vs_active:
		# Legacy-server path: `matched` can arrive without a prior
		# `match_found` (no VS pairing shown) — derive the pot from
		# the payload instead of the (never-set) VS total.
		if _vs_pot <= 0:
			_vs_pot = _pot_from_matched_payload(data)
		_start_match_from_vs(data)
		return
	# A match found by DISCOVERY (invite sender sitting on home, not
	# searching) arrives here with _searching_active false — it must
	# still open the lobby (2026-11-28: the sender never discovered
	# the match). Only ignore it when a match or lobby is already live.
	if not _searching_active and (_match != null or _lobby_active):
		return
	if not _searching_active:
		# Discovery case: my stake / band were never set by a search —
		# take them from the payload's own seat (the matches row
		# carries every player's stake), so the lobby + match use the
		# real stakes instead of a stale 0.
		_derive_search_stakes_from_payload(data)
	# v11: a match no longer starts the instant the server pairs
	# players — it opens the LOBBY first (roster + READY), and the
	# MatchScreen is built only from _start_match_from_lobby, which
	# keeps the F2/F3 setup-before-add_child contract.
	_open_lobby(data)

## Pooled pot from a `matched` payload: sum of the players array's
## stakes, or your stake + opponent stake for the flat 2p shape.
func _pot_from_matched_payload(data: Dictionary) -> int:
	if data.has("players"):
		var total := 0
		for p in (data["players"] as Array):
			if p is Dictionary:
				total += int(p.get("stake", 0))
		if total > 0:
			return total
	return _search_stake + int(data.get("opp_stake", 0))

## Take my stake + band from a matched payload's players array (the
## row carries every player's stake). No-op when the payload has no
## players array naming me (legacy 2p server payloads) — the search
## stakes stand then.
func _derive_search_stakes_from_payload(data: Dictionary) -> void:
	if not data.has("players"):
		return
	var my_id := Supabase.user_id
	if my_id == "":
		return
	for p in (data["players"] as Array):
		if p is Dictionary and String(p.get("id", "")) == my_id:
			_search_stake = maxi(0, int(p.get("stake", 0)))
			_search_players = 4 if String(data.get("mode", "2p")) == "4p" else 2
			_search_table = Stakes.band_for_stake(_search_stake)
			return

## v11 lobby: show the matched roster and wait for READY taps.
## The search popup is gone; the home screen was cleared like the
## old _on_matched did, so cancelling the lobby goes back via
## _show_home().
func _open_lobby(data: Dictionary) -> void:
	_searching_active = false
	_clear()
	_lobby_data = data
	if not await _await_transition():
		return
	_lobby = OnlineLobby.from_matched(data, Save.player_name, Save.level(), _search_stake)
	_lobby_active = true
	print("[MATCH] LOBBY_ACTIVE true (lobby opened match=%s)" % String(data.get("match_id", "?")))
	_lobby_elapsed = 0.0
	_lobby_row_labels.clear()
	_lobby_panel = Control.new()
	UiKit.full_rect(_lobby_panel)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.75)
	UiKit.full_rect(dim)
	_lobby_panel.add_child(dim)
	# Dec 7 (boss): READY + CANCEL are now 96 tall (was ~72), so the
	# popup grows 620 -> 680 to fit them.
	var pop: Dictionary = UiKit.popup_window("MATCH LOBBY", Vector2(560, 680))
	_lobby_panel.add_child(pop["dim"])
	var box: VBoxContainer = pop["box"]
	box.add_child(UiKit.body_label("A random match was found — check the players, then tap READY. The match starts when everyone is ready.", 20))
	_lobby_status = UiKit.body_label(_lobby.status_text(), 22)
	box.add_child(_lobby_status)
	for p in _lobby.players:
		var row := UiKit.body_label(OnlineLobby.row_text(p, _lobby.mode == "4p"), 22)
		_lobby_row_labels[int(p["seat"])] = row
		box.add_child(row)
	# v8.4: colour announcement in the lobby — the player learns
	# their colour before READY, not mid-game from a turn pill.
	var breaker_name := Save.player_name
	for p in _lobby.players:
		if int(p["seat"]) == _lobby.breaker_seat:
			breaker_name = String(p.get("name", breaker_name))
	box.add_child(UiKit.body_label(CarromRules.announce_line(_lobby.your_seat, _lobby.breaker_seat, breaker_name, 4 if _lobby.mode == "4p" else 2), 22))
	box.add_child(UiKit.body_label("Your match points: %d (%s) — 10 pts per coin you pocket, +25 for a covered queen, +%d win bonus." % [Save.match_points, MatchPoints.tier_name(Save.match_points), MatchPoints.WIN_BONUS], 18))
	_lobby_countdown = UiKit.body_label("", 18)
	box.add_child(_lobby_countdown)
	_lobby_ready_button = UiKit.gold_button("I'M READY", 28)
	# Dec 7 (boss): thin long buttons -> the Disc Pool size, 420x96 centred.
	_lobby_ready_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_lobby_ready_button.custom_minimum_size = Vector2(420, 96)
	_lobby_ready_button.pressed.connect(_on_lobby_ready_pressed)
	box.add_child(_lobby_ready_button)
	var cancel := UiKit.dark_button("CANCEL", 24)
	# Dec 7 (boss): thin long buttons -> the Disc Pool size, 420x96 centred.
	cancel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	cancel.custom_minimum_size = Vector2(420, 96)
	cancel.pressed.connect(_cancel_lobby)
	box.add_child(cancel)
	pop["close"].pressed.connect(_cancel_lobby)
	add_child(_lobby_panel)

func _refresh_lobby_rows() -> void:
	if _lobby == null:
		return
	for p in _lobby.players:
		var row: Label = _lobby_row_labels.get(int(p["seat"]))
		if row:
			row.text = OnlineLobby.row_text(p, _lobby.mode == "4p")
	if _lobby_status:
		_lobby_status.text = _lobby.status_text()

func _on_lobby_ready_pressed() -> void:
	if not _lobby_active or _lobby == null:
		return
	_lobby.mark_ready(_lobby.your_seat)
	Net.send_lobby_ready(_lobby.your_seat)
	if _lobby_ready_button:
		_lobby_ready_button.disabled = true
		_lobby_ready_button.text = "READY — WAITING FOR OTHERS"
	_refresh_lobby_rows()
	_maybe_start_from_lobby()

func _on_lobby_ready_received(data: Dictionary) -> void:
	if not _lobby_active or _lobby == null:
		return
	var seat := OnlineLobby.ready_seat(data)
	if seat < 0:
		return # malformed message — ignore, never an error
	if _lobby.mark_ready(seat):
		_refresh_lobby_rows()
		_maybe_start_from_lobby()

func _maybe_start_from_lobby() -> void:
	if _lobby != null and _lobby.all_ready() and _lobby.begin_start():
		_start_match_from_lobby()

## v10 Disc Pool: which game mode a matched payload plays. The
## payload may name it ("game_mode" — stamped by _start_match_from_vs
## for VS searches); anything without it is Classic (invites,
## discovery, LAN, and every pre-v10 payload).
func _match_game_mode(data: Dictionary) -> String:
	var gm := String(data.get("game_mode", "classic"))
	return gm if gm in ["discpool", "freestyle"] else "classic"

## Build the MatchScreen from a `matched` payload — the exact body
## the old _on_matched ran. In particular the F2 layer 1 + F3
## contract is preserved: setup()/setup_4p() BEFORE add_child, so
## _ready() builds 4-player rules/HUD and reads the server-assigned
## breaker instead of rolling its own. `pot` is the pooled pot from
## the VS pairing screen (0 = no VS screen — the board shows the
## stakes line as before).
func _build_match_screen(data: Dictionary, pot: int) -> void:
	# §11 presence: a match is starting — I am "in_match" now.
	Friends.set_presence_status("in_match")
	_release_preload_for_match() # Dec 20: free page art before the match build peaks
	# Dec 22 crash audit: _clear() only queue_free()s the old
	# screen — building the next one in the same call peaked at
	# old screen + new screen textures together, every entry.
	# One frame lets the old screen actually free first; the
	# veil covers the gap. Abort if a newer transition won.
	var gen := _screen_gen
	await get_tree().process_frame
	if gen != _screen_gen or not is_inside_tree():
		return
	if _match != null:
		return # a match already built (double matched signal)
	_match = MatchScreen.new()
	if String(data.get("mode", "2p")) == "4p" and data.has("players"):
		# 4p doubles: the server sends the full seat-ordered roster,
		# our seat and the breaker seat. The roster stakes ARE the
		# server's stakes — setup_4p already plays for them.
		var roster: Array = data["players"]
		var your_seat := int(data.get("your_seat", 0))
		var breaker_seat := int(data.get("breaker_seat", 0))
		_match.setup_4p(roster, your_seat, breaker_seat, Net, bool(data.get("both_joined", false)), _match_game_mode(data))
		_match.stakes_verified = bool(data.get("verified_stakes", false))
	else:
		var opp_name := String(data.get("opponent", "Player"))
		var opp_level := int(data.get("opp_level", 1))
		var opp_stake := int(data.get("opp_stake", 0))
		var you_break := bool(data.get("you_break", true))
		# F13 Phase 2: when the server verified the stakes, the
		# VERIFIED stakes win — the server-sent your_stake replaces
		# the claimed _search_stake (they differ when the claim was
		# wrong or the balance changed). Unverified: claimed stakes.
		var stakes := Settlement.apply_verified_stakes(_search_stake, opp_stake,
			int(data.get("your_stake", _search_stake)), opp_stake,
			bool(data.get("verified_stakes", false)))
		# Dec 16: opponent's real world rank (1/2/3 frame) when the
		# payload carries it; absent today, so level frame stands.
		var opp_wr := int(data.get("opp_world_rank", 0))
		if opp_wr == 0 and data.has("players"):
			for pp in data["players"]:
				if pp is Dictionary and int(pp.get("seat", 0)) != int(data.get("your_seat", 0)):
					opp_wr = int(pp.get("world_rank", 0))
		# Dec 16 night: opponent's bought board + puck set (match-only
		# display for the lower-level player; Save never changes).
		# Dec 18: + opponent's own disc, shown only on their turns.
		var opp_identity := {"board": String(data.get("opp_board", "")),
			"puck": String(data.get("opp_puck", "")),
			"striker": String(data.get("opp_striker", "")),
			"avatar_id": String(data.get("opp_avatar_id", ""))}
		if data.has("players"):
			for pp in data["players"]:
				if pp is Dictionary and int(pp.get("seat", 0)) != int(data.get("your_seat", 0)):
					if opp_identity["board"] == "":
						opp_identity["board"] = String(pp.get("board", ""))
						opp_identity["puck"] = String(pp.get("puck", ""))
				if opp_identity["striker"] == "":
					opp_identity["striker"] = String(pp.get("striker", ""))
					if opp_identity["avatar_id"] == "":
						opp_identity["avatar_id"] = String(pp.get("avatar_id", ""))
		if opp_wr > 0:
			opp_identity["world_rank"] = opp_wr
		_match.setup("online", 0, _search_table, opp_name, opp_level, Net, 0 if you_break else 1, int(stakes["your_stake"]), int(stakes["opp_stake"]), false, bool(data.get("both_joined", false)), _match_game_mode(data), opp_identity)
		_match.stakes_verified = bool(stakes["verified"])
	# Dec 18: a real player found for a World Tour stage — the
	# board is that stage's match (stage badge + tour win count).
	var tour_stage := _search_tour_stage
	if tour_stage != "":
		_match.set_tour_stage(tour_stage)
	# VS pairing pot pill: the pooled pot carries into the board top
	# bar (set before add_child so _ready()'s HUD build sees it).
	_match.pot_from_pairing = pot
	add_child(_match)
	_match.exit_to_home.connect(_on_match_exit_to_home)
	if tour_stage != "":
		# Tour rematch: same stage/stake, 10 s real search again.
		_match.rematch_requested.connect(func() -> void:
			_start_tour_random(_last_tour_stake, _last_tour_stage))
	else:
		# Rematch goes back to the stake picker — the player chooses a fresh
		# stake for every online match.
		_match.rematch_requested.connect(func() -> void: _show_online_stake())

func _start_match_from_lobby() -> void:
	if not _lobby_active:
		return
	var data: Dictionary = _lobby_data
	_close_lobby()
	_clear()
	_build_match_screen(data, 0)

## F13 Phase 2 (v11): the server settled the finished online match.
## Forwarded to the match screen, which re-prices the held pot (or
## stores it for the result screen). Ignored when no match is running
## or the match already credited the pot.
func _on_settlement(data: Dictionary) -> void:
	if _match:
		_match.apply_server_settlement(data)

## v8.4: the match authority's result decision. Forwarded to the
## match screen, which renders the authoritative winner (or confirms
## a locally shown one). Ignored when no match is running.
func _on_auth_result(data: Dictionary) -> void:
	if _match:
		_match.apply_authoritative_result(data)

## Leave the lobby before the match starts: tell the room (the
## server dissolves it; the rest get opponent_left), drop the
## connection like a cancelled search, and go home.
func _cancel_lobby() -> void:
	if not _lobby_active:
		return
	Net.send_lobby_leave()
	Net.disconnect_client()
	_close_lobby()
	_show_home()

## Free the lobby popup and clear lobby state (no navigation).
func _close_lobby() -> void:
	if _lobby_active:
		print("[MATCH] LOBBY_ACTIVE false (lobby closed)")
	_lobby_active = false
	_lobby = null
	_lobby_data = {}
	_lobby_elapsed = 0.0
	_lobby_status = null
	_lobby_countdown = null
	_lobby_ready_button = null
	_lobby_row_labels.clear()
	if _lobby_panel:
		_lobby_panel.queue_free()
		_lobby_panel = null

## A room-mate left the lobby (server dissolved the room): the match
## never starts. Guarded on _lobby_active — mid-match disconnects
## are MatchScreen's opponent_left path, never this one.
func _on_lobby_opponent_left() -> void:
	if not _lobby_active:
		return
	_close_lobby()
	_show_home()
	_toast("A player left the lobby — the match was cancelled.")

func _on_play_bot_from_search() -> void:
	# Labelled BOT match — never a fake human (design doc 3.2).
	# Practice: free, zero coins (solo pays nothing in v5).
	_searching_active = false
	Net.disconnect_client()
	_release_preload_for_match() # Dec 20: free page art before the match build peaks
	_clear()
	# Dec 22 crash audit: _clear() only queue_free()s the old
	# screen — building the next one in the same call peaked at
	# old screen + new screen textures together, every entry.
	# One frame lets the old screen actually free first; the
	# veil covers the gap. Abort if a newer transition won.
	var gen := _screen_gen
	await get_tree().process_frame
	if gen != _screen_gen or not is_inside_tree():
		return
	# F2 layer 1: configure BEFORE add_child (see _start_solo).
	_match = MatchScreen.new()
	# v10 Disc Pool: a bot fallback from a Disc Pool search plays
	# Disc Pool; from a Classic search it plays Classic.
	var bot_gm := _search_game_mode
	_match.setup("solo", 1, 0, "BOT", 1, null, -1, 0, 0, true, false, bot_gm) # Dec 17 fix 3/6: direct Bot label is BOT only
	add_child(_match)
	_match.exit_to_home.connect(_on_match_exit_to_home)
	_match.rematch_requested.connect(func() -> void: _start_solo(randi_range(0, 2), bot_gm))
	_toast("Practice vs BOT — clearly labelled, no coins at stake.")

func _cancel_search() -> void:
	_searching_active = false
	_search_mode = ""
	# v11 P2P: cancelling deletes the queue row so a cancelled search
	# is never matched (Net.disconnect_client alone only clears the
	# local objects). No-op on the legacy path.
	if Net.is_p2p_searching():
		Net.cancel_p2p_search()
	Net.disconnect_client()
	# Round 4: sweep ALL search popups, not just _searching — an
	# orphaned popup from an earlier search would otherwise stay
	# visible and look like CANCEL did nothing.
	_free_all_search_popups()
	_searching = null

func _on_queue_failed(message: String) -> void:
	if _vs_active:
		# Dec 21 search recovery: a found match that never
		# connected (ghost, ICE/relay failure, bye, channel
		# rejected, watchdog) is NOT home-and-no-bot any more.
		# Elapsed >= 10 s (or 2 real requeues used): bot now, VS
		# stays up with the bot roster. Elapsed < 10 s: VS back
		# to searching, Net search restarted with the elapsed
		# preserved and the dead match excluded (Net dead set).
		# User cancel/back never reaches here as recovery
		# (_vs_user_cancelled / VS already closed -> home).
		var action := queue_failed_recovery_action(_search_elapsed,
			_vs_recovery_attempts, _vs_found_connecting, _vs_user_cancelled)
		if action != "home" and _vs != null and is_instance_valid(_vs):
			var dead_id := _vs_found_match_id
			if dead_id != "":
				Net.mark_dead_match_id(dead_id)
				_vs_cancelled_match_id = dead_id
			_vs_found_connecting = false
			_vs_found_match_id = ""
			_search_generation += 1 # any stale bot claim dies here
			_bot_fallback_started = false
			_bot_claim_retry_elapsed = 0.0
			_vs_pot = 0
			_vs.setup_search(Save.player_name, Save.level(), _search_players,
				_search_table, _search_game_mode, Save.world_rank)
			if _search_tour_stage != "":
				_vs.set_stage_name(String(TourStages.stage_by_id(_search_tour_stage).get("name", "World Tour")))
				_vs.set_subtitle("WORLD TOUR")
			_searching_active = true
			_search_mode = "internet"
			print("[MATCH] queue_failed recovery action=%s elapsed=%.1f attempts=%d dead=%s msg=%s" % [
				action, _search_elapsed, _vs_recovery_attempts, dead_id, message])
			if action == "bot":
				if _maybe_start_bot_fallback(true):
					return
			else:
				_vs_recovery_attempts += 1
				_toast("Opponent didn't join — searching again…")
				Net.start_p2p_search(Save.player_name, Save.level(), _search_table,
					_search_stake, "4p" if _search_players == 4 else "2p",
					_search_widened, _search_strict, _search_elapsed)
				return
			# Recovery could not start (VS vanished): fall through home.
		# Search itself failed (or user-cancelled): close the VS
		# screen, toast the failure, back to mode select — never
		# a silent stall on the pairing screen.
		_searching_active = false
		_search_mode = ""
		_close_vs()
		_toast(message)
		_return_after_vs()
		return
	if _vs_user_cancelled and not _searching_active and not _lobby_active:
		return # late failure after user cancel: already home, no toast/bot
	if _lobby_active:
		# The match was already found (lobby open) and then the
		# server failed — close the lobby and go home, then toast.
		_close_lobby()
		_show_home()
	if _searching_active:
		_close_search_popup()
	_toast(message)

## L4: the server connection dropped. Only a search in progress cares
## — a mid-match drop is MatchScreen's opponent_left path, and must
## not show a "search failed" toast over a live match.
func _on_connection_lost() -> void:
	if _vs_active:
		_searching_active = false
		_search_mode = ""
		_close_vs()
		_toast("Connection to the matchmaking server was lost — check your connection and try again.")
		_return_after_vs()
		return
	if _lobby_active:
		_close_lobby()
		_show_home()
		_toast("Connection to the matchmaking server was lost — check your connection and try again.")
		return
	if not _searching_active:
		return
	_close_search_popup()
	_toast("Connection to the matchmaking server was lost — check your connection and try again.")

## Shared search-popup teardown (queue_failed / connection_lost /
## invite timeout): clear the flags and free the popup.
##
## ROUND 4 — SINGLE-POPUP INVARIANT (incident 2026-11-28 05:18):
## _join_invite_room and _start_matchmaking used to create a NEW
## search popup WITHOUT closing the old one, so TWO popups could be
## stacked (random search + invite search). _searching pointed at the
## NEW one, the VISIBLE (old) one was orphaned: its timer never
## advanced ("0s" frozen) and its CANCEL/X freed the hidden one, so
## the user perceived "CANCEL does nothing". Teardown therefore
## sweeps EVERY node tagged as a search popup, not just _searching.
## Every search popup is tagged with the "search_popup" meta at
## creation (see _tag_search_popup); the sweep frees them all.
func _close_search_popup() -> void:
	_searching_active = false
	_search_mode = ""
	_free_all_search_popups()
	_searching = null

## Tag a popup dim as a search popup so the sweep/watchdog can find
## it even after _searching has been reassigned or nulled.
func _tag_search_popup(dim: Control) -> void:
	dim.set_meta("search_popup", true)

func _collect_search_popups(node: Node, out: Array) -> void:
	if node is Control and bool(node.get_meta("search_popup", false)):
		out.append(node)
	for c in node.get_children():
		_collect_search_popups(c, out)

func _count_search_popups() -> int:
	var found: Array = []
	_collect_search_popups(self, found)
	return found.size()

func _free_all_search_popups() -> void:
	var found: Array = []
	_collect_search_popups(self, found)
	for p in found:
		if is_instance_valid(p):
			p.queue_free()

## Watchdog force-close (round 4): a search popup is visible but the
## search is dead or its timer has not advanced — close EVERYTHING
## (Net polling too) and tell the player plainly, instead of leaving
## a frozen popup they cannot dismiss. Called from _process.
func _force_close_stuck_search(reason: String) -> void:
	print("[MATCH] WATCHDOG force-closing stuck search popup: %s" % reason)
	if Net.is_p2p_searching():
		Net.cancel_p2p_search()
	Net.disconnect_client()
	_close_search_popup()
	_toast("That search window got stuck — closed it. Try searching again.")

## Watchdog (round 4, every 0.5 s): a visible search popup is only
## legal while a search is running AND its timer is advancing.
##  - popup visible + no active search = orphan (stacked popup from
##    an earlier search) → force-close immediately.
##  - popup visible + active search + timer frozen 5 s = the search
##    branch stopped ticking (e.g. a lobby opened without closing
##    the popup) → force-close with a toast.
## A healthy search advances _search_elapsed every frame, so the
## still-timer resets on every check and never false-fires.
func _watchdog_search_popups() -> void:
	var visible := _count_search_popups()
	if visible == 0:
		_search_watchdog_still = 0.0
		_search_watchdog_last_elapsed = -1.0
		return
	if not _searching_active:
		_force_close_stuck_search("orphan popup (%d visible, no active search)" % visible)
		_search_watchdog_still = 0.0
		_search_watchdog_last_elapsed = -1.0
		return
	if _search_elapsed == _search_watchdog_last_elapsed:
		_search_watchdog_still += 0.5
		if _search_watchdog_still >= 5.0:
			_force_close_stuck_search("timer frozen %.1fs with %d popup(s) visible" % [_search_watchdog_still, visible])
			_search_watchdog_still = 0.0
			_search_watchdog_last_elapsed = -1.0
	else:
		_search_watchdog_last_elapsed = _search_elapsed
		_search_watchdog_still = 0.0

# ---------------------------------------------------------------------- ads

## FREE COINS opens the ladder panel: the five tiers with the current one
## highlighted, today's progress, and the WATCH AD button. (The home
## strip shows the same ladder at a glance.)
## v10.4 NEON (reference free-coins.png): gold "FREE COINS" header,
## "Watch a short video ad to earn free coins!" subtitle, an inner
## reward panel (navy #14223D, blue border) showing the LIVE amount
## you can get, a green Watch button and a blue Cancel button. The
## ladder rows and the button deal text are unchanged — the amount
## shown is always the exact live ad_claim_amount().
func _on_watch_ad_coins() -> void:
	_show_ladder_panel()

func _show_ladder_panel() -> void:
	var parent: Control = _home if _home else self
	# Dec 7 (boss): buttons now 96 tall (was 72/64), so the popup grows
	# 640 -> 700 to fit them.
	var pop: Dictionary = UiKit.popup_window("FREE COINS", Vector2(580, 700))
	parent.add_child(pop["dim"])
	var box: VBoxContainer = pop["box"]
	var sub := UiKit.body_label("Watch a short video ad to earn free coins!", 20)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(sub)
	box.add_child(UiKit.body_label("Every tier pays more than the last — but each tier takes more ads. Watch all the ads a tier needs and its coins are yours, exactly as shown. The ladder resets each day.", 20))
	var tier_names := ["1st tier", "2nd tier", "3rd tier", "4th tier", "5th tier and beyond"]
	var current := Save.ad_current_tier()
	var capped := Save.ad_cap_reached()
	for i in range(5):
		var state := ""
		if capped or i + 1 < current:
			state = "  ✓ done"
		elif i + 1 == current:
			var prog := Save.ad_progress()
			if prog > 0:
				state = "  ◀ YOUR NEXT TIER — %d of %d ads watched" % [prog, Save.ad_ads_needed()]
			else:
				state = "  ◀ YOUR NEXT TIER"
		var row := UiKit.body_label("%s — +%d coins · %d ads%s" % [tier_names[i], Save.AD_LADDER[i], Save.AD_LADDER_ADS[i], state], 22)
		if i + 1 == current and not capped:
			row.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
		box.add_child(row)
	box.add_child(UiKit.muted_label("Today: ◉ %d / %d coins from ads" % [Save.ad_coins_today, Save.DAILY_AD_COIN_CAP], 18))
	# The button states the deal exactly: how many ads are left to watch
	# and the exact coins the tier pays (ad_claim_amount — the cap can
	# shrink it, so the number on the button is the number granted).
	var amount := Save.ad_claim_amount()
	# Inner reward panel (reference): "You can get:" + the LIVE amount.
	var reward := PanelContainer.new()
	reward.add_theme_stylebox_override("panel", UiKit.panel_style(Color(0.078, 0.133, 0.239), Color(0.086, 0.549, 1.0), 16, 2))
	box.add_child(reward)
	var rbox := VBoxContainer.new()
	rbox.add_theme_constant_override("separation", 4)
	reward.add_child(rbox)
	var get_label := UiKit.body_label("You can get:", 20)
	get_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rbox.add_child(get_label)
	if capped:
		rbox.add_child(UiKit.muted_label("Daily limit reached — come back tomorrow.", 20))
	else:
		rbox.add_child(UiKit.title_label("◉ +%d" % amount, 36))
	var remaining := Save.ad_ads_remaining()
	var watch_text := "COME BACK TOMORROW"
	if not capped:
		if Save.ad_progress() > 0:
			watch_text = "WATCH %d MORE %s — +%d COINS" % [remaining, "AD" if remaining == 1 else "ADS", amount]
		else:
			watch_text = "WATCH %d %s — +%d COINS" % [remaining, "AD" if remaining == 1 else "ADS", amount]
	var watch := UiKit.green_button(watch_text, 24)
	# Dec 7 (boss): thin long buttons -> the Disc Pool size, 420x96 centred.
	watch.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	watch.custom_minimum_size = Vector2(420, 96)
	if capped:
		watch.disabled = true
	watch.pressed.connect(func() -> void:
		UiKit.close_popup(pop["dim"])
		Ads.show_rewarded("coins"))
	box.add_child(watch)
	var cancel := UiKit.dark_button("Cancel", 24)
	# Dec 7 (boss): thin long buttons -> the Disc Pool size, 420x96 centred.
	cancel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	cancel.custom_minimum_size = Vector2(420, 96)
	cancel.pressed.connect(func() -> void: UiKit.close_popup(pop["dim"]))
	box.add_child(cancel)
	box.add_child(UiKit.body_label("Ads are the main way to earn coins — solo practice pays none, online matches pay the pot.", 16))
	pop["close"].pressed.connect(func() -> void: UiKit.close_popup(pop["dim"]))

## Daily bonus: claimable ONLY by watching an ad (v5 — no free coin/gem
## grant). v10.4 NEON (reference daily-rewards.png): the Free Rewards
## tile opens a 7-day calendar — Day 1-7 cards (Day 5 pays 10 gems,
## Day 7 wears the gold star, 500 coins), today highlighted, claimed
## days checked, future days locked. The Claim button watches the ad
## first, exactly as before; the grant still happens in
## _on_rewarded_earned via Save.claim_daily().
func _on_watch_ad_daily() -> void:
	_show_daily_rewards()

static func _fmt_num(n: int) -> String:
	var t := str(n); var out := ""
	while t.length() > 3:
		out = "," + t.right(3) + out; t = t.left(t.length() - 3)
	return t + out

func _show_daily_rewards() -> void:
	var parent: Control = _home if _home else self
	# Dec 7 (boss): the claim/done button is now 96 tall (was 64/72),
	# so the popup grows 460 -> 500 to fit it.
	var pop: Dictionary = UiKit.popup_window("DAILY REWARDS", Vector2(600, 500))
	parent.add_child(pop["dim"])
	var box: VBoxContainer = pop["box"]
	var sub := UiKit.body_label("Login every day and collect amazing rewards!", 20)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(sub)
	var today_day := Save.daily_today_day()
	var claimed := not Save.can_claim_daily()
	var cards := HBoxContainer.new()
	cards.add_theme_constant_override("separation", 6)
	box.add_child(cards)
	for day in range(1, 8):
		var reward := Save.daily_reward_for_day(day)
		var is_today := day == today_day
		var is_claimed := day < today_day or (is_today and claimed)
		var card := PanelContainer.new()
		var bg := Color(0.094, 0.133, 0.220) # #182238 locked
		var border := Color(0.224, 0.267, 0.353) # #39445A
		if is_claimed:
			bg = Color(0.071, 0.220, 0.180) # #12382E
			border = Color(0.0, 0.839, 0.561) # #00D68F
		elif is_today:
			bg = Color(0.078, 0.133, 0.239) # #14223D
			border = Color(0.0, 0.839, 0.561) # #00D68F
		card.add_theme_stylebox_override("panel", UiKit.panel_style(bg, border, 12, 2))
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cards.add_child(card)
		var cbox := VBoxContainer.new()
		cbox.add_theme_constant_override("separation", 2)
		card.add_child(cbox)
		cbox.add_child(UiKit.muted_label("Day %d" % day, 14))
		# Dec31: exact amount + coin icon for coins, gem icon for gems. No bucket/glyph icons.
		var icon := TextureRect.new()
		icon.texture = preload("res://art/wheel_user/gem.png") if int(reward["gems"]) > 0 else preload("res://art/wheel_user/coins.png")
		icon.custom_minimum_size = Vector2(54, 54)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var icon_wrap := CenterContainer.new()
		icon_wrap.add_child(icon)
		cbox.add_child(icon_wrap)
		var amt := Label.new()
		if int(reward["gems"]) > 0:
			amt.text = "%d GEMS" % int(reward["gems"])
			amt.add_theme_color_override("font_color", Color(0.0, 0.898, 1.0))
		else:
			amt.text = "%s COINS" % _fmt_num(int(reward["coins"]))
			amt.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
		amt.add_theme_font_size_override("font_size", 15)
		amt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		amt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cbox.add_child(amt)
		if is_claimed:
			var check := UiKit.muted_label("✓", 16)
			check.add_theme_color_override("font_color", Color(0.0, 0.839, 0.561))
			cbox.add_child(check)
		elif is_today:
			var today_tag := UiKit.muted_label("TODAY", 12)
			today_tag.add_theme_color_override("font_color", Color(0.0, 0.839, 0.561))
			cbox.add_child(today_tag)
		else:
			cbox.add_child(UiKit.muted_label("—", 14))
	# Today's Reward panel (reference: purple #321078, gold border).
	var today_panel := PanelContainer.new()
	today_panel.add_theme_stylebox_override("panel", UiKit.panel_style(Color(0.35, 0.04, 0.09), UiKit.GOLD, 16, 2)) # Dec 16: royal red, never purple
	box.add_child(today_panel)
	var tbox := VBoxContainer.new()
	tbox.add_theme_constant_override("separation", 6)
	today_panel.add_child(tbox)
	tbox.add_child(UiKit.title_label("Today's Reward", 24))
	var treward := Save.daily_reward_for_day(today_day)
	var tlabel := UiKit.body_label("", 24)
	if int(treward["gems"]) > 0:
		tlabel.text = "+%d GEMS" % int(treward["gems"])
	else:
		tlabel.text = "+%s COINS" % _fmt_num(int(treward["coins"]))
	tlabel.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tbox.add_child(tlabel)
	if claimed:
		var done := UiKit.dark_button("CLAIMED ✓", 22)
		# Dec 7 (boss): thin long buttons -> the Disc Pool size, 420x96 centred.
		done.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		done.custom_minimum_size = Vector2(420, 96)
		done.disabled = true
		tbox.add_child(done)
		tbox.add_child(UiKit.muted_label("Come back tomorrow!", 16))
	else:
		var claim := UiKit.green_button("Claim Reward", 24)
		# Dec 7 (boss): thin long buttons -> the Disc Pool size, 420x96 centred.
		claim.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		claim.custom_minimum_size = Vector2(420, 96)
		claim.pressed.connect(func() -> void:
			UiKit.close_popup(pop["dim"])
			Ads.show_rewarded("daily_bonus"))
		tbox.add_child(claim)
	pop["close"].pressed.connect(func() -> void: UiKit.close_popup(pop["dim"]))

## Every rewarded ad pays from the ladder; the daily cap (2,500) is the
## only limit. Two paths:
##  * "coins" (FREE COINS ladder): a tier pays out only after ALL its
##    ads are watched (2 for tier 1, 3 for tier 2, then 4, 5, 6).
##    Intermediate ads pay nothing; the last ad grants exactly the
##    amount the button showed (Save.ad_claim_amount()).
##  * Every other reason (Daily Bonus, Aim-Assist, broke-panel, solo-win,
##    win-double) pays one tier per ad, on top of unlocking its own
##    reward — unchanged.
func _on_rewarded_earned(reason: String, simulated: bool) -> void:
	# v9 rewards: the Coin Rewards bonus is granted ONLY by the popup,
	# and only after its ad earned — never the ladder. Forward and
	# return so the generic ladder grant below never double-pays it.
	if reason == CoinRewardsPopup.REWARDED_REASON:
		if is_instance_valid(_coin_rewards):
			_coin_rewards.on_ad_earned(simulated)
		return
	# Dec 19 chest ad gate: the chest popup grants exactly the
	# shown chest reward itself when its ad earns — never the
	# ladder on top, never a second credit from here.
	if reason == Chests.REWARDED_REASON:
		# (No refresh/sync here: this handler runs before the
		# popup's own grant; the popup close handlers refresh
		# home and sync the new balance afterwards.)
		return
	# Dec 15: the Win/Lose Coin Rewards ad pays EXACTLY the frozen
	# bonus/refund amount the page showed — never the ad ladder.
	if reason == "winlose_close":
		return # Dec 16: X-close ad pays nothing, just closes after the ad
	if reason.begins_with("shop_"):
		return # Dec 21: Royal Rewards grant in the shop itself, no ladder
	if reason == "winlose_extra" or reason == "winlose_small":
		if is_instance_valid(_winlose_flow):
			var paid2: int = _winlose_flow.on_optional_ad_earned()
			if paid2 > 0:
				_toast("+%d coins credited!%s" % [paid2, " (test ad simulated)" if simulated else ""])
		if _home:
			_home.refresh()
			Accounts.sync_to_cloud()
		return
	if reason == "winlose_bonus" or reason == "winlose_refund":
		if is_instance_valid(_winlose_flow):
			var paid: int = _winlose_flow.on_bonus_ad_earned()
			if paid > 0:
				_toast("+%d coins credited!%s" % [paid, " (test ad simulated)" if simulated else ""])
		if _home:
			_home.refresh()
			Accounts.sync_to_cloud()
		return
	var sim := " (test ad simulated)" if simulated else ""
	if reason == "coins":
		# FREE COINS ladder: count this ad toward the current tier.
		# Nothing is granted until the tier's last ad — then the exact
		# amount the button showed is paid, once.
		var needed := Save.ad_ads_needed()
		var amount := Save.ad_claim_amount()
		var progress := Save.record_ladder_ad_progress()
		if progress < needed:
			_toast("Ad %d of %d watched — %d more for +%d coins.%s" % [progress, needed, needed - progress, amount, sim])
		else:
			Save.reset_ladder_progress()
			if amount > 0:
				Save.add_coins(amount)
				Save.record_ad_reward(amount)
				_toast("+%d coins from the ad ladder!%s" % [amount, sim])
			else:
				Save.record_ad_reward(0)
				_toast("Daily ad limit reached — no more ad coins today.%s" % sim)
		if _home:
			_home.refresh()
			Accounts.sync_to_cloud()
		return
	var ladder := Save.ad_next_reward()
	if ladder > 0:
		Save.add_coins(ladder)
		Save.record_ad_reward(ladder)
	else:
		Save.record_ad_reward(0)
	if reason == "broke_coins":
		# v11 coin loop: the broke-panel ad pays the normal ladder, like
		# "coins" — the return to matchmaking is handled below.
		_toast("+%d coins from the ad ladder!%s" % [ladder, sim] if ladder > 0 else "Daily ad limit reached — no more ad coins today.%s" % sim)
	elif reason == "not_enough_coins":
		# v10-lucky: the offer popup's ad pays the normal ladder, like
		# "coins" — the player retries the entry with the new balance.
		_toast("+%d coins from the ad! Try the entry again.%s" % [ladder, sim] if ladder > 0 else "Daily ad limit reached — no more ad coins today.%s" % sim)
	elif reason == "aim_assist":
		Save.aim_assist_ads_progress += 1
		if Save.aim_assist_ads_progress >= AdsConfig.AIM_ASSIST_ADS_NEEDED:
			Save.aim_assist_ads_progress = 0
			Save.grant_aim_assist(1.0)
			_toast("Aim-Assist active for 1 hour!%s%s" % [(" +%d coins" % ladder) if ladder > 0 else "", sim])
		else:
			_toast("Ad %d of 2 watched — one more for 1 hour of Aim-Assist.%s" % [Save.aim_assist_ads_progress, sim])
		Save.save()
	elif reason == "daily_bonus":
		var reward := Save.claim_daily()
		var coins_got := int(reward["coins"])
		var gems_got := int(reward["gems"])
		if coins_got > 0 or gems_got > 0:
			var parts := ""
			if coins_got > 0:
				parts += "+%d coins" % coins_got
			if gems_got > 0:
				if parts != "":
					parts += " + "
				parts += "+%d gems" % gems_got
			_toast("Daily bonus %s!%s%s" % [parts, (" (+%d ad coins)" % ladder) if ladder > 0 else "", sim])
		else:
			_toast("Daily bonus already claimed.")
		Save.save()
	elif reason == "winlose_chest" or reason == "winlose_support":
		_toast("+%d coins from the ad!%s" % [ladder, sim] if ladder > 0 else "Daily ad limit reached — no more ad coins today.%s" % sim)
	elif reason == "double_win":
		# Win-screen doubling: the ladder payment above already applied
		# (each double ad pays the ladder too and advances it); the
		# match screen counts the ad toward the 2 needed to double.
		if _match:
			_match.on_double_ad_watched()
	elif reason == "solo_win":
		# v8: a solo win's one ad — the ladder payment above already
		# applied. Tell the win screen so its EARN button shows EARNED.
		if _match:
			_match.on_solo_win_ad_watched()
		_toast("+%d coins from the ad!%s" % [ladder, sim] if ladder > 0 else "Daily ad limit reached — no more ad coins today.%s" % sim)
	if _home:
		_home.refresh()
		Accounts.sync_to_cloud()
	# v11 coin loop: the broke-panel ad paid — if the balance now covers
	# the minimum stake, take the player back to matchmaking. The flag
	# is only ever set by the broke panel, so a home-screen ad never
	# hijacks the player into a stake picker.
	if _coin_loop_return != "" and (reason == "broke_coins" or reason == "daily_bonus"):
		var dest := _coin_loop_return
		_coin_loop_return = ""
		if CoinLoop.can_stake(Save.coins):
			_toast("You're back in the game — ◉ %d coins!" % Save.coins)
			if dest == "online":
				_show_online_stake()

func _on_rewarded_failed(reason: String) -> void:
	# v9 rewards: the popup shows its own error and stays open for a
	# retry — no toast, no grant.
	if reason == CoinRewardsPopup.REWARDED_REASON:
		if is_instance_valid(_coin_rewards):
			_coin_rewards.on_ad_failed()
		return
	# Dec 19 chest ad gate: the chest popup shows its own honest
	# no-reward message and the chest stays claimable — no toast.
	if reason == Chests.REWARDED_REASON:
		return
	if reason.begins_with("shop_"):
		return # shop shows its own honest no-reward message
	if reason == "broke_coins":
		# v11 coin loop: the recovery ad failed — no return to queue;
		# the player stays broke and can retry from the broke panel.
		_coin_loop_return = ""
	if reason == "solo_win" and _match:
		_match.on_solo_win_ad_failed()
	elif reason == "double_win" and _match:
		# F8: a failed double ad must re-enable the DOUBLE (and pot-0
		# EARN) button, mirroring the solo-win path above — otherwise
		# the offer is dead for the rest of the win screen. Dispatched
		# at runtime, not as a direct call, because on_double_ad_failed
		# lives in MatchScreen (match.gd): until that method exists
		# this branch is a safe no-op; once it lands (mirror of
		# on_solo_win_ad_failed) the button is re-enabled.
		if _match.has_method("on_double_ad_failed"):
			Callable(_match, "on_double_ad_failed").call()
	# Dec 18: guests watch ads too, so a failure is a real
	# no-fill/early-close — say so plainly.
	_toast("Ad didn't load — no reward. Try again later.")

# --------------------------------------------------------------------- toast

func _toast(text: String) -> void:
	# The old label may already be freed (e.g. _clear() freed it with
	# the screen) — `if _toast_label` alone does NOT catch a freed
	# instance, so check validity before queue_free (SCRIPT ERROR fix).
	if is_instance_valid(_toast_label):
		_toast_label.queue_free()
	_toast_label = Label.new()
	_toast_label.z_index = 200 # Jan 1: above stage cards (z 10) — a gate refusal must be seen
	_toast_label.text = text
	_toast_label.add_theme_font_size_override("font_size", 22)
	_toast_label.add_theme_color_override("font_color", Color(1, 0.9, 0.5))
	_toast_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	_toast_label.add_theme_constant_override("shadow_offset_x", 2)
	_toast_label.add_theme_constant_override("shadow_offset_y", 2)
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_toast_label.offset_top = -120
	_toast_label.offset_bottom = -80
	_toast_label.offset_left = -340
	_toast_label.offset_right = 340
	add_child(_toast_label)
	var label := _toast_label
	var t := Timer.new()
	t.wait_time = 2.5
	t.one_shot = true
	t.timeout.connect(func() -> void:
		# Capture the label itself: the shared _toast_label may
		# already point at a NEWER toast by the time this fires,
		# and freeing that one would eat the fresh message.
		if is_instance_valid(label):
			label.queue_free()
		if _toast_label == label:
			_toast_label = null)
	add_child(t)
	t.start()

# ------------------------------------------------------------ screenshot mode

func _run_shot_mode() -> void:
	match _shot_mode:
		"home":
			_show_home()
			_capture_after(1.5)
		"shop", "shop_scroll":
			_open_shop()
			if _shot_mode == "shop_scroll":
				await get_tree().create_timer(0.6).timeout
				_scroll_first_to_bottom(self)
			_capture_after(1.5)
		"equip_scroll":
			_show_home()
			_open_equipment()
			await get_tree().create_timer(0.6).timeout
			_scroll_first_to_bottom(self)
			_capture_after(1.4)
		"howto":
			_show_home()
			_open_howto()
			_capture_after(1.5)
		"equipment", "equip_boards", "equip_pucks", "equip_powers", "striker_modal":
			# Dec 14 night: equipment tabs + striker modal.
			_open_equipment()
			_equipment.tab = {"equipment": 0, "equip_boards": 1,
				"equip_pucks": 2, "equip_powers": 3, "striker_modal": 0}[_shot_mode]
			_equipment._rebuild()
			if _shot_mode == "striker_modal":
				_equipment._striker_modal(ShopData.striker20(13))
			_capture_after(1.4)
		"winbanner", "losebanner":
			var flow = preload("res://scripts/win_lose_flow.gd").new()
			flow.won = _shot_mode == "winbanner"
			flow.win_coins = 200
			flow.coins_claimable = 200
			flow.bonus_base = 200
			flow.chest_awarded = true
			flow.entry_fee = 100
			flow.player_name = Save.player_name
			flow.opponent_name = "BOT"
			add_child(flow)
			flow.show_banner()
			_capture_after(1.6)
		"friends":
			_open_friends_page()
			_capture_after(1.2)
		"leaderboard":
			_open_leaderboard_page()
			_capture_after(1.2)
		"pass":
			_show_bms_pass()
			_capture_after(1.2)
		"profile":
			_show_home()
			_show_profile()
			_capture_after(1.4)
		"settings":
			_show_home()
			_home._settings()
			_capture_after(1.2)
		"stages":
			_show_stage_carousel("classic")
			_capture_after(1.2)
		"freestyle_cards":
			_show_stage_carousel("freestyle")
			_capture_after(1.2)
		"freestyle_match":
			_start_solo(1, "freestyle")
			_capture_after(1.6)
		"boot":
			var intro = LaunchIntroVideoScript.new()
			add_child(intro)
			_capture_after(0.8)
		"match":
			_start_solo(1)
			_demo_shot_and_capture()
		"botmatch":
			# Matchmaking-fallback bot: name + flag + level in HUD.
			_show_home()
			_search_stake = 100
			_search_game_mode = "classic"
			_search_players = 2
			_show_vs_search()
			_bot_fallback_started = true
			_start_bot_fallback_match(true) # shot mode: no server claim
			_capture_after(3.2)
		"vs_bot":
			_show_home()
			_search_stake = 100
			_search_game_mode = "classic"
			_search_players = 2
			_show_vs_search()
			_bot_fallback_started = true
			_start_bot_fallback_match(true) # shot mode: no server claim
			_capture_after(0.9)
		"pockets":
			# Pocket realism proof: small stacked pieces in holes.
			_start_solo(1)
			await get_tree().create_timer(0.8).timeout
			for kind in ["white", "black", "queen", "white", "black"]:
				_match.board_view.add_to_pocket(kind, 0)
			for kind in ["black", "white", "queen"]:
				_match.board_view.add_to_pocket(kind, 3)
			_capture_after(0.6)
		"aim":
			# Aim guide preview: local turn, striker placed, aim state
			# forced on so the capture shows the dotted line, the orange
			# arrow and the striker halo.
			_start_solo(1)
			_demo_aim_and_capture()
		"playchoice":
			# Dec 15: Play page removed — this shot is home now,
			# with WORLD TOUR / NEARBY / SEARCH FRIEND on it.
			_show_home()
			_capture_after(1.0)
		"search":
			# Random search (2026-11-28): the VS pairing screen, not
			# the old FINDING OPPONENT popup — the popup and its bot
			# fallback are gone. Queue-failed disconnected so the
			# screen stays up (no server here).
			_show_home()
			Net.queue_failed.disconnect(_on_queue_failed)
			_start_matchmaking(0)
			_capture_after(1.2)
		"vs_search":
			# VS pairing screen, searching state (canned, frozen).
			_debug_vs("search", 2)
			_capture_after(1.0)
		"vs_found":
			# VS pairing screen, opponent just found (frozen).
			_debug_vs("found", 2)
			_capture_after(1.0)
		"vs_burst":
			# VS pairing screen, coin burst mid-flight (frozen).
			_debug_vs("burst", 2)
			_capture_after(1.0)
		"vs_rain":
			# VS chest mid-animation: lid open, coins falling in.
			_debug_vs("rain", 2)
			_capture_after(1.0)
		"vs_pile":
			# VS pairing screen, pot pile at rest (frozen).
			_debug_vs("pile", 2)
			_capture_after(1.0)
		"vs_4p":
			# VS pairing screen, 4-player doubles searching (frozen).
			_debug_vs("search", 4)
			_capture_after(1.0)
		"ladder":
			# Home + the free-coins ladder panel (tiers + current highlight).
			_show_home()
			_show_ladder_panel()
			_capture_after(1.0)
		"stake":
			# Home + the online stake picker.
			_show_home()
			_show_online_stake()
			_capture_after(1.0)
		"nearby":
			# v6: the NEARBY (LAN) screen — HOST / JOIN + server address.
			_open_nearby()
			_capture_after(1.0)
		"lanhost":
			# v6: the HOSTING ON WI-FI popup (stake 100, from the home screen).
			_show_home()
			_start_lan_host(100)
			_capture_after(1.0)
		"search4p":
			# v6: 4-player doubles search — same as "search" but the 4p
			# VS screen (two cards per side, team pot).
			_show_home()
			Net.queue_failed.disconnect(_on_queue_failed)
			_start_matchmaking(100, "", 4)
			_capture_after(1.2)
		"win":
			# v6: the premium win screen — force an online win (stake
			# 100 + 100) on a solo match so the pot + DOUBLE offer show.
			_start_solo(1)
			_demo_win_and_capture()
		"login":
			# v7: the login screen (mandatory — first screen).
			_show_entry()
			_capture_after(1.0)
		"entry":
			# v10.1: the fresh-install entry screen over the loading
			# screen, exactly as a fresh install sees it (the intro
			# already played). In-memory flags only — nothing is
			# saved; the process quits right after the capture.
			Save.entry_choice_made = false
			Save.player_name = "Player"
			Save.account_gmail = ""
			Save.session_refresh_token = ""
			_show_loading("LOADING GAME", "Starting…")
			_show_entry()
			_capture_after(1.0)
		"invitebox":
			# v7: home with the invite box open (canned invites: one 2p,
			# one 4p incoming, one sent, two search results).
			_show_home()
			_demo_invite_box()
			_capture_after(1.2)
		"invite":
			# v7: accepting an invite — the invite box open with the
			# stake picker on top (inviter chooses the stake both sides put in).
			_show_home()
			_demo_invite_box()
			_show_stake_picker(func(stake: int) -> void: pass,
				"Invite Nimal to a 1 vs 1 match — choose the stake. Your friend puts in exactly the same stake. Winner takes the pot.")
			_capture_after(1.2)
		"invite4p":
			# v7: 4-player invite — two friends selected for 4P with the
			# SEND 4-PLAYER INVITE button showing.
			_show_home()
			_demo_invite_box_4p()
			_capture_after(1.2)
		"tour":
			# v10: the roster is gone — the loading screen instead.
			_show_loading("FINDING AN OPPONENT", "World Tour — high stake, big-level opponent with a paid disc.")
			_capture_after(1.0)
		"intro":
			# v10 launch: the animated intro, frozen just into the
			# clip (0.35 s — the logo scaling/fading in, the first
			# frame a player sees after the boot splash hands over).
			_show_intro_frozen(0.35)
			_capture_after(0.5)
		"introshine":
			# v10 launch: the intro mid-shine (logo full size, gold
			# shine sweeping across) — the middle of the 2.5 s clip.
			_show_intro_frozen(1.4)
			_capture_after(0.5)
		"introend":
			# v101: the animated intro frozen at its END (2.5 s) —
			# the logo block at full size, exactly centred — the
			# frame the launch-centre check proves.
			_show_intro_frozen(2.5)
			_capture_after(0.5)
		"loading":
			# v10: the solo loading screen (tap SOLO -> this -> board).
			_show_loading("GETTING READY", "Solo — free practice vs a random bot.")
			_capture_after(1.0)
		"loading25":
			# Loading screen frozen at 25 % (proof the bar fills).
			_show_loading("LOADING GAME", "Starting…")
			_loading.snap_progress(0.25)
			_capture_after(0.3)
		"loading60":
			# Loading screen frozen at 60 %.
			_show_loading("LOADING GAME", "Starting…")
			_loading.snap_progress(0.60)
			_capture_after(0.3)
		"loading90":
			# Loading screen frozen at 90 %.
			_show_loading("LOADING GAME", "Starting…")
			_loading.snap_progress(0.90)
			_capture_after(0.3)
		"loadinglive":
			# Loading screen mid-fill, live (no snap): captured 0.75 s
			# in, the bar must be about half full — proof the real
			# animation runs, not just the frozen values.
			_show_loading("LOADING GAME", "Starting…")
			_capture_after(0.75)
		"tourwin0":
			# v10: a World Tour win with stake 0 — the earn offer, never ◉ 0.
			Save.coins = 1000
			_start_tour_board(WorldTour.BOTS[0], 0)
			_demo_tour_win_and_capture()
		"googlepending":
			# v10: the login screen with a Google sign-in pending over
			# 60 s — RETRY + CANCEL.
			Accounts.debug_begin_login_pending("google")
			_show_entry()
			if _entry != null:
				_entry.show_recovery_ui()
			_capture_after(1.0)
		"tourmatch":
			# v8: a World Tour match in progress (Arjun, stake 100).
			Save.coins = 1000
			_start_tour_board(WorldTour.BOTS[0], 100)
			_demo_shot_and_capture()
		"tourwin":
			# v8: a World Tour win (stake 100 + 100) — pot + DOUBLE offer.
			Save.coins = 1000
			_start_tour_board(WorldTour.BOTS[0], 100)
			_demo_tour_win_and_capture()
		"solowin":
			# v8: a solo win — premium win screen with the WATCH AD offer.
			_start_solo(1)
			_demo_solo_win_and_capture()
		_:
			_show_home()
			_capture_after(1.5)

func _demo_win_and_capture() -> void:
	# Wait for the match to be live, then force an online win so the
	# premium win screen (pot + COLLECT + DOUBLE) shows for the capture.
	var waited := 0.0
	while waited < 9.0:
		await get_tree().create_timer(0.5).timeout
		waited += 0.5
		if _match == null:
			_capture()
			return
		if _match.phase == "place":
			break
	if _match and _match.phase == "place":
		_match.mode = "online"
		_match.your_stake = 100
		_match.opp_stake = 100
		# v10 launch: the demo forces a win without playing a shot,
		# so say a real shot was played — otherwise the v8
		# phantom-win gate turns the forced win into the
		# "Opponent didn't join" cancel and no winner screen shows.
		_match._any_real_shot = true
		_match.rules_state["over"] = true
		_match.rules_state["winner"] = 0
		_match._show_result()
		await get_tree().create_timer(0.8).timeout
	_capture()

func _demo_solo_win_and_capture() -> void:
	# Wait for the match to be live, then force a solo win so the
	# premium win screen (practice win + WATCH AD offer) shows.
	var waited := 0.0
	while waited < 9.0:
		await get_tree().create_timer(0.5).timeout
		waited += 0.5
		if _match == null:
			_capture()
			return
		if _match.phase == "place":
			break
	if _match and _match.phase == "place":
		_match.rules_state["over"] = true
		_match.rules_state["winner"] = 0
		_match._show_result()
		await get_tree().create_timer(0.8).timeout
	_capture()

func _demo_tour_win_and_capture() -> void:
	# The tour match is already running (mode "tour", stakes 100 + 100
	# locked at start) — force the win so the pot + DOUBLE offer show.
	var waited := 0.0
	while waited < 9.0:
		await get_tree().create_timer(0.5).timeout
		waited += 0.5
		if _match == null:
			_capture()
			return
		if _match.phase == "place":
			break
	if _match and _match.phase == "place":
		_match.rules_state["over"] = true
		_match.rules_state["winner"] = 0
		_match._show_result()
		await get_tree().create_timer(0.8).timeout
	_capture()

func _demo_invite_box() -> void:
	# Canned invite data for the screenshot only (no Supabase here):
	# one 2p invite, one 4p invite, one sent invite, two search results.
	Friends.incoming = [
		{"id": "inv-1", "group_id": "grp-1", "from_id": "p-nimal", "to_id": "me",
			"from_name": "Nimal", "to_name": "Player", "mode": "2p", "stake": 100,
			"status": "pending", "created_at": "2026-11-22T13:00:00+00:00"},
		{"id": "inv-2", "group_id": "grp-2", "from_id": "p-saman", "to_id": "me",
			"from_name": "Saman", "to_name": "Player", "mode": "4p", "stake": 200,
			"status": "pending", "created_at": "2026-11-22T13:05:00+00:00"},
	]
	Friends.outgoing = [
		{"id": "inv-3", "group_id": "grp-3", "from_id": "me", "to_id": "p-kasun",
			"from_name": "Player", "to_name": "Kasun", "mode": "2p", "stake": 50,
			"status": "pending", "created_at": "2026-11-22T12:55:00+00:00"},
	]
	if _home:
		_home._search_results = [
			{"id": "p-nimal", "display_name": "Nimal", "level": 3},
			{"id": "p-saman", "display_name": "Saman", "level": 5},
		]
		_home._toggle_invite_box()

func _demo_invite_box_4p() -> void:
	_demo_invite_box()
	if _home:
		_home._selected_4p = {
			"p-nimal": {"id": "p-nimal", "display_name": "Nimal", "level": 3},
			"p-saman": {"id": "p-saman", "display_name": "Saman", "level": 5},
		}
		_home._refresh_invite_box()

## VS pairing screenshot helper (shot mode only): a frozen VS screen
## in a named state, with a canned 2p/4p pairing. Never used by the
## game itself — the real screen is driven by Net.match_found.
func _debug_vs(state_name_want: String, players: int) -> void:
	var vs := VsPairingScreen.new()
	vs.setup_search("Bm", 2, players, 1)
	add_child(vs)
	_vs = vs
	_vs_active = true
	var payload := {"mode": "2p", "opponent": "vishan", "opp_level": 1,
		"you_break": true, "opp_stake": 100, "match_id": "debug-vs",
		"players": [{"id": "id-me", "name": "Bm", "level": 2, "stake": 100, "seat": 0},
			{"id": "id-opp", "name": "vishan", "level": 1, "stake": 100, "seat": 1}]}
	if players == 4:
		payload = {"mode": "4p", "your_seat": 0, "breaker_seat": 0, "match_id": "debug-vs",
			"players": [{"id": "a", "name": "Bm", "level": 2, "stake": 100, "seat": 0},
				{"id": "b", "name": "vishan", "level": 1, "stake": 100, "seat": 1},
				{"id": "c", "name": "Nimal", "level": 3, "stake": 100, "seat": 2},
				{"id": "d", "name": "Saman", "level": 5, "stake": 100, "seat": 3}]}
	vs.debug_freeze(state_name_want, payload)

func _scroll_first_to_bottom(node: Node) -> void:
	for c in node.get_children():
		if c is ScrollContainer:
			(c as ScrollContainer).scroll_vertical = 100000
			return
		_scroll_first_to_bottom(c)

func _capture_after(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout
	_capture()

func _demo_shot_and_capture() -> void:
	# Wait until it is the local player's turn (the AI may break first),
	# then take a real shot from the bottom baseline so the screenshot
	# shows a game in progress (coins scattered, not the setup).
	var waited := 0.0
	while waited < 9.0:
		await get_tree().create_timer(0.5).timeout
		waited += 0.5
		if _match == null:
			_capture()
			return
		if _match.phase == "place" and int(_match.rules_state["turn"]) == 0:
			break
	if _match and _match.phase == "place":
		_match._striker["pos"] = Vector2(360.0, CarromPhysics.baseline_y(0))
		var dir: Vector2 = (CarromPhysics.BOARD_CENTER - _match._striker["pos"]).normalized()
		_match._shoot(dir, 0.95, false)
		await get_tree().create_timer(2.6).timeout
	_capture()

func _demo_aim_and_capture() -> void:
	# Wait until it is the local player's turn (the AI may break first),
	# then place the striker and force the aim state on for the capture.
	var waited := 0.0
	while waited < 9.0:
		await get_tree().create_timer(0.5).timeout
		waited += 0.5
		if _match == null:
			_capture()
			return
		if _match.phase == "place" and int(_match.rules_state["turn"]) == 0:
			break
	if _match and _match.phase == "place":
		_match._striker["pos"] = Vector2(360.0, CarromPhysics.baseline_y(0))
		var dir: Vector2 = (CarromPhysics.BOARD_CENTER - _match._striker["pos"]).normalized()
		_match.board_view.aim_visible = true
		_match.board_view.aim_from = _match._striker["pos"]
		_match.board_view.aim_dir = dir
		_match.board_view.aim_power = 0.6
		_match.board_view.your_turn = true
		await get_tree().create_timer(0.4).timeout
	_capture()

func _capture() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	var path := _shot_out if _shot_out != "" else "user://shot.png"
	var err := img.save_png(path)
	print("SHOT_SAVED ", path, " err=", err, " size=", img.get_size())
	get_tree().quit()

func _show_adfree_popup() -> void:
	var s := get_viewport_rect().size
	var dim := ColorRect.new()
	dim.color = Color(0,0,0,0.65)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.z_index = 90
	add_child(dim)
	var panel := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.35,0.05,0.08)
	sb.border_color = Color(1,0.8,0.25)
	sb.set_border_width_all(6)
	sb.set_corner_radius_all(36)
	panel.add_theme_stylebox_override("panel", sb)
	panel.size = Vector2(s.x*0.86, 520)
	panel.position = Vector2(s.x*0.07, s.y*0.5-260)
	panel.z_index = 91
	panel.pivot_offset = panel.size*0.5
	panel.scale = Vector2(0.8,0.8)
	add_child(panel)
	create_tween().tween_property(panel,"scale",Vector2.ONE,0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var bal := int(Save.coins)
	var l := Label.new()
	l.text = "NO ADS!\n\nAd-free for 1 hour\nPrice: 100,000 coins\nYour coins: " + str(bal)
	if bal < 100000:
		l.text += "\n\nNot enough coins"
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", load("res://art/royal/Cinzel-Bold.ttf"))
	l.add_theme_font_size_override("font_size", 40)
	l.add_theme_color_override("font_color", Color.WHITE)
	l.size = Vector2(panel.size.x-40, 300)
	l.position = panel.position + Vector2(20,40)
	l.z_index = 92
	add_child(l)
	var close := func() -> void:
		dim.queue_free(); panel.queue_free(); l.queue_free()
	var mk := func(t: String, x: float, col: Color, dis: bool, fn: Callable) -> Button:
		var b := Button.new()
		b.text = t
		b.disabled = dis
		b.modulate = Color(0.55,0.55,0.55) if dis else Color.WHITE
		var bs := StyleBoxFlat.new()
		bs.bg_color = col
		bs.border_color = Color(1,0.85,0.35)
		bs.set_border_width_all(4)
		bs.set_corner_radius_all(24)
		b.add_theme_stylebox_override("normal", bs)
		b.add_theme_stylebox_override("disabled", bs)
		b.add_theme_font_override("font", load("res://art/royal/Cinzel-Bold.ttf"))
		b.add_theme_font_size_override("font_size", 36)
		b.add_theme_color_override("font_color", Color.WHITE)
		b.size = Vector2(230, 84)
		b.position = panel.position + Vector2(x, 390)
		b.z_index = 92
		add_child(b)
		b.pressed.connect(fn)
		return b
	var buy_btn: Button
	var cancel_btn: Button
	var x_btn: Button
	var close_all := func() -> void:
		close.call(); buy_btn.queue_free(); cancel_btn.queue_free(); x_btn.queue_free()
	buy_btn = mk.call("AD-FREE 1H", 40, Color(0.1,0.65,0.2), bal < 100000, func() -> void:
		# Dec 18: same ShopData rule as the shop card — coins are
		# taken only when the real ad-free hour is granted.
		var res := ShopData.buy_adfree(Save)
		_toast(String(res.get("msg", "")))
		close_all.call())
	cancel_btn = mk.call("CANCEL", panel.size.x-270, Color(0.75,0.12,0.12), false, close_all)
	x_btn = mk.call("✕", panel.size.x-90, Color(0.75,0.12,0.12), false, close_all)
	x_btn.size = Vector2(70,70)
	x_btn.position = panel.position + Vector2(panel.size.x-90, 16)
