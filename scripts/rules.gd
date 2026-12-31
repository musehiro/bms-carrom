class_name CarromRules
extends RefCounted

## Pure rules state machine (design doc 1.5–1.7, 6.1).
## No UI, no physics — unit-testable. One board per match.
##
## State dictionary:
##   turn: player index (0..players-1; player 0 is the breaker and plays white)
##   players: 2 (singles) or 4 (doubles — teams: seats 0,2 vs 1,3)
##   pocketed: [team0_count, team1_count] — coins pocketed by each TEAM
##     (for singles, team == player, so this is unchanged behaviour)
##   queen: "board" | "pending" | "covered" | "returned"
##   queen_owner: player who pocketed the queen (-1 if none)
##   due: [n0, n1] — coins owed by each team (come back from next pocket)
##   over: bool, winner: -1/player, lose_reason: String

const MODE_CLASSIC := "classic"
const MODE_DISCPOOL := "discpool"
## Dec 21 (user): Freestyle — ANY piece (either colour, queen
## included) pocketed by either player/team counts for the
## shooter. No queen cover, no own-colour rule, no top
## piece-type indicators. Dec 21 night (user, 50,000-stake
## match): the old first-to-10 ended the match midway with
## pieces still on the board — WRONG. Freestyle now ends ONLY
## when every piece is pocketed (board cleared: 9+9+queen=19);
## the team holding more pieces then wins. Never early.
const MODE_FREESTYLE := "freestyle"
const FREESTYLE_TOTAL_PIECES := 19
## Disc Pool piece counts (own pucks each side): 4 in 1v1, 9 in 2v2.
const DISCPOOL_PIECES_1V1 := 4
const DISCPOOL_PIECES_2V2 := 9
## Classic: 9 coins each side.
const CLASSIC_PIECES_PER_SIDE := 9

static func fresh_state(breaker: int = 0, players: int = 2, game_mode: String = MODE_CLASSIC) -> Dictionary:
	return {
		"turn": breaker,
		"breaker": breaker,
		"players": players,
		"game_mode": game_mode if game_mode in [MODE_DISCPOOL, MODE_FREESTYLE] else MODE_CLASSIC,
		"pocketed": [0, 0],
		"queen": "board",
		"queen_owner": -1,
		"due": [0, 0],
		"over": false,
		"winner": -1,
		"lose_reason": "",
		"shots_taken": 0,
		# Dec 17 (user): the BOT team named here can never win on
		# pieces alone — it must cover the queen itself. -1 = off
		# (real online/human boards keep pure ICF: clearing after
		# the opponent covered her still wins).
		"queen_cover_required_team": -1,
	}

## Coins each side must pot to win: Disc Pool 4 (1v1) / 9 (2v2),
## Classic always 9.
static func pieces_per_side(state: Dictionary) -> int:
	if String(state.get("game_mode", MODE_CLASSIC)) == MODE_FREESTYLE:
		# No per-side target: the whole board (19) must clear.
		return FREESTYLE_TOTAL_PIECES
	if String(state.get("game_mode", MODE_CLASSIC)) == MODE_DISCPOOL:
		return DISCPOOL_PIECES_2V2 if int(state.get("players", 2)) == 4 else DISCPOOL_PIECES_1V1
	return CLASSIC_PIECES_PER_SIDE

## Disc Pool has no queen; Freestyle's queen is a plain piece
## (no cover rule) — both skip every queen-cover block.
static func has_queen(state: Dictionary) -> bool:
	return String(state.get("game_mode", MODE_CLASSIC)) == MODE_CLASSIC

static func is_freestyle(state: Dictionary) -> bool:
	return String(state.get("game_mode", MODE_CLASSIC)) == MODE_FREESTYLE

## Team of a player: singles → the player; doubles → seats 0,2 are team 0
## (white, the breaker's team) and seats 1,3 are team 1 (black).
static func team_of(state: Dictionary, player: int) -> int:
	if int(state.get("players", 2)) == 4:
		return int(player) % 2
	return int(player)

