extends Node

## Save — autoload. Local persistence for coins, gems, XP, level, shop items,
## settings, daily streak, aim-assist and match stats.
## File: user://bms_carrom_save.cfg (Godot ConfigFile).

const SAVE_PATH := "user://bms_carrom_save.cfg"

# Economy (v5, design doc 6.3 — Buddhika 2026-11-22):
# The ONLY coin sources are the rewarded-ad ladder and online-match
# stakes. Solo vs AI is free practice and pays ZERO coins, win or lose.
# No free grants anywhere: no comeback coins, no level-up coins, and the
# daily bonus is only claimable by watching an ad. At zero coins the only
# way back is watching ads (the ladder).
# v10-lucky: the ONE exception — a free Lucky Shot spin once a day
# (own reward table 50/100/150/250/400, capped by a 24 h cooldown).
# It grants through the same Save.add_coins path as everything else.
# GEMS (v10.4, user 2026-12-05 — like the reference video): the premium
# currency. Earned scarce and capped — Daily Rewards Day 5, Lucky Shot
# prizes, BMS Pass tiers — and bought with real money in the Shop (gem
# packs; live billing wiring comes later, see the Shop). Spent on chests
# and premium items. NEVER granted by matches or level-ups, so a
# zero-balance player cannot farm gems from free solo play.
const STARTING_COINS := 100000
const STARTING_GEMS := 0 # Rev 7: start 100,000 coins / 0 gems
const XP_PER_MATCH := 100
const XP_PER_WIN := 50
const XP_PER_QUEEN := 25
const XP_PER_LEVEL := 500

# Rewarded-ad ladder (v10.8 x100): per-tier coin payout grows with
# each tier claimed today — 1st +15,000, 2nd +20,000, 3rd +25,000,
# 4th +30,000, 5th and beyond +40,000. Resets at midnight (local day).
# Total rewarded-ad coins are capped at 250,000/day (38 ads to reach it
# on the FREE COINS ladder: tiers pay 15,000+20,000+25,000+30,000+40,000
# = 130,000 over 2+3+4+5+6 = 20 ads, then three more +40,000 claims at
# 6 ads each = 18 ads), so the ladder cannot be farmed without limit.
const AD_LADDER := [15000, 20000, 25000, 30000, 40000]
## Ads each ladder tier needs before its amount is paid (FREE COINS
## ladder only — every other rewarded ad still pays one tier per ad).
## Tier 1 (+15,000) needs 2 ads, tier 2 (+20,000) needs 3, then 4, 5, 6:
## the bigger the amount, the more ads it takes to earn it.
const AD_LADDER_ADS := [2, 3, 4, 5, 6]
const DAILY_AD_COIN_CAP := 250000

