extends RefCounted

## Dec 15 + Dec 18 (user): a bot fills the empty seat(s) ONLY if
## no real player is found within a full 10 seconds of real
## searching — every random matchmaking mode/page (2p, 4p and
## World Tour included), no instant match anywhere. It must NOT be recognisable as
## a bot — name only, NEVER labelled "Bot". Its XP is the
## player's or only a little higher (+10/+12/+20 XP, so level
## equal or about one level up — never a huge maximum) and it
## plays at that level. EXCEPTION (Dec 18 CORRECTED high-stake
## rule, superseding the random-any-level rule from earlier that
## day): a large-amount player is a BIG-LEVEL player with a disc
## he paid for, the opponent is the same, and the bot that drops
## in after the 10 s wait is exactly the same way — so at a high
## stake (Stakes.HIGH_STAKE_MIN) the fallback bot is a random
## BIG level (Stakes.BIG_LEVEL_MIN..45) carrying the big paid
## disc for that level, never a beginner with the free disc.
## Dec 17 (user): NO real-looking face pictures — the face pool
## is removed. The profile pic is a CARTOON icon from the same
## 80 real players choose from (AvatarCatalog), picked at random
## from the icons unlocked at the BOT's level (20 free cute +
## one epic per 10 levels), so it looks exactly like a real
## player of that level. Name + small flag stay: Indian name +
## India flag or American name + US flag, by claimed slot.
## ONLY for this matchmaking fallback, never for Bot mode.
## Dedicated Bot mode is a different case the player chooses
## knowingly: it plainly shows BOT (solo names in main.gd).

const IDENTITY_POOL_SIZE := 40 # server-claimed slots: 20 Indian + 20 American
const SLOTS_PER_COUNTRY := 20
# Name pools split by slot, so the 40 claimed identities keep a
# stable mix of male/female names (slot lists from Dec 15).
const INDIAN_MALE_FACES := [1, 3, 4, 5, 7, 9, 11, 13, 14, 16, 18, 19]
const INDIAN_MALE_NAMES := ["Arjun", "Rohan", "Vikram", "Kabir",
	"Rahul", "Imran", "Amit", "Rajesh", "Sanjay", "Aditya",
	"Manish", "Varun", "Kiran", "Nikhil", "Suraj"]
const INDIAN_FEMALE_NAMES := ["Priya", "Sneha", "Ananya", "Meera",
	"Divya", "Fatima", "Kavita", "Pooja", "Neha", "Shreya",
	"Deepika", "Anjali", "Ritu", "Sana"]
const AMERICAN_MALE_FACES := [2, 4, 5, 8, 10, 11, 15, 16, 18, 19]
const AMERICAN_MALE_NAMES := ["Lucas", "Liam", "Noah", "Mason",
	"Ethan", "James", "Benjamin", "Henry", "Jack", "Owen",
	"Ryan", "Luke", "Adam", "Caleb"]
const AMERICAN_FEMALE_NAMES := ["Emma", "Olivia", "Ava", "Sophia",
	"Isabella", "Mia", "Charlotte", "Amelia", "Harper", "Ella",
	"Grace", "Chloe", "Lily", "Zoe"]
const XP_PER_LEVEL := 500 # mirrors Save.XP_PER_LEVEL
# High-stake bot level pool: BIG_LEVEL_MIN..45 (mirrors
# Stakes.BIG_LEVEL_MIN — this file is preloaded standalone, so the
# number is repeated here and pinned by the verify test). 45 is
# where difficulty reaches Master (difficulty_for) — a higher
# shown level would play no stronger. Every level in the pool is
# equally likely: a Lv20 Platinum and a Master are both possible
# big-stake opponents, each with that level's paid disc
# (MatchDisplaySet.bot_set_for_level: Lv20 -> striker05, dearer
# only as level rises — never the free starter, and never a
# multi-million disc a Lv20 could not have earned yet).
const BIG_LEVEL_MIN := 20
const RANDOM_LEVEL_MAX := 45

const NAMES := ["Arjun", "Priya", "Rohan", "Sneha", "Vikram", "Ananya",
	"Kabir", "Meera", "Rahul", "Divya", "Imran", "Fatima", "Chen Wei",
	"Li Na", "Kenji", "Yuki", "Min Jun", "Seo Yeon", "Diego", "Lucia",
	"Mateo", "Sofia", "Lucas", "Emma", "Liam", "Olivia", "Noah", "Ava",
	"Ahmed", "Layla", "Omar", "Zainab", "Ivan", "Natasha", "Piotr",
	"Anna", "Marco", "Giulia", "Hans", "Greta", "Kasun", "Nimal",
	"Sanduni", "Tharindu", "Chamari", "Ruwan", "Dilshan", "Hashini",
	"Carlos", "Maria", "Joao", "Beatriz", "Andrei", "Elena"]

