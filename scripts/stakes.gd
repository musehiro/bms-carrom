class_name Stakes
extends RefCounted

## Virtual-coin staking for online matches (v5, Buddhika 2026-11-22).
## Pure logic — no UI, no Save access — so it is unit-testable.
##
## Rules (NO real money anywhere — stakes come only from coins earned
## in the game: ad ladder + online pots):
##   * FINAL rule (user, 2026-12-18 14:20-14:21 Colombo): in EVERY
##     coin-stake match the opponent must have put in EXACTLY the same
##     stake amount — random, stage, World Tour, invite and LAN alike.
##     Never pair different stakes. A real same-stake player is searched
##     for a full 10 seconds first; only then does a disguised bot drop
##     in carrying that same stake (BotIdentity), at a level about 2-3
##     below to 2 or more above the player's, with premium/paid items
##     matching that level and stake, playing superbly enough to win.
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

## Dec 18 (user, CORRECTED rule — supersedes BOTH his level±2 idea
## and the random-any-level rule implemented earlier that day): a
## player staking a LARGE amount is a BIG-LEVEL player who has
## earned his money and plays with a disc he PAID for — and the
## opponent is the same. So at high stake a real match pairs only
## players who BOTH qualify: level >= BIG_LEVEL_MIN (20, where the
## Platinum rank starts — Save.rank_name) AND an owned paid disc
## equipped (price > 0; the free starter classic/striker01 never
## qualifies). Among qualified players there is no level window
## (Lv20 may meet Lv45); an unqualified player is never paired
## with a real opponent at high stake. The disguised bot that
## fills the seat after the 10 s real search is the same way:
## big level + a big paid disc (BotIdentity). "High stake" is the
## existing top matchmaking band (band 2, stake >= 1000); every
## stage-table entry from Kandy Royal up and every World Tour fee
## is high stake by this one definition. Smaller stakes keep the
## ±2 window (±4 after 30 s) with no disc rule, and SAME LEVEL
## stays same-level only — at high stake it ALSO needs both sides
## qualified, so a same-level opponent is still a big-level player
## with a paid disc.
const HIGH_STAKE_MIN := 1000 # == BAND_LIMITS[1], the top band
const BIG_LEVEL_MIN := 20 # Platinum rank starts here (Save.rank_name)
# Legacy named discs that cost money (ShopData.STRIKERS price > 0).
# The 20 royal discs striker02..20 are paid; striker01 is free.
const PAID_LEGACY_DISCS := ["ivory", "crimson", "golden", "shadow",
	"bms_gold", "diamond"]

static func is_high_stake(stake: int) -> bool:
	return stake >= HIGH_STAKE_MIN

static func is_big_level(level: int) -> bool:
	return level >= BIG_LEVEL_MIN

## Is this disc id a disc that is bought with money (coins/gems)?
## Free starter (classic / striker01) and unknown ids: false.
static func is_paid_disc_id(disc_id: String) -> bool:
	if disc_id in PAID_LEGACY_DISCS:
		return true
	if disc_id.begins_with("striker") and disc_id.length() == 9:
		var n := int(disc_id.right(2))
		return n >= 2 and n <= 20 and disc_id == "striker%02d" % n
	return false

## Does this player qualify for a high-stake real match? Big level
## AND a paid disc equipped. When the owned list is known (local
## player, SQL profile) the disc must also be OWNED — a trial disc
## or a claimed-but-not-bought disc never qualifies. An empty
## owned list means ownership is not known here (ENet claim, bot
## identity) and only level + paid-disc type are judged.
static func high_stake_qualified(level: int, disc_id: String,
		owned_discs: Array = []) -> bool:
	if not is_big_level(level) or not is_paid_disc_id(disc_id):
		return false
	if not owned_discs.is_empty() and not owned_discs.has(disc_id):
		return false
	return true

## Level window for a random search: -1 = no window among
## big-level players (high stake), 0 = same level only (strict),
## else ±2 (±4 widened). The window alone never pairs anyone at
## high stake — levels_match / pair_allowed apply the big-level
## floor and the paid-disc rule on top of it.
static func level_window(stake: int, widen: bool = false, strict: bool = false) -> int:
	if strict:
		return 0
	if is_high_stake(stake):
		return -1
	return -1 if widen else 2 # Dec30 widened=any level

