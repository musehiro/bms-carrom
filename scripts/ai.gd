class_name CarromAI
extends RefCounted

## Error-based AI (design doc 6.2): the AI picks a shot by geometry,
## then adds Gaussian aim/power error per difficulty. Easy never chases the
## queen; Medium sometimes does; Hard chases her and plays cut + bank shots.
##
## Dec 17 night (user): difficulty scales by LEVEL — a higher-level bot
## plays very well and is hard to beat, but a real player must always
## have a genuine chance: never unbeatable, never weak at high level.
## Measured before this change (open single-coin probe, 240 shots per
## tier): even Master pocketed only 42% — the aim went at the coin's
## CENTRE, so every cut shot sent the coin along the striker's line
## instead of to the pocket. The aim now goes at the ghost-ball contact
## point (coin centre minus pocket direction x contact distance), the
## striker slides to line the shot up, and the error table below is
## calibrated by simulation so each tier pockets open coins at a human
## rate and still misses sometimes (see dec17_bot_difficulty verify).
## Shot CHOICE is human too: among near-best candidates the pick is
## weighted-random (skilled bots pick the best more often), never the
## same robotic best shot every time.
##
## Difficulties: 0 Easy, 1 Medium, 2 Hard, 3 Advanced, 4 Expert, 5 Master
## (World Tour bots, v8 — all above Hard). Aim sigma in degrees; a
## small outright-miss chance remains at EVERY tier, Master included —
## that is what keeps a high-level bot beatable.
## Difficulties 3+ also play SMARTER, not just straighter (v8):
##   * Queen cover is urgent: when the queen is pending for the AI (she
##     must be covered on this very shot or she returns), own-coin shots
##     get a big bonus — the cover comes first.
##   * Defensive when ahead: ahead by 2+ coins, the AI stops chasing
##     the queen (she is not worth the risk) and penalises high cut
##     angles harder — it protects the lead instead of gambling.
##     EXCEPTION (last-coin guard): at 8 pocketed with the queen still
##     uncovered, the queen is the ONLY target — a plain 9th coin
##     forfeits the board, so defending never suppresses the chase there.
##   * Striker safety: shots whose striker would end up near a pocket
##     (a foul waiting to happen) are penalised.
##   * Bank shots: when no direct shot exists, the AI tries a
##     one-cushion bank (mirror the target across the cushion) before
##     falling back to a defensive nudge.

const ERRORS := [
	{"aim_deg": 3.0, "power": 0.16, "miss_chance": 0.12, "queen_chase": 0.0},
	{"aim_deg": 1.7, "power": 0.09, "miss_chance": 0.04, "queen_chase": 0.5},
	{"aim_deg": 1.0, "power": 0.055, "miss_chance": 0.015, "queen_chase": 1.0},
	# Dec 22 (user): upper tiers tightened — a Lv20+ bot was
	# losing like a beginner in full-match simulation (queen-
	# cover duty handicaps it); Expert/Master now play truly
	# strong, miss chance still never zero.
	{"aim_deg": 0.70, "power": 0.035, "miss_chance": 0.006, "queen_chase": 1.0},
	{"aim_deg": 0.42, "power": 0.020, "miss_chance": 0.002, "queen_chase": 1.0},
	{"aim_deg": 0.30, "power": 0.015, "miss_chance": 0.001, "queen_chase": 1.0},
]

## Shot-choice temperature per tier: lower = picks the geometrically
## best shot more often. Even Master sometimes takes the second shot
## a human would fancy; Easy wanders among the decent ones.
const CHOICE_TEMP := [110.0, 85.0, 55.0, 32.0, 18.0, 10.0]

## Fine level scaling inside a tier (Dec 17): a Lv 24 Advanced bot is
## a little straighter than a Lv 15 one, a Lv 60 Master straighter
## than a Lv 45 one — smooth, never a cliff, never zero error.
static func level_error_scale(bot_level: int) -> float:
	if bot_level < 1:
		return 1.0
	# Dec 22 (user): a Lv20 bot with a good disc played poorly.
	# The old scale was >1.0 until Lv27, inflating a Lv20 bot's
	# aim error above its tier. Now Lv20 = 0.90, Lv30 = 0.76.
	# Dec 25 (user): skill must keep scaling ABOVE Lv30 too —
	# the old 0.62 floor stopped all growth at Lv40, so Lv45
	# played exactly like Lv40. Floor is now 0.50 (reached
	# ~Lv49): Lv40 = 0.62, Lv45 = 0.55, still never zero, a
	# Master still misses sometimes and stays beatable.
	return clampf(1.18 - 0.014 * float(bot_level), 0.50, 1.16)

## Dec 22 (user): the bot's DISC must show in its play, like a
## real player's paid disc (Force already applies in _shoot via
## striker_for_seat; Aim now tightens shot error too). Tier
## 1 = free starter (a little loose), 10 = good paid disc,
## 20 = top disc. Unknown tier (-1) = neutral.
static func disc_error_scale(disc_tier: int) -> float:
	if disc_tier < 1:
		return 1.0
	return clampf(1.14 - 0.017 * float(clampi(disc_tier, 1, 20)), 0.80, 1.12)

