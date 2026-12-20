class_name ShopData
extends RefCounted

## Boards & strikers (design doc 6.4). Boards are cosmetic only.
## Striker Force is capped at +15%; Aim is the paid progression
## (diamond 190 = longest guide, as its card says).

const BOARDS := [
	{"id": "classic", "name": "Classic Wood", "desc": "Warm honey beech, the original.", "price": 0, "level": 1,
		"surface": Color(0.88, 0.71, 0.47), "surface2": Color(0.82, 0.64, 0.40),
		"frame": Color(0.42, 0.22, 0.11), "line": Color(0.48, 0.22, 0.14), "accent": Color(0.85, 0.16, 0.16)},
	{"id": "mahogany", "name": "Royal Mahogany", "desc": "Dark red-brown wood, gold lines.", "price": 150000, "level": 3,
		"surface": Color(0.55, 0.25, 0.18), "surface2": Color(0.49, 0.21, 0.15),
		"frame": Color(0.32, 0.12, 0.10), "line": Color(0.85, 0.68, 0.25), "accent": Color(0.85, 0.68, 0.25)},
	{"id": "midnight", "name": "Midnight Blue", "desc": "Deep navy board, silver lines.", "price": 300000, "level": 5,
		"surface": Color(0.13, 0.20, 0.38), "surface2": Color(0.10, 0.16, 0.32),
		"frame": Color(0.08, 0.10, 0.22), "line": Color(0.85, 0.87, 0.92), "accent": Color(0.85, 0.87, 0.92)},
	{"id": "emerald", "name": "Emerald Club", "desc": "Dark green felt-style, gold lines.", "price": 600000, "level": 8,
		"surface": Color(0.10, 0.38, 0.24), "surface2": Color(0.08, 0.32, 0.20),
		"frame": Color(0.06, 0.20, 0.13), "line": Color(0.85, 0.68, 0.25), "accent": Color(0.85, 0.68, 0.25)},
	{"id": "neon", "name": "Neon Arena", "desc": "Neon arena glow, cyan lines.", "price": 1000000, "level": 10,
		"surface": Color(0.063, 0.094, 0.169), "surface2": Color(0.043, 0.078, 0.157),
		"frame": Color(0.012, 0.024, 0.063), "line": Color(0.0, 0.898, 1.0), "accent": Color(0.522, 0.173, 1.0)},
	{"id": "palace", "name": "Golden Palace", "desc": "Black + gold luxury.", "price": 1500000, "level": 12,
		"surface": Color(0.10, 0.09, 0.10), "surface2": Color(0.14, 0.12, 0.12),
		"frame": Color(0.05, 0.04, 0.05), "line": Color(0.85, 0.68, 0.25), "accent": Color(0.85, 0.68, 0.25)},
	{"id": "signature", "name": "BMS Signature", "desc": "Black + gold, big gold BMS in the centre.", "price": 2500000, "level": 15,
		"surface": Color(0.08, 0.07, 0.09), "surface2": Color(0.12, 0.10, 0.11),
		"frame": Color(0.04, 0.03, 0.04), "line": Color(0.85, 0.68, 0.25), "accent": Color(0.85, 0.68, 0.25)},
]

