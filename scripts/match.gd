class_name MatchScreen
extends Node2D

## v10 launch: our brand helper (preload, no class_name — no
## --import refresh needed).
const BmsBrand := preload("res://scripts/bms_brand.gd")

## v10.5 top drop (Dec 7, boss): the phone's top layer (status bar /
## punch-hole camera, ~40 px on his 720x1640 phone) hid the top of
## the match HUD — the players pill started at y=12, so its top edge
## was cut off. The whole top HUD cluster drops 30 px, so the pill
## starts at y=42, just below the top layer. Same 30 px drop on every
## page (home, entry, shop) so the top margin balances everywhere.
## The board top is ~y245 and the 2p assist chip ends at y=250 after
## the drop (it just touches the board frame); the 4p turn pill
## already overlaps the board frame by design (see the 2v2 render).
const TOP_HUD_DROP := 30.0

## The match scene: board + physics + rules + turns + AI + HUD + result.
## Local player is always the bottom seat (seat 0); the opponent is the top
## seat (seat 1). Rules player index == seat index; the breaker plays white.

signal exit_to_home
signal rematch_requested

class Dots:
	extends Control
	var filled := 0
	var total := 9
	var color := Color(0.94, 0.92, 0.86)
	func _draw() -> void:
		var step := size.x / float(total)
		for i in range(total):
			var x := step * (float(i) + 0.5)
			var c := color if i < filled else Color(1, 1, 1, 0.18)
			draw_circle(Vector2(x, 11), 6.5, c)
			draw_arc(Vector2(x, 11), 6.5, 0, TAU, 16, Color(0, 0, 0, 0.4), 1.5)

## v9-match: a small chat-bubble glyph drawn in code (own drawing).
## Colour emoji (💬) render as tofu boxes: this project bundles no
## emoji font and has no emoji precedent in its UI, so the bubble is
## drawn — rounded rect + tail + three dots — and always renders.
## Used for the chat corner button and the winner's avatar badge.
class ChatBubbleIcon:
	extends Control
	var bubble := Color(0.15, 0.12, 0.08)
	var dots := Color(1.0, 0.85, 0.30)
	func _init(bubble_color: Color = Color(0.15, 0.12, 0.08),
			dot_color: Color = Color(1.0, 0.85, 0.30)) -> void:
		bubble = bubble_color
		dots = dot_color
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var sb := StyleBoxFlat.new()
		sb.bg_color = bubble
		sb.set_corner_radius_all(6)
		var r := Rect2(Vector2(2, 2), Vector2(size.x - 4, size.y - 9))
		draw_style_box(sb, r)
		var tail := PackedVector2Array([
			Vector2(8, r.end.y - 1), Vector2(20, r.end.y - 1), Vector2(10, size.y - 1)])
		draw_colored_polygon(tail, bubble)
		var cy := r.position.y + r.size.y * 0.5
		for i in range(3):
			draw_circle(Vector2(r.position.x + r.size.x * (0.28 + 0.22 * i), cy), 2.2, dots)

## v9-match: a small gold shield drawn in code (own drawing — no
## landmark art) for the stage badge on the win screen.
class ShieldBadge:
	extends Control
	func _init() -> void:
		custom_minimum_size = Vector2(44, 52)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var w := size.x
		var h := size.y
		var outer := PackedVector2Array([
			Vector2(w * 0.5, 2), Vector2(w - 2, h * 0.26), Vector2(w - 2, h * 0.55),
			Vector2(w * 0.5, h - 2), Vector2(2, h * 0.55), Vector2(2, h * 0.26)])
		draw_colored_polygon(outer, Color(0.85, 0.65, 0.15))
		var inner := PackedVector2Array([
			Vector2(w * 0.5, 8), Vector2(w - 8, h * 0.28), Vector2(w - 8, h * 0.54),
			Vector2(w * 0.5, h - 8), Vector2(8, h * 0.54), Vector2(8, h * 0.28)])
		draw_colored_polygon(inner, Color(0.55, 0.38, 0.05))
		var font := ThemeDB.fallback_font
		var star := "★"
		var fs := 20
		var ts := font.get_string_size(star, HORIZONTAL_ALIGNMENT_CENTER, -1, fs)
		draw_string(font, Vector2((w - ts.x) * 0.5, h * 0.5 + ts.y * 0.35), star,
			HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1.0, 0.85, 0.35))

var mode := "solo" # solo | online | tour (v8 World Tour: staked bot match)
## v10 Disc Pool: the GAME mode, orthogonal to `mode` above — "classic"
## (queen, 9 coins a side) or "discpool" (no queen, pot all your pucks:
## 4 a side in 1v1, 9 a side in 2v2). Set by setup()/setup_4p() from
## Main; defaults to classic so every old call site is unchanged.
var game_mode := "classic" # "classic" | "discpool"

# v10-tourpass: the World Tour stage this match plays on ("" = no
# stage — the old direct tour flow, solo, online). Set by Main via
# set_tour_stage() before the board opens; the winner screen's stage
# badge + mode label read it, and _show_result records the win on
# that stage (TourStages.record_stage_win).
var tour_stage_id := ""

func set_tour_stage(stage_id: String) -> void:
	tour_stage_id = stage_id
var difficulty := 1 # 0 Easy, 1 Medium, 2 Hard, 3 Advanced, 4 Expert, 5 Master
var table := 0 # online matchmaking band (from Stakes.band_for_stake): 0 <250, 1 <1000, 2 >=1000
var your_stake := 0 # online: own stake, locked (deducted) at match start
var opp_stake := 0 # online 2p: opponent's stake, from the server's matched message
## VS pairing pot (2026-11-28): the pooled pot from the VS pairing
## screen (sum of all players' stakes), carried into the board top
## bar as a visible "Pot ◉ N" pill. 0 = no VS screen (invite/lobby
## matches, solo, tour) — the stakes line shows as before.
var pot_from_pairing := 0
# v9 rewards: the just-finished match's result, read by Main's
# exit-to-home wrapper (Coin Rewards popup + victory chest). Set in
# _show_result() once the pot is final; a win with a pot shows the
# Coin Rewards popup, any win awards a chest. Defaults are fresh per
# match (a new MatchScreen is built for every match).
var last_result_won := false
var last_result_pot := 0
# F13 Phase 2 (v11): true when the server verified both stakes and put
# them in the matched payload (verified_stakes=true) — the pot then
# uses ONLY the server-sent stakes, never the claimed ones. False for
# LAN / bot / tour / solo and old servers (local Stakes math applies).
var stakes_verified := false
var practice := false # true for the labelled BOT fallback match (zero coins)
var opponent_name := "Computer"
var opponent_level := 1
var net: NetClient = null
# 4-player doubles (v6): player_count 2 = singles, 4 = doubles.
# players4 is seat-ordered [{name, level, stake, seat}]; stakes4 is the
# four stakes in seat order. Teams: seats 0,2 vs 1,3 (partners opposite).
var player_count := 2
var players4: Array = []
var stakes4: Array = []
# Win-pot hold (v6 premium win screen): an online win does NOT credit
# the pot immediately — the player COLLECTs it, or watches 2 ads to
# DOUBLE it. Closing the screen without collecting credits the base pot
# (coins are never lost). _pot_pending is the base pot; _pot_credited
# guards against double-credit; _double_ads counts the doubling ads.
var _pot_pending := 0
var _pot_credited := false
var _double_ads := 0
var _double_button: Button = null
var _double_label: Label = null
var _double_amount_label: Label = null # v11: "DOUBLE TO ◉ N" line, so a
	# late server settlement can re-price the double offer.
# F13 Phase 2 (v11): the server's authoritative settlement for this
# match, when one arrives. -1 = none yet (offline / LAN / old server /
# not settled). Stored when it arrives before the result screen and
# applied in _show_result; applied live to the held pot otherwise.
var _server_settlement := -1
var _server_settlement_pot := 0
var _collect_button: Button = null
var _collect_amount_label: Label = null
var _result_pop: Dictionary = {}
# v8 solo win ad-earn: WATCH AD button on the solo win screen.
var _solo_earn_button: Button = null
var _solo_earn_label: Label = null
# v10 win screen: fireworks overlay + the pot-0 earn mode (a staked win
# with a 0 pot shows WATCH 2 ADS -> EARN instead of a bare ◉ 0 — the
# two ads pay the next two ladder steps; _earn_coins_before is the
# ad-coins counter at press time, so the final label shows the real
# amount earned even if the daily cap cuts it short).
var _fireworks: Fireworks = null
var _earn_mode := false
var _earn_coins_before := 0

var pieces: Array = []
var rules_state: Dictionary = {}
var board_view: BoardView
var phase := "place" # place | shooting | over
var local_seat := 0
var is_break := true
var break_misses := 0
var turn_time_left := 20.0
var turn_time_max := 20.0
var timeouts_in_a_row := 0
var remote_timeouts := 0
## v8.4 TURN/RESULT AUTHORITY (Dec 2 mirrored-win fix): ONE phone
## decides turns, timeouts and forfeit results — the BREAKER
## (rules_state["breaker"] == local_seat; in 2p the local frame puts
## me at seat 0, so the breaker is exactly one phone). The other
## phone NEVER decides: it displays the timer the authority
## broadcasts, applies turns only from sequenced authority messages,
## and renders results only from the authoritative result message.
## A fixed 20 s turn applies online (never the local striker's
## _shot_time, which differed per phone and desynced the timers).
const TURN_TIME_SECONDS := 20.0
## v8.4: the opponent has 10 s to come back after a disconnect
## before the non-authority phone awards the win on its own (the
## authority normally decides at once; a gone authority cannot).
const OPPONENT_LEFT_GRACE_S := 10.0
var _turn_seq := 0 # my outgoing turn-message sequence
var _shot_seq := 0 # my outgoing shot sequence
var _state_seq := 0 # my outgoing state-snapshot sequence
var _auth_result_seq := 0 # my outgoing authoritative-result sequence
var _last_turn_seq := {} # sender seat -> last applied turn seq
var _last_shot_seq := {} # sender seat -> last played shot seq
var _last_state_seq := {} # sender seat -> last applied state seq
var _last_auth_seq := {} # sender seat -> last applied auth-result seq
var _remote_shot_in_flight := false # a remote shot arrived, its
	# settle snapshot has not landed yet — the (display) timer
	# must not expire the shooter meanwhile
var _last_shot_by_local := false # _shoot's by_local for the stroke
	# now resolving — only the shooter broadcasts the end-of-shot
	# snapshot (v8.5: the receiver's mirrored replay diverges).
var _pending_remote_state: Dictionary = {} # state snapshot that
	# arrived mid-shot: queued, applied in _resolve_shot (v8.4 —
	# the old code dropped it outright)
var _result_confirmed := true # online non-authority win: false
	# until the authoritative result arrives (pot held, COLLECT
	# disabled meanwhile); always true solo/tour, for a loss/draw,
	# for the authority, and when there is no live peer (net null)
var _authoritative_result_received := false # an auth_result has
	# arrived for this match (its winner is the result, whatever
	# the local copy computed)
var _auth_result_pending: Dictionary = {} # the authority's result
	# awaiting its peer ack (resent every 2 s until acked)
var _result_acked := false
var _auth_resend_accum := 0.0
var _opponent_left_pending := false # non-authority: peer left,
	# waiting out the grace period for the authority's decision
var _opponent_left_grace_left := 0.0
var _pending_left_winner := -1
var _my_color_label: Label = null # persistent "YOU ARE ● WHITE/BLACK"
var _balance_label: Label = null # win screen "Balance ◉ a → ◉ b ✓"
var _sync_label: Label = null # win screen cloud-sync status line
var _sync_retry_button: Button = null # shown only when a collect sync fails
## v8 both-joined gate + phantom-win fix (2026-12-01): a match only
## really starts when BOTH players are confirmed in AND at least one
## real shot has been played. _both_joined comes from the `matched`
## payload (Net only emits it after the join-confirm exchange);
## _any_real_shot is set by _shoot (a local, remote or AI stroke — a
## timeout resolve is NOT a shot). Until both hold, no timeout can
## forfeit and no result screen can pay out: a match that never
## started cancels with a stake refund instead of a phantom win.
## _no_start_cancelled is true once that cancel has run (it also sets
## result_shown, so a late _show_result can never fire afterwards).
var _both_joined := false
var _any_real_shot := false
var _no_start_cancelled := false
var local_covered_queen := false
## v11 match points (§4, per-coin formula): the LOCAL player's OWN
## pocketed coins, net of foul returns/dues — tracked shot by shot in
## _apply_events from the "own_pocketed" / "coins_returned" /
## "due_paid" events (shooter == local_seat only, so a doubles
## partner's coins never count toward MY points). _my_queen_pending
## is true while I pocketed the queen and still owe the cover — the
## +25 bonus is shown as "to come" until the cover lands, never
## counted early.
var _my_coins_pocketed := 0
var _my_queen_pending := false
var _points_label: Label = null
# Gold-check round 3 (F2/F1/F5): intro banner + point legend + mode-hint
# swap + non-turn name dimming. Nodes are created in _build_hud.
var _turn_banner: GoldCheckTurnBanner = null
var _point_legend: GoldCheckPointLegend = null
var _mode_hint_label: Label = null
var _opp_name_label: Label = null
var _hint_timer := 0.0 # seconds left showing the mode hint (5 s at match start)
var result_shown := false
var entry_paid := false

var _striker = null
var _dragging := false
var _drag_mode := ""
# Gesture reconciliation (v4, 2026-11-30): pressing the striker is
# AMBIGUOUS — a sideways drag is both "slide the striker" (the old
# way, before aim-rotate) and "pull to aim sideways" (the aim-rotate
# fix). Geometry alone cannot separate them — the two drags trace
# the same path — so TIME does: a press HELD for AIM_ARM_MS arms aim
# (pull any way after that, incl. sideways/back); a drag started
# sooner slides when it runs along the baseline, and aims at once
# when it runs across it (a cross-baseline pull can only be an aim
# pull). "pending" = pressed on the striker, not yet resolved.
# Pressing the baseline away from the striker, and the track slider
# under the board, still slide immediately.
const AIM_ARM_MS := 300
const DRAG_DEADZONE := 14.0
## v10.1 (user 2026-12-03: the drag BREAKS / stutters mid-drag, the
## aim flies around when the pull direction flips side to side):
## the old pending resolver committed slide-vs-aim on the FIRST
## drag event past the deadzone, comparing |dx| vs |dy| of that one
## noisy 14 px sample — a pull-down that started a few px sideways
## (normal finger wobble) locked the whole gesture to "slide", and
## a slide that started slightly diagonal locked to "aim" and froze
## the striker mid-slide. Now a gesture commits only when one axis
## clearly dominates (DRAG_RESOLVE_RATIO), or when the finger has
## moved far enough that the angle is signal, not noise
## (DRAG_RESOLVE_MAX_LEN) — a true diagonal still resolves, at 32 px.
const DRAG_RESOLVE_RATIO := 1.5
const DRAG_RESOLVE_MAX_LEN := 32.0
## The 300 ms hold arms aim ONLY while the finger is truly still
## (within this of the press point). Before, a slow careful slide
## that took >300 ms to cross the deadzone armed aim mid-gesture,
## so the striker stopped following the finger and the aim line
## popped up instead — the visible mid-drag "break".
const HOLD_STILL_RADIUS := 8.0
## A pull shorter than this cannot steer: the aim direction is the
## pull direction normalised, and near the striker a few px of
## finger jitter swing it tens of degrees (and through zero it
## flips 180° in one frame). Below this length the last good aim
## direction holds — the guide stays steady while the pull is
## tiny, and power still follows the pull length exactly.
const AIM_DIR_MIN_LEN := 20.0
var _press_ticks := 0
var _last_drag_pos := Vector2.ZERO # latest drag position (hold-arm stillness check)
# Retained for tests that seed a drag directly (striker_slider_test);
# the drag resolver that used to read it is gone — the press branch
# now decides the mode and _handle_drag just follows it.
var _press_pos := Vector2.ZERO
var _aim_dir := Vector2.UP
var _aim_power := 0.0
var _shot_pocketed: Array = []
var _shot_striker_pocketed := false
var _shot_start_pos := {}
var _ai_wait := 0.0
var _ai_shot := {}
var _ai_stage := 0
var _accum := 0.0
# F8: max physics catch-up steps per _physics_process frame.
const MAX_PHYSICS_STEPS := 3
# v8 motion smoothing (remote render, 2026-12-01): the receiver gets one
# "shot" + one end-of-shot "state" per stroke and replays the shot
# locally. Four defects made that replay choppy on the other phone —
# wrong replay speed (receiver's striker, not the shooter's), a 418 px
# waiting-striker teleport (top baseline vs the shot's bottom coords),
# silently dropped shots that arrived mid-settle, and an instant-snap
# state resync. The state below is the remote-render path only: local
# physics, rules and scoring are untouched.
const REMOTE_SYNC_DURATION := 0.2 # seconds for a state snapshot to ease in
const STRIKER_GLIDE_DURATION := 0.12 # seconds for the striker to slide to (sx, sy)
const STRIKER_GLIDE_MIN_DIST := 8.0 # px: closer than this, place it directly
var _pending_remote_shot: Dictionary = {} # remote shot that arrived mid-settle
var _remote_sync_from: Array = [] # per-piece positions the snapshot eases from
var _remote_sync_targets: Array = [] # per-piece snapshot positions ([] = no sync)
var _remote_sync_t := 0.0
var _striker_glide_from := Vector2.ZERO
var _striker_glide_to := Vector2.ZERO
var _striker_glide_t := 0.0
var _striker_glide_shot: Dictionary = {} # remote shot waiting for its glide
var _prev_striker_vel := Vector2.ZERO
var _msg_timer := 0.0
## v8.5 opposite sides: live-aim broadcast state (online only). The
## local player's aim/slide is sent to the peer at most every
## AIM_SEND_INTERVAL s while it changes, so the peer renders the
## opponent aiming on the far side; _aim_last_sent is the last aim
## actually sent, _aim_broadcast_on tracks whether the peer is
## currently showing our guide (a release without a shot must send
## one final aiming=false to clear it).
const AIM_SEND_INTERVAL := 0.1
var _aim_send_accum := 0.0
var _aim_last_sent := {}
var _aim_broadcast_on := false

# v9-match: HUD polish + smoothness state.
var _hud_root: Control = null # the full-rect HUD root (bubbles + corner buttons live here)
var _pot_value_label: Label = null # "◉ N" line inside the gold pot pill
var _stake_line_label: Label = null # per-stake text, inside the pill's row
var _chat_button: Button = null # floating round chat button, board bottom-left
var _menu_button: Button = null # floating round menu button, board bottom-right
var _quick_chat: QuickChat = null # quick-chat panel (built lazily on first tap)
var _last_chat_sent_msec := 0 # v10-social: last quick-chat send (rate limit, 1 per 2 s)
var _add_friend_button: Button = null # v10-social: Winner-screen add-friend button (2p online only)
# Toast queue: sequenced toasts wait for the message pill to free
# (match-start sequence, queen cover reminder) instead of stomping
# the toast already showing. _shoot clears it — once play starts,
# start-of-match tooltips are stale.
var _toast_queue: Array = []
var _start_toasts_queued := false
# Slow-connection toast (online live matches only): the relay is
# silent for >3 s. _last_relay_rx_msec is stamped by every inbound
# relay signal (see _note_relay_activity); no new network message.
const SLOW_CONNECTION_TEXT := "Slow Connection, please wait."
const SLOW_CONNECTION_STALL_S := 3.0
var _last_relay_rx_msec := 0
var _slow_toast_shown := false
# Remote-aim ease: _on_remote_aim used to SNAP the striker to the
# peer's latest slide position every message (up to 10/s) — the
# opponent's striker visibly jumped. Now it only records the target
# and _tick_remote_aim eases the striker toward it.
var _remote_aim_target := Vector2.ZERO
var _remote_aim_active := false
# Settle glide: _place_striker_for_turn used to SNAP the striker from
# wherever it stopped to the next baseline at the end of every shot.
# With smooth=true it glides there on the same eased path as the
# remote striker glide (no shot attached — the glide just ends).
const SETTLE_GLIDE_DURATION := 0.25 # seconds for the end-of-shot settle glide
var _striker_glide_settle := false
var _striker_glide_duration := STRIKER_GLIDE_DURATION
# First-match tutorial (bot/first match only — never online): teaches
# slider positioning first, then aiming. Shown once until dismissed
# (Save.tutorial_seen), always skippable.
var _tutorial_active := false
var _tutorial_step := 0 # 0 = off, 1 = slider, 2 = aim
var _tutorial_time := 0.0
var _tutorial_panel: PanelContainer = null
var _tutorial_text: Label = null
var _tutorial_sub: Label = null
var _tutorial_finger: Label = null
var _tutorial_skip_btn: Button = null
var _tutorial_next_btn: Button = null

# HUD nodes.
var _hud: CanvasLayer
var _opp_dots: Dots
var _turn_label: Label
var _msg_label: Label
var _turn_pill: PanelContainer
var _msg_pill: PanelContainer
var _opp_avatar_label: Label
var _opp_coins_label: Label
# v8.5 HUD: the top bar holds BOTH players side by side (opponent
# left, owner right), each with a numeric score under the name.
# _score_row is the 2p-only row under the names; _my_top_dots is the
# owner's dots up there (v10.1: the old bottom panel is gone, so
# the top bar is the ONLY place the dots live).
var _my_top_name_label: Label = null
var _my_top_level_label: Label = null
var _opp_score_label: Label = null
var _my_score_label: Label = null
var _my_top_dots: Dots = null
var _score_row: HBoxContainer = null
var _timer_bar: ProgressBar
var _power_bar: ProgressBar
# Power-bar easing target (Grok plan step 5, adapted): the drag sets
# this target directly and _process eases the visible bar toward it,
# so the bar glides instead of snapping. Aiming itself stays 1:1.
var _power_target := 0.0
var _assist_chip: Label
var _opp_panel: PanelContainer
var _control_row: HBoxContainer # v10.1: slim row above the ad bar —
	# the live points / mode-hint line on the left, AIM ON + pause
	# on the right (moved up from the removed bottom panel).
var _ad_bar: PanelContainer # v10.1: small ad slot at the very
	# bottom, where the bottom player panel used to be. v10.1
	# wires the REAL Google test banner into it (Ads.show_match_
	# banner, BANNER 320x50, anchored BOTTOM); _ad_placeholder
	# below is the labelled "AD / Sponsored" slot content, visible
	# while the banner is loading or has no fill, hidden only once
	# a real banner is up — a labelled placeholder, never a fake ad.
var _ad_placeholder: VBoxContainer = null # v10.1: the "AD" /
	# "Sponsored" labels inside _ad_bar (see _build_hud).
var _aim_toggle: Button # aim-line switch (2026-11-30): control row,
	# right side, next to pause — toggles the guide line on/off.
var _striker_slider: StrikerSlider = null # striker slider (2026-11-30):
	# long wooden track + circular handle directly under the board —
	# drag the handle or tap the track to slide the striker.

var _breaker_override := -1
var _ready_done := false # F2 layer 2: true once _ready() has run — if
	# setup()/setup_4p() runs after that, the rules state/HUD/breaker
	# must be re-derived from the real config (see _rederive_after_setup).

## The breaker for this match: the server-assigned seat when setup()
## supplied one, else a local roll. The roll covers every seat in
## 4p (the old `randi() % 2` could never pick seats 2/3).
func _pick_breaker() -> int:
	if _breaker_override >= 0:
		return _breaker_override
	return randi() % player_count

func _is_discpool() -> bool:
	return game_mode == CarromRules.MODE_DISCPOOL

## (Re)build the board pieces for the current game mode + player count,
## and re-point the board view + striker at them. Classic: queen centre
## + 18 coins. Disc Pool: no queen, 4/9 coins a side. Called by
## _ready() and by _rederive_after_setup() (setup ran after _ready).
func _rebuild_pieces() -> void:
	if _is_discpool():
		pieces = CarromPhysics.setup_pieces_discpool(player_count)
	else:
		pieces = CarromPhysics.setup_pieces()
	_striker = _find_piece("striker")
	if board_view != null:
		board_view.pieces = pieces

func setup(p_mode: String, p_difficulty: int, p_table: int, p_opp_name: String, p_opp_level: int, p_net: NetClient, p_breaker: int = -1, p_your_stake: int = 0, p_opp_stake: int = 0, p_practice: bool = false, p_both_joined: bool = false, p_game_mode: String = "classic") -> void:
	mode = p_mode
	game_mode = CarromRules.MODE_DISCPOOL if p_game_mode == CarromRules.MODE_DISCPOOL else CarromRules.MODE_CLASSIC
	difficulty = p_difficulty
	table = p_table
	opponent_name = p_opp_name
	opponent_level = p_opp_level
	net = p_net
	_breaker_override = p_breaker
	your_stake = p_your_stake
	opp_stake = p_opp_stake
	practice = p_practice
	# v8: the board is only ever built from a `matched` payload, and
	# Net only emits it after the both-joined exchange — so an online
	# board built through Main always carries true here. Direct
	# construction (tests, solo/tour) leaves it false, and the
	# timeout gates treat that board as unconfirmed.
	_both_joined = p_both_joined
	_lock_entry_stake()
	# Refresh the HUD now that the opponent name/level are known —
	# _ready() built the panels with the default "Computer" before
	# setup() ran (v8 fix: the tour panel showed "Computer Lv 1").
	# F2 layer 2: if _ready() already ran, re-derive FIRST — _update_hud
	# reads team_of() off rules_state, so it must never run with a
	# stale 2-player state under a 4-player config (pocketed[2] crash).
	if _ready_done:
		_rederive_after_setup()
	else:
		_update_hud()

## 4-player doubles setup (v6): p_players is seat-ordered
## [{name, level, stake, seat}]; p_your_seat is the local player's seat;
## p_breaker_seat is the seat that breaks (their team plays white).
func setup_4p(p_players: Array, p_your_seat: int, p_breaker_seat: int, p_net: NetClient, p_both_joined: bool = false, p_game_mode: String = "classic") -> void:
	mode = "online"
	game_mode = CarromRules.MODE_DISCPOOL if p_game_mode == CarromRules.MODE_DISCPOOL else CarromRules.MODE_CLASSIC
	player_count = 4
	players4 = p_players
	stakes4 = []
	for p in p_players:
		stakes4.append(int(p.get("stake", 0)))
	local_seat = p_your_seat
	_breaker_override = p_breaker_seat
	your_stake = int(stakes4[p_your_seat]) if p_your_seat < stakes4.size() else 0
	opp_stake = 0 # 2p field unused in 4p; the pot is Stakes.pot_4p(stakes4)
	net = p_net
	_both_joined = p_both_joined # v8: see setup() — same proof.
	# Opponent panel header shows the partner (seat+2) — set in _update_hud.
	opponent_name = String(p_players[(p_your_seat + 2) % 4].get("name", "Partner")) + " (partner)"
	opponent_level = int(p_players[(p_your_seat + 2) % 4].get("level", 1))
	_lock_entry_stake()
	# F2 layer 2: if _ready() already ran, re-derive FIRST (it ends
	# with _update_hud) — see setup() for why the order matters.
	if _ready_done:
		_rederive_after_setup()
	else:
		_update_hud()