var coins: int = STARTING_COINS
var gems: int = STARTING_GEMS # v10.4: premium currency (see economy note above)
var xp: int = 0
var matches_played: int = 0
var bot_matches_played: int = 0 # Dec 22: completed bot matches; first ~5 onboarding-easy
var matches_won: int = 0
var solo_wins: int = 0
var online_wins: int = 0
var tour_wins: int = 0 # v8: World Tour (advanced bot) wins — staked, like online
var queens_covered: int = 0
var win_streak: int = 0 # Play Games "Hat-Trick": consecutive wins (reset on loss/draw)
var total_coins_pocketed: int = 0 # Play Games "Sharpshooter": coins pocketed across all matches
# v9-match: profile-screen counters, updated in MatchScreen._show_result
# only (best = max(best, streak) on a win; winnings = sum of my_share
# on wins). The rewards worker owns the chest fields in this file —
# these three lines are the match workstream's only additions here.
var best_win_streak: int = 0
var total_match_winnings: int = 0
var tutorial_seen: bool = false # v9-match: first-match tutorial dismissed for good
var match_points: int = 0 # v11: lifetime ONLINE match points (win +3, draw +1, loss +0)
var online_draws: int = 0 # v11: online draws (each pays +1 match point)
var world_rank: int = 0 # Dec 16: real world rank when rankings are live (1/2/3 = gold/silver/platinum frame); 0 = unranked/unknown, level frame
# v10-social
var friends_cache: Array = [] # [{id, name}] accepted friends, last known — the Friends tab shows this while offline / before the first server refresh
# end v10-social
# F9 (match.gd): a win pot held on the win screen, persisted so killing
# the app there does not lose it; cleared once credited/collected.
var pending_pot: int = 0
# V6 pairing (2026-12-01): a stake locked for a match that never
# finished, persisted so killing the app mid-match does not lose it;
# cleared once the result settles it, recovered at the next launch.
# (The Dec 1 coin loss: 8x100 locked on Sulaga, no match ever finished
# — and the same unexplained 100/player loss from the Nov 28 stake
# tests.) Only ever one stake: a new match cannot start until the old
# screen is gone, and _show_result clears it.
var pending_stake: int = 0
var owned_boards: Array = ["board01"]
var owned_strikers: Array = ["striker01"]
var equipped_board: String = "board01"
var equipped_striker: String = "striker01"
# Dec 12 Golden Striker trial: after 20 matches, claim popup on home,
# play 2 games free with it, then it goes back (buy to keep).
var golden_trial_offered: bool = false
var golden_trial_left: int = 0
var striker_before_trial: String = "classic"
# v10-equipment
var owned_pucks: Array = ["puckset01"] # Dec 17: bought sets puckset01..20
var equipped_puck: String = "puckset01"
var owned_trails: Array = ["none"]
var equipped_trail: String = "none"
var owned_pockets: Array = ["classic"]
var owned_powers: Array = [] # derived: powers with >=1 charge (kept in sync)
var power_charges: Dictionary = {} # Dec 17 consumable: {id: count}, one charge = one match use
var equipped_power: String = "" # Dec 17: the ONE power taken into a match ("" = none)
var equipped_pocket: String = "classic"
# end v10-equipment
var aim_guide: String = "full" # full | basic | off
var aim_line_on: bool = true # aim-line switch (2026-11-30): the player
## can hide the aim guide line from the play screen. ON = the guide
## shows as the player is entitled to it; OFF = no guide line at all.
## Visibility only — it never changes aim_guide or Aim-Assist.
var sound_on: bool = true
var vibration_on: bool = true  # Dec 12 settings toggle
var player_name: String = "Player"
var avatar_url: String = "" # Google profile photo URL (kept, Dec 17)
## Dec 17 (user): chosen profile picture. "" = auto (Google photo
## if signed in, else uploaded photo if one exists, else the free
## cute_01 icon); "google" / "uploaded" keep those photos; any
## AvatarCatalog id (cute_01..20 free, epic_01..60 one per
## 10 levels to Lv600) is the cartoon icon. Persisted, so the
## choice survives restart and shows everywhere.
var avatar_id: String = ""
var avatar_upload_path: String = "" # user:// uploaded photo, kept
var daily_streak: int = 0
var last_daily_claim: String = "" # YYYY-MM-DD
var ad_count_today: int = 0 # tier payouts claimed today (ladder position)
var ad_coins_today: int = 0 # ladder coins earned today (capped)
var ad_date: String = "" # YYYY-MM-DD the ad counters belong to
var ad_tier_progress: int = 0 # ads watched toward the CURRENT ladder tier (FREE COINS flow)
var ad_progress_tier: int = 0 # tier index the progress belongs to (stale progress is discarded)
var aim_assist_until: int = 0 # unix time; 0 = inactive
var ad_free_until: int = 0 # unix time NO ADS runs out (Dec 18: bought
## in the shop for 100,000 coins, honoured by Ads for banners and
## interstitials; rewarded ads stay — the player taps for a reward)
var ad_free_last_buy: int = 0 # unix time of last NO ADS buy (2-day rule)
var shop_free_claim: String = "" # YYYY-MM-DD of last ROYAL REWARDS claim
# Dec 21 (user): Royal Rewards PUCKS x5 / TRAIL x5 — ad-gated,
# once per day each, NOT permanent: x5 = five one-match uses of a
# premium set/trail, one charge spent per completed match, then
# the player's own equipped item comes back.
var shop_pucks_claim: String = ""
var shop_trail_claim: String = ""
var trial_puck_id: String = ""
var trial_puck_left: int = 0
var trial_puck_before: String = ""
var trial_trail_id: String = ""
var trial_trail_left: int = 0
var trial_trail_before: String = ""
var aim_assist_ads_progress: int = 0 # 0..1 ads watched toward next hour
var interstitial_counter: int = 0 # matches since last interstitial
# v9 rewards: victory-chest slots. Array of {tier, state, unlock_at} —
# tier is "Bronze" only in v9; state is "locked" | "unlocking" |
# "ready"; unlock_at is the unix time the countdown ends (0 while
# locked). At most 4 slots (Chests.MAX_SLOTS). Empty = no chests.
var chest_slots: Array = []
var online_host: String = "127.0.0.1" # LEGACY (v11): the old ENet matchmaking server host. Kept in the save for compatibility; ONLINE now plays over P2P/WebRTC and no longer reads this. The legacy path stays behind the transport switch in net_client.gd for one version (rollback).
var consumed_invite_groups: Array = [] # v11: invite group_ids whose
## group_ready already fired (the inviter joined). refresh() skips
## them — the rows stay "accepted" on the server forever, so without
## this every app restart would re-fire group_ready for every
## completed invite and re-join a dead room. Capped at 50 (trimmed
## on append); group_ids are UUIDs, never reused.
var ads_policy_version: int = 0 # ads policy applied (v9 = 9): < 9 -> the
# interstitial counter resets on first v9 launch, so a player who already
# played in v7/v8 does not get a full-screen ad after their first v9 match.
# (Dec 17, 2026 fresh native login: the old browser-return slots
# google_pkce_* / pending_return_* are deleted. Old save files may
# still carry those keys — they are ignored on load and dropped on
# the next save; profile/session data is untouched.)
# Session persistence: the Supabase Auth session, so a restart
# restores the sign-in without another login round-trip. Stored in
# the app-private save file (user://) — never in the cloud profile,
# never logged. Cleared on sign-out and on a failed refresh.
var session_access_token: String = ""
var session_refresh_token: String = ""
var session_saved_at: int = 0 # unix time the session was last saved

# Account (v7, mandatory registration — NO guest mode). A player cannot
# play without registering (display name + Gmail). The account id is the
# Supabase Auth user id once synced; before the first sync it is a local
# uuid placeholder. The cloud profile (coins, XP, stats, shop) is the
# restore source after a reinstall.
var account_gmail: String = ""
var account_id: String = ""
var account_verified: bool = false
var account_created_at: String = "" # YYYY-MM-DD
var account_synced_at: int = 0 # unix time of the last successful cloud sync
# v9 entry: the player already made their first-screen choice (tapped
# "Continue with Google" / signed in with Google or Facebook, or tapped
# "Play as Guest"). A guest who has not named themselves yet is NOT
# shown the login-choice screen on every launch — this flag is what
# remembers the choice. Fresh installs start false; sign-out clears it.
var entry_choice_made: bool = false
# v10-lucky
var last_lucky_spin_at: int = 0 # unix time of the last free Lucky Shot spin (0 = never spun)
var lucky_spins_claimed: int = 0 # total free Lucky Shot spins claimed
# end v10-lucky

# v10-tourpass
var tour_wins_by_stage: Dictionary = {} # stage id -> World Tour wins on that stage
var bms_pass_season: String = "" # "YYYY-MM" the claimed BMS Pass milestones belong to
var bms_pass_claimed: Array = [] # milestone indices claimed this season
var bms_pass_premium_season: String = "" # "YYYY-MM" the Premium Pass was bought for (per-season purchase)
var bms_pass_premium_claimed: Array = [] # premium milestone indices claimed this season

