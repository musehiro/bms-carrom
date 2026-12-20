extends Node

## v10 tourpass tests (World Tour stages + BMS Pass).
## Scene test (not -s): the screens touch the Save/Chests autoloads,
## which -s entry scripts cannot resolve — the v9 rewards scene test
## is the pattern here.
##   * TourStages data: 4 stages, OUR OWN names + fees (150/400/1200/
##     3000 — never the video's names/fees), pot = 2x the fee.
##   * Unlock rules: stage 1 open; stage 2 needs 3 tour wins; stage 3
##     needs 8; stage 4 needs 15 tour wins AND level 5. Locked stages
##     name their requirement honestly (with live progress).
##   * Entry check: locked / broke / unknown refuse without touching
##     coins; unlocked + affordable passes with fee + pot.
##   * Entry-fee deduction + pot pooling: a real MatchScreen tour
##     setup with the stage fee as stake deducts the fee (Save.coins
##     + pending_stake), the bot mirrors it, Stakes.pot = 2x fee,
##     payout win = pot / draw = refund / loss = 0; equal-stake
##     agreement still refuses a mismatched roster.
##   * Stage-win recording: record_stage_win counts per stage,
##     persists across save/load, ignores unknown ids.
##   * Winner screen: a staged tour match names its stage.
##   * Stage-select UI: 4 cards; a locked card refuses the tap (no
##     stage_chosen, notice says why); an unlocked card emits it;
##     BACK emits go_back.
##   * BMS Pass rules: 6 milestones (5/10/15/20/25/30 wins → coins /
##     chest); claim grants exactly once; a chest milestone with full
##     chest slots refuses honestly; season = current calendar month
##     with REAL days left (pure date math incl. leap years);
##     season rollover clears last month's claims.
##   * BMS Pass UI: 6 rows; CLAIM on a ready milestone grants and
##     flips to CLAIMED; no video-game pass wording anywhere on the
##     pass screen or the stage-select screen.
##   * VS screen: set_stage_name puts the stage on the badge.
##   * Home: the WORLD TOUR tile + the BMS Pass banner exist and
##     emit their signals.
## Run headless: godot --headless --path . res://tests/v10_tourpass_test.tscn
## Exit 0 = all pass, 1 = any fail.

const SAVE_PATH := "user://bms_carrom_save.cfg"

var _passed := 0
var _failed := 0
var _failures: Array = []
var _saved_cfg := ""
var _had_save := false
var _stage_chosen: Dictionary = {}
var _stage_back := false
var _arena_pressed := false
var _pass_pressed := false

func _ready() -> void:
	_had_save = FileAccess.file_exists(SAVE_PATH)
	if _had_save:
		_saved_cfg = FileAccess.get_file_as_string(SAVE_PATH)
	print("=== BMS Carrom v10 tourpass tests ===")
	_test_stage_data()
	_test_unlock_rules()
	_test_entry_check()
	_test_entry_fee_deduction()
	_test_stage_win_recording()
	_test_pass_rules()
	_test_pass_claims()
	_test_season_math()
	await _test_stage_select_ui()
	await _test_pass_ui()
	await _test_vs_stage_badge()
	await _test_home_tile_and_banner()
	_finish()

func _check(test_name: String, cond: bool, detail: String = "") -> void:
	if cond:
		_passed += 1
		print("PASS: ", test_name)
	else:
		_failed += 1
		_failures.append(test_name)
		print("FAIL: ", test_name, (" — " + detail if detail != "" else ""))

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame

func _all_labels(node: Node) -> Array:
	var out: Array = []
	var stack: Array = [node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Label:
			out.append((n as Label).text)
		for ch in n.get_children():
			stack.append(ch)
	return out

func _find_button(node: Node, text: String) -> Button:
	var stack: Array = [node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Button and (n as Button).text == text:
			return n
		for ch in n.get_children():
			stack.append(ch)
	return null

func _find_label_containing_text(node: Node, text: String) -> Label:
	var stack: Array = [node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Label and (n as Label).text.contains(text):
			return n
		for ch in n.get_children():
			stack.append(ch)
	return null

# ---------------------------------------------------------- stage data
func _test_stage_data() -> void:
	_check("stages: 4 stages", TourStages.STAGES.size() == 4)
	var ids := TourStages.stage_ids()
	_check("stages: ids in order", ids == ["sunset-court", "harbour-lights", "palm-garden", "mountain-lodge"], str(ids))
	var names: Array = []
	var fees: Array = []
	for s in TourStages.STAGES:
		names.append(String(s.get("name", "")))
		fees.append(int(s.get("fee", 0)))
	_check("stages: our own names", names == ["Sunset Court", "Harbour Lights", "Palm Garden", "Mountain Lodge"], str(names))
	_check("stages: our own fees 15000/40000/120000/300000", fees == [15000, 40000, 120000, 300000], str(fees))
	var forbidden_names := ["Paris", "Delhi", "London", "Tokyo"]
	var forbidden_fees := [200, 500, 2600, 4000]
	var clean := true
	for n in names:
		if forbidden_names.has(n):
			clean = false
	for f in fees:
		if forbidden_fees.has(f):
			clean = false
	_check("stages: no video names or fees", clean)
	_check("stages: unknown id returns empty", TourStages.stage_by_id("nope").is_empty())
	for s in TourStages.STAGES:
		_check("stages: pot is 2x fee for %s" % String(s.get("id", "")), TourStages.pot_for(s) == int(s.get("fee", 0)) * 2)

# -------------------------------------------------------- unlock rules
func _test_unlock_rules() -> void:
	var s1 := TourStages.stage_by_id("sunset-court")
	var s2 := TourStages.stage_by_id("harbour-lights")
	var s3 := TourStages.stage_by_id("palm-garden")
	var s4 := TourStages.stage_by_id("mountain-lodge")
	_check("unlock: stage 1 open at level 1, 0 wins", TourStages.is_unlocked(s1, 1, 0))
	_check("unlock: stage 2 locked at 2 tour wins", not TourStages.is_unlocked(s2, 1, 2))
	_check("unlock: stage 2 open at 3 tour wins", TourStages.is_unlocked(s2, 1, 3))
	_check("unlock: stage 3 locked at 7 tour wins", not TourStages.is_unlocked(s3, 1, 7))
	_check("unlock: stage 3 open at 8 tour wins", TourStages.is_unlocked(s3, 1, 8))
	_check("unlock: stage 4 locked at 15 wins, level 4", not TourStages.is_unlocked(s4, 4, 15))
	_check("unlock: stage 4 locked at 14 wins, level 5", not TourStages.is_unlocked(s4, 5, 14))
	_check("unlock: stage 4 open at 15 wins, level 5", TourStages.is_unlocked(s4, 5, 15))
	_check("unlock: unknown stage never unlocks", not TourStages.is_unlocked({}, 99, 99))
	var req := TourStages.unlock_requirement(s2, 1, 1)
	_check("unlock: locked stage names its requirement", req.contains("3") and req.contains("1/3"), req)
	_check("unlock: unlocked stage has no requirement", TourStages.unlock_requirement(s1, 1, 0) == "")
	var req4 := TourStages.unlock_requirement(s4, 4, 10)
	_check("unlock: stage 4 requirement names wins and level", req4.contains("15") and req4.contains("level 5"), req4)

# ---------------------------------------------------------- entry check
func _test_entry_check() -> void:
	var s1 := TourStages.stage_by_id("sunset-court")
	var s2 := TourStages.stage_by_id("harbour-lights")
	var ok := TourStages.entry_check(s1, 1, 0, 100000)
	_check("entry: unlocked + affordable passes", bool(ok.get("ok", false)) and int(ok.get("fee", 0)) == 15000 and int(ok.get("pot", 0)) == 30000, str(ok))
	var locked := TourStages.entry_check(s2, 1, 0, 1000)
	_check("entry: locked stage refuses", not bool(locked.get("ok", true)) and String(locked.get("reason", "")).contains("Locked"), str(locked))
	var broke := TourStages.entry_check(s1, 1, 0, 10000)
	_check("entry: broke player refuses", not bool(broke.get("ok", true)) and String(broke.get("reason", "")).contains("Not enough coins"), str(broke))
	var unknown := TourStages.entry_check({}, 1, 0, 1000)
	_check("entry: unknown stage refuses", not bool(unknown.get("ok", true)))
	# Refusals never touch coins.
	Save.coins = 1000
	Save.save()
	TourStages.entry_check(s2, 1, 0, Save.coins)
	TourStages.entry_check(s1, 1, 0, 100)
	_check("entry: refusals leave coins alone", Save.coins == 1000, str(Save.coins))

# ------------------------------------------- fee deduction + pot pooling
func _test_entry_fee_deduction() -> void:
	Save.coins = 100000
	Save.pending_stake = 0
	Save.save()
	# The REAL deduction path: a tour MatchScreen setup with the
	# stage fee as the stake locks (deducts) it at match start.
	var m := MatchScreen.new()
	m.setup("tour", 3, 0, "Arjun", 12, null, -1, 15000, 15000, false)
	_check("fee: setup deducts the 15000 entry fee", Save.coins == 85000, str(Save.coins))
	_check("fee: pending stake holds the fee", Save.pending_stake == 15000, str(Save.pending_stake))
	_check("fee: match stakes are 15000 + 15000", m.your_stake == 15000 and m.opp_stake == 15000)
	_check("fee: bot mirrors the stake", WorldTour.mirror_stake(15000) == 15000)
	_check("fee: pot pools both stakes (30000)", Stakes.pot(m.your_stake, m.opp_stake) == 30000)
	_check("fee: win pays the whole pot", Stakes.payout(15000, 15000, "win") == 30000)
	_check("fee: draw refunds the fee", Stakes.payout(15000, 15000, "draw") == 15000)
	_check("fee: loss pays nothing", Stakes.payout(15000, 15000, "loss") == 0)
	# Equal-stake matchmaking still applies (the online random guard).
	_check("fee: equal stakes agree", Stakes.random_match_stakes_agree([{"stake": 15000}, {"stake": 15000}], 15000))
	_check("fee: mismatched stakes refuse", not Stakes.random_match_stakes_agree([{"stake": 15000}, {"stake": 40000}], 15000))
	# Winner screen names the stage (and the pot).
	m.set_tour_stage("sunset-court")
	_check("fee: winner screen names the stage", m._stage_name().contains("Sunset Court"), m._stage_name())
	_check("fee: winner screen shows the pot", m._stage_name().contains("30000"), m._stage_name())
	_check("fee: mode label names the stage", m._mode_label_text().contains("Sunset Court"), m._mode_label_text())
	var plain := MatchScreen.new()
	plain.setup("tour", 3, 0, "Arjun", 12, null, -1, 15000, 15000, false)
	_check("fee: stage-less tour keeps plain stage name", plain._stage_name() == "World Tour", plain._stage_name())
	Save.pending_stake = 0
	Save.coins = 100000
	Save.save()
	m.free()
	plain.free()

# ------------------------------------------------ stage-win recording
func _test_stage_win_recording() -> void:
	Save.tour_wins_by_stage = {}
	Save.save()
	_check("stage wins: first win counts 1", TourStages.record_stage_win("sunset-court") == 1)
	_check("stage wins: second win counts 2", TourStages.record_stage_win("sunset-court") == 2)
	_check("stage wins: other stage still 0", TourStages.wins_on_stage("palm-garden") == 0)
	_check("stage wins: unknown stage records nothing", TourStages.record_stage_win("nope") == 0)
	Save.save()
	Save.load_save()
	_check("stage wins: persist across save/load", TourStages.wins_on_stage("sunset-court") == 2, str(Save.tour_wins_by_stage))
	# Malformed saved rows are dropped, never wedging the save.
	Save.tour_wins_by_stage = {"sunset-court": 3, "bogus": "junk", 7: 2}
	Save.save()
	Save.load_save()
	_check("stage wins: malformed rows dropped on load", Save.tour_wins_by_stage == {"sunset-court": 3}, str(Save.tour_wins_by_stage))
	Save.tour_wins_by_stage = {}
	Save.save()

# ------------------------------------------------------------ pass rules
func _test_pass_rules() -> void:
	_check("pass: 6 milestones", BmsPass.MILESTONES.size() == 6)
	var wins: Array = []
	var coins: Array = []
	var gems: Array = []
	var chests: Array = []
	for ms in BmsPass.MILESTONES:
		wins.append(int(ms.get("wins", 0)))
		coins.append(int(ms.get("coins", 0)))
		gems.append(int(ms.get("gems", 0)))
		chests.append(bool(ms.get("chest", false)))
	_check("pass: milestones every 5 wins", wins == [5, 10, 15, 20, 25, 30], str(wins))
	_check("pass: coin rewards 150/300/0/500/0/800", coins == [150, 300, 0, 500, 0, 800], str(coins))
	_check("pass: 20-win milestone pays 5 gems", gems == [0, 0, 0, 5, 0, 0], str(gems))
	_check("pass: chests at 15 and 25 wins", chests == [false, false, true, false, true, false], str(chests))
	# v10.4: the free track pays gems (no real money in it) and the
	# premium track is a separate table with its own price constant.
	_check("pass: free track has no prices", not str(BmsPass.MILESTONES).to_lower().contains("price"))
	_check("pass: premium track is 6 milestones", BmsPass.PREMIUM_MILESTONES.size() == 6)
	_check("pass: premium top pays 20 gems", int(BmsPass.PREMIUM_MILESTONES[5].get("gems", 0)) == 20)
	_check("pass: premium price is declared once", BmsPass.PREMIUM_PRICE == "$2.99")
	_check("pass: locked at 4 wins", BmsPass.milestone_state(0, 4, []) == "locked")
	_check("pass: ready at 5 wins", BmsPass.milestone_state(0, 5, []) == "ready")
	_check("pass: claimed reads claimed", BmsPass.milestone_state(0, 5, [0]) == "claimed")
	_check("pass: 3 more wins to the 5-win milestone", BmsPass.wins_needed(0, 2) == 3)
	_check("pass: next milestone is 0 at 0 wins", BmsPass.next_milestone_index(0, []) == 0)
	_check("pass: next skips claimed", BmsPass.next_milestone_index(12, [0, 1]) == 2)
	_check("pass: next is -1 when all claimed", BmsPass.next_milestone_index(30, [0, 1, 2, 3, 4, 5]) == -1)
	# Progress counts to the next UNREACHED milestone (render fix:
	# 12 wins with nothing claimed must say "3 more to Bronze chest",
	# not "0 more to +150 coins" — the 5/10 milestones are READY).
	_check("pass: next unreached at 0 wins is 0", BmsPass.next_unreached_index(0) == 0)
	_check("pass: next unreached at 12 wins is 2", BmsPass.next_unreached_index(12) == 2)
	_check("pass: next unreached at 30 wins is -1", BmsPass.next_unreached_index(30) == -1)
	_check("pass: banner counts to the next reward", BmsPass.banner_text_for(2, [], 28) == "3 more wins to your next reward · 28 days left", BmsPass.banner_text_for(2, [], 28))
	_check("pass: banner says ready when reached", BmsPass.banner_text_for(5, [], 28).contains("ready to claim"), BmsPass.banner_text_for(5, [], 28))
	_check("pass: banner says all claimed", BmsPass.banner_text_for(30, [0, 1, 2, 3, 4, 5], 28).contains("All rewards claimed"), BmsPass.banner_text_for(30, [0, 1, 2, 3, 4, 5], 28))

# ----------------------------------------------------------- pass claims
func _test_pass_claims() -> void:
	Save.chest_slots = []
	Save.matches_won = 5
	Save.bms_pass_season = BmsPass.current_season_id()
	Save.bms_pass_claimed = []
	Save.coins = 1000
	Save.save()
	var res: Dictionary = BmsPass.claim_milestone(0)
	_check("claim: 5-win milestone grants +150", bool(res.get("ok", false)) and int(res.get("coins", 0)) == 150, str(res))
	_check("claim: coins rose by exactly 150", Save.coins == 1150, str(Save.coins))
	_check("claim: recorded as claimed", Save.bms_pass_claimed.has(0))
	var again: Dictionary = BmsPass.claim_milestone(0)
	_check("claim: second claim refuses", not bool(again.get("ok", true)) and String(again.get("reason", "")).contains("Already claimed"), str(again))
	_check("claim: second claim grants nothing", Save.coins == 1150, str(Save.coins))
	var early: Dictionary = BmsPass.claim_milestone(1)
	_check("claim: 10-win milestone locked at 5 wins", not bool(early.get("ok", true)), str(early))
	# Chest milestone: full slots refuse honestly, free slot grants.
	Save.matches_won = 15
	Save.chest_slots = []
	for i in range(4):
		Chests.award_win()
	var full: Dictionary = BmsPass.claim_milestone(2)
	_check("claim: chest milestone refuses when slots full", not bool(full.get("ok", true)) and String(full.get("reason", "")).contains("full"), str(full))
	_check("claim: refused chest is NOT recorded claimed", not Save.bms_pass_claimed.has(2))
	Save.chest_slots = []
	var chest_res: Dictionary = BmsPass.claim_milestone(2)
	_check("claim: chest milestone grants a chest", bool(chest_res.get("ok", false)) and bool(chest_res.get("chest", false)) and Save.chest_slots.size() == 1, str(chest_res))
	_check("claim: chest milestone recorded", Save.bms_pass_claimed.has(2))
	_check("claim: unknown index refuses", not bool(BmsPass.claim_milestone(9).get("ok", true)))
	# Gem milestone: 20 wins pays +500 coins AND +5 gems, once.
	Save.matches_won = 20
	Save.coins = 1000
	Save.gems = 20
	var gem_res: Dictionary = BmsPass.claim_milestone(3)
	_check("claim: 20-win milestone grants +500 coins + 5 gems", bool(gem_res.get("ok", false)) and int(gem_res.get("coins", 0)) == 500 and int(gem_res.get("gems", 0)) == 5 and Save.coins == 1500 and Save.gems == 25, str(gem_res))
	# Premium track: refused without the pass, granted with it, and
	# claims live in their own list (never the free one).
	Save.matches_won = 30
	Save.bms_pass_premium_season = ""
	Save.bms_pass_premium_claimed = []
	Save.coins = 1000
	Save.gems = 20
	_check("premium: not owned without a purchase", not BmsPass.premium_owned())
	var prem_refused: Dictionary = BmsPass.claim_premium_milestone(5)
	_check("premium: claim refuses without the pass", not bool(prem_refused.get("ok", true)), str(prem_refused))
	Save.bms_pass_premium_season = BmsPass.current_season_id()
	_check("premium: owned for the bought season", BmsPass.premium_owned())
	var prem_res: Dictionary = BmsPass.claim_premium_milestone(5)
	_check("premium: top milestone grants +1500 coins + 20 gems", bool(prem_res.get("ok", false)) and int(prem_res.get("coins", 0)) == 1500 and int(prem_res.get("gems", 0)) == 20 and Save.coins == 2500 and Save.gems == 40, str(prem_res))
	_check("premium: claim recorded in the premium list only", Save.bms_pass_premium_claimed.has(5) and not Save.bms_pass_claimed.has(5))
	var prem_again: Dictionary = BmsPass.claim_premium_milestone(5)
	_check("premium: second claim refuses", not bool(prem_again.get("ok", true)))
	Save.bms_pass_premium_season = ""
	Save.bms_pass_premium_claimed = []
	Save.chest_slots = []
	Save.bms_pass_claimed = []
	Save.save()

# ----------------------------------------------------------- season math
func _test_season_math() -> void:
	_check("season: id for Dec 2026", BmsPass.season_id_for(2026, 12) == "2026-12")
	_check("season: label for Dec 2026", BmsPass.season_label({"year": 2026, "month": 12, "day": 3}) == "December 2026")
	_check("season: 28 days left on Dec 3", BmsPass.days_left_in_season({"year": 2026, "month": 12, "day": 3}) == 28)
	_check("season: 0 days left on Dec 31", BmsPass.days_left_in_season({"year": 2026, "month": 12, "day": 31}) == 0)
	_check("season: 18 days left on Feb 10, 2026", BmsPass.days_left_in_season({"year": 2026, "month": 2, "day": 10}) == 18)
	_check("season: 19 days left on Feb 10, 2024 (leap year)", BmsPass.days_left_in_season({"year": 2024, "month": 2, "day": 10}) == 19)
	_check("season: Feb 2026 has 28 days", BmsPass.days_in_month(2026, 2) == 28)
	_check("season: Feb 2024 has 29 days", BmsPass.days_in_month(2024, 2) == 29)
	# Rollover: last month's claims clear when the season changes.
	Save.bms_pass_season = "2026-11"
	Save.bms_pass_claimed = [0, 1]
	Save.save()
	BmsPass.ensure_season()
	_check("season: rollover clears last month's claims", Save.bms_pass_claimed.is_empty(), str(Save.bms_pass_claimed))
	_check("season: rollover sets the current season", Save.bms_pass_season == BmsPass.current_season_id(), Save.bms_pass_season)
	BmsPass.ensure_season()
	_check("season: ensure is a no-op when current", Save.bms_pass_claimed.is_empty())
	Save.bms_pass_claimed = []
	Save.save()

# ------------------------------------------------------- stage-select UI
func _test_stage_select_ui() -> void:
	Save.xp = 0 # level 1
	Save.tour_wins = 0
	Save.coins = 100000
	Save.save()
	var scr := TourStageSelectScreen.new()
	add_child(scr)
	await _frames(3)
	_check("stage UI: 4 stage cards", scr._stage_buttons.size() == 4)
	_check("stage UI: title is WORLD TOUR", _find_label_containing_text(scr, "WORLD TOUR") != null and _find_label_containing_text(scr, "BACK") != null)
	_stage_chosen = {}
	_stage_back = false
	scr.stage_chosen.connect(_on_stage_chosen)
	scr.go_back.connect(_on_stage_back)
	_check("stage UI: Harbour Lights shows its lock", scr.lock_text_for("harbour-lights").contains("3"), scr.lock_text_for("harbour-lights"))
	_check("stage UI: Sunset Court has no lock text", not scr.lock_text_for("sunset-court").contains("LOCKED"), scr.lock_text_for("sunset-court"))
	# Locked tap: no start, notice says why.
	var locked_btn: Button = scr._stage_buttons[2]["button"]
	locked_btn.pressed.emit()
	await _frames(1)
	_check("stage UI: locked tap starts nothing", _stage_chosen.is_empty())
	_check("stage UI: locked tap says why", scr.notice_text().contains("LOCKED"), scr.notice_text())
	# Unlocked tap: emits the stage.
	var open_btn: Button = scr._stage_buttons[0]["button"]
	open_btn.pressed.emit()
	await _frames(1)
	_check("stage UI: unlocked tap emits Sunset Court", String(_stage_chosen.get("id", "")) == "sunset-court", str(_stage_chosen))
	var labels := _all_labels(scr)
	var joined := " | ".join(labels)
	_check("stage UI: no video-game pass wording", not joined.contains("Carrom" + " Pass"), joined)
	_check("stage UI: no reference-game wording", not joined.contains("Carrom" + " Pool"), joined)
	scr.queue_free()
	await _frames(1)

func _on_stage_chosen(stage: Dictionary) -> void:
	_stage_chosen = stage

func _on_stage_back() -> void:
	_stage_back = true

# ------------------------------------------------------------ pass UI
func _test_pass_ui() -> void:
	Save.matches_won = 12
	Save.chest_slots = []
	Save.bms_pass_season = BmsPass.current_season_id()
	Save.bms_pass_claimed = []
	Save.coins = 1000
	Save.save()
	var scr := BmsPassScreen.new()
	add_child(scr)
	await _frames(3)
	_check("pass UI: 6 milestone rows", scr._claim_buttons.size() == 6)
	_check("pass UI: first milestone offers CLAIM", (scr._claim_buttons[0]["button"] as Button).text == "CLAIM")
	_check("pass UI: third milestone is LOCKED at 12 wins", (scr._claim_buttons[2]["button"] as Button).text == "LOCKED")
	var labels := _all_labels(scr)
	var joined := " | ".join(labels)
	_check("pass UI: title is BMS PASS", joined.contains("BMS PASS"), joined)
	_check("pass UI: no video-game pass wording", not joined.contains("Carrom" + " Pass"), joined)
	_check("pass UI: free track stated", joined.contains("FREE"), joined)
	_check("pass UI: season line shows real days left", joined.contains("days left"), joined)
	_check("pass UI: progress counts to the next unreached milestone", joined.contains("3 more to Bronze chest"), joined)
	# CLAIM on the ready milestone grants +150 and flips to CLAIMED.
	var coins0: int = Save.coins
	var claim0: Button = scr._claim_buttons[0]["button"]
	claim0.pressed.emit()
	await _frames(1)
	_check("pass UI: CLAIM grants +150 coins", Save.coins == coins0 + 150, str(Save.coins))
	_check("pass UI: CLAIM flips to CLAIMED", claim0.text == "CLAIMED ✓", claim0.text)
	_check("pass UI: status line confirms the grant", scr.status_text().contains("150"), scr.status_text())
	# A second press on the now-disabled CLAIM grants nothing.
	claim0.pressed.emit()
	await _frames(1)
	_check("pass UI: second CLAIM grants nothing more", Save.coins == coins0 + 150, str(Save.coins))
	scr.queue_free()
	await _frames(1)
	Save.bms_pass_claimed = []
	Save.save()

# ------------------------------------------------------- VS stage badge
func _test_vs_stage_badge() -> void:
	var vs := VsPairingScreen.new()
	vs.set_stage_name("Sunset Court")
	vs.set_subtitle("WORLD TOUR")
	add_child(vs)
	await _frames(3)
	_check("VS badge: subtitle says WORLD TOUR for a stage match", _find_label_containing_text(vs, "WORLD TOUR") != null)
	var badge := vs.get_node_or_null("ArenaBanner")
	_check("VS badge: ArenaBanner exists", badge != null)
	var badge_text := ""
	if badge != null and badge.get_child_count() > 0:
		badge_text = (badge.get_child(0) as Label).text
	_check("VS badge: shows the stage name", badge_text == "Sunset Court", badge_text)
	vs.set_stage_name("Palm Garden")
	await _frames(1)
	if badge != null and badge.get_child_count() > 0:
		badge_text = (badge.get_child(0) as Label).text
	_check("VS badge: updates live to the new stage", badge_text == "Palm Garden", badge_text)
	var plain := VsPairingScreen.new()
	add_child(plain)
	await _frames(3)
	var plain_badge := plain.get_node_or_null("ArenaBanner")
	var plain_text := ""
	if plain_badge != null and plain_badge.get_child_count() > 0:
		plain_text = (plain_badge.get_child(0) as Label).text
	_check("VS badge: no stage keeps the table name", plain_text == "SILVER TABLE", plain_text)
	_check("VS badge: no stage keeps RANDOM MATCH", _find_label_containing_text(plain, "RANDOM MATCH") != null)
	vs.queue_free()
	plain.queue_free()
	await _frames(1)

# ------------------------------------------- home tile + pass banner
func _test_home_tile_and_banner() -> void:
	Save.player_name = "Test Player"
	Save.coins = 5432
	Save.xp = 1200 # level 3
	Save.matches_won = 2
	Save.bms_pass_season = BmsPass.current_season_id()
	Save.bms_pass_claimed = []
	Save.account_gmail = "test.player@gmail.com"
	Save.account_verified = true
	Supabase.configured = false
	var home := HomeScreen.new()
	add_child(home)
	await _frames(5)
	_arena_pressed = false
	_pass_pressed = false
	home.arena_chosen.connect(_on_arena_pressed)
	home.pass_requested.connect(_on_pass_pressed)
	var tour_btn := _find_button(home, "WORLD TOUR")
	_check("home: WORLD TOUR tile exists", tour_btn != null)
	if tour_btn != null:
		tour_btn.pressed.emit()
	_check("home: WORLD TOUR tile emits arena_chosen", _arena_pressed)
	var labels := _all_labels(home)
	var joined := " | ".join(labels)
	_check("home: BMS Pass banner exists", joined.contains("BMS PASS"), joined)
	_check("home: banner shows wins to the next reward", joined.contains("more wins to your next reward"), joined)
	_check("home: banner shows real days left", joined.contains("days left"), joined)
	# The banner is an _info_tile button (empty text, two labels
	# inside) — find it by its title label instead.
	var banner: Button = null
	var stack: Array = [home]
	while not stack.is_empty() and banner == null:
		var n: Node = stack.pop_back()
		if n is Button:
			var inner := _all_labels(n)
			if inner.has("BMS PASS — FREE rewards"):
				banner = n
		for ch in n.get_children():
			stack.append(ch)
	_check("home: pass banner button found", banner != null)
	if banner != null:
		banner.pressed.emit()
	_check("home: pass banner emits pass_requested", _pass_pressed)
	home.queue_free()
	await _frames(1)

func _on_arena_pressed() -> void:
	_arena_pressed = true

func _on_pass_pressed() -> void:
	_pass_pressed = true

func _finish() -> void:
	if _had_save:
		var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		if f:
			f.store_string(_saved_cfg)
			f.close()
		Save.load_save()
	elif FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(SAVE_PATH)
		Save.load_save()
	print("=== v10 tourpass tests: %d passed, %d failed ===" % [_passed, _failed])
	for f in _failures:
		print("FAIL: ", f)
	get_tree().quit(0 if _failed == 0 else 1)