const STRIKERS := [
	{"id": "classic", "name": "Classic White", "desc": "Plain white starter disc.", "price": 0, "level": 1, "rarity": "Classic",
		"force": 95, "aim": 90, "time": 25, "spin": 80, "color": Color(0.98, 0.97, 0.94), "ring": Color(0.75, 0.75, 0.78)},
	{"id": "ivory", "name": "Ivory Pearl", "desc": "Shiny pearl. Aim line a little longer.", "price": 80000, "gem_price": 2, "level": 1, "rarity": "Classic",
		"force": 102, "aim": 105, "time": 25, "spin": 103, "color": Color(0.98, 0.96, 0.92), "ring": Color(0.75, 0.75, 0.78)},
	{"id": "crimson", "name": "Crimson King", "desc": "Red fire trail. Hits harder.", "price": 600000, "gem_price": 12, "level": 3, "rarity": "Rare",
		"force": 108, "aim": 110, "time": 25, "spin": 112, "color": Color(0.62, 0.10, 0.14), "ring": Color(0.95, 0.85, 0.55)},
	{"id": "golden", "name": "Golden Striker", "desc": "Gold shine + smoke trail. Long aim line + coin path shown.", "price": 1500000, "gem_price": 30, "level": 5, "rarity": "Rare",
		"force": 105, "aim": 130, "time": 27, "spin": 118, "color": Color(0.85, 0.68, 0.25), "ring": Color(0.98, 0.90, 0.55)},
	{"id": "shadow", "name": "Shadow Black", "desc": "Black lightning speed. Longer aim + coin path.", "price": 3000000, "gem_price": 60, "level": 8, "rarity": "Rare",
		"force": 110, "aim": 140, "time": 25, "spin": 124, "color": Color(0.12, 0.12, 0.14), "ring": Color(0.85, 0.68, 0.25)},
	{"id": "bms_gold", "name": "BMS Gold", "desc": "BMS gold fire. Very long aim + coin path + rebound.", "price": 8000000, "gem_price": 160, "level": 12, "rarity": "Elite",
		"force": 112, "aim": 160, "time": 29, "spin": 142, "color": Color(0.95, 0.78, 0.30), "ring": Color(0.55, 0.42, 0.10)},
	{"id": "diamond", "name": "Diamond Elite", "desc": "Diamond shine, fastest. Longest aim + full coin path.", "price": 20000000, "gem_price": 400, "level": 15, "rarity": "Elite",
		"force": 115, "aim": 190, "time": 30, "spin": 157, "color": Color(0.85, 0.93, 0.98), "ring": Color(0.65, 0.85, 1.0)},
]

## v10.4 GEMS: coin packs bought with gems (instant grant, no
## billing), and gem packs bought with real money (Play Billing —
## the prices are OUR OWN price points, never the reference's).
## Gems are scarce by design (earned 5–10 a day free), so coin packs
## stay small next to match earnings.
const COIN_PACKS := [
	{"id": "coins_1000", "gems": 5, "coins": 250000, "label": "250,000 coins", "art": "coin_pack_1000"},
	{"id": "coins_2500", "gems": 10, "coins": 550000, "label": "550,000 coins", "art": "coin_pack_2500"},
	{"id": "coins_6000", "gems": 20, "coins": 1200000, "label": "1,200,000 coins", "art": "coin_pack_6000"},
	{"id": "coins_3000000", "gems": 45, "coins": 3000000, "label": "3,000,000 coins", "art": "coin_pack_6000"},
	{"id": "coins_7000000", "gems": 100, "coins": 7000000, "label": "7,000,000 coins", "art": "coin_pack_6000"},
	{"id": "coins_15000000", "gems": 200, "coins": 15000000, "label": "15,000,000 coins", "art": "coin_pack_6000"},
]

const GEM_PACKS := [
	{"id": "gems_50", "gems": 50, "price": "$0.99", "label": "50 gems", "art": "gem_pack_50"},
	{"id": "gems_150", "gems": 150, "price": "$2.99", "label": "150 gems", "art": "gem_pack_150"},
	{"id": "gems_400", "gems": 400, "price": "$4.99", "label": "400 gems", "art": "gem_pack_400"},
	{"id": "gems_900", "gems": 900, "price": "$9.99", "label": "900 gems", "art": "gem_pack_400"},
	{"id": "gems_2000", "gems": 2000, "price": "$19.99", "label": "2,000 gems", "art": "gem_pack_400"},
	{"id": "gems_5000", "gems": 5000, "price": "$49.99", "label": "5,000 gems", "art": "gem_pack_400"},
]