## Load the v10 block (section "tourpass"). Malformed rows are
## dropped, never wedging the save — unknown stage ids, non-int
## win counts, out-of-range milestone indices.
func _load_tourpass() -> void:
	tour_wins_by_stage = _normalize_tour_wins(_cfg.get_value("tourpass", "wins_by_stage", {}))
	bms_pass_season = String(_cfg.get_value("tourpass", "season", ""))
	bms_pass_claimed = _normalize_pass_claimed(_cfg.get_value("tourpass", "claimed", []))
	bms_pass_premium_season = String(_cfg.get_value("tourpass", "premium_season", ""))
	bms_pass_premium_claimed = _normalize_pass_claimed(_cfg.get_value("tourpass", "premium_claimed", []))

func _save_tourpass() -> void:
	_cfg.set_value("tourpass", "wins_by_stage", tour_wins_by_stage)
	_cfg.set_value("tourpass", "season", bms_pass_season)
	_cfg.set_value("tourpass", "claimed", bms_pass_claimed)
	_cfg.set_value("tourpass", "premium_season", bms_pass_premium_season)
	_cfg.set_value("tourpass", "premium_claimed", bms_pass_premium_claimed)

static func _normalize_tour_wins(raw) -> Dictionary:
	var out := {}
	if not (raw is Dictionary):
		return out
	for k in raw.keys():
		var v = raw[k]
		if k is String and (v is int or v is float) and int(v) >= 0:
			out[String(k)] = int(v)
	return out

static func _normalize_pass_claimed(raw) -> Array:
	var out: Array = []
	if not (raw is Array):
		return out
	for v in raw:
		if (v is int or v is float) and int(v) >= 0 and int(v) < 6 and not out.has(int(v)):
			out.append(int(v))
	return out
# end v10-tourpass
var _cfg := ConfigFile.new()

func _ready() -> void:
	load_save()
	# V6 pairing: a stake left over from a match that never finished
	# (app killed mid-match) is refunded now — a launch never resumes
	# a match, so any pending stake is by definition unsettled.
	recover_pending_stake()

## Ads-policy migration (v9) — pure, unit-tested. A save written by an
## older policy version resets the interstitial counter, so a player who
## already played in v7/v8 does not get a full-screen ad after their
## first v9 match. Returns {"counter": ..., "policy_version": ...}.
const ADS_POLICY_VERSION := 9

static func migrated_ads_policy(policy_version: int, counter: int) -> Dictionary:
	if policy_version < ADS_POLICY_VERSION:
		return {"counter": 0, "policy_version": ADS_POLICY_VERSION}
	return {"counter": counter, "policy_version": policy_version}

