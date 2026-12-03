class_name BmsPass
extends RefCounted

## BMS Pass (v10): OUR OWN rewards track. FREE only — there is no
## paid track, no gem price, no real money anywhere. Milestones are
## won by winning matches (Save.matches_won): every 5 wins a reward
## — coins, or a Bronze victory chest (the same chest the win screen
## awards, opened from the chest screen for +50 coins).
##
## The season is the current calendar month, and the days-left count
## is REAL: days left in this month from the system date — never a
## fake countdown, never a made-up deadline. When the month rolls
## over the season id changes and the claimed list resets, so the
## same milestones can be earned again next month (ensure_season
## does the reset; the pass screen and the home banner call it on
## show/refresh).
##
## NEVER call this by the video's pass name — that name belongs to
## the video's game, not ours. UI, code, tests: always "BMS Pass".

const MILESTONES := [
	{"wins": 5, "coins": 150, "chest": false, "label": "+150 coins"},
	{"wins": 10, "coins": 300, "chest": false, "label": "+300 coins"},
	{"wins": 15, "coins": 0, "chest": true, "label": "Bronze chest"},
	{"wins": 20, "coins": 500, "chest": false, "label": "+500 coins"},
	{"wins": 25, "coins": 0, "chest": true, "label": "Bronze chest"},
	{"wins": 30, "coins": 800, "chest": false, "label": "+800 coins"},
]

const MONTH_NAMES := ["January", "February", "March", "April", "May", "June",
	"July", "August", "September", "October", "November", "December"]

## "YYYY-MM" for a year/month. Pure.
static func season_id_for(year: int, month: int) -> String:
	return "%04d-%02d" % [year, clampi(month, 1, 12)]

## This month's season id, from the system date.
static func current_season_id() -> String:
	var d := Time.get_date_dict_from_system()
	return season_id_for(int(d["year"]), int(d["month"]))

## Days in a month (leap-year aware). Pure.
static func days_in_month(year: int, month: int) -> int:
	match month:
		1, 3, 5, 7, 8, 10, 12:
			return 31
		4, 6, 9, 11:
			return 30
		2:
			var leap := (year % 4 == 0 and year % 100 != 0) or year % 400 == 0
			return 29 if leap else 28
	return 30

## Real days left in the season (this month) for a date dict
## {year, month, day} — the honest countdown. Pure, unit-tested.
static func days_left_in_season(today: Dictionary) -> int:
	var y := int(today.get("year", 2026))
	var m := int(today.get("month", 1))
	var d := int(today.get("day", 1))
	return maxi(0, days_in_month(y, m) - d)

## "December 2026" for a date dict. Pure.
static func season_label(today: Dictionary) -> String:
	var m := clampi(int(today.get("month", 1)), 1, 12)
	return "%s %d" % [MONTH_NAMES[m - 1], int(today.get("year", 2026))]

## Milestone state: "claimed" | "ready" | "locked". Pure.
static func milestone_state(index: int, wins: int, claimed: Array) -> String:
	if index < 0 or index >= MILESTONES.size():
		return "locked"
	if claimed.has(index):
		return "claimed"
	if wins >= int(MILESTONES[index].get("wins", 0)):
		return "ready"
	return "locked"

## Wins still needed for a milestone (0 when reached). Pure.
static func wins_needed(index: int, wins: int) -> int:
	if index < 0 or index >= MILESTONES.size():
		return 0
	return maxi(0, int(MILESTONES[index].get("wins", 0)) - wins)

## Index of the next unclaimed milestone (-1 when all are claimed).
## Pure — the home banner and the pass screen share this.
static func next_milestone_index(wins: int, claimed: Array) -> int:
	for i in range(MILESTONES.size()):
		if not claimed.has(i):
			return i
	return -1

## Index of the next milestone the player has NOT reached yet (-1
## when every milestone's win count is reached). Unlike
## next_milestone_index this ignores claimed state: a player at 12
## wins with nothing claimed has milestones 5 + 10 READY, and the
## progress line must count to the 15-win milestone (3 more), not
## say "0 more to +150 coins". Pure.
static func next_unreached_index(wins: int) -> int:
	for i in range(MILESTONES.size()):
		if wins < int(MILESTONES[i].get("wins", 0)):
			return i
	return -1

## One-line home-banner text for the pass (no chest word on the
## home screen — the home tests forbid "CHEST" there, and the
## banner stays short). Pure apart from the days-left argument.
static func banner_text_for(wins: int, claimed: Array, days_left: int) -> String:
	var next := next_milestone_index(wins, claimed)
	if next == -1:
		return "All rewards claimed · %d %s left" % [days_left, "day" if days_left == 1 else "days"]
	var need := wins_needed(next, wins)
	if need == 0:
		return "Reward ready to claim! · %d %s left" % [days_left, "day" if days_left == 1 else "days"]
	return "%d more %s to your next reward · %d %s left" % [need, "win" if need == 1 else "wins", days_left, "day" if days_left == 1 else "days"]

## Home-banner text with the real days left, from the system date.
static func banner_text(wins: int, claimed: Array) -> String:
	return banner_text_for(wins, claimed, days_left_in_season(Time.get_date_dict_from_system()))

## Season rollover: when the saved season is not this month, the
## claimed list belongs to last month — clear it and start the new
## season. No-op (no save) when already current. Called on show /
## refresh, before any claim or progress read.
static func ensure_season() -> void:
	var current := current_season_id()
	if Save.bms_pass_season != current:
		Save.bms_pass_season = current
		Save.bms_pass_claimed = []
		Save.save()

## Claim a milestone: grants the reward EXACTLY ONCE and records it.
## Returns {ok, coins, chest, reason}. A chest milestone whose chest
## slots are all full is refused honestly (no coins instead, no
## silent loss) — the player opens a chest first, then claims.
static func claim_milestone(index: int) -> Dictionary:
	ensure_season()
	if index < 0 or index >= MILESTONES.size():
		return {"ok": false, "coins": 0, "chest": false, "reason": "Unknown reward."}
	var state := milestone_state(index, Save.matches_won, Save.bms_pass_claimed)
	if state == "claimed":
		return {"ok": false, "coins": 0, "chest": false, "reason": "Already claimed."}
	if state != "ready":
		return {"ok": false, "coins": 0, "chest": false, "reason": "Win %d matches to unlock this reward (%d/%d)." % [int(MILESTONES[index].get("wins", 0)), mini(Save.matches_won, int(MILESTONES[index].get("wins", 0))), int(MILESTONES[index].get("wins", 0))]}
	var milestone: Dictionary = MILESTONES[index]
	var coins := int(milestone.get("coins", 0))
	var chest := bool(milestone.get("chest", false))
	if chest and Chests.is_full():
		return {"ok": false, "coins": 0, "chest": false, "reason": "Chest slots are full — open a chest first, then claim."}
	if coins > 0:
		Save.add_coins(coins)
	if chest:
		Chests.award_win()
	Save.bms_pass_claimed.append(index)
	Save.save()
	return {"ok": true, "coins": coins, "chest": chest, "reason": ""}