## F2 layer 2 / F3: setup() ran AFTER _ready(). _ready() already built
## a rules state, HUD and breaker roll from the DEFAULTS (2 players,
## solo mode, locally rolled breaker) — re-derive all three from the
## real config now, so a call site that forgot the setup-before-
## add_child order cannot silently ship 2-player rules or a
## client-rolled breaker. Safe to call at construction time only:
## no shot has been taken yet, so nothing is lost by rebuilding.
func _rederive_after_setup() -> void:
	var breaker := _pick_breaker()
	rules_state = CarromRules.fresh_state(breaker, player_count, game_mode)
	_rebuild_pieces()
	_place_striker_for_turn()
	turn_time_max = _shot_time()
	turn_time_left = turn_time_max
	_show_breaker_message(breaker)
	_connect_net_signals()
	_update_hud()
	_refresh_mode_texts()
	# v9-match: setup() ran after _ready() — the mode is only real
	# now. A tutorial _ready() started on the default (solo) mode
	# must not survive into a live online match, and a bot match
	# whose mode was unknown at _ready() gets its tutorial here.
	if _tutorial_active and mode == "online":
		_cancel_tutorial_silent()
	_maybe_start_tutorial()

## Connect the net signals (guarded: _ready() already connects them
## when setup() ran first, and a double-connect would deliver every
## remote shot twice).
func _connect_net_signals() -> void:
	if net == null:
		return
	if not net.shot_received.is_connected(_on_remote_shot):
		net.shot_received.connect(_on_remote_shot)
	if not net.state_received.is_connected(_on_remote_state):
		net.state_received.connect(_on_remote_state)
	if not net.opponent_left.is_connected(_on_opponent_left):
		net.opponent_left.connect(_on_opponent_left)
	# v8.4 authority messages (Main also forwards auth_result — the
	# direct connect here covers matches built without Main).
	if not net.auth_result_received.is_connected(_on_authoritative_result):
		net.auth_result_received.connect(_on_authoritative_result)
	if not net.result_ack_received.is_connected(_on_result_ack):
		net.result_ack_received.connect(_on_result_ack)
	if not net.turn_received.is_connected(_on_turn_message):
		net.turn_received.connect(_on_turn_message)
	if not net.aim_received.is_connected(_on_remote_aim):
		net.aim_received.connect(_on_remote_aim)
	if not net.chat_received.is_connected(_on_remote_chat):
		net.chat_received.connect(_on_remote_chat)
	if not net.resync_requested.is_connected(_on_resync_requested):
		net.resync_requested.connect(_on_resync_requested)
	# v9-match: slow-connection stall timer — every inbound relay
	# signal stamps the last-activity clock (see _note_relay_activity).
	# No new network message; the stamp is all the detector needs.
	_last_relay_rx_msec = Time.get_ticks_msec()
	for sig in [net.shot_received, net.state_received, net.aim_received,
			net.turn_received, net.result_received, net.result_ack_received,
			net.resync_requested, net.auth_result_received, net.opponent_left]:
		if not sig.is_connected(_note_relay_activity):
			sig.connect(_note_relay_activity)

## v8.4: the ONE turn/result authority for this online match is the
## breaker — the phone whose seat broke. Both phones know the breaker
## (matched payload / rules_state), so exactly one phone holds it.
## Solo/tour have no peer, so the local phone always decides.
func _is_turn_authority() -> bool:
	if mode != "online":
		return true
	return int(rules_state.get("breaker", local_seat)) == local_seat

## v8.4: true when this sequence number from this sender is stale or
## a duplicate (already seen). Records fresh ones. Sequence numbers
## are per-sender (each phone counts its own messages), so the store
## is keyed by sender seat — a 4p peer's seq 3 is not my seq 3.
func _seq_seen(store: Dictionary, seat: int, seq: int) -> bool:
	if seq < 0:
		return false
	var last := int(store.get(seat, -1))
	if seq <= last:
		return true
	store[seat] = seq
	return false

## The "X breaks" banner (4p: the breaker seat's name + their team
## plays white; 2p: breaker vs opponent). Shown by _ready() and again
## by _rederive_after_setup() when the real breaker is only known late.
## v8.4: names YOUR colour explicitly — "You break — YOU ARE WHITE" /
## "Vishan breaks — YOU ARE BLACK" (was: "Breaker plays WHITE",
## which never said which colour YOU are).
func _show_breaker_message(breaker: int) -> void:
	var bname := opponent_name
	if player_count == 4:
		bname = String(players4[breaker].get("name", "Player")) if breaker < players4.size() else "Player"
	_show_message(CarromRules.announce_line(local_seat, breaker, bname, player_count), 2.5)

## Gold-check round 3 (F2): full-width "Your Turn" intro banner at match
## start (measured arc: fade-in 0.3 s, hold 1.3 s, fade-out 0.5 s). Their
## video shows it only for the turn holder; "Opponent's Turn" is our
## symmetric extension (unobserved — the recorded player broke first).
func _show_turn_banner(breaker: int) -> void:
	if _turn_banner == null:
		return
	# v10 Disc Pool: no queen to cover — the banner teaches the real
	# rule for this match instead.
	var sub := "Pot all your pucks to win" if _is_discpool() else "Clear your coins — cover the queen"
	if breaker == local_seat:
		_turn_banner.show_banner("Your Turn", sub)
	else:
		_turn_banner.show_banner("Opponent's Turn", sub)

## v10 Disc Pool: mode-dependent labels, refreshed whenever the real
## game mode is known (setup may run after _ready — see
## _rederive_after_setup). The hint line is the persistent rule
## reminder under the board.
func _refresh_mode_texts() -> void:
	if _mode_hint_label != null:
		_mode_hint_label.text = "Pot all your pucks to win" if _is_discpool() else "Clear your coins — cover the queen to win"

## Gold-check round 3 (F2): mode hint -> live points swap, 5 s after match
## start (their tooltip -> own score, hard swap). Called by _update_hud
## and once by the _hint_timer in _process when it expires.
func _update_hint_swap() -> void:
	if _mode_hint_label == null:
		return
	var show_hint := _hint_timer > 0.0
	_mode_hint_label.visible = show_hint
	if _points_label != null and mode == "online":
		_points_label.visible = not show_hint

## Lock (deduct) the entry stake now that mode + stakes are known.
## Called from setup()/setup_4p() — NOT from _ready(): _ready runs at
## add_child, which main.gd calls BEFORE setup(), so in _ready the mode
## is still "" and the stake 0 and the deduction never fired. That made
## every staked match free — the winner collected the full pot without
## ever paying in (v8 fix, caught by the tour test).
## L6: entry_paid is set ONLY when the spend succeeds — marking it paid
## before spending let a failed spend play a staked match for free.
func _lock_entry_stake() -> void:
	if _is_staked_mode() and not entry_paid:
		if your_stake <= 0 or Save.spend_coins(your_stake):
			entry_paid = true
			# V6 pairing (2026-12-01): record the unsettled stake —
			# the deduction is saved immediately (spend_coins saves),
			# but no result has settled it yet. If the app is killed
			# mid-match, Save recovers it at the next launch (the Dec
			# 1 coin loss: 8x100 locked, no match ever finished).
			# _show_result clears it once the stake is settled.
			if your_stake > 0:
				Save.pending_stake = your_stake
				Save.save()

## v8: a match against a local computer opponent (solo practice or a
## World Tour bot). Both run the AI locally; only the stakes differ.
func _is_local_ai_mode() -> bool:
	return mode == "solo" or mode == "tour"

## v8: a match with coins at stake — online (real player) or World Tour
## (advanced bot mirroring the stake). Both lock the stake at match
## start, hold the pot on a win, and offer COLLECT / DOUBLE.
func _is_staked_mode() -> bool:
	return mode == "online" or mode == "tour"

func _ready() -> void:
	randomize()
	_build_hud()
	board_view = BoardView.new()
	board_view.board_id = Save.equipped_board
	board_view.striker_id = Save.equipped_striker
	# v10-equipment: the equipped puck finish, trail and pocket rim.
	board_view.apply_equipment(Save.equipped_puck, Save.equipped_trail, Save.equipped_pocket)
	board_view.aim_mode = Save.aim_guide_effective()
	# Dec 15: his gameplay background + the selected NEW clean
	# board as TextureRects behind the pieces (the old code-drawn
	# wooden board is gone; BoardView only draws pockets/pieces).
	var bg_rect := TextureRect.new()
	bg_rect.texture = preload("res://art/royal/gameplay_bg.jpg")
	bg_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg_rect.stretch_mode = TextureRect.STRETCH_SCALE
	bg_rect.position = Vector2.ZERO
	bg_rect.size = get_viewport_rect().size
	bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg_rect.z_index = -20
	add_child(bg_rect)
	var clean_board := Save.equipped_board if (Save.equipped_board.begins_with("board") and Save.equipped_board.length() == 7) else "board01"
	var board_rect := TextureRect.new()
	board_rect.texture = load("res://art/boards20c/%s.jpg" % clean_board)
	board_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	board_rect.stretch_mode = TextureRect.STRETCH_SCALE
	board_rect.position = Vector2(20, 250)
	board_rect.size = Vector2(680, 680)
	board_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	board_rect.z_index = -10
	add_child(board_rect)
	board_view.draw_backdrop = false
	board_view.draw_board_image = false
	add_child(board_view)
	# Place the board behind the HUD.
	move_child(board_view, 2)
	_rebuild_pieces()
	# F3: the breaker comes from setup() (server-assigned) when it ran
	# before add_child; only solo/tour/BOT matches roll locally.
	var breaker := _pick_breaker()
	rules_state = CarromRules.fresh_state(breaker, player_count, game_mode)
	_place_striker_for_turn()
	turn_time_max = _shot_time()
	turn_time_left = turn_time_max
	_hint_timer = 5.0
	_update_hud()
	_refresh_mode_texts()
	_show_breaker_message(breaker)
	_show_turn_banner(breaker)
	_connect_net_signals()
	# v9-match: sequenced match-start tooltips, then the first-match
	# tutorial (bot matches only — see _maybe_start_tutorial).
	_queue_start_toasts()
	_maybe_start_tutorial()
	# v8.4: the authority announces the opening turn + its fixed
	# length, so the peer's display timer starts from the same value.
	if mode == "online" and net != null and _is_turn_authority():
		_send_turn_message("start")
	_ready_done = true
	# F11: a fresh match starts with no missed breaks.
	break_misses = 0
	# F9: recover a win pot held when the app was killed on the win
	# screen — the pot was persisted to Save, so it is never lost.
	# (Recovered here, at the next match start; the home screen does
	# not credit it, so a player who never plays again keeps it in
	# Save.pending_pot until their next match.)
	if Save.pending_pot > 0:
		var recovered := Save.pending_pot
		Save.pending_pot = 0
		Save.add_coins(recovered)
		_show_message("Recovered ◉ %d winnings from your last match!" % recovered, 3.0)
	# v10.1 match banner: the match has entered the board — show the
	# real test banner in the bottom ad bar (below the slider, never
	# on the board). The native view reports back through these
	# signals; until it loads (or on no fill) the labelled
	# placeholder stays visible. Hidden again in _show_result /
	# _cancel_unstarted_match / the exit paths below.
	Ads.match_banner_loaded.connect(_on_match_banner_loaded)
	Ads.match_banner_failed_to_load.connect(_on_match_banner_failed_to_load)
	Ads.show_match_banner()

## v10.1 match banner: a real banner is up over the ad-bar slot —
## hide the labelled placeholder (the SDK banner carries its own
## Ad badge). The native view sits below the slider, never on the
## board, so nothing else moves.
func _on_match_banner_loaded() -> void:
	if _ad_placeholder != null:
		_ad_placeholder.visible = false

## v10.1 match banner: no fill — keep the labelled placeholder
## visible, so the layout never has a hole. (It is already visible;
## this is the belt-and-braces path for a load that failed after an
## earlier success.)
func _on_match_banner_failed_to_load() -> void:
	if _ad_placeholder != null:
		_ad_placeholder.visible = true

## v10.1 match banner: hide the native banner when the match ends
## (result screen, forfeit, back to home, exit) and put the labelled
## placeholder back, so the strip is never a blank hole while the
## match screen is still up behind the result popup.
func _hide_match_banner() -> void:
	Ads.hide_match_banner()
	if _ad_placeholder != null:
		_ad_placeholder.visible = true

func _shot_time() -> float:
	# v8.4: ONE fixed turn length online — the old per-phone striker
	# time (+5 s aim-assist) gave the two phones different timers,
	# so one phone's turn expired while the other was still playing.
	if mode == "online":
		return TURN_TIME_SECONDS
	var t := ShopData.shot_time(Save.equipped_striker)
	if Save.aim_assist_active():
		t += 5.0
	return t

func _find_piece(kind: String):
	for p in pieces:
		if p["kind"] == kind:
			return p
	return null

func _place_striker_for_turn(smooth: bool = false) -> void:
	var seat: int = rules_state["turn"]
	_striker["active"] = true
	_striker["vel"] = Vector2.ZERO
	# baseline_pos works for every seat (bottom/top/left/right); for
	# singles it is identical to the old baseline_y behaviour.
	# v8.5 opposite sides: the waiting striker sits on the SHOOTER's
	# own baseline — bottom on my turn, top on the opponent's (and
	# the bot's, in solo/tour), left/right on the real 4p seats — so
	# the striker SWITCHES SIDES every turn and each phone watches
	# the opponent shoot from the far side. The v8 motion rule that
	# parked the online-2p waiting striker on the local (bottom)
	# baseline is gone: it existed because the shot protocol is
	# absolute-space and the shot arrived in bottom coords, which
	# teleported a top-waiting striker 418 px. The shot is now
	# MIRRORED on receipt (_on_remote_shot), so it starts on the
	# same top baseline the striker already waits on — no teleport.
	# v9-match: smooth=true (end-of-shot settle from _resolve_shot)
	# GLIDES the striker to the baseline instead of snapping it
	# there — the old snap was the visible hitch at the end of every
	# shot. Every other caller places directly (match start, resync).
	var target := CarromPhysics.baseline_pos(seat)
	if smooth:
		_glide_striker_to(target, SETTLE_GLIDE_DURATION)
	else:
		_cancel_striker_glide()
		_striker["pos"] = target
	board_view.aim_visible = false
	_sync_slider_to_striker()
	# v6 slider fix (user 2026-12-01: the track showed but never
	# responded to touch): the slider's live/disabled state must
	# refresh HERE, when a fresh placement begins. _resolve_shot
	# refreshes it (via _update_hud) while the phase is still
	# "settling" — _is_local_turn() is false then, so that refresh
	# DISABLES the slider — and nothing refreshed it again once the
	# phase came back to "place", so in solo/bot matches it stayed
	# dead for the rest of the match (and dead from the start when
	# the bot broke). Every turn setup funnels through here, so this
	# one refresh covers every path (shot resolves, timeouts,
	# remote state, re-derives).
	_refresh_slider_state()

## Slide the striker to fraction t (0..1) along the local seat's
## baseline — the ONE positioning path shared by the board drag and
## the slider below the board, so both controls can never disagree.
## t = 0 is one end of the baseline, t = 1 the other; out-of-range
## values clamp to the ends (the striker never leaves the baseline).
func _slide_striker_to(t: float) -> void:
	# v10.1: a local slide takes over from any settle glide AT ONCE.
	# The glide (0.25 s after every shot, _place_striker_for_turn)
	# rewrote _striker["pos"] from its lerp every _process frame,
	# and this shared slide path never cancelled it — so a striker
	# grabbed during the settle window fought the glide for up to
	# a quarter of a second: the drag visibly stuck / jumped back
	# toward the glide path mid-drag. The glide is a settle
	# animation, never the player's live input — input wins.
	_cancel_striker_glide()
	var base := CarromPhysics.baseline_pos(local_seat)
	var coord := StrikerSlider.fraction_to_coord(t)
	if CarromPhysics.baseline_axis(local_seat) == "x":
		_striker["pos"].x = CarromPhysics.BOARD_CENTER.x + coord
		_striker["pos"].y = base.y
	else:
		_striker["pos"].y = CarromPhysics.BOARD_CENTER.y + coord
		_striker["pos"].x = base.x

## Inverse of _slide_striker_to: where the striker sits on its
## baseline as a 0..1 fraction (used to keep the slider handle in
## sync when the striker moves another way).
func _striker_baseline_fraction() -> float:
	var coord: float
	if CarromPhysics.baseline_axis(local_seat) == "x":
		coord = float(_striker["pos"].x) - CarromPhysics.BOARD_CENTER.x
	else:
		coord = float(_striker["pos"].y) - CarromPhysics.BOARD_CENTER.y
	return StrikerSlider.coord_to_fraction(coord)

## Move the slider handle to match the striker (no signal — the
## handle follows the striker, it must not echo back and move it).
func _sync_slider_to_striker() -> void:
	if _striker_slider != null and _striker != null:
		_striker_slider.set_value_no_signal(_striker_baseline_fraction())

## Enable the slider only on the local player's turn (same rule as
## striker positioning itself): while aiming it stays live, while
## shooting or on the opponent's turn it dims and ignores input.
func _refresh_slider_state() -> void:
	if _striker_slider != null:
		_striker_slider.slider_disabled = not _is_local_turn()

## Slider handler: the handle (or a tap on the track) moves the
## striker through the shared slide path. Guarded to the local
## turn — a stale signal while shooting or on the opponent's turn
## is dropped, never applied.
func _on_slider_value(v: float) -> void:
	if not _is_local_turn() or _striker == null:
		return
	_slide_striker_to(v)
	# v9-match: dragging the slider completes tutorial step 1 — the
	# lesson moves on to aiming at once.
	if _tutorial_active and _tutorial_step == 1:
		_set_tutorial_step(2)

func _is_local_turn() -> bool:
	# .get("turn", -1): _build_hud() refreshes the slider before
	# _ready() creates rules_state — a missing turn means "not your
	# turn yet", never an error.
	return int(rules_state.get("turn", -1)) == local_seat and phase == "place"

# ------------------------------------------------------------------- input

func _unhandled_input(event: InputEvent) -> void:
	if phase != "place" or not _is_local_turn():
		return
	var pos := Vector2.ZERO
	var pressed := false
	var released := false
	var dragged := false
	if event is InputEventScreenTouch:
		pos = event.position
		pressed = event.pressed
		released = not event.pressed
	elif event is InputEventScreenDrag:
		pos = event.position
		dragged = true
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		pos = event.position
		pressed = event.pressed
		released = not event.pressed
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		pos = event.position
		dragged = true
	if pressed:
		if _striker["active"]:
			# The press point decides the gesture, not the drag
			# direction: on/near the striker -> aim CANDIDATE
			# (pending — the hold in _process, or the first drag in
			# _handle_drag, resolves it into aim or slide); on the
			# baseline away from the striker -> slide at once.
			# Deciding the aim/slide split at the press would make a
			# sideways aim pull slide the striker, and deciding it
			# from the drag alone would make a striker slide aim —
			# so the striker press stays pending until time or the
			# drag direction resolves it.
			var mode := drag_mode_for_press(_striker["pos"], pos, local_seat)
			if mode != "":
				_dragging = true
				_press_pos = pos
				_last_drag_pos = pos
				# v10.1: the press takes over from any settle glide
				# at once — otherwise the glide keeps moving the
				# aim origin under the finger for 0.25 s after a
				# shot (same fight as the slide path; see
				# _slide_striker_to).
				_cancel_striker_glide()
				if mode == "aim":
					_drag_mode = "pending"
					_press_ticks = Time.get_ticks_msec()
				else:
					_drag_mode = mode
	elif dragged and _dragging:
		_last_drag_pos = pos
		_handle_drag(pos)
	elif released and _dragging:
		_dragging = false
		if _drag_mode == "aim" and _aim_power >= 0.08:
			_shoot(_aim_dir, _aim_power, true)
		board_view.aim_visible = false
		board_view.pocket_glow = -1
		_power_bar.visible = false
		_power_bar.value = 0.0
		_power_target = 0.0

static func drag_mode_for_press(striker_pos: Vector2, press: Vector2, seat: int) -> String:
	# Which gesture does this press start? Pressing on (or near) the
	# striker is an AIM CANDIDATE — "aim" here means pending: held
	# for AIM_ARM_MS it arms aim in any direction; dragged along the
	# baseline it slides instead; dragged across the baseline it aims
	# at once. Pressing on the baseline band away from the striker
	# slides it along the baseline (the forgiving v2 grab, so the
	# striker stays easy to move on a phone). Anything else is not
	# a drag. Bottom/top seats slide along x; left/right seats along y.
	if press.distance_to(striker_pos) < 70.0:
		return "aim"
	var base := CarromPhysics.baseline_pos(seat)
	if CarromPhysics.baseline_axis(seat) == "x":
		if absf(press.y - base.y) < 55.0 and absf(press.x - CarromPhysics.BOARD_CENTER.x) <= CarromPhysics.BASELINE_HALF_LEN + 40.0:
			return "slide"
	else:
		if absf(press.x - base.x) < 55.0 and absf(press.y - CarromPhysics.BOARD_CENTER.y) <= CarromPhysics.BASELINE_HALF_LEN + 40.0:
			return "slide"
	return ""

func _handle_drag(pos: Vector2) -> void:
	if _drag_mode == "pending":
		# First real movement off the striker resolves the pending
		# press — but NOT on one noisy sample (v10.1: the old code
		# compared |dx| vs |dy| of the first event past the 14 px
		# deadzone, so a pull-down starting a few px sideways
		# locked the gesture to "slide" and a slide starting
		# slightly diagonal locked to "aim" — the mid-drag break).
		# Commit only when one axis clearly dominates, or when the
		# finger has moved far enough (32 px) that the angle is
		# signal, not wobble. In the ambiguous diagonal band the
		# press stays pending — the finger only has to move a bit
		# further to disambiguate, and the 300 ms hold still arms
		# aim for a deliberate holder. The resolving drag falls
		# through to its branch below, so it applies immediately.
		var delta := pos - _press_pos
		if delta.length() < DRAG_DEADZONE:
			return
		var along: float
		var across: float
		if CarromPhysics.baseline_axis(local_seat) == "x":
			along = absf(delta.x)
			across = absf(delta.y)
		else:
			along = absf(delta.y)
			across = absf(delta.x)
		if along >= across * DRAG_RESOLVE_RATIO:
			_drag_mode = "slide"
		elif across >= along * DRAG_RESOLVE_RATIO:
			_drag_mode = "aim"
		elif delta.length() >= DRAG_RESOLVE_MAX_LEN:
			_drag_mode = "slide" if along >= across else "aim"
		else:
			return
	if _drag_mode == "slide":
		# The pointer's position along the baseline as a 0..1
		# fraction, then through the shared slide path (the slider
		# below the board drives the same helper, so both controls
		# position the striker identically) — and the handle follows.
		var t: float
		if CarromPhysics.baseline_axis(local_seat) == "x":
			t = (pos.x - (CarromPhysics.BOARD_CENTER.x - CarromPhysics.BASELINE_HALF_LEN)) / (2.0 * CarromPhysics.BASELINE_HALF_LEN)
		else:
			t = (pos.y - (CarromPhysics.BOARD_CENTER.y - CarromPhysics.BASELINE_HALF_LEN)) / (2.0 * CarromPhysics.BASELINE_HALF_LEN)
		_slide_striker_to(t)
		_sync_slider_to_striker()
	elif _drag_mode == "aim":
		var pull: Vector2 = _striker["pos"] - pos
		if pull.length() < 12.0:
			board_view.aim_visible = false
			_power_bar.visible = false
			_power_target = 0.0
			return
		# v10.1: the aim direction holds steady at short pulls.
		# The direction is the pull normalised, and near the
		# striker a few px of finger jitter swing it tens of
		# degrees — sweeping the finger side to side while the
		# pull is short made the guide fly around, and pulling
		# through the striker flipped it 180° in one frame.
		# Below AIM_DIR_MIN_LEN the last good direction holds
		# (the guide stays put); power still follows the pull
		# length exactly, and past the threshold the aim is 1:1
		# with the finger — no smoothing filter, no lag.
		var dir: Vector2
		if pull.length() >= AIM_DIR_MIN_LEN:
			dir = pull.normalized()
			_aim_dir = dir
		else:
			dir = _aim_dir
		# Any aim direction is allowed — sideways, back, rebound off a
		# cushion. The striker physically shoots any way; a pocketed
		# striker is a foul the rules already handle.
		_aim_power = clampf(pull.length() / 280.0, 0.0, 1.0)
		board_view.aim_visible = true
		board_view.aim_from = _striker["pos"]
		board_view.aim_dir = dir
		board_view.aim_power = _aim_power
		board_view.aim_assist = Save.aim_assist_active()
		board_view.pocket_glow = _lined_up_pocket(dir)
		_power_bar.visible = true
		_power_target = _aim_power * 100.0

func _lined_up_pocket(dir: Vector2) -> int:
	# Deflection preview: does the first coin hit send a coin near a pocket?
	var from: Vector2 = _striker["pos"]
	var best_t := 1200.0
	var hit_coin = null
	for p in pieces:
		if not p["active"] or p["kind"] == "striker":
			continue
		var t := CarromPhysics.ray_circle(from, dir, p["pos"], p["r"] + CarromPhysics.STRIKER_R)
		if t >= 0.0 and t < best_t:
			best_t = t
			hit_coin = p
	if hit_coin == null:
		return -1
	var defl: Vector2 = (hit_coin["pos"] - from).normalized()
	var pockets := CarromPhysics.pocket_centers()
	for i in range(pockets.size()):
		var to_pocket: Vector2 = pockets[i] - hit_coin["pos"]
		var along := to_pocket.dot(defl)
		if along < 0.0:
			continue
		var perp := (to_pocket - defl * along).length()
		if perp < 30.0:
			return i
	return -1

# ---------------------------------------------------------------- shooting

