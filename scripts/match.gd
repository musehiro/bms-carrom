class_name MatchScreen
extends Node2D

## v10 launch: our brand helper (preload, no class_name — no
## --import refresh needed).
const BmsBrand := preload("res://scripts/bms_brand.gd")
const MatchDisplaySet := preload("res://scripts/match_display_set.gd")

## v10.5 top drop (Dec 7, boss): the phone's top layer (status bar /
## punch-hole camera, ~40 px on his 720x1640 phone) hid the top of
## the match HUD — the players pill started at y=12, so its top edge
## was cut off. The whole top HUD cluster drops 30 px, so the pill
## starts at y=42, just below the top layer. Same 30 px drop on every
## page (home, entry, shop) so the top margin balances everywhere.
## The board top is ~y245 and the 2p assist chip ends at y=250 after
## the drop (it just touches the board frame); the 4p turn pill
## already overlaps the board frame by design (see the 2v2 render).
const TOP_HUD_DROP := 40.0 # Dec 15 v126 (user): HUD below the status bar, never cut at top
## Dec 16 (user, arrow 6383): the white 10 / black 10 / red +25
## points set moves from below the board to a neat centred row
## ABOVE the board (in the band the YOUR TURN pill used to sit
## in, under the stake/pot row). The board drops this much to
## make the space; everything tied to the board (turn banner,
## chat/menu corners, touch mapping) drops with it. Board
## width/scale never shrink. Dec 18 (user screenshot 6475): on a
## tall phone the board also sits near-centred instead of
## hugging the HUD with all the empty wood below it — see
## board_drop_for: on a tall phone the board rides UP under the
## HUD (Dec 19 night, user screenshot 6578 + 21:14 correction:
## v14.5 only moved the YOUR TURN label, NOT the board — raise
## the whole board itself up to where the label was, label a
## bit further up). Centre ~676 on 720x1640, board top ~320,
## inside the old label band (286-330); slider/aim clear by
## even more. The 1280 layout is unchanged.
const BOARD_DROP := 64.0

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
	# Dec 16 (user): right-hand player's dots fill right-to-left,
	# the exact mirror of the left player's left-to-right fill.
	var mirror := false
	func _draw() -> void:
		var step := size.x / float(total)
		for i in range(total):
			var x := step * (float(i) + 0.5)
			var is_filled := i >= total - filled if mirror else i < filled
			var c := color if is_filled else Color(1, 1, 1, 0.18)
			draw_circle(Vector2(x, 11), 6.5, c)
			draw_arc(Vector2(x, 11), 6.5, 0, TAU, 16, Color(0, 0, 0, 0.4), 1.5)

## Dec 15 12:33 (user correction, red-arrow sample): ONLY this
## player's own piece colour — ONE exact board piece (equipped
## set colour) up near their profile picture. NOT the queen and
## NOT both colours: two pieces shown meant players could not
## tell what to hit. The WHITE/BLACK word rides in the
## points/count row just above the board.
class PieceChip:
	extends Control
	var own_colour := "white"
	var own_base := Color(0.97, 0.97, 0.95)
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(36, 30)
	func set_piece(colour: String, base: Color) -> void:
		own_colour = colour
		own_base = base
		queue_redraw()
	func _draw_piece_at(c: Vector2, r: float, base: Color) -> void:
		draw_circle(c + Vector2(1, 2), r, Color(0, 0, 0, 0.45), true, -1.0, true)
		draw_circle(c, r, base, true, -1.0, true)
		# Dec 19 Gemini grooves, same-colour shading like the board.
		var groove := base.darkened(0.38) if base.get_luminance() > 0.16 else base.lightened(0.30)
		for gr in [r * 0.80, r * 0.62, r * 0.42]:
			draw_arc(c, gr, 0, TAU, 32, Color(groove, 0.55), 1.3, true)
		draw_circle(c + Vector2(-r * 0.34, -r * 0.34), r * 0.36, base.lightened(0.35), true, -1.0, true)
		draw_circle(c + Vector2(-r * 0.42, -r * 0.42), r * 0.16, Color(1, 1, 1, 0.85), true, -1.0, true)
		draw_arc(c, r, 0, TAU, 28, base.darkened(0.4), 1.4, true)
	func _draw() -> void:
		# One big unmistakable piece, gold ring so it reads on the
		# red banner at a glance.
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.5 - 1.5
		draw_arc(c, r + 1.5, 0, TAU, 36, Color(0.95, 0.76, 0.30), 2.0, true)
		_draw_piece_at(c, r, own_base)

## Dec 21 (user): premium royal turn timer, top-left above the
## board at YOUR TURN pill height. The clock always ran
## internally (authority-synced online); only the visible bar
## was removed Dec 16 — this is its replacement: dark wood /
## gold pill, crown inside a gold ring-arc (arc = time left /
## turn length), Cinzel seconds (ceil). Gold, orange at <=10 s,
## red pulsing at <=5 s; dimmed only while a shot is rolling
## (Dec 21 night: the bot's turn counts down undimmed too —
## both players see the timing in every match). Drawn in
## code like Dots/PieceChip; mouse_filter IGNORE so it never
## eats a board drag. set_state only redraws on a real change
## (second, arc bucket, band, dim, pulse bucket).
class TurnTimerRoyal:
	extends Control
	const CROWN_TEX := preload("res://art/icon_crown_gold.png")
	const TIMER_FONT := preload("res://art/royal/Cinzel-Bold.ttf")
	var seconds_shown := 25
	var fraction_shown := 1.0
	var dimmed := false
	var current_color := Color(0.92, 0.76, 0.38)
	var _pulse_bucket := -1
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(104, 44)
	static func band_color(left: float) -> Color:
		if left <= 5.0:
			return Color(0.95, 0.20, 0.12)
		if left <= 10.0:
			return Color(1.0, 0.55, 0.10)
		return Color(0.92, 0.76, 0.38)
	func set_state(left: float, max_left: float, is_dimmed: bool) -> void:
		var secs := maxi(0, int(ceil(left)))
		var frac := clampf(left / maxf(0.001, max_left), 0.0, 1.0)
		var col := band_color(left)
		# Red pulse bucket (~4 Hz) so <=5 s throbs without a
		# redraw every frame; -1 outside the pulse band.
		var bucket := -1
		if left <= 5.0 and not is_dimmed:
			bucket = int(Time.get_ticks_msec() / 240) % 2
		if secs == seconds_shown and is_dimmed == dimmed \
				and col == current_color and bucket == _pulse_bucket \
				and absf(frac - fraction_shown) < 0.004:
			return
		seconds_shown = secs
		fraction_shown = frac
		dimmed = is_dimmed
		current_color = col
		_pulse_bucket = bucket
		queue_redraw()
	func _draw() -> void:
		var alpha := 0.45 if dimmed else 1.0
		var pulse := 1.0
		if _pulse_bucket == 1:
			pulse = 0.72
		var col := Color(current_color, alpha * pulse)
		# Dark wood pill, gold border — same family as the
		# YOUR TURN pill / pot pill.
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.10, 0.05, 0.03, 0.92 * alpha)
		sb.border_color = Color(0.85, 0.65, 0.15, 0.95 * alpha)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(22)
		sb.shadow_color = Color(0, 0, 0, 0.45 * alpha)
		sb.shadow_size = 4
		draw_style_box(sb, Rect2(Vector2.ZERO, size))
		# Ring-arc around the crown: faint full ring + the
		# remaining-time arc from the top, clockwise.
		var centre := Vector2(24, size.y * 0.5)
		var r := 15.0
		draw_arc(centre, r, 0, TAU, 40, Color(1, 1, 1, 0.14 * alpha), 4.0, true)
		if fraction_shown > 0.001:
			draw_arc(centre, r, -PI * 0.5,
				-PI * 0.5 + TAU * fraction_shown, 48, col, 4.0, true)
		draw_texture_rect(CROWN_TEX, Rect2(centre - Vector2(10, 7),
			Vector2(20, 14)), false, Color(1, 1, 1, alpha))
		# Cinzel seconds, centred in the free half.
		var font := TIMER_FONT
		var text := str(maxi(0, seconds_shown))
		var fs := 24
		var ts := font.get_string_size(text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		var tx := 44.0 + (size.x - 44.0 - ts.x) * 0.5
		var ty := size.y * 0.5 + ts.y * 0.36
		draw_string_outline(font, Vector2(tx, ty), text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5,
			Color(0.05, 0.02, 0.0, 0.9 * alpha))
		var text_col := Color(1.0, 0.90, 0.58, alpha)
		if seconds_shown <= 10:
			text_col = Color(col, alpha)
		draw_string(font, Vector2(tx, ty), text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, fs, text_col)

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
		var font := preload("res://art/royal/Cinzel-Bold.ttf")
		var star := "★"
		var fs := 20
		var ts := font.get_string_size(star, HORIZONTAL_ALIGNMENT_CENTER, -1, fs)
		draw_string_outline(font, Vector2((w - ts.x) * 0.5, h * 0.5 + ts.y * 0.35), star,
			HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0.14, 0.04, 0.01, 0.92))
		draw_string(font, Vector2((w - ts.x) * 0.5, h * 0.5 + ts.y * 0.35), star,
			HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1.0, 0.85, 0.35))

var mode := "solo" # solo | online | tour (v8 World Tour: staked bot match)
## v10 Disc Pool: the GAME mode, orthogonal to `mode` above — "classic"
## (queen, 9 coins a side) or "discpool" (no queen, pot all your pucks:
## 4 a side in 1v1, 9 a side in 2v2). Set by setup()/setup_4p() from
## Main; defaults to classic so every old call site is unchanged.
var game_mode := "classic" # "classic" | "discpool" | "freestyle"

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
## Dec 15 win-rewards claim: how the pot stands when leaving for
## Main's Win page. credited = already in the balance (COLLECT /
## DOUBLE on this screen); held = still held, claimable by tapping
## the coins pedestal on the Win page (Save.pending_pot keeps it
## kill-safe meanwhile); unconfirmed = online win not yet confirmed
## (held, NOT claimable until recovery at the next match).
var last_result_credited := 0
var last_result_held := 0
var last_result_unconfirmed := false
var last_result_info := "" # mode/XP/level/board-score line for Win/Lose window
var last_result_xp := 0 # Dec 17 fix 3/6: XP this match really paid (0 unless real online)
var _gems_credited := false
# F13 Phase 2 (v11): true when the server verified both stakes and put
# them in the matched payload (verified_stakes=true) — the pot then
# uses ONLY the server-sent stakes, never the claimed ones. False for
# LAN / bot / tour / solo and old servers (local Stakes math applies).
var stakes_verified := false
var practice := false # true for the labelled BOT fallback match (zero coins)
var opponent_name := "Computer"
var opponent_level := 1
## Dec 15 v126: matched opponent identity (name-only bot fallback):
## freshly-made profile pic colours + country flag for the HUD.
var opponent_identity: Dictionary = {}
## Dec 16 + Dec 18 (user): the matchmaking fallback bot shows ONLY
## a normal player name — never BOT, (BOT) or any label revealing
## it, anywhere: VS, HUD, win/lose, profile popup. This covers
## EVERY random matchmaking mode/page (Classic, Same Level, Disc
## Pool, stage tables, 4-player doubles and World Tour stages):
## real players are searched first for 10 s, then a disguised bot
## fills the seat(s). Internally it still runs as mode "tour"
## (local AI, mirrored stake), but every player-facing text treats
## it exactly like an online match (_shows_as_online); a World
## Tour stage keeps its stage name (the page the player chose),
## never a BOT tag on the opponent. ONLY direct Bot / Freestyle /
## practice — chosen knowingly — keeps the plain BOT label.
var opponent_is_matchmaking_bot := false
## Dec 18: 4-player matchmaking fallback — seat -> identity for the
## three disguised bots filling the other seats (partner included).
## Empty in every other match. Each bot plays at its own level /
## difficulty from its own baseline (see _run_ai rotation).
var bot_seats: Dictionary = {}
var opponent_world_rank := 0 # Dec 16: real world rank if known (1/2/3 frame)
## Dec 16 night (user): the opponent's bought board + puck set, as
## sent with the match (join/queue payload, or a bot's set). ONLY
## while playing: the higher-level player's set is displayed to
## both; Save.equipped_board/puck are never touched by this.
var opponent_board := ""
var opponent_puck := ""
## Dec 18 (user): the opponent's OWN disc (striker id from their
## join/queue payload, or a bot's level disc). Shown only on THEIR
## turns; my disc shows only on mine — never shared either way,
## whatever the levels/prices. "" = older build sent none.
var opponent_striker := ""
var display_board := "" # board actually shown this match
var display_puck := "" # puck set actually shown this match
var display_borrowed := false # true = another player's set, match-only
var _board_image_rect: TextureRect = null

## Player-facing online behaviour (labels, points, counters).
func _shows_as_online() -> bool:
	return mode == "online" or opponent_is_matchmaking_bot

## Dec 17 + Dec 18 (user): ONLY direct Bot / Freestyle (solo)
## earn 0 XP. A match that shows as online earns the normal
## online XP — real online, World Tour (searched like every
## matchmaking mode since Dec 18) AND the matchmaking fallback
## bot alike, because the player believes that named opponent is
## a real person: XP, level progress, coins/pot and match points
## exactly as vs a real player, with no revealing difference.
func _earns_xp() -> bool:
	return _shows_as_online()

## Short mode label for the Win/Lose window's result line. A
## World Tour stage reads World Tour (the page chosen — the
## opponent is still name only, never BOT); any other matchmaking
## bot reads Online; direct Bot reads Practice beside BOT.
func _result_mode_label() -> String:
	if tour_stage_id != "" or (mode == "tour" and not opponent_is_matchmaking_bot):
		return "Mode: World Tour"
	if _shows_as_online():
		return "Mode: Online"
	return "Mode: Practice"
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
var turn_time_left := 25.0
var turn_time_max := 25.0
var timeouts_in_a_row := 0
var remote_timeouts := 0
## Jan 1 (user): a match NEVER waits for one player. The pause
## menu does not freeze the tree, and screen-off / background
## time is caught up on resume from the wall clock — the turn
## timer keeps running, an absent player's turn times out and
## skips, bots keep playing their turns, and the match finishes
## win or lose even if he comes back hours later. Real players
## must never sit waiting on someone who put the phone down.
var _backgrounded_at_unix := 0.0
var _catching_up := false
## v8.4 TURN/RESULT AUTHORITY (Dec 2 mirrored-win fix): ONE phone
## decides turns, timeouts and forfeit results — the BREAKER
## (rules_state["breaker"] == local_seat; in 2p the local frame puts
## me at seat 0, so the breaker is exactly one phone). The other
## phone NEVER decides: it displays the timer the authority
## broadcasts, applies turns only from sequenced authority messages,
## and renders results only from the authoritative result message.
## A fixed 25 s turn applies online (Dec 18 user: 20 -> 25;
## never the local striker's _shot_time, which differed per phone
## and desynced the timers). Solo/tour use the striker's Time stat
## on the same 25 s base (ShopData.shot_time).
const TURN_TIME_SECONDS := 25.0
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
# Dec 22 (user video): placement block + slide-rub tracking.
var _blocked_msg_shown := false # one hint per blocked spot
var _slide_prev_pos := Vector2.INF # striker pos last frame (place)
var _slide_speed := 0.0 # smoothed slide speed, board px/s
	# now resolving — only the shooter broadcasts the end-of-shot
	# snapshot (v8.5: the receiver's mirrored replay diverges).
var _pending_turn_message: Dictionary = {} # Dec 21: authority
	# turn broadcast that arrived while a shot was still rolling
	# here — queued (highest seq kept), applied in _resolve_shot
	# AFTER the queued state snapshot, never mid-animation.
var _shooting_elapsed := 0.0 # Dec 21 settle failsafe clock
const SHOOTING_FAILSAFE_S := 12.0 # rim oscillation can never hang
	# the board: past this the shot force-settles and any queued
	# state/turn applies (see _tick_shooting_failsafe).
var _last_shot_ref_seq := -1 # Dec 21 shooter-seq tie-in: seq of
var _last_shot_ref_seat := -1 # the last shot started here, seat in
	# MY frame — rides state/turn payloads so a stale snapshot /
	# turn (older than a shot already started) is dropped.
var _applying_pending_sync := false # inside _resolve_shot's
	# settle->snapshot->turn sequence: the snapshot must not play
	# a queued remote shot before the queued turn has landed.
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
## Dec 17 fix 2/6 POWERS: the ONE equipped power (Save.equipped_power)
## taken into this match. CONSUMABLE (user Dec 17 07:51): tapping
## its button spends exactly ONE bought charge for this match;
## at zero it is gone and must be bought again. Unused = kept. _power_armed = tapped and
## waiting for its moment (my shot / rival turn / queen cover);
## _freeze_seat = seat whose next striker is 30% slower (-1 none);
## _shield_seat = seat whose queen cover is shielded (-1 none);
## _magnet_shot/_magnet_colour = the stroke now rolling is magnetised
## for that colour's coins. Online the armed power rides the shot
## message ("pwr"), Time rides the aim message ("ptime"), and the
## freeze/shield seats ride the state snapshot — no new protocol.
var _power_id := ""
var _power_used := false
var _power_left := 0 # charges remaining after this match's use
var _power_armed := false
var _power_button: Button = null
var _freeze_seat := -1
var _shield_seat := -1
var _magnet_shot := false
var _magnet_colour := ""
var _shot_power := "" # power armed for the stroke now resolving
var _time_power_turn := false # Time bought this turn: aim msgs carry ptime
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
# Dec 18 (user, screenshot 6475 — SUPERSEDES the Nov 30 gesture
# reconciliation): the disc sits ON the board, so the player must
# NOT drag it side to side on the board itself. Side-to-side
# positioning happens ONLY from the bottom slider. A press on/near
# the disc is therefore purely an aim pull: drag any way (incl.
# sideways/back) and it aims, the disc itself never moves; a press
# anywhere else on the board (baseline included) does nothing.
# "pending" = pressed on the disc, finger still inside the
# deadzone; the first real movement (or a still hold) arms aim.
const AIM_ARM_MS := 300
const DRAG_DEADZONE := 14.0
## The 300 ms hold arms aim ONLY while the finger is truly still
## (within this of the press point), so a slow careful pull never
## pops the guide up mid-gesture before the finger has moved.
const HOLD_STILL_RADIUS := 8.0
## A pull shorter than this cannot steer: the aim direction is the
## pull direction normalised, and near the striker a few px of
## finger jitter swing it tens of degrees (and through zero it
## flips 180° in one frame). Below this length the last good aim
## direction holds — the guide stays steady while the pull is
## tiny, and power still follows the pull length exactly.
const AIM_DIR_MIN_LEN := 20.0
## Dec 21 (user): slightly shorter pull to full power at the
## side/corner. Low end identical to the old len/280 (fine
## control untouched up to the 120 px knee); past the knee the
## curve steepens so full power lands at 240 px, not 280.
const PULL_KNEE_LEN := 120.0
const PULL_FULL_LEN := 240.0
const PULL_LOW_DIVISOR := 280.0
static func pull_power(pull_len: float) -> float:
	var l := maxf(0.0, pull_len)
	if l <= PULL_KNEE_LEN:
		return clampf(l / PULL_LOW_DIVISOR, 0.0, 1.0)
	var knee := PULL_KNEE_LEN / PULL_LOW_DIVISOR
	return clampf(knee + (l - PULL_KNEE_LEN) \
		/ (PULL_FULL_LEN - PULL_KNEE_LEN) * (1.0 - knee), 0.0, 1.0)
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
# Dec 17 (user): human-like bot aiming — one rolled timeline per
# shot (think / search slide / pause / slide to final / settled
# aim), sampled by CarromAI.human_pose. Dec 18: no dots/arrow
# while sliding; guide only briefly at the settled aiming point.
# Presentation only; the fired shot is the exact chosen shot.
var _ai_plan := {}
var _ai_t := 0.0
var _ai_seat := 1 # seat whose shot _ai_plan is playing (4p bots: 1/2/3)
var _accum := 0.0
# F8: max physics catch-up steps per _physics_process frame.
const MAX_PHYSICS_STEPS := 3
# Dec 17 (user physics spec): the shot impulse is QUEUED by _shoot
# (input/AI/remote handlers) and applied at the start of the next
# _physics_process tick, never mid-render-frame — impulses belong
# to the physics process. Same velocity on both phones; only the
# application point moved to the tick boundary.
var _pending_impulse := Vector2.ZERO
var _has_pending_impulse := false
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
# Dec 21 (user, refined): bot reaction chat — roughly one match
# in two, one short phrase+smiley near the opponent profile,
# only when the bot is clearly winning or about to lose.
var _bot_chatty := false
var _bot_chat_count := 0
var _bot_chat_last_shot := -100
var _shot_counter := 0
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
var _slow_banner: PanelContainer = null
var _slow_dismissed_until_msec := 0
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
var _turn_timer: TurnTimerRoyal = null # Dec 21 royal turn timer
var _msg_pill: PanelContainer
var _opp_avatar_label: Label
var _my_avatar_pic: TextureRect
var _opp_avatar_pic: TextureRect
var _opp_frame_overlay: ProfileFrame.Overlay = null # Dec 16 level-tier frame
var _my_frame_overlay: ProfileFrame.Overlay = null
var _profile_pop_dim: ColorRect = null # Dec 16 profile-pic popup (one at a time)
# Dec 16 (user 10:02): the board sits close to BOTH screen
# edges so it looks much bigger, like his reference. The whole
# board (image + pieces) scales about its centre; physics
# coordinates never change, and _unhandled_input converts the
# finger back into board coordinates, so aiming/sliding feel
# exactly the same on every phone size.
var _board_scale := 1.0
var _board_root: Node2D = null