static func _gauss(sigma: float) -> float:
	# Box-Muller gaussian.
	var u1 := randf()
	var u2 := randf()
	if u1 < 0.00001:
		u1 = 0.00001
	return sqrt(-2.0 * log(u1)) * cos(TAU * u2) * sigma

## Choose a shot. Returns {"striker_x": float, "dir": Vector2,
## "power": float, "complexity": float 0..1}. ai_seat is the AI's
## seat (default 1, the top seat in solo/tour matches). bot_level
## (>= 1 for matchmaking/tour bots with a real level) fine-scales
## the error inside the tier; -1 = tier only (direct BOT choice).
static func choose_shot(pieces: Array, own_color: String, difficulty: int, rules_state: Dictionary, is_break: bool, ai_seat: int = 1, bot_level: int = -1, disc_tier: int = -1, onboarding_easy: bool = false) -> Dictionary:
	var cfg: Dictionary = (ERRORS[clampi(difficulty, 0, ERRORS.size() - 1)] as Dictionary).duplicate()
	var scale := level_error_scale(bot_level) * disc_error_scale(disc_tier)
	if onboarding_easy:
		# Dec 22 (user): the player's first ~5 bot matches are
		# VERY easy so a new player wins and learns — extra aim
		# and power error plus more outright misses, whatever
		# level/disc the disguised bot shows. Match 6+ plays
		# true to its shown level and disc.
		scale *= 1.70
		cfg["miss_chance"] = maxf(float(cfg["miss_chance"]), 0.25)
		cfg["queen_chase"] = 0.0
	cfg["aim_deg"] = float(cfg["aim_deg"]) * scale
	cfg["power"] = float(cfg["power"]) * scale
	var baseline_y := CarromPhysics.baseline_y(1) # AI plays from the top
	var best := {}
	var best_score := -1.0e9

	# Game sense (v8): how the board stands for the AI.
	var my_team := CarromRules.team_of(rules_state, ai_seat)
	var my_pocketed := int((rules_state.get("pocketed", [0, 0]) as Array)[my_team])
	var opp_pocketed := int((rules_state.get("pocketed", [0, 0]) as Array)[1 - my_team])
	var ahead_by := my_pocketed - opp_pocketed
	var defending := ahead_by >= 2
	# Last-coin guard (win/lose fix): pocketing your 9th coin while the
	# queen is still uncovered LOSES the board (rules.gd: the queen must
	# be "covered", or already covered by the opponent — then clearing
	# your coins still wins). At 8 coins with the queen uncovered, the
	# AI must chase the queen and NEVER take the plain 9th-coin shot.
	# The one safe exception is a queen pending for the AI herself:
	# pocketing an own coin on this shot COVERS her (rules.gd), so the
	# cover shot is the winning shot, not a forfeit. A queen pending for
	# the other side can never be the state at the AI's turn start (the
	# shooter keeps the turn after pocketing her), but it is treated as
	# uncovered here anyway — the safe default.
	# Disc Pool has no queen, so there is no forfeit and no guard:
	# potting the last puck simply wins. The guard below is Classic-only.
	var is_discpool := String(rules_state.get("game_mode", "classic")) == "discpool"
	var is_freestyle := String(rules_state.get("game_mode", "classic")) == "freestyle"
	var queen_state := String(rules_state.get("queen", "board"))
	var queen_pending_me := not is_discpool and not is_freestyle and queen_state == "pending" and int(rules_state.get("queen_owner", -1)) == ai_seat
	# Dec 17 (user): a bot under the queen-cover requirement also
	# forfeits by clearing after the OPPONENT covered her, so for
	# it "covered" only counts when it covered her itself.
	var cover_required := not is_freestyle and int(rules_state.get("queen_cover_required_team", -1)) == my_team
	var queen_covered_by_me := queen_state == "covered" and int(rules_state.get("queen_owner", -1)) >= 0 and CarromRules.team_of(rules_state, int(rules_state["queen_owner"])) == my_team
	# Dec 25 (user: bot fouls/plays poor on purpose): if the
	# opponent already covered the queen, a cover-required bot
	# can no longer win — the old guard then made it soft-nudge
	# forever at 8 coins, which reads exactly like intentional
	# fouling. Guard only while the queen is still obtainable;
	# in the lost position it plays its normal shot and the
	# board ends honestly.
	var queen_obtainable := queen_state == "board" or queen_state == "returned" or queen_state == "pending"
	var last_coin_guard := not is_discpool and not is_freestyle and my_pocketed == CarromRules.pieces_per_side(rules_state) - 1 and not queen_pending_me and queen_obtainable
	# Queen pending for the AI: she MUST be covered on this shot or she
	# goes back to the centre — covering her outranks everything.

	# Candidate targets: own coins, plus the queen when allowed.
	# Defending a lead: never chase the queen — she is not worth the risk.
	# EXCEPT under the last-coin guard: at 8 coins with the queen
	# uncovered, the queen is the ONLY safe target — defending must never
	# suppress queen-chasing there (a plain 9th coin forfeits the board).
	var targets: Array = []
	for p in pieces:
		if not p["active"]:
			continue
		if is_freestyle and p["kind"] != "striker":
			targets.append(p) # any piece counts (Dec 21)
		elif p["kind"] == own_color:
			if not last_coin_guard:
				targets.append(p)
		elif p["kind"] == "queen" and (last_coin_guard or cover_required or (float(cfg["queen_chase"]) > 0.0 and not defending)):
			# "returned" is on the board too (she went back to the centre).
			# A cover-required bot MUST hunt her (pieces alone can
			# never win for it), even while defending / on Easy.
			if my_pocketed >= 1 and (queen_state == "board" or queen_state == "returned"):
				if last_coin_guard or randf() < maxf(float(cfg["queen_chase"]), 0.65 if cover_required else 0.0):
					targets.append(p)

	if is_break or targets.is_empty():
		if last_coin_guard:
			# No queen to aim at (she is off the board in this position):
			# NEVER blast the centre cluster — a hard break could pocket
			# the 9th coin and lose the board on the spot. Soft nudge
			# straight down the middle instead.
			var guard_x := CarromPhysics.nearest_clear_baseline_pos(
				pieces, Vector2(CarromPhysics.BOARD_CENTER.x, baseline_y), "x").x
			return _apply_error({"striker_x": guard_x, "dir": Vector2.DOWN, "power": 0.3, "complexity": 0.8}, cfg)
		# Break: aim at the centre cluster with near-full power.
		var sx := CarromPhysics.BOARD_CENTER.x + _gauss(30.0)
		# Dec 22: never break from a blocked spot.
		sx = CarromPhysics.nearest_clear_baseline_pos(
			pieces, Vector2(sx, baseline_y), "x").x
		var from := Vector2(sx, baseline_y)
		var dir := (CarromPhysics.BOARD_CENTER - from).normalized()
		var break_shot := {"striker_x": sx, "dir": dir, "power": 0.95, "complexity": 0.5}
		if difficulty >= 4 and not onboarding_easy:
			break_shot = _avoid_foul(pieces, break_shot, own_color,
				disc_tier, is_freestyle)
		return _apply_error(break_shot, cfg)

	var pockets := CarromPhysics.pocket_centers()
	# Direct shots, ghost-ball geometry (Dec 17): for each target and
	# pocket, the striker must arrive at the contact point
	# coin - pocket_dir * (coin_r + striker_r) so the coin leaves
	# toward the pocket. Striker spots: lined up with the contact
	# point, plus offsets a human might slide to for a better angle.
	# Opponent-last-coin guard: pocketing the opponent's final coin
	# forfeits the board, so when they sit at 8 the bot avoids shots
	# whose target or coin path runs near that last coin.
	var opp_last := Vector2.INF
	if not is_discpool and not is_freestyle and opp_pocketed == CarromRules.pieces_per_side(rules_state) - 1:
		for p in pieces:
			if p["active"] and p["kind"] != own_color and p["kind"] != "queen" and p["kind"] != "striker":
				opp_last = p["pos"]
	var candidates: Array = []
	var contact := CarromPhysics.COIN_R + CarromPhysics.STRIKER_R
	var base_lo := CarromPhysics.BOARD_CENTER.x - CarromPhysics.BASELINE_HALF_LEN
	var base_hi := CarromPhysics.BOARD_CENTER.x + CarromPhysics.BASELINE_HALF_LEN
	for target in targets:
		var tpos: Vector2 = target["pos"]
		for pocket in pockets:
			var pk: Vector2 = pocket
			if not CarromPhysics.path_clear(pieces, tpos, pk, target):
				continue
			var to_pocket: Vector2 = pk - tpos
			var d2: float = to_pocket.length()
			if d2 < 1.0:
				continue
			var pocket_dir := to_pocket / d2
			var ghost: Vector2 = tpos - pocket_dir * contact
			var tried: Array = []
			for off in [0.0, -70.0, 70.0, -140.0, 140.0]:
				var sx := clampf(ghost.x + off, base_lo, base_hi)
				var dup := false
				for t in tried:
					if absf(float(t) - sx) < 8.0:
						dup = true
				if dup:
					continue
				tried.append(sx)
				var from := Vector2(sx, baseline_y)
				# Dec 22 (user video): a blocked baseline spot
				# is not a shot the bot may take — slide clear.
				if CarromPhysics.placement_blocked(pieces, from):
					continue
				if not CarromPhysics.path_clear(pieces, from, ghost, target):
					continue
				var to_ghost := ghost - from
				var d1 := to_ghost.length()
				if d1 < 1.0:
					continue
				var shot_dir := to_ghost / d1
				# Cut angle between striker line and coin-to-pocket line.
				var cut := rad_to_deg(acos(clampf(shot_dir.dot(pocket_dir), -1.0, 1.0)))
				if cut > 72.0:
					continue
				var score: float = 1000.0 - d1 * 0.35 - d2 * 0.55 - cut * 7.0
				if target["kind"] == "queen":
					# Dec 25: a cover-required bot that lets the
					# player cover the queen first can NEVER win
					# (Dec 17 rule) — so it hunts her at the
					# first real chance, like a strong player
					# who knows the board turns on her.
					score += 240.0 if cover_required else 120.0
				if queen_pending_me and target["kind"] == own_color:
					# Cover first — losing the queen costs 3 points.
					score += 200.0
				if defending:
					# Protect the lead: high cut angles are a gamble.
					score -= cut * 4.0
				# Striker safety: follow-through past the coin toward a
				# pocket is a foul waiting to happen.
				score -= _striker_end_risk(tpos, shot_dir, pockets, difficulty)
				if opp_last != Vector2.INF:
					if tpos.distance_to(opp_last) < 110.0:
						score -= 300.0
					var seg_t := clampf((opp_last - tpos).dot(pocket_dir), 0.0, d2)
					if (tpos + pocket_dir * seg_t).distance_to(opp_last) < 50.0:
						score -= 220.0
				# Power: enough for striker + coin travel; a cut coin
				# only takes cos(cut) of the speed, so hit cuts firmer.
				var power := clampf((0.24 + (d1 + d2) / 1700.0) / sqrt(maxf(cos(deg_to_rad(cut)), 0.45)), 0.28, 0.9)
				candidates.append({"striker_x": sx, "dir": shot_dir,
					"power": power, "score": score,
					"complexity": clampf(cut / 72.0 * 0.7 + d2 / 700.0 * 0.3, 0.0, 1.0)})
	if not candidates.is_empty():
		# Dec 25 (user): Lv20+ (Expert/Master) must aim STRONG
		# and never foul like it means it. Geometry alone kept
		# choosing straight follow-through shots whose striker
		# followed the coin into the pocket (measured 6-8.5%
		# striker fouls on open shots at Lv20-45, WORSE at
		# Lv45 — the stronger disc follows through more). A
		# strong bot now READS the shot like a strong player:
		# it simulates its best lines with the real physics
		# and rejects/softens any line that pockets the
		# striker, pockets the opponent's coin, or wastes a
		# pocketing line — before the human error is added, so
		# it still misses sometimes and stays beatable.
		if difficulty >= 4 and not onboarding_easy:
			candidates = _screen_candidates(pieces, candidates,
				own_color, disc_tier, is_freestyle)
		best = _pick_candidate(candidates, difficulty, bot_level)
	if best.is_empty():
		# No direct shot: try a one-cushion bank before the nudge.
		best = _find_bank_shot(pieces, targets, pockets, baseline_y, cfg, queen_pending_me, defending)
		if not best.is_empty() and difficulty >= 4 and not onboarding_easy:
			best = _avoid_foul(pieces, best, own_color, disc_tier, is_freestyle)
	if best.is_empty():
		# No clean shot: hit the nearest own coin toward the nearest pocket
		# with a soft touch (defensive nudge).
		var nearest = null
		var nearest_d := 1.0e9
		for target in targets:
			var d := Vector2(target["pos"].x, baseline_y).distance_to(target["pos"])
			if d < nearest_d:
				nearest_d = d
				nearest = target
		if nearest == null:
			var clear_x := CarromPhysics.nearest_clear_baseline_pos(
				pieces, Vector2(CarromPhysics.BOARD_CENTER.x, baseline_y), "x").x
			return {"striker_x": clear_x, "dir": Vector2.DOWN, "power": 0.4, "complexity": 0.4}
		var from := Vector2(clampf(nearest["pos"].x, CarromPhysics.BOARD_CENTER.x - CarromPhysics.BASELINE_HALF_LEN, CarromPhysics.BOARD_CENTER.x + CarromPhysics.BASELINE_HALF_LEN), baseline_y)
		from = CarromPhysics.nearest_clear_baseline_pos(pieces, from, "x")
		best = {"striker_x": from.x, "dir": (nearest["pos"] - from).normalized(), "power": 0.45, "complexity": 0.6}
	return _apply_error(best, cfg)