func _shoot(dir: Vector2, power: float, by_local: bool, speed_override: float = -1.0) -> void:
	if phase != "place":
		return
	# v9-match: the first-match tutorial teaches aiming but never
	# lets a shot go — a local stroke while it is up just cancels
	# the aim (the release handler hides the guide).
	if _tutorial_active and by_local:
		return
	# v9-match: a shot makes the start-of-match tooltips stale —
	# the queued sequence never shows after play has begun.
	_toast_queue.clear()
	# v8 motion: a shot never starts from mid-correction positions —
	# finish any remote-state ease first (it snaps to its targets),
	# and cancel a striker glide in progress (a glide only runs on
	# the remote turn, so this is belt-and-braces).
	_finish_remote_sync()
	_cancel_striker_glide()
	# v8: any real stroke — local, remote (via _on_remote_shot) or AI —
	# marks the match really started. A timeout resolve is NOT a shot
	# and never sets this (see _resolve_shot(true)).
	_any_real_shot = true
	_last_shot_by_local = by_local
	phase = "shooting"
	_refresh_slider_state()
	# v8.5: shooting ends aiming — the guide (local, bot or remote)
	# goes away the moment the stroke starts, never during flight.
	# The live-aim broadcast ends with it (the shot message now
	# carries the stroke; no stale aiming=false follows it).
	board_view.aim_visible = false
	board_view.pocket_glow = -1
	_aim_broadcast_on = false
	# v8 motion: the replay speed is the SHOOTER's striker speed. The
	# shot message carries it ("spd", below), so both phones replay
	# the same velocity even with different strikers equipped (force
	# 100-115 = up to 15% speed difference — the old code replayed
	# every remote shot at the RECEIVER's striker speed, so the
	# trajectories, pockets and settle times all disagreed and the end
	# snapshot had to teleport the board to catch up). A missing "spd"
	# (old sender) falls back to the local striker.
	var spd := speed_override
	if spd <= 0.0:
		spd = power * ShopData.max_speed(Save.equipped_striker)
	_striker["vel"] = dir * spd
	_shot_pocketed.clear()
	_shot_striker_pocketed = false
	_shot_start_pos.clear()
	for i in range(pieces.size()):
		_shot_start_pos[i] = pieces[i]["pos"]
	_prev_striker_vel = _striker["vel"]
	Sfx.click(power)
	if Save.vibration_on:
		Input.vibrate_handheld(30)
	if by_local and net:
		# The shot carries the striker's position + seat so every client
		# (2p or 4p, any seat) replays it from exactly the same spot.
		# v8 motion: it also carries the striker's true speed ("spd") —
		# the receiver must replay the SHOOTER's velocity, not its own
		# equipped striker's (see _shoot).
		# v8.4: every shot carries my sequence number — the receiver
		# dedupes replays and never silently drops a shot (see
		# _on_remote_shot).
		_shot_seq += 1
		net.send_shot({"sx": _striker["pos"].x, "sy": _striker["pos"].y, "seat": int(rules_state["turn"]), "dx": dir.x, "dy": dir.y, "power": power, "spd": spd, "seq": _shot_seq})

func _physics_process(delta: float) -> void:
	if phase != "shooting":
		return
	_accum += delta
	# F8: cap the catch-up (max 3 steps per frame, drop the rest).
	# Without this, one hitch (ad load, GC, a slow frame) banks time
	# and the next frame runs many catch-up steps — each O(n^2) over
	# the pieces — which makes that frame slower still (spiral).
	var steps := 0
	while _accum >= CarromPhysics.FIXED_DT and steps < MAX_PHYSICS_STEPS:
		steps += 1
		_accum -= CarromPhysics.FIXED_DT
		# v10.8 fire impact: a piece that was still and is suddenly
		# moving was just struck. Record pre-step speeds so the hit
		# is caught on the exact step it starts moving.
		var pre_speed := {}
		if board_view.striker_has_fire():
			for pp in pieces:
				if String(pp["kind"]) != "striker" and bool(pp["active"]):
					pre_speed[pp] = (pp["vel"] as Vector2).length()
		var hit := CarromPhysics.step(pieces, CarromPhysics.FIXED_DT)
		for p in hit:
			_on_piece_pocketed(p)
		# Fire flash on the first hard impact of this step.
		if board_view.striker_has_fire():
			for pp in pieces:
				if String(pp["kind"]) == "striker" or not bool(pp["active"]):
					continue
				var before: float = float(pre_speed.get(pp, 0.0))
				var after: float = (pp["vel"] as Vector2).length()
				if before < 20.0 and after > 150.0:
					board_view.spawn_fire_flash(pp["pos"])
					break
		# Cushion click: striker velocity flipped on an axis.
		var v: Vector2 = _striker["vel"]
		if (v.x > 0.0) != (_prev_striker_vel.x > 0.0) and absf(v.x) > 60.0:
			Sfx.cushion()
		elif (v.y > 0.0) != (_prev_striker_vel.y > 0.0) and absf(v.y) > 60.0:
			Sfx.cushion()
		_prev_striker_vel = v
	# F8: capped above — drop whatever time is still banked so the
	# next frame does not re-pay it (the spiral-of-death remainder).
	if steps >= MAX_PHYSICS_STEPS:
		_accum = 0.0
	if CarromPhysics.all_stopped(pieces):
		phase = "settling"
		_resolve_shot()

func _on_piece_pocketed(p: Dictionary) -> void:
	_shot_pocketed.append(p)
	# Puff colours follow the literal coin colours (white = white,
	# black = black, queen = red, striker = gold). The puff's white
	# inner dot keeps the black puff readable on dark boards.
	var col := Color(0.97, 0.97, 0.95)
	if p["kind"] == "black":
		col = Color(0.10, 0.10, 0.12)
	elif p["kind"] == "queen":
		col = Color(0.85, 0.15, 0.2)
	elif p["kind"] == "striker":
		col = Color(0.85, 0.68, 0.25)
		_shot_striker_pocketed = true
	board_view.spawn_puff(p["pos"], col)
	Sfx.pocket()
	if Save.vibration_on:
		Input.vibrate_handheld(60)

func _free_spot_near(pos: Vector2) -> Vector2:
	var offsets := [Vector2.ZERO, Vector2(30, 0), Vector2(-30, 0), Vector2(0, 30), Vector2(0, -30),
		Vector2(30, 30), Vector2(-30, -30), Vector2(30, -30), Vector2(-30, 30), Vector2(60, 0), Vector2(-60, 0)]
	for off in offsets:
		var off_v: Vector2 = off
		var cand: Vector2 = pos + off_v
		var ok := true
		for p in pieces:
			if p["active"] and cand.distance_to(p["pos"]) < 30.0:
				ok = false
				break
		if ok:
			return cand
	return pos + Vector2(90, 0)

func _reactivate(kind: String, near: Vector2) -> void:
	for p in pieces:
		if not p["active"] and p["kind"] == kind:
			p["active"] = true
			p["vel"] = Vector2.ZERO
			p["pos"] = _free_spot_near(near)
			return

## Resolve one completed stroke. from_timeout = true when the turn timer
## expired with no shot taken — a timeout is NOT a shot (F11a/F4).
func _resolve_shot(from_timeout: bool = false) -> void:
	var kinds: Array = []
	for p in _shot_pocketed:
		kinds.append(p["kind"])
	# Break contact check: did the striker touch any coin? A turn
	# timeout never counts as a missed break — no shot was taken (F11a).
	var break_passed := false
	if is_break and not from_timeout:
		var touched := false
		for i in range(pieces.size()):
			var p: Dictionary = pieces[i]
			if p["kind"] != "striker" and p["active"]:
				if (p["pos"] as Vector2).distance_to(_shot_start_pos.get(i, p["pos"])) > 3.0:
					touched = true
					break
		if not touched and kinds.is_empty() and not _shot_striker_pocketed:
			break_misses += 1
			if break_misses >= 3:
				# 3 missed breaks: the break passes to the opponent and
				# the break phase ends (is_break clears) — the counter
				# resets so it can never climb to (4/3), (5/3)… (F11b).
				break_misses = 0
				is_break = false
				break_passed = true
				_show_message("3 missed breaks — break over, opponent's turn", 2.5)
			else:
				_show_message("Break missed — striker touched nothing (%d/3)" % break_misses, 2.0)
		else:
			is_break = false
			break_misses = 0
	var shooter: int = rules_state["turn"]
	var res: Dictionary = CarromRules.resolve_shot(rules_state, kinds, _shot_striker_pocketed)
	_apply_events(res["events"], shooter)
	_update_hud()
	if bool(rules_state["over"]):
		_show_result()
		return
	if break_passed:
		# The breaker really changes: force the turn to the next seat
		# even if this stroke's foul rules would have kept it.
		rules_state["turn"] = (shooter + 1) % int(rules_state.get("players", player_count))
	phase = "place"
	# v9-match: the settle GLIDES the striker to the next baseline
	# (see _place_striker_for_turn) — no end-of-shot snap.
	_place_striker_for_turn(true)
	turn_time_max = _shot_time()
	turn_time_left = turn_time_max
	# Timeout counters reset only on a REAL shot (F4) — and v8.4: a
	# real shot by EITHER side resets BOTH counters, so only
	# CONSECUTIVE expiries of the same side with no intervening real
	# shot can ever forfeit. (A timeout turn-pass must NOT reset the
	# expiring side's counter, or two consecutive timeouts could
	# never reach 2 — that is why the reset lives here, on real
	# shots only, and not on every turn change.)
	if not from_timeout:
		timeouts_in_a_row = 0
		remote_timeouts = 0
	# v8.4: a state snapshot that arrived mid-shot is applied now
	# that the board is free (it was queued, not dropped — see
	# _on_remote_state), BEFORE my own snapshot goes out.
	_apply_pending_remote_state()
	# v8.5: only the SHOOTER broadcasts the end-of-shot snapshot.
	# The receiver's replay is the 180° mirror of the shooter's, and
	# the fixed-step solver resolves collisions in index order — so
	# mirrored replays DIVERGE (a break scatters ~200 px apart on the
	# two phones, though both pocket the same coins). The receiver's
	# snapshot is therefore NOT the same board: if it echoed its own
	# divergent result back, the shooter would be yanked to it and
	# the two boards would sit diverged until the next shot. The
	# shooter's snapshot is the one truth; the receiver applies it
	# (above) and sends nothing. A timeout resolves nothing (no shot
	# was taken) and sends nothing either.
	if net and not from_timeout and _last_shot_by_local:
		net.send_state(_serialize_state())
	# v8.4: the authority broadcasts the new turn + its fixed length
	# after every resolve, so the peer applies the turn from the
	# authority instead of advancing it on its own timer.
	if mode == "online" and net != null and _is_turn_authority():
		_send_turn_message("timeout" if from_timeout else "pass")
	# v8 motion: play a remote shot that arrived while this stroke was
	# still settling (see _on_remote_shot) — the board is free now.
	_play_pending_remote_shot()

func _apply_events(events: Array, shooter: int) -> void:
	var own := CarromRules.own_color(rules_state, shooter)
	# v11 match points: track MY OWN pocketed coins (net). The events
	# carry the shooter, so remote shots (replayed locally) count only
	# when the shooter is me. Foul returns/dues subtract again — the
	# count is the net coins I hold at any moment, which is also what
	# rules_state pocketed[my_team] shows for singles.
	for e in events:
		if int(e.get("player", -1)) != local_seat:
			continue
		match String(e.get("type", "")):
			"own_pocketed":
				_my_coins_pocketed += int(e.get("count", 0))
			"coins_returned":
				_my_coins_pocketed = maxi(0, _my_coins_pocketed - int(e.get("count", 0)))
			"due_paid":
				_my_coins_pocketed = maxi(0, _my_coins_pocketed - 1)
	for e in events:
		match e["type"]:
			"queen_pocketed":
				# v9-match: exact-moment tooltips — the queen went in
				# uncovered, so the shooter still owes the cover.
				if shooter == local_seat:
					_show_message("Pot the Red then cover it with another puck", 2.5)
					# While the cover is pending, remind the shooter
					# on their next turn (queued behind this toast).
					_queue_toast("Pot one more puck to cover the Red", 2.5)
				else:
					_show_message("Opponent pocketed the Red — they must cover it with another puck", 2.5)
				Sfx.pocket()
				if Save.vibration_on:
					Input.vibrate_handheld(60)
				if shooter == local_seat:
					_my_queen_pending = true
			"queen_covered":
				_show_message("Queen COVERED! +%d points." % MatchPoints.QUEEN_BONUS, 2.5)
				if shooter == local_seat:
					_my_queen_pending = false
					local_covered_queen = true
					Save.queens_covered += 1
					# Play Games: unlock "Pocket the Queen" now (native
					# toast during the match; no-ops while signed out).
					PlayGames.report_queen_covered()
			"queen_early":
				_show_message("Queen too early — back to the centre.", 2.5)
				_reactivate("queen", CarromPhysics.BOARD_CENTER)
			"queen_returned":
				# v9-match: the cover FAILED — say so plainly, to the
				# shooter. (The old "Queen NOT covered" line never
				# said whose cover it was.)
				if shooter == local_seat:
					_show_message("You were unable to cover Red", 2.5)
				else:
					_show_message("%s could not cover the Red" % opponent_name, 2.5)
				if shooter == local_seat:
					_my_queen_pending = false
				_reactivate("queen", CarromPhysics.BOARD_CENTER)
			"foul_striker":
				_show_message("FOUL! Striker pocketed.", 2.5)
				Sfx.foul()
			"coins_returned":
				for i in range(int(e["count"])):
					_reactivate(own, CarromPhysics.BOARD_CENTER)
				_show_message("%d coin(s) returned (foul)." % int(e["count"]), 2.0)
			"due_paid":
				_reactivate(own, CarromPhysics.BOARD_CENTER)
			"opp_pocketed":
				_show_message("Opponent's coin pocketed — helps them!", 2.0)
			"turn_kept":
				pass
			"turn_passed":
				pass

func _serialize_state() -> Dictionary:
	var arr: Array = []
	for p in pieces:
		arr.append({"kind": p["kind"], "x": p["pos"].x, "y": p["pos"].y, "active": p["active"]})
	# v8.4: the snapshot carries the turn length the authority fixed
	# + my sequence number, so the peer applies the timer from the
	# authority and can tell a fresh snapshot from a stale replay.
	_state_seq += 1
	return {"pieces": arr, "rules": rules_state.duplicate(true), "is_break": is_break,
		"turn_time_max": turn_time_max, "seq": _state_seq}

## v8.4: broadcast the current turn from the authority. Only the
## authority sends these; the peer applies them in _on_turn_message.
func _send_turn_message(reason: String) -> void:
	if net == null:
		return
	_turn_seq += 1
	net.send_turn({"turn": int(rules_state["turn"]), "time_left": turn_time_left,
		"time_max": turn_time_max, "seq": _turn_seq, "reason": reason})

## v8.4: apply a turn broadcast from the authority. The authority
## never applies another phone's turn message; a stale/duplicate
## sequence is ignored. Applies the turn + the authority's timer,
## then replays any shot that was queued on a turn mismatch.
## v8.4: translate a seat/frame-dependent rules dict from the PEER's
## 2p local frame into mine. In 2p each phone normalises ITSELF to
## seat 0, so the peer's seat numbers are MIRRORED (their 0 is my 1):
## turn/breaker/winner/queen_owner flip, and the team-indexed
## pocketed/due arrays swap. 4p seats are real on both phones, so
## nothing translates there. Without this, an authority turn message
## ("turn 0" = the sender's turn) lands as MY turn on the peer, and
## a state snapshot lands with the turn, colours and counts mirrored
## (the v8.3 snapshot was usually dropped mid-shot, which hid it).
func _translate_remote_rules(remote_rules: Dictionary) -> Dictionary:
	var r := remote_rules.duplicate(true)
	if mode != "online" or player_count != 2:
		return r
	for key in ["turn", "breaker", "winner", "queen_owner"]:
		if r.has(key) and int(r[key]) >= 0:
			r[key] = 1 - int(r[key])
	for key in ["pocketed", "due"]:
		var arr: Array = r.get(key, [])
		if arr.size() == 2:
			r[key] = [arr[1], arr[0]]
	return r

## v8.4: translate one seat number from the peer's 2p local frame
## into mine (4p seats are real — no translation). Turn, winner and
## shooter seats all travel in the sender's frame.
func _translate_remote_seat(seat: int) -> int:
	if mode == "online" and player_count == 2 and seat >= 0:
		return 1 - seat
	return seat

## v8.5 OPPOSITE SIDES: the two players shoot from opposite sides —
## I shoot from the BOTTOM, the opponent from the TOP (and vice versa
## on their phone). Each phone renders ITSELF at the bottom and the
## opponent at the top, but the wire protocol stays absolute-space:
## the sender always sends THEIR bottom-baseline coords (each phone
## normalises its local player to seat 0). A received position or
## direction is therefore rotated 180° about the board centre before
## it is rendered here — the opponent's striker, aim and shot land on
## the top side. 4p seats are real board positions on both phones, so
## nothing mirrors there. The same mirror applies to state-snapshot
## piece positions: my board is the 180° mirror of the peer's. The
## mirrored replay itself is NOT exact — the fixed-step solver
## resolves collisions in index order, so a mirrored break scatters
## ~200 px apart — which is why the shooter's snapshot (not the
## replay) is the one truth the receiver eases to.
static func _mirror_board_pos(p: Vector2) -> Vector2:
	return Vector2(2.0 * CarromPhysics.BOARD_CENTER.x - p.x, 2.0 * CarromPhysics.BOARD_CENTER.y - p.y)

## Mirror a received board position into my frame (2p online only).
func _mirror_remote_pos(p: Vector2) -> Vector2:
	if mode == "online" and player_count == 2:
		return _mirror_board_pos(p)
	return p

## Mirror a received direction into my frame (2p online only): the
## sender shooting "up" from their bottom is me seeing them shoot
## "down" from the top.
func _mirror_remote_dir(d: Vector2) -> Vector2:
	if mode == "online" and player_count == 2:
		return -d
	return d

func _on_turn_message(data: Dictionary) -> void:
	if mode != "online" or _is_turn_authority():
		return
	if _seq_seen(_last_turn_seq, int(data.get("from_seat", -1)), int(data.get("seq", -1))):
		return
	# The turn travels in the SENDER's frame — translate it (2p
	# frames are mirrored; see _translate_remote_rules).
	rules_state["turn"] = _translate_remote_seat(int(data.get("turn", int(rules_state.get("turn", 0)))))
	turn_time_max = float(data.get("time_max", TURN_TIME_SECONDS))
	turn_time_left = float(data.get("time_left", turn_time_max))
	_remote_shot_in_flight = false
	_place_striker_for_turn()
	_update_hud()
	_play_pending_remote_shot()

## v8.4: answer a resync request with my freshest snapshot (+ the
## turn, when I am the authority) — the requester queued a shot on
## a turn mismatch and needs ground truth, not a guess.
func _on_resync_requested(_data: Dictionary) -> void:
	if net == null:
		return
	net.send_state(_serialize_state())
	if mode == "online" and _is_turn_authority():
		_send_turn_message("resync")

func _on_remote_shot(data: Dictionary, from_queue: bool = false) -> void:
	if phase == "over":
		return
	# v8.4: duplicate/replayed shots (same seq from the same sender)
	# are dropped — but a shot that arrives on a turn mismatch is
	# NEVER silently dropped: it is queued and a resync is requested.
	if not from_queue and _seq_seen(_last_shot_seq, int(data.get("from_seat", -1)), int(data.get("seq", -1))):
		return
	_remote_shot_in_flight = true
	if int(rules_state["turn"]) == local_seat:
		_pending_remote_shot = data.duplicate()
		if net != null:
			net.send_resync_request()
		return
	# v8 motion: a shot that arrives while the board is still settling
	# the previous stroke is QUEUED, not dropped — the old early return
	# froze the pieces until the end-of-shot snapshot teleported them.
	# It plays from _resolve_shot once the board is free (and only if
	# it is still the remote player's turn then). A newer shot
	# supersedes a queued one (it belongs to a later turn state).
	if phase != "place":
		_pending_remote_shot = data.duplicate()
		return
	# The sender's striker position travels with the shot (v6). Old 2p
	# messages only carry sx: fall back to the shooter's baseline.
	# v8.5: the position travels in the SENDER's frame (their bottom
	# baseline) — mirror it to the opposite side here, so the shot
	# starts on the top baseline where the waiting striker sits.
	var target := Vector2.ZERO
	if data.has("sy"):
		target = _mirror_remote_pos(Vector2(float(data["sx"]), float(data["sy"])))
	else:
		# L7: the shooter's seat travels in the message — use its
		# full baseline (left/right seats vary in x, not y). The old
		# fallback only knew top/bottom, so a seat-2/3 shot landed
		# on the wrong side of the board.
		var shooter_seat := int(data.get("seat", 1 - local_seat))
		# v8.4: the seat travels in the SENDER's frame — translate
		# it (2p frames are mirrored) before taking the baseline.
		target = CarromPhysics.baseline_pos(clampi(_translate_remote_seat(shooter_seat), 0, 3))
	# v8 motion: the striker GLIDES to the shooter's slide position
	# instead of teleporting there — it waits at the baseline centre
	# and the shooter may have slid it up to a full baseline away.
	# The shot itself starts only once the striker is on its spot, so
	# the replay still starts from exactly the sent position.
	if _striker["pos"].distance_to(target) > STRIKER_GLIDE_MIN_DIST:
		_striker_glide_from = _striker["pos"]
		_striker_glide_to = target
		_striker_glide_t = 0.0
		_striker_glide_duration = STRIKER_GLIDE_DURATION
		_striker_glide_settle = false
		_striker_glide_shot = data.duplicate()
		return
	_start_remote_shot(data, target)

## Play one remote shot now that the striker is on its start spot.
## (Split out of _on_remote_shot so the striker glide and the settle
## queue share the one play path.)
func _start_remote_shot(data: Dictionary, target: Vector2) -> void:
	if phase != "place" or int(rules_state["turn"]) == local_seat:
		return
	# v9-match: the shot owns the striker now — the live-aim ease
	# stands down (its target is this same spot anyway).
	_remote_aim_active = false
	_striker["pos"] = target
	# v8.5: the shot replaces the live aim picture — the guide goes
	# away the moment the stroke starts (same as the local release).
	board_view.aim_visible = false
	board_view.pocket_glow = -1
	# v8.5: the direction travels in the SENDER's frame — mirror it
	# (2p online), so a shot aimed "up" from their bottom plays
	# "down" from the top here.
	_shoot(_mirror_remote_dir(Vector2(float(data["dx"]), float(data["dy"]))), float(data["power"]), false, float(data.get("spd", -1.0)))

## Play a remote shot that arrived while the board was settling (see
## _on_remote_shot). Called at the end of _resolve_shot, once the
## board is back in "place".
## v8.4: a shot whose turn is still ours is KEPT queued (a resync
## was already requested when it arrived) — the old code cleared the
## slot first and then returned, silently dropping it.
func _play_pending_remote_shot() -> void:
	if _pending_remote_shot.is_empty():
		return
	# Only still valid if it is still the remote player's turn — a
	# timeout may have passed the turn to us while it waited.
	if int(rules_state["turn"]) == local_seat:
		return
	if phase != "place":
		return
	var pending := _pending_remote_shot
	_pending_remote_shot = {}
	_on_remote_shot(pending, true)

## v8.5: render the opponent's LIVE aim on their (far) side — the
## striker sliding along the top baseline plus the same orange aim
## arrow + dotted trajectory guide the local player sees while aiming
## (board_view draws it from aim_from/aim_dir/aim_power, so the peer
## sees exactly how the shot is being lined up). Best-effort and
## unsequenced: a stale aim is harmless — the shot message that
## follows replays the real stroke, and _start_remote_shot clears
## the guide. Applies only on the remote player's turn in "place";
## anything else (my turn, a shot in flight, game over) ignores it.
func _on_remote_aim(data: Dictionary) -> void:
	if mode != "online" or phase != "place" or result_shown:
		return
	if int(rules_state["turn"]) == local_seat:
		return
	if _striker == null or board_view == null:
		return
	# A state ease in progress owns the piece positions — finish it
	# first (it snaps to its targets), or it would drag the striker
	# back toward the placed spot while the aim moves it.
	_finish_remote_sync()
	# The striker position travels in the SENDER's frame — mirror it
	# to the far side (2p online); 4p seats are real, as received.
	# v9-match: the position is a TARGET now, not a placement — the
	# striker EASES toward it in _tick_remote_aim instead of snapping
	# there on every aim message (up to 10/s). A striker glide in
	# progress owns the striker (its shot replays next), so aim
	# messages stand down until the glide lands.
	var pos := _mirror_remote_pos(Vector2(float(data.get("sx", 360.0)), float(data.get("sy", 799.0))))
	if not _striker_glide_shot.is_empty():
		return
	_remote_aim_target = pos
	_remote_aim_active = true
	_striker["vel"] = Vector2.ZERO
	if bool(data.get("aiming", false)):
		var dir := _mirror_remote_dir(Vector2(float(data.get("dx", 0.0)), float(data.get("dy", -1.0))))
		if dir.length() < 0.05:
			board_view.aim_visible = false
			board_view.pocket_glow = -1
			return
		board_view.aim_visible = true
		# v9-match: the guide starts from the EASED striker position,
		# not the raw target — _tick_remote_aim keeps it in sync as
		# the striker glides toward the target.
		board_view.aim_from = _striker["pos"]
		board_view.aim_dir = dir.normalized()
		board_view.aim_power = clampf(float(data.get("power", 0.0)), 0.0, 1.0)
		board_view.aim_assist = false
		board_view.pocket_glow = -1
	else:
		# Sliding only (or aim released): the striker follows, the
		# guide stays hidden.
		board_view.aim_visible = false
		board_view.pocket_glow = -1

## v8.5: broadcast my live aim/slide to the peer (online only) so
## they watch me aim from my side. Runs from _process: while it is
## my turn in "place", the striker position + aim direction/power
## are sent at most every AIM_SEND_INTERVAL s and only when they
## changed materially since the last send (idle turns send nothing).
## The broadcast covers every way the striker moves — board-drag
## slide, board-drag aim AND the slider below the board (all three
## move _striker["pos"] / board_view.aim_visible, which is what is
## compared). A release without a shot sends one final aiming=false
## at once, so the peer's guide clears instead of freezing.
func _maybe_send_aim(delta: float) -> void:
	if mode != "online" or net == null or phase != "place" or not _is_local_turn() or result_shown:
		return
	if _striker == null or board_view == null:
		return
	var aiming := board_view.aim_visible
	var pos: Vector2 = _striker["pos"]
	var dir: Vector2 = _aim_dir
	var power := _aim_power
	var changed := false
	if _aim_last_sent.is_empty():
		changed = true
	else:
		var lp: Vector2 = _aim_last_sent["pos"]
		var ld: Vector2 = _aim_last_sent["dir"]
		if pos.distance_to(lp) > 4.0 or dir.distance_to(ld) > 0.02 or absf(power - float(_aim_last_sent["power"])) > 0.03 or bool(_aim_last_sent["aiming"]) != aiming:
			changed = true
	_aim_send_accum += delta
	var cleared := _aim_broadcast_on and not aiming and not _dragging
	if (changed and _aim_send_accum >= AIM_SEND_INTERVAL) or cleared:
		_aim_send_accum = 0.0
		_aim_last_sent = {"pos": pos, "dir": dir, "power": power, "aiming": aiming}
		_aim_broadcast_on = aiming
		net.send_aim({"sx": pos.x, "sy": pos.y, "dx": dir.x, "dy": dir.y, "power": power, "aiming": aiming})