## Dec 18 (user shop video: every item added free on tap): the
## Dec 12 shop granted money packs for nothing, so free gems paid
## for everything else. ONE purchase rule set lives here and every
## shop surface calls it: coin packs/chests deduct gems first and
## refuse when short; money items grant ONLY through real Play
## Billing (not wired — the app is not on Play yet, no products
## exist), so until billing lands they refuse plainly and grant
## nothing, exactly like the BMS Pass Upgrade button. Unknown
## amounts refuse too — no tap ever grants an unlisted item.
const CHESTS := [
	{"id": "chest_pro", "name": "PRO CHEST", "gems": 100, "coins": 500000},
	{"id": "chest_master", "name": "MASTER CHEST", "gems": 200, "coins": 1000000},
	{"id": "chest_supreme", "name": "SUPREME CHEST", "gems": 520, "coins": 2600000},
]
const STARTER_PACK := {"gems": 50, "coins": 250000, "price": "$0.99",
	"label": "Starter Pack (50 gems + 250,000 coins)"}
const FREE_COINS := 500 # ROYAL REWARDS card: once a day, not a farm
const ADFREE_COINS := 100000 # Economy Rev 7: 1 hour, once per 2 days
const ADFREE_SECONDS := 3600
const ADFREE_COOLDOWN := 2 * 24 * 3600

static func coin_pack_for_coins(coins_amt: int) -> Dictionary:
	for p in COIN_PACKS:
		if int(p["coins"]) == coins_amt:
			return p
	return {}

static func gem_pack_for_gems(gems_amt: int) -> Dictionary:
	for p in GEM_PACKS:
		if int(p["gems"]) == gems_amt:
			return p
	return {}

static func chest_for_gems(gem_cost: int) -> Dictionary:
	for c in CHESTS:
		if int(c["gems"]) == gem_cost:
			return c
	return {}

## Coin pack: gems deducted first, refused when short/unknown.
static func buy_coin_pack(sv, coins_amt: int) -> Dictionary:
	var pack := coin_pack_for_coins(coins_amt)
	if pack.is_empty():
		return {"ok": false, "msg": "That pack is not on sale."}
	if not sv.spend_gems(int(pack["gems"])):
		return {"ok": false, "msg": "Not enough gems yet! You have %d." % int(sv.gems)}
	sv.add_coins(int(pack["coins"]))
	sv.save_now()
	return {"ok": true, "msg": "Added to your balance!"}

## Money item (gem packs, Starter Pack): real Play Billing only.
## Billing is not wired yet, so this grants NOTHING and says so —
## never a free grant, never a fake purchase.
static func buy_money_item(_sv, label: String, _price: String) -> Dictionary:
	return {"ok": false, "msg": "%s opens soon — nothing charged." % label}

## Premium chest: gems deducted first, refused when short/unknown.
static func buy_chest(sv, gem_cost: int) -> Dictionary:
	var chest := chest_for_gems(gem_cost)
	if chest.is_empty():
		return {"ok": false, "msg": "That chest is not on sale."}
	if not sv.spend_gems(int(chest["gems"])):
		return {"ok": false, "msg": "Not enough gems yet! You have %d." % int(sv.gems)}
	sv.add_coins(int(chest["coins"]))
	sv.save_now()
	return {"ok": true, "msg": "Chest opened — coins added!"}

## Dec 21 (user): Royal Rewards are ad-gated (the shop plays a
## real rewarded test ad first; these grant ONLY on its earn).
## Each once per calendar day. Pucks/trail: x5 one-match uses of
## a premium item the player does not own — never permanent.
const ROYAL_TRIAL_USES := 5
const ROYAL_PUCK_CANDIDATES := ["puckset03", "puckset06", "puckset09", "puckset15", "puckset20"]
const ROYAL_TRAIL_CANDIDATES := ["gold", "ember", "frost", "leaf", "violet"]

static func royal_available(sv, kind: String) -> bool:
	var claimed := ""
	match kind:
		"coins": claimed = String(sv.shop_free_claim)
		"pucks": claimed = String(sv.shop_pucks_claim)
		"trail": claimed = String(sv.shop_trail_claim)
	return claimed != String(sv.today_str())