## Board scale for a viewport width: the 680 board image fills
## the width with a 4 px margin each side (was 20), capped so
## a wide/short phone never pushes it into the HUD or slider.
static func board_scale_for(vp: Vector2) -> float:
	return clampf((vp.x - 8.0) / 680.0, 1.0, 1.08)

## Dec 18 (user screenshot 6475): board drop for a viewport.
## Design height (1280) keeps the Dec 16 drop exactly.
## Dec 19 night (user screenshot 6578, 21:14 correction, angry:
## v14.5 only moved the YOUR TURN label up, NOT the board
## itself — move the label a bit further up AND raise the
## whole board itself up to where the label was): the tall-
## phone share above the board drops 40% -> 6%, lifting the
## board another ~122 px on his 720x1640 (top y~442 -> ~320,
## centre ~798 -> ~676, bottom ~1154 -> ~1032; board size and
## proportions unchanged). The board top now sits inside the
## old YOUR TURN band (286-330); the label re-stacks above it
## (2p 262-306, under the legend; 4p 248-292, under the grid
## panel) and the aim-assist chip moves to the free band below
## the board. A full-power aim pull (280 board px down from
## the striker) now ends at finger y~1187, far clear of the
## slider strip (top ~1323), and the board bottom clears the
## strip by ~291 px. Chat/menu corners ride the board bottom
## via _board_drop as always. Pure — tests pin it.
static func board_drop_for(vp: Vector2) -> float:
	return BOARD_DROP + maxf(0.0, vp.y - 1280.0) * 0.06

## Dec 19 night: aim-assist chip top for a viewport — in the
## free band BELOW the raised board (the band above it now
## holds legend + YOUR TURN only), clear of the slider track.
static func assist_chip_top_for(vp: Vector2) -> float:
	return CarromPhysics.BOARD_CENTER.y + board_drop_for(vp) \
		+ 340.0 * board_scale_for(vp) + 14.0

func _board_drop() -> float:
	return board_drop_for(get_viewport_rect().size)

## Screen point -> board (physics) point under the scale.
func _to_board_pos(screen_pos: Vector2) -> Vector2:
	var c := CarromPhysics.BOARD_CENTER
	var screen_c := c + Vector2(0, _board_drop())
	return c + (screen_pos - screen_c) / _board_scale

## Board (physics) point -> screen point: the exact inverse of
## _to_board_pos, board drop included (Dec 17 fix 4: the old
## round-trip check omitted the drop and failed by exactly 64 px;
## one shared inverse so tutorial/tests can never drift again).
func _to_screen_pos(board_pos: Vector2) -> Vector2:
	var c := CarromPhysics.BOARD_CENTER
	var screen_c := c + Vector2(0, _board_drop())
	return screen_c + (board_pos - c) * _board_scale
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
# Dec 15 (user): each player's piece colour shown just below/near
# that player in the match HUD — a coloured disc + WHITE/BLACK
# chip under each name (2p score row; 4p beside each row's level),
# so everyone knows which pieces to hit.
var _opp_colour_chip: PieceChip = null
var _my_colour_chip: PieceChip = null
var _colour_chips_4p: Array = []
# Dec 19 (user, screenshot 6569): 4p player cells in slot order
# [me, partner, next opponent, other opponent] — me+partner LEFT
# column, opponents RIGHT column, top/bottom rows. Each cell:
# {root, style, avatar_label, avatar_pic, frame_overlay, name,
# level, chip, score}. Filled per-seat in _update_hud.
var _cells4: Array = []
var _my_top_dots: Dots = null
var _score_row: HBoxContainer = null
var _points_panel: PanelContainer = null # Dec 15 12:38: points/count row above the board
var _opp_colour_word: Label = null
var _my_colour_word: Label = null
# Dec 16 (user, arrow 6386): NO yellow timer bar under the
# YOUR TURN pill / above the board — removed entirely. The
# turn clock still runs internally (_tick_timer); only the
# visible bar is gone. The bottom power bar stays.
var _power_bar: ProgressBar
var _power_fill: StyleBoxFlat # Dec 16: fill recoloured by pull fraction
# Kept in step with the bar value (fill matches the pull exactly,
# no easing lag — Dec 16 user rule), so nothing reads a stale target.
var _power_target := 0.0

## Dec 16 (user): power pull bar colour comes from the ACTUAL pull
## fraction, continuously — small pull green, growing pull yellow
## then orange, full pull red. Piecewise lerp through the stops so
## every in-between pull has its own in-between colour.
static func power_bar_color(frac: float) -> Color:
	var f := clampf(frac, 0.0, 1.0)
	var green := Color(0.20, 0.85, 0.30)
	var yellow := Color(1.0, 0.85, 0.10)
	var orange := Color(1.0, 0.50, 0.08)
	var red := Color(0.95, 0.15, 0.10)
	if f < 0.45:
		return green.lerp(yellow, f / 0.45)
	if f < 0.75:
		return yellow.lerp(orange, (f - 0.45) / 0.30)
	return orange.lerp(red, (f - 0.75) / 0.25)

## Show the pull on the bar: fill amount AND colour both from the
## same pull fraction, set directly (no easing) so what he sees is
## exactly how hard the shot will go.
func _set_power_bar(frac: float) -> void:
	var f := clampf(frac, 0.0, 1.0)
	_power_target = f * 100.0
	if _power_bar == null:
		return
	_power_bar.visible = true
	_power_bar.value = _power_target
	if _power_fill != null:
		_power_fill.bg_color = power_bar_color(f)

## Reset after release AND after cancel (pull pushed back under the
## deadzone): bar hidden, empty, green again, aim power zero — the
## next shot never starts stuck red/green or fires a stale pull.
func _reset_power_bar() -> void:
	_aim_power = 0.0
	_power_target = 0.0
	if board_view != null:
		board_view.aim_power = 0.0
	if _power_bar != null:
		_power_bar.visible = false
		_power_bar.value = 0.0
	if _power_fill != null:
		_power_fill.bg_color = power_bar_color(0.0)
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
	# drag the handle to slide the striker (Dec 18: slider only).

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

func _is_freestyle() -> bool:
	return game_mode == CarromRules.MODE_FREESTYLE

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

func setup(p_mode: String, p_difficulty: int, p_table: int, p_opp_name: String, p_opp_level: int, p_net: NetClient, p_breaker: int = -1, p_your_stake: int = 0, p_opp_stake: int = 0, p_practice: bool = false, p_both_joined: bool = false, p_game_mode: String = "classic", p_identity: Dictionary = {}) -> void:
	mode = p_mode
	_bot_chatty = QuickChat.bot_chatty(randi())
	_bot_chat_count = 0
	_bot_chat_last_shot = -100
	_shot_counter = 0
	opponent_identity = p_identity
	opponent_is_matchmaking_bot = bool(p_identity.get("is_matchmaking_bot", false))
	opponent_world_rank = int(p_identity.get("world_rank", 0))
	opponent_board = String(p_identity.get("board", ""))
	opponent_puck = String(p_identity.get("puck", ""))
	opponent_striker = String(p_identity.get("striker", ""))
	game_mode = p_game_mode if p_game_mode in [CarromRules.MODE_DISCPOOL, CarromRules.MODE_FREESTYLE] else CarromRules.MODE_CLASSIC
	difficulty = p_difficulty
	table = p_table
	opponent_name = p_opp_name
	opponent_level = p_opp_level
	# Dec 17 avatars: a bot opponent (direct BOT / World Tour /
	# matchmaking fallback) wears a cartoon icon unlocked at its
	# own level, like a real player. Matchmaking identity already
	# carries one; direct/tour get a stable pick from the name.
	# A real online opponent's icon comes from their join payload
	# (validated); never invent one for them.
	if String(opponent_identity.get("avatar_id", "")) == "" and mode != "online":
		var rng := RandomNumberGenerator.new()
		rng.seed = absi((p_opp_name + str(p_opp_level)).hash())
		opponent_identity["avatar_id"] = AvatarCatalog.random_unlocked_id(p_opp_level, rng)
	elif mode == "online":
		opponent_identity["avatar_id"] = AvatarCatalog.validated_peer_id(
			String(opponent_identity.get("avatar_id", "")), p_opp_level)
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
	_init_power()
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

## Dec 18 (user): the disc a seat shoots with — ONLY their own.
## Local seat: my selected disc. 4p: that seat's claimed disc from
## the roster. 2p opponent: their claimed disc, or a bot's own
## level disc. Missing/invalid (older build): starter striker01,
## NEVER my disc. Pure read; Save is never written here.
func striker_for_seat(seat: int) -> String:
	if seat == local_seat:
		return MatchDisplaySet.disc_for_seat(seat, local_seat,
			Save.equipped_striker, "")
	if player_count == 4 and seat >= 0 and seat < players4.size():
		return MatchDisplaySet.disc_for_seat(seat, local_seat,
			Save.equipped_striker,
			String((players4[seat] as Dictionary).get("striker", "")))
	var claimed := opponent_striker
	if claimed == "" and mode != "online":
		claimed = String(MatchDisplaySet.bot_set_for_level(
			opponent_level)["striker"])
	return MatchDisplaySet.disc_for_seat(seat, local_seat,
		Save.equipped_striker, claimed)

## Point the board at the CURRENT turn seat's own disc (art + aim
## profile both follow board_view.striker_id). Called from every
## turn placement, so the disc switches with the turn — mine on my
## turn, theirs on theirs, each 4p seat its own.
func _apply_turn_disc() -> void:
	if board_view == null or rules_state.is_empty():
		return
	board_view.striker_id = striker_for_seat(int(rules_state.get("turn", local_seat)))
	board_view.queue_redraw()

## Dec 16 night (user): pick the board + puck set BOTH players see
## this match — the higher-level player's bought set (equal levels:
## the breaker's, so both phones still agree on ONE board). Display
## only: Save's own selection is read, never written, so after the
## match the lower-level player keeps their own board/pucks.
func _apply_display_set() -> void:
	var breaker := _breaker_override
	if breaker < 0 and not rules_state.is_empty():
		breaker = int(rules_state.get("breaker", local_seat))
	var roster: Array = []
	if player_count == 4 and players4.size() == 4:
		for i in range(4):
			var e: Dictionary = players4[i]
			roster.append({"seat": i, "level": int(e.get("level", 1)),
				"board": Save.equipped_board if i == local_seat else String(e.get("board", "")),
				"puck": Save.equipped_puck if i == local_seat else String(e.get("puck", ""))})
	else:
		var ob := opponent_board
		var op := opponent_puck
		if (ob == "" or op == "") and mode != "online":
			# Bot opponent (solo/tour/matchmaking bot): its bought
			# set for its level. A real online opponent on an older
			# build sent nothing — never invent their set; the
			# resolver falls back to my own board/pucks.
			var bs: Dictionary = MatchDisplaySet.bot_set_for_level(opponent_level)
			if ob == "":
				ob = String(bs["board"])
			if op == "":
				op = String(bs["puck"])
		roster = [
			{"seat": 0, "level": Save.level(), "board": Save.equipped_board, "puck": Save.equipped_puck},
			{"seat": 1, "level": opponent_level, "board": ob, "puck": op}]
	var r: Dictionary = MatchDisplaySet.resolve(roster, local_seat if player_count == 4 else 0,
		breaker, Save.equipped_board, Save.equipped_puck)
	display_board = String(r["board"])
	display_puck = String(r["puck"])
	display_borrowed = bool(r["borrowed"])
	if board_view != null:
		board_view.board_id = display_board
		board_view.apply_equipment(display_puck, Save.equipped_trail, Save.equipped_pocket)
		board_view.queue_redraw()
	if _board_image_rect != null:
		_board_image_rect.texture = load("res://art/boards20h/%s.jpg" % display_board)
	# Colour chips show the DISPLAY set's faces, so each player can
	# see exactly which colour is theirs on this board.
	_refresh_colour_chips()

## Re-point every colour chip at the display puck set (called by
## _apply_display_set; chips may not exist yet — guarded).
func _refresh_colour_chips() -> void:
	if not rules_state.is_empty() and (_my_colour_chip != null or _opp_colour_chip != null):
		_update_hud()

## Dec 16 night (user): the ACTUAL colour word for a side in THIS
## match's display puck set — a bought gold/green set is never
## labelled WHITE. colour is the internal "white"/"black" side.
func _colour_word(colour: String) -> String:
	var set_id := display_puck if display_puck != "" else Save.equipped_puck
	return EquipmentData.colour_word(set_id, colour == "white")

func _face_colour(colour: String) -> Color:
	var set_id := display_puck if display_puck != "" else Save.equipped_puck
	return EquipmentData.face_color(set_id, colour == "white")

## Colour WORD text colour: the actual face colour, lightened
## when the dark face would vanish on the dark HUD panel
## (DARK GOLD on near-black was unreadable — Dec 16 night eye
## check). The word still reads as that colour family.
func _word_colour(colour: String) -> Color:
	var c := _face_colour(colour)
	if c.get_luminance() < 0.30:
		return c.lerp(Color(1.0, 0.92, 0.75), 0.62)
	return c

## 4-player doubles setup (v6): p_players is seat-ordered
## [{name, level, stake, seat}]; p_your_seat is the local player's seat;
## p_breaker_seat is the seat that breaks (their team plays white).
func setup_4p(p_players: Array, p_your_seat: int, p_breaker_seat: int, p_net: NetClient, p_both_joined: bool = false, p_game_mode: String = "classic", p_local_bots: bool = false) -> void:
	# Dec 18: p_local_bots = the 4-player matchmaking fallback after
	# the 10 s real search — the other three seats are disguised
	# bots (name only) played locally, so the match runs as "tour"
	# (local AI, mirrored stakes, no peer) while showing as online.
	mode = "tour" if p_local_bots else "online"
	game_mode = p_game_mode if p_game_mode in [CarromRules.MODE_DISCPOOL, CarromRules.MODE_FREESTYLE] else CarromRules.MODE_CLASSIC
	player_count = 4
	players4 = p_players
	stakes4 = []
	for p in p_players:
		stakes4.append(int(p.get("stake", 0)))
	local_seat = p_your_seat
	_breaker_override = p_breaker_seat
	your_stake = int(stakes4[p_your_seat]) if p_your_seat < stakes4.size() else 0
	opp_stake = 0 # 2p field unused in 4p; the pot is Stakes.pot_4p(stakes4)
	net = null if p_local_bots else p_net
	_both_joined = true if p_local_bots else p_both_joined # v8: see setup() — same proof.
	_init_power()
	# Opponent panel header shows the partner (seat+2) — set in _update_hud.
	opponent_name = String(p_players[(p_your_seat + 2) % 4].get("name", "Partner")) + " (partner)"
	opponent_level = int(p_players[(p_your_seat + 2) % 4].get("level", 1))
	opponent_world_rank = int(p_players[(p_your_seat + 2) % 4].get("world_rank", 0))
	opponent_is_matchmaking_bot = p_local_bots
	bot_seats = {}
	if p_local_bots:
		for i in range(p_players.size()):
			var e: Dictionary = p_players[i]
			if i != p_your_seat and bool(e.get("is_matchmaking_bot", false)):
				bot_seats[i] = e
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
## Dec 17 (user): the bot can never win on pieces alone — it must
## pocket AND cover the red queen itself. Stamp that requirement
## on the bot's team for every bot match (direct BOT / World Tour /
## matchmaking bot); real online boards keep pure ICF rules.
func _apply_bot_queen_rule() -> void:
	if _is_freestyle():
		return # no queen cover in Freestyle
	if (player_count == 2 and (mode != "online" or opponent_is_matchmaking_bot)) \
			or (player_count == 4 and opponent_is_matchmaking_bot):
		rules_state["queen_cover_required_team"] = CarromRules.team_of(rules_state, (local_seat + 1) % player_count)

func _rederive_after_setup() -> void:
	var breaker := _pick_breaker()
	rules_state = CarromRules.fresh_state(breaker, player_count, game_mode)
	_apply_bot_queen_rule()
	_apply_display_set()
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
	if _is_freestyle():
		_show_message("Freestyle — pocket ANY piece, most pieces when the board clears wins!", 2.5)
	else:
		_show_message(CarromRules.announce_line(local_seat, breaker, bname, player_count, _colour_word("white"), _colour_word("black")), 2.5)

## Gold-check round 3 (F2): full-width "Your Turn" intro banner at match
## start (measured arc: fade-in 0.3 s, hold 1.3 s, fade-out 0.5 s). Their
## video shows it only for the turn holder; "Opponent's Turn" is our
## symmetric extension (unobserved — the recorded player broke first).
func _show_turn_banner(breaker: int) -> void:
	if _turn_banner == null:
		return
	# v10 Disc Pool: no queen to cover — the banner teaches the real
	# rule for this match instead.
	var sub := "Pocket ANY piece — clear the board" if _is_freestyle() else ("Pot all your pucks to win" if _is_discpool() else "Clear your coins — cover the queen")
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
		_mode_hint_label.text = "Pocket ANY piece — most pieces at board clear wins" if _is_freestyle() else ("Pot all your pucks to win" if _is_discpool() else "Clear your coins — cover the queen to win")

## Gold-check round 3 (F2): mode hint -> live points swap, 5 s after match
## start (their tooltip -> own score, hard swap). Called by _update_hud
## and once by the _hint_timer in _process when it expires.
func _update_hint_swap() -> void:
	if _mode_hint_label == null:
		return
	var show_hint := _hint_timer > 0.0
	_mode_hint_label.visible = show_hint
	if _points_label != null and _shows_as_online():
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

func _exit_tree() -> void:
	# Dec 19 night crash-again: background invite/group polling
	# resumes the moment the match screen leaves, however it
	# leaves (result, cancel, back, _clear) — never left paused.
	Friends.match_active = false
	Ads.hide_match_banner()

func _ready() -> void:
	randomize()
	Friends.match_active = true # pause background polls (friends.gd)
	_build_hud()
	board_view = BoardView.new()
	# Dec 16 night: display set first (higher-level player's bought
	# board + pucks, match-only) — board_view/_board_image_rect are
	# pointed at it by _apply_display_set below once both exist.
	_apply_display_set()
	board_view.board_id = display_board
	# Dec 18: placeholder until rules_state exists below — the
	# _place_striker_for_turn after fresh_state points it at the
	# breaker's own disc (theirs when they break, never mine).
	board_view.striker_id = Save.equipped_striker
	board_view.apply_equipment(display_puck, Save.equipped_trail, Save.equipped_pocket)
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
	var clean_board := display_board
	# Dec 16 (user): edge-to-edge big board — image + pieces in
	# one scaled root about the board centre (see _board_scale).
	_board_scale = board_scale_for(get_viewport_rect().size)
	_board_root = Node2D.new()
	_board_root.name = "BoardRoot"
	_board_root.position = CarromPhysics.BOARD_CENTER + Vector2(0, _board_drop())
	_board_root.scale = Vector2.ONE * _board_scale
	_board_root.z_index = -10
	add_child(_board_root)
	var board_rect := TextureRect.new()
	board_rect.name = "BoardImage"
	# Dec 16 night (user: board clear, no blur, like his
	# videos): hi-res 1440 lossless+mipmap board (boards20h),
	# anisotropic filtering — the 720px ETC2 boards20c image
	# upscaled on his phone was the blur. Shop thumbnails keep
	# the light boards20c set; only this one board is resident.
	board_rect.texture = load("res://art/boards20h/%s.jpg" % clean_board)
	board_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	board_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	board_rect.stretch_mode = TextureRect.STRETCH_SCALE
	board_rect.position = Vector2(20, 250) - CarromPhysics.BOARD_CENTER
	board_rect.size = Vector2(680, 680)
	board_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board_image_rect = board_rect
	_board_root.add_child(board_rect)
	board_view.draw_backdrop = false
	board_view.draw_board_image = false
	board_view.position = -CarromPhysics.BOARD_CENTER
	_board_root.add_child(board_view)
	_rebuild_pieces()
	# F3: the breaker comes from setup() (server-assigned) when it ran
	# before add_child; only solo/tour/BOT matches roll locally.
	var breaker := _pick_breaker()
	rules_state = CarromRules.fresh_state(breaker, player_count, game_mode)
	_apply_bot_queen_rule()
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
	# Dec 19 lag/crash fix, hardened Dec 19 night (v14.7: board
	# shown, then the app closes): the banner still starts 0.6 s
	# after entry, never on the entry frame — and since tonight
	# show_match_banner() itself refuses to initialize the native
	# SDK (ads.gd): if no explicit ad use has started it yet, the
	# labelled placeholder simply stays and no native ad code
	# runs at match entry at all.
	get_tree().create_timer(0.6).timeout.connect(_show_banner_deferred)