func _cancel_striker_glide() -> void:
	_striker_glide_shot = {}
	_striker_glide_t = 0.0
	_striker_glide_settle = false
	_striker_glide_duration = STRIKER_GLIDE_DURATION

## v9-match: glide the striker to a baseline spot with no shot
## attached (end-of-shot settle). Near enough already: place it.
func _glide_striker_to(target: Vector2, duration: float) -> void:
	if _striker == null:
		return
	if (_striker["pos"] as Vector2).distance_to(target) <= STRIKER_GLIDE_MIN_DIST:
		_cancel_striker_glide()
		_striker["pos"] = target
		return
	_striker_glide_from = _striker["pos"]
	_striker_glide_to = target
	_striker_glide_t = 0.0
	_striker_glide_duration = duration
	_striker_glide_settle = true
	_striker_glide_shot = {}

func _tick_striker_glide(delta: float) -> void:
	if _striker_glide_shot.is_empty() and not _striker_glide_settle:
		return
	if phase != "place":
		# The board left "place" without us (game over) — the glide
		# is void.
		_cancel_striker_glide()
		return
	_striker_glide_t += delta / _striker_glide_duration
	var t := minf(1.0, _striker_glide_t)
	# v9-match: smoothstep ease (was linear) — the glide starts and
	# lands gently instead of moving at a flat rate and stopping dead.
	var e := t * t * (3.0 - 2.0 * t)
	_striker["pos"] = _striker_glide_from.lerp(_striker_glide_to, e)
	if _striker_glide_settle:
		# The slider handle follows the gliding striker, so the
		# track never disagrees with the board mid-settle.
		_sync_slider_to_striker()
	if t >= 1.0:
		var shot := _striker_glide_shot
		var target := _striker_glide_to
		_cancel_striker_glide()
		if not shot.is_empty():
			_start_remote_shot(shot, target)

## v9-match: ease the remote striker toward its live-aim target
## (see _on_remote_aim). Critically damped follow — ~50 ms behind
## the peer's latest message, never a snap. The aim guide's origin
## rides along, so the whole far-side picture glides.
func _tick_remote_aim(delta: float) -> void:
	if not _remote_aim_active or _striker == null or board_view == null:
		return
	if phase != "place" or int(rules_state["turn"]) == local_seat:
		_remote_aim_active = false
		return
	var cur: Vector2 = _striker["pos"]
	var next := cur.lerp(_remote_aim_target, minf(1.0, delta * 18.0))
	if next.distance_to(_remote_aim_target) < 1.0:
		next = _remote_aim_target
	_striker["pos"] = next
	if board_view.aim_visible:
		board_view.aim_from = next

func _on_remote_state(data: Dictionary) -> void:
	if phase == "shooting":
		# v8.4: a snapshot that arrives mid-shot is QUEUED, not
		# dropped — _resolve_shot applies it once the board is free.
		_pending_remote_state = data.duplicate()
		return
	# v8.4: stale/duplicate snapshots (same seq from the same sender)
	# are ignored — a replayed snapshot must never rewind the board.
	if mode == "online" and _seq_seen(_last_state_seq, int(data.get("from_seat", -1)), int(data.get("seq", -1))):
		return
	_remote_shot_in_flight = false
	# A state resync moves the striker (placement below). A striker
	# glide in progress is NOT dropped outright: the shot is still
	# valid unless the resync moved the turn to us — it restarts from
	# the new placement instead (a stale state arriving mid-glide is
	# near-impossible — the channel is ordered and the current shot's
	# own state only comes at settle, seconds later — but if one does
	# arrive, the shot must survive it).
	var gliding := not _striker_glide_shot.is_empty()
	# v8 motion: apply the snapshot's positions as an EASE, not a snap
	# (see _start_remote_sync). Activity flips immediately — a pocketed
	# piece must vanish at once, a returned one must reappear — but
	# positions glide to their targets over 0.2 s, so any residual
	# replay divergence resolves as a smooth slide, not a teleport.
	# v8.4: the snapshot travels in the SENDER's frame — translate
	# it (2p frames are mirrored) before it becomes my rules.
	rules_state = _translate_remote_rules(data["rules"])
	is_break = bool(data["is_break"])
	for i in range(mini(data["pieces"].size(), pieces.size())):
		var sp: Dictionary = data["pieces"][i]
		(pieces[i] as Dictionary)["active"] = bool(sp["active"])
	_place_striker_for_turn()
	# v8.4: the timer comes from the AUTHORITY's snapshot when it
	# carries one (fixed 20 s online) — never the local striker's
	# _shot_time(), which differed per phone.
	if data.has("turn_time_max"):
		turn_time_max = float(data["turn_time_max"])
		turn_time_left = turn_time_max
	else:
		turn_time_max = _shot_time()
		turn_time_left = turn_time_max
	_update_hud()
	if gliding:
		if int(rules_state["turn"]) == local_seat:
			_cancel_striker_glide() # the turn moved on — the shot is stale
		else:
			_striker_glide_from = _striker["pos"]
			_striker_glide_t = 0.0
	# The targets are built AFTER placement on purpose: the striker is
	# excluded (its target is its placed position, so the ease never
	# drags it back to where it rested before this resync — that would
	# put it on the wrong baseline in 4p, or mid-glide anywhere).
	var targets: Array = []
	for i in range(mini(data["pieces"].size(), pieces.size())):
		var sp2: Dictionary = data["pieces"][i]
		if String((pieces[i] as Dictionary)["kind"]) == "striker":
			targets.append((pieces[i] as Dictionary)["pos"])
		else:
			# v8.5: snapshot positions travel in the SENDER's frame
			# — mirror them (2p online), so the ease lands on my
			# board, the 180° mirror of theirs. 4p: as received.
			targets.append(_mirror_remote_pos(Vector2(float(sp2["x"]), float(sp2["y"]))))
	_start_remote_sync(targets)
	# v8.4: the resync may have moved the turn back to the remote
	# side — replay a shot that was queued on a turn mismatch.
	_play_pending_remote_shot()

## v8.4: apply a state snapshot queued while a shot was settling
## (see _on_remote_state). Called at the end of _resolve_shot.
func _apply_pending_remote_state() -> void:
	if _pending_remote_state.is_empty():
		return
	var st := _pending_remote_state
	_pending_remote_state = {}
	_on_remote_state(st)

## v8 motion: a remote state snapshot eases in over
## REMOTE_SYNC_DURATION instead of teleporting the pieces to the
## shooter's positions in one frame. Runs in _process while phase ==
## "place" (never fights the physics sim); any shot start snaps it to
## its targets first (see _shoot).
func _start_remote_sync(targets: Array) -> void:
	_remote_sync_from.clear()
	_remote_sync_targets.clear()
	var need := false
	for i in range(mini(targets.size(), pieces.size())):
		var target: Vector2 = targets[i]
		_remote_sync_from.append((pieces[i] as Dictionary)["pos"])
		_remote_sync_targets.append(target)
		if ((pieces[i] as Dictionary)["pos"] as Vector2).distance_to(target) > 0.5:
			need = true
	_remote_sync_t = 0.0
	if not need:
		_remote_sync_from.clear()
		_remote_sync_targets.clear()

func _finish_remote_sync() -> void:
	if _remote_sync_targets.is_empty():
		return
	for i in range(mini(_remote_sync_targets.size(), pieces.size())):
		# v10.1: a local drag owns the striker — a snapshot that
		# lands mid-drag must never snap it back to the pre-drag
		# spot (the shot would then fire from the wrong place).
		# Every other piece snaps to its target as before.
		if _dragging and String((pieces[i] as Dictionary).get("kind", "")) == "striker":
			continue
		(pieces[i] as Dictionary)["pos"] = _remote_sync_targets[i]
	_remote_sync_from.clear()
	_remote_sync_targets.clear()
	_remote_sync_t = 0.0

func _tick_remote_sync(delta: float) -> void:
	if _remote_sync_targets.is_empty() or phase != "place":
		return
	_remote_sync_t += delta / REMOTE_SYNC_DURATION
	var t := minf(1.0, _remote_sync_t)
	# v9-match: smoothstep ease (was linear) — the snapshot lands
	# gently instead of sliding flat and stopping dead.
	var e := t * t * (3.0 - 2.0 * t)
	for i in range(mini(_remote_sync_targets.size(), pieces.size())):
		# v10.1: same drag-owns-the-striker rule as the snap above
		# — the ease must not fight the finger for 0.2 s.
		if _dragging and String((pieces[i] as Dictionary).get("kind", "")) == "striker":
			continue
		(pieces[i] as Dictionary)["pos"] = (_remote_sync_from[i] as Vector2).lerp(_remote_sync_targets[i], e)
	if t >= 1.0:
		_remote_sync_from.clear()
		_remote_sync_targets.clear()

func _on_opponent_left() -> void:
	if result_shown:
		return
	# 4p: the server tells us which seat left (Net.last_opponent_left_seat).
	# If my PARTNER left, my team forfeits; if an opponent left, my team wins.
	var win_seat := local_seat
	if player_count == 4 and net != null and net.last_opponent_left_seat >= 0 and CarromRules.team_of(rules_state, net.last_opponent_left_seat) == CarromRules.team_of(rules_state, local_seat):
		win_seat = (local_seat + 1) % player_count
	# v8.4: a disconnect is NOT an instant win on the non-authority
	# phone — a transient relay drop mid-match is indistinguishable
	# from a real leave, and the Dec 2 match proved a locally
	# computed win can be wrong. The AUTHORITY decides at once (and
	# sends the authoritative result); the other phone waits out a
	# grace period for that decision and only then awards the win
	# itself (the authority may itself be the one that dropped).
	if mode == "online" and net != null and not _is_turn_authority():
		_opponent_left_pending = true
		_pending_left_winner = win_seat
		_opponent_left_grace_left = OPPONENT_LEFT_GRACE_S
		_show_message("Opponent disconnected — confirming…", 2.5)
		return
	if win_seat == local_seat:
		_show_message("Opponent left — you win!", 2.5)
	else:
		_show_message("Your partner left — your team loses.", 2.5)
	rules_state["over"] = true
	rules_state["winner"] = win_seat
	rules_state["lose_reason"] = "opponent_left"
	_show_result()

## v8.4: the grace period ran out with no word from the authority —
## the peer is gone for good, so award the pending outcome now.
func _apply_pending_opponent_left() -> void:
	if not _opponent_left_pending or result_shown:
		_opponent_left_pending = false
		return
	_opponent_left_pending = false
	if _pending_left_winner == local_seat:
		_show_message("Opponent left — you win!", 2.5)
	else:
		_show_message("Your partner left — your team loses.", 2.5)
	rules_state["over"] = true
	rules_state["winner"] = _pending_left_winner
	rules_state["lose_reason"] = "opponent_left"
	_show_result()

## v8.4: the authority's ONE result decision, sent by the authority
## (see _show_result) and applied here. Public — Main forwards
## Net.auth_result_received to this. If a local result is already
## showing with the SAME winner, this only confirms it (enabling
## COLLECT); if no result is showing yet, the authoritative winner
## IS the result. A conflicting local result is left standing — a
## rules win is computed from the same shot on both phones, so the
## two can only disagree on a forfeit, which the non-authority
## never computes any more.
func apply_authoritative_result(data: Dictionary) -> void:
	_on_authoritative_result(data)

func _on_authoritative_result(data: Dictionary) -> void:
	if mode != "online":
		return
	if _seq_seen(_last_auth_seq, int(data.get("from_seat", -1)), int(data.get("seq", -1))):
		return
	_opponent_left_pending = false
	_authoritative_result_received = true
	# v8.4: the winner travels in the AUTHORITY's frame — translate
	# it (2p frames are mirrored) before comparing or rendering.
	var auth_winner := _translate_remote_seat(int(data.get("winner", -1)))
	if net != null and int(data.get("seq", -1)) >= 0:
		net.send_result_ack(int(data.get("seq", -1)))
	if result_shown:
		if auth_winner == int(rules_state.get("winner", -2)):
			_confirm_result()
		return
	rules_state["over"] = true
	rules_state["winner"] = auth_winner
	rules_state["lose_reason"] = String(data.get("reason", ""))
	_result_confirmed = true
	_show_result()

## v8.4: the peer confirmed my authoritative result — stop resending.
func _on_result_ack(data: Dictionary) -> void:
	if int(data.get("seq", -1)) == _auth_result_seq:
		_result_acked = true
		_auth_result_pending = {}

## v8.4: confirm a locally shown result against the authority's
## decision — the held pot becomes collectable.
func _confirm_result() -> void:
	_result_confirmed = true
	if _collect_button != null:
		_collect_button.disabled = false
	if _double_button != null:
		_double_button.disabled = false
	if _double_label != null and _double_label.text.contains("Waiting for result confirmation"):
		_double_label.text = "Result confirmed — collect your winnings!"
	_show_message("Result confirmed.", 2.0)

# ---------------------------------------------------------------------- AI

func _process(delta: float) -> void:
	# v8 motion: the remote-state ease and the striker glide run on
	# the render clock, never on the physics sim.
	_tick_remote_sync(delta)
	_tick_striker_glide(delta)
	# v9-match: the opponent's live aim eases toward its target here
	# too (never a snap on receipt).
	_tick_remote_aim(delta)
	# Held press on the striker arms aim (gesture reconciliation):
	# once armed, any drag — even a purely sideways one — is an aim
	# pull in any direction. A drag started before the hold resolves
	# in _handle_drag instead, so this only fires while the finger
	# is still near the striker. v10.1: "near" is enforced — the
	# old check armed aim after 300 ms even when the finger had
	# crept along the baseline, so a slow careful slide armed aim
	# mid-gesture and the striker stopped following the finger.
	if _dragging and _drag_mode == "pending" and Time.get_ticks_msec() - _press_ticks >= AIM_ARM_MS and _press_pos.distance_to(_last_drag_pos) <= HOLD_STILL_RADIUS:
		_drag_mode = "aim"
	if _msg_timer > 0.0:
		_msg_timer -= delta
		if _msg_timer <= 0.0:
			_msg_pill.visible = false
		elif not _msg_pill.visible and not _quick_chat_is_open():
			# The toast was hidden by opening quick chat and its
			# time is not up yet — the panel has closed, so the
			# toast comes back for the rest of its time.
			_msg_pill.visible = true
	# v9-match: sequenced toasts drain when the pill frees up.
	# Look pass (v10.1): never drain one while the quick-chat panel
	# is open — it would pop over the panel (see _show_message).
	if _msg_timer <= 0.0 and not _toast_queue.is_empty() and phase != "over" and not result_shown and not _quick_chat_is_open():
		var nx: Dictionary = _toast_queue.pop_front()
		_show_message(String(nx["text"]), float(nx["seconds"]))
	# v9-match: slow-connection stall watch (online live matches only)
	# + first-match tutorial finger animation.
	_tick_slow_connection()
	_tick_tutorial(delta)
	if _hint_timer > 0.0:
		_hint_timer -= delta
		if _hint_timer <= 0.0:
			_update_hint_swap()
	# Power bar eases toward its target instead of snapping (smooth
	# feel; the drag still sets the target directly, so aiming stays 1:1).
	if _power_bar != null and _power_bar.visible:
		_power_bar.value = lerpf(_power_bar.value, _power_target, minf(1.0, delta * 14.0))
	if phase == "place" and not result_shown:
		# Turn timer (local player only in solo/tour; both seats online).
		# v8.4: online, ONLY the authority runs the deciding timer.
		# The other phone counts its DISPLAY timer down (never below
		# 0, never deciding) and freezes it while a remote shot is in
		# flight, so it cannot time out a player who already shot.
		# v9-match: the tutorial freezes the clock and the bot — the
		# player learns the controls with no timer pressure and no
		# bot shooting over the lesson. Every branch below carries
		# the not _tutorial_active condition for that reason.
		if _is_local_ai_mode() and not _tutorial_active:
			if int(rules_state["turn"]) == local_seat:
				_tick_timer(delta)
		elif mode == "online" and not _is_turn_authority() and not _tutorial_active:
			# v8.4: a STARTED match only ever displays the authority's
			# timer (never decides). A match that NEVER started (no
			# real shot by either side) is different: either phone
			# may cancel it — the cancel pays nothing and refunds
			# both stakes, so it cannot create a mirrored win, and a
			# phone whose peer never joined must be able to escape
			# the dead board even when the ABSENT peer is the
			# authority. See _tick_timer's matching guard.
			if _any_real_shot:
				_tick_display_timer(delta)
			else:
				_tick_timer(delta)
		elif not _remote_shot_in_flight and not _tutorial_active:
			_tick_timer(delta)
		# AI move.
		if _is_local_ai_mode() and int(rules_state["turn"]) != local_seat and not _tutorial_active:
			_run_ai(delta)
		# v8.5: broadcast my live aim/slide to the peer (online
		# only) — the peer renders my aiming on the far side.
		_maybe_send_aim(delta)
	_update_timer_bar()
	# v8.4: the authority re-sends its result every 2 s until the
	# peer acks it (the relay is best-effort — a dropped result
	# must not strand the peer on an unconfirmed win screen).
	if mode == "online" and not _auth_result_pending.is_empty() and not _result_acked and result_shown:
		_auth_resend_accum += delta
		if _auth_resend_accum >= 2.0:
			_auth_resend_accum = 0.0
			if net != null:
				net.send_authoritative_result(int(_auth_result_pending["winner"]),
					String(_auth_result_pending["reason"]), int(_auth_result_pending["seq"]),
					int(_auth_result_pending["board_score"]))
	# v8.4: opponent-left grace period on the non-authority phone.
	if _opponent_left_pending and not result_shown:
		_opponent_left_grace_left -= delta
		if _opponent_left_grace_left <= 0.0:
			_apply_pending_opponent_left()

## v8.4: display-only countdown for the non-authority phone. It
## never expires, never passes a turn, never counts a timeout — it
## only shows the time the authority broadcast, frozen at 0 while
## waiting for the authority's next turn message.
func _tick_display_timer(delta: float) -> void:
	if _remote_shot_in_flight:
		return
	turn_time_left = maxf(0.0, turn_time_left - delta)

func _tick_timer(delta: float) -> void:
	# v8.4: the non-authority phone NEVER decides a STARTED match on
	# its timer — a direct call (or a future _process path) is a
	# no-op there. The one exception is a match that never started
	# (no real shot by either side): either phone may cancel it,
	# because the cancel pays nothing, refunds both stakes, and
	# cannot create a mirrored win — and the peer that never joined
	# may itself be the authority. Turn-passing and forfeits stay
	# authority-only: they live behind _any_real_shot below, which
	# this guard already excluded for the non-authority phone.
	if mode == "online" and not _is_turn_authority() and _any_real_shot:
		return
	turn_time_left -= delta
	if turn_time_left <= 0.0:
		turn_time_left = turn_time_max
		if int(rules_state["turn"]) == local_seat:
			# v8: the timeout counter only accumulates once both
			# players are confirmed in — a board that opened before
			# the peer joined must never forfeit on its timer. The
			# turn still passes below (via _resolve_shot(true)).
			if _both_joined:
				timeouts_in_a_row += 1
			_show_message("Time out! Turn passes.", 2.0)
			if mode == "online" and _both_joined and timeouts_in_a_row >= 2:
				# v8: two timeouts with no shot ever played is a
				# match that never started — cancel with a refund,
				# never a forfeit loss (and never a phantom win for
				# the other side).
				if not _any_real_shot:
					_cancel_unstarted_match()
					return
				_show_message("2 time-outs — you forfeit.", 2.5)
				rules_state["over"] = true
				# Winner is a seat on the opposing team (2p: 1 - local).
				rules_state["winner"] = (local_seat + 1) % player_count
				rules_state["lose_reason"] = "timeout_forfeit"
				_show_result()
				return
		else:
			if _both_joined:
				remote_timeouts += 1
			var timed_out: int = rules_state["turn"]
			var my_team := CarromRules.team_of(rules_state, local_seat)
			if player_count == 4 and CarromRules.team_of(rules_state, timed_out) == my_team:
				_show_message("Your partner timed out.", 2.0)
			else:
				_show_message("Opponent timed out.", 2.0)
			if mode == "online" and _both_joined and remote_timeouts >= 2:
				# v8: same no-shot cancel as the local branch — the
				# Dec 1 phantom win was exactly this path (two
				# remote timeouts, nobody ever played a shot).
				if not _any_real_shot:
					_cancel_unstarted_match()
					return
				rules_state["over"] = true
				# If the timed-out player is on MY team, my team loses;
				# otherwise my team wins (2p: always the opponent).
				if player_count == 4 and CarromRules.team_of(rules_state, timed_out) == my_team:
					rules_state["winner"] = (local_seat + 1) % player_count
				else:
					rules_state["winner"] = local_seat
				rules_state["lose_reason"] = "timeout_forfeit"
				_show_result()
				return
		# Missed shot: resolve an empty stroke. This is a timeout, not a
		# shot — _resolve_shot(true) leaves the timeout counters and the
		# break-miss count alone (F4, F11a).
		_shot_pocketed.clear()
		_shot_striker_pocketed = false
		phase = "settling"
		_resolve_shot(true)

func _run_ai(delta: float) -> void:
	if _ai_stage == 0:
		_ai_wait += delta
		if _ai_wait >= 0.9:
			_ai_wait = 0.0
			var own := CarromRules.own_color(rules_state, 1 - local_seat)
			_ai_shot = CarromAI.choose_shot(pieces, own, difficulty, rules_state, is_break, 1 - local_seat)
			_ai_stage = 1
	elif _ai_stage == 1:
		# Slide the striker to the chosen x, then shoot.
		var target_x: float = _ai_shot["striker_x"]
		_striker["pos"].x = move_toward(_striker["pos"].x, target_x, 900.0 * delta)
		# v8.5: the bot's aim is VISIBLE on its (top) side — the same
		# orange arrow + dotted guide the player sees while aiming,
		# from the bot's striker position, so the player watches the
		# bot line the shot up instead of the striker just firing.
		# _shoot clears the guide the moment the stroke starts.
		var bdir: Vector2 = _ai_shot["dir"]
		board_view.aim_visible = true
		board_view.aim_from = _striker["pos"]
		board_view.aim_dir = bdir
		board_view.aim_power = float(_ai_shot["power"])
		board_view.aim_assist = false
		board_view.pocket_glow = _lined_up_pocket(bdir)
		if absf(_striker["pos"].x - target_x) < 2.0:
			_ai_stage = 0
			_shoot(_ai_shot["dir"], _ai_shot["power"], false)

func _update_timer_bar() -> void:
	if phase == "place" and not result_shown:
		_timer_bar.visible = true
		_timer_bar.max_value = turn_time_max
		_timer_bar.value = turn_time_left
	else:
		_timer_bar.visible = false

# -------------------------------------------------------------------- result

## v8 phantom-win fix: cancel a match that never really started (no
## real shot by either side) WITHOUT a result screen — no winner, no
## coins, no XP, no match points, no level-up, no result reported to
## the server, no match counted. My locked stake is refunded in full;
## the peer is told (forfeit) so their side cancels the same way
## instead of sitting on a dead board. The screen says the opponent
## didn't join, and HOME returns home.
func _cancel_unstarted_match() -> void:
	if _no_start_cancelled or result_shown:
		return
	_no_start_cancelled = true
	# v10.1 match banner: the match is over before it started —
	# the banner comes down with it.
	_hide_match_banner()
	result_shown = true # block any later _show_result (e.g. a late opponent_left)
	phase = "over"
	# F5: a result must never leave the tree paused — the cancel
	# screen runs unpaused, like the result screen.
	get_tree().paused = false
	# Tell the peer first: their board cancels the same way (their
	# _show_result gate converts the forfeit into a no-start cancel
	# too, since no shot was played on either side).
	if mode == "online" and net:
		net.send_forfeit()
		# v8 dedupe (2026-12-01 duplicate-match incident): a
		# never-started match's row must die with the cancel — its
		# row sits at 'waiting' forever otherwise, and the next
		# search re-joins this dead row instead of finding a new
		# opponent (or pairs the same two players a second time).
		net.expire_current_match_row()
	var refunded := Save.recover_pending_stake()
	var lines: Array = ["Opponent didn't join."]
	if refunded > 0:
		lines.append("Your stake ◉ %d refunded." % refunded)
	else:
		lines.append("No stake was taken.")
	var pop: Dictionary = UiKit.popup_window("Opponent didn't join", Vector2(560, 420))
	_hud.add_child(pop["dim"])
	var box: VBoxContainer = pop["box"]
	box.add_child(UiKit.body_label("\n".join(lines), 24))
	var home := UiKit.dark_button("HOME", 26)
	# Dec 7 (boss): thin long buttons -> the Disc Pool size, 420x96 centred.
	home.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	home.custom_minimum_size = Vector2(420, 96)
	box.add_child(home)
	pop["close"].pressed.connect(func() -> void: exit_to_home.emit())
	home.pressed.connect(func() -> void: exit_to_home.emit())