## [country, stripe colours top->bottom (or left->right), vertical]
const COUNTRIES := [
	["India", [Color(0.95, 0.55, 0.15), Color(1, 1, 1), Color(0.1, 0.5, 0.2)], false],
	["Sri Lanka", [Color(0.55, 0.1, 0.15), Color(0.95, 0.75, 0.2), Color(0.1, 0.45, 0.25)], false],
	["Pakistan", [Color(0.05, 0.35, 0.2), Color(1, 1, 1)], true],
	["Bangladesh", [Color(0.0, 0.42, 0.35), Color(0.85, 0.15, 0.2)], false],
	["Nepal", [Color(0.75, 0.1, 0.2), Color(0.1, 0.2, 0.6)], false],
	["China", [Color(0.85, 0.1, 0.15), Color(0.95, 0.8, 0.2)], false],
	["Japan", [Color(1, 1, 1), Color(0.8, 0.1, 0.2), Color(1, 1, 1)], false],
	["South Korea", [Color(1, 1, 1), Color(0.8, 0.1, 0.2), Color(0.1, 0.25, 0.7)], false],
	["Thailand", [Color(0.65, 0.1, 0.2), Color(1, 1, 1), Color(0.1, 0.15, 0.45), Color(1, 1, 1), Color(0.65, 0.1, 0.2)], false],
	["Indonesia", [Color(0.85, 0.1, 0.15), Color(1, 1, 1)], false],
	["Malaysia", [Color(0.8, 0.05, 0.15), Color(1, 1, 1), Color(0.05, 0.05, 0.5)], false],
	["Philippines", [Color(0.1, 0.25, 0.7), Color(0.85, 0.1, 0.15)], false],
	["Vietnam", [Color(0.85, 0.1, 0.15), Color(0.95, 0.85, 0.2)], false],
	["UAE", [Color(0.0, 0.5, 0.25), Color(1, 1, 1), Color(0.1, 0.1, 0.1)], false],
	["Saudi Arabia", [Color(0.0, 0.45, 0.25), Color(1, 1, 1)], false],
	["Qatar", [Color(0.5, 0.05, 0.2), Color(1, 1, 1)], true],
	["Kuwait", [Color(0.0, 0.5, 0.25), Color(1, 1, 1), Color(0.85, 0.1, 0.15)], false],
	["Egypt", [Color(0.85, 0.1, 0.15), Color(1, 1, 1), Color(0.1, 0.1, 0.1)], false],
	["Turkey", [Color(0.85, 0.1, 0.15), Color(1, 1, 1)], false],
	["Russia", [Color(1, 1, 1), Color(0.1, 0.25, 0.7), Color(0.85, 0.1, 0.15)], false],
	["Ukraine", [Color(0.15, 0.45, 0.85), Color(0.95, 0.85, 0.2)], false],
	["Poland", [Color(1, 1, 1), Color(0.85, 0.1, 0.2)], false],
	["Germany", [Color(0.1, 0.1, 0.1), Color(0.85, 0.1, 0.15), Color(0.95, 0.8, 0.2)], false],
	["France", [Color(0.1, 0.2, 0.6), Color(1, 1, 1), Color(0.85, 0.1, 0.2)], true],
	["Italy", [Color(0.0, 0.55, 0.3), Color(1, 1, 1), Color(0.85, 0.1, 0.15)], true],
	["Spain", [Color(0.85, 0.1, 0.15), Color(0.95, 0.8, 0.2), Color(0.85, 0.1, 0.15)], false],
	["Portugal", [Color(0.0, 0.5, 0.25), Color(0.85, 0.1, 0.15)], true],
	["Netherlands", [Color(0.85, 0.1, 0.15), Color(1, 1, 1), Color(0.1, 0.25, 0.6)], false],
	["United Kingdom", [Color(0.05, 0.1, 0.45), Color(0.85, 0.1, 0.2), Color(1, 1, 1)], false],
	["USA", [Color(0.75, 0.1, 0.2), Color(1, 1, 1), Color(0.1, 0.15, 0.5)], false],
	["Canada", [Color(0.85, 0.1, 0.15), Color(1, 1, 1), Color(0.85, 0.1, 0.15)], true],
	["Mexico", [Color(0.0, 0.5, 0.3), Color(1, 1, 1), Color(0.85, 0.1, 0.15)], true],
	["Brazil", [Color(0.0, 0.6, 0.3), Color(0.95, 0.85, 0.2), Color(0.1, 0.25, 0.7)], false],
	["Argentina", [Color(0.45, 0.75, 0.95), Color(1, 1, 1), Color(0.45, 0.75, 0.95)], false],
	["Australia", [Color(0.05, 0.1, 0.5), Color(0.85, 0.1, 0.2), Color(1, 1, 1)], false],
	["South Africa", [Color(0.85, 0.1, 0.15), Color(1, 1, 1), Color(0.1, 0.25, 0.7)], false],
	["Nigeria", [Color(0.0, 0.55, 0.3), Color(1, 1, 1), Color(0.0, 0.55, 0.3)], true],
	["Kenya", [Color(0.1, 0.1, 0.1), Color(0.85, 0.1, 0.15), Color(0.0, 0.5, 0.25)], false],
]

