extends RefCounted

## Dec 16 night (user clarification): ONLY while playing the match,
## the higher-level player's bought board AND puck set are shown to
## the lower-level player — both play on that same board with that
## same puck set for that match. The lower-level player's own
## selected board/pucks in Save are NEVER changed; this only picks
## what the match screen displays. Equal levels: the breaker's set
## (both phones know the breaker, so both still see ONE board).
## Dec 18 (user): the DISC (striker) is NOT part of that sharing —
## each player shoots only their own bought/selected disc, shown on
## their own turns; the opponent never gets ours, whatever the
## levels/prices. Board + puck set sharing above is unchanged.
## Pure + unit-tested; preload, no class_name.

static func valid_board_id(id: String) -> String:
	if id.begins_with("board") and id.length() == 7:
		var n := int(id.right(2))
		if n >= 1 and n <= 20 and id == "board%02d" % n:
			return id
	return ""

## A disc id another phone may claim: the 20 bought discs, or a
## legacy named striker (old shop / golden trial — art exists for
## every one). Anything else is dropped, never rendered raw.
static func valid_striker_id(id: String) -> String:
	if id in ["classic", "ivory", "crimson", "golden", "shadow",
			"bms_gold", "diamond"]:
		return id
	if id.begins_with("striker") and id.length() == 9:
		var n := int(id.right(2))
		if n >= 1 and n <= 20 and id == "striker%02d" % n:
			return id
	return ""

## The disc seat `seat` shoots with (Dec 18): the local player
## always their own selected disc; every other seat ONLY their own
## claimed/bot disc. A missing/invalid claim (older build) falls
## back to the starter disc striker01 — NEVER to the local
## player's disc, so an opponent can never appear holding ours.
static func disc_for_seat(seat: int, local_seat: int, own_striker: String,
		claimed_striker: String) -> String:
	if seat == local_seat:
		var own := valid_striker_id(own_striker)
		return own if own != "" else "striker01"
	var claimed := valid_striker_id(claimed_striker)
	return claimed if claimed != "" else "striker01"

static func valid_puck_id(id: String) -> String:
	# Canonical puckset01..20; an old build's 6-set id migrates to
	# its bought-set equivalent so match/equipment/profile agree.
	return EquipmentData.migrate_puck_id(id)

## Dec 31 (user): bot equipment must look EARNED at its shown
## level. A low-level player has not won enough matches/coins
## (and levelled up enough) to own a multi-million disc, so the
## tier rises only one step every five levels: Lv1-4 starter,
## Lv5-9 striker02 (80k), Lv10-14 striker03 (250k), Lv20-24
## striker05 (800k), Lv40-44 striker09 (3.5m); the 20m top disc
## needs Lv95+. Stake size never raises this tier.
static func bot_tier_for_level(level: int) -> int:
	return clampi(1 + maxi(1, level) / 5, 1, 20)

## A bot's bought set for its level (tour / solo / matchmaking bot):
## higher level = a later, dearer board + puck set + its OWN disc,
## deterministic so the same bot always shows the same set/disc.
static func bot_set_for_level(level: int) -> Dictionary:
	var n := bot_tier_for_level(level)
	return {"board": "board%02d" % n, "puck": "puckset%02d" % n,
		"striker": "striker%02d" % n}

## players: [{seat, level, board, puck}]. own_* = local player's
## selected set (fallback when the winner's set is missing/invalid,
## e.g. an older build that never sent it).
## Returns {board, puck, source_seat, borrowed} — borrowed=true when
## the displayed set is another player's, match-only.
static func resolve(players: Array, local_seat: int, breaker_seat: int,
		own_board: String, own_puck: String) -> Dictionary:
	var best: Dictionary = {}
	for p in players:
		if not (p is Dictionary):
			continue
		if best.is_empty() \
				or int(p.get("level", 1)) > int(best.get("level", 1)) \
				or (int(p.get("level", 1)) == int(best.get("level", 1)) \
					and int(p.get("seat", -1)) == breaker_seat \
					and int(best.get("seat", -1)) != breaker_seat):
			best = p
	var board := valid_board_id(String(best.get("board", "")))
	var puck := valid_puck_id(String(best.get("puck", "")))
	if board == "":
		board = valid_board_id(own_board)
		if board == "":
			board = "board01"
	if puck == "":
		puck = valid_puck_id(own_puck)
		if puck == "":
			puck = "puckset01"
	var source := int(best.get("seat", local_seat))
	return {"board": board, "puck": puck, "source_seat": source,
		"borrowed": source != local_seat}