## Human shot choice (Dec 17): weighted pick among near-best
## candidates — skilled bots take the best shot most of the time,
## weaker bots wander. Never an absurd shot (score floor), never
## the identical robotic best every single time.
static func _pick_candidate(candidates: Array, difficulty: int, bot_level: int = -1) -> Dictionary:
	var sorted := candidates.duplicate()
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["score"]) > float(b["score"]))
	var best_score := float(sorted[0]["score"])
	var temp: float = CHOICE_TEMP[clampi(difficulty, 0, CHOICE_TEMP.size() - 1)]
	if bot_level >= 1:
		# Dec 25: choice discipline scales with level too —
		# a Lv45 takes the best line more often than a Lv20,
		# who takes it more often than a Lv10. Never zero:
		# even a Master sometimes fancies the second shot.
		temp *= clampf(1.15 - 0.012 * float(bot_level), 0.55, 1.10)
	var weights: Array = []
	var total := 0.0
	for c in sorted:
		var gap := best_score - float(c["score"])
		var w := 0.0 if gap > 260.0 else exp(-gap / temp)
		weights.append(w)
		total += w
	var roll := randf() * total
	for i in range(sorted.size()):
		roll -= float(weights[i])
		if roll <= 0.0:
			var pick: Dictionary = (sorted[i] as Dictionary).duplicate()
			pick.erase("score")
			return pick
	var pick0: Dictionary = (sorted[0] as Dictionary).duplicate()
	pick0.erase("score")
	return pick0