func load_save() -> void:
	var err := _cfg.load(SAVE_PATH)
	if err != OK:
		return # fresh install: defaults stand
	# Dec 17, 2026 fresh native login: erase the dead browser-login
	# keys from old saves so the next save drops them for good.
	# Profile/session keys are untouched.
	for dead_key in ["google_pkce_verifier", "google_pkce_deadline",
			"pending_return_verifier", "pending_return_deadline",
			"pending_return_kind"]:
		if _cfg.has_section_key("account", dead_key):
			_cfg.erase_section_key("account", dead_key)
	coins = int(_cfg.get_value("player", "coins", STARTING_COINS))
	gems = int(_cfg.get_value("player", "gems", STARTING_GEMS))
	xp = int(_cfg.get_value("player", "xp", 0))
	matches_played = int(_cfg.get_value("player", "matches_played", 0))
	# Dec 22 migration: a save from before this counter existed
	# has already lived its first matches — seed from
	# matches_played so a veteran never drops back into the
	# first-5 very-easy onboarding.
	bot_matches_played = int(_cfg.get_value("player", "bot_matches_played", matches_played))
	matches_won = int(_cfg.get_value("player", "matches_won", 0))
	solo_wins = int(_cfg.get_value("player", "solo_wins", 0))
	online_wins = int(_cfg.get_value("player", "online_wins", 0))
	tour_wins = int(_cfg.get_value("player", "tour_wins", 0))
	queens_covered = int(_cfg.get_value("player", "queens_covered", 0))
	win_streak = int(_cfg.get_value("player", "win_streak", 0))
	best_win_streak = int(_cfg.get_value("player", "best_win_streak", 0))
	total_match_winnings = int(_cfg.get_value("player", "total_match_winnings", 0))
	tutorial_seen = bool(_cfg.get_value("player", "tutorial_seen", false))
	match_points = int(_cfg.get_value("player", "match_points", 0))
	online_draws = int(_cfg.get_value("player", "online_draws", 0))
	world_rank = int(_cfg.get_value("player", "world_rank", 0))
	total_coins_pocketed = int(_cfg.get_value("player", "total_coins_pocketed", 0))
	pending_pot = int(_cfg.get_value("player", "pending_pot", 0))
	pending_stake = int(_cfg.get_value("player", "pending_stake", 0))
	owned_boards = _cfg.get_value("shop", "owned_boards", ["classic"])
	owned_strikers = _cfg.get_value("shop", "owned_strikers", ["classic"])
	equipped_board = String(_cfg.get_value("shop", "equipped_board", "classic"))
	equipped_striker = String(_cfg.get_value("shop", "equipped_striker", "classic"))
	golden_trial_offered = bool(_cfg.get_value("shop", "golden_trial_offered", false))
	golden_trial_left = int(_cfg.get_value("shop", "golden_trial_left", 0))
	striker_before_trial = String(_cfg.get_value("shop", "striker_before_trial", "classic"))
	# v10-equipment
	# Dec 17 fix 1/6: keep bought puckset01..20 (the old code
	# normalised against the retired 6-set list and stripped every
	# bought set on restart); old 6-set ids migrate by colour.
	owned_pucks = EquipmentData.normalize_owned_pucks(_cfg.get_value("equipment", "owned_pucks", ["puckset01"]))
	equipped_puck = EquipmentData.normalize_equipped_puck(String(_cfg.get_value("equipment", "equipped_puck", "puckset01")), owned_pucks)
	owned_trails = _normalize_equipment_ids(_cfg.get_value("equipment", "owned_trails", ["none"]), EquipmentData.TRAILS, "none")
	equipped_trail = _normalize_equipped_id(String(_cfg.get_value("equipment", "equipped_trail", "none")), owned_trails, "none")
	owned_pockets = _normalize_equipment_ids(_cfg.get_value("equipment", "owned_pockets", ["classic"]), EquipmentData.POCKETS, "classic")
	equipped_pocket = _normalize_equipped_id(String(_cfg.get_value("equipment", "equipped_pocket", "classic")), owned_pockets, "classic")
	power_charges = ShopData.normalize_power_charges(_cfg.get_value("equipment", "power_charges") if _cfg.has_section_key("equipment", "power_charges") else null, _cfg.get_value("equipment", "owned_powers", []))
	owned_powers = ShopData.charged_power_ids(power_charges)
	equipped_power = ShopData.normalize_equipped_power(String(_cfg.get_value("equipment", "equipped_power", "")), power_charges)
	# Dec 15 v124 migration: the old code-drawn "classic" board /
	# striker are retired — the free new clean board (board01) and
	# white starter striker (striker01) are owned + equipped instead,
	# so gameplay never shows the old plain wooden board again.
	if not owned_boards.has("board01"):
		owned_boards.append("board01")
	if not (equipped_board.begins_with("board") and equipped_board.length() == 7):
		equipped_board = "board01"
	if not owned_strikers.has("striker01"):
		owned_strikers.append("striker01")
	if equipped_striker == "classic":
		equipped_striker = "striker01"
	# end v10-equipment
	aim_guide = String(_cfg.get_value("settings", "aim_guide", "full"))
	aim_line_on = bool(_cfg.get_value("settings", "aim_line_on", true))
	sound_on = bool(_cfg.get_value("settings", "sound_on", true))
	vibration_on = bool(_cfg.get_value("settings", "vibration_on", true))
	player_name = String(_cfg.get_value("settings", "player_name", "Player"))
	avatar_url = String(_cfg.get_value("settings", "avatar_url", ""))
	avatar_id = String(_cfg.get_value("settings", "avatar_id", ""))
	avatar_upload_path = String(_cfg.get_value("settings", "avatar_upload_path", ""))
	daily_streak = int(_cfg.get_value("daily", "streak", 0))
	last_daily_claim = String(_cfg.get_value("daily", "last_claim", ""))
	ad_count_today = int(_cfg.get_value("ads", "ad_count_today", 0))
	ad_coins_today = int(_cfg.get_value("ads", "ad_coins_today", 0))
	ad_date = String(_cfg.get_value("ads", "ad_date", ""))
	ad_tier_progress = int(_cfg.get_value("ads", "ad_tier_progress", 0))
	ad_progress_tier = int(_cfg.get_value("ads", "ad_progress_tier", 0))
	aim_assist_until = int(_cfg.get_value("ads", "aim_assist_until", 0))
	ad_free_until = int(_cfg.get_value("ads", "ad_free_until", 0))
	ad_free_last_buy = int(_cfg.get_value("ads", "ad_free_last_buy", 0))
	shop_free_claim = String(_cfg.get_value("shop", "free_claim", ""))
	shop_pucks_claim = String(_cfg.get_value("shop", "pucks_claim", ""))
	shop_trail_claim = String(_cfg.get_value("shop", "trail_claim", ""))
	trial_puck_id = String(_cfg.get_value("shop", "trial_puck_id", ""))
	trial_puck_left = int(_cfg.get_value("shop", "trial_puck_left", 0))
	trial_puck_before = String(_cfg.get_value("shop", "trial_puck_before", ""))
	trial_trail_id = String(_cfg.get_value("shop", "trial_trail_id", ""))
	trial_trail_left = int(_cfg.get_value("shop", "trial_trail_left", 0))
	trial_trail_before = String(_cfg.get_value("shop", "trial_trail_before", ""))
	# Trial equip survives restart (normalize above only knows owned).
	if trial_puck_left > 0 and trial_puck_id != "":
		equipped_puck = trial_puck_id
	if trial_trail_left > 0 and trial_trail_id != "":
		equipped_trail = trial_trail_id
	aim_assist_ads_progress = int(_cfg.get_value("ads", "aim_assist_ads_progress", 0))
	interstitial_counter = int(_cfg.get_value("ads", "interstitial_counter", 0))
	ads_policy_version = int(_cfg.get_value("ads", "policy_version", 0))
	chest_slots = _normalize_chest_slots(_cfg.get_value("chests", "slots", []))
	var mig := migrated_ads_policy(ads_policy_version, interstitial_counter)
	interstitial_counter = int(mig["counter"])
	ads_policy_version = int(mig["policy_version"])
	online_host = String(_cfg.get_value("online", "host", "127.0.0.1"))
	consumed_invite_groups = _cfg.get_value("online", "consumed_invite_groups", [])
	account_gmail = String(_cfg.get_value("account", "gmail", ""))
	account_id = String(_cfg.get_value("account", "id", ""))
	account_verified = bool(_cfg.get_value("account", "verified", false))
	account_created_at = String(_cfg.get_value("account", "created_at", ""))
	account_synced_at = int(_cfg.get_value("account", "synced_at", 0))
	entry_choice_made = bool(_cfg.get_value("account", "entry_choice_made", false))
	# v10-social
	friends_cache = _cfg.get_value("social", "friends_cache", [])
	# end v10-social
	last_lucky_spin_at = int(_cfg.get_value("lucky", "last_spin_at", 0)) # v10-lucky
	lucky_spins_claimed = int(_cfg.get_value("lucky", "spins_claimed", 0)) # v10-lucky
	session_access_token = String(_cfg.get_value("account", "session_access_token", ""))
	session_refresh_token = String(_cfg.get_value("account", "session_refresh_token", ""))
	session_saved_at = int(_cfg.get_value("account", "session_saved_at", 0))
	_load_tourpass() # v10-tourpass block above

func save_now() -> void:
	save()