func _show_result() -> void:
	if result_shown:
		return
	# v10.1 match banner: the result screen is up — the banner
	# comes down (it must never sit over the result popup).
	_hide_match_banner()
	# v8 phantom-win fix: an online result with no real shot ever
	# played is a match that never started (opponent never joined /
	# never moved, forfeit before the first stroke, opponent left
	# during the first turn). It pays NOTHING — no winner screen, no
	# coins, no XP, no match points, no level-up — and refunds the
	# stake instead (see _cancel_unstarted_match). A match that really
	# started (any real shot by either side) is unaffected.
	if mode == "online" and not _any_real_shot:
		_cancel_unstarted_match()
		return
	result_shown = true
	phase = "over"
	# V6 pairing (2026-12-01): the entry stake is settled by this
	# result (win -> pot held, loss -> gone, draw -> refunded) — so
	# the unfinished-match record clears here. A match that never
	# reaches this point keeps Save.pending_stake set, and Save
	# recovers it at the next launch.
	Save.pending_stake = 0
	# v8 dedupe (2026-12-01 duplicate-match incident): a finished
	# match's row must die at the result — it sits at 'waiting'
	# forever otherwise (nothing ever sets 'playing' / 'finished'),
	# and the next search — mine or the PEER's — re-joins this dead
	# row or pairs the same two players a second time. The peer is
	# already connected (mesh/relay), so expiring the discovery row
	# cannot disturb the game in progress; both sides expire it
	# (idempotent PATCH) when their own result fires.
	if mode == "online" and net != null:
		net.expire_current_match_row()
	# F5: a result must never leave the tree paused (e.g. an opponent
	# leaving while the pause menu is open) — the result screen runs
	# unpaused.
	get_tree().paused = false
	var winner: int = rules_state["winner"]
	# A draw is winner < 0. The rules engine never produces one yet (every
	# board has a winner); the refund path below is implemented + tested
	# so it is ready when a draw outcome exists.
	var is_draw := winner < 0
	# Win = the winning TEAM is my team (2p: team == player).
	var won: bool = false
	if not is_draw:
		won = CarromRules.team_of(rules_state, winner) == CarromRules.team_of(rules_state, local_seat)
	# v8.4 RESULT AUTHORITY (online, live peer): only the authority
	# (the breaker) decides a forfeit/timeout result. A non-authority
	# phone that computed a rules win locally holds the pot
	# UNCONFIRMED until the authoritative result arrives — COLLECT
	# stays disabled and the exit backstop does not credit until then
	# (see _on_collect_pot / _exit_result_home). No live peer (net
	# null — tests, solo-forced online) means the local result IS
	# confirmed, as before. The decision itself is SENT below, after
	# the settlement report, so it is the last message out.
	if mode == "online" and net != null:
		if _is_turn_authority():
			_result_confirmed = true
		elif won:
			_result_confirmed = _authoritative_result_received
		else:
			_result_confirmed = true
	else:
		_result_confirmed = true
	if won:
		Sfx.win()
		Sfx.cheer()
	elif not is_draw:
		Sfx.foul()
	# Pot math (staked modes only: online + tour). 2p: pot = your stake +
	# opponent's stake. 4p: pot = all four stakes; YOUR share = your
	# team's half of the pot. Tour: the bot mirrors your stake, so the
	# pot is always 2x your stake (WorldTour.mirror_stake).
	var pot := 0
	var my_share := 0
	if _is_staked_mode():
		if player_count == 4:
			pot = Stakes.pot_4p(stakes4)
			my_share = Stakes.payout_4p(stakes4, local_seat, "win" if won else ("draw" if is_draw else "loss"))
		else:
			pot = your_stake + opp_stake
			my_share = Stakes.payout(your_stake, opp_stake, "win" if won else ("draw" if is_draw else "loss"))
	# F13 Phase 2: a settlement that arrived before the result screen
	# (belt-and-braces — normally it arrives after our own report, once
	# both sides agree) overrides the local computation for online
	# matches. The server's payout is authoritative; the local math
	# above is only the fallback when no settlement exists.
	if mode == "online" and _server_settlement >= 0:
		if player_count == 4:
			my_share = Settlement.credit_for_outcome_4p(stakes4, local_seat, "win" if won else ("draw" if is_draw else "loss"), _server_settlement, true)
		else:
			my_share = Settlement.credit_for_outcome(your_stake, opp_stake, "win" if won else ("draw" if is_draw else "loss"), _server_settlement, true)
		pot = _server_settlement_pot
	# v9 rewards: the just-finished result, for Main's exit-to-home
	# wrapper. Set once, here, after the pot is final (settlement
	# override included). A loss/draw reports a 0 pot — the Coin
	# Rewards popup only ever shows for a win with a pot.
	last_result_won = won
	last_result_pot = my_share if won else 0
	# F13 Phase 2: report the outcome so the server can settle the pot.
	# It pays only when both sides' reports agree (win+loss, or
	# draw+draw); a forfeit/disconnect win reports too, but the room is
	# already gone by then, so the server ignores it and the local win
	# stands. Tour/solo/bot matches never report (no server, no stakes).
	if mode == "online" and net != null:
		net.send_result("win" if won else ("draw" if is_draw else "loss"))
		# v8.4: the authority's decision goes out AFTER the report,
		# so it is the last message the peer sees — and the one its
		# ack answers. The peer renders from this, never from its
		# own timeout counters.
		if _is_turn_authority():
			_send_authoritative_result()
	# Economy (v5): solo vs AI is free practice — ZERO coins, win or lose.
	# Staked modes pay the POT — but a WIN does not credit immediately:
	# the premium win screen HOLDS the pot until the player COLLECTs it,
	# or watches 2 ads to DOUBLE it (see _show_premium_win). A draw
	# refunds immediately; a loss credits nothing. No queen / no-guide /
	# level-up coin bonuses anywhere — the only coin sources are the ad
	# ladder and match stakes, so a zero balance can never be farmed
	# back through matches. World Tour (v8) is staked exactly like
	# online: the bot mirrors your stake, so the pot is real coins in
	# and out — and losing a tour match costs the stake.
	var coins_earned := 0
	if mode == "solo":
		if won:
			Save.solo_wins += 1
	elif won:
		if mode == "tour":
			Save.tour_wins += 1
			# v10-tourpass: record the win on the stage it was won on
			# (drives later stage unlocks + the per-stage progress).
			if tour_stage_id != "":
				TourStages.record_stage_win(tour_stage_id)
		else:
			Save.online_wins += 1
		_pot_pending = my_share
		_pot_credited = false
		_double_ads = 0
		# F9: persist the held pot — if the app is killed on the win
		# screen, the next match recovers it from Save.pending_pot.
		Save.pending_pot = my_share
		Save.save()
	elif is_draw:
		coins_earned = my_share # refund of own stake
	# v11 match points (§4, per-coin formula): 10 pts per OWN coin
	# pocketed + 25 for a covered queen + 50 win bonus. Computed
	# BEFORE the XP line — points FEED the XP/level system, so an
	# online match's XP is the base XP + the points earned. Solo/tour
	# pay no points (and no XP from points), like they pay no coins.
	var mp_earned := 0
	if mode == "online":
		mp_earned = MatchPoints.points_for_coins(_my_coins_pocketed, local_covered_queen, won)
		Save.match_points += mp_earned
		if is_draw:
			Save.online_draws += 1
	var xp_earned := Save.XP_PER_MATCH + (Save.XP_PER_WIN if won else 0) + (Save.XP_PER_QUEEN if local_covered_queen else 0) + mp_earned
	var new_level := Save.add_xp(xp_earned)
	Save.add_coins(coins_earned)
	Save.matches_played += 1
	if won:
		Save.matches_won += 1
	Save.interstitial_counter += 1
	Save.save()
	# Play Games Services: report the finished match — leaderboard score
	# + achievement triggers. Fire-and-forget: PlayGames no-ops while
	# signed out / offline / unconfigured, so the result screen never
	# blocks on it. Win streak + lifetime coins pocketed are tracked
	# here (Hat-Trick needs consecutive wins; Sharpshooter needs the
	# lifetime coin total) — no economy change, these are counters only.
	var my_team := CarromRules.team_of(rules_state, local_seat)
	var my_coins := int((rules_state["pocketed"] as Array)[my_team])
	Save.total_coins_pocketed += my_coins
	if won:
		Save.win_streak += 1
		# v9-match: profile-screen counters — best streak is the max
		# ever reached; winnings sum my share on every win.
		Save.best_win_streak = maxi(Save.best_win_streak, Save.win_streak)
		Save.total_match_winnings += my_share
	else:
		Save.win_streak = 0
	Save.save()
	PlayGames.report_match_result({
		"won": won,
		"matches_played": Save.matches_played,
		"matches_won": Save.matches_won,
		"win_streak": Save.win_streak,
		"coins_pocketed": my_coins,
		"queen_covered": local_covered_queen,
		"clean_sweep": won and my_coins >= 9,
		"total_coins_pocketed": Save.total_coins_pocketed,
		"score": PlayGames.compute_match_score(my_coins, local_covered_queen, won),
		"match_points": mp_earned,
		"match_points_total": Save.match_points,
	})
	# Interstitial policy: only after every 3rd match.
	var show_ad := Save.interstitial_counter % AdsConfig.INTERSTITIAL_EVERY_N_MATCHES == 0
	if won:
		_show_premium_win(my_share, pot, xp_earned, new_level, winner, mp_earned)
	else:
		var lines: Array = []
		if mode == "solo":
			lines.append("Practice loss — no coins lost.")
		elif is_draw:
			lines.append("Draw — your stake ◉ %d refunded" % your_stake)
		else:
			if player_count == 4:
				lines.append("Your team lost — the pot ◉ %d goes to the other team" % pot)
			else:
				lines.append("Your stake ◉ %d  •  Opponent stake ◉ %d" % [your_stake, opp_stake])
				if mode == "tour":
					lines.append("World Tour loss — %s wins your stake ◉ %d" % [opponent_name, your_stake])
				else:
					lines.append("Online loss — you lost your stake ◉ %d" % your_stake)
		lines.append("XP: +%d" % xp_earned)
		if mode == "online":
			lines.append(MatchPoints.result_line(mp_earned, Save.match_points))
		if new_level > 0:
			lines.append("LEVEL UP! Now Lv %d · %s" % [new_level, Save.rank_name()])
		if winner >= 0:
			lines.append("Board score: %d" % CarromRules.board_score(rules_state, winner))
		if rules_state.get("lose_reason", "") != "":
			lines.append("Reason: %s" % String(rules_state["lose_reason"]).replace("_", " "))
		var pop: Dictionary = UiKit.popup_window("DRAW" if is_draw else "You Lost", Vector2(560, 560))
		_hud.add_child(pop["dim"])
		var box: VBoxContainer = pop["box"]
		box.add_child(UiKit.body_label("\n".join(lines), 24))
		var again := UiKit.gold_button("REMATCH" if mode == "solo" else "FIND REMATCH", 28)
		var home := UiKit.dark_button("HOME", 26)
		# Dec 7 (boss): thin long buttons -> the Disc Pool size, 420x96 centred.
		again.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		again.custom_minimum_size = Vector2(420, 96)
		home.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		home.custom_minimum_size = Vector2(420, 96)
		box.add_child(again)
		box.add_child(home)
		pop["close"].pressed.connect(func() -> void: exit_to_home.emit())
		home.pressed.connect(func() -> void: exit_to_home.emit())
		again.pressed.connect(func() -> void: rematch_requested.emit())
	if show_ad:
		Ads.maybe_show_interstitial()

## Premium win screen (v6, redesigned v10): fireworks burst on win, the
## amount BIG and beautiful in the centre, TWO BIG chunky 3D buttons —
## (1) COLLECT with the winnings total BIG in the middle, (2) WATCH 2
## ADS to DOUBLE the winnings. The pot is HELD (not credited) until the
## player collects, doubles, or leaves the screen — leaving without
## collecting credits the base pot, so coins are never lost.
## Pot 0 (stake 0, or a friendly match): NEVER a bare "◉ 0" — the big
## button is the earn path instead (WATCH 2 ADS -> EARN the next two
## ladder steps). The stake line shows no numbers at all when the pot
## is 0. Clean-UI rule: no duplicate buttons — the old solo "PRACTICE
## WIN / TAP TO CONTINUE" button is gone (it duplicated REMATCH).
func _show_premium_win(my_share: int, pot: int, xp_earned: int, new_level: int, winner: int, mp_earned: int = 0) -> void:
	_earn_mode = false
	var has_pot := _is_staked_mode() and my_share > 0
	var pop_size := Vector2(620, 780) if has_pot or not _is_staked_mode() else Vector2(620, 660)
	var pop: Dictionary = UiKit.popup_window("MATCH RESULT", pop_size)
	_result_pop = pop
	_hud.add_child(pop["dim"])
	var box: VBoxContainer = pop["box"]
	# Merge fix (2026-12-03): the v9 winner additions (stage row +
	# avatar row + mode label) pushed this popup's content to ~1005 px
	# and the HOME button was cut off at the 1280 edge (render-measured).
	# Tighten the gaps so the whole screen fits 720x1280 with slack.
	box.add_theme_constant_override("separation", 6)
	# Fireworks over the whole screen (mouse-transparent, so the win
	# buttons underneath keep working).
	_fireworks = Fireworks.new()
	UiKit.full_rect(_fireworks)
	_hud.add_child(_fireworks)
	_fireworks.start_celebration()
	# v9-match: stage badge on top — small shield (own drawing) +
	# stage name text.
	var stage_row := HBoxContainer.new()
	stage_row.alignment = BoxContainer.ALIGNMENT_CENTER
	stage_row.add_theme_constant_override("separation", 10)
	box.add_child(stage_row)
	var shield := ShieldBadge.new()
	shield.name = "StageShield"
	stage_row.add_child(shield)
	var stage_l := Label.new()
	stage_l.name = "StageName"
	stage_l.text = _stage_name()
	stage_l.add_theme_font_size_override("font_size", 22)
	stage_l.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	stage_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	stage_row.add_child(stage_l)
	var big := Label.new()
	big.text = "★ WINNER ★"
	big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	big.add_theme_font_size_override("font_size", 44)
	big.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	big.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	big.add_theme_constant_override("shadow_offset_x", 3)
	big.add_theme_constant_override("shadow_offset_y", 3)
	box.add_child(big)
	# v9-match: winner + opponent avatars under the gold "Winner" —
	# a small chat-bubble badge rides on the winner's avatar, a
	# green add-friend badge on the opponent's.
	var av_row := HBoxContainer.new()
	av_row.name = "WinnerAvatars"
	av_row.alignment = BoxContainer.ALIGNMENT_CENTER
	av_row.add_theme_constant_override("separation", 64)
	box.add_child(av_row)
	var win_cell := VBoxContainer.new()
	win_cell.add_theme_constant_override("separation", 4)
	av_row.add_child(win_cell)
	# Look pass (v10.1): the tag used to read "Winner" directly under
	# the big "★ WINNER ★" title — a stutter. Both cells now carry the
	# player's NAME on top and their role underneath, so the avatars
	# stay level and "Winner" appears once as the role caption.
	var win_tag := Label.new()
	win_tag.name = "WinnerTag"
	win_tag.text = Save.player_name
	win_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	win_tag.add_theme_font_size_override("font_size", 20)
	win_tag.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	win_cell.add_child(win_tag)
	win_cell.add_child(_avatar_with_badge(Save.player_name.substr(0, 1).to_upper(), "CHAT", Color(0.15, 0.15, 0.15)))
	var win_name := Label.new()
	win_name.text = "Winner"
	win_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	win_name.add_theme_font_size_override("font_size", 18)
	win_name.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	win_cell.add_child(win_name)
	var opp_cell := VBoxContainer.new()
	opp_cell.add_theme_constant_override("separation", 4)
	av_row.add_child(opp_cell)
	var opp_tag := Label.new()
	opp_tag.name = "OppTag"
	opp_tag.text = opponent_name
	opp_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	opp_tag.add_theme_font_size_override("font_size", 20)
	opp_tag.add_theme_color_override("font_color", UiKit.MUTED)
	opp_cell.add_child(opp_tag)
	opp_cell.add_child(_avatar_with_badge(opponent_name.substr(0, 1).to_upper(), "+", Color(0.20, 0.70, 0.30)))
	var opp_sub := Label.new()
	opp_sub.text = "Opponent"
	opp_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	opp_sub.add_theme_font_size_override("font_size", 18)
	opp_sub.add_theme_color_override("font_color", UiKit.MUTED)
	opp_cell.add_child(opp_sub)
	# v10-social: the green "+" badge is now a working button in a
	# 2-player online match with a known opponent id — it sends a
	# friend request to this opponent. Bot / tour / 4-player / LAN
	# have no single online opponent id, so there the badge stays
	# visual-only and no button is shown.
	if _opponent_account_id() != "":
		_add_friend_button = UiKit.dark_button("+ ADD FRIEND", 18)
		_add_friend_button.custom_minimum_size = Vector2(0, 52)
		_add_friend_button.pressed.connect(_on_add_friend_pressed)
		opp_cell.add_child(_add_friend_button)
		_refresh_add_friend_button()
	# Win-screen honesty: a forfeit win used to look identical to a clean
	# win. When the loser forfeited (rules_state["lose_reason"] is set),
	# say so plainly, naming the opponent — mirroring the lose screen's
	# "Reason:" line. Clean wins (lose_reason == "") show nothing here.
	# Look pass (v10.1): these status lines (forfeit reason, stake
	# lines, "Practice win — no coins earned.") were left-aligned
	# body_labels in an otherwise centred popup — the one line hugged
	# the panel's left edge. Centred like everything else around them.
	var status_line: Callable = func(text: String) -> void:
		var l := UiKit.body_label(text, 18)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(l)
	var lose_reason := String(rules_state.get("lose_reason", ""))
	if lose_reason != "":
		var reason_text := ""
		# 4p: opponent_name is the PARTNER's name (setup_4p), and the
		# forfeiter's seat is not recorded in rules_state — so name the
		# other team, not a person. 2p: the forfeiter is the opponent.
		if lose_reason == "last_coin_queen_on_board":
			if player_count == 4:
				reason_text = "You win — the other team pocketed their last coin with the queen still on the board."
			else:
				reason_text = "You win — %s pocketed their last coin with the queen still on the board." % opponent_name
		elif lose_reason == "pocketed_opponent_last":
			if player_count == 4:
				reason_text = "You win — the other team pocketed your team's last coin."
			else:
				reason_text = "You win — %s pocketed your last coin." % opponent_name
		elif lose_reason == "timeout_forfeit":
			# v8.4: the authority's decision — the opponent ran out of
			# time twice in a row (consecutive timeouts, no shot).
			if player_count == 4:
				reason_text = "You win — the other team ran out of time twice."
			else:
				reason_text = "You win — %s ran out of time twice." % opponent_name
		elif lose_reason == "opponent_left":
			if player_count == 4:
				reason_text = "You win — a player on the other team left the match."
			else:
				reason_text = "You win — %s left the match." % opponent_name
		else:
			reason_text = "You win — %s (%s)." % [opponent_name, lose_reason.replace("_", " ")]
		status_line.call(reason_text)
	if _is_staked_mode():
		if my_share > 0:
			if player_count == 4:
				status_line.call("Your team wins!  Pot ◉ %d (4 stakes) — your team's half ◉ %d" % [pot, my_share])
			else:
				# v8.4: named per-player stake lines + the pot total —
				# "Your stake ◉ 100 + Opponent stake ◉ 100" never said
				# WHO put in what, and the pot total was not shown.
				status_line.call("You put in ◉ %d — %s" % [your_stake, Save.player_name])
				status_line.call("%s put in ◉ %d" % [opponent_name, opp_stake])
				status_line.call("Pot ◉ %d — winner takes all" % pot)
			if mode == "tour":
				# The opponent is a computer — say so right on the win screen.
				status_line.call("World Tour — you beat %s" % opponent_name)
		else:
			# Stake 0: a friendly match — no numbers at all, never ◉ 0.
			if mode == "tour":
				status_line.call("World Tour — you beat %s (friendly match, no stake)" % opponent_name)
			elif player_count == 4:
				status_line.call("Friendly doubles — no stakes.")
			else:
				status_line.call("Friendly match — no stake.")
	else:
		status_line.call("Practice win — no coins earned.")
	# Button 1 — COLLECT (staked, pot > 0): the TOTAL big in the middle.
	if _is_staked_mode():
		if my_share > 0:
			var collect := _stacked_button([
				{"text": "◉ %d" % my_share, "size": 48, "color": Color(0.12, 0.10, 0.02)},
				{"text": "TAP TO COLLECT", "size": 20, "color": Color(0.12, 0.10, 0.02)}], "gold")
			_collect_button = collect["button"]
			_collect_amount_label = collect["labels"][0]
			_collect_button.pressed.connect(_on_collect_pot)
			box.add_child(_collect_button)
			# Button 2 — DOUBLE (only when there is a pot to double).
			var dbl := _stacked_button([
				{"text": "WATCH 2 ADS", "size": 26, "color": Color(1, 1, 1)},
				{"text": "DOUBLE TO ◉ %d" % (my_share * 2), "size": 36, "color": UiKit.GOLD_LIGHT}], "purple")
			_double_button = dbl["button"]
			_double_button.pressed.connect(_on_double_pressed)
			box.add_child(_double_button)
			_double_amount_label = dbl["labels"][1] # "DOUBLE TO ◉ N" line
			_double_label = UiKit.muted_label("2 ads double your winnings — each ad also pays the ad ladder.", 17)
			_double_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			# v10 launch (render fix): this line is ~470 px and the XP
			# line below wider still — without wrapping, the widest
			# label forces the popup wider than 620 and its right edge
			# runs off the screen. Wrap so the popup stays centred.
			_double_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			box.add_child(_double_label)
		else:
			# Pot 0: no COLLECT, no DOUBLE — ONE big earn button. Two
			# ads pay the next two ladder steps (the amount shown).
			_earn_mode = true
			_earn_coins_before = Save.ad_coins_today
			var first := Save.ad_next_reward()
			if first > 0:
				var earn_amount := first + Save.ad_reward_at(Save.ad_count_today + 1)
				var earn := _stacked_button([
					{"text": "WATCH 2 ADS", "size": 26, "color": Color(1, 1, 1)},
					{"text": "EARN ◉ %d" % earn_amount, "size": 36, "color": UiKit.GOLD_LIGHT}], "pink")
				_double_button = earn["button"]
				_double_button.pressed.connect(_on_double_pressed)
				box.add_child(_double_button)
				_double_label = UiKit.muted_label("Two ads pay the ad ladder twice — no stake needed.", 17)
				_double_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				_double_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				box.add_child(_double_label)
			else:
				var capped := UiKit.muted_label("Ad limit reached today — come back tomorrow for ad coins.", 17)
				capped.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				box.add_child(capped)
	else:
		# v8: a solo win pays no coins — but the player may watch ONE ad
		# to earn the ladder amount (same ladder as the FREE COINS panel).
		# The ladder itself is paid by Main's rewarded handler; this
		# button is only the offer. Capped days show "come back tomorrow".
		var earn_amount := Save.ad_next_reward()
		if earn_amount > 0:
			var earn := _stacked_button([
				{"text": "WATCH 1 AD", "size": 26, "color": Color(1, 1, 1)},
				{"text": "EARN ◉ %d" % earn_amount, "size": 36, "color": UiKit.GOLD_LIGHT}], "pink")
			_solo_earn_button = earn["button"]
			_solo_earn_label = earn["labels"][1]
			_solo_earn_button.pressed.connect(_on_solo_earn_pressed)
			box.add_child(_solo_earn_button)
			var earn_note := UiKit.muted_label("One ad pays the current ladder amount.", 17)
			earn_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			box.add_child(earn_note)
		else:
			var capped := UiKit.muted_label("Ad limit reached today — come back tomorrow for ad coins.", 17)
			capped.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			box.add_child(capped)
	# v8.4: an online win the authority has not confirmed yet holds
	# its pot — COLLECT / DOUBLE stay disabled until the authoritative
	# result arrives (see _confirm_result). The buttons enable then;
	# the exit backstop still cannot credit until confirmation either.
	if mode == "online" and net != null and not _result_confirmed:
		if _collect_button != null:
			_collect_button.disabled = true
		if _double_button != null:
			_double_button.disabled = true
		if _double_label != null:
			_double_label.text = "Waiting for result confirmation…"
	# v8.4: balance + cloud-sync lines, filled in by _on_collect_pot
	# (and the double path) — the old screen never showed the balance
	# change, so a collect looked like nothing happened.
	_balance_label = UiKit.muted_label("", 18)
	_balance_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_balance_label)
	_sync_label = UiKit.muted_label("", 17)
	_sync_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_sync_label)
	_sync_retry_button = UiKit.dark_button("RETRY SYNC", 20)
	_sync_retry_button.visible = false
	_sync_retry_button.pressed.connect(_retry_cloud_sync)
	box.add_child(_sync_retry_button)
	# Info line: XP / level / board score / match points.
	var info := "XP: +%d" % xp_earned
	if mode == "online":
		info += "  •  " + MatchPoints.result_line(mp_earned, Save.match_points)
	if new_level > 0:
		info += "  •  LEVEL UP! Now Lv %d · %s" % [new_level, Save.rank_name()]
	if winner >= 0:
		info += "  •  Board score: %d" % CarromRules.board_score(rules_state, winner)
	var info_l := UiKit.muted_label(info, 18)
	info_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# v10 launch (render fix): with XP + match points + a level-up
	# this line is ~645 px in-game — wider than the 620 popup — so
	# it forced the popup wider and its right edge off the screen.
	# Wrap it instead; the popup stays centred and on-screen.
	info_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(info_l)
	# v9-match: mode label at the bottom of the win screen.
	var mode_l := UiKit.muted_label(_mode_label_text(), 18)
	mode_l.name = "ModeLabel"
	mode_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(mode_l)
	# v10 launch: our name on the winner screen, under the mode line.
	var brand_l := BmsBrand.brand_label(18)
	brand_l.name = "BrandLabel"
	box.add_child(brand_l)
	var again := UiKit.gold_button("REMATCH" if mode == "solo" else "FIND REMATCH", 28)
	var home := UiKit.dark_button("HOME", 26)
	# Dec 7 (boss): thin long buttons -> the Disc Pool size, 420x96 centred.
	again.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	again.custom_minimum_size = Vector2(420, 96)
	home.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	home.custom_minimum_size = Vector2(420, 96)
	box.add_child(again)
	box.add_child(home)
	pop["close"].pressed.connect(func() -> void: _exit_result_home())
	home.pressed.connect(func() -> void: _exit_result_home())
	again.pressed.connect(func() -> void: _exit_result_rematch())

## v9-match: stage name for the win screen's shield badge.
## v10-tourpass: a tour match ON a stage shows that stage's name
## (with the pot, like the online line) — a tour match with no stage
## keeps the plain "World Tour".
func _stage_name() -> String:
	if mode == "tour":
		if tour_stage_id != "":
			var stage: Dictionary = TourStages.stage_by_id(tour_stage_id)
			if not stage.is_empty():
				if your_stake + opp_stake > 0:
					return "%s  •  ◉ %d pot" % [String(stage.get("name", "World Tour")), your_stake + opp_stake]
				return String(stage.get("name", "World Tour"))
		return "World Tour"
	if mode == "online":
		if your_stake + opp_stake > 0:
			return "Online Match  •  ◉ %d pot" % (your_stake + opp_stake)
		return "Online Match"
	return "Practice Match"