static func own_color(state: Dictionary, player: int) -> String:
	return "white" if team_of(state, player) == team_of(state, int(state["breaker"])) else "black"

static func opp_color(state: Dictionary, player: int) -> String:
	return "black" if team_of(state, player) == team_of(state, int(state["breaker"])) else "white"

## v8.4 colour announcement: one explicit line naming YOUR colour,
## computed from the breaker seat alone (2p local frame: breaker 0 =
## I break, 1 = opponent breaks; 4p: real seats, teams 0,2 vs 1,3).
## "You break — YOU ARE WHITE" / "<name> breaks — YOU ARE BLACK".
## 4p adds the team clause (the breaker’s team plays white).
static func announce_line(my_seat: int, breaker: int, breaker_name: String, player_count: int = 2, light_name: String = "WHITE", dark_name: String = "BLACK") -> String:
	# Dec 16 night (user): with a bought puck set the pieces are
	# gold/green/etc., so the announcement names the ACTUAL set
	# colours (light_name = breaker's side, dark_name = other).
	var state := {"breaker": breaker, "players": player_count}
	var mine := own_color(state, my_seat)
	var my_word := light_name if mine == "white" else dark_name
	if player_count == 4:
		var team_white := "their team plays %s" % light_name
		if breaker == my_seat:
			return "You break — your team plays %s — YOU ARE %s" % [light_name, my_word]
		return "%s breaks — %s — YOU ARE %s" % [breaker_name, team_white, my_word]
	if breaker == my_seat:
		return "You break — YOU ARE %s" % light_name
	return "%s breaks — YOU ARE %s" % [breaker_name, my_word]