func save() -> void:
	_cfg.set_value("player", "coins", coins)
	_cfg.set_value("player", "gems", gems)
	_cfg.set_value("player", "xp", xp)
	_cfg.set_value("player", "matches_played", matches_played)
	_cfg.set_value("player", "bot_matches_played", bot_matches_played)
	_cfg.set_value("player", "matches_won", matches_won)
	_cfg.set_value("player", "solo_wins", solo_wins)
	_cfg.set_value("player", "online_wins", online_wins)
	_cfg.set_value("player", "tour_wins", tour_wins)
	_cfg.set_value("player", "queens_covered", queens_covered)
	_cfg.set_value("player", "win_streak", win_streak)
	_cfg.set_value("player", "best_win_streak", best_win_streak)
	_cfg.set_value("player", "total_match_winnings", total_match_winnings)
	_cfg.set_value("player", "tutorial_seen", tutorial_seen)
	_cfg.set_value("player", "match_points", match_points)
	_cfg.set_value("player", "online_draws", online_draws)
	_cfg.set_value("player", "world_rank", world_rank)
	_cfg.set_value("player", "total_coins_pocketed", total_coins_pocketed)
	_cfg.set_value("player", "pending_pot", pending_pot)
	_cfg.set_value("player", "pending_stake", pending_stake)
	_cfg.set_value("shop", "owned_boards", owned_boards)
	_cfg.set_value("shop", "owned_strikers", owned_strikers)
	_cfg.set_value("shop", "equipped_board", equipped_board)
	_cfg.set_value("shop", "equipped_striker", equipped_striker)
	_cfg.set_value("shop", "golden_trial_offered", golden_trial_offered)
	_cfg.set_value("shop", "golden_trial_left", golden_trial_left)
	_cfg.set_value("shop", "striker_before_trial", striker_before_trial)
	# v10-equipment
	# Normalise in memory too, so shop/equipment/profile/match all
	# read the same migrated ids that land in the file.
	owned_pucks = EquipmentData.normalize_owned_pucks(owned_pucks)
	if not (trial_puck_left > 0 and equipped_puck == trial_puck_id):
		equipped_puck = EquipmentData.normalize_equipped_puck(equipped_puck, owned_pucks)
	_cfg.set_value("equipment", "owned_pucks", owned_pucks)
	_cfg.set_value("equipment", "equipped_puck", equipped_puck)
	_cfg.set_value("equipment", "owned_trails", _normalize_equipment_ids(owned_trails, EquipmentData.TRAILS, "none"))
	_cfg.set_value("equipment", "equipped_trail", equipped_trail if (trial_trail_left > 0 and equipped_trail == trial_trail_id) else _normalize_equipped_id(equipped_trail, owned_trails, "none"))
	_cfg.set_value("equipment", "owned_pockets", _normalize_equipment_ids(owned_pockets, EquipmentData.POCKETS, "classic"))
	_cfg.set_value("equipment", "equipped_pocket", equipped_pocket)
	power_charges = ShopData.normalize_power_charges(power_charges, owned_powers)
	owned_powers = ShopData.charged_power_ids(power_charges)
	equipped_power = ShopData.normalize_equipped_power(equipped_power, power_charges)
	_cfg.set_value("equipment", "power_charges", power_charges)
	_cfg.set_value("equipment", "owned_powers", owned_powers)
	_cfg.set_value("equipment", "equipped_power", equipped_power)
	# end v10-equipment
	_cfg.set_value("settings", "aim_guide", aim_guide)
	_cfg.set_value("settings", "aim_line_on", aim_line_on)
	_cfg.set_value("settings", "sound_on", sound_on)
	_cfg.set_value("settings", "vibration_on", vibration_on)
	_cfg.set_value("settings", "player_name", player_name)
	_cfg.set_value("settings", "avatar_url", avatar_url)
	_cfg.set_value("settings", "avatar_id", avatar_id)
	_cfg.set_value("settings", "avatar_upload_path", avatar_upload_path)
	_cfg.set_value("daily", "streak", daily_streak)
	_cfg.set_value("daily", "last_claim", last_daily_claim)
	_cfg.set_value("ads", "ad_count_today", ad_count_today)
	_cfg.set_value("ads", "ad_coins_today", ad_coins_today)
	_cfg.set_value("ads", "ad_date", ad_date)
	_cfg.set_value("ads", "ad_tier_progress", ad_tier_progress)
	_cfg.set_value("ads", "ad_progress_tier", ad_progress_tier)
	_cfg.set_value("ads", "aim_assist_until", aim_assist_until)
	_cfg.set_value("ads", "ad_free_until", ad_free_until)
	_cfg.set_value("ads", "ad_free_last_buy", ad_free_last_buy)
	_cfg.set_value("shop", "free_claim", shop_free_claim)
	_cfg.set_value("shop", "pucks_claim", shop_pucks_claim)
	_cfg.set_value("shop", "trail_claim", shop_trail_claim)
	_cfg.set_value("shop", "trial_puck_id", trial_puck_id)
	_cfg.set_value("shop", "trial_puck_left", trial_puck_left)
	_cfg.set_value("shop", "trial_puck_before", trial_puck_before)
	_cfg.set_value("shop", "trial_trail_id", trial_trail_id)
	_cfg.set_value("shop", "trial_trail_left", trial_trail_left)
	_cfg.set_value("shop", "trial_trail_before", trial_trail_before)
	_cfg.set_value("ads", "aim_assist_ads_progress", aim_assist_ads_progress)
	_cfg.set_value("ads", "interstitial_counter", interstitial_counter)
	_cfg.set_value("ads", "policy_version", ads_policy_version)
	_cfg.set_value("chests", "slots", _normalize_chest_slots(chest_slots))
	_cfg.set_value("online", "host", online_host)
	_cfg.set_value("online", "consumed_invite_groups", consumed_invite_groups)
	_cfg.set_value("account", "gmail", account_gmail)
	_cfg.set_value("account", "id", account_id)
	_cfg.set_value("account", "verified", account_verified)
	_cfg.set_value("account", "created_at", account_created_at)
	_cfg.set_value("account", "synced_at", account_synced_at)
	_cfg.set_value("account", "entry_choice_made", entry_choice_made)
	# v10-social
	_cfg.set_value("social", "friends_cache", friends_cache)
	# end v10-social
	_cfg.set_value("lucky", "last_spin_at", last_lucky_spin_at) # v10-lucky
	_cfg.set_value("lucky", "spins_claimed", lucky_spins_claimed) # v10-lucky
	_cfg.set_value("account", "session_access_token", session_access_token)
	_cfg.set_value("account", "session_refresh_token", session_refresh_token)
	_cfg.set_value("account", "session_saved_at", session_saved_at)
	_save_tourpass() # v10-tourpass block above
	_cfg.save(SAVE_PATH)