## v9-match: mode label for the bottom of the win screen.
## v10 Disc Pool: the label names the game mode, so a Disc Pool win
## never reads as a Classic one.
## v10-tourpass: a staged tour match names its stage here too.
func _mode_label_text() -> String:
	var gm := "Disc Pool" if _is_discpool() else "Classic"
	if mode == "tour":
		if tour_stage_id != "":
			var stage: Dictionary = TourStages.stage_by_id(tour_stage_id)
			if not stage.is_empty():
				return "Mode: World Tour — %s  •  %s  •  vs %s" % [String(stage.get("name", "World Tour")), gm, opponent_name]
		return "Mode: World Tour  •  %s  •  vs %s" % [gm, opponent_name]
	if mode == "online":
		return "Mode: Online  •  %s  •  %d Players" % [gm, player_count]
	return "Mode: Practice  •  %s  •  vs %s" % [gm, opponent_name]

## v9-match: a gold avatar circle (initial) with a small badge riding
## on its top-right corner — a drawn chat bubble for the winner
## ("CHAT" marker; the 💬 emoji renders as tofu, see ChatBubbleIcon),
## green "+" add-friend for the opponent. v10-social: the opponent's
## badge is backed by a real "+ ADD FRIEND" button below it (2-player
## online only — see _show_result); the badge itself stays visual.
func _avatar_with_badge(initial: String, badge_text: String, badge_bg: Color) -> Control:
	var wrap := Control.new()
	# Merge fix (2026-12-03): 64 px, not 76 — the v9 avatar row was
	# part of why the win popup overflowed 720x1280 (HOME cut off).
	wrap.custom_minimum_size = Vector2(64, 64)
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var av := PanelContainer.new()
	av.add_theme_stylebox_override("panel", UiKit.panel_style(UiKit.GOLD, UiKit.GOLD, 32, 2))
	av.set_anchors_preset(Control.PRESET_TOP_LEFT)
	av.offset_left = 6
	av.offset_top = 6
	av.offset_right = 58
	av.offset_bottom = 58
	av.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(av)
	var il := Label.new()
	il.text = initial
	il.add_theme_font_size_override("font_size", 26)
	il.add_theme_color_override("font_color", UiKit.DARK_TEXT)
	il.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	il.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	il.mouse_filter = Control.MOUSE_FILTER_IGNORE
	av.add_child(il)
	var badge := PanelContainer.new()
	badge.add_theme_stylebox_override("panel", UiKit.panel_style(badge_bg, Color(1, 1, 1, 0.7), 14, 2))
	badge.set_anchors_preset(Control.PRESET_TOP_LEFT)
	badge.offset_left = 40
	badge.offset_top = 0
	badge.offset_right = 64
	badge.offset_bottom = 26
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(badge)
	if badge_text == "CHAT":
		# Drawn bubble (gold on the dark badge) instead of a text glyph.
		var icon := ChatBubbleIcon.new(Color(1.0, 0.85, 0.30), Color(0.15, 0.12, 0.08))
		icon.set_anchors_preset(Control.PRESET_CENTER)
		icon.custom_minimum_size = Vector2(20, 20)
		icon.offset_left = -10
		icon.offset_top = -10
		icon.offset_right = 10
		icon.offset_bottom = 10
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.add_child(icon)
	else:
		var bl := Label.new()
		bl.text = badge_text
		bl.add_theme_font_size_override("font_size", 16)
		bl.add_theme_color_override("font_color", Color(1, 1, 1))
		bl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		bl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		bl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.add_child(bl)
	return wrap

## A big chunky 3D button with stacked centred lines (amount BIG in the
## middle). Returns {button, labels}. `style` picks the tile pair:
## "gold" (COLLECT), "purple" (DOUBLE), "pink" (earn offers).
func _stacked_button(lines: Array, style: String) -> Dictionary:
	var pair: Dictionary = UiKit.TILE_GOLD
	if style == "purple":
		pair = UiKit.TILE_ALPHABET
	elif style == "pink":
		pair = UiKit.TILE_BALLOON
	var b := UiKit.tile_button("", 28, pair)
	b.custom_minimum_size = Vector2(0, 104)
	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiKit.full_rect(vb)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 2)
	var labels: Array = []
	for ln in lines:
		var l := Label.new()
		l.text = String(ln.get("text", ""))
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_font_size_override("font_size", int(ln.get("size", 24)))
		l.add_theme_color_override("font_color", ln.get("color", UiKit.TEXT))
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(l)
		labels.append(l)
	b.add_child(vb)
	return {"button": b, "labels": labels}

## v8.4: send the authority's ONE result decision (winner + reason
## + board score, sequenced) and hold it for re-send until the peer
## acks it. Called from _show_result, authority side only.
func _send_authoritative_result() -> void:
	if net == null:
		return
	_auth_result_seq += 1
	var reason := String(rules_state.get("lose_reason", ""))
	if reason == "":
		reason = "board_win"
	var bs := -1
	if int(rules_state.get("winner", -1)) >= 0:
		bs = CarromRules.board_score(rules_state, int(rules_state["winner"]))
	_auth_result_pending = {"winner": int(rules_state.get("winner", -1)),
		"reason": reason, "seq": _auth_result_seq, "board_score": bs}
	_result_acked = false
	_auth_resend_accum = 0.0
	net.send_authoritative_result(int(_auth_result_pending["winner"]), reason, _auth_result_seq, bs)

## F13 Phase 2 (v11): apply the server's authoritative settlement for
## this online match. Called by Main when Net.settlement_received fires.
##   * Invalid settlement (bad shape, payout outside 0..pot) — ignored;
##     the locally held pot stands.
##   * Result not shown yet — stored and applied in _show_result.
##   * Win screen open with the pot still held — the held pot is
##     RE-PRICED to the server's payout (COLLECT / DOUBLE labels updated,
##     Save.pending_pot updated so a kill on the win screen still
##     recovers the settled amount, not the claimed one).
##   * Nothing held (loss, draw already refunded, already collected) —
##     nothing to re-price; the settlement is ignored.
func apply_server_settlement(data: Dictionary) -> void:
	if mode != "online":
		return
	var parsed := Settlement.parse_settlement(data)
	if not bool(parsed.get("ok", false)):
		return
	var payout := int(parsed["payout"])
	var pot := int(parsed["pot"])
	if not result_shown:
		_server_settlement = payout
		_server_settlement_pot = pot
		return
	if _pot_credited or _pot_pending <= 0:
		return
	_server_settlement = payout
	_server_settlement_pot = pot
	_pot_pending = payout
	Save.pending_pot = payout
	Save.save()
	if _collect_amount_label:
		_collect_amount_label.text = "◉ %d" % payout
	if _double_amount_label:
		_double_amount_label.text = "DOUBLE TO ◉ %d" % (payout * 2)
	if _double_label:
		_double_label.text = "Server settled your winnings at ◉ %d — 2 ads double them." % payout

## Credit the held pot if it has not been credited yet (base amount —
## used by COLLECT and by every exit path, so coins are never lost).
func _collect_pot_if_pending() -> void:
	if _pot_pending > 0 and not _pot_credited:
		Save.add_coins(_pot_pending)
		_pot_credited = true
		_pot_pending = 0
		Save.pending_pot = 0
		Save.save()

func _on_collect_pot() -> void:
	if _pot_credited:
		return
	# v8.4: an unconfirmed online win cannot be collected yet — the
	# authority's result is still on its way. (The exit backstop is
	# gated the same way; the pot stays held in Save.pending_pot and
	# is recovered at the next match if the result never confirms.)
	if mode == "online" and net != null and not _result_confirmed:
		_show_message("Waiting for the other player to confirm the result…", 2.5)
		return
	var before := Save.coins
	var amount := _pot_pending
	_collect_pot_if_pending()
	_refresh_balance_line(before, Save.coins, amount)
	if _collect_amount_label:
		_collect_amount_label.text = "COLLECTED ✓ ◉ %d" % amount
	if _collect_button:
		_collect_button.disabled = true
	if _double_button:
		_double_button.disabled = true
	if _double_label:
		_double_label.text = "Collected ◉ %d ✓" % amount
	_sync_collect_to_cloud()

## v8.4: show the balance change on the win screen ("Balance
## ◉ 900 → ◉ 1,100 ✓") and refresh the top-bar coin pill — the old
## collect only rewrote the button label, so nothing visibly changed.
func _refresh_balance_line(before: int, after: int, _amount: int) -> void:
	if _balance_label != null:
		_balance_label.text = "Balance ◉ %d → ◉ %d ✓" % [before, after]
	_update_hud()

## v8.4: sync the new balance to the cloud at collect time, with a
## visible result + retry — the old code relied on the silent
## fire-and-forget home sync, so a failed sync left the cloud row
## stale with no sign anything was wrong. Runs async (the caller
## never awaits it); a failure never touches the local coins.
func _sync_collect_to_cloud() -> void:
	if _sync_label != null:
		_sync_label.text = "Saving to cloud…"
	var res: Dictionary = await Accounts.sync_to_cloud()
	if bool(res.get("ok", false)):
		if _sync_label != null:
			_sync_label.text = "✓ Saved to cloud"
		if _sync_retry_button != null:
			_sync_retry_button.visible = false
	else:
		if _sync_label != null:
			_sync_label.text = "Cloud sync failed — coins are safe on this device, will retry at home."
		if _sync_retry_button != null:
			_sync_retry_button.visible = true

## v8.4: retry a failed collect sync from the win screen.
func _retry_cloud_sync() -> void:
	if _sync_retry_button != null:
		_sync_retry_button.visible = false
	_sync_collect_to_cloud()

func _on_double_pressed() -> void:
	if _pot_credited or _double_ads >= 2:
		return
	# Earn mode (pot 0) has no pot to double — the two ads ARE the earn.
	if not _earn_mode and _pot_pending <= 0:
		return
	Ads.show_rewarded("double_win")
	if _double_button:
		_double_button.disabled = true # re-enabled after ad 1 lands
	if _double_label:
		_double_label.text = "Ad 1 of 2 playing…"

## Called by Main when a "double_win" rewarded ad completes. Each of the
## two ads ALSO pays the ad ladder (Main's handler pays the ladder for
## every rewarded ad) and advances it — the doubling is on top of that.
## After the 2nd ad the held pot is credited DOUBLED. In earn mode
## (pot 0) the two ads are the earn itself: the label shows the real
## amount the ladder paid (ad_coins_today delta).
func on_double_ad_watched() -> void:
	if _earn_mode:
		_double_ads += 1
		if _double_ads >= 2:
			var earned := Save.ad_coins_today - _earn_coins_before
			if _double_button:
				_double_button.disabled = true
			if _double_label:
				_double_label.text = "EARNED ◉ %d ✓" % earned
			_show_message("Ad coins earned — ◉ %d!" % earned, 3.0)
		else:
			if _double_button:
				_double_button.disabled = false
			if _double_label:
				_double_label.text = "Ad 1 of 2 watched — one more to earn!"
		return
	if _pot_credited or _pot_pending <= 0:
		return
	_double_ads += 1
	if _double_ads >= 2:
		# v11: the doubling formula lives in Stakes (one formula for
		# the win screen and the tests) — 2 ads double the SETTLED pot
		# (which a server settlement may already have re-priced).
		var doubled := Stakes.doubled_winnings(_pot_pending, _double_ads)
		var before := Save.coins
		_pot_credited = true
		_pot_pending = 0
		Save.pending_pot = 0
		Save.add_coins(doubled)
		Save.save()
		_refresh_balance_line(before, Save.coins, doubled)
		_sync_collect_to_cloud()
		if _collect_button:
			_collect_button.disabled = true
		if _double_button:
			_double_button.disabled = true
		if _double_label:
			_double_label.text = "DOUBLED! ◉ %d collected ✓" % doubled
		_show_message("Winnings DOUBLED — ◉ %d!" % doubled, 3.0)
	else:
		if _double_button:
			_double_button.disabled = false
		if _double_label:
			_double_label.text = "Ad 1 of 2 watched — one more to DOUBLE to ◉ %d!" % (_pot_pending * 2)

## Solo win ad-earn (v8): one rewarded ad pays the ladder amount. The
## ladder itself is credited by Main's rewarded handler; these methods
## only update this screen's button. Called by Main.
func _on_solo_earn_pressed() -> void:
	if _solo_earn_button:
		_solo_earn_button.disabled = true # re-enabled only if the ad fails
	Ads.show_rewarded("solo_win")

func on_solo_win_ad_watched() -> void:
	if _solo_earn_button:
		_solo_earn_button.disabled = true
	if _solo_earn_label:
		_solo_earn_label.text = "EARNED ✓"
	_show_message("Ad coins earned — check your balance!", 2.5)

func on_solo_win_ad_failed() -> void:
	if _solo_earn_button:
		_solo_earn_button.disabled = false

## F8: a failed "double_win" ad must re-enable the DOUBLE button (and
## the pot-0 EARN button — it is the same _double_button) so the offer
## is not dead for the rest of the win screen. Called by Main's
## _on_rewarded_failed("double_win"). Mirror of on_solo_win_ad_failed.
func on_double_ad_failed() -> void:
	if _double_button:
		_double_button.disabled = false

## Exit paths from the win screen: credit the base pot first if it is
## still held, then leave (coins are never lost by closing the screen).
## v8.4: an UNCONFIRMED online win is the one exception — crediting
## it on exit would pay a pot the authority never agreed to. The pot
## stays held in Save.pending_pot and is recovered at the next match
## start (the same recovery that covers a kill on the win screen).
func _exit_result_home() -> void:
	# v10.1 match banner: leaving for home — belt and braces
	# (the result screen already hid it; main._clear hides it
	# again before the home screen is built).
	_hide_match_banner()
	if _pot_pending > 0 and mode == "online" and net != null and not _result_confirmed:
		_show_message("Winnings held until the result is confirmed — they will be recovered at your next match.", 3.0)
	else:
		_collect_pot_if_pending()
	exit_to_home.emit()

func _exit_result_rematch() -> void:
	# v10.1 match banner: the old match is going — hide its banner
	# now, so the rematch's _ready is the one that shows it again
	# (main._clear frees this node before the new match is built).
	_hide_match_banner()
	if _pot_pending > 0 and mode == "online" and net != null and not _result_confirmed:
		_show_message("Winnings held until the result is confirmed — they will be recovered at your next match.", 3.0)
	else:
		_collect_pot_if_pending()
	rematch_requested.emit()

# ---------------------------------------------------------------------- HUD

## Dec 14: profile photo inside the user's gold frame — used for
## both players at the top of the gameplay screen.
func _framed_avatar(initial: String, px: float) -> Array:
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(px, px)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var disc := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.35, 0.06, 0.10)
	sb.set_corner_radius_all(int(px * 0.5))
	disc.add_theme_stylebox_override("panel", sb)
	disc.position = Vector2(px, px) * 0.14
	disc.size = Vector2(px, px) * 0.72
	holder.add_child(disc)
	var lab := Label.new()
	lab.text = initial
	lab.add_theme_font_size_override("font_size", int(px * 0.42))
	lab.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lab.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lab.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.add_child(lab)
	var frame := TextureRect.new()
	frame.texture = preload("res://art/royal/profile_frame.png")
	frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	frame.stretch_mode = TextureRect.STRETCH_SCALE
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(frame)
	return [holder, lab]