static func claim_royal_pucks(sv) -> Dictionary:
	if not royal_available(sv, "pucks"):
		return {"ok": false, "msg": "Already claimed today — come back tomorrow!"}
	var pick := ""
	for id in ROYAL_PUCK_CANDIDATES:
		if not sv.owned_pucks.has(id):
			pick = id
			break
	sv.shop_pucks_claim = String(sv.today_str())
	if pick == "":
		sv.add_coins(5000)
		sv.save_now()
		return {"ok": true, "msg": "You own every set — +5,000 coins instead!"}
	if sv.trial_puck_left <= 0:
		sv.trial_puck_before = String(sv.equipped_puck)
	sv.trial_puck_id = pick
	sv.trial_puck_left = ROYAL_TRIAL_USES
	sv.equipped_puck = pick
	sv.save_now()
	return {"ok": true, "msg": "Premium pucks equipped for 5 matches!"}

static func claim_royal_trail(sv) -> Dictionary:
	if not royal_available(sv, "trail"):
		return {"ok": false, "msg": "Already claimed today — come back tomorrow!"}
	var pick := ""
	for id in ROYAL_TRAIL_CANDIDATES:
		if not sv.owned_trails.has(id):
			pick = id
			break
	sv.shop_trail_claim = String(sv.today_str())
	if pick == "":
		sv.add_coins(5000)
		sv.save_now()
		return {"ok": true, "msg": "You own every trail — +5,000 coins instead!"}
	if sv.trial_trail_left <= 0:
		sv.trial_trail_before = String(sv.equipped_trail)
	sv.trial_trail_id = pick
	sv.trial_trail_left = ROYAL_TRIAL_USES
	sv.equipped_trail = pick
	sv.save_now()
	return {"ok": true, "msg": "Premium trail equipped for 5 matches!"}

## ROYAL REWARDS free coins: once per calendar day (ad-gated).
static func claim_free_coins(sv) -> Dictionary:
	if String(sv.shop_free_claim) == String(sv.today_str()):
		return {"ok": false, "msg": "Already claimed today — come back tomorrow!"}
	sv.shop_free_claim = String(sv.today_str())
	sv.add_coins(FREE_COINS)
	sv.save_now()
	return {"ok": true, "msg": "+500 coins added!"}

## NO ADS 1 hour for coins (Rev 7: once per 2 days). Grants a real
## ad-free window Save/Ads honour; refused while active, inside
## the cooldown, or when short — coins are never taken for nothing.
static func buy_adfree(sv, now: int = 0) -> Dictionary:
	if now <= 0:
		now = int(Time.get_unix_time_from_system())
	if int(sv.ad_free_until) > now:
		return {"ok": false, "msg": "Ad-free is already on!"}
	if int(sv.ad_free_last_buy) > 0 and now - int(sv.ad_free_last_buy) < ADFREE_COOLDOWN:
		return {"ok": false, "msg": "Ad-free can be bought once every 2 days."}
	if not sv.spend_coins(ADFREE_COINS):
		return {"ok": false, "msg": "Not enough coins yet!"}
	sv.ad_free_until = now + ADFREE_SECONDS
	sv.ad_free_last_buy = now
	sv.save_now()
	return {"ok": true, "msg": "Ad-free for 1 hour!"}

static func coin_pack_by_id(id: String) -> Dictionary:
	for p in COIN_PACKS:
		if p["id"] == id:
			return p
	return COIN_PACKS[0]

static func gem_pack_by_id(id: String) -> Dictionary:
	for p in GEM_PACKS:
		if p["id"] == id:
			return p
	return GEM_PACKS[0]

static func board_by_id(id: String) -> Dictionary:
	for b in BOARDS:
		if b["id"] == id:
			return b
	# Dec 17 fix5: the 20 royal boards (board01..20) resolve too —
	# profile showed CLASSIC WOOD + empty slot for board01 because
	# only the old list was searched, disagreeing with Boards USING.
	if id.begins_with("board") and id.length() == 7:
		var i := int(id.right(2)) - 1
		if i >= 0 and i < 20:
			var d := board20(i)
			# BoardView still reads the drawn-board colours.
			for k in ["surface", "surface2", "frame", "line", "accent"]:
				d[k] = BOARDS[0][k]
			return d
	return BOARDS[0]