## ---- Strong-bot shot reading (Dec 25, user) ----
## Simulate one exact shot (before human error) on a copy of
## the board with the bot disc's Force/SPIN approximated from
## its tier, and report what falls: own coins, queen,
## opponent coins, striker (foul). The real shot then gets
## the level's human error on top, so reading the line makes
## a Lv20+ bot strong and foul-shy, never robotic-perfect.
static func _simulate_shot(pieces: Array, shot: Dictionary,
		own_color: String, disc_tier: int, is_freestyle: bool) -> Dictionary:
	var copy: Array = []
	var striker: Dictionary = {}
	for p in pieces:
		var q: Dictionary = (p as Dictionary).duplicate()
		q["vel"] = Vector2.ZERO
		copy.append(q)
		if String(q["kind"]) == "striker":
			striker = q
	if striker.is_empty():
		return {"own": 0, "queen": 0, "opp": 0, "foul": false}
	striker["active"] = true
	striker["pos"] = Vector2(float(shot["striker_x"]),
		CarromPhysics.baseline_y(1))
	var tier := clampi(disc_tier, 1, 20) if disc_tier >= 1 else 6
	var force_f := 1.0 + 0.01 * float(tier - 1)
	striker["spin"] = 0.80 if tier <= 1 else clampf(1.0 + 0.03 * float(tier), 1.03, 1.57)
	striker["vel"] = (shot["dir"] as Vector2) * float(shot["power"]) \
		* CarromPhysics.MAX_SPEED * force_f
	var res := CarromPhysics.simulate(copy, 6.0)
	var own := 0
	var queen := 0
	var opp := 0
	for kind in res["pocketed"]:
		if String(kind) == "queen":
			queen += 1
		elif is_freestyle or String(kind) == own_color:
			own += 1
		else:
			opp += 1
	return {"own": own, "queen": queen, "opp": opp,
		"foul": bool(res["striker_pocketed"])}

