# Carrom Gold re-check (round 3) — patches for the merge worker

**Branch:** `nana/v7-goldcheck` (base `da660a70`, `nana/combined-v6`).
**New files in this branch (already implemented + tested, do not re-implement):**
- `scripts/goldcheck_turn_banner.gd` — `GoldCheckTurnBanner` (F2 intro banner)
- `scripts/goldcheck_point_legend.gd` — `GoldCheckPointLegend` (F1 legend)
- `scripts/goldcheck_coin_arc.gd` — `GoldCheckCoinArc` (D4 audio arc)
- `tests/goldcheck_test.tscn` + `tests/goldcheck_test_node.gd` — 44 checks, green

**How to apply:** each patch below is an exact old-text → new-text block
against `da660a70`. Verify the old text matches byte-for-byte (tabs included)
before replacing. After applying, re-run: `goldcheck_test` (44 checks) +
`vs_pairing_test` (P3) + `match_start_test` + `multiplayer_fix_test` +
`matchmaking_4p_test` (P1). Do NOT apply P3-d without running
`vs_pairing_test` Part B green afterwards.

**What the re-check found (evidence in `goldcheck-frames/analysis.txt`,
`analysis2.txt`, scripts `analyze.py` / `analyze2.py`):**
1. **Banner is 2.1 s, not 1.3 s** — fade-in 0.3 s (12.2→12.5), hold 1.3 s
   (12.5→13.8), fade-out 0.5 s (13.8→14.3); the 14 s chime lands on the
   fade-out. The earlier "~1.3 s" was the hold only.
2. **VS exit is NOT a hard cut** — VS flashes white-hot at ~11.9 s
   (VS-zone mean 143→196), then the cards converge to centre and fade
   at 12.0–12.2 s (frame 122 viewed: ghosted overlapping cards, VS gone),
   then the board appears at 12.2 s. Round 1's "hard cut, no fade at 5 fps"
   missed the 0.2–0.3 s exit because 5 fps sampling skipped it.
3. **Slot scrolls continuously, ~0.7 s per face** — the opponent slot differs
   on EVERY 0.1 s frame (mean diff 85–193), with a ~7-frame (0.7 s) repeat.
   Round 1/2's "new blurred face every 1–1.5 s" was a discrete-swap reading;
   the slot is a continuous scroll. Own card settles static after ~2.7 s.
4. **VS sparkle is a sharp flash every ~2.1 s** (diff spikes to ~65 for
   ~0.3 s at t 1.6–1.8, 3.6–3.9, 5.7–6.0, 7.8–8.0; baseline ~5–8), not a
   continuous twinkle.
5. **Back arrow stays through the WHOLE celebration** — gold pixels constant
   1957 from t 0.0 through t 12.0 (found + burst + rain + pile); it vanishes
   only at the board cut (12.5 s reading is the emoji button in the same
   zone). Our v6 BACK button already stays visible the whole time — no change.
6. **Tooltip swap is a HARD cut at 17.2 s** (single-frame diff 241.1, no fade),
   and it is the ONLY change anywhere on the board in 14.1–17.9 s.
7. **No turn timer on their board, ever** — the top-bar strip (excl. tooltip
   zone) changes exactly once in 14.1–17.9 s (the 17.2 s swap). Our 20 s
   timer bar is our own gameplay rule, not theirs. Deliberately NOT adopted.
8. **Striker halo is STEADY, not pulsing** — idle-board temporal std median
   0.07; the ring's top half breathes ±1.7 levels on a ~2.5 s period and a
   small glint drifts around the ring (~3 s), bottom half dead flat. Round 2's
   "~1 s pulse" was inferred from stills, not measured. Our 1.13 s orange
   pulse is stronger than theirs by design — keep it, do not "fix" it to 1 s.
9. **Pot label fades in over ~0.4 s** (10.0→10.4), then brightens again at the
   landing flash (~11.2–11.4 s). Round 2 said ~0.6 s.
10. **Pot jumps, it does not travel** — the pile is at bottom centre on the VS
    screen and at top centre on the board; no motion carries it across the cut.