static func striker_by_id(id: String) -> Dictionary:
	for s in STRIKERS:
		if s["id"] == id:
			return s
	if id.begins_with("striker") and id.length() == 9:
		var i := int(id.right(2)) - 1
		if i >= 0 and i < 20:
			return striker20(i)
	return STRIKERS[0]

## Aim guideline length factor from the Aim stat (100 = 1.0x, 115 = 1.15x).
static func aim_length_factor(striker_id: String) -> float:
	return float(striker_by_id(striker_id)["aim"]) / 100.0

static func max_speed(striker_id: String) -> float:
	return CarromPhysics.MAX_SPEED * float(striker_by_id(striker_id)["force"]) / 100.0

## Dec 18 (user): the turn timer is 25 s (was 20) — every striker's
## Time stat rose by the same 5 s, so a paid disc's bonus over the
## standard turn is exactly what it was, on the new 25 s base.
static func shot_time(striker_id: String) -> float:
	return float(striker_by_id(striker_id)["time"])

## Dec 21 (user): SPIN is a real gameplay stat, not a modal-only
## number. 100 = neutral; the white starter is 80 (soft rebounds),
## bought discs climb to 157 (lively cushion rebound + stronger
## sideways throw off coins). Physics reads this factor; the shot
## message carries it so both phones replay the same stroke.
static func spin_factor(striker_id: String) -> float:
	return float(striker_by_id(striker_id).get("spin", 100)) / 100.0

## Dec 14 night: the 20 royal strikers / 20 clean boards / 20 puck
## sets / 6 powers approved Dec 14. Art: art/strikers20c,
## art/boards20c (boards_clean2 ONLY), art/pucks20c (circular
## cluster previews), art/royal/powers. Stats grow gently with
## price; FORCE/AIM/TIME/SPIN shown in the striker modal.
const STRIKER_NAMES := ["Classic White", "Golden Sun", "Crimson Flame", "Ruby Gold",
	"Midnight Moon", "Royal Crown", "Diamond Frost", "Ruby Crystal",
	"Emerald Crystal", "Sapphire Crystal", "Amethyst Crystal", "Rose Gold",
	"Silver Moon", "Golden Dragon", "Peacock Royal", "Compass Star",
	"Lion King", "Lotus Royal", "Amber Bee", "Royal Fleur"]
const BOARD_NAMES := ["Ocean Wave", "Emerald Club", "Royal Purple", "Teal Palace",
	"Golden Sand", "Mint Garden", "Lavender Court", "Sky Palace",
	"Olive Royal", "Neon Violet", "Classic Teak", "Jade Garden",
	"Mahogany Royal", "Galaxy Night", "Copper Palace", "Turquoise Royal",
	"Aurora Mist", "Sunset Royal", "Amber Palace", "Slate Neon"]
const PUCK_NAMES := ["Classic Royal", "Emerald Ring", "Ocean Wave", "Jade Ring",
	"Lavender Royal", "Gold Ring", "Crimson Royal", "Sapphire Ring",
	"Rose Royal", "Midnight Gold", "Pearl Royal", "Ruby Ring",
	"Forest Royal", "Amber Ring", "Violet Royal", "Silver Ring",
	"Coral Royal", "Onyx Gold", "Mint Royal", "Imperial Gold"]
## Dec 17 fix 2/6: powers DO what the card says. Equip ONE power
## (Powers page USE/USING), tap its button in the match to use it.
## Dec 17 07:51 (user, supersedes permanent ownership): a power is
## CONSUMABLE — every purchase pays the price once for exactly ONE
## charge, usable in ONE match; using it spends the charge, and to
## use it again the player buys it again. Buying more stacks
## charges (xN); an equipped-but-unused charge stays. Prices kept
## 50k..300k against Economy Rev7.
const POWERS := [
	{"id": "freeze", "name": "Freeze", "price": 50000, "desc": "Rival striker 30% slower next turn. One use, one match."},
	{"id": "force", "name": "Force", "price": 100000, "desc": "Your striker hits 20% harder for one shot. One use, one match."},
	{"id": "precision", "name": "Precision", "price": 150000, "desc": "Long aim line + coin path for one shot. One use, one match."},
	{"id": "time", "name": "Time", "price": 200000, "desc": "+10 seconds on your shot clock. One use, one match."},
	{"id": "shield", "name": "Shield", "price": 250000, "desc": "Miss queen cover? One extra shot. One use, one match."},
	{"id": "magnet", "name": "Magnet", "price": 300000, "desc": "Coins near a pocket lean in, one shot. One use, one match."},
]
const POWER_IDS := ["freeze", "force", "precision", "time", "shield", "magnet"]
const FREEZE_FACTOR := 0.70 # rival striker speed on their next turn
const FORCE_FACTOR := 1.20 # own striker speed for the armed shot
const TIME_BONUS := 10.0 # seconds added to the shot clock
const MAGNET_RADIUS := 85.0 # px from a pocket centre
const MAGNET_ACCEL := 900.0 # px/s^2 toward the pocket (must beat board friction 300), own coins only, capped speed in match