## Score one simulated line. A striker foul is the worst
## outcome on the board (coin returned + due) — a strong bot
## treats it that way, however pretty the coin line looks.
static func _sim_score(sim: Dictionary) -> float:
	var s := float(sim["own"]) * 450.0 + float(sim["queen"]) * 520.0 \
		- float(sim["opp"]) * 520.0
	if bool(sim["foul"]):
		s -= 950.0
	return s

## If the exact line fouls, try the same line softer — the
## classic strong-player stop shot: coin drops, striker
## stays. Adopts the softest variant that still pockets
## without fouling, else a no-foul variant over a foul.
static func _avoid_foul(pieces: Array, shot: Dictionary,
		own_color: String, disc_tier: int, is_freestyle: bool) -> Dictionary:
	var sim := _simulate_shot(pieces, shot, own_color, disc_tier, is_freestyle)
	if not bool(sim["foul"]):
		return shot
	var best := shot
	var best_score := _sim_score(sim)
	for f in [0.78, 0.62, 0.48]:
		var variant: Dictionary = shot.duplicate()
		variant["power"] = clampf(float(shot["power"]) * f, 0.15, 1.0)
		var vsim := _simulate_shot(pieces, variant, own_color,
			disc_tier, is_freestyle)
		var vscore := _sim_score(vsim)
		# Prefer pocketing without fouling; any no-foul line
		# beats the fouling original even if the coin stays.
		if vscore > best_score:
			best = variant
			best_score = vscore
			if not bool(vsim["foul"]) and int(vsim["own"]) + int(vsim["queen"]) > 0:
				break
	return best

## Read the best geometric lines with real physics and
## re-score them by what actually falls. Only the top lines
## are read (bounded cost on a 1 GB phone: <=6 simulations +
## softening retries, once per bot turn, inside its think
## time). Returns just those read lines, re-scored.
static func _screen_candidates(pieces: Array, candidates: Array,
		own_color: String, disc_tier: int, is_freestyle: bool) -> Array:
	var sorted := candidates.duplicate()
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["score"]) > float(b["score"]))
	var out: Array = []
	for i in range(mini(5, sorted.size())):
		var cand: Dictionary = (sorted[i] as Dictionary).duplicate()
		var sim := _simulate_shot(pieces, cand, own_color,
			disc_tier, is_freestyle)
		if bool(sim["foul"]):
			var softened := _avoid_foul(pieces, cand, own_color,
				disc_tier, is_freestyle)
			if float(softened["power"]) != float(cand["power"]):
				cand["power"] = float(softened["power"])
				sim = _simulate_shot(pieces, cand, own_color,
					disc_tier, is_freestyle)
		if not bool(sim["foul"]) and int(sim["own"]) + int(sim["queen"]) > 0:
			# Power margin: a line that only just drops the
			# coin in the exact read dies under the human
			# error added after. If a firmer version of the
			# same line still drops it without fouling, a
			# strong player hits it that firm.
			var firmer: Dictionary = cand.duplicate()
			firmer["power"] = clampf(float(cand["power"]) * 1.12, 0.15, 1.0)
			if float(firmer["power"]) > float(cand["power"]) + 0.01:
				var fsim := _simulate_shot(pieces, firmer, own_color,
					disc_tier, is_freestyle)
				if not bool(fsim["foul"]) and int(fsim["opp"]) == 0 \
						and int(fsim["own"]) + int(fsim["queen"]) \
						>= int(sim["own"]) + int(sim["queen"]):
					cand["power"] = float(firmer["power"])
					sim = fsim
		# Penalty-only re-score: reading the line REJECTS
		# foul/opponent lines, it does not promote a fragile
		# line just because it drops in the exact read —
		# geometry + choice discipline still rank the clean
		# lines (promoting sim-pocket lines measurably lowered
		# the real pocket rate: thin cuts die under the human
		# error added after the read).
		var penalty := -520.0 * float(sim["opp"])
		if bool(sim["foul"]):
			penalty -= 950.0
		cand["score"] = float(cand["score"]) + penalty
		out.append(cand)
	return out