## Fresh identity for one matchmaking-fallback bot. XP equals the
## player's or is only +10/+12/+20 higher, so the level is equal
## or about one level up — never a huge maximum.
static func make(player_level: int, player_xp: int = -1, bot_matches_played: int = -1) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	return make_with_index(rng.randi_range(0, IDENTITY_POOL_SIZE - 1), player_level, player_xp, false, -1, false, bot_matches_played)

## Identity for one SPECIFIC claimed slot (Dec 15 bot
## uniqueness, server lock verified live Dec 17: the server
## claims one of the 40 identities atomically — one identity,
## one match — then the client builds that name/flag; the
## cartoon icon is random among the bot level's unlocked icons,
## like a real player choosing their own).
static func make_with_index(identity_index: int, player_level: int, player_xp: int = -1, high_stake: bool = false, stake: int = -1, strict: bool = false, bot_matches_played: int = -1) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	identity_index = clampi(identity_index, 0, IDENTITY_POOL_SIZE - 1)
	# 0-19 Indian, 20-39 American. Name + flag match each other.
	var indian := identity_index < SLOTS_PER_COUNTRY
	var slot_no := (identity_index % SLOTS_PER_COUNTRY) + 1
	var male_slots: Array = INDIAN_MALE_FACES if indian else AMERICAN_MALE_FACES
	var name_pool: Array
	if indian:
		name_pool = INDIAN_MALE_NAMES if male_slots.has(slot_no) else INDIAN_FEMALE_NAMES
	else:
		name_pool = AMERICAN_MALE_NAMES if male_slots.has(slot_no) else AMERICAN_FEMALE_NAMES
	var name: String = name_pool[rng.randi_range(0, name_pool.size() - 1)]
	# A number suffix sometimes, like real players use.
	if rng.randf() < 0.35:
		name += str(rng.randi_range(2, 99))
	var country: Array = ["India",
		[Color(0.95, 0.55, 0.15), Color(1, 1, 1), Color(0.1, 0.5, 0.2)], false] if indian else ["USA",
		[Color(0.75, 0.1, 0.2), Color(1, 1, 1), Color(0.75, 0.1, 0.2),
			Color(1, 1, 1), Color(0.75, 0.1, 0.2), Color(1, 1, 1),
			Color(0.75, 0.1, 0.2)], false]
	var xp: int
	var level: int
	if stake >= 0:
		# Dec 18 FINAL same-stake rule: level about 2-3 below to
		# 2-or-more above the player's (weighted near/higher so
		# it plays superbly and can win); SAME LEVEL = exactly
		# the player's level; high stake ALSO big-level (band
		# floor 20). XP sits inside that level's band like a real
		# player's would; icon/difficulty/items derive from it.
		var band := Stakes.bot_level_band(player_level, stake, strict)
		if strict:
			level = maxi(1, player_level)
		elif Stakes.is_high_stake(stake):
			# Dec 25 (user): draw INSIDE the big-level band so
			# levels above 20 truly occur (the old player-offset
			# roll clamped to exactly Lv20 for any player under
			# Lv15). Weighted toward the band's lower half —
			# Lv21-28 common at ordinary high stakes, Masters
			# rarer, top stakes reaching Lv40+ — like a real
			# big-stake lobby, never always the same Lv20.
			var lo := int(band[0])
			var hi := int(band[1])
			level = clampi(lo + int(pow(rng.randf(), 1.35)
				* float(hi - lo + 1)), lo, hi)
		else:
			var offset: int = Stakes.BOT_LEVEL_OFFSETS[
				rng.randi_range(0, Stakes.BOT_LEVEL_OFFSETS.size() - 1)]
			level = clampi(maxi(1, player_level) + offset,
				int(band[0]), int(band[1]))
		xp = (level - 1) * XP_PER_LEVEL + rng.randi_range(0, XP_PER_LEVEL - 1)
	elif high_stake:
		# Legacy callers without a stake: random BIG level with a
		# big paid disc (Dec 18 corrected high-stake rule).
		level = rng.randi_range(BIG_LEVEL_MIN, RANDOM_LEVEL_MAX)
		xp = (level - 1) * XP_PER_LEVEL + rng.randi_range(0, XP_PER_LEVEL - 1)
	else:
		var roll := rng.randf()
		var xp_bonus := 0
		if roll < 0.40:
			xp_bonus = 0
		elif roll < 0.65:
			xp_bonus = 10
		elif roll < 0.85:
			xp_bonus = 12
		else:
			xp_bonus = 20
		var base_xp := player_xp if player_xp >= 0 else (maxi(1, player_level) - 1) * XP_PER_LEVEL
		xp = base_xp + xp_bonus
		level = xp / XP_PER_LEVEL + 1
	var own_set: Dictionary
	var item_tier := clampi(1 + maxi(1, level) / 5, 1, 20)
	if stake >= 0:
		# Equipment matching the bot's LEVEL (Dec 31 user:
		# stake never buys a low-level bot an expensive disc).
		# SAME LEVEL
		# (strict, Dec 22 user): level AND items/disc are the
		# player's own level exactly — the stake must not push
		# the disc above what that level owns.
		var tier := item_tier if strict else Stakes.bot_item_tier(level, stake)
		item_tier = tier
		own_set = {"board": "board%02d" % tier,
			"puck": "puckset%02d" % tier,
			"striker": "striker%02d" % tier}
	else:
		own_set = preload(
			"res://scripts/match_display_set.gd").bot_set_for_level(level)
		item_tier = clampi(int(String(own_set["striker"]).right(2)), 1, 20)
	return {
		"name": name,
		"level": level,
		"xp": xp,
		"country": String(country[0]),
		"flag_stripes": country[1],
		"flag_vertical": bool(country[2]),
		"identity_index": identity_index,
		"avatar_id": AvatarCatalog.random_unlocked_id(level, rng),
		"flag_kind": "india" if indian else "usa",
		"difficulty": effective_difficulty(level, bot_matches_played),
		"onboarding_easy": is_onboarding(bot_matches_played),
		"disc_tier": item_tier,
		"bot_matches_at_start": bot_matches_played,
		# Its OWN bought set/disc for its level (Dec 18 own-disc
		# rule) — at high stake this is always a big paid disc.
		"board": String(own_set["board"]),
		"puck": String(own_set["puck"]),
		"striker": String(own_set["striker"]),
		"stake": maxi(0, stake), # carries the exact same stake
		"is_matchmaking_bot": true, # normal rewards, name only
	}