## --- Victory chests (v9 rewards) ---------------------------------------
## A saved slot is a Dictionary {tier, state, unlock_at}. Anything
## malformed (wrong type, unknown tier/state, bad unlock_at) is dropped
## on load/save so a corrupt row can never wedge the chest screen.
## Pure — the chest rules themselves live in Chests (scripts/chests.gd).
static func _normalize_chest_slots(raw) -> Array:
	var out: Array = []
	if not (raw is Array):
		return out
	for entry in raw:
		if not (entry is Dictionary):
			continue
		var tier := String(entry.get("tier", ""))
		var state := String(entry.get("state", ""))
		if tier != "Bronze" or not (state in ["locked", "unlocking", "ready"]):
			continue
		out.append({"tier": tier, "state": state, "unlock_at": int(entry.get("unlock_at", 0))})
		if out.size() >= 4:
			break
	return out

# v10-equipment
## Owned equipment ids: keep only ids that exist in the catalogue,
## drop duplicates, and always keep the default id (a player can
## never end up owning nothing). Malformed rows are dropped, never
## trusted — same rule as the chest slots above.
static func _normalize_equipment_ids(raw, catalogue: Array, default_id: String) -> Array:
	var valid: Array = []
	for item in catalogue:
		valid.append(String(item["id"]))
	var out: Array = []
	if raw is Array:
		for entry in raw:
			var id := String(entry)
			if valid.has(id) and not out.has(id):
				out.append(id)
	if not out.has(default_id):
		out.push_front(default_id)
	return out

## An equipped id is only valid when it is owned; anything else
## (unknown id, unowned id) falls back to the default.
static func _normalize_equipped_id(equipped_id: String, owned: Array, default_id: String) -> String:
	return equipped_id if owned.has(equipped_id) else default_id
# end v10-equipment

## Dec 17 fix6: the ONE way to change sound. Sets the saved truth,
## persists it (restart-safe), and applies it to Sfx (gate + bus)
## and ad audio together — no toggle may mute one path only.
func set_sound_on(on: bool) -> void:
	sound_on = on
	save()
	if is_inside_tree():
		var sfx = get_tree().root.get_node_or_null("Sfx")
		if sfx != null and sfx.has_method("set_enabled"):
			sfx.call("set_enabled", on)
		var ads = get_tree().root.get_node_or_null("Ads")
		if ads != null and ads.has_method("apply_ad_audio_settings"):
			ads.call("apply_ad_audio_settings")

func level() -> int:
	return xp / XP_PER_LEVEL + 1

func xp_into_level() -> int:
	return xp % XP_PER_LEVEL

## Dec 17 avatars: the ONE way to choose a profile picture.
## A locked epic (level too low) or junk id is refused and
## nothing changes; "google"/"uploaded" only when that photo
## really exists, so the picker can never strand the player
## on a missing picture. Returns true when the choice stuck.
func set_avatar_id(new_id: String) -> bool:
	if new_id == "google" and avatar_url == "":
		return false
	if new_id == "uploaded" and not FileAccess.file_exists(avatar_upload_path):
		return false
	if new_id != "" and new_id != "google" and new_id != "uploaded" \
			and not AvatarCatalog.is_unlocked(new_id, level()):
		return false
	avatar_id = new_id
	save()
	return true

## What to actually draw for me right now: the chosen cartoon
## icon id, or "google" / "uploaded" for those photos. Auto
## ("") prefers Google, then uploaded, then free cute_01 — a
## player always has a picture, never a bare initial. A chosen
## epic that is somehow locked at my level (tampered save)
## falls back the same way instead of showing unearned art.
func effective_avatar_id() -> String:
	if AvatarCatalog.is_unlocked(avatar_id, level()):
		return avatar_id
	if avatar_id == "uploaded" and FileAccess.file_exists(avatar_upload_path):
		return "uploaded"
	if avatar_url != "" and avatar_id != "uploaded":
		return "google"
	if FileAccess.file_exists(avatar_upload_path):
		return "uploaded"
	return "cute_01"

## The avatar id other players may see: my cartoon icon only.
## A Google/uploaded photo is never sent to opponents — they
## see the free cute_01 instead, like any other player.
func shared_avatar_id() -> String:
	var eff := effective_avatar_id()
	return eff if AvatarCatalog.is_icon_id(eff) else "cute_01"

## Google sign-in handed us a photo URL: keep it (persisted)
## and cache the picture itself so it shows offline/restart.
## Choosing a cartoon icon never deletes this — the Google
## photo stays pickable in the avatar picker.
func set_avatar_url(url: String) -> void:
	url = url.strip_edges()
	if url == avatar_url and url != "":
		return
	avatar_url = url
	save()
	if url != "":
		_fetch_google_avatar(url)

const GOOGLE_AVATAR_CACHE := "user://google_avatar.img"
var _google_avatar_http: HTTPRequest = null