static func power_by_id(id: String) -> Dictionary:
	for p in POWERS:
		if String(p["id"]) == id:
			return p
	return {}

static func normalize_owned_powers(raw) -> Array:
	var out: Array = []
	if raw is Array:
		for id in raw:
			var s := String(id)
			if s in POWER_IDS and not out.has(s):
				out.append(s)
	return out

static func normalize_equipped_power(id: String, owned) -> String:
	if owned is Dictionary:
		return id if int(owned.get(id, 0)) > 0 else ""
	return id if owned.has(id) else ""

## Consumable charges {id: count}. Legacy saves (permanent
## owned_powers list, no charges key) migrate each owned power to
## exactly ONE charge — what they paid for, usable once.
static func normalize_power_charges(raw, legacy_owned) -> Dictionary:
	var out: Dictionary = {}
	if raw is Dictionary: # present (even empty) = truth; null = legacy save
		for id in POWER_IDS:
			var n := int(raw.get(id, 0))
			if n > 0:
				out[id] = n
		return out
	for id in normalize_owned_powers(legacy_owned):
		out[id] = 1
	return out

static func charged_power_ids(charges: Dictionary) -> Array:
	var out: Array = []
	for id in POWER_IDS:
		if int(charges.get(id, 0)) > 0:
			out.append(id)
	return out

static func striker20(i: int) -> Dictionary:
	var prices := [0, 80000, 250000, 500000, 800000, 1200000, 1800000, 2500000,
		3500000, 4500000, 5500000, 7000000, 8500000, 10000000, 12000000,
		14000000, 16000000, 18000000, 19000000, 20000000]
	# Dec 21 (user): the starter is a normal WHITE disc, plain and
	# weaker in every stat; Golden Sun (striker02, its gold art
	# swapped into slot 2) and every stronger disc are bought with
	# coins earned playing. Existing saves keep striker01 owned +
	# equipped — it simply becomes the white starter.
	if i == 0:
		return {"id": "striker01", "name": STRIKER_NAMES[0],
			"price": 0, "art": "res://art/strikers20c/striker01.png",
			"force": 95, "aim": 90, "time": 25, "spin": 80}
	return {"id": "striker%02d" % (i + 1), "name": STRIKER_NAMES[i],
		"price": prices[i], "art": "res://art/strikers20c/striker%02d.png" % (i + 1),
		"force": 100 + i, "aim": 100 + i * 4, "time": 25 + i / 4, "spin": 100 + i * 3}

static func board20(i: int) -> Dictionary:
	var prices := [0, 100000, 200000, 300000, 400000, 500000, 650000, 800000,
		950000, 1100000, 1250000, 1400000, 1550000, 1700000, 1850000,
		2000000, 2150000, 2300000, 2400000, 2500000]
	return {"id": "board%02d" % (i + 1), "name": BOARD_NAMES[i],
		"price": prices[i], "art": "res://art/boards20c/board%02d.jpg" % (i + 1)}

static func puck20(i: int) -> Dictionary:
	return {"id": "puckset%02d" % (i + 1), "name": PUCK_NAMES[i],
		"price": 0 if i == 0 else 50000 * i,
		"art": "res://art/pucks20c/set%02d.png" % (i + 1)}
