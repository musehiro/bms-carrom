class_name TourStages
extends RefCounted

## World Tour stages (v10): the stage-select layer over the existing
## World Tour bot matches. A stage is a PLACE + an entry fee — our
## OWN names and art (Sunset Court, Harbour Lights, Palm Garden,
## Mountain Lodge). NEVER the video's stage names (Paris / Delhi /
## London / Tokyo) and NEVER its fees (200 / 500 / 2600 / 4000):
## our fees are 15,000 / 40,000 / 120,000 / 300,000 (v10.8 x100).
##
## How a stage plays (Dec 18): tapping an unlocked stage searches
## for a real player first (10 s, exact stake — every fee is high
## stake, so a real opponent is a big-level player with a paid
## disc), then a disguised bot of random BIG level with a big
## paid disc fills
## the seat name-only, with the entry
## fee as the stake. The bot mirrors the stake, so the pot is always
## 2x the fee — the SAME stake flow as every other tour match
## (MatchScreen._lock_entry_stake deducts your stake at match start,
## Stakes.pot/payout settle it). Nothing here deducts coins itself:
## entry_check() only JUDGES (locked? broke?), the match does the
## deducting. Equal-stake matchmaking pairs only on the exact
## same stake — a real opponent found for a stage staked the fee.
##
## Unlocks are honest progress, never a paywall: stage 1 is open,
## later stages need World Tour wins (Save.tour_wins) and, for the
## last stage, a level too. A locked stage shows its requirement and
## refuses to start — it never takes coins, never fakes a start.

const STAGES := [
	{"id": "sunset-court", "name": "Sunset Court", "fee": 15000,
		"motif": "sunset", "unlock_wins": 0, "unlock_level": 1,
		"blurb": "Golden-hour boards — the first stop on the tour."},
	{"id": "harbour-lights", "name": "Harbour Lights", "fee": 40000,
		"motif": "harbour", "unlock_wins": 3, "unlock_level": 1,
		"blurb": "Lanterns over the water — evening boards by the docks."},
	{"id": "palm-garden", "name": "Palm Garden", "fee": 120000,
		"motif": "palm", "unlock_wins": 8, "unlock_level": 1,
		"blurb": "Shaded garden courts under the palms."},
	{"id": "mountain-lodge", "name": "Mountain Lodge", "fee": 300000,
		"motif": "mountain", "unlock_wins": 15, "unlock_level": 5,
		"blurb": "The summit — thin air, high stakes."},
]

static func stage_by_id(stage_id: String) -> Dictionary:
	for s in STAGES:
		if String(s.get("id", "")) == stage_id:
			return s
	return {}

static func stage_ids() -> Array:
	var out: Array = []
	for s in STAGES:
		out.append(String(s.get("id", "")))
	return out

static func entry_fee(stage: Dictionary) -> int:
	return maxi(0, int(stage.get("fee", 0)))

## The pot for a stage match: your entry fee + the bot's mirrored
## stake (WorldTour.mirror_stake returns your stake).
static func pot_for(stage: Dictionary) -> int:
	return entry_fee(stage) * 2

static func is_unlocked(stage: Dictionary, level: int, tour_wins: int) -> bool:
	if stage.is_empty():
		return false
	return tour_wins >= int(stage.get("unlock_wins", 0)) and level >= int(stage.get("unlock_level", 1))

## The honest lock text ("" when unlocked): what is still missing,
## with the live progress, so the player sees the real requirement.
static func unlock_requirement(stage: Dictionary, level: int, tour_wins: int) -> String:
	if stage.is_empty():
		return "Unknown stage."
	if is_unlocked(stage, level, tour_wins):
		return ""
	var need_wins := int(stage.get("unlock_wins", 0))
	var need_level := int(stage.get("unlock_level", 1))
	var parts: Array = []
	if tour_wins < need_wins:
		parts.append("win %d World Tour %s (%d/%d)" % [need_wins, "match" if need_wins == 1 else "matches", mini(tour_wins, need_wins), need_wins])
	if level < need_level:
		parts.append("reach level %d (you are level %d)" % [need_level, level])
	return "Locked — " + " and ".join(parts) + " to unlock."

## Judge a stage entry WITHOUT touching coins. Returns {ok, reason,
## fee, pot}: ok is false with a plain reason when the stage is
## locked, unknown, or the player cannot afford the fee.
static func entry_check(stage: Dictionary, level: int, tour_wins: int, coins: int) -> Dictionary:
	if stage.is_empty():
		return {"ok": false, "reason": "Unknown stage.", "fee": 0, "pot": 0}
	var req := unlock_requirement(stage, level, tour_wins)
	if req != "":
		return {"ok": false, "reason": req, "fee": entry_fee(stage), "pot": pot_for(stage)}
	var fee := entry_fee(stage)
	if coins < fee:
		return {"ok": false, "reason": "Not enough coins — this stage costs ◉ %d to enter. Watch an ad to earn more." % fee, "fee": fee, "pot": pot_for(stage)}
	return {"ok": true, "reason": "", "fee": fee, "pot": pot_for(stage)}

## Record one win on a stage (Save.tour_wins_by_stage). Returns the
## new count for that stage (0 when the id is unknown — nothing is
## recorded for a stage that does not exist). Called from
## MatchScreen._show_result next to the Save.tour_wins increment.
static func record_stage_win(stage_id: String) -> int:
	if not stage_ids().has(stage_id):
		return 0
	var wins := int(Save.tour_wins_by_stage.get(stage_id, 0)) + 1
	Save.tour_wins_by_stage[stage_id] = wins
	Save.save()
	return wins

## Wins on one stage (0 when never played there).
static func wins_on_stage(stage_id: String) -> int:
	return maxi(0, int(Save.tour_wins_by_stage.get(stage_id, 0)))