func _fetch_google_avatar(url: String) -> void:
	if not is_inside_tree():
		return
	if _google_avatar_http == null:
		_google_avatar_http = HTTPRequest.new()
		add_child(_google_avatar_http)
		_google_avatar_http.request_completed.connect(
			func(_r: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
				if code == 200 and body.size() > 0:
					var f := FileAccess.open(GOOGLE_AVATAR_CACHE, FileAccess.WRITE)
					if f != null:
						f.store_buffer(body)
						f.close())
	_google_avatar_http.cancel_request()
	_google_avatar_http.request(url)

func rank_name(lv: int = -1) -> String:
	if lv < 0:
		lv = level()
	if lv <= 4:
		return "Rookie"
	if lv <= 9:
		return "Bronze"
	if lv <= 14:
		return "Silver"
	if lv <= 19:
		return "Gold"
	if lv <= 29:
		return "Platinum"
	return "Diamond"

func win_rate() -> float:
	if matches_played == 0:
		return 0.0
	return float(matches_won) / float(matches_played) * 100.0

func add_coins(n: int) -> void:
	if n <= 0:
		return
	coins += n
	save()

func spend_coins(n: int) -> bool:
	if n <= 0 or coins < n:
		return false
	coins -= n
	save()
	return true

## Dec 17 consumable powers: one charge = one use in one match.
func power_count(id: String) -> int:
	return int(power_charges.get(id, 0))

func add_power_charge(id: String) -> void:
	if id in ShopData.POWER_IDS:
		power_charges[id] = power_count(id) + 1
		save()

## Spend exactly one charge at match activation. Returns false
## (and changes nothing) when no charge is left, so a double-tap
## or a stale button can never consume twice. At zero the power
## is gone and the selection clears — buy again to use it again.
func consume_power(id: String) -> bool:
	var n := power_count(id)
	if n <= 0:
		return false
	if n == 1:
		power_charges.erase(id)
		if equipped_power == id:
			equipped_power = ""
	else:
		power_charges[id] = n - 1
	save()
	return true

## Gems (v10.4): same discipline as coins — add only through the
## named earn paths (daily rewards, Lucky Shot, BMS Pass, Shop packs),
## spend only through spend_gems. Never negative, never farmed.
func add_gems(n: int) -> void:
	if n <= 0:
		return
	gems += n
	save()

func spend_gems(n: int) -> bool:
	if n <= 0 or gems < n:
		return false
	gems -= n
	save()
	return true

## True while a bought NO ADS hour is running (Dec 18).
func ad_free_active(now: int = 0) -> bool:
	if now <= 0:
		now = int(Time.get_unix_time_from_system())
	return ad_free_until > now

## Refund a stake locked for a match that never finished (V6 pairing,
## 2026-12-01): the app was killed / force-closed after _lock_entry_stake
## deducted it, so no result ever settled it. Returns the refunded
## amount (0 when nothing was held). Called once at launch from _ready
## — a launch never resumes a match, so any pending stake is by
## definition unsettled. Mirrors the F9 pending_pot recovery (win pots),
## which lives in MatchScreen._ready because a pot is only set AFTER a
## result; a stake is set BEFORE one, so its recovery cannot live there
## (setup runs before _ready and would refund the fresh stake at once).
func recover_pending_stake() -> int:
	if pending_stake <= 0:
		return 0
	var amount := pending_stake
	pending_stake = 0
	add_coins(amount)
	print("[Save] Recovered ◉ %d stake from an unfinished match." % amount)
	return amount

## Returns the new level when the player levels up (0 otherwise).
## v5: level-ups pay NO coins — rank only. (Paying coins here would let a
## zero-balance player farm coins from levelling. Dec 17: XP is
## paid in matches shown as online — Bot/Freestyle/World Tour 0.)
func add_xp(n: int) -> int:
	var before := level()
	xp += n
	var after := level()
	save()
	return after if after > before else 0

func aim_assist_active() -> bool:
	return Time.get_unix_time_from_system() < aim_assist_until

## Effective aim-guide mode for the board (2026-11-30): the saved
## richness ("full" | "basic") while the aim-line switch is ON, and
## "off" when the player switched the line off. The switch only
## controls visibility — it never changes aim_guide or Aim-Assist,
## so it can never grant the extended guide for free.
func aim_guide_effective() -> String:
	return aim_guide if aim_line_on else "off"

func aim_assist_remaining_sec() -> int:
	var left := aim_assist_until - int(Time.get_unix_time_from_system())
	return maxi(0, left)

func grant_aim_assist(hours: float = 1.0) -> void:
	var now := int(Time.get_unix_time_from_system())
	var base := maxi(now, aim_assist_until)
	aim_assist_until = mini(base + int(hours * 3600.0), now + AdsConfig.AIM_ASSIST_MAX_BANKED_SEC)
	save()

## Dec 21 Royal Rewards: seconds until local midnight (the next
## daily claim), for the shop countdown.
func seconds_to_midnight() -> int:
	var d := Time.get_datetime_dict_from_system()
	return maxi(0, 86400 - (int(d["hour"]) * 3600 + int(d["minute"]) * 60 + int(d["second"])))

## Spend one trial charge after a completed match; at zero the
## player's own equipped puck/trail returns (never permanent).
func consume_trial_charges() -> void:
	var changed := false
	if trial_puck_left > 0 and equipped_puck == trial_puck_id:
		trial_puck_left -= 1
		changed = true
		if trial_puck_left == 0:
			if trial_puck_before != "" and owned_pucks.has(trial_puck_before):
				equipped_puck = trial_puck_before
			trial_puck_id = ""
			trial_puck_before = ""
	if trial_trail_left > 0 and equipped_trail == trial_trail_id:
		trial_trail_left -= 1
		changed = true
		if trial_trail_left == 0:
			if trial_trail_before != "" and owned_trails.has(trial_trail_before):
				equipped_trail = trial_trail_before
			trial_trail_id = ""
			trial_trail_before = ""
	if changed:
		save_now()

func today_str() -> String:
	var d := Time.get_date_dict_from_system()
	return "%04d-%02d-%02d" % [d["year"], d["month"], d["day"]]

## --- Rewarded-ad ladder (v5) -----------------------------------------
## Two ways to earn from the ladder, one rule for the amount:
##  * FREE COINS ladder: a tier pays out only after its ads are watched
##    (tier 1: 2 ads for +150, tier 2: 3 ads for +200, then 4, 5, 6).
##    Intermediate ads pay nothing — the amount is granted exactly
##    once, on the last ad, and it is exactly the amount the button
##    showed (ad_claim_amount()).
##  * Every OTHER rewarded ad (Daily Bonus, Aim-Assist, broke-panel,
##    solo-win, win-double) still pays one tier per ad, on top of
##    unlocking its own reward. The cap (2,500 coins/day) is the only
##    limit for both paths.

func _ad_reset_if_new_day() -> void:
	if ad_date != today_str():
		ad_count_today = 0
		ad_coins_today = 0
		ad_tier_progress = 0
		ad_progress_tier = 0
		ad_date = today_str()
		save()

## Coins the NEXT rewarded ad pays (0 when the daily cap is reached).
func ad_next_reward() -> int:
	_ad_reset_if_new_day()
	if ad_coins_today >= DAILY_AD_COIN_CAP:
		return 0
	return ad_reward_at(ad_count_today)

## The ladder amount for the Nth tier claimed today (0-based count).
## Pure — lets a caller price two tiers ahead (the win screen's
## "WATCH 2 ADS -> EARN" offer) without advancing the ladder.
func ad_reward_at(count: int) -> int:
	return AD_LADDER[mini(maxi(count, 0), AD_LADDER.size() - 1)]

## Ads the current ladder tier needs before its amount is paid.
func ad_ads_needed() -> int:
	_ad_reset_if_new_day()
	return AD_LADDER_ADS[mini(maxi(ad_count_today, 0), AD_LADDER_ADS.size() - 1)]

## Ads already watched toward the current tier (0 when the tier moved
## on since the progress was earned — stale progress never counts).
func ad_progress() -> int:
	_ad_reset_if_new_day()
	if ad_progress_tier != ad_count_today:
		return 0
	return ad_tier_progress

## Ads still to watch before the current tier pays out.
func ad_ads_remaining() -> int:
	return maxi(0, ad_ads_needed() - ad_progress())

## Exact coins the current tier pays when its ads are done. The daily
## cap can shrink it — the button shows this number, and the grant
## pays exactly this number, never more.
func ad_claim_amount() -> int:
	_ad_reset_if_new_day()
	if ad_coins_today >= DAILY_AD_COIN_CAP:
		return 0
	return mini(ad_reward_at(ad_count_today), DAILY_AD_COIN_CAP - ad_coins_today)

## Count one watched ad toward the current tier. Returns the new
## progress. Progress earned for an older tier is discarded first.
func record_ladder_ad_progress() -> int:
	_ad_reset_if_new_day()
	if ad_progress_tier != ad_count_today:
		ad_progress_tier = ad_count_today
		ad_tier_progress = 0
	ad_tier_progress += 1
	save()
	return ad_tier_progress

## Clear the current tier's progress (called when the tier pays out).
func reset_ladder_progress() -> void:
	ad_tier_progress = 0
	ad_progress_tier = ad_count_today
	save()

func ad_cap_reached() -> bool:
	_ad_reset_if_new_day()
	return ad_coins_today >= DAILY_AD_COIN_CAP

## Current tier number for the ladder UI (1-based; 5 = "5th ad and beyond").
func ad_current_tier() -> int:
	_ad_reset_if_new_day()
	return mini(ad_count_today + 1, AD_LADDER.size())

func record_ad_reward(reward: int) -> void:
	_ad_reset_if_new_day()
	ad_count_today += 1
	ad_coins_today += reward
	save()

## Daily login bonus: +200 coins day 1, +50/day up to +500 at day 7
## streak — EXCEPT day 5, which pays GEMS instead of coins (v10.4,
## reference daily-rewards.png: the Day 5 card is a gem). The reward
## table is the single source of truth: the calendar popup, the home
## tile, the broke panel and the claim all read it, so the shown
## reward is always the granted reward.
## v5: the bonus is ONLY claimable by watching a rewarded ad (the claim
## button opens an ad first) — there is no free coin/gem grant anywhere.
const DAILY_GEM_DAY := 5
const DAILY_GEMS := 2 # Dec 12: total free gems 15-20/month with Lucky Shot

## The cycle day for TODAY (1-7): the day the player will claim if
## they claim now, or the day they claimed if they already claimed
## today. Last claim yesterday -> streak + 1 (capped 7); last claim
## today -> the streak day; any bigger gap (or never) -> day 1.
func daily_today_day() -> int:
	if last_daily_claim == today_str():
		return maxi(daily_streak, 1)
	if last_daily_claim == "":
		return 1
	var last := Time.get_unix_time_from_datetime_string(last_daily_claim + "T00:00:00")
	var today := Time.get_unix_time_from_datetime_string(today_str() + "T00:00:00")
	if today - last <= 86400 + 60:
		return mini(daily_streak + 1, 7)
	return 1

## The reward for one cycle day: {"coins": n, "gems": m}. Day 5 pays
## gems only; every other day pays coins only.
func daily_reward_for_day(day: int) -> Dictionary:
	if day == DAILY_GEM_DAY:
		return {"coins": 0, "gems": DAILY_GEMS}
	return {"coins": mini(20000 + (maxi(day, 1) - 1) * 5000, 50000), "gems": 0}

## Coins for the next claim (0 on the gem day — gems cannot pay a
## coin stake, so the coin-loop recovery plan must see 0, not 400).
func daily_bonus_amount() -> int:
	return int(daily_reward_for_day(daily_today_day())["coins"])

## Gems for the next claim (DAILY_GEMS on day 5, else 0).
func daily_bonus_gems() -> int:
	return int(daily_reward_for_day(daily_today_day())["gems"])

## Display string for the reward: "+2 ◆" on the gem day, "+N" else.
func daily_bonus_text() -> String:
	var gems := daily_bonus_gems()
	if gems > 0:
		return "+%d ◆" % gems
	return "+%d" % daily_bonus_amount()

func can_claim_daily() -> bool:
	return last_daily_claim != today_str()

## Grants today's reward (coins and/or gems) and returns it as
## {"coins": n, "gems": m}. A second claim the same day grants nothing.
func claim_daily() -> Dictionary:
	if not can_claim_daily():
		return {"coins": 0, "gems": 0}
	var day := daily_today_day()
	daily_streak = day
	var reward := daily_reward_for_day(day)
	last_daily_claim = today_str()
	coins += int(reward["coins"])
	gems += int(reward["gems"])
	save()
	return reward