func _show_banner_deferred() -> void:
	if result_shown or phase == "over":
		return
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

## Dec 17 (user, screenshot 6416): the in-match corner buttons
## (chat bottom-left, menu bottom-right) belong to live play only —
## on every Win/Lose result picture they still showed at the sides
## and are useless there. Take both fully off the result screen:
## hidden, disabled and mouse-ignored, so no invisible tap target
## is left behind; an open quick-chat panel closes with them.
## Called from _show_result and _cancel_unstarted_match, so every
## result variant (online, matchmaking bot, direct Bot, World
## Tour, practice, opponent-didn't-join) is covered. A fresh match
## builds fresh buttons, so live play keeps them as before.
func _hide_corner_buttons() -> void:
	for b in [_chat_button, _menu_button]:
		if b != null:
			b.visible = false
			b.disabled = true
			b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _quick_chat != null:
		_quick_chat.is_open = false
		_quick_chat.visible = false

## Dec 17 (user, screenshot 6418): after winning/losing, ALL
## leftover match HUD is useless on the result page — the top
## profile/name/level bar of both players, points/stake/pot bar,
## YOUR TURN banner, white/black/red count row, striker slider +
## power bar, AIM ON, pause, POINTS line (chat/menu already gone
## above). The result page shows only the result design. Every
## match-HUD node lives under _hud_root, while the result window
## (WinLoseFlow / cancel popup) is added to _hud itself, so hiding
## the root takes the whole HUD off without touching the result.
## Named pieces are also hidden/disabled one by one, so a late
## _update_hud (state snapshot after the whistle) cannot bring any
## of them back, and no invisible tap target is left behind.
## Called from _show_result and _cancel_unstarted_match, so every
## variant is covered (online, matchmaking bot, direct Bot, World
## Tour, practice/freestyle, opponent-didn't-join). Live play is
## untouched: a fresh match builds a fresh HUD.
func _hide_match_hud() -> void:
	_hide_corner_buttons()
	for c in [_opp_panel, _turn_pill, _turn_timer, _turn_banner, _point_legend,
			_msg_pill, _assist_chip, _power_bar, _control_row,
			_ad_bar]:
		if c != null:
			c.visible = false
			c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _striker_slider != null:
		_striker_slider.visible = false
		_striker_slider.slider_disabled = true
		_striker_slider.set_process_input(false)
		_striker_slider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Control-row buttons (POINTS line neighbours: power, AIM ON,
	# pause) — disabled + mouse-ignored, not just hidden.
	if _control_row != null:
		for ch in _control_row.get_children():
			if ch is Button:
				ch.disabled = true
				ch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for b in [_aim_toggle, _power_button]:
		if b != null:
			b.visible = false
			b.disabled = true
			b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _points_label != null:
		_points_label.visible = false
	if _mode_hint_label != null:
		_mode_hint_label.visible = false
	# Board leftovers: no aim line, no your-turn striker halo.
	if board_view != null:
		board_view.aim_visible = false
		board_view.your_turn = false
		board_view.queue_redraw()
		# Dec 20 (user: only what is shown runs): the board and
		# HUD overlays stop processing/redrawing behind the
		# result page. A fresh match builds a fresh board.
		board_view.set_process(false)
		board_view.set_physics_process(false)
	# Whole HUD root last: bubbles, tutorial, 4p strip, anything
	# added under it later — all off the result page.
	if _hud_root != null:
		_hud_root.visible = false
		_hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_hud_root.process_mode = Node.PROCESS_MODE_DISABLED

## Dec 17 consumable: only an equipped power WITH a charge left
## comes in; entering a match spends nothing (unused = kept).
func _init_power() -> void:
	_power_id = Save.equipped_power if Save.power_count(Save.equipped_power) > 0 else ""
	_power_left = Save.power_count(_power_id) if _power_id != "" else 0
	_power_used = false
	_power_armed = false
	_freeze_seat = -1
	_shield_seat = -1
	_magnet_shot = false
	_shot_power = ""
	_time_power_turn = false
	_refresh_power_button()

func _power_name(id: String) -> String:
	var d := ShopData.power_by_id(id)
	return String(d.get("name", id)).to_upper()

## The control-row power button: name + charge state, always honest.
## "⚡ FREEZE ×1" ready, "⚡ FREEZE ARMED" waiting, "FREEZE USED"
## spent for this match. Hidden when no power is equipped.
func _refresh_power_button() -> void:
	if _power_button == null:
		return
	_power_button.visible = _power_id != ""
	if _power_id == "":
		return
	var nm := _power_name(_power_id)
	if _power_used and not _power_armed:
		_power_button.text = nm + (" USED · x%d" % _power_left if _power_left > 0 else " USED — GONE")
	elif _power_armed:
		_power_button.text = "⚡ " + nm + " ARMED"
	else:
		_power_button.text = "⚡ " + nm + " ×%d" % _power_left
	_power_button.disabled = _power_used or phase != "place" or result_shown
	var bg := RoyalUi.DEEP_RED if _power_used and not _power_armed else RoyalUi.GREEN
	var sb := RoyalUi.card_style(bg, 22, 3)
	for st in ["normal", "hover", "pressed", "disabled"]:
		_power_button.add_theme_stylebox_override(st, sb)
	_power_button.add_theme_color_override("font_color",
		RoyalUi.GOLD_LIGHT if _power_used and not _power_armed else RoyalUi.DARK_TEXT)
	_power_button.add_theme_color_override("font_disabled_color",
		RoyalUi.GOLD_LIGHT if _power_used and not _power_armed else RoyalUi.DARK_TEXT)
	# Precision armed: the long aim line + coin path show at once.
	if board_view != null and _power_armed and _power_id == "precision":
		board_view.aim_assist = true

## Tap = use it: spends exactly one charge NOW (Save.consume_power
## saves at once, clears the selection at zero; _power_used blocks
## any double-tap second spend). Time pays out at once;
## the others arm and fire at their moment (see _shoot/_resolve_shot).
func _on_power_pressed() -> void:
	if _power_id == "" or _power_used or phase != "place" or result_shown:
		return
	if not _is_local_turn():
		_show_message("Use your power on your turn", 1.6)
		return
	if not Save.consume_power(_power_id):
		_power_id = ""
		_refresh_power_button()
		return
	_power_left = Save.power_count(_power_id)
	_power_used = true
	match _power_id:
		"time":
			_time_power_turn = true
			turn_time_left += ShopData.TIME_BONUS
			turn_time_max += ShopData.TIME_BONUS
			_show_message("TIME +10 seconds!", 2.0)
			# Online: the authority owns the clock — tell the peer my
			# new time_left at once (aim message "ptime"), or their
			# timer would expire my turn early.
			_aim_last_sent = {}
			_maybe_send_aim(1.0)
		"freeze":
			_power_armed = true
			_show_message("FREEZE armed — rival striker 30% slower next turn", 2.2)
		"force":
			_power_armed = true
			_show_message("FORCE armed — this shot hits 20% harder", 2.2)
		"precision":
			_power_armed = true
			_show_message("PRECISION armed — long aim line this shot", 2.2)
		"shield":
			_power_armed = true
			_shield_seat = local_seat
			_show_message("SHIELD armed — one extra shot if you miss the queen cover", 2.2)
		"magnet":
			_power_armed = true
			_show_message("MAGNET armed — your coins near a pocket lean in", 2.2)
	Sfx.tap()
	_refresh_power_button()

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
	# Dec 18: every turn setup funnels through here (shot resolve,
	# timeout, remote state/turn, resync, match start) — the disc
	# on the board is always the turn seat's OWN disc.
	_apply_turn_disc()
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
	var target := CarromPhysics.baseline_pos(seat, player_count)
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

## Dec 22 (user video): is the striker's current baseline spot
## blocked by a piece overlapping/nearly touching it? One rule
## for every side/mode — local, bot and online replay alike.
func _placement_blocked_now() -> bool:
	return _striker != null and phase == "place" \
		and CarromPhysics.placement_blocked(pieces, _striker["pos"])

func _refresh_placement_block() -> void:
	var blocked := _placement_blocked_now()
	if board_view != null:
		board_view.placement_blocked = blocked
	if not blocked:
		_blocked_msg_shown = false

## Slide-rub sound + blocked ring, fed from _process: the rub
## plays only while the striker actually slides in "place"
## (local slider, bot search slide, opponent's live slide),
## volume following the real movement speed; it stops the
## frame the slider stops. Teleports (placement/resync) and
## the settle glide are not slides and stay silent.
func _tick_slide_sound(delta: float) -> void:
	_refresh_placement_block()
	# Dec 22 Gemini slide: while a shot travels, the fastest
	# moving piece drives the slide loop (volume/pitch/LP by
	# its real speed, pan by its x, mute under 15 px/s).
	if (phase == "shooting" or phase == "settling") \
			and not result_shown:
		var fast := 0.0
		var fast_x := 360.0
		for mp in pieces:
			if not bool(mp["active"]):
				continue
			var spd: float = (mp["vel"] as Vector2).length()
			if spd > fast:
				fast = spd
				fast_x = (mp["pos"] as Vector2).x
		Sfx.striker_slide_update(fast, fast_x)
		return
	if phase != "place" or result_shown or _striker == null \
			or not bool(_striker.get("active", false)):
		_slide_prev_pos = Vector2.INF
		_slide_speed = 0.0
		Sfx.striker_slide_stop()
		return
	var pos: Vector2 = _striker["pos"]
	if _slide_prev_pos == Vector2.INF or delta <= 0.0:
		_slide_prev_pos = pos
		return
	var moved := pos.distance_to(_slide_prev_pos)
	_slide_prev_pos = pos
	var gliding := _striker_glide_settle \
		or not _striker_glide_shot.is_empty()
	if moved > 120.0 or gliding:
		_slide_speed = 0.0
		Sfx.striker_slide_stop()
		return
	var inst := moved / delta
	# Light smoothing so finger jitter does not pump the volume;
	# a real stop still silences it within a frame or two.
	_slide_speed = lerpf(_slide_speed, inst,
		1.0 - exp(-18.0 * delta)) if inst > 0.0 else 0.0
	Sfx.striker_slide_update(_slide_speed, (_striker["pos"] as Vector2).x)

## Slide the striker to fraction t (0..1) along the local seat's
## baseline — the ONE positioning path, driven ONLY by the slider
## below the board (Dec 18: no board drag positioning).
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
	var base := CarromPhysics.baseline_pos(local_seat, player_count)
	var coord := StrikerSlider.fraction_to_coord(t)
	if CarromPhysics.baseline_axis(local_seat, player_count) == "x":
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
	if CarromPhysics.baseline_axis(local_seat, player_count) == "x":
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
		# Dec 17 clean result: slider stays dead once over, even
		# if a late snapshot refreshes the HUD.
		_striker_slider.slider_disabled = phase == "over" \
			or result_shown or not _is_local_turn()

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
	# Dec 21: while a remote-state snapshot is still easing in
	# (0.2 s), a fresh press starts nothing — the shot must never
	# start from mid-correction positions (the old _shoot snap).
	# A drag already under way is untouched (release included).
	if not _dragging and not _remote_sync_targets.is_empty():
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
	# Dec 16 edge-to-edge board: finger -> board coordinates.
	if pressed or dragged:
		pos = _to_board_pos(pos)
	if pressed:
		if _striker["active"]:
			# Dec 18 slider-only positioning: on/near the disc ->
			# aim pull (pending until the finger really moves or
			# holds still); anywhere else on the board, baseline
			# included, starts nothing — the disc can never be
			# dragged side to side on the board itself.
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
		_reset_power_bar()

static func drag_mode_for_press(striker_pos: Vector2, press: Vector2, seat: int) -> String:
	# Dec 18 (user): which gesture does this press start? Pressing
	# on (or near) the disc is an AIM pull — any drag direction
	# aims, the disc never moves. Pressing anywhere else on the
	# board (the baseline band included) starts NOTHING: side-to-
	# side positioning is the bottom slider's job alone, on every
	# seat. `seat` stays in the signature for callers/tests.
	if press.distance_to(striker_pos) < 70.0:
		return "aim"
	return ""

func _handle_drag(pos: Vector2) -> void:
	if _drag_mode == "pending":
		# First real movement arms the aim pull — any direction,
		# sideways included (Dec 18: a sideways board drag is an
		# aim, never a slide; positioning is slider-only). Inside
		# the deadzone nothing resolves, so finger jitter on the
		# disc neither aims nor moves it. The resolving drag falls
		# through to the aim branch below, so it applies at once.
		if pos.distance_to(_press_pos) < DRAG_DEADZONE:
			return
		_drag_mode = "aim"
	if _drag_mode == "aim":
		# Dec 22 (user video): blocked spot — no aim guide, no
		# power, no shot. Slide to a clear spot first (the red
		# ring clears and aiming re-enables by itself).
		if _placement_blocked_now():
			_aim_power = 0.0
			board_view.aim_visible = false
			board_view.pocket_glow = -1
			_reset_power_bar()
			if not _blocked_msg_shown:
				_blocked_msg_shown = true
				_show_message("Striker blocked — slide to a clear spot", 1.8)
			return
		var pull: Vector2 = _striker["pos"] - pos
		if pull.length() < 12.0:
			# Cancelled pull: reset power too, or releasing now
			# would fire the stale full pull he just took back.
			_aim_power = 0.0
			board_view.aim_visible = false
			_reset_power_bar()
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
		_aim_power = pull_power(pull.length()) # Dec 21 curve
		board_view.aim_visible = true
		board_view.aim_from = _striker["pos"]
		board_view.aim_dir = dir
		board_view.aim_power = _aim_power
		board_view.aim_assist = Save.aim_assist_active() or (_power_armed and _power_id == "precision")
		board_view.pocket_glow = _lined_up_pocket(dir)
		_set_power_bar(_aim_power)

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

func _shoot(dir: Vector2, power: float, by_local: bool, speed_override: float = -1.0, spin_override: float = -1.0) -> void:
	if phase != "place":
		return
	# Dec 22 (user video): NEVER shoot from a blocked spot —
	# local, bot and online replay all pass through here. No
	# auto-move, no auto-shot: the turn stays in "place" until
	# the striker is slid to a clear spot (bot/remote paths
	# slide first; a blocked remote shot is ignored and the
	# turn clock decides).
	if CarromPhysics.placement_blocked(pieces, _striker["pos"]):
		_refresh_placement_block()
		Sfx.striker_slide_stop()
		if by_local and not _blocked_msg_shown:
			_blocked_msg_shown = true
			_show_message("Striker blocked — slide to a clear spot", 1.8)
		return
	Sfx.striker_slide_stop()
	# v9-match: the first-match tutorial teaches aiming but never
	# lets a shot go — a local stroke while it is up just cancels
	# the aim (the release handler hides the guide).
	if _tutorial_active and by_local:
		return
	# v9-match: a shot makes the start-of-match tooltips stale —
	# the queued sequence never shows after play has begun.
	_toast_queue.clear()
	# Dec 21: a shot never starts from mid-correction positions —
	# entry points GATE on the remote-state ease instead of
	# snapping it here (remote shot queues in _on_remote_shot /
	# _play_pending_remote_shot, local press gates in
	# _unhandled_input; the ease is only 0.2 s). Cancel a striker
	# glide in progress (a glide only runs on the remote turn,
	# so this is belt-and-braces).
	_cancel_striker_glide()
	_shooting_elapsed = 0.0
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
	# Dec 21 (user): the SHOOTER's own disc decides Force + SPIN —
	# mine on my turn, the bot's level disc on its turn (never my
	# disc). A remote replay carries both ("spd" + "spin") in the
	# shot message; an old sender without "spin" falls back to
	# that seat's claimed disc.
	var shooter_disc := striker_for_seat(int(rules_state.get("turn", local_seat)))
	if spd <= 0.0:
		spd = power * ShopData.max_speed(shooter_disc)
	var spin_f := spin_override
	if spin_f <= 0.0:
		spin_f = ShopData.spin_factor(shooter_disc)
	_striker["spin"] = spin_f
	# Dec 17 powers fire here. Only a LOCALLY-decided stroke adjusts
	# its speed (local player or bot): a remote replay already carries
	# the shooter's true "spd", so applying Force/Freeze again would
	# double-count. Magnet/shield/freeze-arm are state, set for every
	# stroke from whoever armed them (mine, or the peer's via "pwr").
	var shooter_seat: int = int(rules_state["turn"])
	_shot_power = ""
	_magnet_shot = false
	if by_local and _power_armed:
		_shot_power = _power_id
		_power_armed = false
		match _power_id:
			"force":
				spd *= ShopData.FORCE_FACTOR
			"magnet":
				_magnet_shot = true
				_magnet_colour = CarromRules.own_color(rules_state, shooter_seat)
			"freeze":
				# The NEXT rival seat to shoot is frozen (skips my
				# partner in 4p; in 2p simply the opponent).
				_freeze_seat = (shooter_seat + 1) % player_count
			"shield":
				_shield_seat = shooter_seat
	if _freeze_seat == shooter_seat:
		if speed_override <= 0.0:
			spd *= ShopData.FREEZE_FACTOR
		_freeze_seat = -1
		_show_message("FROZEN — striker 30% slower this turn", 2.0)
	_pending_impulse = CarromPhysics.clamp_speed(dir * spd)
	_has_pending_impulse = true
	board_view.interp_active = true
	_shot_pocketed.clear()
	_shot_striker_pocketed = false
	_shot_start_pos.clear()
	for i in range(pieces.size()):
		_shot_start_pos[i] = pieces[i]["pos"]
	_prev_striker_vel = _pending_impulse
	Sfx.click(power, (_striker["pos"] as Vector2).x)
	if Save.vibration_on and not _catching_up:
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
		_last_shot_ref_seq = _shot_seq
		_last_shot_ref_seat = local_seat
		net.send_shot({"sx": _striker["pos"].x, "sy": _striker["pos"].y, "seat": int(rules_state["turn"]), "dx": dir.x, "dy": dir.y, "power": power, "spd": spd, "spin": spin_f, "seq": _shot_seq, "pwr": _shot_power})

func _physics_process(delta: float) -> void:
	if phase != "shooting":
		return
	# Dec 17: apply the queued shot impulse on the physics tick.
	if _has_pending_impulse:
		_has_pending_impulse = false
		_striker["vel"] = _pending_impulse
		_pending_impulse = Vector2.ZERO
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
		# Dec 17 Magnet: the shooter's own coins within reach of a
		# pocket lean in — a gentle pull, own colour only, never the
		# queen/striker/opponent coins, only while this stroke rolls.
		if _magnet_shot:
			var pockets := CarromPhysics.pocket_centers()
			for mp in pieces:
				if not bool(mp["active"]) or String(mp["kind"]) != _magnet_colour:
					continue
				for pc in pockets:
					var to_p: Vector2 = pc - (mp["pos"] as Vector2)
					var dist := to_p.length()
					if dist > 1.0 and dist <= ShopData.MAGNET_RADIUS and (mp["vel"] as Vector2).length() < 340.0:
						var nv: Vector2 = (mp["vel"] as Vector2) + to_p / dist * ShopData.MAGNET_ACCEL * CarromPhysics.FIXED_DT
						# Floor the lean speed: one step's pull alone is
						# under the physics MIN_SPEED and would be zeroed
						# every step, so a still coin would never move.
						if nv.length() < 80.0:
							nv = to_p / dist * 80.0
						mp["vel"] = nv
						break
		var phys_events: Array = []
		var hit := CarromPhysics.step(pieces, CarromPhysics.FIXED_DT, phys_events)
		for p in hit:
			_on_piece_pocketed(p)
		# Dec 15 (user): REAL piece-hit sound at the actual
		# collision moment, loudness from the impact force.
		# Strongest hit per step only, so a break is a clack
		# cascade across steps, not 20 sounds in one frame.
		# Dec 17 wooden hits: striker-on-coin is the bigger,
		# lower disc; coin-on-coin is smaller/higher; cushion
		# is the dull frame knock. Each force-scaled from the
		# real impact speed, strongest of each kind per step.
		var strongest := 0.0
		var strongest_striker := false
		var strongest_x := 360.0
		var wall_hit := 0.0
		var wall_x := 360.0
		for ev in phys_events:
			if String(ev["type"]) == "collision":
				if float(ev["force"]) > strongest:
					strongest = float(ev["force"])
					strongest_striker = bool(ev.get("striker", false))
					strongest_x = float(ev.get("x", 360.0))
			elif float(ev["force"]) > wall_hit:
				wall_hit = float(ev["force"])
				wall_x = float(ev.get("x", 360.0))
		if strongest > 0.0:
			Sfx.piece_hit(clampf(strongest / 900.0, 0.05, 1.0),
				strongest_striker, strongest_x)
		if wall_hit > 90.0 and (strongest <= 0.0 or wall_hit > 260.0):
			Sfx.cushion(clampf(wall_hit / 900.0, 0.05, 1.0), wall_x)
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
		# Cushion sound comes from the physics wall event above
		# (force-scaled, every piece). The old striker velocity-
		# flip check here double-played it at fixed volume.
		_prev_striker_vel = _striker["vel"]
	# F8: capped above — drop whatever time is still banked so the
	# next frame does not re-pay it (the spiral-of-death remainder).
	if steps >= MAX_PHYSICS_STEPS:
		_accum = 0.0
	if CarromPhysics.all_stopped(pieces) and not _has_pending_impulse:
		board_view.interp_active = false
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
	board_view.spawn_puff(p["pos"], col, String(p["kind"]))
	# Dec 15 (user): the piece stays visible small in the pocket,
	# stacking on the ones already there (queen too).
	board_view.add_to_pocket(String(p["kind"]), int(p.get("pocket_idx", 0)))
	Sfx.pocket(String(p["kind"]), (p["pos"] as Vector2).x)
	if Save.vibration_on and not _catching_up:
		Input.vibrate_handheld(60)

func _free_spot_near(pos: Vector2) -> Vector2:
	# Dec 18 bigger coins (r 16): spots clear a full coin diameter.
	var step := CarromPhysics.COIN_R * 2.0 + 2.0
	var offsets := [Vector2.ZERO, Vector2(step, 0), Vector2(-step, 0), Vector2(0, step), Vector2(0, -step),
		Vector2(step, step), Vector2(-step, -step), Vector2(step, -step), Vector2(-step, step), Vector2(step * 2.0, 0), Vector2(-step * 2.0, 0)]
	for off in offsets:
		var off_v: Vector2 = off
		var cand: Vector2 = pos + off_v
		var ok := true
		for p in pieces:
			if p["active"] and cand.distance_to(p["pos"]) < CarromPhysics.COIN_R * 2.0 + 2.0:
				ok = false
				break
		if ok:
			return cand
	return pos + Vector2(102, 0)

## Due/penalty placing (Laws 78/84/89b): inside the outer circle,
## never covering the centre circle. Deterministic ring spots
## (outer radius ~70px on the 612px surface, coin r 16) so both
## phones place the returned coin identically.
func _due_spot() -> Vector2:
	for radius in [44.0, 56.0]:
		for i in range(12):
			var a := TAU * float(i) / 12.0 + 0.26
			var cand: Vector2 = CarromPhysics.BOARD_CENTER + Vector2(cos(a), sin(a)) * radius
			var ok := true
			for p in pieces:
				if p["active"] and cand.distance_to(p["pos"]) < CarromPhysics.COIN_R * 2.0 + 2.0:
					ok = false
					break
			if ok:
				return cand
	return CarromPhysics.BOARD_CENTER + Vector2(44, 0)

func _reactivate(kind: String, near: Vector2, any_kind: bool = false) -> void:
	# Dec 21 night: Freestyle foul/due returns must put a REAL
	# piece back even when the shooter pocketed only the other
	# colour (or the queen) — otherwise the count drops but the
	# board stays short and can empty with no winner. Prefer the
	# named kind, then any inactive piece.
	var fallback: Dictionary = {}
	for p in pieces:
		if not p["active"] and p["kind"] != "striker":
			if p["kind"] == kind:
				fallback = p
				break
			if any_kind and fallback.is_empty():
				fallback = p
	if fallback.is_empty():
		return
	fallback["active"] = true
	board_view.remove_from_pocket(String(fallback["kind"])) # returned piece leaves the pocket stack
	fallback["vel"] = Vector2.ZERO
	fallback["pos"] = _free_spot_near(near)

## Resolve one completed stroke. from_timeout = true when the turn timer
## expired with no shot taken — a timeout is NOT a shot (F11a/F4).
func _resolve_shot(from_timeout: bool = false) -> void:
	var kinds: Array = []
	for p in _shot_pocketed:
		kinds.append(p["kind"])
	# Break contact check: did the striker touch any coin? A turn
	# timeout never counts as a missed break — no shot was taken (F11a).
	var break_passed := false
	var break_retry := false
	var break_no_touch_striker := false
	if is_break and not from_timeout:
		var touched := false
		for i in range(pieces.size()):
			var p: Dictionary = pieces[i]
			if p["kind"] != "striker" and p["active"]:
				if (p["pos"] as Vector2).distance_to(_shot_start_pos.get(i, p["pos"])) > 3.0:
					touched = true
					break
		if not touched and kinds.is_empty() and not _shot_striker_pocketed:
			# Law 45a/b (Dec 16 night championship audit): a break
			# that touches nothing is NOT made — the SAME player
			# tries again, up to 3 attempts. Only after all 3 does
			# the right to break pass to the opponent (colours do
			# not change: breaker side stays light, opponent dark),
			# who gets their own 3 attempts, until a break is made.
			break_misses += 1
			if break_misses >= 3:
				break_misses = 0
				break_passed = true
				_show_message("3 break attempts missed — break passes to the opponent", 2.5)
			else:
				break_retry = true
				_show_message("Break touched nothing — try again (%d/3)" % break_misses, 2.0)
		else:
			# Law 45c: break striker pocketed touching nothing = lose
			# turn, no due (rules flag); the break is still not made,
			# so the opponent now attempts it. A touched break is
			# made (Law 44) and play continues normally.
			break_no_touch_striker = not touched and kinds.is_empty() and _shot_striker_pocketed
			if not break_no_touch_striker:
				is_break = false
			break_misses = 0
	var shooter: int = rules_state["turn"]
	# Shield guards ONLY the cover stroke: queen already pending for
	# this shooter before the stroke. Arming it before pocketing the
	# queen keeps it ready for the cover; it is spent by that cover
	# stroke (covered or shielded; a disc foul spends it too —
	# Dec 18 rule: no extra chance after pocketing your disc).
	var queen_pending_before := String(rules_state.get("queen", "")) == "pending" and int(rules_state.get("queen_owner", -1)) == int(rules_state["turn"])
	var shield_now := _shield_seat == int(rules_state["turn"]) and queen_pending_before and not from_timeout
	var res: Dictionary = CarromRules.resolve_shot(rules_state, kinds, _shot_striker_pocketed, break_no_touch_striker, shield_now)
	if shield_now:
		_shield_seat = -1
	_time_power_turn = false
	_magnet_shot = false
	_shot_power = ""
	_refresh_power_button()
	_apply_events(res["events"], shooter)
	if break_no_touch_striker:
		_show_message("Break: striker pocketed, touched nothing — no due, turn passes.", 2.5)
	_update_hud()
	_shot_counter += 1
	if not bool(rules_state["over"]):
		_maybe_bot_reaction(shooter, kinds)
	if bool(rules_state["over"]):
		# Game decided here — a queued snapshot/turn must not
		# flip the board behind the result page.
		_pending_remote_state = {}
		_pending_turn_message = {}
		_show_result()
		return
	if break_retry:
		# Law 45a: same player breaks again — undo the turn pass.
		rules_state["turn"] = shooter
	if break_passed:
		# Law 45b: the right to break passes to the next seat.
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
	# Dec 21 order: settle -> snapshot ease -> queued turn (the
	# turn's time_left applies exactly as sent, after the
	# snapshot's full-clock reset). _applying_pending_sync stops
	# the snapshot playing a queued remote shot before the turn.
	_shooting_elapsed = 0.0
	_applying_pending_sync = true
	_apply_pending_remote_state()
	_apply_pending_turn_message()
	_applying_pending_sync = false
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
				# No pocket sound here: _on_piece_pocketed already
				# played the real fall when she dropped.
				if Save.vibration_on and not _catching_up:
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
				if String(e.get("reason", "")) == "due":
					_show_message("Queen while a due is owed — back to the centre.", 2.5)
				else:
					_show_message("Queen too early — back to the centre.", 2.5)
				_reactivate("queen", CarromPhysics.BOARD_CENTER)
			"queen_returned":
				# v9-match: the cover FAILED — say so plainly, to the
				# shooter. (The old "Queen NOT covered" line never
				# said whose cover it was.)
				if String(e.get("reason", "")) == "striker":
					_show_message("Queen + disc pocketed — queen back to the centre, turn passes.", 2.5)
				elif shooter == local_seat:
					_show_message("You were unable to cover Red", 2.5)
				else:
					_show_message("%s could not cover the Red" % opponent_name, 2.5)
				if shooter == local_seat:
					_my_queen_pending = false
				_reactivate("queen", CarromPhysics.BOARD_CENTER)
			"queen_shielded":
				_shield_seat = -1
				_show_message("SHIELD held the queen — cover her with this shot!", 2.5)
				if shooter == local_seat:
					_my_queen_pending = true
			"foul_striker":
				_show_message("FOUL! Disc pocketed — one piece returns, turn passes.", 2.5)
				Sfx.foul()
			"coins_returned":
				for i in range(int(e["count"])):
					_reactivate(own, _due_spot(), _is_freestyle())
				_show_message("%d coin(s) returned (foul)." % int(e["count"]), 2.0)
			"due_paid":
				_reactivate(own, _due_spot(), _is_freestyle())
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
	return {"pieces": arr, "rules": rules_state.duplicate(true), "is_break": is_break, "break_misses": break_misses,
		"turn_time_max": turn_time_max, "seq": _state_seq,
		"shot_seq": _last_shot_ref_seq, "shot_seat": _last_shot_ref_seat,
		"pwr_freeze_seat": _freeze_seat, "pwr_shield_seat": _shield_seat}

## v8.4: broadcast the current turn from the authority. Only the
## authority sends these; the peer applies them in _on_turn_message.
func _send_turn_message(reason: String) -> void:
	if net == null:
		return
	_turn_seq += 1
	net.send_turn({"turn": int(rules_state["turn"]), "time_left": turn_time_left,
		"time_max": turn_time_max, "seq": _turn_seq, "reason": reason,
		"shot_seq": _last_shot_ref_seq, "shot_seat": _last_shot_ref_seat})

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

## Dec 21 shooter-seq tie-in: true when a state/turn payload
## settles a shot OLDER than one already started here (its
## shot_seq is behind the known seq for that shooter) — a stale
## replay must never rewind the board/turn. Payloads without a
## shot ref (older build, match start, timeout) never drop.
## shot_seat travels in the SENDER's frame (see _serialize_state).
func _shot_ref_stale(data: Dictionary) -> bool:
	var shot_seq := int(data.get("shot_seq", -1))
	if shot_seq < 0:
		return false
	var shot_seat := int(data.get("shot_seat", -1))
	var known := -1
	if shot_seat >= 0 and _translate_remote_seat(shot_seat) == local_seat:
		known = _shot_seq # the shooter was me
	elif player_count == 4 and shot_seat >= 0:
		known = int(_last_shot_seq.get(shot_seat, -1))
	else:
		# 2p: one opponent — their latest shot seq, whatever
		# real-seat key the transport stamped it with.
		for v in _last_shot_seq.values():
			known = maxi(known, int(v))
	return shot_seq < known

func _on_turn_message(data: Dictionary, from_queue: bool = false) -> void:
	if mode != "online" or _is_turn_authority():
		return
	if not from_queue:
		if _seq_seen(_last_turn_seq, int(data.get("from_seat", -1)), int(data.get("seq", -1))):
			return
		if _shot_ref_stale(data):
			return
		# Dec 21 (user two-phone VS): the authority's turn used to
		# land WHILE this phone was still animating the shot —
		# turn flipped and the striker snapped to the next
		# baseline with the disc still tipping into a pocket.
		# Queue it (highest seq kept) and apply it in
		# _resolve_shot once the board has settled, after the
		# queued state snapshot's ease has started.
		if phase == "shooting" or phase == "settling":
			if _pending_turn_message.is_empty() \
					or int(data.get("seq", -1)) \
					>= int(_pending_turn_message.get("seq", -1)):
				_pending_turn_message = data.duplicate()
			return
	_apply_turn_message(data, from_queue)

## Apply one authority turn broadcast now (board free). Queued
## turns glide the striker to the baseline (smooth) instead of
## snapping it there at the end of the settle.
func _apply_turn_message(data: Dictionary, smooth: bool = false) -> void:
	# The turn travels in the SENDER's frame — translate it (2p
	# frames are mirrored; see _translate_remote_rules).
	rules_state["turn"] = _translate_remote_seat(int(data.get("turn", int(rules_state.get("turn", 0)))))
	turn_time_max = float(data.get("time_max", TURN_TIME_SECONDS))
	# Queued turns apply time_left exactly as sent — the clock
	# the authority fixed, not a fresh full turn.
	turn_time_left = float(data.get("time_left", turn_time_max))
	_remote_shot_in_flight = false
	_place_striker_for_turn(smooth)
	_update_hud()
	_play_pending_remote_shot()

## Dec 21: apply the turn queued mid-shot (see _on_turn_message).
## Called from _resolve_shot after _apply_pending_remote_state.
func _apply_pending_turn_message() -> void:
	if _pending_turn_message.is_empty():
		return
	var msg := _pending_turn_message
	_pending_turn_message = {}
	_on_turn_message(msg, true)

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
	# Dec 21: a snapshot ease still running owns the piece
	# positions — queue the shot until it lands (0.2 s,
	# _tick_remote_sync plays it) instead of snapping the ease
	# in _shoot and firing from mid-correction positions.
	if not _remote_sync_targets.is_empty():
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
		target = CarromPhysics.baseline_pos(clampi(_translate_remote_seat(shooter_seat), 0, 3), player_count)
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
	# Dec 22: a blocked-spot remote shot is ignored (never
	# replayed); freeing _remote_shot_in_flight lets the turn
	# clock expire that turn instead of hanging the match.
	if CarromPhysics.placement_blocked(pieces, target):
		_remote_shot_in_flight = false
		_striker["pos"] = target
		_refresh_placement_block()
		return
	_remote_aim_active = false
	_striker["pos"] = target
	# v8.5: the shot replaces the live aim picture — the guide goes
	# away the moment the stroke starts (same as the local release).
	board_view.aim_visible = false
	board_view.pocket_glow = -1
	# v8.5: the direction travels in the SENDER's frame — mirror it
	# (2p online), so a shot aimed "up" from their bottom plays
	# "down" from the top here.
	# Dec31: powers visible ONLY to owner — peer effect syncs silently, no Rival message. Peer power rides shot ("pwr") so
	# both phones resolve the same stroke — Magnet pulls in the
	# replay, Shield guards their cover in the rules, Freeze lands
	# on MY next turn. Force already rides in "spd".
	var peer_pwr := String(data.get("pwr", ""))
	var peer_seat: int = int(rules_state["turn"])
	if peer_pwr == "magnet":
		_magnet_shot = true
		_magnet_colour = CarromRules.own_color(rules_state, peer_seat)
	elif peer_pwr == "shield":
		_shield_seat = peer_seat
	elif peer_pwr == "freeze":
		_freeze_seat = local_seat
	# force/precision: silent, owner-only visible
	_last_shot_ref_seq = int(data.get("seq", -1))
	_last_shot_ref_seat = peer_seat
	_shoot(_mirror_remote_dir(Vector2(float(data["dx"]), float(data["dy"]))), float(data["power"]), false, float(data.get("spd", -1.0)), float(data.get("spin", -1.0)))
	# _shoot resets _magnet_shot for a local arm; restore the peer's.
	if peer_pwr == "magnet":
		_magnet_shot = true
		_magnet_colour = CarromRules.own_color(rules_state, peer_seat)

## Play a remote shot that arrived while the board was settling (see
## _on_remote_shot). Called at the end of _resolve_shot, once the
## board is back in "place".
## v8.4: a shot whose turn is still ours is KEPT queued (a resync
## was already requested when it arrived) — the old code cleared the
## slot first and then returned, silently dropping it.
func _play_pending_remote_shot() -> void:
	if _pending_remote_shot.is_empty():
		return
	# Dec 21: never start while a snapshot ease is running or
	# while _resolve_shot is mid settle->snapshot->turn — the
	# ease finish / the queued turn plays it next.
	if _applying_pending_sync or not _remote_sync_targets.is_empty():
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
	# Dec 17 Time power: the shooter bought +10 s — adopt their longer
	# clock so the authority never expires that turn early.
	var ptime := float(data.get("ptime", 0.0))
	if ptime > turn_time_left:
		turn_time_left = ptime
		turn_time_max = maxf(turn_time_max, ptime)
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
		net.send_aim({"sx": pos.x, "sy": pos.y, "dx": dir.x, "dy": dir.y, "power": power, "aiming": aiming, "ptime": turn_time_left if _time_power_turn else 0.0})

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

func _on_remote_state(data: Dictionary, from_queue: bool = false) -> void:
	if not from_queue:
		# v8.4: stale/duplicate snapshots (same seq from the same
		# sender) are ignored — a replayed snapshot must never
		# rewind the board. Dec 21: checked BEFORE queueing (and
		# the shooter-seq tie-in with it), so a stale snapshot
		# can never overwrite a fresher queued one; the queued
		# apply bypasses both (already vetted on receipt).
		if mode == "online" and _seq_seen(_last_state_seq, int(data.get("from_seat", -1)), int(data.get("seq", -1))):
			return
		if mode == "online" and _shot_ref_stale(data):
			return
		if phase == "shooting" or phase == "settling":
			# v8.4: a snapshot that arrives mid-shot is QUEUED,
			# not dropped — _resolve_shot applies it once the
			# board is free (highest seq kept).
			if _pending_remote_state.is_empty() \
					or int(data.get("seq", -1)) \
					>= int(_pending_remote_state.get("seq", -1)):
				_pending_remote_state = data.duplicate()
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
	break_misses = int(data.get("break_misses", 0))
	for i in range(mini(data["pieces"].size(), pieces.size())):
		var sp: Dictionary = data["pieces"][i]
		(pieces[i] as Dictionary)["active"] = bool(sp["active"])
	_place_striker_for_turn()
	# v8.4: the timer comes from the AUTHORITY's snapshot when it
	# carries one (fixed 25 s online) — never the local striker's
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
	_on_remote_state(st, true)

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
		# Dec 21: a remote shot gated on this ease plays now.
		_play_pending_remote_shot()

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

## Dec 21 settle failsafe: a shot still rolling after
## SHOOTING_FAILSAFE_S (rim oscillation, a piece creeping on a
## pocket lip) force-settles — velocities zeroed, the normal
## resolve runs, and any queued state snapshot / authority turn
## applies through it. The board can never hang mid-shot.
func _tick_shooting_failsafe(delta: float) -> void:
	if phase != "shooting" or result_shown:
		return
	_shooting_elapsed += delta
	if _shooting_elapsed < SHOOTING_FAILSAFE_S:
		return
	for pc in pieces:
		(pc as Dictionary)["vel"] = Vector2.ZERO
	_has_pending_impulse = false
	_pending_impulse = Vector2.ZERO
	if board_view != null:
		board_view.interp_active = false
	phase = "settling"
	_resolve_shot()

## Dec 21: feed the royal turn timer from the one clock
## (turn_time_left/max — authority-synced online, striker Time
## solo). Dec 21 night (user): the countdown shows to BOTH
## players in EVERY match — mine visible to the opponent and
## the opponent's visible to me, counting down and ending on
## every turn, synced 2P/4P, online/bot/freestyle. So the
## bot's turn ticks and shows undimmed exactly like mine;
## dimmed only while a shot rolls (clock frozen for both).
## The widget redraws only on a real change, so calling this
## every frame is cheap.
func _refresh_turn_timer() -> void:
	if _turn_timer == null or rules_state.is_empty():
		return
	var dim := phase == "shooting" or phase == "settling"
	_turn_timer.set_state(turn_time_left, turn_time_max, dim)

## Dec 21: timer pill sits top-left, centred on the YOUR TURN
## pill's height (2p and 4p pill bands differ; the 2p->4p HUD
## conversion moves both together).
func _position_turn_timer() -> void:
	if _turn_timer == null or _turn_pill == null:
		return
	var pill_mid := (_turn_pill.offset_top + _turn_pill.offset_bottom) * 0.5
	_turn_timer.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_turn_timer.offset_left = 8
	_turn_timer.offset_right = 112
	_turn_timer.offset_top = pill_mid - 22
	_turn_timer.offset_bottom = pill_mid + 22

func _process(delta: float) -> void:
	_tick_shooting_failsafe(delta) # Dec 21: never hang mid-shot
	_refresh_turn_timer() # Dec 21: royal timer (redraws on change)
	# v8 motion: the remote-state ease and the striker glide run on
	# the render clock, never on the physics sim.
	_tick_remote_sync(delta)
	_tick_striker_glide(delta)
	# v9-match: the opponent's live aim eases toward its target here
	# too (never a snap on receipt).
	_tick_remote_aim(delta)
	_tick_slide_sound(delta) # Dec 22: blocked ring + slide rub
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
	# Power bar fill/colour are set directly from the pull in
	# _set_power_bar (Dec 16) — no easing, so the fill he sees is
	# the pull he has, never a lagging fraction behind his finger.
	if phase == "place" and not result_shown:
		# Turn timer (Dec 21 night, user: BOTH players, EVERY
		# match — solo/tour bot turn ticks and can time out
		# exactly like mine; both seats online; 2P/4P/freestyle
		# share this same clock).
		# v8.4: online, ONLY the authority runs the deciding timer.
		# The other phone counts its DISPLAY timer down (never below
		# 0, never deciding) and freezes it while a remote shot is in
		# flight, so it cannot time out a player who already shot.
		# v9-match: the tutorial freezes the clock and the bot — the
		# player learns the controls with no timer pressure and no
		# bot shooting over the lesson. Every branch below carries
		# the not _tutorial_active condition for that reason.
		if _is_local_ai_mode() and not _tutorial_active:
			# Bot/partner seats included: their countdown runs
			# in front of the player and ends the turn at 0
			# (_tick_timer resolves the empty stroke; the AI
			# plan is reset there so no stale shot fires).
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

## Jan 1 (user): stamp the wall clock when the app leaves the
## screen mid-match (power button, home, another app); on return,
## replay the elapsed time through the match (see
## _catch_up_after_background). Focus-out also fires for system
## sheets/ads — a short absence just deducts its seconds, which
## is exactly what the other players experienced too.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED \
			or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if _backgrounded_at_unix <= 0.0 and not result_shown \
				and phase != "over" and not rules_state.is_empty():
			_backgrounded_at_unix = Time.get_unix_time_from_system()
	elif what == NOTIFICATION_APPLICATION_RESUMED \
			or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		if _backgrounded_at_unix > 0.0:
			var elapsed := Time.get_unix_time_from_system() - _backgrounded_at_unix
			_backgrounded_at_unix = 0.0
			if elapsed >= 0.5:
				# Deferred: let queued net messages / the resume
				# frame land first, then settle the clock.
				_catch_up_after_background.call_deferred(elapsed)

## Jan 1 (user): the match kept running while this phone was
## off/backgrounded — settle it now. Every seat's clock ran:
## a seat that never shot times out and the turn skips to the
## next player; local bots actually play their turns (plan +
## physics settled synchronously, muted); the local player's
## own turns skip the same way. Runs until the elapsed time is
## consumed or the match ends — coming back two hours later
## finds a finished match, never a frozen one. Online, only
## the authority settles turns (the other phone's display clock
## just deducts; the authority's turn/result messages sync it).
func _catch_up_after_background(elapsed: float) -> void:
	if _catching_up or result_shown or phase == "over" \
			or rules_state.is_empty() or _tutorial_active:
		return
	if mode == "online" and not _is_turn_authority() and _any_real_shot:
		_tick_display_timer(elapsed)
		return
	_catching_up = true
	var bus := AudioServer.get_bus_index("Master")
	var was_muted := AudioServer.is_bus_mute(bus) if bus >= 0 else false
	if bus >= 0:
		AudioServer.set_bus_mute(bus, true)
	var remaining := elapsed
	var guard := 0
	while remaining > 0.01 and not result_shown and phase != "over" and guard < 600:
		guard += 1
		if phase == "shooting":
			# A stroke in flight when the screen went off settles
			# now, consuming its real flight time.
			var steps := 0
			while phase == "shooting" and steps < 1800:
				steps += 1
				_physics_process(CarromPhysics.FIXED_DT)
				remaining -= CarromPhysics.FIXED_DT
			continue
		if phase != "place":
			break
		var turn := int(rules_state["turn"])
		if _is_local_ai_mode() and turn != local_seat:
			# Bot seat: it played while he was away. Plan if
			# needed, then consume its human timeline.
			if _ai_stage == 0:
				_run_ai(0.0)
			var plan_left := maxf(0.0, float(_ai_plan.get("total", 0.0)) - _ai_t)
			if plan_left > turn_time_left:
				# The bot's own clock ran out before its plan
				# finished — its turn skips like anyone's.
				remaining -= turn_time_left
				_tick_timer(turn_time_left + 0.01)
			elif remaining < plan_left:
				turn_time_left -= remaining
				_run_ai(remaining)
				remaining = 0.0
			else:
				remaining -= plan_left
				turn_time_left -= plan_left
				_run_ai(plan_left + 0.01) # fires the shot
		elif remaining < turn_time_left:
			turn_time_left -= remaining
			remaining = 0.0
		else:
			# This seat never shot: time out, skip to the next.
			remaining -= turn_time_left
			_tick_timer(turn_time_left + 0.01)
	if bus >= 0:
		AudioServer.set_bus_mute(bus, was_muted)
	_catching_up = false
	_refresh_turn_timer()
	_update_hud()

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
		# Dec 21 night: a bot whose clock ran out drops its
		# planned shot — the next bot turn plans fresh.
		_ai_stage = 0
		_ai_plan = {}
		_ai_shot = {}
		_shot_pocketed.clear()
		_shot_striker_pocketed = false
		phase = "settling"
		_resolve_shot(true)

## Dec 18 (4-player matchmaking fallback), Dec 19 seat sides:
## CarromAI geometry is written for the TOP baseline. A bot on
## any other side plays the SAME shot choice in a rotated frame
## — pieces rotated so its baseline becomes the top, then the
## chosen striker spot + direction rotated back. Pure coordinate
## change: shot choice, difficulty and human timeline are
## identical on every seat. 4p seats go round the board (0
## bottom, 1 right, 2 top, 3 left — physics.seat_side); the 2p
## bot is the top seat (1) and needs no rotation.
static func _ai_frame_side(seat: int, player_count: int) -> String:
	return CarromPhysics.seat_side(seat, player_count)

static func ai_frame_point(seat: int, pos: Vector2, player_count: int = 4) -> Vector2:
	var d := pos - CarromPhysics.BOARD_CENTER
	match _ai_frame_side(seat, player_count):
		"left": # left -> top
			return CarromPhysics.BOARD_CENTER + Vector2(-d.y, d.x)
		"right": # right -> top
			return CarromPhysics.BOARD_CENTER + Vector2(d.y, -d.x)
		"bottom": # bottom -> top (180)
			return CarromPhysics.BOARD_CENTER - d
		_:
			return pos

static func ai_frame_dir(seat: int, dir: Vector2, player_count: int = 4) -> Vector2:
	match _ai_frame_side(seat, player_count):
		"left":
			return Vector2(-dir.y, dir.x)
		"right":
			return Vector2(dir.y, -dir.x)
		"bottom":
			return -dir
		_:
			return dir

## Inverse of ai_frame_point/dir: a top-frame point/direction back
## onto the seat's own baseline.
static func ai_unframe_point(seat: int, pos: Vector2, player_count: int = 4) -> Vector2:
	var d := pos - CarromPhysics.BOARD_CENTER
	match _ai_frame_side(seat, player_count):
		"left":
			return CarromPhysics.BOARD_CENTER + Vector2(d.y, -d.x)
		"right":
			return CarromPhysics.BOARD_CENTER + Vector2(-d.y, d.x)
		"bottom":
			return CarromPhysics.BOARD_CENTER - d
		_:
			return pos

static func ai_unframe_dir(seat: int, dir: Vector2, player_count: int = 4) -> Vector2:
	match _ai_frame_side(seat, player_count):
		"left":
			return Vector2(dir.y, -dir.x)
		"right":
			return Vector2(-dir.y, dir.x)
		"bottom":
			return -dir
		_:
			return dir

func _run_ai(delta: float) -> void:
	if _ai_stage == 0:
		# Roll this shot + its human timeline once, then play it.
		# Matchmaking/tour bots carry a real level: error fine-scales
		# inside the tier by level (Dec 17). Direct BOT = tier only.
		# Dec 18: in a 4-player fallback each seat is its own bot —
		# own level, own difficulty, own baseline (rotated frame).
		_ai_seat = int(rules_state["turn"])
		var seat_diff := difficulty
		var bot_level := opponent_level if (opponent_is_matchmaking_bot or mode == "tour") else -1
		# Dec 22 (user): the bot's disc + first-5 onboarding state
		# ride in its identity; both shape the shot error so skill
		# matches the shown level/disc (or is very easy early on).
		var disc_tier := int(opponent_identity.get("disc_tier", -1))
		var onboarding := bool(opponent_identity.get("onboarding_easy", false))
		if player_count == 4 and bot_seats.has(_ai_seat):
			var who: Dictionary = bot_seats[_ai_seat]
			seat_diff = int(who.get("difficulty", difficulty))
			bot_level = int(who.get("level", bot_level))
			disc_tier = int(who.get("disc_tier", -1))
			onboarding = bool(who.get("onboarding_easy", false))
		var own := CarromRules.own_color(rules_state, _ai_seat)
		var frame_pieces: Array = pieces
		var ai_framed := _ai_frame_side(_ai_seat, player_count) != "top"
		if ai_framed:
			frame_pieces = []
			for pc in pieces:
				var copy: Dictionary = (pc as Dictionary).duplicate()
				copy["pos"] = ai_frame_point(_ai_seat, pc["pos"], player_count)
				frame_pieces.append(copy)
		_ai_shot = CarromAI.choose_shot(frame_pieces, own, seat_diff, rules_state, is_break, _ai_seat, bot_level, disc_tier, onboarding)
		# The plan slides along the top-frame x; the real striker
		# spot/direction are unframed when the pose is applied.
		var start_frame := ai_frame_point(_ai_seat, _striker["pos"], player_count)
		_ai_plan = CarromAI.human_plan(_ai_shot, seat_diff, start_frame.x)
		_ai_t = 0.0
		_ai_stage = 1
		return
	_ai_t += delta
	var pose := CarromAI.human_pose(_ai_plan, _ai_t)
	_striker["pos"] = ai_unframe_point(_ai_seat,
		Vector2(float(pose["x"]), CarromPhysics.baseline_y(1)), player_count) \
		if _ai_frame_side(_ai_seat, player_count) != "top" else Vector2(float(pose["x"]), _striker["pos"].y)
	# The bot searches like a person (Dec 17): thinks, slides the
	# striker around considering spots, pauses, slides to the final
	# spot with a small overshoot. Dec 18 (user): while the disc is
	# moving side to side there are NO aim dots/arrow — the guide
	# (same arrow + dots the player sees) shows only once the disc
	# has settled at the aiming point, briefly, while the pull
	# builds and the last small correction lands, then the shot.
	# Never instant aim, never fixed timing — after the 10 s
	# matchmaking wait nothing here should read as a bot.
	# _shoot clears the guide the moment the stroke starts.
	if bool(pose.get("guide_visible", false)):
		var frame_dir: Vector2 = (_ai_shot["dir"] as Vector2).rotated(deg_to_rad(float(pose["angle_offset_deg"])))
		var bdir := ai_unframe_dir(_ai_seat, frame_dir, player_count)
		board_view.aim_visible = true
		board_view.aim_from = _striker["pos"]
		board_view.aim_dir = bdir
		board_view.aim_power = float(_ai_shot["power"]) * float(pose["power_frac"])
		board_view.aim_assist = false
		# Pocket glow only once really lined up, like a player's.
		board_view.pocket_glow = _lined_up_pocket(bdir) if absf(float(pose["angle_offset_deg"])) < 1.5 else -1
	else:
		board_view.aim_visible = false
		board_view.pocket_glow = -1
	if bool(pose["done"]):
		_ai_stage = 0
		_ai_plan = {}
		_striker["pos"] = ai_unframe_point(_ai_seat,
			Vector2(float(_ai_shot["striker_x"]), CarromPhysics.baseline_y(1)), player_count) \
			if _ai_frame_side(_ai_seat, player_count) != "top" else Vector2(float(_ai_shot["striker_x"]), _striker["pos"].y)
		# Dec 22: the bot obeys the placement block too — if its
		# chosen spot is blocked it slides to the nearest clear
		# spot on its own baseline first, never shoots blocked.
		if CarromPhysics.placement_blocked(pieces, _striker["pos"]):
			_striker["pos"] = CarromPhysics.nearest_clear_baseline_pos(
				pieces, _striker["pos"],
				CarromPhysics.baseline_axis(_ai_seat, player_count))
			_refresh_placement_block()
		_shoot(ai_unframe_dir(_ai_seat, _ai_shot["dir"], player_count), _ai_shot["power"], false)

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
	_hide_match_hud() # Dec 17: clean result page, no match HUD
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

var _score_hold_done := false
var _final_score_panel: PanelContainer = null

## Dec 31 (user): when the match ends, stay on the finished board
## (pieces where they lie) and show BOTH players' scores in the
## centre of the board for 2 seconds, THEN leave to the result
## page. Scores use the same shared rules_state formula as the
## live HUD (coins pocketed + points), so both phones agree.
func _show_final_scores_centre() -> void:
	if _final_score_panel != null and is_instance_valid(_final_score_panel):
		return
	var my_team := CarromRules.team_of(rules_state, local_seat)
	var opp_seat := (local_seat + 1) % maxi(player_count, 2)
	var pocketed: Array = rules_state.get("pocketed", [0, 0])
	var my_coins := int(pocketed[my_team]) if pocketed.size() > my_team else 0
	var opp_coins := int(pocketed[1 - my_team]) if pocketed.size() > 1 - my_team else 0
	var coin_word := "pieces" if _is_freestyle() else "coins"
	var my_name := Save.player_name if player_count != 4 else "Your Team"
	var opp_name := opponent_name if player_count != 4 else "Opponents"
	var panel := PanelContainer.new()
	panel.name = "FinalScoreCentre"
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.16, 0.02, 0.05, 0.94)
	style.border_color = UiKit.GOLD
	style.set_border_width_all(4)
	style.set_corner_radius_all(28)
	style.set_content_margin_all(28)
	panel.add_theme_stylebox_override("panel", style)
	panel.custom_minimum_size = Vector2(580, 250)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var centre := _to_screen_pos(CarromPhysics.BOARD_CENTER)
	panel.position = centre - Vector2(290, 125)
	panel.size = Vector2(580, 250)
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 10)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(box)
	var title := Label.new()
	title.text = "FINAL SCORE"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	box.add_child(title)
	var line := Label.new()
	line.text = "%s   %d %s · %d pts\n%s   %d %s · %d pts" % [
		my_name, my_coins, coin_word, MatchPoints.points_for_seat(rules_state, local_seat),
		opp_name, opp_coins, coin_word, MatchPoints.points_for_seat(rules_state, opp_seat)]
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.add_theme_font_size_override("font_size", 32)
	line.add_theme_color_override("font_color", Color.WHITE)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(line)
	_hud.add_child(panel)
	_final_score_panel = panel