## May these two LEVELS be paired in a random search at this stake?
## High stake: both big level (no window between them). Strict:
## same level, and at high stake that level must be big. Below
## high stake: the ±2/±4 window. Discs are judged by pair_allowed.
static func levels_match(my_level: int, opp_level: int, stake: int, widen: bool = false, strict: bool = false) -> bool:
	if strict:
		if my_level != opp_level:
			return false
		return not is_high_stake(stake) or is_big_level(my_level)
	if is_high_stake(stake):
		return is_big_level(my_level) and is_big_level(opp_level)
	if widen:
		return true # Dec 30: same stake pairs any level
	return absi(my_level - opp_level) <= 2

## The full random-pairing rule (levels + discs) at this stake.
## High stake: BOTH sides qualified (big level + owned paid disc
## equipped) — strict also needs the same level. Below high
## stake: the level window only, discs never judged.
static func pair_allowed(my_level: int, my_disc: String,
		opp_level: int, opp_disc: String, stake: int,
		widen: bool = false, strict: bool = false,
		my_owned: Array = [], opp_owned: Array = []) -> bool:
	if not levels_match(my_level, opp_level, stake, widen, strict):
		return false
	if is_high_stake(stake):
		return high_stake_qualified(my_level, my_disc, my_owned) \
			and high_stake_qualified(opp_level, opp_disc, opp_owned)
	return true

static func band_for_stake(stake: int) -> int:
	if stake < BAND_LIMITS[0]:
		return 0
	if stake < BAND_LIMITS[1]:
		return 1
	return 2

## A stake is valid when it is between 0 and the player's balance.
## This is the INTERNAL rule (fixed stage/tour fees, an invite that
## mirrors the inviter, the broke panel's explicit FRIENDLY 0-stake
## choice) — it is NOT what a player may type into a stake entry.
static func valid_stake(stake: int, balance: int) -> bool:
	return stake >= 0 and stake <= balance

## Dec 19 (user, screenshot 6572): a stake ENTRY must carry a real
## amount. Tapping FIND OPPONENT with nothing entered used to walk
## straight into a 0-stake game, while a typed amount could fail to
## go in — exactly backwards. Every screen where the player enters
## a stake (2P / 4P / SAME LEVEL / Disc Pool / invite / LAN host+join
## — all of them open UiKit.stake_picker) requires 1..balance.
static func valid_entry_stake(stake: int, balance: int) -> bool:
	return stake >= 1 and stake <= balance

## Parse what the player typed in a stake entry. Commas and spaces
## are accepted ("5,000" is how the balance is shown on the home
## screen, so typing it that way must go in, not bounce). Returns
## {ok, stake, error}: ok only for a whole amount 1..balance;
## every refusal carries the plain prompt the picker shows.
static func parse_entry_stake(raw: String, balance: int) -> Dictionary:
	var cleaned := raw.strip_edges().replace(",", "").replace(" ", "")
	if cleaned == "":
		return {"ok": false, "stake": 0,
			"error": "Enter an amount to play — type your stake above."}
	if cleaned.length() > 9 or not cleaned.is_valid_int():
		return {"ok": false, "stake": 0,
			"error": "Enter a whole number of coins."}
	var stake := int(cleaned)
	if stake <= 0:
		return {"ok": false, "stake": 0,
			"error": "Enter an amount more than 0 coins to play."}
	if balance <= 0:
		return {"ok": false, "stake": 0,
			"error": "You have no coins to stake — watch an ad to earn coins, or play vs Bot free."}
	if stake > balance:
		return {"ok": false, "stake": 0,
			"error": "Stake must be 1 to %d coins (your balance)." % balance}
	return {"ok": true, "stake": stake, "error": ""}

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

## Dec 16 stage cards (user): ONE entry amount per stage, every
## player pays the SAME entry. 2P: both entries form the pot and
## the winner receives the whole pot. 4P: all four entries form
## the pot and EACH player on the winning pair receives half of it
## (so each winner gets 2x the entry back). No house cut, ever:
## pot == entry * players, per-winner == pot / winners.
static func stage_pot(entry: int, players: int) -> int:
	return maxi(0, entry) * (4 if players == 4 else 2)

static func stage_per_winner(entry: int, players: int) -> int:
	var pot := stage_pot(entry, players)
	return pot / 2 if players == 4 else pot