## Resolve one completed stroke (proper stroke; the app has no
## improper-stroke input). Real Laws of Carrom (ICF): queen cover
## 92/95/96/97, striker+queen 98/99, cover-stroke striker 100/101,
## dues 72-75, turn 48, scoring 52-56, last-coin losses 103-107,
## break striker-no-touch 45c.
## Dec 18 (user 15:05-15:08, supersedes the ICF turn-keep in
## 73/75/98a/99a/101a): pocketing your own disc/striker is ALWAYS
## one of your own pocketed pieces back on the board AND the turn
## passes to the opponent — never back to the same player, no
## extra chance, even when a piece (or the queen) went in together
## with the disc. Everyone alike: human, opponent, direct Bot and
## matchmaking bot all resolve through this one function.
## pocketed_kinds: kinds pocketed this stroke, e.g. ["white", "queen"].
## striker_pocketed: whether the striker went in.
## break_no_touch_striker: break stroke pocketed the striker without
## touching any coin (Law 45c: lose turn, NO due).
## Returns {"events": [ {"type": ...}, ... ]} and mutates `state`.
## shield_cover (Dec 17 power): the shooter armed Shield and this
## stroke missed the queen cover — she stays pending and the
## shooter shoots once more to cover her, instead of her returning
## to the centre. It never covers her by itself and never saves a
## last-coin loss; every other Law is untouched.
static func resolve_shot(state: Dictionary, pocketed_kinds: Array, striker_pocketed: bool, break_no_touch_striker: bool = false, shield_cover: bool = false) -> Dictionary:
	var events: Array = []
	var shooter: int = state["turn"]
	var team := team_of(state, shooter)
	var own := own_color(state, shooter)
	var opp := opp_color(state, shooter)
	var pocketed: Array = state["pocketed"]
	var due: Array = state["due"]

	var own_before: int = pocketed[team]
	var own_pocketed := 0
	var opp_pocketed := 0
	var queen_pocketed := false
	if is_freestyle(state):
		# Any piece counts for the shooter, queen included — but
		# NEVER the striker itself. Dec 22 (user screenshot: match
		# ended with 3 pieces still on the board): match.gd passes
		# every pocketed kind INCLUDING "striker", and counting it
		# inflated pocketed[team] by 1 on every disc foul while a
		# real piece returned to the board, so the count hit 19
		# with pieces remaining. Classic/Disc Pool never counted
		# it (it matches neither colour); Freestyle must not either.
		for k in pocketed_kinds:
			if k != "striker":
				own_pocketed += 1
		queen_pocketed = pocketed_kinds.has("queen")
	else:
		for k in pocketed_kinds:
			if k == own:
				own_pocketed += 1
			elif k == opp:
				opp_pocketed += 1
			elif k == "queen":
				queen_pocketed = true

	state["shots_taken"] = int(state["shots_taken"]) + 1

	# --- Queen pocketed this stroke -------------------------------------
	# Disc Pool has no queen: this whole block is skipped there, so no
	# queen event can ever fire in a Disc Pool match.
	var queen_pending_cover: bool = has_queen(state) and state["queen"] == "pending" and int(state["queen_owner"]) == shooter # Dec31 cover-foul
	var queen_covered_this_shot := false
	var queen_ineligible := false # Law 95a/95b/95d: queen back + lose turn
	if queen_pocketed and has_queen(state):
		if state["queen"] == "board" or state["queen"] == "returned":
			if int(due[team]) > 0 or (own_before <= 0 and own_pocketed <= 0):
				# Law 95a/95b: queen before your first coin, or while a
				# due is outstanding: she returns, turn is lost.
				state["queen"] = "returned"
				state["queen_owner"] = -1
				queen_ineligible = true
				events.append({"type": "queen_early", "player": shooter, "reason": "due" if int(due[team]) > 0 else "early"})
			else:
				state["queen"] = "pending"
				state["queen_owner"] = shooter
				events.append({"type": "queen_pocketed", "player": shooter})
				# Law 97a same-stroke cover — except 97b: with all nine
				# own coins still on the board, ONE coin with the queen
				# only earns the right; she still needs a cover next
				# stroke. Two or more cover her at once.
				if own_pocketed > 0 and not (own_before <= 0 and own_pocketed == 1):
					state["queen"] = "covered"
					queen_covered_this_shot = true
					events.append({"type": "queen_covered", "player": shooter})
	# --- Cover from a previous stroke -----------------------------------
	elif has_queen(state) and state["queen"] == "pending" and int(state["queen_owner"]) == shooter:
		if striker_pocketed:
			# Dec 18 user rule (supersedes Law 101a): the disc went
			# in on the cover stroke, so there is no extra chance
			# to cover — the queen returns to the centre, one own
			# piece comes back (foul block below), turn passes.
			# Shield cannot save her from a disc foul either.
			state["queen"] = "returned"
			state["queen_owner"] = -1
			events.append({"type": "queen_returned", "player": shooter, "reason": "striker"})
		elif own_pocketed > 0:
			state["queen"] = "covered"
			queen_covered_this_shot = true
			events.append({"type": "queen_covered", "player": shooter})

	# --- Apply pocketed counts ------------------------------------------
	pocketed[team] = own_before + own_pocketed
	pocketed[1 - team] = int(pocketed[1 - team]) + opp_pocketed
	if own_pocketed > 0:
		events.append({"type": "own_pocketed", "player": shooter, "count": own_pocketed})
	if opp_pocketed > 0:
		events.append({"type": "opp_pocketed", "player": shooter, "count": opp_pocketed})

	# --- Striker + last coin(s): board LOST at once (Laws 108-112) -----
	# Dec 16 night championship audit: these used to fall through to
	# the normal foul return — but when the pocketed coin is a LAST
	# coin the Laws end the board against the shooter instead.
	# The demanded +1
	# for the striker is not applied (no demand step in the app;
	# same for every "if demanded" point). Due written off (55).
	if striker_pocketed and has_queen(state) and not break_no_touch_striker:
		var tgt := pieces_per_side(state)
		var own_last := own_pocketed > 0 and int(pocketed[team]) >= tgt
		var opp_last := opp_pocketed > 0 and int(pocketed[1 - team]) >= tgt
		var lose_reason := ""
		if queen_pocketed and own_last and opp_last:
			lose_reason = "queen_both_last_striker" # Law 109: lose by 3
		elif own_last and opp_last and state["queen"] == "covered":
			# Law 110 (shooter covered: lose by 1) / 112 (opponent
			# covered: lose by 3).
			lose_reason = "both_last_striker_queen_mine" if team_of(state, int(state["queen_owner"])) == team else "both_last_striker_queen_theirs"
		elif own_last and opp_last:
			lose_reason = "both_last_striker_queen_on_board" # 105 + striker
		elif own_last and not opp_last and not queen_pending_cover and (state["queen"] == "board" or state["queen"] == "returned"): # Dec31: cover foul -> white+queen return, no board loss
			lose_reason = "last_coin_striker_queen_on_board" # Law 108
		if lose_reason != "":
			state["over"] = true
			state["winner"] = 1 - team
			state["lose_reason"] = lose_reason
			events.append({"type": "foul_striker", "player": shooter})
			events.append({"type": "board_lost", "player": shooter, "reason": lose_reason})
			return {"events": events}

	# --- Foul: disc/striker pocketed (Dec 18 user rule) ----------------
	# ALWAYS: exactly one of the shooter's own pocketed pieces
	# returns to the board and the turn passes to the opponent —
	# disc alone, disc + own piece, disc + queen, disc + opponent
	# piece, human or bot. No extra chance ever. (Terminal
	# last-coin board losses above still end the board at once.)
	var foul_loses_turn := false
	if striker_pocketed and break_no_touch_striker and pocketed_kinds.is_empty():
		# Law 45c: break striker pocketed, touched nothing: lose the
		# turn, NO due/penalty (nothing pocketed yet to return).
		events.append({"type": "foul_striker", "player": shooter})
		foul_loses_turn = true
	elif striker_pocketed:
		events.append({"type": "foul_striker", "player": shooter})
		foul_loses_turn = true
		if queen_pocketed and not queen_ineligible and (state["queen"] == "pending" or state["queen"] == "covered"):
			# Queen (+ own coin) + disc: queen back to centre, not
			# covered, and the turn still passes (Dec 18 rule).
			state["queen"] = "returned"
			state["queen_owner"] = -1
			queen_covered_this_shot = false
			# Same-stroke "covered" never legally happened once the
			# striker fell too — drop that event (no toast/credit).
			for i in range(events.size() - 1, -1, -1):
				if String(events[i].get("type", "")) == "queen_covered":
					events.remove_at(i)
			events.append({"type": "queen_returned", "player": shooter, "reason": "striker"})
		if own_pocketed > 0:
			# Disc + own piece(s) together: the piece returns —
			# exactly one own piece comes back, turn passes.
			pocketed[team] = int(pocketed[team]) - 1
			events.append({"type": "coins_returned", "player": shooter, "count": 1})
		elif int(pocketed[team]) > 0:
			# Disc alone / with opponent or queen piece: one
			# previously pocketed own piece returns, turn passes.
			pocketed[team] = int(pocketed[team]) - 1
			events.append({"type": "due_paid", "player": shooter})
		else:
			# Nothing pocketed yet: the one piece is owed as a due,
			# paid from the next own piece pocketed. Turn passes.
			due[team] = int(due[team]) + 1

	# --- Queen cover missed: the queen was pocketed on the shooter's
	#     previous stroke and this stroke (their very next one) pocketed no
	#     own coin, so she goes back to the centre. Classic only.
	var queen_shielded := false
	if has_queen(state) and state["queen"] == "pending" and int(state["queen_owner"]) == shooter and not queen_pocketed and not queen_covered_this_shot:
		if shield_cover and not striker_pocketed:
			queen_shielded = true
			events.append({"type": "queen_shielded", "player": shooter})
		else:
			state["queen"] = "returned"
			state["queen_owner"] = -1
			events.append({"type": "queen_returned", "player": shooter, "reason": "cover_missed"})

	# --- Settle any outstanding due from a fresh pocket ------------------
	# (due owed from an earlier foul, paid from the first coin pocketed).
	while int(due[team]) > 0 and int(pocketed[team]) > 0 and not striker_pocketed:
		pocketed[team] = int(pocketed[team]) - 1
		due[team] = int(due[team]) - 1
		events.append({"type": "due_paid", "player": shooter})

	# --- Losing / winning conditions ------------------------------------
	# The target is pieces_per_side: 9 in Classic, 4 (1v1) / 9 (2v2)
	# in Disc Pool. Pocketing the opponent's LAST coin loses the board.
	# The winner is the opposing team's first seat (for singles that
	# is 1 - shooter).
	var target := pieces_per_side(state)
	# Law 102a/104a: own last + opponent last together, queen covered
	# by the shooter's team: shooter WINS (by 3), not a loss.
	if has_queen(state) and int(pocketed[team]) >= target and int(pocketed[1 - team]) >= target and opp_pocketed > 0 and state["queen"] == "covered" and int(state["queen_owner"]) >= 0 and team_of(state, int(state["queen_owner"])) == team:
		state["over"] = true
		state["winner"] = shooter
		state["lose_reason"] = ""
		events.append({"type": "board_won", "player": shooter, "queen": true})
		return {"events": events}
	if int(pocketed[1 - team]) >= target and opp_pocketed > 0:
		state["over"] = true
		state["winner"] = 1 - team
		state["lose_reason"] = "pocketed_opponent_last"
		events.append({"type": "board_lost", "player": shooter, "reason": "pocketed_opponent_last"})
		return {"events": events}
	# Freestyle (Dec 21 night, user): NEVER an early win. The
	# match ends only when ALL 19 pieces are pocketed (board
	# cleared, queen included); the team holding more pieces
	# wins (19 is odd, so no tie). A foul/due on the last piece
	# already returned one above, so the sum stays under 19 and
	# play continues with that piece back on the board.
	if is_freestyle(state):
		if int(pocketed[0]) + int(pocketed[1]) >= FREESTYLE_TOTAL_PIECES:
			var win_team := 0 if int(pocketed[0]) > int(pocketed[1]) else 1
			state["over"] = true
			# Winner seat: the shooter when their team cleared it,
			# else the winning team's first seat (4p-safe).
			state["winner"] = shooter if win_team == team else win_team
			state["lose_reason"] = ""
			events.append({"type": "board_won", "player": int(state["winner"]), "queen": false})
			return {"events": events}
		# Pieces remain: no win yet — fall through to turn passing
		# only (skip the Classic/Disc Pool target blocks below).
	# Pot ALL your own pucks to win. Disc Pool: that is the whole
	# rule — no queen exists, so clearing your coins wins outright.
	# Classic: pocketing your last coin while the queen is still on
	# the board (uncovered) loses the board.
	if not is_freestyle(state) and int(pocketed[team]) >= target:
		if String(state.get("game_mode", MODE_CLASSIC)) == MODE_DISCPOOL:
			state["over"] = true
			state["winner"] = shooter
			state["lose_reason"] = ""
			events.append({"type": "board_won", "player": shooter, "queen": false})
		elif state["queen"] == "covered" and int(state["queen_owner"]) >= 0 and team_of(state, int(state["queen_owner"])) == team:
			# Queen covered by me OR my doubles partner counts.
			state["over"] = true
			state["winner"] = shooter
			state["lose_reason"] = ""
			events.append({"type": "board_won", "player": shooter, "queen": true})
		elif state["queen"] == "board" or state["queen"] == "returned" or state["queen"] == "pending":
			state["over"] = true
			state["winner"] = 1 - team # opposing team's first seat (4p-safe)
			state["lose_reason"] = "last_coin_queen_on_board"
			events.append({"type": "board_lost", "player": shooter, "reason": "last_coin_queen_on_board"})
		elif int(state.get("queen_cover_required_team", -1)) == team:
			# Dec 17 (user, bot match): the bot pocketed only its
			# pieces, never the red, and was given the win. Never
			# again: a team under the queen-cover requirement that
			# clears its pieces without covering her itself LOSES
			# the board, even if the opponent covered her earlier.
			state["over"] = true
			state["winner"] = 1 - team
			state["lose_reason"] = "pieces_only_no_queen_cover"
			events.append({"type": "board_lost", "player": shooter, "reason": "pieces_only_no_queen_cover"})
		else:
			# Queen covered by the opponent earlier: you cleared your coins
			# but the queen is theirs — you still win the board on coins;
			# queen points go to nobody (loser never gets queen points).
			state["over"] = true
			state["winner"] = shooter
			state["lose_reason"] = ""
			events.append({"type": "board_won", "player": shooter, "queen": false})
		return {"events": events}

	# --- Turn passing ----------------------------------------------------
	var keep_turn := false
	if striker_pocketed:
		# Dec 18 user rule: disc pocketed = turn ALWAYS passes to
		# the opponent, even with a piece/queen pocketed together.
		keep_turn = false
	elif own_pocketed > 0:
		keep_turn = true
	elif queen_covered_this_shot:
		keep_turn = true
	elif queen_pocketed and (state["queen"] == "pending" or state["queen"] == "covered"):
		# Pocketed the queen: shoot again to cover her.
		keep_turn = true
	elif queen_shielded:
		# Shield held her: the same shooter covers her next stroke.
		keep_turn = true
	if foul_loses_turn or queen_ineligible:
		keep_turn = false
	if keep_turn:
		events.append({"type": "turn_kept", "player": shooter})
	else:
		# Turn rotates around the table: 0→1 (singles) or 0→1→2→3→0 (doubles).
		state["turn"] = (shooter + 1) % int(state.get("players", 2))
		events.append({"type": "turn_passed", "player": state["turn"]})
	return {"events": events}