func _build_hud() -> void:
	_hud = CanvasLayer.new()
	add_child(_hud)
	var root := Control.new()
	UiKit.full_rect(root)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root = root
	_hud.add_child(root)
	# Every non-interactive HUD piece must be IGNORE too (v2): a STOP panel
	# or label over the board would eat the drag before _unhandled_input.
	# Only the pause Button stays interactive (default STOP).
	# Opponent panel (top). 4p needs a taller panel (3 player rows).
	# Premium: dark wood + gold border (reference in-game screen).
	_opp_panel = PanelContainer.new()
	_opp_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_opp_panel.add_theme_stylebox_override("panel", RoyalUi.tex_style(RoyalUi.BANNER_RED_TEX, 150.0, 90.0, 26.0))
	_opp_panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_opp_panel.offset_left = 16
	_opp_panel.offset_right = -16
	_opp_panel.offset_top = 12 + TOP_HUD_DROP
	_opp_panel.offset_bottom = (186 if player_count == 4 else 142) + TOP_HUD_DROP
	root.add_child(_opp_panel)
	var opp_box := VBoxContainer.new()
	opp_box.name = "OppBox"
	_opp_panel.add_child(opp_box)
	var opp_top := HBoxContainer.new()
	opp_top.name = "OppTop"
	opp_top.add_theme_constant_override("separation", 8)
	# v8.5 HUD: the top bar holds BOTH players side by side — the
	# opponent on the LEFT, the phone's owner on the RIGHT — each
	# with a numeric score underneath the name (ScoreRow below).
	# Mirroring is automatic: the local frame always seats the local
	# player at 0, so the owner group is built from Save.player_name
	# on every phone and the other phone shows its own owner on the
	# right.
	# 2p avatars are 40 px (two groups share one row); the 4p row
	# below keeps the old 52 px single-group layout untouched.
	if player_count == 2:
		var opp_av := _framed_avatar(opponent_name.substr(0, 1).to_upper(), 58.0)
		_opp_avatar_label = opp_av[1]
		opp_top.add_child(opp_av[0])
		var opp_name := Label.new()
		opp_name.text = "Opponent"
		opp_name.name = "OppName"
		opp_name.add_theme_font_size_override("font_size", 20)
		opp_name.add_theme_color_override("font_color", UiKit.TEXT)
		# The name yields, never overflows: it expands into the free
		# width and clips with an ellipsis (the v8.1 prompt lesson —
		# clamp to the viewport instead of forcing the bar wider).
		opp_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		opp_name.clip_text = true
		opp_top.add_child(opp_name)
		_opp_name_label = opp_name
		var opp_lv := Label.new()
		opp_lv.text = "Lv 1"
		opp_lv.name = "OppLevel"
		opp_lv.add_theme_font_size_override("font_size", 18)
		opp_lv.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
		opp_top.add_child(opp_lv)
		# Thin divider between the two player blocks.
		var divider := ColorRect.new()
		divider.color = Color(0.85, 0.65, 0.15, 0.55)
		divider.custom_minimum_size = Vector2(2, 36)
		divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
		opp_top.add_child(divider)
		var my_av := _framed_avatar(Save.player_name.substr(0, 1).to_upper(), 58.0)
		opp_top.add_child(my_av[0])
		var my_top_name := Label.new()
		my_top_name.name = "MyTopName"
		my_top_name.text = Save.player_name
		my_top_name.add_theme_font_size_override("font_size", 20)
		my_top_name.add_theme_color_override("font_color", UiKit.TEXT)
		my_top_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		my_top_name.clip_text = true
		opp_top.add_child(my_top_name)
		_my_top_name_label = my_top_name
		var my_top_lv := Label.new()
		my_top_lv.name = "MyTopLevel"
		my_top_lv.text = "Lv %d" % Save.level()
		my_top_lv.add_theme_font_size_override("font_size", 18)
		my_top_lv.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
		opp_top.add_child(my_top_lv)
		_my_top_level_label = my_top_lv
		# Coins (local balance, reference top bar) — refreshed in _update_hud.
		_opp_coins_label = Label.new()
		_opp_coins_label.text = "◉ %d" % Save.coins
		_opp_coins_label.add_theme_font_size_override("font_size", 18)
		_opp_coins_label.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
		_opp_coins_label.visible = false # Dec 15: names must not clip
		opp_top.add_child(_opp_coins_label)
		# Look pass (v10.1): the colour line used to be its own row
		# under the scores — a 4th row in the fixed 126 px panel.
		# In a staked match the pot pill takes the 3rd row, so the
		# colour row spilled below the panel and the turn pill
		# covered its first letter ("OU ARE ● WHITE"). It rides in
		# the names row now, like 4p already does ("no room for a
		# third row") — same text, same refresh, inside the panel.
		# 14 px here (4p keeps 16): at 16 the row runs ~20 px over
		# and the opponent's name clips ("Medium Bo").
		_my_color_label = Label.new()
		_my_color_label.name = "MyColour"
		_my_color_label.add_theme_font_size_override("font_size", 14)
		_my_color_label.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
		_my_color_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_my_color_label.visible = false # Dec 15: turn banner says the colour
		opp_top.add_child(_my_color_label)
		var hud_spacer := Control.new()
		hud_spacer.custom_minimum_size = Vector2(36, 10)
		hud_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		opp_top.add_child(hud_spacer)
	else:
		# Gold avatar circle (reference top bar) — initial refreshed in
		# _update_hud alongside the name.
		var opp_avatar := PanelContainer.new()
		opp_avatar.add_theme_stylebox_override("panel", UiKit.panel_style(UiKit.GOLD, UiKit.GOLD, 28, 2))
		opp_avatar.custom_minimum_size = Vector2(52, 52)
		_opp_avatar_label = Label.new()
		_opp_avatar_label.text = opponent_name.substr(0, 1).to_upper()
		_opp_avatar_label.add_theme_font_size_override("font_size", 26)
		_opp_avatar_label.add_theme_color_override("font_color", UiKit.DARK_TEXT)
		_opp_avatar_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_opp_avatar_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		opp_avatar.add_child(_opp_avatar_label)
		opp_top.add_child(opp_avatar)
		var opp_name := Label.new()
		opp_name.text = "Opponent"
		opp_name.name = "OppName"
		opp_name.add_theme_font_size_override("font_size", 24)
		opp_name.add_theme_color_override("font_color", UiKit.TEXT)
		opp_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		opp_name.clip_text = true
		opp_top.add_child(opp_name)
		_opp_name_label = opp_name
		var opp_lv := Label.new()
		opp_lv.text = "Lv 1"
		opp_lv.name = "OppLevel"
		opp_lv.add_theme_font_size_override("font_size", 20)
		opp_lv.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
		opp_top.add_child(opp_lv)
		# v10.1: the colour line rides in this row (the 4p panel is
		# already full height — no room for a third row like 2p).
		# Text and colour are refreshed in _update_hud, as before.
		_my_color_label = Label.new()
		_my_color_label.name = "MyColour"
		_my_color_label.add_theme_font_size_override("font_size", 16)
		_my_color_label.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
		_my_color_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		opp_top.add_child(_my_color_label)
		# Look pass (v10.1): NO spacer here. The old EXPAND_FILL
		# spacer split the free width 50/50 with the expanding name,
		# so "Saniya (OPP)" clipped to "Saniya (O" — the name gets
		# all the free space now; the coins/score sit at the right
		# edge anyway because the name expands to fill.
		# Coins (local balance, reference top bar) — refreshed in _update_hud.
		_opp_coins_label = Label.new()
		_opp_coins_label.text = "◉ %d" % Save.coins
		_opp_coins_label.add_theme_font_size_override("font_size", 22)
		_opp_coins_label.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
		opp_top.add_child(_opp_coins_label)
		# v8.5: the first-listed player's team score at the row's end.
		var opp_score_4p := Label.new()
		opp_score_4p.name = "OppScore"
		opp_score_4p.text = "Points: 0"
		opp_score_4p.add_theme_font_size_override("font_size", 18)
		opp_score_4p.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
		opp_top.add_child(opp_score_4p)
	opp_box.add_child(opp_top)
	# v8.5 (2p): numeric score under EACH name — one half per player,
	# split exactly down the middle so each score sits under its own
	# name. The dots ride in the same row. Scores come from the
	# shared rules state (see _update_hud), so both phones show both
	# scores live with no local-only counting.
	if player_count == 2:
		_score_row = HBoxContainer.new()
		_score_row.name = "ScoreRow"
		_score_row.add_theme_constant_override("separation", 12)
		var opp_score_half := HBoxContainer.new()
		opp_score_half.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		opp_score_half.add_theme_constant_override("separation", 8)
		_opp_score_label = Label.new()
		_opp_score_label.name = "OppScore"
		_opp_score_label.text = "Points: 0"
		_opp_score_label.add_theme_font_size_override("font_size", 18)
		_opp_score_label.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
		_opp_score_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_opp_score_label.clip_text = true
		_opp_score_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		opp_score_half.add_child(_opp_score_label)
		_opp_dots = Dots.new()
		_opp_dots.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_opp_dots.color = Color(0.15, 0.15, 0.17)
		_opp_dots.custom_minimum_size = Vector2(92, 20)
		opp_score_half.add_child(_opp_dots)
		_score_row.add_child(opp_score_half)
		var my_score_half := HBoxContainer.new()
		my_score_half.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		my_score_half.add_theme_constant_override("separation", 8)
		_my_score_label = Label.new()
		_my_score_label.name = "MyScore"
		_my_score_label.text = "Points: 0"
		_my_score_label.add_theme_font_size_override("font_size", 18)
		_my_score_label.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
		_my_score_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_my_score_label.clip_text = true
		_my_score_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		my_score_half.add_child(_my_score_label)
		_my_top_dots = Dots.new()
		_my_top_dots.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_my_top_dots.color = Color(0.94, 0.92, 0.86)
		_my_top_dots.custom_minimum_size = Vector2(92, 20)
		my_score_half.add_child(_my_top_dots)
		_score_row.add_child(my_score_half)
		opp_box.add_child(_score_row)
		# Look pass (v10.1): with the colour line in the names row,
		# the panel holds two rows in solo (three staked) — centre
		# them in the fixed 126 px panel instead of pinning them to
		# the top with a dark gap underneath.
		opp_box.alignment = BoxContainer.ALIGNMENT_CENTER
	# 4p doubles: two more rows so all three other players are listed
	# (partner + two opponents, seat order). Names are set in _update_hud.
	if player_count == 4:
		for k in range(1, 3):
			var row := HBoxContainer.new()
			row.name = "OppRow%d" % k
			var nm := Label.new()
			nm.name = "OppName%d" % k
			nm.text = "Player"
			nm.add_theme_font_size_override("font_size", 20)
			nm.add_theme_color_override("font_color", UiKit.TEXT)
			nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			nm.clip_text = true
			row.add_child(nm)
			var lv := Label.new()
			lv.name = "OppLevel%d" % k
			lv.text = "Lv 1"
			lv.add_theme_font_size_override("font_size", 18)
			lv.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
			row.add_child(lv)
			# Look pass (v10.1): no EXPAND_FILL spacer — same clip
			# class as the top row (a long partner/opponent name
			# would lose half the free width to the spacer).
			# v8.5: that player's team score at the row's end (names
			# are set in _update_hud alongside the score).
			var sc := Label.new()
			sc.name = "OppScore%d" % k
			sc.text = "Points: 0"
			sc.add_theme_font_size_override("font_size", 18)
			sc.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
			row.add_child(sc)
			opp_box.add_child(row)
	# Online: show both stakes under the opponent name so the pot is
	# visible for the whole match. Tour shows the same line (the bot
	# mirrors your stake). v9-match: the stake line is a centred GOLD
	# POT PILL (◉ + pot number, gold on dark wood) with the per-stake
	# text on the same line inside it — see _ensure_pot_pill /
	# _refresh_pot_pill (the StakeLine label lives inside the pill
	# at OppBox/PotPill/PotRow/StakeLine with its exact text, so the
	# pairing tests still read it).
	if _is_staked_mode():
		_ensure_pot_pill()
		_refresh_pot_pill()
	# 4p only: the dots ride under the rows. (2p dots live in the
	# ScoreRow halves built above.)
	if player_count == 4:
		_opp_dots = Dots.new()
		_opp_dots.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_opp_dots.color = Color(0.15, 0.15, 0.17)
		_opp_dots.custom_minimum_size = Vector2(200, 24)
		opp_box.add_child(_opp_dots)
	# Turn banner: dark pill with a gold border (reference in-game
	# screen). The pill is the positioned node; the label lives inside
	# it. Height 40 px fits the 40 px gap to the timer bar below.
	# (Panel + banner sit 18 px lower than before — the avatar circle
	# made the opponent panel taller.)
	_turn_pill = PanelContainer.new()
	_turn_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var turn_style := RoyalUi.tex_style(RoyalUi.BANNER_RED_TEX, 150.0, 90.0, 20.0)
	turn_style.content_margin_top = 4
	turn_style.content_margin_bottom = 4
	_turn_pill.add_theme_stylebox_override("panel", turn_style)
	_turn_pill.set_anchors_preset(Control.PRESET_CENTER_TOP)
	# Look pass (v10.1): the 4p band rides 48 px lower than the
	# 2p band. The 4p panel holds 3 name rows + dots + the pot
	# pill, so its content runs to ~y237 — past the old 196 turn
	# line, and the turn pill covered the pot pill's lower half
	# ("◉ 400 · Pot ◉ 400 — your team's half ◉ 200" cut in two).
	# The board top is ~y310, so the band fits at 244–304 with
	# room to spare; 2p is untouched (panel ends ~y126).
	_turn_pill.offset_top = (244 if player_count == 4 else 152) + TOP_HUD_DROP
	_turn_pill.offset_bottom = (284 if player_count == 4 else 192) + TOP_HUD_DROP
	_turn_pill.offset_left = -238
	_turn_pill.offset_right = 238
	root.add_child(_turn_pill)
	_turn_label = Label.new()
	_turn_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_turn_label.add_theme_font_size_override("font_size", 26)
	_turn_label.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	_turn_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_turn_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_turn_pill.add_child(_turn_label)
	# Timer bar.
	_timer_bar = ProgressBar.new()
	_timer_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_timer_bar.min_value = 0
	_timer_bar.max_value = 20
	_timer_bar.show_percentage = false
	_timer_bar.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_timer_bar.offset_top = (284 if player_count == 4 else 192) + TOP_HUD_DROP
	_timer_bar.offset_left = -140
	_timer_bar.offset_right = 140
	_timer_bar.offset_bottom = (298 if player_count == 4 else 206) + TOP_HUD_DROP
	_timer_bar.add_theme_stylebox_override("background", UiKit.panel_style(Color(0, 0, 0, 0.5), Color(0, 0, 0, 0), 6, 0))
	var fill := StyleBoxFlat.new()
	fill.bg_color = UiKit.GOLD
	fill.set_corner_radius_all(6)
	_timer_bar.add_theme_stylebox_override("fill", fill)
	root.add_child(_timer_bar)
	# Aim-assist chip.
	_assist_chip = Label.new()
	_assist_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_assist_chip.add_theme_font_size_override("font_size", 18)
	_assist_chip.add_theme_color_override("font_color", Color(0.4, 0.9, 0.5))
	_assist_chip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_assist_chip.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_assist_chip.offset_top = (304 if player_count == 4 else 196) + TOP_HUD_DROP
	_assist_chip.offset_left = -200
	_assist_chip.offset_right = 200
	root.add_child(_assist_chip)
	# Gold-check round 3 (F1): point legend row in the free band between
	# the timer bar and the board top (y 196-244, 2p only — the 4p HUD is
	# taller and has no free band there). Online only; _update_hud hides
	# it while the aim-assist chip occupies the same band.
	if player_count == 2:
		_point_legend = GoldCheckPointLegend.new()
		_point_legend.set_anchors_preset(Control.PRESET_CENTER_TOP)
		_point_legend.offset_top = 196 + TOP_HUD_DROP
		_point_legend.offset_bottom = 244 + TOP_HUD_DROP
		_point_legend.offset_left = -180
		_point_legend.offset_right = 180
		_point_legend.visible = false
		root.add_child(_point_legend)
	# Gold-check round 3 (F2): full-width "Your Turn" intro banner across
	# the board middle (board centre y 590, height 150).
	_turn_banner = GoldCheckTurnBanner.new()
	_turn_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_turn_banner.offset_top = 515
	_turn_banner.offset_bottom = 665
	_turn_banner.offset_left = -360
	_turn_banner.offset_right = 360
	root.add_child(_turn_banner)
	# Message banner (centre of board): a BLACK rounded bubble with a
	# gold border + the gold crown at the left (reference queen
	# banner). v9-match: blacker + rounder than the old dark-wood
	# pill, so toasts read as bubbles. The pill is the positioned
	# node and the visibility toggle; the label inside only carries
	# the text.
	_msg_pill = PanelContainer.new()
	_msg_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_msg_pill.add_theme_stylebox_override("panel", UiKit.panel_style(Color(0.05, 0.05, 0.05, 0.95), UiKit.GOLD, 24, 2))
	_msg_pill.set_anchors_preset(Control.PRESET_CENTER)
	_msg_pill.offset_top = -300
	_msg_pill.offset_bottom = -240
	_msg_pill.offset_left = -340
	_msg_pill.offset_right = 340
	_msg_pill.visible = false
	root.add_child(_msg_pill)
	var msg_row := HBoxContainer.new()
	msg_row.add_theme_constant_override("separation", 10)
	msg_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_msg_pill.add_child(msg_row)
	var crown := TextureRect.new()
	crown.texture = preload("res://art/icon_crown_gold.png")
	crown.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	crown.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	crown.custom_minimum_size = Vector2(44, 30)
	crown.mouse_filter = Control.MOUSE_FILTER_IGNORE
	msg_row.add_child(crown)
	_msg_label = Label.new()
	_msg_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_msg_label.add_theme_font_size_override("font_size", 28)
	_msg_label.add_theme_color_override("font_color", Color(1, 0.9, 0.5))
	_msg_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	_msg_label.add_theme_constant_override("shadow_offset_x", 2)
	_msg_label.add_theme_constant_override("shadow_offset_y", 2)
	_msg_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_msg_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_msg_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_msg_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	msg_row.add_child(_msg_label)
	# Power meter (horizontal, just above the control row, while aiming).
	_power_bar = ProgressBar.new()
	_power_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_power_bar.min_value = 0
	_power_bar.max_value = 100
	_power_bar.show_percentage = false
	_power_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_power_bar.offset_left = 120
	_power_bar.offset_right = -120
	_power_bar.offset_top = -154
	_power_bar.offset_bottom = -140
	_power_bar.visible = false
	var pfill := StyleBoxFlat.new()
	pfill.bg_color = Color(0.3, 0.9, 0.4)
	pfill.set_corner_radius_all(8)
	_power_bar.add_theme_stylebox_override("fill", pfill)
	_power_bar.add_theme_stylebox_override("background", UiKit.panel_style(Color(0, 0, 0, 0.5), Color(0, 0, 0, 0), 8, 0))
	root.add_child(_power_bar)
	# Striker slider (user 2026-11-30): long wooden track + circular
	# handle directly under the board — the reference look (Carrom
	# Gold's 4P screen), recreated with our own art. Drag the handle
	# or tap the track to slide the striker; board-drag still works.
	# It sits in the free band between the board frame and the power
	# bar, so it never overlaps the board, the power bar, the
	# control row, or the ad bar at the bottom.
	# v10.4 (user 2026-12-07: the slider sits too close to the
	# board on his tall phone — move it much further down): centre
	# the strip in the free band, so on a 1280 screen it stays
	# where it was and on a tall phone it drops into the empty
	# wood below the board.
	var strip_top := StrikerSlider.strip_top_for_viewport(get_viewport_rect().size.y)
	_striker_slider = StrikerSlider.new()
	_striker_slider.name = "StrikerSlider"
	_striker_slider.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_striker_slider.offset_left = 0
	_striker_slider.offset_right = 0
	_striker_slider.offset_top = strip_top
	_striker_slider.offset_bottom = strip_top + (StrikerSlider.STRIP_BOTTOM - StrikerSlider.STRIP_TOP)
	_striker_slider.value_changed.connect(_on_slider_value)
	root.add_child(_striker_slider)
	_refresh_slider_state()
	# v10.1: NO bottom player panel any more — the top bar already
	# shows BOTH players (names, levels, points, dots), so the
	# bottom panel ("BMS (YOU) Lv 1 · Rookie YOU ARE • WHITE" +
	# AIM ON + pause) was a pure duplicate of it (user 2026-12-03,
	# his phone screenshot). What lived in the panel moved:
	#   * the colour line -> the top bar (ColourRow in 2p, the top
	#     row in 4p — see above);
	#   * the dots -> the top bar only (_my_top_dots);
	#   * the name / level / avatar -> the top bar only;
	#   * the live points line + mode hint -> this control row;
	#   * AIM ON + pause -> this control row, right side.
	# The long "Drag the striker to slide…" hint line is dropped —
	# the first-match tutorial teaches the same lesson, and the
	# mode hint below carries the rule reminder for the first 5 s.
	# The strip the panel occupied now holds a small ad bar.
	# Control row (slim, above the ad bar): live points / mode
	# hint on the left, AIM ON + pause on the right. The row is
	# right-aligned when both info labels are hidden (solo after
	# the first 5 s), so the buttons never drift left.
	_control_row = HBoxContainer.new()
	_control_row.name = "ControlRow"
	_control_row.alignment = BoxContainer.ALIGNMENT_END
	_control_row.add_theme_constant_override("separation", 8)
	_control_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_control_row.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_control_row.offset_left = 16
	_control_row.offset_right = -16
	_control_row.offset_top = -132
	_control_row.offset_bottom = -84
	root.add_child(_control_row)
	# v11 match points (§4): live running score beside the board
	# score — online matches only (solo/tour pay no points). Text is
	# set in _update_hud from _my_coins_pocketed + queen state.
	_points_label = UiKit.muted_label("", 18)
	_points_label.name = "PointsLine"
	_points_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_points_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_points_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_control_row.add_child(_points_label)
	# Gold-check round 3 (F2): mode hint shown under the own name for the
	# first 5 s of the match, then swapped for the live points line (their
	# cream tooltip -> own score, hard swap at 17.2 s).
	_mode_hint_label = UiKit.muted_label("Clear your coins — cover the queen to win", 16)
	_mode_hint_label.name = "ModeHint"
	_mode_hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mode_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_mode_hint_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mode_hint_label.visible = false
	_control_row.add_child(_mode_hint_label)
	# Aim-line switch (user 2026-11-30): control row, right side,
	# next to pause. A toggle button — ON shows the guide line the
	# player is entitled to, OFF hides it. It sits below the board,
	# so it never overlaps the board/striker area, the power bar
	# above it, or the pot display at the top.
	_aim_toggle = Button.new()
	_aim_toggle.name = "AimToggle"
	_aim_toggle.toggle_mode = true
	_aim_toggle.button_pressed = Save.aim_line_on
	_aim_toggle.custom_minimum_size = Vector2(104, 44)
	_aim_toggle.add_theme_font_size_override("font_size", 18)
	_aim_toggle.toggled.connect(_on_aim_toggle)
	_control_row.add_child(_aim_toggle)
	_refresh_aim_toggle()
	var pause := UiKit.dark_button("II", 22)
	pause.name = "PauseButton"
	pause.custom_minimum_size = Vector2(48, 44)
	pause.pressed.connect(_on_pause_pressed)
	_control_row.add_child(pause)
	# Small ad bar at the very bottom, where the bottom player
	# panel used to be — v10.1 wires the REAL Google test banner
	# here (Ads.show_match_banner, called from _ready): the native
	# 320x50 view anchors BOTTOM over this slot, below the slider.
	# Until it loads (or on no fill) the labelled "AD" / "Sponsored"
	# placeholder below stays visible, so the layout never has a
	# hole — a labelled placeholder, never a fake ad.
	_ad_bar = PanelContainer.new()
	_ad_bar.name = "AdBar"
	_ad_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ad_bar.add_theme_stylebox_override("panel", UiKit.panel_style(UiKit.PANEL, Color(0.80, 0.86, 0.84, 0.4), 10, 1))
	_ad_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_ad_bar.offset_left = 16
	_ad_bar.offset_right = -16
	_ad_bar.offset_top = -74
	_ad_bar.offset_bottom = -16
	root.add_child(_ad_bar)
	var ad_v := VBoxContainer.new()
	ad_v.add_theme_constant_override("separation", 0)
	ad_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ad_bar.add_child(ad_v)
	_ad_placeholder = ad_v
	var ad_tag := UiKit.muted_label("AD", 14)
	ad_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ad_v.add_child(ad_tag)
	var ad_sub := UiKit.muted_label("Sponsored", 15)
	ad_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ad_v.add_child(ad_sub)
	# v9-match: GLOWING CORNER BUTTONS — floating round gold buttons
	# at the board's bottom corners: chat (bottom-left) and menu
	# (bottom-right). They sit on the board frame's bottom edge
	# (y 900-948): above the control row (top 1148), clear of the
	# striker slider strip (968-1118) and the power bar (top 1126),
	# and clear of the striker baseline (y 799, x 166-554) so they
	# never cover the striker at either end. Each covers only its
	# own 48 px circle — board drags starting anywhere else pass
	# through to _unhandled_input untouched.
	_chat_button = _corner_button("", "ChatButton", true)
	_chat_button.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_chat_button.offset_left = 20
	_chat_button.offset_top = 900
	_chat_button.offset_right = 68
	_chat_button.offset_bottom = 948
	_chat_button.pressed.connect(_on_chat_pressed)
	root.add_child(_chat_button)
	_menu_button = _corner_button("☰", "MenuButton")
	_menu_button.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_menu_button.offset_left = 652
	_menu_button.offset_top = 900
	_menu_button.offset_right = 700
	_menu_button.offset_bottom = 948
	_menu_button.pressed.connect(_on_pause_pressed)
	root.add_child(_menu_button)

## v9-match: one floating round gold corner button (chat / menu).
## Gold fill, dark glyph, soft gold glow shadow — the reference feel.
## The glyph is a CHILD, not the Button's text: a Button's own text +
## stylebox margins inflate its minimum size past 48 px (the symbol
## fallback line height is ~72 px), which pushed the button over the
## slider strip. With empty text and zero content margins the Button
## stays exactly 48x48. The chat glyph is a drawn bubble (see
## ChatBubbleIcon) — the 💬 emoji renders as tofu boxes here.
func _corner_button(text: String, node_name: String, draw_chat: bool = false) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = ""
	b.custom_minimum_size = Vector2(48, 48)
	var normal := UiKit.panel_style(UiKit.GOLD, Color(0.55, 0.38, 0.05), 24, 2)
	normal.shadow_color = Color(0.85, 0.65, 0.15, 0.55)
	normal.shadow_size = 6
	normal.content_margin_left = 0
	normal.content_margin_right = 0
	normal.content_margin_top = 0
	normal.content_margin_bottom = 0
	b.add_theme_stylebox_override("normal", normal)
	var hover := UiKit.panel_style(UiKit.GOLD.lightened(0.12), Color(0.55, 0.38, 0.05), 24, 2)
	hover.shadow_color = Color(0.85, 0.65, 0.15, 0.65)
	hover.shadow_size = 8
	hover.content_margin_left = 0
	hover.content_margin_right = 0
	hover.content_margin_top = 0
	hover.content_margin_bottom = 0
	b.add_theme_stylebox_override("hover", hover)
	var pressed := UiKit.panel_style(UiKit.GOLD.darkened(0.15), Color(0.55, 0.38, 0.05), 24, 2)
	pressed.shadow_color = Color(0.85, 0.65, 0.15, 0.45)
	pressed.shadow_size = 4
	pressed.content_margin_left = 0
	pressed.content_margin_right = 0
	pressed.content_margin_top = 0
	pressed.content_margin_bottom = 0
	b.add_theme_stylebox_override("pressed", pressed)
	if draw_chat:
		var icon := ChatBubbleIcon.new(Color(0.15, 0.12, 0.08), Color(1.0, 0.85, 0.30))
		icon.set_anchors_preset(Control.PRESET_CENTER)
		icon.custom_minimum_size = Vector2(30, 30)
		icon.offset_left = -15
		icon.offset_top = -15
		icon.offset_right = 15
		icon.offset_bottom = 15
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(icon)
	else:
		var glyph := Label.new()
		glyph.text = text
		glyph.add_theme_font_size_override("font_size", 24)
		glyph.add_theme_color_override("font_color", UiKit.DARK_TEXT)
		glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		glyph.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
		glyph.set_anchors_preset(Control.PRESET_FULL_RECT)
		b.add_child(glyph)
	return b

## Aim-line switch handler (user 2026-11-30): visibility ONLY.
## It flips the saved choice and the board's effective guide mode,
## and never touches aim_guide or Aim-Assist — the paid extended
## guide stays gated by Save.aim_assist_active(), so the switch can
## hide the extended line but never grant it for free.
func _on_aim_toggle(pressed: bool) -> void:
	Save.aim_line_on = pressed
	Save.save()
	if board_view != null:
		board_view.aim_mode = Save.aim_guide_effective()
	_refresh_aim_toggle()

## Aim-line switch look: ON = gold pill reading "AIM ON", OFF = dark
## grey pill reading "AIM OFF". Rebuilt from Save.aim_line_on so the
## button always matches the saved state (including at build time).
func _refresh_aim_toggle() -> void:
	if _aim_toggle == null:
		return
	_aim_toggle.text = "AIM ON" if Save.aim_line_on else "AIM OFF"
	var sb := RoyalUi.card_style(RoyalUi.GREEN if Save.aim_line_on else RoyalUi.DEEP_RED, 22, 3)
	_aim_toggle.add_theme_stylebox_override("normal", sb)
	_aim_toggle.add_theme_stylebox_override("hover", sb)
	_aim_toggle.add_theme_stylebox_override("pressed", sb)
	_aim_toggle.add_theme_color_override("font_color", RoyalUi.DARK_TEXT if Save.aim_line_on else RoyalUi.GOLD_LIGHT)
	_aim_toggle.add_theme_color_override("font_pressed_color", RoyalUi.DARK_TEXT if Save.aim_line_on else RoyalUi.GOLD_LIGHT)

func _on_pause_pressed() -> void:
	if phase == "over":
		return
	if get_tree().paused:
		return
	# F5: actually pause — freezing the tree stops _process (turn timer
	# + AI) and _physics_process while the menu is open. The popup runs
	# with PROCESS_MODE_ALWAYS so its buttons still work; every exit
	# from it unpauses first.
	get_tree().paused = true
	var pop: Dictionary = UiKit.popup_window("PAUSED", Vector2(480, 380))
	pop["dim"].process_mode = Node.PROCESS_MODE_ALWAYS
	_hud.add_child(pop["dim"])
	var box: VBoxContainer = pop["box"]
	var resume := UiKit.gold_button("RESUME", 28)
	var sound := UiKit.dark_button("SOUND: ON" if Save.sound_on else "SOUND: OFF", 24)
	var forfeit := UiKit.dark_button("FORFEIT MATCH", 24)
	# Dec 7 (boss): thin long buttons -> the Disc Pool size, 420x96 centred.
	resume.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	resume.custom_minimum_size = Vector2(420, 96)
	sound.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	sound.custom_minimum_size = Vector2(420, 96)
	forfeit.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	forfeit.custom_minimum_size = Vector2(420, 96)
	box.add_child(resume)
	box.add_child(sound)
	box.add_child(forfeit)
	var close_pause := func() -> void:
		get_tree().paused = false
		pop["dim"].queue_free()
	resume.pressed.connect(close_pause)
	sound.pressed.connect(func() -> void:
		Save.sound_on = not Save.sound_on
		Sfx.set_enabled(Save.sound_on)
		Ads.apply_ad_audio_settings() # v10 ads: ad audio follows the game mute.
		Save.save()
		sound.text = "SOUND: ON" if Save.sound_on else "SOUND: OFF")
	forfeit.pressed.connect(func() -> void:
		close_pause.call()
		if mode == "online" and net:
			net.send_forfeit()
		rules_state["over"] = true
		rules_state["winner"] = (local_seat + 1) % player_count
		_show_result())
	pop["close"].pressed.connect(close_pause)

func _show_message(text: String, seconds: float) -> void:
	# Look pass (v10.1): the board toast sits exactly where the
	# quick-chat panel opens (top-centre of the board, y 340-400 vs
	# the panel's y 380-900) — a toast showing while the panel is
	# open reads as one black bar glued across the panel's top.
	# Never show a toast over the open panel: queued toasts wait in
	# the drain below, direct ones are skipped (they are 2.5 s
	# transient hints, and the panel closes long before the next
	# one matters).
	if _quick_chat_is_open():
		return
	_msg_label.text = text
	_msg_pill.visible = true
	_msg_timer = seconds

## v9-match: sequenced toasts — queue a toast to show once the pill
## frees up (match-start sequence, queen cover reminder) instead of
## stomping the toast already showing. _shoot clears the queue.
func _queue_toast(text: String, seconds: float) -> void:
	_toast_queue.append({"text": text, "seconds": seconds})

## v9-match: match-start tooltip sequence — the breaker announce
## shows first (2.5 s, from _show_breaker_message), then these drain
## in order: "You go first, it's your turn" (only when I break),
## "Pot all your pucks to win the match", "Clock is ticking".
func _queue_start_toasts() -> void:
	if _start_toasts_queued:
		return
	_start_toasts_queued = true
	if int(rules_state.get("breaker", -1)) == local_seat:
		_queue_toast("You go first, it's your turn", 2.5)
	_queue_toast("Pot all your pucks to win the match", 2.5)
	_queue_toast("Clock is ticking", 2.5)

## v9-match: stamp the last relay activity. Connected to every
## inbound relay signal in _connect_net_signals; also clears a
## showing slow-connection toast the moment traffic resumes.
func _note_relay_activity() -> void:
	_last_relay_rx_msec = Time.get_ticks_msec()
	if _slow_toast_shown:
		_slow_toast_shown = false
		if _msg_label != null and _msg_label.text == SLOW_CONNECTION_TEXT:
			_msg_timer = 0.0
			if _msg_pill != null:
				_msg_pill.visible = false

## v9-match: slow-connection toast — during a LIVE online match only
## (never bot matches), if the relay stalls (no relay message for
## >3 s), show "Slow Connection, please wait."; clear it when relay
## traffic resumes (see _note_relay_activity). A stalled pill is
## re-shown while the stall lasts, so the toast stays up until the
## relay recovers; any other toast gets its turn first.
func _tick_slow_connection() -> void:
	if mode != "online" or net == null or result_shown or phase == "over":
		_slow_toast_shown = false
		return
	if _last_relay_rx_msec <= 0:
		# Never stamped (or a bogus stamp from before the clock had
		# run long enough): start the window now, never toast on a
		# stamp that predates the engine clock.
		_last_relay_rx_msec = Time.get_ticks_msec()
		return
	var gap_s := float(Time.get_ticks_msec() - _last_relay_rx_msec) / 1000.0
	if gap_s > SLOW_CONNECTION_STALL_S:
		# Re-show while the stall lasts (a local toast may have
		# borrowed the pill meanwhile — the slow toast returns
		# once the pill frees up).
		if _msg_timer <= 0.0:
			_show_message(SLOW_CONNECTION_TEXT, 5.0)
			_slow_toast_shown = true
	elif _slow_toast_shown:
		_slow_toast_shown = false
		if _msg_label != null and _msg_label.text == SLOW_CONNECTION_TEXT:
			_msg_timer = 0.0
			if _msg_pill != null:
				_msg_pill.visible = false

## v9-match: chat corner button — toggle the quick-chat panel.
## Look pass (v10.1): opening the panel hides the board toast at
## once (it overlaps the panel's top edge) — the toast timer keeps
## running, so the toast simply expires while hidden, and queued
## toasts wait until the panel closes (see _show_message).
func _on_chat_pressed() -> void:
	if phase == "over":
		return
	_ensure_quick_chat()
	_quick_chat.toggle()
	if _quick_chat.is_open and _msg_pill != null:
		_msg_pill.visible = false

## True while the quick-chat panel is open on the board.
func _quick_chat_is_open() -> bool:
	return _quick_chat != null and _quick_chat.is_open

func _ensure_quick_chat() -> void:
	if _quick_chat != null:
		return
	_quick_chat = QuickChat.new()
	_quick_chat.name = "QuickChat"
	_quick_chat.position = Vector2(QuickChat.CLOSED_X, QuickChat.PANEL_TOP)
	_quick_chat.size = Vector2(QuickChat.PANEL_W, QuickChat.PANEL_HEIGHT)
	_quick_chat.visible = false
	_quick_chat.line_chosen.connect(_on_quick_chat_line)
	_hud_root.add_child(_quick_chat)

## v10-social: a quick-chat line arrived from the opponent — render
## it as a speech bubble near the far baseline. Display-only: this
## touches no game state, no turn, no timer, no authority. Anything
## that is not an allowed line/symbol never reaches here (Net drops
## it), but the check is repeated — defence in depth.
func _on_remote_chat(data: Dictionary) -> void:
	if phase == "over" or _hud_root == null:
		return
	var text := String(data.get("text", ""))
	if not QuickChat.is_allowed_chat(text):
		return
	# A chat line is relay traffic too: stamp the slow-connection
	# clock directly (the signal cannot join the _note_relay_activity
	# loop — that callable takes no arguments and a data-carrying
	# signal errors on emit).
	_note_relay_activity()
	QuickChat.show_bubble(_hud_root, text, "opponent")

## v9-match: a quick-chat line was tapped — show it as a speech
## bubble on the board near the sender.
## v10-social: in an online match the line is ALSO sent to the
## opponent over the relay (at most one per 2 s). The local bubble
## always shows; only the SEND is rate-limited, so a fast double-tap
## never looks like a dead tap. Solo / tour / bot matches have no
## peer, so nothing is sent there.
func _on_quick_chat_line(text: String) -> void:
	if _hud_root != null:
		QuickChat.show_bubble(_hud_root, text, "local")
	if net == null or mode != "online":
		return
	var now_msec := Time.get_ticks_msec()
	if not QuickChat.chat_send_allowed(_last_chat_sent_msec, now_msec):
		return
	_last_chat_sent_msec = now_msec
	net.send_chat(text)