## Entry is allowed only when the balance covers it in full.
## Nothing is deducted here — the stake locks (deducts) only when
## the match board opens (MatchScreen._lock_entry_stake), so
## cancelling the search / VS screen costs nothing and needs no
## refund. A draw refunds the full entry (payout/payout_4p "draw"),
## and a match killed mid-play refunds via Save pending_stake
## recovery at next launch.
static func stage_can_enter(entry: int, balance: int) -> bool:
	return entry > 0 and balance >= entry

## ---- Dec 18 FINAL same-stake bot band (user 14:20-14:21) ----
## The disguised bot that drops in after the 10 s real search sits
## at a level about 2-3 BELOW to 2-or-more ABOVE the player's
## level (near or higher is fine). The roll below is weighted
## toward the player's level and above so it plays superbly and
## can genuinely win, while still sometimes sitting a little
## below like a real same-stake opponent would. SAME LEVEL stays
## exactly the player's level. At high stake the earlier Dec 18
## rule holds TOGETHER with this one: the bot is also big-level
## (Lv20+) with a paid disc, so the band floor rises to 20 (a
## small-level player staking big still meets a big-level bot).
const BOT_LEVEL_OFFSETS := [-3, -2, -1, 0, 0, 1, 1, 2, 2, 3, 4, 5]

static func bot_level_band(player_level: int, stake: int,
		strict: bool = false) -> Array:
	var p := maxi(1, player_level)
	if strict:
		return [p, p]
	var lo := maxi(1, p - 3)
	var hi := p + 5
	if is_high_stake(stake):
		# Dec 25 (user): levels ABOVE 20 must actually occur.
		# The old band was 20..25 for a small-level player and
		# the offset roll (player-3..player+5, clamped) always
		# landed on exactly Lv20 — a Lv7 player staking big
		# NEVER met Lv21+. Now the stake itself sets how big
		# the big-level opponent can be: the bigger the stake,
		# the higher the floor and ceiling (BotIdentity draws
		# inside this band, weighted toward its lower half).
		lo = maxi(lo, BIG_LEVEL_MIN)
		hi = maxi(hi, 32)
		if stake >= 10000:
			hi = maxi(hi, 38)
		if stake >= 40000:
			lo = maxi(lo, 24)
			hi = maxi(hi, 45)
		if stake >= 120000:
			lo = maxi(lo, 27)
			hi = maxi(hi, 50)
		if stake >= 300000:
			lo = maxi(lo, 30)
			hi = maxi(hi, 55)
		hi = maxi(hi, lo + 5)
	return [lo, hi]

static func bot_level_allowed(bot_level: int, player_level: int,
		stake: int, strict: bool = false) -> bool:
	var band := bot_level_band(player_level, stake, strict)
	return bot_level >= int(band[0]) and bot_level <= int(band[1])

## Premium item tier (1..20: boardNN / pucksetNN / strikerNN) for
## the fallback bot: the dearer of what its LEVEL would own and
## what its STAKE implies. Any coin stake at all means a paid
## disc (tier >= 2, never the free starter); bigger stakes carry
## visibly premium sets, up to the top set at World Tour summit
## fees. Level tier mirrors MatchDisplaySet.bot_set_for_level.
static func bot_item_tier(bot_level: int, stake: int) -> int:
	var tier := clampi(1 + (maxi(1, bot_level) - 1) / 2, 1, 20)
	if stake > 0:
		tier = maxi(tier, 2)
	if stake >= HIGH_STAKE_MIN:
		tier = maxi(tier, 10)
	if stake >= 10000:
		tier = maxi(tier, 13)
	if stake >= 40000:
		tier = maxi(tier, 16)
	if stake >= 120000:
		tier = maxi(tier, 18)
	if stake >= 300000:
		tier = 20
	return clampi(tier, 1, 20)

## The whole FINAL pairing rule in one place: exact same stake
## AND the level/disc rules (pair_allowed). Different stakes are
## refused at every amount, high or small.
static func match_allowed(my_level: int, my_disc: String, my_stake: int,
		opp_level: int, opp_disc: String, opp_stake: int,
		widen: bool = false, strict: bool = false,
		my_owned: Array = [], opp_owned: Array = []) -> bool:
	if my_stake != opp_stake:
		return false
	return pair_allowed(my_level, my_disc, opp_level, opp_disc,
		my_stake, widen, strict, my_owned, opp_owned)