func _show_result() -> void:
	if result_shown:
		return
	# Dec 31 (user): EVERY finished match (win, loss or draw) holds
	# the finished board for 2 seconds with both scores shown in
	# the board centre, then leaves to the result page. A match
	# that never started (online, no real shot) cancels at once —
	# there is no score to show. result_shown blocks duplicates
	# during the hold; the timer re-enters once.
	if not _score_hold_done and not (mode == "online" and not _any_real_shot):
		_score_hold_done = true
		result_shown = true
		phase = "over"
		# The match is finished and the stake settled NOW, not
		# after the hold — clear the unsettled record and take
		# the HUD/banner down at once (board + pieces stay
		# visible for the hold; a kill during the hold must not
		# refund a settled stake at next launch).
		Save.pending_stake = 0
		_hide_match_banner()
		_hide_match_hud()
		_show_final_scores_centre()
		get_tree().create_timer(2.0).timeout.connect(func() -> void:
			if is_instance_valid(self):
				if _final_score_panel != null and is_instance_valid(_final_score_panel):
					_final_score_panel.queue_free()
				_final_score_panel = null
				result_shown = false
				_show_result())
		return
	# v10.1 match banner: the result screen is up — the banner
	# comes down (it must never sit over the result popup).
	_hide_match_banner()
	_hide_match_hud() # Dec 17: clean result page, no match HUD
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
		# Dec 18: a World Tour stage win counts whoever filled the
		# other seat after the 10 s search — a real player (mode
		# online) or the disguised bot (mode tour + matchmaking
		# identity). Stage unlocks must never stall on that.
		if tour_stage_id != "":
			Save.tour_wins += 1
			TourStages.record_stage_win(tour_stage_id)
		elif mode == "tour" and not opponent_is_matchmaking_bot:
			Save.tour_wins += 1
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
	# pocketed + 25 for a covered queen + 50 win bonus. Points are
	# paid wherever the match shows as online (real online AND the
	# matchmaking bot). Dec 17 (user 08:47): XP follows the same
	# line (_earns_xp = _shows_as_online) — real online and the
	# matchmaking bot both earn base + win/queen + points XP and
	# level progress; only direct Bot/Freestyle earn 0 XP
	# (Dec 18: World Tour searches like matchmaking, so it earns).
	var mp_earned := 0
	if _shows_as_online():
		mp_earned = MatchPoints.points_for_coins(_my_coins_pocketed, local_covered_queen, won)
		Save.match_points += mp_earned
		if is_draw:
			Save.online_draws += 1
	var xp_earned := 0
	if _earns_xp():
		xp_earned = Save.XP_PER_MATCH + (Save.XP_PER_WIN if won else 0) + (Save.XP_PER_QUEEN if local_covered_queen else 0) + mp_earned
	last_result_xp = xp_earned
	var new_level := Save.add_xp(xp_earned) if xp_earned > 0 else 0
	Save.add_coins(coins_earned)
	Save.matches_played += 1
	# Dec 22 (user): count completed BOT matches for the first-5
	# very-easy onboarding (disguised/tour/direct solo; a real
	# online match never counts). One per match, 4P included.
	if opponent_is_matchmaking_bot or mode == "tour" or mode == "solo":
		Save.bot_matches_played += 1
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
	# Dec 16 (user): the OLD purple/pink MATCH RESULT window (and
	# the old YOU LOST popup) must not appear anywhere — after a Bot
	# match or any match the player lands DIRECTLY on the already-
	# built Win page / proper Lose window (Main's WinLoseFlow),
	# with the result info carried over so everything stays visible.
	# No every-3rd interstitial here any more: closing that window
	# with X/HOME/CONTINUE always plays the long interstitial.
	# Dec 17: the Win/Lose line names the mode and the XP earned.
	# Bot/Freestyle/World Tour say why it is 0; a match shown as
	# online (real or matchmaking bot) shows Mode: Online and its
	# normal XP, name only, nothing revealing.
	var xp_text := "XP +%d" % xp_earned
	if xp_earned == 0 and not opponent_is_matchmaking_bot:
		xp_text += " — online matches only"
	var info_parts: Array = [_result_mode_label(), xp_text]
	if new_level > 0:
		info_parts.append("LEVEL UP! Lv %d" % new_level)
	if String(rules_state.get("lose_reason", "")) == "pieces_only_no_queen_cover":
		info_parts.append("Bot cleared pieces without covering the Red")
	elif String(rules_state.get("lose_reason", "")) == "last_coin_queen_on_board":
		info_parts.append("Last coin before the Red was covered")
	# Dec 19 (user): 4P win — name the pot and YOUR share on the Win
	# page, so the maths is plain: 4 x 500 = pot 2000, each winning
	# partner is credited 1000 (balance rises 500 net, the entry was
	# already paid at board open). Replaces the board-score part in
	# this case so the line keeps its length and never clips.
	if won and player_count == 4 and _is_staked_mode() and pot > 0:
		info_parts.append("Pot ◉%d, your share ◉%d" % [pot, my_share])
	elif winner >= 0:
		info_parts.append("Official board score %d" % CarromRules.board_score(rules_state, winner))
	if is_draw:
		info_parts.append("Draw — stake refunded")
	# Solo loss needs no extra part: "Mode: Practice" + entry fee
	# 0 on the Lose window already say no coins were lost, and the
	# longer line clipped at the window edge (Dec 17 eye check).
	last_result_info = "  •  ".join(info_parts)
	_exit_result_home()