## Plays at its level (Dec 17, user): difficulty scales with the
## bot's LEVEL — higher level, very good and hard to beat, but
## always beatable (CarromAI error never reaches zero, even at
## Master). A Lv 2 bot is a beginner like the Lv 2 player meeting
## it; a Lv 30 bot is an Expert; Lv 45+ is a Master. Normally the
## bot's level is the player's or about one higher; at high stake
## it is a random BIG level (Dec 18 corrected rule) — either way
## it plays true to the level
## it shows. Nothing is rigged — a player who plays very well can
## still win at every level.
static func difficulty_for(bot_level: int, _player_level: int) -> int:
	# Dec 22 (user): skill must MATCH the shown level — he saw a
	# Lv20 bot with a good disc play poorly. Bands moved down so
	# Lv20 is Expert (was Advanced with inflated error), Lv30+
	# Master; low levels stay genuinely weak. Still beatable at
	# every tier (CarromAI miss chance never reaches zero), and
	# a much higher-level bot mostly wins (simulated in
	# dec22_bot_difficulty verify).
	var lv := maxi(1, bot_level)
	if lv <= 2:
		return 0 # Easy
	if lv <= 5:
		return 1 # Medium
	if lv <= 9:
		return 2 # Hard
	if lv <= 16:
		return 3 # Advanced
	if lv <= 29:
		return 4 # Expert
	return 5 # Master

## Dec 22 (user): the first ~5 bot matches of a player's life
## are VERY easy (win/learn); after that the bot plays true to
## its level — harder, genuinely winnable AND losable.
## bot_matches_played is the count BEFORE this match (Save);
## -1 = unknown (legacy callers/tests) = normal strength.
const ONBOARDING_BOT_MATCHES := 5

static func is_onboarding(bot_matches_played: int) -> bool:
	return bot_matches_played >= 0 and bot_matches_played < ONBOARDING_BOT_MATCHES

static func effective_difficulty(bot_level: int, bot_matches_played: int) -> int:
	if is_onboarding(bot_matches_played):
		return 0 # Easy tier + CarromAI onboarding error on top
	return difficulty_for(bot_level, bot_level)

## 4P: the player's PARTNER bot must not be onboarding-weak
## (that would lose the match for the new player) — only the
## opposing bots are very easy in the first ~5 matches.
static func apply_partner_strength(identity: Dictionary) -> Dictionary:
	var out := identity.duplicate()
	out["difficulty"] = difficulty_for(int(out.get("level", 1)), int(out.get("level", 1)))
	out["onboarding_easy"] = false
	return out