## Board score for the winning TEAM (Laws 52-55, 103-107): Classic
## 1 per opponent coin left + 3 for the queen only when the winner
## covered her, only while the winner's game score is <= 21 (at 22+
## the queen adds nothing), max 12, outstanding dues written off.
## Last-coin losses score by the Laws, not by coins left.
## `winner_score_before` is the winner's game total before this
## board (one-board app matches pass 0). Disc Pool: coins pocketed.
static func board_score(state: Dictionary, winner: int, winner_score_before: int = 0) -> int:
	var wteam := team_of(state, winner)
	if String(state.get("game_mode", MODE_CLASSIC)) in [MODE_DISCPOOL, MODE_FREESTYLE]:
		return int(state["pocketed"][wteam])
	var queen_pts := 3 if winner_score_before < 22 else 0
	var reason := String(state.get("lose_reason", ""))
	if reason == "pieces_only_no_queen_cover" or reason == "last_coin_queen_on_board" or reason == "last_coin_striker_queen_on_board" or reason == "queen_both_last_striker" or reason == "both_last_striker_queen_theirs" or reason == "both_last_striker_queen_on_board":
		return queen_pts if queen_pts > 0 else 1 # Laws 107-109/112: lose by 3 (1 at 22+)
	if reason == "both_last_striker_queen_mine":
		return 1 # Law 110: lose by 1
	var score := 9 - int(state["pocketed"][1 - wteam])
	if state["queen"] == "covered" and int(state["queen_owner"]) >= 0 and team_of(state, int(state["queen_owner"])) == wteam:
		score += queen_pts
	elif reason == "pocketed_opponent_last" and state["queen"] != "covered":
		# Law 103a/106a: opponent's last pocketed with queen still on
		# the board: lose by own coins left + queen value.
		score += queen_pts
	return mini(score, 12)