## v10-social: the opponent's account id for the add-friend badge —
## a 2-player online match only (Net knows the other seat there).
## "" everywhere else: bot / tour / 4-player / LAN / no net.
func _opponent_account_id() -> String:
	if net == null or mode != "online" or player_count != 2:
		return ""
	return net.opponent_account_id()

## v10-social: label the Winner-screen add-friend button from the
## real friendship state — already friends, request already sent,
## or free to send.
func _refresh_add_friend_button() -> void:
	if _add_friend_button == null:
		return
	var opp_id := _opponent_account_id()
	if opp_id == "":
		_add_friend_button.disabled = true
		_add_friend_button.text = "+ ADD FRIEND"
		return
	if Friends.is_friend(opp_id):
		_add_friend_button.disabled = true
		_add_friend_button.text = "FRIENDS ✓"
		return
	if Friends.friend_request_pending_with(opp_id):
		_add_friend_button.disabled = true
		_add_friend_button.text = "REQUEST SENT ✓"
		return
	_add_friend_button.disabled = false
	_add_friend_button.text = "+ ADD FRIEND"

## v10-social: the Winner-screen add-friend badge was tapped — send
## a real friend request to the opponent. A failure (including the
## friends server side not being applied yet) re-enables the button
## and says why in the message pill — never a fake success.
func _on_add_friend_pressed() -> void:
	var opp_id := _opponent_account_id()
	if opp_id == "" or _add_friend_button == null:
		return
	_add_friend_button.disabled = true
	_add_friend_button.text = "SENDING…"
	var res := await Friends.send_friend_request(opp_id, opponent_name)
	if _add_friend_button == null:
		return
	if bool(res.get("ok", false)):
		_add_friend_button.text = "REQUEST SENT ✓"
	else:
		_add_friend_button.disabled = false
		_add_friend_button.text = "+ ADD FRIEND"
		_show_message(String(res.get("error", "Could not send the friend request.")), 3.0)

## v9-match: FIRST-MATCH TUTORIAL (bot/first match only — never
## online). The board is empty, the slider is taught first, then
## aiming. Shown once until dismissed (Save.tutorial_seen) — SKIP /
## "Got it" dismisses it for good. Our words, our art.
func _maybe_start_tutorial() -> void:
	if _tutorial_active or Save.tutorial_seen:
		return
	if Save.matches_played > 0:
		return
	if mode != "solo" and mode != "tour":
		return
	if int(rules_state.get("breaker", -1)) != local_seat:
		return
	if phase == "over" or result_shown:
		return
	_build_tutorial()
	_tutorial_active = true
	_tutorial_time = 0.0
	# The panel may have been hidden by a silent cancel (online
	# match) — show it again for this bot match.
	if _tutorial_panel != null:
		_tutorial_panel.visible = true
	if _tutorial_finger != null:
		_tutorial_finger.visible = true
	_set_tutorial_step(1)

func _build_tutorial() -> void:
	if _tutorial_panel != null or _hud_root == null:
		return
	_tutorial_panel = PanelContainer.new()
	_tutorial_panel.name = "TutorialPanel"
	_tutorial_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tutorial_panel.add_theme_stylebox_override("panel", UiKit.panel_style(Color(0.05, 0.05, 0.05, 0.95), UiKit.GOLD, 20, 2))
	_tutorial_panel.set_anchors_preset(Control.PRESET_CENTER)
	_tutorial_panel.offset_left = -280
	_tutorial_panel.offset_right = 280
	_tutorial_panel.offset_top = -110
	_tutorial_panel.offset_bottom = 110
	_hud_root.add_child(_tutorial_panel)
	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_theme_constant_override("separation", 12)
	_tutorial_panel.add_child(vb)
	_tutorial_text = Label.new()
	_tutorial_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tutorial_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_tutorial_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tutorial_text.add_theme_font_size_override("font_size", 24)
	_tutorial_text.add_theme_color_override("font_color", Color(1.0, 0.95, 0.80))
	_tutorial_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(_tutorial_text)
	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 16)
	vb.add_child(btn_row)
	_tutorial_skip_btn = UiKit.dark_button("SKIP", 20)
	_tutorial_skip_btn.custom_minimum_size = Vector2(120, 48)
	_tutorial_skip_btn.pressed.connect(_dismiss_tutorial)
	btn_row.add_child(_tutorial_skip_btn)
	_tutorial_next_btn = UiKit.gold_button("NEXT →", 20)
	_tutorial_next_btn.custom_minimum_size = Vector2(160, 48)
	_tutorial_next_btn.pressed.connect(_on_tutorial_next)
	btn_row.add_child(_tutorial_next_btn)
	# "Drag to position" under the board (free band 932-968, between
	# the board frame bottom and the slider strip).
	_tutorial_sub = Label.new()
	_tutorial_sub.name = "TutorialSub"
	_tutorial_sub.text = "Drag to position"
	_tutorial_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tutorial_sub.add_theme_font_size_override("font_size", 20)
	_tutorial_sub.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	_tutorial_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tutorial_sub.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_tutorial_sub.offset_top = 932
	_tutorial_sub.offset_bottom = 962
	_tutorial_sub.offset_left = -200
	_tutorial_sub.offset_right = 200
	_hud_root.add_child(_tutorial_sub)
	_tutorial_finger = Label.new()
	_tutorial_finger.name = "TutorialFinger"
	# "☝" (U+261D) is in the default font — the 👆 emoji is tofu here.
	_tutorial_finger.text = "☝"
	_tutorial_finger.add_theme_font_size_override("font_size", 44)
	_tutorial_finger.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(_tutorial_finger)

func _set_tutorial_step(step: int) -> void:
	_tutorial_step = step
	if _tutorial_text == null:
		return
	if step == 1:
		# Step 1 — slider positioning, empty board.
		if board_view != null:
			board_view.hide_coins = true
		_tutorial_text.text = "Drag the slider to select where you want to place the striker"
		if _tutorial_sub != null:
			_tutorial_sub.visible = true
		if _tutorial_next_btn != null:
			_tutorial_next_btn.text = "NEXT →"
	else:
		# Step 2 — aiming, coins back on the board.
		if board_view != null:
			board_view.hide_coins = false
		_tutorial_text.text = "Now hold the striker, pull back to aim, then release to shoot"
		if _tutorial_sub != null:
			_tutorial_sub.visible = false
		if _tutorial_next_btn != null:
			_tutorial_next_btn.text = "GOT IT ✓"

func _on_tutorial_next() -> void:
	if not _tutorial_active:
		return
	if _tutorial_step == 1:
		_set_tutorial_step(2)
	else:
		_dismiss_tutorial()

## Dismiss for good — never shows again (Save.tutorial_seen).
func _dismiss_tutorial() -> void:
	_hide_tutorial()
	Save.tutorial_seen = true
	Save.save()

## Hide the overlay without marking it seen (the match turned out
## to be online — the tutorial may still show on a later first bot
## match).
func _cancel_tutorial_silent() -> void:
	_hide_tutorial()

func _hide_tutorial() -> void:
	_tutorial_active = false
	_tutorial_step = 0
	if board_view != null:
		board_view.hide_coins = false
	if _tutorial_panel != null:
		_tutorial_panel.visible = false
	if _tutorial_sub != null:
		_tutorial_sub.visible = false
	if _tutorial_finger != null:
		_tutorial_finger.visible = false

## Finger-drag demo: step 1 slides along the slider track, step 2
## bobs above the striker (pull-back demo). Runs on the render clock.
func _tick_tutorial(delta: float) -> void:
	if not _tutorial_active or _tutorial_finger == null:
		return
	_tutorial_time += delta
	if _tutorial_step == 1:
		# Finger rides the slider track (v10.1: track centre moved
		# to StrikerSlider.TRACK_Y — the finger sits just above it).
		# v10.4: the strip moves down on tall phones, so the finger
		# follows the slider's ACTUAL track, not the design Y.
		var track_y := _striker_slider.offset_top + StrikerSlider.TRACK_Y_LOCAL if _striker_slider != null else StrikerSlider.TRACK_Y
		_tutorial_finger.position = Vector2(360.0 + 190.0 * sin(_tutorial_time * 1.6) - 22.0, track_y - 54.0)
		_tutorial_finger.visible = true
	elif _tutorial_step == 2 and _striker != null:
		var sp: Vector2 = _striker["pos"]
		_tutorial_finger.position = Vector2(sp.x - 22.0, sp.y - 96.0 - 16.0 * sin(_tutorial_time * 2.2))
		_tutorial_finger.visible = true

## F2 layer 2: create the missing OppRow1/OppRow2 rows when a 4p match
## was configured after _ready() built a 2-player HUD — the same rows
## _build_hud creates for 4p, in the same order (OppTop, rows, then
## the stake line / dots), with the taller 4p panel geometry.
func _ensure_opp_rows() -> void:
	var opp_box: VBoxContainer = _opp_panel.get_node("OppBox")
	# v8.5: a HUD built as 2p that is re-derived to 4p (setup_4p
	# after add_child — the F2 layer-2 safety path; production always
	# sets up 4p before add_child) must lose the 2p split top row
	# and score row, or the 4p panel would show the owner's block
	# and 2p-semantics scores. Rebuild OppTop as the legacy 4p
	# single-group row and the dots as the trailing row, so the
	# converted HUD matches a natively built 4p HUD. free() (not
	# queue_free) so the 4p branch below reads the NEW nodes in this
	# same _update_hud call.
	if _score_row != null:
		_score_row.free()
		_score_row = null
		_opp_score_label = null
		_my_score_label = null
		_my_top_dots = null
		_my_top_name_label = null
		_my_top_level_label = null
		var opp_top: HBoxContainer = _opp_panel.get_node("OppBox/OppTop")
		for child in opp_top.get_children():
			child.free()
		var opp_avatar := PanelContainer.new()
		opp_avatar.add_theme_stylebox_override("panel", UiKit.panel_style(UiKit.GOLD, UiKit.GOLD, 28, 2))
		opp_avatar.custom_minimum_size = Vector2(52, 52)
		_opp_avatar_label = Label.new()
		_opp_avatar_label.text = opponent_name.substr(0, 1).to_upper()
		_opp_avatar_label.add_theme_font_size_override("font_size", 26)
		_opp_avatar_label.add_theme_color_override("font_color", UiKit.DARK_TEXT)
		_opp_avatar_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_opp_avatar_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		opp_avatar.add_child(_opp_avatar_label)
		opp_top.add_child(opp_avatar)
		var opp_name := Label.new()
		opp_name.text = "Opponent"
		opp_name.name = "OppName"
		opp_name.add_theme_font_size_override("font_size", 24)
		opp_name.add_theme_color_override("font_color", UiKit.TEXT)
		opp_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		opp_name.clip_text = true
		opp_top.add_child(opp_name)
		_opp_name_label = opp_name
		var opp_lv := Label.new()
		opp_lv.text = "Lv 1"
		opp_lv.name = "OppLevel"
		opp_lv.add_theme_font_size_override("font_size", 20)
		opp_lv.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
		opp_top.add_child(opp_lv)
		# Look pass (v10.1): no EXPAND_FILL spacer — see _build_hud's
		# 4p row (it starved "Saniya (OPP)" to "Saniya (O").
		_opp_coins_label = Label.new()
		_opp_coins_label.text = "◉ %d" % Save.coins
		_opp_coins_label.add_theme_font_size_override("font_size", 22)
		_opp_coins_label.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
		opp_top.add_child(_opp_coins_label)
		var opp_score_4p := Label.new()
		opp_score_4p.name = "OppScore"
		opp_score_4p.text = "Points: 0"
		opp_score_4p.add_theme_font_size_override("font_size", 18)
		opp_score_4p.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
		opp_top.add_child(opp_score_4p)
		_opp_dots = Dots.new()
		_opp_dots.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_opp_dots.color = Color(0.15, 0.15, 0.17)
		_opp_dots.custom_minimum_size = Vector2(200, 24)
		opp_box.add_child(_opp_dots)
	for k in range(1, 3):
		if opp_box.get_node_or_null("OppRow%d" % k) != null:
			continue
		var row := HBoxContainer.new()
		row.name = "OppRow%d" % k
		var nm := Label.new()
		nm.name = "OppName%d" % k
		nm.text = "Player"
		nm.add_theme_font_size_override("font_size", 20)
		nm.add_theme_color_override("font_color", UiKit.TEXT)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm.clip_text = true
		row.add_child(nm)
		var lv := Label.new()
		lv.name = "OppLevel%d" % k
		lv.text = "Lv 1"
		lv.add_theme_font_size_override("font_size", 18)
		lv.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
		row.add_child(lv)
		# Look pass (v10.1): no EXPAND_FILL spacer — see _build_hud's
		# 4p rows (same clip class as the top row).
		# v8.5: same team-score label as _build_hud's 4p rows.
		var sc := Label.new()
		sc.name = "OppScore%d" % k
		sc.text = "Points: 0"
		sc.add_theme_font_size_override("font_size", 18)
		sc.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
		row.add_child(sc)
		opp_box.add_child(row)
		opp_box.move_child(row, k)
	_opp_panel.offset_bottom = 186 + TOP_HUD_DROP
	# Look pass (v10.1): the 4p band rides 48 px lower — the panel
	# content runs to ~y237 (3 rows + dots + pot pill), so the old
	# 196 turn line covered the pot pill. Same numbers as _build_hud.
	_turn_pill.offset_top = 244 + TOP_HUD_DROP
	_turn_pill.offset_bottom = 284 + TOP_HUD_DROP
	_timer_bar.offset_top = 284 + TOP_HUD_DROP
	_timer_bar.offset_bottom = 298 + TOP_HUD_DROP
	_assist_chip.offset_top = 304 + TOP_HUD_DROP

## v9-match: the gold POT PILL — a centred gold pill under the
## opponent panel with the coin-pile glyph + pot number ("◉ 200",
## gold on dark wood) and the per-stake text on the SAME line inside
## the pill ("◉ 200 • Your stake ◉ 100 • Opponent stake ◉ 100 •
## Pot ◉ 200"). ONE line, not two: the two-line version overflowed
## the fixed 126 px top panel and the turn pill covered the pot
## (seen on the first Xvfb renders), and the band below the panel is
## already packed (turn pill / timer / point legend down to the board
## top at y 250). The pill is ~30 px tall, so names + scores + pill
## fit inside the panel with room to spare. The pot number repeats
## at the end of the stake line — that is the price of keeping the
## exact v8.4 stake text the VS pairing + stake picker tests read;
## the headline "◉ 200" is what the eye scans. The pill never
## overflows the viewport: it shrink-centres inside the full-width
## OppBox. The StakeLine label now lives INSIDE the pill
## (OppBox/PotPill/PotRow/StakeLine) with its exact v8.4 text.
func _ensure_pot_pill() -> void:
	if _opp_panel == null:
		return
	var opp_box: VBoxContainer = _opp_panel.get_node("OppBox")
	var pill: PanelContainer = opp_box.get_node_or_null("PotPill")
	if pill == null:
		pill = PanelContainer.new()
		pill.name = "PotPill"
		pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		var style := UiKit.panel_style(Color(0.12, 0.08, 0.03, 0.95), UiKit.GOLD, 18, 2)
		style.content_margin_left = 16
		style.content_margin_right = 16
		style.content_margin_top = 2
		style.content_margin_bottom = 2
		pill.add_theme_stylebox_override("panel", style)
		var row := HBoxContainer.new()
		row.name = "PotRow"
		row.add_theme_constant_override("separation", 10)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pill.add_child(row)
		_pot_value_label = Label.new()
		_pot_value_label.name = "PotValue"
		_pot_value_label.text = "◉ 0"
		_pot_value_label.add_theme_font_size_override("font_size", 20)
		_pot_value_label.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
		_pot_value_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(_pot_value_label)
		var sep := Label.new()
		sep.text = "•"
		sep.add_theme_font_size_override("font_size", 16)
		sep.add_theme_color_override("font_color", Color(0.65, 0.50, 0.20))
		sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(sep)
		var stake_l := Label.new()
		stake_l.name = "StakeLine"
		stake_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stake_l.add_theme_font_size_override("font_size", 15)
		stake_l.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
		stake_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		# NO autowrap here: an autowrapped Label reports a ~0 minimum
		# width, so the HBox starved it to one character per line and
		# the pill grew into a full-height vertical strip (seen on
		# the Xvfb renders). The line is short enough to fit on one
		# line at 720 px without wrapping.
		row.add_child(stake_l)
		_stake_line_label = stake_l
		opp_box.add_child(pill)
	# Order under the names/scores: pill after the scores, above the
	# dots (2p: dots live inside the ScoreRow; 4p: the trailing dots row).
	if _score_row != null:
		opp_box.move_child(pill, _score_row.get_index() + 1)
	elif _opp_dots != null:
		opp_box.move_child(pill, _opp_dots.get_index())

## v9-match: refresh the pot pill + per-stake line from the stakes.
## A 0-stake (friendly) match shows NEITHER — the v10 clean-UI rule
## is never a bare "◉ 0" anywhere. The StakeLine lives inside the
## pill, so hiding the pill hides it (no queue_free — it is rebuilt
## only if the pill itself is ever rebuilt).
func _refresh_pot_pill() -> void:
	if _opp_panel == null:
		return
	var opp_box: VBoxContainer = _opp_panel.get_node("OppBox")
	var pill: PanelContainer = opp_box.get_node_or_null("PotPill")
	var pot_total := Stakes.pot_4p(stakes4) if player_count == 4 else your_stake + opp_stake
	if pot_total <= 0:
		if pill != null:
			pill.visible = false
		return
	_ensure_pot_pill()
	pill = opp_box.get_node_or_null("PotPill")
	if pill != null:
		pill.visible = true
	# The pooled pot from VS pairing IS the pot total when present.
	var pot_shown := pot_from_pairing if pot_from_pairing > 0 else pot_total
	if _pot_value_label != null:
		_pot_value_label.text = "◉ %d" % pot_shown
	var stake_l: Label = _stake_line_label
	if stake_l != null:
		if player_count == 4:
			stake_l.text = "Pot ◉ %d — your team's half ◉ %d" % [Stakes.pot_4p(stakes4), Stakes.payout_4p(stakes4, local_seat, "win")]
		else:
			stake_l.text = "Your stake ◉ %d  •  Opponent stake ◉ %d" % [your_stake, opp_stake]
		# VS pairing pot pill: the pooled pot is APPENDED to the
		# per-player stakes line (v8.4 — the old code REPLACED the
		# line with just "Pot ◉ 200", hiding who put in what for
		# the whole match).
		if pot_from_pairing > 0:
			stake_l.text = "Your stake ◉ %d  •  Opponent stake ◉ %d  •  Pot ◉ %d" % [your_stake, opp_stake, pot_from_pairing]

func _update_hud() -> void:
	# F2 layer 1: setup()/setup_4p() may run before add_child now, so
	# this is called before _ready() built the HUD — return early;
	# _ready() calls _update_hud() again once the panels exist.
	# (rules_state is also still empty at that point.)
	if _hud == null or _opp_panel == null:
		return
	var my_team := CarromRules.team_of(rules_state, local_seat)
	var my_color := CarromRules.own_color(rules_state, local_seat)
	var opp_color := CarromRules.opp_color(rules_state, local_seat)
	# F10: the stake line is built/updated here, not only in _build_hud —
	# _ready() runs before setup(), when mode is still "solo", so the
	# _build_hud stake line never existed for staked matches. setup()
	# and setup_4p() both call _update_hud(), so the line appears once
	# the mode and stakes are known, and its text stays current.
	# v9-match: the pot pill lives here too (see _refresh_pot_pill).
	if _is_staked_mode():
		_refresh_pot_pill()
	if player_count == 4:
		# Top panel lists the three other players in seat order, with
		# a team tag (PARTNER = my team, OPP = the other team).
		# F2 layer 2: the rows may not exist if _ready() built a
		# 2-player HUD (setup ran after add_child) — create them.
		_ensure_opp_rows()
		var others: Array = []
		for s in range(4):
			if s != local_seat:
				others.append(s)
		for k in range(3):
			var seat: int = others[k]
			var p: Dictionary = players4[seat]
			var tag := "PARTNER" if CarromRules.team_of(rules_state, seat) == my_team else "OPP"
			var nm: Label
			var lv: Label
			if k == 0:
				nm = _opp_panel.get_node("OppBox/OppTop/OppName")
				lv = _opp_panel.get_node("OppBox/OppTop/OppLevel")
			else:
				nm = _opp_panel.get_node("OppBox/OppRow%d/OppName%d" % [k, k])
				lv = _opp_panel.get_node("OppBox/OppRow%d/OppLevel%d" % [k, k])
			nm.text = "%s (%s)" % [String(p.get("name", "Player")), tag]
			lv.text = "Lv %d" % int(p.get("level", 1))
			# v8.5: that player's TEAM score beside the name (doubles
			# show the team score for both teammates, like the dots).
			var sc: Label
			if k == 0:
				sc = _opp_panel.get_node_or_null("OppBox/OppTop/OppScore")
			else:
				sc = _opp_panel.get_node_or_null("OppBox/OppRow%d/OppScore%d" % [k, k])
			if sc != null:
				sc.text = "Points: %d" % MatchPoints.points_for_seat(rules_state, seat)
		# Avatar shows the first listed player (the OppTop row).
		if _opp_avatar_label != null and others.size() > 0:
			var top_p: Dictionary = players4[others[0]]
			_opp_avatar_label.text = String(top_p.get("name", "Player")).substr(0, 1).to_upper()
	else:
		var opp_panel_name: Label = _opp_panel.get_node("OppBox/OppTop/OppName")
		opp_panel_name.text = opponent_name
		var opp_lv: Label = _opp_panel.get_node("OppBox/OppTop/OppLevel")
		opp_lv.text = "Lv %d" % opponent_level
		if _opp_avatar_label != null:
			_opp_avatar_label.text = opponent_name.substr(0, 1).to_upper()
		# v8.5: the owner's block on the RIGHT of the top bar.
		if _my_top_name_label != null:
			_my_top_name_label.text = Save.player_name
		if _my_top_level_label != null:
			_my_top_level_label.text = "Lv %d" % Save.level()
		# v8.5: numeric scores under each name, from the SHARED
		# rules state (synced by state snapshots + replayed shots)
		# — NOT from local-only counts — so both phones show both
		# scores live as pieces are pocketed.
		if _opp_score_label != null:
			_opp_score_label.text = "● %d/9  Points: %d" % [int(rules_state["pocketed"][1 - local_seat]), MatchPoints.points_for_seat(rules_state, 1 - local_seat)]
		if _my_score_label != null:
			_my_score_label.text = "● %d/9  Points: %d" % [int(rules_state["pocketed"][local_seat]), MatchPoints.points_for_seat(rules_state, local_seat)]
	# Coins in the top panel (local balance, reference top bar).
	if _opp_coins_label != null:
		_opp_coins_label.text = "◉ %d" % Save.coins
	# v8.4: persistent colour indicator in the top bar — "YOU ARE ●
	# WHITE" / "YOU ARE ● BLACK", refreshed with the dots.
	if _my_color_label != null:
		_my_color_label.text = "YOU ARE ● %s" % my_color.to_upper()
		_my_color_label.add_theme_color_override("font_color",
			Color(0.94, 0.92, 0.86) if my_color == "white" else Color(0.62, 0.62, 0.66))
	# Dots show pocketed coins of each TEAM's colour.
	_opp_dots.filled = int(rules_state["pocketed"][1 - my_team])
	_opp_dots.color = Color(0.15, 0.15, 0.17) if opp_color == "black" else Color(0.94, 0.92, 0.86)
	_opp_dots.queue_redraw()
	# v8.5: the owner's dots in the top-right block (v10.1: the only
	# dots left — the bottom panel's duplicate copy is gone).
	if _my_top_dots != null:
		_my_top_dots.filled = int(rules_state["pocketed"][my_team])
		_my_top_dots.color = Color(0.15, 0.15, 0.17) if my_color == "black" else Color(0.94, 0.92, 0.86)
		_my_top_dots.queue_redraw()
	# v11 match points (§4): live running score in the control row — online
	# only. The dots above already show the TEAM count; the points
	# line is MY OWN coins (10 each) + covered-queen bonus (25).
	if _points_label != null:
		if mode == "online":
			_points_label.text = MatchPoints.live_line(_my_coins_pocketed, local_covered_queen, _my_queen_pending)
			_points_label.visible = _hint_timer <= 0.0
		else:
			_points_label.visible = false
	_update_hint_swap()
	var turn_seat: int = rules_state["turn"]
	if player_count == 4:
		var turn_name := String(players4[turn_seat].get("name", "Player")) if turn_seat < players4.size() else "Player"
		if turn_seat == local_seat:
			_turn_label.text = "YOUR TURN — %s" % my_color.to_upper()
		else:
			_turn_label.text = "%s'S TURN — %s" % [turn_name.to_upper(), CarromRules.own_color(rules_state, turn_seat).to_upper()]
	else:
		_turn_label.text = "YOUR TURN — %s" % my_color.to_upper() if turn_seat == local_seat else "OPPONENT'S TURN — %s" % opp_color.to_upper()
	_turn_label.add_theme_color_override("font_color", UiKit.GOLD_LIGHT if turn_seat == local_seat else UiKit.MUTED)
	# Glowing orange halo around the striker on your turn (classic carrom look).
	if board_view != null:
		board_view.your_turn = int(rules_state["turn"]) == local_seat
	# Striker slider: live only on the local player's turn.
	_refresh_slider_state()
	if Save.aim_assist_active():
		var left := Save.aim_assist_remaining_sec()
		_assist_chip.text = "✦ AIM-ASSIST %02d:%02d" % [left / 60, left % 60]
		_assist_chip.visible = true
	else:
		_assist_chip.visible = false
	# Gold-check round 3 (F1): legend shows in 2p online matches only, and
	# hides while the aim-assist chip occupies the same band.
	if _point_legend != null:
		_point_legend.visible = player_count == 2 and mode == "online" and not _assist_chip.visible
	# Gold-check round 3 (F5): dim the NON-turn player's name, like their
	# greyed name on the board (2p only — 4p has three opponent rows).
	if player_count == 2:
		if _opp_name_label != null:
			_opp_name_label.add_theme_color_override("font_color", UiKit.TEXT if turn_seat != local_seat else Color(0.55, 0.55, 0.55))
		# v8.5: the top-right owner name dims with the opponent name.
		if _my_top_name_label != null:
			_my_top_name_label.add_theme_color_override("font_color", UiKit.TEXT if turn_seat == local_seat else Color(0.55, 0.55, 0.55))
