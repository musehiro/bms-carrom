class_name Stakes
extends RefCounted

## Virtual-coin staking for online matches (v5, Buddhika 2026-11-22).
## Pure logic — no UI, no Save access — so it is unit-testable.
##
## Rules (NO real money anywhere — stakes come only from coins earned
## in the game: ad ladder + online pots):
##   * Before an online match each player chooses their own stake — any
##     amount from 0 up to their coin balance. No fixed amount, no forced
##     match of the opponent's stake.
##   * The pot = both stakes. The winner takes the whole pot (their stake
##     back + the loser's stake). On a draw both stakes are returned.
##   * The stake is LOCKED (deducted) when the match starts, never during
##     the search — cancelling the search costs nothing, and the practice
##     BOT fallback never takes a stake (solo pays zero anyway).
##   * Matchmaking bands exist only to find an opponent of a similar
##     stake size; the pot still uses each player's own stake.
##   * Solo vs AI has no staking (free practice, zero coins).

## Stake bands for matchmaking only: <250 -> 0, <1000 -> 1, else 2.
const BAND_LIMITS := [250, 1000]

static func band_for_stake(stake: int) -> int:
	if stake < BAND_LIMITS[0]:
		return 0
	if stake < BAND_LIMITS[1]:
		return 1
	return 2

## A stake is valid when it is between 0 and the player's balance.
static func valid_stake(stake: int, balance: int) -> bool:
	return stake >= 0 and stake <= balance

## v8.5 equal-stake random matchmaking (user rule, 2026-12-02): a
## random 2P/4P search pairs ONLY with players who staked the EXACT
## same amount — if the other side put less or more, they do NOT get
## matched. `players` is a matched payload's seat-ordered roster
## ([{..., "stake": int, ...}]); every stake must equal
## `expected_stake` (the stake I queued with). A roster entry with no
## stake field cannot be judged and is skipped — the server-side
## find_match filter is the real guarantee; this helper is the
## client-side guard, which only refuses what it can see. Invite
## matches are NOT covered: each player chooses their own stake there
## by design (see the header above).
static func random_match_stakes_agree(players: Array, expected_stake: int) -> bool:
	for p in players:
		if p is Dictionary and p.has("stake"):
			if int(p.get("stake", 0)) != expected_stake:
				return false
	return true

static func pot(your_stake: int, opp_stake: int) -> int:
	return your_stake + opp_stake

## Coins to ADD to the player's balance at match end. The stake was
## already deducted (locked) at match start, so:
##   "win"  -> the whole pot (own stake back + opponent's stake)
##   "loss" -> 0 (stake is gone)
##   "draw" -> own stake back (refund)
static func payout(your_stake: int, opp_stake: int, outcome: String) -> int:
	match outcome:
		"win":
			return your_stake + opp_stake
		"draw":
			return your_stake
		_:
			return 0

## 4-player doubles payout. `stakes` is all four players' stakes in seat
## order; `your_seat` is the local player's seat. The winning TEAM
## splits the whole pot equally between its two partners; a draw refunds
## every stake. `my_team_won` is true when the local player's team won.
## The pot is split equally; an odd leftover coin goes to the team's
## first seat (lowest seat number on the winning team).
static func pot_4p(stakes: Array) -> int:
	var total := 0
	for s in stakes:
		total += int(s)
	return total

static func payout_4p(stakes: Array, your_seat: int, outcome: String) -> int:
	var your_stake := int(stakes[your_seat]) if your_seat >= 0 and your_seat < stakes.size() else 0
	match outcome:
		"draw":
			return your_stake
		"win":
			var pot := pot_4p(stakes)
			var share := pot / 2
			var first_seat := 0 if (your_seat % 2) == 0 else 1
			if your_seat == first_seat and pot % 2 == 1:
				share += 1
			return share
		_:
			return 0

## v11 — win doubling (Buddhika: winner may DOUBLE online winnings by
## watching 2 rewarded ads). The doubled amount is the base pot x2 and
## is credited ONLY once both ads have been watched; before that the
## answer is 0 (not doubled yet). The extra pot comes from the ads, not
## from the opponent — the opponent's stake is never charged twice.
## Pure, so the win screen and the tests share exactly this math.
static func doubled_winnings(base_pot: int, ads_watched: int) -> int:
	if ads_watched >= 2 and base_pot > 0:
		return base_pot * 2
	return 0