## ---- Human-like aiming (Dec 17 + Dec 18, user) ----
## After the 10 s matchmaking wait the player must never start
## thinking "this is a bot": the striker searches smoothly like a
## person thinking which piece to hit, pauses, adjusts, then shoots.
## No instant/teleporting aim, no fixed robotic timing.
## Dec 18 (user phone): while the disc is moving side to side there
## are NO aim dots/arrow at all — a real player shows no guide while
## sliding the striker into place. The guide appears only once the
## disc has settled at the aiming point, briefly, while the pull
## builds and the last small correction lands, then the shot fires.
## human_plan() rolls one shot's timeline; human_pose() samples it.
## Match plays the pose each frame and fires the exact chosen shot
## when the plan completes — presentation only, physics untouched.
static func human_plan(shot: Dictionary, difficulty: int, start_x: float) -> Dictionary:
	var complexity := clampf(float(shot.get("complexity", 0.4)), 0.0, 1.0)
	var final_x := float(shot["striker_x"])
	var base_lo := CarromPhysics.BOARD_CENTER.x - CarromPhysics.BASELINE_HALF_LEN
	var base_hi := CarromPhysics.BOARD_CENTER.x + CarromPhysics.BASELINE_HALF_LEN
	# Thinking time: longer on hard/queen/bank shots, never fixed.
	var think := randf_range(0.55, 1.35) + complexity * randf_range(0.3, 0.9)
	# Search: the player first slides to a spot they are
	# considering, looks, then moves to the final spot — every
	# turn (Dec 18 v13.2 check: the 55% roll left turns with no
	# side-to-side searching slide at all, which reads robotic;
	# the user expects the bot to slide searching, guide-free,
	# then settle and aim briefly).
	var search_x := start_x
	var has_search := true
	if has_search:
		var dir_sign := 1.0 if randf() < 0.5 else -1.0
		search_x = clampf(final_x + dir_sign * randf_range(55.0, 175.0), base_lo, base_hi)
		if absf(search_x - start_x) < 25.0:
			search_x = clampf(start_x + dir_sign * randf_range(60.0, 140.0), base_lo, base_hi)
	var search_time := clampf(absf(search_x - start_x) / randf_range(240.0, 400.0), 0.0, 1.5)
	if not has_search:
		search_time = 0.0
	var search_pause := randf_range(0.3, 0.85) if has_search else randf_range(0.0, 0.25)
	# Slide to final + aim settle: skilled hands settle a bit quicker,
	# weaker bots wobble longer. Small overshoot past the spot, then
	# back, is a very human adjustment.
	var skill := clampf(float(difficulty) / 5.0, 0.0, 1.0)
	var aim_time := randf_range(1.05, 1.75) - skill * randf_range(0.1, 0.35)
	var overshoot := 0.0
	if randf() < 0.4:
		overshoot = (1.0 if randf() < 0.5 else -1.0) * randf_range(6.0, 22.0)
	# Dec 18: "settle" is now the ONLY guide-visible window — the
	# disc is stopped at the final point, dots/arrow show briefly
	# (skilled hands a touch quicker), then the shot. Never during
	# the side-to-side slides or the considering pause.
	var settle := randf_range(0.5, 0.95) - skill * randf_range(0.0, 0.15)
	var plan := {
		"think": think,
		"search_x": search_x,
		"search_time": search_time,
		"search_pause": search_pause,
		"aim_time": aim_time,
		"settle": settle,
		"aim_offset_deg": (1.0 if randf() < 0.5 else -1.0) * randf_range(4.0, 11.0),
		# Small visible correction once settled: the guide starts a
		# degree or two off and lands on the shot before firing.
		"guide_offset_deg": (1.0 if randf() < 0.5 else -1.0) \
			* randf_range(0.8, 2.4) * (1.1 - skill * 0.35),
		"wobble_deg": randf_range(0.5, 1.6) * (1.15 - skill * 0.45),
		"overshoot_x": overshoot,
		"final_x": final_x,
		"start_x": start_x,
	}
	plan["total"] = think + search_time + search_pause + aim_time + float(plan["settle"])
	return plan

static func _smooth(u: float) -> float:
	u = clampf(u, 0.0, 1.0)
	return u * u * (3.0 - 2.0 * u)