## Dec 16 (user): the old purple/pink MATCH RESULT premium-win
## window is DELETED — a win lands directly on the built Win page
## (see _show_result). Its COLLECT/DOUBLE helpers below stay only
## for the held-pot bookkeeping (_collect_pot_if_pending etc.).

## v9-match: stage name for the win screen's shield badge.
## v10-tourpass: a tour match ON a stage shows that stage's name
## (with the pot, like the online line) — a tour match with no stage
## keeps the plain "World Tour".
func _stage_name() -> String:
	var pot := Stakes.pot_4p(stakes4) if player_count == 4 else your_stake + opp_stake
	if tour_stage_id != "":
		var stage: Dictionary = TourStages.stage_by_id(tour_stage_id)
		if not stage.is_empty():
			if pot > 0:
				return "%s  •  ◉ %d pot" % [String(stage.get("name", "World Tour")), pot]
			return String(stage.get("name", "World Tour"))
		return "World Tour"
	if mode == "tour" and not opponent_is_matchmaking_bot:
		return "World Tour" # stage-less plain tour board
	if _shows_as_online():
		if pot > 0:
			return "Online Match  •  ◉ %d pot" % pot
		return "Online Match"
	return "Practice Match"

## v9-match: mode label for the bottom of the win screen.
## v10 Disc Pool: the label names the game mode, so a Disc Pool win
## never reads as a Classic one.
## Dec 18: a staged World Tour match names its stage here too —
## opponent name only, never BOT, real or disguised alike.
func _mode_label_text() -> String:
	var gm := "Freestyle" if _is_freestyle() else ("Disc Pool" if _is_discpool() else "Classic")
	if tour_stage_id != "":
		var stage: Dictionary = TourStages.stage_by_id(tour_stage_id)
		if not stage.is_empty():
			return "Mode: World Tour — %s  •  %s  •  vs %s" % [String(stage.get("name", "World Tour")), gm, opponent_name]
		return "Mode: World Tour  •  %s  •  vs %s" % [gm, opponent_name]
	if mode == "tour" and not opponent_is_matchmaking_bot:
		return "Mode: World Tour  •  %s  •  vs %s" % [gm, opponent_name]
	if _shows_as_online():
		return "Mode: Online  •  %s  •  %d Players" % [gm, player_count]
	return "Mode: Practice  •  %s  •  vs %s" % [gm, opponent_name]

