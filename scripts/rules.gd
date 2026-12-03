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
		"game_mode": MODE_DISCPOOL if game_mode == MODE_DISCPOOL else MODE_CLASSIC,
		"pocketed": [0, 0],
		"queen": "board",
		"queen_owner": -1,
		"due": [0, 0],
		"over": false,
		"winner": -1,
		"lose_reason": "",
		"shots_taken": 0,
	}

## Coins each side must pot to win: Disc Pool 4 (1v1) / 9 (2v2),
## Classic always 9.
static func pieces_per_side(state: Dictionary) -> int:
	if String(state.get("game_mode", MODE_CLASSIC)) == MODE_DISCPOOL:
		return DISCPOOL_PIECES_2V2 if int(state.get("players", 2)) == 4 else DISCPOOL_PIECES_1V1
	return CLASSIC_PIECES_PER_SIDE

## Disc Pool has no queen at all — the red piece never exists.
static func has_queen(state: Dictionary) -> bool:
	return String(state.get("game_mode", MODE_CLASSIC)) != MODE_DISCPOOL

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
static func announce_line(my_seat: int, breaker: int, breaker_name: String, player_count: int = 2) -> String:
	var state := {"breaker": breaker, "players": player_count}
	var mine := own_color(state, my_seat)
	if player_count == 4:
		var team_white := "their team plays WHITE"
		if breaker == my_seat:
			return "You break — your team plays WHITE — YOU ARE WHITE"
		return "%s breaks — %s — YOU ARE %s" % [breaker_name, team_white, mine.to_upper()]
	if breaker == my_seat:
		return "You break — YOU ARE WHITE"
	return "%s breaks — YOU ARE %s" % [breaker_name, mine.to_upper()]

## Resolve one completed stroke.
## pocketed_kinds: kinds pocketed this stroke, e.g. ["white", "queen"].
## striker_pocketed: whether the striker went in.
## Returns {"events": [ {"type": ...}, ... ]} and mutates `state`.
static func resolve_shot(state: Dictionary, pocketed_kinds: Array, striker_pocketed: bool) -> Dictionary:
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
	var queen_covered_this_shot := false
	if queen_pocketed and has_queen(state):
		if state["queen"] == "board" or state["queen"] == "returned":
			if own_before <= 0 and own_pocketed <= 0:
				# Queen before your first coin: she returns to the centre.
				state["queen"] = "returned"
				state["queen_owner"] = -1
				events.append({"type": "queen_early", "player": shooter})
			else:
				state["queen"] = "pending"
				state["queen_owner"] = shooter
				events.append({"type": "queen_pocketed", "player": shooter})
				# Same-stroke cover: an own coin pocketed on the same stroke.
				if own_pocketed > 0:
					state["queen"] = "covered"
					queen_covered_this_shot = true
					events.append({"type": "queen_covered", "player": shooter})
	# --- Cover from a previous stroke -----------------------------------
	elif has_queen(state) and state["queen"] == "pending" and int(state["queen_owner"]) == shooter:
		if own_pocketed > 0:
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

	# --- Foul: striker pocketed (ICF dues, simplified per doc 1.6) -------
	var foul_loses_turn := false
	if striker_pocketed:
		events.append({"type": "foul_striker", "player": shooter})
		if queen_pocketed and state["queen"] == "pending":
			# Striker + queen: queen back to centre, owe one, keep turn.
			state["queen"] = "returned"
			state["queen_owner"] = -1
			events.append({"type": "queen_returned", "player": shooter})
		if own_pocketed > 0:
			# Striker + own coins: those coins come back + one more due,
			# but the shooter KEEPS the turn.
			pocketed[team] = int(pocketed[team]) - own_pocketed
			due[team] = int(due[team]) + 1
			events.append({"type": "coins_returned", "player": shooter, "count": own_pocketed})
		else:
			# Striker alone (or with queen / opponent coin): lose turn + due.
			due[team] = int(due[team]) + 1
			foul_loses_turn = true
		# Settle dues immediately from coins already pocketed.
		while int(due[team]) > 0 and int(pocketed[team]) > 0:
			pocketed[team] = int(pocketed[team]) - 1
			due[team] = int(due[team]) - 1
			events.append({"type": "due_paid", "player": shooter})

	# --- Queen cover missed: the queen was pocketed on the shooter's
	#     previous stroke and this stroke (their very next one) pocketed no
	#     own coin, so she goes back to the centre. Classic only.
	if has_queen(state) and state["queen"] == "pending" and int(state["queen_owner"]) == shooter and not queen_pocketed and not queen_covered_this_shot:
		state["queen"] = "returned"
		state["queen_owner"] = -1
		events.append({"type": "queen_returned", "player": shooter})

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
	if int(pocketed[1 - team]) >= target and opp_pocketed > 0:
		state["over"] = true
		state["winner"] = 1 - team
		state["lose_reason"] = "pocketed_opponent_last"
		events.append({"type": "board_lost", "player": shooter, "reason": "pocketed_opponent_last"})
		return {"events": events}
	# Pot ALL your own pucks to win. Disc Pool: that is the whole
	# rule — no queen exists, so clearing your coins wins outright.
	# Classic: pocketing your last coin while the queen is still on
	# the board (uncovered) loses the board.
	if int(pocketed[team]) >= target:
		if String(state.get("game_mode", MODE_CLASSIC)) == MODE_DISCPOOL:
			state["over"] = true
			state["winner"] = shooter
			state["lose_reason"] = ""
			events.append({"type": "board_won", "player": shooter, "queen": false})
		elif state["queen"] == "covered" and int(state["queen_owner"]) == shooter:
			state["over"] = true
			state["winner"] = shooter
			state["lose_reason"] = ""
			events.append({"type": "board_won", "player": shooter, "queen": true})
		elif state["queen"] == "board" or state["queen"] == "returned" or state["queen"] == "pending":
			state["over"] = true
			state["winner"] = 1 - shooter
			state["lose_reason"] = "last_coin_queen_on_board"
			events.append({"type": "board_lost", "player": shooter, "reason": "last_coin_queen_on_board"})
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
		keep_turn = own_pocketed > 0 # striker + own coins keeps the turn
	elif own_pocketed > 0:
		keep_turn = true
	elif queen_covered_this_shot:
		keep_turn = true
	elif queen_pocketed and (state["queen"] == "pending" or state["queen"] == "covered"):
		# Pocketed the queen: shoot again to cover her.
		keep_turn = true
	if foul_loses_turn:
		keep_turn = false
	if keep_turn:
		events.append({"type": "turn_kept", "player": shooter})
	else:
		# Turn rotates around the table: 0→1 (singles) or 0→1→2→3→0 (doubles).
		state["turn"] = (shooter + 1) % int(state.get("players", 2))
		events.append({"type": "turn_passed", "player": state["turn"]})
	return {"events": events}

## Board score for the winning TEAM: Classic 1 per opponent coin left
## + 3 for a covered queen (doc 1.7). Disc Pool has no queen: the
## score is simply the coins the winning team pocketed. `winner` is a
## player; the queen points count when a player on the winning team
## covered her. Kept for display.
static func board_score(state: Dictionary, winner: int) -> int:
	var wteam := team_of(state, winner)
	if String(state.get("game_mode", MODE_CLASSIC)) == MODE_DISCPOOL:
		return int(state["pocketed"][wteam])
	var score := 9 - int(state["pocketed"][1 - wteam])
	if state["queen"] == "covered" and int(state["queen_owner"]) >= 0 and team_of(state, int(state["queen_owner"])) == wteam:
		score += 3
	return score