## Sample the plan at time t. Returns {"x", "angle_offset_deg",
## "power_frac", "aiming", "guide_visible", "phase", "done"}.
## Striker x moves with eased (accelerate/decelerate) slides.
## Dec 18 (user): "aiming"/"guide_visible" are true ONLY in the
## settled aiming window at the final point — never while the disc
## slides side to side (search slide, considering pause, slide to
## the final spot incl. the overshoot correction). In that brief
## window the guide starts a degree or two off, corrects onto the
## chosen shot with a hand wobble, and the pull builds to full.
static func human_pose(plan: Dictionary, t: float) -> Dictionary:
	var start_x := float(plan["start_x"])
	var final_x := float(plan["final_x"])
	var think := float(plan["think"])
	var total := float(plan["total"])
	if t < think:
		return {"x": start_x, "angle_offset_deg": float(plan["aim_offset_deg"]),
			"power_frac": 0.0, "aiming": false, "guide_visible": false,
			"phase": "think", "done": false}
	var t1 := think + float(plan["search_time"])
	if t < t1:
		# Sliding to a considered spot: no dots, no arrow.
		var u := _smooth((t - think) / maxf(float(plan["search_time"]), 0.001))
		return {"x": lerpf(start_x, float(plan["search_x"]), u),
			"angle_offset_deg": float(plan["aim_offset_deg"]) * (1.0 - u * 0.35)
				+ float(plan["wobble_deg"]) * 0.5 * sin(t * 5.3),
			"power_frac": 0.0, "aiming": false, "guide_visible": false,
			"phase": "search", "done": false}
	var t2 := t1 + float(plan["search_pause"])
	if t < t2:
		# Paused at the considered spot, looking: still no guide —
		# this is not the aiming point yet. Tiny hand sway only.
		return {"x": float(plan["search_x"]) + 1.6 * sin(t * 2.1),
			"angle_offset_deg": float(plan["aim_offset_deg"]) * 0.65
				+ float(plan["wobble_deg"]) * 0.4 * sin(t * 4.7),
			"power_frac": 0.0, "aiming": false, "guide_visible": false,
			"phase": "search_pause", "done": false}
	var t3 := t2 + float(plan["aim_time"])
	if t < t3:
		# Sliding to the final spot (small overshoot, then back):
		# the disc is moving side to side, so no dots/arrow.
		var u := clampf((t - t2) / maxf(float(plan["aim_time"]), 0.001), 0.0, 1.0)
		var x: float
		if u < 0.68:
			x = lerpf(float(plan["search_x"]), final_x + float(plan["overshoot_x"]), _smooth(u / 0.68))
		else:
			x = lerpf(final_x + float(plan["overshoot_x"]), final_x, _smooth((u - 0.68) / 0.32))
		var offset := float(plan["aim_offset_deg"]) * 0.65 * pow(1.0 - u, 1.6) * cos(u * TAU * 1.25) \
			+ float(plan["wobble_deg"]) * 0.35 * sin(t * 7.0) * (1.0 - u)
		return {"x": x, "angle_offset_deg": offset,
			"power_frac": 0.0, "aiming": false, "guide_visible": false,
			"phase": "slide", "done": false}
	if t < total:
		# Settled at the aiming point: dots/arrow show briefly.
		# The guide starts slightly off, corrects in one small
		# swing onto the shot, and the pull builds to full —
		# like a player pulling back and releasing.
		var u2 := clampf((t - t3) / maxf(float(plan["settle"]), 0.001), 0.0, 1.0)
		var guide_off := float(plan.get("guide_offset_deg", 1.5))
		var offset2 := guide_off * pow(1.0 - u2, 1.4) * cos(u2 * PI * 0.9) \
			+ float(plan["wobble_deg"]) * 0.12 * sin(t * 6.0) * (1.0 - u2)
		var pull := clampf(0.3 + 0.7 * _smooth(minf(u2 / 0.75, 1.0)) \
			- 0.06 * sin(PI * u2) * (1.0 - u2), 0.0, 1.0)
		return {"x": final_x, "angle_offset_deg": offset2,
			"power_frac": pull, "aiming": true, "guide_visible": true,
			"phase": "aim", "done": false}
	return {"x": final_x, "angle_offset_deg": 0.0,
		"power_frac": 1.0, "aiming": false, "guide_visible": false,
		"phase": "done", "done": true}

## Penalty when the striker's estimated resting spot (220 px past the
## hit coin, along the shot line) lands near a pocket. 0 when safe.
static func _striker_end_risk(tpos: Vector2, shot_dir: Vector2, pockets: Array, difficulty: int = 2) -> float:
	# Dec 22 simulation: the Master bot pocketed more coins
	# than the player proxy but fouled twice as often (striker
	# following through into a pocket) and lost half its
	# matches. Skilled bots respect the foul far more.
	var end_pos: Vector2 = tpos + shot_dir * 220.0
	for pk in pockets:
		if end_pos.distance_to(pk as Vector2) < 70.0 + float(difficulty) * 9.0:
			return 150.0 + float(difficulty) * 70.0
	return 0.0