## v9-match: a gold avatar circle (initial) with a small badge riding
## on its top-right corner — a drawn chat bubble for the winner
## ("CHAT" marker; the 💬 emoji renders as tofu, see ChatBubbleIcon),
## green "+" add-friend for the opponent. v10-social: the opponent's
## badge is backed by a real "+ ADD FRIEND" button below it (2-player
## online only — see _show_result); the badge itself stays visual.
func _avatar_with_badge(initial: String, badge_text: String, badge_bg: Color, level: int = 1, world_rank: int = 0) -> Control:
	var wrap := Control.new()
	# Merge fix (2026-12-03): 64 px, not 76 — the v9 avatar row was
	# part of why the win popup overflowed 720x1280 (HOME cut off).
	wrap.custom_minimum_size = Vector2(64, 64)
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Dec 16 (user): round profile frame at this player's level
	# tier here too (was a plain gold disc).
	var av := _framed_avatar(initial, 52.0, {}, level, world_rank)
	var av_holder: Control = av[0]
	av_holder.position = Vector2(6, 6)
	av_holder.size = Vector2(52, 52)
	wrap.add_child(av_holder)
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
		last_result_credited = _pot_pending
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
		last_result_credited = doubled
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
		last_result_unconfirmed = true
		_show_message("Winnings held until the result is confirmed — they will be recovered at your next match.", 3.0)
	elif _pot_pending > 0 and not _pot_credited:
		# Dec 15 (user): the Win page rewards are tap-to-claim, so a
		# still-held pot is handed to Main's Win page UNPAID and the
		# coins pedestal credits exactly that amount on tap (leaving
		# the Win page claims it too). Save.pending_pot already holds
		# it, so a kill before claiming still recovers it next match.
		last_result_held = _pot_pending
	exit_to_home.emit()

func _exit_result_rematch() -> void:
	# v10.1 match banner: the old match is going — hide its banner
	# now, so the rematch's _ready is the one that shows it again
	# (main._clear frees this node before the new match is built).
	_hide_match_banner()
	if _pot_pending > 0 and mode == "online" and net != null and not _result_confirmed:
		last_result_unconfirmed = true
		_show_message("Winnings held until the result is confirmed — they will be recovered at your next match.", 3.0)
	else:
		# Rematch skips the Win page, so pay everything here: the
		# held pot plus the same small gem amount the Win page
		# would have shown (gems_for_pot), each exactly once.
		_collect_pot_if_pending()
		if last_result_won and not _gems_credited:
			_gems_credited = true
			var g := WinLoseFlow.gems_for_pot(last_result_pot)
			if g > 0:
				Save.add_gems(g)
	rematch_requested.emit()

# ---------------------------------------------------------------------- HUD

## Dec 14: profile photo inside the user's gold frame — used for
## both players at the top of the gameplay screen.
func _framed_avatar(initial: String, px: float, identity: Dictionary = {}, level: int = 1, world_rank: int = 0) -> Array:
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(px, px)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var disc := Panel.new()
	disc.name = "FramePhoto" # centred in the frame hole by overlay
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.35, 0.06, 0.10)
	sb.set_corner_radius_all(int(px * 0.5))
	disc.add_theme_stylebox_override("panel", sb)
	var pr := ProfileFrame.photo_rect(level, world_rank, Vector2(px, px))
	disc.position = pr.position
	disc.size = pr.size
	holder.add_child(disc)
	# Dec 17: cartoon icon / Google / uploaded photo inside the
	# supplied frame; initial only when no picture is known.
	var pic := TextureRect.new()
	pic.texture = RoyalUi.avatar_texture(String(identity.get("avatar_id", "")))
	pic.name = "FramePhoto"
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	pic.position = pr.position
	pic.size = pr.size
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.visible = pic.texture != null
	holder.add_child(pic)
	var lab := Label.new()
	lab.text = "" if pic.visible else initial
	lab.add_theme_font_override("font", RoyalUi.FONT)
	lab.add_theme_font_size_override("font_size", int(px * 0.36))
	lab.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lab.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lab.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.add_child(lab)
	var frame := TextureRect.new()
	frame.texture = ProfileFrame.texture_for(level, world_rank)
	frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	frame.stretch_mode = TextureRect.STRETCH_SCALE
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(frame)
	# Dec 16 (user): frame tier by THIS player's level (the bot
	# wears its own level's frame, name only). Flag stays on top.
	var overlay := ProfileFrame.apply(frame, holder, level, world_rank)
	if identity.has("flag_stripes"):
		# Small country flag beside the profile pic (user).
		RoyalUi.flag_badge(holder, Rect2(-4, px - 20, 34, 22),
			identity["flag_stripes"], bool(identity.get("flag_vertical", false)),
			String(identity.get("flag_kind", "")))
	return [holder, lab, overlay, pic]

## Dec 16 (user): tapping a profile pic in the match opens a
## SMALL centred window with that player's details — level, XP,
## matches played, wins, achievements — every line centred, with
## a close button (red X + CLOSE + tap outside). The match is NOT
## paused (online timer stays fair); the dim blocks board input
## while the window is open. My details are the real Save numbers.
## A bot persona (matchmaking fallback / BOT / tour) shows stats
## derived from its own XP + level, consistent for that persona.
## A real online opponent only shares name + level with us today,
## so the rest honestly reads "—" instead of invented numbers.
func _profile_tap_button(tap_name: String) -> Button:
	var tap := Button.new()
	tap.name = tap_name
	tap.flat = true
	tap.focus_mode = Control.FOCUS_NONE
	tap.set_anchors_preset(Control.PRESET_FULL_RECT)
	# Slightly bigger touch target than the pic itself.
	tap.offset_left = -10
	tap.offset_top = -10
	tap.offset_right = 10
	tap.offset_bottom = 10
	for state in ["normal", "hover", "pressed", "disabled"]:
		tap.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	tap.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return tap

func _make_avatar_tappable(holder: Control, who: String) -> void:
	var tap := _profile_tap_button(
		"ProfileTapOpp" if who == "opp" else "ProfileTapMe")
	tap.pressed.connect(func() -> void: _show_profile_popup(who))
	holder.add_child(tap)

## Dec 21 (user): 4p grid slot -> seat, the same mapping
## _update_hud fills the cells with: [me, partner, next
## opponent, other opponent]. Resolved at TAP time, so a HUD
## converted 2p->4p (_ensure_opp_rows) or a different local
## seat can never open the wrong player's window.
func _seat_for_slot4(slot: int) -> int:
	var offsets := [0, 2, 1, 3]
	return (local_seat + int(offsets[clampi(slot, 0, 3)])) % 4

func _make_avatar_tappable4(holder: Control, slot: int) -> void:
	var tap := _profile_tap_button("ProfileTap4_%d" % slot)
	tap.pressed.connect(func() -> void:
		_show_profile_popup_seat(_seat_for_slot4(slot)))
	holder.add_child(tap)

func _achievement_lines(matches: int, wins: int, queens: int,
		best_streak: int, coins_pocketed: int) -> Array:
	var out: Array = []
	if best_streak >= 3:
		out.append("★ Hat-Trick — %d wins in a row" % best_streak)
	if queens > 0:
		out.append("★ Pocket the Queen ×%d" % queens)
	if wins >= 1:
		out.append("★ First Win")
	if matches >= 1:
		out.append("★ First Flick")
	if coins_pocketed > 0:
		out.append("★ Sharpshooter — %d coins pocketed" % coins_pocketed)
	if out.is_empty():
		out.append("No achievements yet")
	return out

## Plausible, stable stats for a bot persona from its XP: about
## 115 XP a match (100 a match + win/queen bonuses), win rate in
## the 42–59% band, same numbers every time this persona is tapped.
func _persona_stats(seed_text: String, xp: int) -> Dictionary:
	var h := absi(seed_text.hash())
	var matches := maxi(1, int(round(float(xp) / 115.0)) + (h % 5) - 2)
	var win_pct := 42 + (h / 7) % 18
	var wins := clampi(int(round(float(matches) * float(win_pct) / 100.0)),
		0, matches)
	return {"matches": matches, "wins": wins, "queens": wins / 3,
		"best_streak": (3 + h % 3) if wins >= 8 else mini(wins, 2),
		"coins_pocketed": matches * 4 + (h % 9)}

## Dec 16 (user 10:00, reference video): the profile popup is
## the big panel from his video, built from his supplied
## elements (scripts/profile_popup.gd). Details carry every
## field that panel shows; unknown stays unknown ("—").
func _striker_card_data(striker_id: String) -> Dictionary:
	var st: Dictionary = ShopData.striker_by_id(striker_id)
	var art := String(st.get("art", ""))
	if art == "":
		art = "res://art/striker_%s.png" % striker_id
	return {"name": String(st.get("name", "Striker")), "art": art,
		"force": int(st.get("force", 100)),
		"aim": int(st.get("aim", 100)),
		"time": int(st.get("time", 20))}

func _puck_card_data(puck_id: String) -> Dictionary:
	var pk: Dictionary = EquipmentData.puck_by_id(puck_id)
	return {"name": String(pk.get("name", "Classic Set")),
		"rarity": String(pk.get("rarity", "Standard")),
		"white": pk.get("white", Color(0.97, 0.97, 0.95)),
		"black": pk.get("black", Color(0.05, 0.05, 0.06))}

## A bot persona's equipment, stable for that persona and
## fitting its level (a Lv 25 persona does not carry the
## starter disc; a Lv 2 one does not carry Diamond). Dec 18: the
## disc shown is the bot's OWN match disc (bot_set_for_level) —
## the same one it shoots with on its turns, never the player's.
func _persona_equipment(seed_text: String, level: int) -> Dictionary:
	var h := absi(seed_text.hash())
	var puck_ids := ["classic", "ember", "ocean", "neon", "royal_gold"]
	return {"striker": _striker_card_data(String(
			MatchDisplaySet.bot_set_for_level(level)["striker"])),
		"puck": _puck_card_data(puck_ids[h % puck_ids.size()])}

func _profile_details(who: String) -> Dictionary:
	if who == "me":
		return {"name": Save.player_name, "level": Save.level(),
			"world_rank": Save.world_rank,
			"xp": Save.xp, "known": true,
			"id_text": "%s_%s" % [Save.player_name,
				ProfileScreen.profile_number(Save.account_id)],
			"rank": Save.rank_name(), "country": "",
			"matches": Save.matches_played, "wins": Save.matches_won,
			"streak_cur": Save.win_streak,
			"streak_best": maxi(Save.best_win_streak, Save.win_streak),
			"winnings": Save.total_match_winnings,
			"balance_coins": Save.coins, "balance_gems": Save.gems,
			"striker": _striker_card_data(Save.equipped_striker),
			"puck": _puck_card_data(Save.equipped_puck),
			"achievements": _achievement_lines(Save.matches_played,
				Save.matches_won, Save.queens_covered,
				maxi(Save.best_win_streak, Save.win_streak),
				Save.total_coins_pocketed),
			"identity": {"avatar_id": Save.effective_avatar_id()}}
	if player_count == 4:
		# Legacy "opp" in 4p: first-listed other player. The grid
		# taps use _profile_details_seat for the exact seat.
		for s in range(4):
			if s != local_seat and s < players4.size():
				return _profile_details_4p_seat(s)
	var level := maxi(1, opponent_level)
	if opponent_identity.has("xp"):
		var xp := int(opponent_identity["xp"])
		var seed := opponent_name + str(
			int(opponent_identity.get("identity_index", 0)))
		var st := _persona_stats(seed, xp)
		var equip := _persona_equipment(seed, level)
		return {"name": opponent_name, "level": level, "xp": xp,
			"world_rank": opponent_world_rank,
			"known": true,
			"id_text": "%s_%s" % [opponent_name,
				ProfileScreen.profile_number(seed)],
			"rank": Save.rank_name(level),
			"country": String(opponent_identity.get("country", "")),
			"matches": int(st["matches"]), "wins": int(st["wins"]),
			"streak_cur": mini(int(st["best_streak"]),
				absi(seed.hash()) % 4),
			"streak_best": int(st["best_streak"]),
			"winnings": int(st["wins"]) * 400
				+ absi(seed.hash()) % 900,
			"balance_coins": -1,
			"striker": equip["striker"], "puck": equip["puck"],
			"achievements": _achievement_lines(int(st["matches"]),
				int(st["wins"]), int(st["queens"]),
				int(st["best_streak"]), int(st["coins_pocketed"])),
			"identity": opponent_identity}
	if mode == "online":
		return {"name": opponent_name, "level": level, "xp": 0,
			"world_rank": opponent_world_rank,
			"known": false, "id_text": "—",
			"rank": Save.rank_name(level), "country": "",
			"matches": 0, "wins": 0, "streak_cur": 0,
			"streak_best": 0, "winnings": -1, "balance_coins": -1,
			# Dec 18: their own disc rides the join payload now —
			# show THAT, never mine; unknown stays unknown.
			"striker": _striker_card_data(opponent_striker)
				if MatchDisplaySet.valid_striker_id(opponent_striker) != "" else {},
			"puck": {},
			"achievements": ["Details not shared yet"],
			"identity": {"avatar_id": String(opponent_identity.get("avatar_id", ""))}}
	# BOT / World Tour bot persona: XP sits inside its level band.
	var xp2 := (level - 1) * Save.XP_PER_LEVEL + absi(
		opponent_name.hash()) % 420
	var st2 := _persona_stats(opponent_name, xp2)
	var equip2 := _persona_equipment(opponent_name, level)
	return {"name": opponent_name, "level": level, "xp": xp2,
		"world_rank": opponent_world_rank,
		"known": true,
		"id_text": "%s_%s" % [opponent_name,
			ProfileScreen.profile_number(opponent_name)],
		"rank": Save.rank_name(level), "country": "",
		"matches": int(st2["matches"]), "wins": int(st2["wins"]),
		"streak_cur": mini(int(st2["best_streak"]),
			absi(opponent_name.hash()) % 4),
		"streak_best": int(st2["best_streak"]),
		"winnings": int(st2["wins"]) * 400
			+ absi(opponent_name.hash()) % 900,
		"balance_coins": -1,
		"striker": equip2["striker"], "puck": equip2["puck"],
		"achievements": _achievement_lines(int(st2["matches"]),
			int(st2["wins"]), int(st2["queens"]),
			int(st2["best_streak"]), int(st2["coins_pocketed"])),
		"identity": {"avatar_id": String(opponent_identity.get("avatar_id", "")),
			"flag_stripes": opponent_identity.get("flag_stripes", []),
			"flag_vertical": bool(opponent_identity.get("flag_vertical", false)),
			"flag_kind": String(opponent_identity.get("flag_kind", ""))}}

## Dec 21 (user): profile details for one exact seat — my
## seat is my real Save numbers, a 4p seat is exactly
## players4[seat] (disguised bot = full persona, name only;
## real online = name + level, rest honestly unknown), and
## the 2p opponent keeps the existing path.
func _profile_details_seat(seat: int) -> Dictionary:
	if seat == local_seat:
		return _profile_details("me")
	if player_count == 4 and seat >= 0 and seat < players4.size():
		return _profile_details_4p_seat(seat)
	return _profile_details("opp")

func _profile_details_4p_seat(s: int) -> Dictionary:
	var p: Dictionary = players4[s]
	var lv4 := int(p.get("level", 1))
	if bool(p.get("is_matchmaking_bot", false)):
		# Dec 18: disguised 4p bot — full persona, name only.
		var xp4 := int(p.get("xp", (lv4 - 1) * Save.XP_PER_LEVEL))
		var seed4 := String(p.get("name", "Player")) + str(int(p.get("identity_index", s)))
		var st4 := _persona_stats(seed4, xp4)
		var equip4 := _persona_equipment(seed4, lv4)
		return {"name": String(p.get("name", "Player")),
			"level": lv4, "world_rank": 0,
			"xp": xp4, "known": true,
			"id_text": "%s_%s" % [String(p.get("name", "Player")),
				ProfileScreen.profile_number(seed4)],
			"rank": Save.rank_name(lv4),
			"country": String(p.get("country", "")),
			"matches": int(st4["matches"]), "wins": int(st4["wins"]),
			"streak_cur": mini(int(st4["best_streak"]), absi(seed4.hash()) % 4),
			"streak_best": int(st4["best_streak"]),
			"winnings": int(st4["wins"]) * 400 + absi(seed4.hash()) % 900,
			"balance_coins": -1,
			"striker": equip4["striker"], "puck": equip4["puck"],
			"achievements": _achievement_lines(int(st4["matches"]),
				int(st4["wins"]), int(st4["queens"]),
				int(st4["best_streak"]), int(st4["coins_pocketed"])),
			"identity": {"avatar_id": String(p.get("avatar_id", "")),
				"flag_stripes": p.get("flag_stripes", []),
				"flag_vertical": bool(p.get("flag_vertical", false)),
				"flag_kind": String(p.get("flag_kind", ""))}}
	return {"name": String(p.get("name", "Player")),
		"level": lv4, "world_rank": int(p.get("world_rank", 0)),
		"xp": 0, "known": false,
		"id_text": "—", "rank": Save.rank_name(lv4),
		"country": "", "matches": 0, "wins": 0,
		"streak_cur": 0, "streak_best": 0,
		"winnings": -1, "balance_coins": -1,
		"striker": _striker_card_data(striker_for_seat(s))
			if MatchDisplaySet.valid_striker_id(
				String(p.get("striker", ""))) != "" else {},
		"puck": {},
		"achievements": ["Details not shared yet"],
		"identity": {"avatar_id": AvatarCatalog.validated_peer_id(
			String(p.get("avatar_id", "")), lv4)}}

func _show_profile_popup(who: String) -> void:
	_show_profile_popup_details(_profile_details(who))

## Dec 21: exact-seat profile window (4p grid taps).
func _show_profile_popup_seat(seat: int) -> void:
	_show_profile_popup_details(_profile_details_seat(seat))

func _show_profile_popup_details(d: Dictionary) -> void:
	if _profile_pop_dim != null and is_instance_valid(_profile_pop_dim):
		return # one window at a time, never stacked
	var av := _framed_avatar(
		String(d["name"]).substr(0, 1).to_upper(), 124.0,
		d["identity"], int(d["level"]), int(d.get("world_rank", 0)))
	var pop: Dictionary = ProfilePopup.build(d, av[0],
		get_viewport_rect().size)
	var dim: ColorRect = pop["dim"]
	_profile_pop_dim = dim
	_hud.add_child(dim)
	var win: Control = pop["win"]
	var close_pop := func() -> void:
		_profile_pop_dim = null
		dim.queue_free()
	(pop["close"] as Button).pressed.connect(close_pop)
	(pop["red_x"] as Button).pressed.connect(close_pop)
	# Tap outside the window closes it too.
	dim.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed \
				and not win.get_global_rect().has_point(event.position):
			close_pop.call())

## Dec 15 (user 11:22): actual piece images in real colours —
## own piece (equipped set colour) + red queen — near each player.
func _colour_chip(chip_name: String) -> PieceChip:
	var chip := PieceChip.new()
	chip.name = chip_name
	chip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_set_colour_chip(chip, "white")
	return chip

func _set_colour_chip(chip: PieceChip, colour: String) -> void:
	if chip == null:
		return
	var pset: Dictionary = EquipmentData.puck_by_id(display_puck if display_puck != "" else Save.equipped_puck)
	var base: Color = pset["white"] if colour == "white" else pset["black"]
	chip.set_piece(colour, base)