**Adopted in this branch (new files, tested):** F2 banner (measured 2.1 s arc),
F1 legend (OUR MatchPoints values: coin 10, queen +25 — no X/160, our game has
no 160 target), D4 audio arc (opening sting + rising cascade + loudest accent
exactly at the 1.9 s landing).
**Adopted as patches below:** P1 (match.gd wiring + mode-hint swap + F5 name dim),
P2 (sfx.gd wrappers), P3 (vs_pairing.gd: arc call sites, continuous slot scroll,
2.1 s sparkle flash, OPTIONAL exit flourish), P4 (board_view.gd centre sunburst).
**Deliberately NOT adopted:** no turn timer (item 7 — our 20 s rule stays);
B1 bigger pieces (draw/physics coupling — needs a playtest round, not a look
patch); B2 piece ring design (user rule 2026-11-28 "no rim or ring" — needs a
user decision before any ring returns, even same-colour); A2 aim bar (costs
vertical space our 1280 viewport does not have); C1 emoji/quick-chat (needs
the broadcast relay + mute/report decision); D2 arena emblem (small, but the
VS banner is another worker's current area — leave for a later round);
guest play (product decision pending); voice/video chat + replay clips (future
features, not look items). Striker pulse (item 8): keep ours as-is.

---

## P1 — `scripts/match.gd`: wire banner + legend + mode-hint swap + F5 dim

### P1-a — member vars (after `var _points_label: Label = null`, ~line 103)

OLD:
```
var _points_label: Label = null
```
NEW:
```
var _points_label: Label = null
# Gold-check round 3 (F2/F1/F5): intro banner + point legend + mode-hint
# swap + non-turn name dimming. Nodes are created in _build_hud.
var _turn_banner: GoldCheckTurnBanner = null
var _point_legend: GoldCheckPointLegend = null
var _mode_hint_label: Label = null
var _opp_name_label: Label = null
var _my_name_label: Label = null
var _hint_timer := 0.0 # seconds left showing the mode hint (5 s at match start)
```

### P1-b — create legend + banner in `_build_hud` (between the assist chip and the `# Message banner` comment)

OLD:
```
	_assist_chip.offset_top = 256 if player_count == 4 else 196
	_assist_chip.offset_left = -200
	_assist_chip.offset_right = 200
	root.add_child(_assist_chip)
	# Message banner (centre of board): dark pill with a gold border
```
NEW:
```
	_assist_chip.offset_top = 256 if player_count == 4 else 196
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
		_point_legend.offset_top = 196
		_point_legend.offset_bottom = 244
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
	# Message banner (centre of board): dark pill with a gold border
```

### P1-c — mode-hint label in `_build_hud` (after `my_box.add_child(_points_label)`)

OLD:
```
	_points_label = UiKit.muted_label("", 18)
	_points_label.name = "PointsLine"
	_points_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	my_box.add_child(_points_label)
```
NEW:
```
	_points_label = UiKit.muted_label("", 18)
	_points_label.name = "PointsLine"
	_points_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	my_box.add_child(_points_label)
	# Gold-check round 3 (F2): mode hint shown under the own name for the
	# first 5 s of the match, then swapped for the live points line (their
	# cream tooltip -> own score, hard swap at 17.2 s).
	_mode_hint_label = UiKit.muted_label("Clear your coins — cover the queen to win", 16)
	_mode_hint_label.name = "ModeHint"
	_mode_hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mode_hint_label.visible = false
	my_box.add_child(_mode_hint_label)
```

### P1-d — show the banner in `_ready` (after `_update_hud()` / `_show_breaker_message(breaker)`)

OLD:
```
	_place_striker_for_turn()
	turn_time_max = _shot_time()
	turn_time_left = turn_time_max
	_update_hud()
	_show_breaker_message(breaker)
	_connect_net_signals()
```
NEW:
```
	_place_striker_for_turn()
	turn_time_max = _shot_time()
	turn_time_left = turn_time_max
	_hint_timer = 5.0
	_update_hud()
	_show_breaker_message(breaker)
	_show_turn_banner(breaker)
	_connect_net_signals()
```

### P1-e — `_show_turn_banner` + `_update_hint_swap` (new functions, place right after `_show_breaker_message`)

OLD:
```
func _show_breaker_message(breaker: int) -> void:
	if player_count == 4:
		var bname := String(players4[breaker].get("name", "Player")) if breaker < players4.size() else "Player"
		_show_message("%s breaks — their team plays WHITE" % bname, 2.5)
	else:
		_show_message("Breaker plays WHITE" if breaker == 0 else "Opponent breaks — plays WHITE", 2.5)
```
NEW: (same function, then append the two new ones)
```
func _show_breaker_message(breaker: int) -> void:
	if player_count == 4:
		var bname := String(players4[breaker].get("name", "Player")) if breaker < players4.size() else "Player"
		_show_message("%s breaks — their team plays WHITE" % bname, 2.5)
	else:
		_show_message("Breaker plays WHITE" if breaker == 0 else "Opponent breaks — plays WHITE", 2.5)

## Gold-check round 3 (F2): full-width "Your Turn" intro banner at match
## start (measured arc: fade-in 0.3 s, hold 1.3 s, fade-out 0.5 s). Their
## video shows it only for the turn holder; "Opponent's Turn" is our
## symmetric extension (unobserved — the recorded player broke first).
func _show_turn_banner(breaker: int) -> void:
	if _turn_banner == null:
		return
	if breaker == local_seat:
		_turn_banner.show_banner("Your Turn", "Clear your coins — cover the queen")
	else:
		_turn_banner.show_banner("Opponent's Turn", "Clear your coins — cover the queen")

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
```

### P1-f — hint timer in `_process` (after the `_msg_timer` block)

OLD:
```
	if _msg_timer > 0.0:
		_msg_timer -= delta
		if _msg_timer <= 0.0:
			_msg_pill.visible = false
```
NEW:
```
	if _msg_timer > 0.0:
		_msg_timer -= delta
		if _msg_timer <= 0.0:
			_msg_pill.visible = false
	if _hint_timer > 0.0:
		_hint_timer -= delta
		if _hint_timer <= 0.0:
			_update_hint_swap()
```

### P1-g — `_update_hud`: points line respects the hint window

OLD:
```
	if _points_label != null:
		if mode == "online":
			_points_label.text = MatchPoints.live_line(_my_coins_pocketed, local_covered_queen, _my_queen_pending)
			_points_label.visible = true
		else:
			_points_label.visible = false
```
NEW:
```
	if _points_label != null:
		if mode == "online":
			_points_label.text = MatchPoints.live_line(_my_coins_pocketed, local_covered_queen, _my_queen_pending)
			_points_label.visible = _hint_timer <= 0.0
		else:
			_points_label.visible = false
	_update_hint_swap()
```

### P1-h — `_update_hud`: legend visibility + F5 name dimming (after the assist-chip block at the end of `_update_hud`)

OLD:
```
	if Save.aim_assist_active():
		var left := Save.aim_assist_remaining_sec()
		_assist_chip.text = "✦ AIM-ASSIST %02d:%02d" % [left / 60, left % 60]
		_assist_chip.visible = true
	else:
		_assist_chip.visible = false
```
NEW:
```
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
		if _my_name_label != null:
			_my_name_label.add_theme_color_override("font_color", UiKit.TEXT if turn_seat == local_seat else Color(0.55, 0.55, 0.55))
```

### P1-i — store the name labels in `_build_hud` (two one-liners)

OLD (opponent name row):
```
	opp_top.add_child(opp_name)
```
NEW:
```
	opp_top.add_child(opp_name)
	_opp_name_label = opp_name
```

OLD (own name):
```
	var my_name := Label.new()
	my_name.text = Save.player_name + " (YOU)"
```
NEW:
```
	var my_name := Label.new()
	my_name.name = "MyName"
	my_name.text = Save.player_name + " (YOU)"
```
and OLD:
```
	my_top.add_child(my_name)
```
NEW:
```
	my_top.add_child(my_name)
	_my_name_label = my_name
```

---

## P2 — `scripts/sfx.gd`: arc wrappers (after `coin_drop()`)

OLD:
```
## Coin-drop sting (VS pairing screen, 2026-11-28): our own
## synthesised sound — a cascade of short metallic clinks as the
## pooled coins land in the pile. No audio file, nothing copied.
func coin_drop() -> void:
	_play(_coin_sting(), -5.0, 1.0)
```
NEW:
```
## Coin-drop sting (VS pairing screen, 2026-11-28): our own
## synthesised sound — a cascade of short metallic clinks as the
## pooled coins land in the pile. No audio file, nothing copied.
func coin_drop() -> void:
	_play(_coin_sting(), -5.0, 1.0)

## Gold-check round 3 (D4): the coin-drop AUDIO ARC — opening sting when
## the VS search starts, and a 2.4 s burst->rain arc (loudest at the pile
## landing) played at burst start. Replaces coin_drop() at pile time (see
## vs_pairing P3-a); coin_drop() stays for back-compat.
func coin_arc() -> void:
	_play(GoldCheckCoinArc.burst_rain_arc(), -5.0, 1.0)

func vs_opening_sting() -> void:
	_play(GoldCheckCoinArc.opening_sting(), -8.0, 1.0)
```

---

## P3 — `scripts/vs_pairing.gd`

### P3-a — arc call sites: play the arc at burst start, drop the pile-time sting

OLD (`_start_burst` head):
```
func _start_burst() -> void:
	state = State.BURST
	state_t = 0.0
	if _coin_layer == null:
		return
```
NEW:
```
func _start_burst() -> void:
	state = State.BURST
	state_t = 0.0
	# Gold-check round 3 (D4): the 2.4 s burst->rain audio arc starts here
	# (loudest at the landing); it replaces the pile-time sting.
	var sfx := get_node_or_null("/root/Sfx")
	if sfx != null and sfx.has_method("coin_arc"):
		sfx.coin_arc()
	if _coin_layer == null:
		return
```

OLD (`_form_pile` tail):
```
	_coin_layer.queue_redraw()
	# Coin-drop sting: our own synthesised sound (no copied audio).
	var sfx := get_node_or_null("/root/Sfx")
	if sfx != null and sfx.has_method("coin_drop"):
		sfx.coin_drop()
```
NEW:
```
	_coin_layer.queue_redraw()
	# (Gold-check round 3: no sting here any more — the burst->rain arc
	# started in _start_burst covers burst, rain and landing.)
```

### P3-b — continuous slot scroll (~0.7 s per face, measured) + opening sting at search start

OLD (const, ~line 44):
```
const SEARCH_CYCLE_S := 1.2 # placeholder cycles ~every 1.2 s
```
NEW:
```
const SLOT_SCROLL_S := 0.7 # one slot face scrolls past every ~0.7 s (measured, round 3)
const SPARKLE_PERIOD_S := 2.1 # VS sparkle flash every ~2.1 s (measured, round 3)
const SPARKLE_FLASH_S := 0.3 # flash length within the period
```

OLD (`var _cycle_t := 0.0`, ~line 67):
```
var _cycle_t := 0.0
```
NEW:
```
var _slot_phase := 0.0 # 0..1 scroll phase of the opponent slot (round 3)
```

OLD (AvatarView vars — add after `var placeholder_idx := 0`):
```
	var is_placeholder := true
	var placeholder_idx := 0
```
NEW:
```
	var is_placeholder := true
	var placeholder_idx := 0
	var slot_phase := 0.0 # 0..1 continuous scroll phase, set per frame (round 3)
```

OLD (AvatarView `_draw` placeholder branch):
```
		if is_placeholder:
			# Grey silhouette, tint cycling with the slot-machine
			# scroll so the slot visibly changes ~every 1.2 s.
			var tint := 0.42 + 0.10 * float(placeholder_idx % 3)
			var grey := Color(tint, tint, tint + 0.04)
			var c := size * 0.5
			draw_circle(c + Vector2(0, -size.y * 0.10), size.x * 0.17, grey)
			# Shoulders: a wide arc under the head.
			draw_arc(c + Vector2(0, size.y * 0.42), size.x * 0.30,
				PI * 1.15, PI * 1.85, 24, grey, size.x * 0.16)
```
NEW:
```
		if is_placeholder:
			# Grey silhouette, sliding down continuously with the
			# slot-machine scroll (slot_phase 0..1 per face, ~0.7 s)
			# and snapping back as the next face arrives; tint cycles
			# with the face index. (Round 3: the slot never sits still.)
			var tint := 0.42 + 0.10 * float(placeholder_idx % 3)
			var grey := Color(tint, tint, tint + 0.04)
			var c := size * 0.5 + Vector2(0, (slot_phase - 0.5) * size.y * 0.45)
			draw_circle(c + Vector2(0, -size.y * 0.10), size.x * 0.17, grey)
			# Shoulders: a wide arc under the head.
			draw_arc(c + Vector2(0, size.y * 0.42), size.x * 0.30,
				PI * 1.15, PI * 1.85, 24, grey, size.x * 0.16)
```

OLD (`setup_search` tail):
```
	state = State.SEARCHING
	state_t = 0.0
	_cycle_t = 0.0
	placeholder_index = 0
	pot_total = 0
	if _built:
		_refresh_cards()
		_layout()
```
NEW:
```
	state = State.SEARCHING
	state_t = 0.0
	_slot_phase = 0.0
	placeholder_index = 0
	pot_total = 0
	# Gold-check round 3 (D4): opening sting when the search starts.
	var sfx0 := get_node_or_null("/root/Sfx")
	if sfx0 != null and sfx0.has_method("vs_opening_sting"):
		sfx0.vs_opening_sting()
	if _built:
		_refresh_cards()
		_layout()
```

OLD (`_process` SEARCHING branch):
```
		State.SEARCHING:
			# Slot-machine cycle + twinkling VS sparkles.
			_cycle_t += delta
			if _cycle_t >= SEARCH_CYCLE_S:
				_cycle_t = 0.0
				placeholder_index += 1
				_refresh_cards()
			if _sparkle_label != null:
				_sparkle_label.modulate.a = 0.55 + 0.45 * sin(state_t * 4.0)
```
NEW:
```
		State.SEARCHING:
			# Slot-machine scroll (round 3): the opponent slot scrolls
			# CONTINUOUSLY — a face passes every ~0.7 s (measured) —
			# not a discrete swap every 1.2 s. The VS sparkle is a sharp
			# flash every ~2.1 s, not a 1.57 s sine pulse.
			_slot_phase += delta / SLOT_SCROLL_S
			if _slot_phase >= 1.0:
				_slot_phase -= 1.0
				placeholder_index += 1
				_refresh_cards()
			for card in _left_cards + _right_cards:
				var av: AvatarView = card["view"]
				if av.is_placeholder:
					av.slot_phase = _slot_phase
					av.queue_redraw()
			if _sparkle_label != null:
				var ph := fmod(state_t, SPARKLE_PERIOD_S)
				_sparkle_label.modulate.a = 1.0 if ph < SPARKLE_FLASH_S else 0.25
```
Note: the sparkle line change is included here (P3-b), so there is no separate P3-c hunk — the consts for it are in the P3-b const hunk above.

### P3-d — OPTIONAL: VS flash + converge/fade exit before the board cut (needs the Main handshake; apply only if `vs_pairing_test` Part B stays green)

Why optional: the cut today is driven by `Net.matched` (mesh up) — the exit
plays in the ~0.2 s before the board appears, so Main must wait for it, with a
0.5 s timeout fallback so a missed signal can never strand the player on the
VS screen. If the merge worker judges the handshake too risky, skip P3-d
entirely — the hard cut stays and nothing regresses.

vs_pairing.gd — OLD (enum, ~line 42):
```
enum State { SEARCHING, FOUND, BURST, RAIN, PILE }
```
NEW:
```
enum State { SEARCHING, FOUND, BURST, RAIN, PILE, EXIT }
```

vs_pairing.gd — OLD (signal, ~line 40):
```
signal back_pressed
```
NEW:
```
signal back_pressed
signal exit_ready
```

vs_pairing.gd — OLD (`state_name`, PILE branch):
```
		State.PILE:
			return "pile"
	return "?"
```
NEW:
```
		State.PILE:
			return "pile"
		State.EXIT:
			return "exit"
	return "?"
```

vs_pairing.gd — NEW function (place right after `_form_pile`, before the screenshot helper):
```
## Gold-check round 3 (OPTIONAL exit flourish): the VS letters flash
## white-hot (~11.9 s in their video) and the VS row shrinks + fades
## (~12.0-12.2 s), then exit_ready fires. 0.2 s total. Main must call
## this and await exit_ready (with its 0.5 s fallback) before cutting
## to the board — see main.gd P3-d. Never call when still SEARCHING.
func play_exit() -> void:
	if state == State.EXIT:
		return
	state = State.EXIT
	state_t = 0.0
```

vs_pairing.gd — NEW `_process` branch (add to the `match state:` block, after the PILE branch):
```
		State.EXIT:
			# VS flash (first half) then the row shrinks + fades out.
			if _vs_label != null:
				_vs_label.modulate = Color(2.5, 2.5, 2.5) if state_t < 0.1 else Color(1, 1, 1)
			if _row != null:
				var k := clampf(state_t / 0.2, 0.0, 1.0)
				_row.modulate.a = 1.0 - k
				_row.pivot_offset = _row.size * 0.5
				_row.scale = Vector2.ONE * (1.0 - 0.15 * k)
			if state_t >= 0.2:
				exit_ready.emit()
```

main.gd — OLD (`_on_matched`, `_vs_active` branch):
```
	if _vs_active:
		# Legacy-server path: `matched` can arrive without a prior
		# `match_found` (no VS pairing shown) — derive the pot from
		# the payload instead of the (never-set) VS total.
		if _vs_pot <= 0:
			_vs_pot = _pot_from_matched_payload(data)
		_start_match_from_vs(data)
		return
```
NEW:
```
	if _vs_active:
		# Legacy-server path: `matched` can arrive without a prior
		# `match_found` (no VS pairing shown) — derive the pot from
		# the payload instead of the (never-set) VS total.
		if _vs_pot <= 0:
			_vs_pot = _pot_from_matched_payload(data)
		# Gold-check round 3 (OPTIONAL exit flourish): only when a real
		# opponent was already found — never while still SEARCHING.
		# The 0.5 s timer is the fallback: if exit_ready never fires,
		# the board still opens. Delete this block to skip the flourish.
		if _vs != null and int(_vs.state) >= int(VsPairingScreen.State.FOUND):
			var _exited := false
			_vs.exit_ready.connect(func() -> void: _exited = true)
			_vs.play_exit()
			var _exit_timer := get_tree().create_timer(0.5)
			while not _exited and _exit_timer.time_left > 0.0:
				await get_tree().process_frame
		_start_match_from_vs(data)
		return
```

---

## P4 — `scripts/board_view.gd`: centre-circle sunburst (B3)

OLD (centre block, after the 54.0 arc):
```
	draw_arc(c, 70.0, 0, TAU, 64, accent, 3.0, true)
	draw_arc(c, 62.0, 0, TAU, 64, Color(accent, 0.45), 14.0, true)
	draw_arc(c, 54.0, 0, TAU, 64, accent, 3.0, true)
	draw_circle(c, 13.0, accent, true, -1.0, true)
```
NEW:
```
	draw_arc(c, 70.0, 0, TAU, 64, accent, 3.0, true)
	draw_arc(c, 62.0, 0, TAU, 64, Color(accent, 0.45), 14.0, true)
	draw_arc(c, 54.0, 0, TAU, 64, accent, 3.0, true)
	# Centre sunburst (Carrom Gold look-study round 2/3): 12 pale
	# triangles radiating inside the centre circle, our own wood-tone
	# shading at low alpha — no asset, no second colour. Drawn before
	# the red centre spot so the spot covers the triangle tips.
	for ti in range(12):
		var a0 := float(ti) * TAU / 12.0
		var a1 := a0 + TAU / 24.0
		draw_colored_polygon(PackedVector2Array([c, c + Vector2(cos(a0), sin(a0)) * 52.0, c + Vector2(cos(a1), sin(a1)) * 52.0]), Color(1.0, 0.95, 0.80, 0.10))
	draw_circle(c, 13.0, accent, true, -1.0, true)
```
Note: the board is cached (F2 static cache) — the sunburst is part of the static
paint, so it costs one draw per triangle at cache time and zero per frame.
Verify with `perf_fix_test` (painter still draws exactly once).