## One-cushion bank shot: mirror the target coin across the cushion's
## striker-bounce line, aim at the mirrored coin — the striker bounces
## off the cushion into the real coin. Returns a shot dict or {} when
## no bank exists. Pure geometry, unit-testable via bank_shot_for().
static func _find_bank_shot(pieces: Array, targets: Array, pockets: Array, baseline_y: float, cfg: Dictionary, queen_pending_me: bool, defending: bool) -> Dictionary:
	var best := {}
	var best_score := -1.0e9
	for sx_i in range(9):
		var sx := CarromPhysics.BOARD_CENTER.x - CarromPhysics.BASELINE_HALF_LEN + float(sx_i) * (2.0 * CarromPhysics.BASELINE_HALF_LEN / 8.0)
		var from := Vector2(sx, baseline_y)
		if CarromPhysics.placement_blocked(pieces, from):
			continue # Dec 22: no bank from a blocked spot either
		for target in targets:
			var shot: Dictionary = bank_shot_for(pieces, from, target, pockets)
			if shot.is_empty():
				continue
			var score: float = float(shot["score"])
			if queen_pending_me:
				score += 200.0
			if defending:
				score -= 40.0 # banks are a gamble; less so when protecting a lead
			if score > best_score:
				best_score = score
				best = {"striker_x": sx, "dir": shot["dir"], "power": shot["power"], "complexity": 0.9}
	return best

## The bank geometry for one striker position and one target coin.
## Returns {"dir": Vector2, "power": float, "score": float} or {}.
## The striker bounces off a cushion line (offset by the striker radius,
## where its centre actually turns) into the coin, which then runs to a
## pocket. The bounce point must sit on the wall segment, clear of the
## corner pockets, with both legs of the path clear.
static func bank_shot_for(pieces: Array, from: Vector2, target: Dictionary, pockets: Array) -> Dictionary:
	var tpos: Vector2 = target["pos"]
	var c := CarromPhysics.BOARD_CENTER
	var half := CarromPhysics.SURFACE_HALF
	var r := CarromPhysics.STRIKER_R
	# Cushion lines the striker centre bounces on: [axis, line, is_vertical].
	var walls := [
		{"v": true, "line": c.x - half + r},
		{"v": true, "line": c.x + half - r},
		{"v": false, "line": c.y - half + r},
		{"v": false, "line": c.y + half - r},
	]
	var best := {}
	var best_score := -1.0e9
	for wall in walls:
		var mirrored := Vector2.ZERO
		if bool(wall["v"]):
			mirrored = Vector2(2.0 * float(wall["line"]) - tpos.x, tpos.y)
		else:
			mirrored = Vector2(tpos.x, 2.0 * float(wall["line"]) - tpos.y)
		var to_mirror := mirrored - from
		if to_mirror.length() < 1.0:
			continue
		var dir := to_mirror.normalized()
		# Bounce point: where the ray crosses the wall line.
		var t := -1.0
		if bool(wall["v"]):
			if absf(dir.x) < 0.001:
				continue
			t = (float(wall["line"]) - from.x) / dir.x
		else:
			if absf(dir.y) < 0.001:
				continue
			t = (float(wall["line"]) - from.y) / dir.y
		if t <= 0.0:
			continue
		var bounce: Vector2 = from + dir * t
		# The bounce must sit on the wall segment (not past a corner).
		if bool(wall["v"]):
			if bounce.y < c.y - half + r or bounce.y > c.y + half - r:
				continue
		else:
			if bounce.x < c.x - half + r or bounce.x > c.x + half - r:
				continue
		# Keep the bounce clear of the corner pockets.
		var near_pocket := false
		for pk in pockets:
			if bounce.distance_to(pk as Vector2) < 45.0:
				near_pocket = true
				break
		if near_pocket:
			continue
		if not CarromPhysics.path_clear(pieces, from, bounce, target):
			continue
		if not CarromPhysics.path_clear(pieces, bounce, tpos, target):
			continue
		# The coin leaves along the striker's arrival direction.
		var coin_dir := (tpos - bounce).normalized()
		for pocket in pockets:
			var pk: Vector2 = pocket
			if not CarromPhysics.path_clear(pieces, tpos, pk, target):
				continue
			var to_pocket: Vector2 = pk - tpos
			var d2: float = to_pocket.length()
			if d2 < 1.0:
				continue
			var cut := rad_to_deg(acos(clampf(coin_dir.dot(to_pocket.normalized()), -1.0, 1.0)))
			if cut > 75.0:
				continue
			# Banks score below direct shots (same geometry, -100).
			var d1 := (tpos - from).length()
			var score: float = 900.0 - d1 * 0.5 - d2 * 0.8 - cut * 6.0
			if score > best_score:
				best_score = score
				var power := clampf((0.35 + (d1 + d2) / 1100.0) * 1.15, 0.3, 0.95)
				best = {"dir": dir, "power": power, "score": score}
	return best

static func _apply_error(shot: Dictionary, cfg: Dictionary) -> Dictionary:
	var dir: Vector2 = shot["dir"]
	var power: float = shot["power"]
	# Occasional outright miss (Easy).
	if randf() < float(cfg["miss_chance"]):
		dir = dir.rotated(deg_to_rad(randf_range(6.0, 12.0) * (1.0 if randf() < 0.5 else -1.0)))
	else:
		dir = dir.rotated(deg_to_rad(_gauss(float(cfg["aim_deg"]))))
	power = clampf(power * (1.0 + _gauss(float(cfg["power"]))), 0.15, 1.0)
	shot["dir"] = dir.normalized()
	shot["power"] = power
	return shot

static func _find(pieces: Array, kind: String) -> Dictionary:
	for p in pieces:
		if p["kind"] == kind:
			return p
	return {}