## Dec 19 (user, screenshot 6569): ONE 4p player cell — profile
## pic in its frame, name + team tag, level, that player's OWN
## piece chip and points. All four players get a cell (the old
## rows gave a profile pic to only the first-listed player and
## clipped the rest on the banner ornament).
func _make_cell4(cell_name: String) -> Dictionary:
	var cell := PanelContainer.new()
	cell.name = cell_name
	cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style := UiKit.panel_style(Color(0.10, 0.05, 0.03, 0.85), Color(0.55, 0.42, 0.18, 0.9), 14, 1)
	style.content_margin_left = 8
	style.content_margin_right = 8
	style.content_margin_top = 4
	style.content_margin_bottom = 4
	cell.add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 7)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.add_child(row)
	var av := _framed_avatar("?", 44.0, {}, 1, 0)
	row.add_child(av[0])
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 1)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(col)
	var nm := Label.new()
	nm.name = "CellName"
	nm.text = "Player"
	nm.add_theme_font_size_override("font_size", 17)
	nm.add_theme_color_override("font_color", UiKit.TEXT)
	nm.clip_text = true
	nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(nm)
	var sub := HBoxContainer.new()
	sub.add_theme_constant_override("separation", 6)
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(sub)
	var lv := Label.new()
	lv.name = "CellLevel"
	lv.text = "Lv 1"
	lv.add_theme_font_size_override("font_size", 15)
	lv.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	lv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sub.add_child(lv)
	var chip := _colour_chip("CellColour")
	chip.custom_minimum_size = Vector2(26, 22)
	sub.add_child(chip)
	var sc := Label.new()
	sc.name = "CellScore"
	sc.text = "Points: 0"
	sc.add_theme_font_size_override("font_size", 15)
	sc.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	sc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sub.add_child(sc)
	return {"root": cell, "style": style, "avatar_holder": av[0],
		"avatar_label": av[1],
		"frame_overlay": av[2], "avatar_pic": av[3], "name": nm,
		"level": lv, "chip": chip, "score": sc}

## Dec 19: build the 4p grid into OppBox — top row me (LEFT) +
## next opponent (RIGHT), bottom row partner (LEFT) + other
## opponent (RIGHT), then the two teams' pocketed dots (my team
## left, opponents right, mirrored). The pot pill is inserted
## between the grid and the dots by _ensure_pot_pill. Returns
## nothing; cells land in _cells4 in slot order.
func _build_grid4(opp_box: VBoxContainer) -> void:
	_cells4 = []
	var names := ["MeCell", "PartnerCell", "OppCellA", "OppCellB"]
	for i in range(4):
		_cells4.append(_make_cell4(names[i]))
		# Dec 21 (user): EVERY 4p profile pic tappable, exact
		# seat resolved at tap time. _ensure_opp_rows rebuilds
		# through here too, so the 2p->4p conversion gets taps.
		_make_avatar_tappable4(_cells4[i]["avatar_holder"], i)
	var top_row := HBoxContainer.new()
	top_row.name = "OppTop"
	top_row.add_theme_constant_override("separation", 8)
	top_row.add_child(_cells4[0]["root"])
	top_row.add_child(_cells4[2]["root"])
	opp_box.add_child(top_row)
	var bot_row := HBoxContainer.new()
	bot_row.name = "OppRow1"
	bot_row.add_theme_constant_override("separation", 8)
	bot_row.add_child(_cells4[1]["root"])
	bot_row.add_child(_cells4[3]["root"])
	opp_box.add_child(bot_row)
	var dots_row := HBoxContainer.new()
	dots_row.name = "DotsRow4p"
	dots_row.add_theme_constant_override("separation", 8)
	dots_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_my_top_dots = Dots.new()
	_my_top_dots.name = "MyDots4p"
	_my_top_dots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_my_top_dots.color = Color(0.94, 0.92, 0.86)
	_my_top_dots.custom_minimum_size = Vector2(0, 20)
	_my_top_dots.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dots_row.add_child(_my_top_dots)
	_opp_dots = Dots.new()
	_opp_dots.name = "OppDots4p"
	_opp_dots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_opp_dots.color = Color(0.15, 0.15, 0.17)
	_opp_dots.mirror = true
	_opp_dots.custom_minimum_size = Vector2(0, 20)
	_opp_dots.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dots_row.add_child(_opp_dots)
	opp_box.add_child(dots_row)
	# Legacy handles some paths still read: first opponent cell.
	_opp_name_label = _cells4[2]["name"]
	_opp_avatar_label = _cells4[2]["avatar_label"]
	_opp_frame_overlay = _cells4[2]["frame_overlay"]
	_opp_colour_chip = _cells4[2]["chip"]
	_my_colour_chip = _cells4[0]["chip"]
	_colour_chips_4p = [_cells4[0]["chip"], _cells4[1]["chip"],
		_cells4[2]["chip"], _cells4[3]["chip"]]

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
	if player_count == 4:
		# Dec 19 (user, screenshot 6569): the 4p panel is a clean
		# dark-wood/gold panel, NOT the red banner texture — the
		# banner's ornament clipped the stacked player rows and
		# cut the points off the right edge. All 4 players sit
		# inside it in a 2x2 grid (see _build_grid4).
		var style4 := UiKit.panel_style(Color(0.10, 0.05, 0.03, 0.94), UiKit.GOLD, 18, 2)
		style4.content_margin_left = 12
		style4.content_margin_right = 12
		style4.content_margin_top = 8
		style4.content_margin_bottom = 8
		_opp_panel.add_theme_stylebox_override("panel", style4)
	else:
		var opp_style := RoyalUi.tex_style(RoyalUi.BANNER_RED_TEX, 150.0, 90.0, 26.0)
		# Dec 15 (user): content sits inside the banner's inner red
		# area (24%-77% of its height) so the score row is never on
		# the bottom ornament / cut.
		opp_style.content_margin_top = 34
		opp_style.content_margin_bottom = 2
		# Dec 16 layout centre: 54+54 margins made the content's
		# minimum width 694 > the 688 panel, pushing the whole HUD
		# 3 px right of centre; 50+50 fits inside, panel exact centre.
		opp_style.content_margin_left = 50
		opp_style.content_margin_right = 50
		_opp_panel.add_theme_stylebox_override("panel", opp_style)
	_opp_panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_opp_panel.offset_left = 16
	_opp_panel.offset_right = -16
	_opp_panel.offset_top = 6 + TOP_HUD_DROP
	# 4p: 2 cell rows + pot pill + dots row inside the panel.
	_opp_panel.offset_bottom = (202 if player_count == 4 else 110) + TOP_HUD_DROP
	root.add_child(_opp_panel)
	var opp_box := VBoxContainer.new()
	opp_box.name = "OppBox"
	opp_box.add_theme_constant_override("separation", 6 if player_count == 2 else 4)
	_opp_panel.add_child(opp_box)
	var opp_top := HBoxContainer.new()
	opp_top.name = "OppTop"
	opp_top.add_theme_constant_override("separation", 6)
	# v8.5 HUD: the top bar holds BOTH players side by side, each
	# with a numeric score underneath the name (ScoreRow below).
	# Dec 17 (user): the phone's owner is on the LEFT, the opponent
	# on the RIGHT, on every phone — the owner group is built from
	# Save.player_name, so the other phone shows ITS owner left.
	# 2p avatars are 40 px (two groups share one row); the 4p row
	# below keeps the old 52 px single-group layout untouched.
	if player_count == 2:
		# Dec 17 (user, screenshot 6415): on each player's OWN phone
		# that player is on the LEFT, the opponent on the RIGHT —
		# always, whatever the breaker/colour/seat. The right side
		# is the exact mirror: piece chip innermost (by the divider),
		# then Lv, then name hugging the pic, pic at the far edge.
		var my_av := _framed_avatar(Save.player_name.substr(0, 1).to_upper(), 58.0, {"avatar_id": Save.effective_avatar_id()}, Save.level(), Save.world_rank)
		_my_avatar_pic = my_av[3]
		_my_frame_overlay = my_av[2]
		opp_top.add_child(my_av[0])
		_make_avatar_tappable(my_av[0], "me") # Dec 16 profile popup
		var my_top_name := Label.new()
		my_top_name.name = "MyTopName"
		my_top_name.text = Save.player_name
		my_top_name.add_theme_font_size_override("font_size", 20)
		my_top_name.add_theme_color_override("font_color", UiKit.TEXT)
		my_top_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		my_top_name.clip_text = true
		my_top_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		opp_top.add_child(my_top_name)
		_my_top_name_label = my_top_name
		var my_top_lv := Label.new()
		my_top_lv.name = "MyTopLevel"
		my_top_lv.text = "Lv %d" % Save.level()
		my_top_lv.add_theme_font_size_override("font_size", 18)
		my_top_lv.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
		# Dec 16 (user): mirrored + balanced — both Lv boxes the
		# same fixed width, text hugging the piece chip, so the
		# divider stays exact centre whatever the levels are.
		my_top_lv.custom_minimum_size = Vector2(54, 0)
		my_top_lv.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		opp_top.add_child(my_top_lv)
		_my_top_level_label = my_top_lv
		_my_colour_chip = _colour_chip("MyPieceColour")
		opp_top.add_child(_my_colour_chip)
		# Thin divider between the two player blocks.
		var divider := ColorRect.new()
		divider.color = Color(0.85, 0.65, 0.15, 0.55)
		divider.custom_minimum_size = Vector2(2, 36)
		divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
		opp_top.add_child(divider)
		_opp_colour_chip = _colour_chip("OppColour")
		opp_top.add_child(_opp_colour_chip)
		var opp_lv := Label.new()
		opp_lv.text = "Lv 1"
		opp_lv.name = "OppLevel"
		opp_lv.add_theme_font_size_override("font_size", 18)
		opp_lv.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
		opp_lv.custom_minimum_size = Vector2(54, 0)
		opp_lv.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		opp_top.add_child(opp_lv)
		var opp_name := Label.new()
		opp_name.text = "Opponent"
		opp_name.name = "OppName"
		opp_name.add_theme_font_size_override("font_size", 20)
		opp_name.add_theme_color_override("font_color", UiKit.TEXT)
		# The name yields, never overflows: it expands into the free
		# width and _fit_hud_labels shrinks the font so the WHOLE
		# name shows (Dec 17: "NEWPLAYER" was cut to "NEWPLAYEI").
		opp_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		opp_name.clip_text = true
		opp_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		opp_top.add_child(opp_name)
		_opp_name_label = opp_name
		var opp_av := _framed_avatar(opponent_name.substr(0, 1).to_upper(), 58.0, opponent_identity, opponent_level, opponent_world_rank)
		_opp_avatar_label = opp_av[1]
		_opp_avatar_pic = opp_av[3]
		_opp_frame_overlay = opp_av[2]
		opp_top.add_child(opp_av[0])
		_make_avatar_tappable(opp_av[0], "opp") # Dec 16 profile popup
		# Coins (local balance, reference top bar) — refreshed in _update_hud.
		_opp_coins_label = Label.new()
		_opp_coins_label.text = "◉ %d" % Save.coins
		_opp_coins_label.add_theme_font_size_override("font_size", 18)
		_opp_coins_label.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
		_opp_coins_label.visible = false # Dec 15: names must not clip
		opp_top.add_child(_opp_coins_label)
		_my_color_label = Label.new()
		_my_color_label.name = "MyColour"
		_my_color_label.add_theme_font_size_override("font_size", 14)
		_my_color_label.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
		_my_color_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_my_color_label.visible = false # Dec 15: turn banner says the colour
		opp_top.add_child(_my_color_label)
	if player_count == 2:
		opp_box.add_child(opp_top)
	else:
		_build_grid4(opp_box)
		_my_color_label = Label.new()
		_my_color_label.name = "MyColour"
		_my_color_label.visible = false # turn banner says the colour
		opp_box.add_child(_my_color_label)
	# v8.5 (2p): numeric score under EACH name — one half per player,
	# split exactly down the middle so each score sits under its own
	# name. The dots ride in the same row. Scores come from the
	# shared rules state (see _update_hud), so both phones show both
	# scores live with no local-only counting.
	if player_count == 2:
		# Dec 15 12:38 (second red arrow): dedicated points/count
		# row just above the board, below the profiles — its own
		# dark gold-bordered strip (flows below the shrunken
		# profile banner; the pot pill follows under it).
		_points_panel = PanelContainer.new()
		_points_panel.name = "PointsRow"
		_points_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var points_style := UiKit.panel_style(Color(0.10, 0.05, 0.03, 0.92), UiKit.GOLD, 16, 2)
		points_style.content_margin_left = 18
		points_style.content_margin_right = 18
		points_style.content_margin_top = 4
		points_style.content_margin_bottom = 4
		_points_panel.add_theme_stylebox_override("panel", points_style)
		_score_row = HBoxContainer.new()
		_score_row.name = "ScoreRow"
		_score_row.add_theme_constant_override("separation", 12)
		# Dec 17 (user): my points/count/dots LEFT under my name,
		# the opponent's RIGHT under theirs — dots innermost by the
		# centre on both sides, mirrored fill.
		var my_score_half := HBoxContainer.new()
		my_score_half.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		my_score_half.add_theme_constant_override("separation", 6)
		_my_colour_word = Label.new()
		_my_colour_word.name = "MyColourWord"
		_my_colour_word.text = "BLACK"
		_my_colour_word.add_theme_font_size_override("font_size", 16)
		_my_colour_word.add_theme_color_override("font_color", UiKit.TEXT)
		_my_colour_word.mouse_filter = Control.MOUSE_FILTER_IGNORE
		# Dec 16 (user): mirrored + balanced points row — both
		# colour words the same fixed width (WHITE/BLACK differ).
		_my_colour_word.custom_minimum_size = Vector2(98, 0)
		_my_colour_word.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		my_score_half.add_child(_my_colour_word)
		_my_score_label = Label.new()
		_my_score_label.name = "MyScore"
		_my_score_label.text = "Points: 0"
		_my_score_label.add_theme_font_size_override("font_size", 18)
		_my_score_label.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
		_my_score_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_my_score_label.clip_text = true
		_my_score_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_my_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		my_score_half.add_child(_my_score_label)
		_my_top_dots = Dots.new()
		_my_top_dots.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_my_top_dots.color = Color(0.94, 0.92, 0.86)
		_my_top_dots.custom_minimum_size = Vector2(48, 22)
		my_score_half.add_child(_my_top_dots)
		_score_row.add_child(my_score_half)
		var opp_score_half := HBoxContainer.new()
		opp_score_half.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		opp_score_half.add_theme_constant_override("separation", 6)
		_opp_dots = Dots.new()
		_opp_dots.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_opp_dots.color = Color(0.15, 0.15, 0.17)
		_opp_dots.custom_minimum_size = Vector2(48, 22)
		_opp_dots.mirror = true
		opp_score_half.add_child(_opp_dots)
		_opp_score_label = Label.new()
		_opp_score_label.name = "OppScore"
		_opp_score_label.text = "Points: 0"
		_opp_score_label.add_theme_font_size_override("font_size", 18)
		_opp_score_label.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
		_opp_score_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_opp_score_label.clip_text = true
		_opp_score_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_opp_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		opp_score_half.add_child(_opp_score_label)
		_opp_colour_word = Label.new()
		_opp_colour_word.name = "OppColourWord"
		_opp_colour_word.text = "WHITE"
		_opp_colour_word.add_theme_font_size_override("font_size", 16)
		_opp_colour_word.add_theme_color_override("font_color", UiKit.TEXT)
		_opp_colour_word.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_opp_colour_word.custom_minimum_size = Vector2(98, 0)
		_opp_colour_word.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		opp_score_half.add_child(_opp_colour_word)
		_score_row.add_child(opp_score_half)
		_points_panel.add_child(_score_row)
		opp_box.add_child(_points_panel)
		# Look pass (v10.1): with the colour line in the names row,
		# the panel holds two rows in solo (three staked) — centre
		# them in the fixed 126 px panel instead of pinning them to
		# the top with a dark gap underneath.
		opp_box.alignment = BoxContainer.ALIGNMENT_BEGIN # Dec 15: rows inside banner inner area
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
	# Turn banner: dark pill with a gold border (reference in-game
	# screen). The pill is the positioned node; the label lives inside
	# it. (Dec 16 arrow 6386: the yellow timer bar that sat
	# under this pill is removed — nothing under YOUR TURN.)
	# (Panel + banner sit 18 px lower than before — the avatar circle
	# made the opponent panel taller.)
	_turn_pill = PanelContainer.new()
	_turn_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var turn_style := RoyalUi.tex_style(RoyalUi.BANNER_RED_TEX, 150.0, 90.0, 20.0)
	turn_style.content_margin_top = 4
	turn_style.content_margin_bottom = 4
	_turn_pill.add_theme_stylebox_override("panel", turn_style)
	_turn_pill.set_anchors_preset(Control.PRESET_CENTER_TOP)
	# Dec 19 night (user 21:14): YOUR TURN a bit further up and
	# the board itself raised to where the label was (top ~320
	# on 720x1640). 2p pill 262-306 (was 286-330), under the
	# legend (214-262); 4p pill 248-292 (was 340-384), under
	# the grid panel (ends 242) — the 4p panel holds the grid +
	# dots + pot pill, so the pill must clear its bottom edge,
	# and both clear the raised board top.
	_turn_pill.offset_top = (144 if player_count == 4 else 158) + TOP_HUD_DROP + BOARD_DROP
	_turn_pill.offset_bottom = (176 if player_count == 4 else 192) + TOP_HUD_DROP + BOARD_DROP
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
	# Dec 21 (user): premium royal turn timer top-left above the
	# board, centred on the pill's height (pill spans centre
	# ±238, so x 8..112 clears it with a gap; board top ~320 on
	# 720x1640, timer bottom ~301 2p / ~286 4p). Every mode
	# shares this HUD — 2p, 4p, bot, freestyle alike.
	_turn_timer = TurnTimerRoyal.new()
	_turn_timer.name = "TurnTimerRoyal"
	root.add_child(_turn_timer)
	_position_turn_timer()
	_refresh_turn_timer()
	# Aim-assist chip.
	_assist_chip = Label.new()
	_assist_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_assist_chip.add_theme_font_size_override("font_size", 18)
	_assist_chip.add_theme_color_override("font_color", Color(0.4, 0.9, 0.5))
	_assist_chip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_assist_chip.set_anchors_preset(Control.PRESET_CENTER_TOP)
	# Dec 19 night: below the raised board, clear of the slider.
	_assist_chip.offset_top = assist_chip_top_for(get_viewport_rect().size)
	_assist_chip.offset_left = -200
	_assist_chip.offset_right = 200
	root.add_child(_assist_chip)
	# Gold-check round 3 (F1): point legend row in the free band above
	# the board top (2p only — the 4p HUD is
	# taller and has no free band there). Online only; _update_hud hides
	# it while the aim-assist chip occupies the same band.
	if player_count == 2:
		_point_legend = GoldCheckPointLegend.new()
		_point_legend.set_anchors_preset(Control.PRESET_CENTER_TOP)
		# Dec 16 (user, arrow 6383): legend row ABOVE the board,
		# under the stake/pot row. Dec 19 night re-stack for the
		# raised board: pot ends ~212, legend 214-262, YOUR TURN
		# 262-306, board top ~320 on 720x1640 — centred, full
		# size, covered by nothing.
		_point_legend.offset_top = 174 + TOP_HUD_DROP
		_point_legend.offset_bottom = 174 + TOP_HUD_DROP + 48
		_point_legend.offset_left = -180
		_point_legend.offset_right = 180
		_point_legend.visible = false
		root.add_child(_point_legend)
	# Gold-check round 3 (F2): full-width "Your Turn" intro banner across
	# the board middle (board centre y 590, height 150).
	_turn_banner = GoldCheckTurnBanner.new()
	_turn_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_turn_banner.offset_top = 515 + _board_drop()
	_turn_banner.offset_bottom = 665 + _board_drop()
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
	# Small non-blocking slow banner at top, red X close
	_slow_banner = PanelContainer.new()
	_slow_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_slow_banner.add_theme_stylebox_override("panel", UiKit.panel_style(Color(0.05,0.05,0.05,0.88), UiKit.GOLD, 16, 1))
	_slow_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_slow_banner.offset_top = 120; _slow_banner.offset_bottom = 164
	_slow_banner.offset_left = -190; _slow_banner.offset_right = 190
	_slow_banner.visible = false
	root.add_child(_slow_banner)
	var slow_row := HBoxContainer.new(); slow_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_slow_banner.add_child(slow_row)
	var slow_label := Label.new(); slow_label.text = SLOW_CONNECTION_TEXT
	slow_label.add_theme_font_size_override("font_size", 20)
	slow_label.add_theme_color_override("font_color", Color(1,0.9,0.5))
	slow_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	slow_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slow_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slow_row.add_child(slow_label)
	var slow_x := Button.new(); slow_x.text = "✕"
	slow_x.custom_minimum_size = Vector2(40,36)
	slow_x.add_theme_font_size_override("font_size", 22)
	slow_x.add_theme_color_override("font_color", Color(1,0.25,0.2))
	slow_x.pressed.connect(func() -> void:
		_slow_banner.visible = false; _slow_toast_shown = false
		_slow_dismissed_until_msec = Time.get_ticks_msec() + 30000)
	slow_row.add_child(slow_x)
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
	_power_fill = StyleBoxFlat.new()
	_power_fill.bg_color = power_bar_color(0.0)
	_power_fill.set_corner_radius_all(8)
	_power_bar.add_theme_stylebox_override("fill", _power_fill)
	_power_bar.add_theme_stylebox_override("background", UiKit.panel_style(Color(0, 0, 0, 0.5), Color(0, 0, 0, 0), 8, 0))
	root.add_child(_power_bar)
	# Striker slider (user 2026-11-30): long wooden track + circular
	# handle directly under the board — the reference look (Carrom
	# Gold's 4P screen), recreated with our own art. Drag the handle
	# drag the handle to slide the striker (Dec 18: slider only,
	# board drag never positions the disc).
	# It sits in the free band between the board frame and the power
	# bar, so it never overlaps the board, the power bar, the
	# control row, or the ad bar at the bottom.
	# v10.4 (user 2026-12-07: the slider sits too close to the
	# board on his tall phone — move it much further down): centre
	# the strip in the free band, so on a 1280 screen it stays
	# where it was and on a tall phone it drops into the empty
	# wood below the board.
	# Dec 17 fix 4: fit the strip between the real (scaled, dropped)
	# board bottom and the power bar — see StrikerSlider.strip_layout.
	# _build_hud runs before _board_scale is set, so derive it here.
	var vp_size := get_viewport_rect().size
	var board_bottom := CarromPhysics.BOARD_CENTER.y + board_drop_for(vp_size) \
		+ 340.0 * board_scale_for(vp_size)
	var strip := StrikerSlider.strip_layout(vp_size, board_bottom)
	_striker_slider = StrikerSlider.new()
	_striker_slider.name = "StrikerSlider"
	_striker_slider.track_y_local = float(strip["track_y_local"])
	_striker_slider.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_striker_slider.offset_left = 0
	_striker_slider.offset_right = 0
	_striker_slider.offset_top = float(strip["top"])
	_striker_slider.offset_bottom = float(strip["top"]) + float(strip["height"])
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
	# Dec 17 powers: the equipped power's button, left of AIM ON.
	# Hidden when nothing is equipped (_refresh_power_button).
	_power_button = Button.new()
	_power_button.name = "PowerButton"
	_power_button.custom_minimum_size = Vector2(190, 44)
	_power_button.add_theme_font_size_override("font_size", 18)
	_power_button.pressed.connect(_on_power_pressed)
	_control_row.add_child(_power_button)
	_refresh_power_button()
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
	_chat_button.offset_left = 6
	_chat_button.offset_top = 902 + _board_drop()
	_chat_button.offset_right = 54
	_chat_button.offset_bottom = 950 + _board_drop()
	_chat_button.pressed.connect(_on_chat_pressed)
	root.add_child(_chat_button)
	_menu_button = _corner_button("☰", "MenuButton")
	_menu_button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_menu_button.offset_left = -54
	_menu_button.offset_top = 902 + _board_drop()
	_menu_button.offset_right = -6
	_menu_button.offset_bottom = 950 + _board_drop()
	_menu_button.pressed.connect(_on_pause_pressed)
	root.add_child(_menu_button)
	# Dec 15 (user): Cinzel for every HUD letter/number, and the
	# HUD pieces pop in one by one, each its own element.
	RoyalUi.apply_cinzel(root)
	RoyalUi.animate_in(root, 0.06)
	call_deferred("_fit_hud_labels") # Dec 17: whole names, once laid out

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
	# Jan 1 (user): the menu NEVER pauses the match — the turn
	# timer keeps running, bots keep playing, and an absent
	# player's turn times out and skips. Other players (real or
	# bot) must not sit waiting because one player opened a menu
	# or put the phone down. The dim blocks board input only.
	var pop: Dictionary = UiKit.popup_window("PAUSED", Vector2(480, 380))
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
		UiKit.close_popup(pop["dim"])
	resume.pressed.connect(close_pause)
	sound.pressed.connect(func() -> void:
		Save.set_sound_on(not Save.sound_on) # Dec 17 fix6: one truth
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
	if _quick_chat_is_open() or _catching_up:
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
		if _slow_banner != null:
			_slow_banner.visible = false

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
		if Time.get_ticks_msec() >= _slow_dismissed_until_msec and not _slow_toast_shown:
			_slow_banner.visible = true
			_slow_toast_shown = true
			get_tree().create_timer(4.0).timeout.connect(func() -> void:
				if _slow_banner != null: _slow_banner.visible = false
				_slow_toast_shown = false
				_slow_dismissed_until_msec = Time.get_ticks_msec() + 10000)
	elif _slow_toast_shown:
		_slow_toast_shown = false
		if _slow_banner != null:
			_slow_banner.visible = false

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

## Dec 21 (user, refined): the bot opponent's rare reaction.
## Only a bot (direct/tour/matchmaking fallback — a real online
## opponent chats for themselves), only 2-player, only a chatty
## match (~1 in 2), only when this shot's pocket leaves it
## clearly winning or about to lose. One short phrase + smiley
## near its profile; caps/gap in QuickChat.bot_should_react.
func _maybe_bot_reaction(shooter: int, kinds: Array) -> void:
	if _catching_up:
		return # Jan 1: no chat spam for shots played while away
	if player_count != 2 or _hud_root == null or _is_freestyle():
		return
	if mode == "online" and not opponent_is_matchmaking_bot:
		return
	var opp_seat := 1 - local_seat
	var my_colour := CarromRules.own_color(rules_state, local_seat)
	var opp_colour := CarromRules.own_color(rules_state, opp_seat)
	var my_rem := 0
	var opp_rem := 0
	for pc in pieces:
		if not bool(pc["active"]):
			continue
		if String(pc["kind"]) == my_colour:
			my_rem += 1
		elif String(pc["kind"]) == opp_colour:
			opp_rem += 1
	var mood := ""
	if shooter == opp_seat and kinds.has(opp_colour) \
			and (opp_rem <= 2 or my_rem - opp_rem >= 3):
		mood = "winning"
	elif shooter == local_seat and kinds.has(my_colour) \
			and (my_rem <= 2 or opp_rem - my_rem >= 3):
		mood = "losing"
	if not QuickChat.bot_should_react(_bot_chatty, mood, _bot_chat_count,
			_shot_counter - _bot_chat_last_shot):
		return
	if randf() > 0.75:
		return # even a chatty bot does not react every time
	_bot_chat_count += 1
	_bot_chat_last_shot = _shot_counter
	var personality := absi((opponent_name + str(opponent_level)).hash())
	QuickChat.show_profile_bubble(_hud_root,
		QuickChat.bot_reaction(mood, personality, _bot_chat_count))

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
	_tutorial_sub.offset_top = 932 + _board_drop() + 18
	_tutorial_sub.offset_bottom = 962 + _board_drop() + 18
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
		var track_y := _striker_slider.offset_top + _striker_slider.track_y_local if _striker_slider != null else StrikerSlider.TRACK_Y
		_tutorial_finger.position = Vector2(360.0 + 190.0 * sin(_tutorial_time * 1.6) - 22.0, track_y - 54.0)
		_tutorial_finger.visible = true
	elif _tutorial_step == 2 and _striker != null:
		var sp: Vector2 = _striker["pos"]
		var sp_screen := _to_screen_pos(sp)
		_tutorial_finger.position = Vector2(sp_screen.x - 22.0, sp_screen.y - 96.0 - 16.0 * sin(_tutorial_time * 2.2))
		_tutorial_finger.visible = true

## F2 layer 2: convert a HUD built as 2p into the 4p grid when a
## 4p match was configured after _ready() — the same grid
## _build_hud creates natively for 4p.
func _ensure_opp_rows() -> void:
	# Dec 19 (user, screenshot 6569): the 4p HUD is the 2x2 grid
	# (me+partner LEFT, opponents RIGHT, all 4 profiles shown).
	# Native 4p builds already have it (_build_grid4); this only
	# converts a HUD built as 2p when setup_4p ran after _ready()
	# (the F2 layer-2 safety path — production sets up 4p before
	# add_child). free() (not queue_free) so _update_hud reads the
	# NEW nodes in the same call.
	if _cells4.size() == 4:
		return
	var opp_box: VBoxContainer = _opp_panel.get_node("OppBox")
	if _points_panel != null:
		_points_panel.free()
		_points_panel = null
	_score_row = null
	_opp_score_label = null
	_my_score_label = null
	_my_top_dots = null
	_my_top_name_label = null
	_my_top_level_label = null
	_opp_coins_label = null
	var old_top: Node = opp_box.get_node_or_null("OppTop")
	if old_top != null:
		old_top.free()
	# Same clean dark/gold panel as the native 4p build.
	var style4 := UiKit.panel_style(Color(0.10, 0.05, 0.03, 0.94), UiKit.GOLD, 18, 2)
	style4.content_margin_left = 12
	style4.content_margin_right = 12
	style4.content_margin_top = 8
	style4.content_margin_bottom = 8
	_opp_panel.add_theme_stylebox_override("panel", style4)
	_opp_panel.offset_bottom = 202 + TOP_HUD_DROP
	_build_grid4(opp_box)
	# Grid above the pot pill/dots: rows first, then pill, then dots.
	var pill: Node = opp_box.get_node_or_null("PotPill")
	if pill != null:
		opp_box.move_child(pill, opp_box.get_child_count() - 1)
	# Cinzel like the rest of the HUD (apply_cinzel already ran).
	RoyalUi.apply_cinzel(_opp_panel)
	_turn_pill.offset_top = 144 + TOP_HUD_DROP + BOARD_DROP
	_turn_pill.offset_bottom = 176 + TOP_HUD_DROP + BOARD_DROP
	_position_turn_timer() # Dec 21: timer rides the pill band
	_assist_chip.offset_top = assist_chip_top_for(get_viewport_rect().size)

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
	var dots_row: Node = opp_box.get_node_or_null("DotsRow4p")
	if dots_row != null:
		opp_box.move_child(pill, dots_row.get_index())
	elif _points_panel != null:
		opp_box.move_child(pill, _points_panel.get_index() + 1)
	elif _score_row != null and _score_row.get_parent() == opp_box:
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


## Dec 17 (user): a HUD name/points label must show WHOLE, never
## cut ("NEWPLAYER" showed as "NEWPLAYEI"). Shrink the font from
## its base size until the text fits the label's laid-out width.
func _fit_label(lbl: Label, base_size: int) -> void:
	if lbl == null or lbl.size.x <= 10.0 or lbl.text == "":
		return
	var font := lbl.get_theme_font("font")
	var sz := base_size
	while sz > 12 and font.get_string_size(lbl.text, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x > lbl.size.x:
		sz -= 1
	lbl.add_theme_font_size_override("font_size", sz)

func _fit_hud_labels() -> void:
	if player_count == 4:
		# Dec 19: every 4p cell name whole, never cut.
		for cell in _cells4:
			_fit_label(cell["name"] as Label, 17)
		return
	if player_count != 2:
		return
	_fit_label(_my_top_name_label, 20)
	_fit_label(_opp_name_label, 20)
	_fit_label(_my_score_label, 18)
	_fit_label(_opp_score_label, 18)
	_fit_label(_my_colour_word, 16)
	_fit_label(_opp_colour_word, 16)

func _update_hud() -> void:
	# F2 layer 1: setup()/setup_4p() may run before add_child now, so
	# this is called before _ready() built the HUD — return early;
	# _ready() calls _update_hud() again once the panels exist.
	# (rules_state is also still empty at that point.)
	if _hud == null or _opp_panel == null:
		return
	_refresh_power_button()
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
		# Dec 19 (user, screenshot 6569): ALL FOUR players in the
		# 2x2 grid — me + partner LEFT column, the two opponents
		# RIGHT column, top/bottom rows, every profile pic shown,
		# each cell with that player's OWN piece type (my team one
		# type, opponents the other) and points. Slot order:
		# [me, partner, next seat (right of me round the board),
		# other opponent]. The turn player's cell glows gold.
		_ensure_opp_rows()
		var slot_seats := [local_seat, (local_seat + 2) % 4,
			(local_seat + 1) % 4, (local_seat + 3) % 4]
		var slot_tags := ["YOU", "PARTNER", "OPP", "OPP"]
		for slot in range(4):
			var seat: int = slot_seats[slot]
			var cell: Dictionary = _cells4[slot]
			var pname := Save.player_name
			var plevel := Save.level()
			var prank := Save.world_rank
			var avatar_id := Save.effective_avatar_id()
			if seat != local_seat and seat < players4.size():
				var pd: Dictionary = players4[seat]
				pname = String(pd.get("name", "Player"))
				plevel = int(pd.get("level", 1))
				prank = int(pd.get("world_rank", 0))
				avatar_id = String(pd.get("avatar_id", ""))
			var nm: Label = cell["name"]
			nm.text = "%s (%s)" % [pname, slot_tags[slot]]
			var is_turn := int(rules_state["turn"]) == seat
			nm.add_theme_color_override("font_color",
				UiKit.GOLD_LIGHT if is_turn else UiKit.TEXT)
			(cell["level"] as Label).text = "Lv %d" % plevel
			_set_colour_chip(cell["chip"] as PieceChip,
				CarromRules.own_color(rules_state, seat))
			(cell["score"] as Label).text = "Points: %d" % MatchPoints.points_for_seat(rules_state, seat)
			var pic: TextureRect = cell["avatar_pic"]
			pic.texture = RoyalUi.avatar_texture(avatar_id)
			pic.visible = pic.texture != null
			(cell["avatar_label"] as Label).text = "" if pic.visible else pname.substr(0, 1).to_upper()
			var overlay = cell["frame_overlay"]
			if overlay != null:
				overlay.set_level(plevel, prank)
			var style: StyleBoxFlat = cell["style"]
			style.border_color = UiKit.GOLD if is_turn else Color(0.55, 0.42, 0.18, 0.9)
			style.bg_color = Color(0.22, 0.12, 0.04, 0.95) if is_turn else Color(0.10, 0.05, 0.03, 0.85)
	else:
		var opp_panel_name: Label = _opp_panel.get_node("OppBox/OppTop/OppName")
		opp_panel_name.text = opponent_name
		var opp_lv: Label = _opp_panel.get_node("OppBox/OppTop/OppLevel")
		opp_lv.text = "Lv %d" % opponent_level
		if _opp_frame_overlay != null:
			_opp_frame_overlay.set_level(opponent_level, opponent_world_rank)
		if _my_frame_overlay != null:
			_my_frame_overlay.set_level(Save.level(), Save.world_rank)
		if _opp_avatar_pic != null:
			_opp_avatar_pic.texture = RoyalUi.avatar_texture(
				String(opponent_identity.get("avatar_id", "")))
			_opp_avatar_pic.visible = _opp_avatar_pic.texture != null
		if _my_avatar_pic != null:
			_my_avatar_pic.texture = RoyalUi.avatar_texture(Save.effective_avatar_id())
			_my_avatar_pic.visible = _my_avatar_pic.texture != null
		if _opp_avatar_label != null:
			_opp_avatar_label.text = "" if (_opp_avatar_pic != null and _opp_avatar_pic.visible) else opponent_name.substr(0, 1).to_upper()
		# Dec 17 (user): the owner's block on the LEFT of the top bar.
		if _my_top_name_label != null:
			_my_top_name_label.text = Save.player_name
		if _my_top_level_label != null:
			_my_top_level_label.text = "Lv %d" % Save.level()
		# v8.5: numeric scores under each name, from the SHARED
		# rules state (synced by state snapshots + replayed shots)
		# — NOT from local-only counts — so both phones show both
		# scores live as pieces are pocketed.
		if _opp_score_label != null:
			_opp_score_label.text = ("%d pieces · %d pts" if _is_freestyle() else "%d/9 coins · %d pts") % [int(rules_state["pocketed"][1 - local_seat]), MatchPoints.points_for_seat(rules_state, 1 - local_seat)]
		if _my_score_label != null:
			_my_score_label.text = ("%d pieces · %d pts" if _is_freestyle() else "%d/9 coins · %d pts") % [int(rules_state["pocketed"][local_seat]), MatchPoints.points_for_seat(rules_state, local_seat)]
	# Coins in the top panel (local balance, reference top bar).
	if _opp_coins_label != null:
		_opp_coins_label.text = "◉ %d" % Save.coins
	# v8.4: persistent colour indicator in the top bar — "YOU ARE ●
	# WHITE" / "YOU ARE ● BLACK", refreshed with the dots.
	if _my_color_label != null:
		_my_color_label.text = "YOU ARE ● %s" % _colour_word(my_color)
		_my_color_label.add_theme_color_override("font_color", _word_colour(my_color))
	# Dec 21 (user): Freestyle has NO top piece-type indicators
	# (any piece counts) — chips + colour words hidden there
	# only; normal modes keep them exactly as before.
	var show_chips := not _is_freestyle()
	for chip in [_opp_colour_chip, _my_colour_chip]:
		if chip != null:
			chip.visible = show_chips
	for chip4 in _colour_chips_4p:
		if chip4 != null and is_instance_valid(chip4):
			chip4.visible = show_chips
	if _opp_colour_word != null:
		_opp_colour_word.visible = show_chips
	if _my_colour_word != null:
		_my_colour_word.visible = show_chips
	if _my_color_label != null and _is_freestyle():
		_my_color_label.visible = false
	# Dec 15 (user): piece-colour chips under each player (2p here;
	# 4p chips are set per-row above, partner included).
	if player_count == 2:
		_set_colour_chip(_opp_colour_chip, opp_color)
		_set_colour_chip(_my_colour_chip, my_color)
		if _opp_colour_word != null:
			_opp_colour_word.text = _colour_word(opp_color)
			_opp_colour_word.add_theme_color_override("font_color", _word_colour(opp_color))
		if _my_colour_word != null:
			_my_colour_word.text = _colour_word(my_color)
			_my_colour_word.add_theme_color_override("font_color", _word_colour(my_color))
	# Dots show pocketed coins of each TEAM's colour.
	_opp_dots.filled = int(rules_state["pocketed"][1 - my_team])
	_opp_dots.color = _face_colour(opp_color)
	_opp_dots.queue_redraw()
	# Dec 17: the owner's dots in the top-LEFT block (v10.1: the only
	# dots left — the bottom panel's duplicate copy is gone).
	if _my_top_dots != null:
		_my_top_dots.filled = int(rules_state["pocketed"][my_team])
		_my_top_dots.color = _face_colour(my_color)
		_my_top_dots.queue_redraw()
	# v11 match points (§4): live running score in the control row — online
	# only. The dots above already show the TEAM count; the points
	# line is MY OWN coins (10 each) + covered-queen bonus (25).
	if _points_label != null:
		if _shows_as_online():
			_points_label.text = MatchPoints.live_line(_my_coins_pocketed, local_covered_queen, _my_queen_pending)
			_points_label.visible = _hint_timer <= 0.0
		else:
			_points_label.visible = false
	_update_hint_swap()
	var turn_seat: int = rules_state["turn"]
	if player_count == 4:
		var turn_name := String(players4[turn_seat].get("name", "Player")) if turn_seat < players4.size() else "Player"
		if _is_freestyle():
			_turn_label.text = "YOUR TURN" if turn_seat == local_seat else "%s'S TURN" % turn_name.to_upper()
		elif turn_seat == local_seat:
			_turn_label.text = "YOUR TURN — %s" % _colour_word(my_color)
		else:
			_turn_label.text = "%s'S TURN — %s" % [turn_name.to_upper(), _colour_word(CarromRules.own_color(rules_state, turn_seat))]
	else:
		if _is_freestyle():
			_turn_label.text = "YOUR TURN" if turn_seat == local_seat else "OPPONENT'S TURN"
		else:
			_turn_label.text = "YOUR TURN — %s" % _colour_word(my_color) if turn_seat == local_seat else "OPPONENT'S TURN — %s" % _colour_word(opp_color)
	_turn_label.add_theme_color_override("font_color", UiKit.GOLD_LIGHT if turn_seat == local_seat else UiKit.MUTED)
	# Glowing orange halo around the striker on your turn (classic carrom look).
	if board_view != null:
		# Dec 17 clean result: no striker halo once the match is
		# over, even if a late snapshot refreshes the HUD.
		board_view.your_turn = phase != "over" and not result_shown \
			and int(rules_state["turn"]) == local_seat
	# Striker slider: live only on the local player's turn.
	_refresh_slider_state()
	if Save.aim_assist_active():
		var left := Save.aim_assist_remaining_sec()
		_assist_chip.text = "✦ AIM-ASSIST %02d:%02d" % [left / 60, left % 60]
		_assist_chip.visible = true
	else:
		_assist_chip.visible = false
	# Gold-check round 3 (F1): legend shows in 2p online matches
	# only. Dec 16: it has its own band above the board now, so
	# the aim-assist chip (down by the timer) never hides it.
	if _point_legend != null:
		# Dec 19 (user): legend pieces = this match's two piece
		# colours (display set light/dark faces), queen red.
		_point_legend.set_faces(_face_colour("white"), _face_colour("black"))
		_point_legend.visible = player_count == 2 and _shows_as_online()
	# Gold-check round 3 (F5): dim the NON-turn player's name, like their
	# greyed name on the board (2p only — 4p has three opponent rows).
	if player_count == 2:
		if _opp_name_label != null:
			_opp_name_label.add_theme_color_override("font_color", UiKit.TEXT if turn_seat != local_seat else Color(0.55, 0.55, 0.55))
		# The owner name (left) dims with the opponent name.
		if _my_top_name_label != null:
			_my_top_name_label.add_theme_color_override("font_color", UiKit.TEXT if turn_seat == local_seat else Color(0.55, 0.55, 0.55))
	_fit_hud_labels()
	_refresh_turn_timer() # Dec 21: dim/band follow the turn
