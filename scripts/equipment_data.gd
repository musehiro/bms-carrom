class_name EquipmentData
extends RefCounted

## Equipment catalog (v10). Our own names, tiers and art — nothing
## from the reference video: no borrowed striker names, no borrowed
## tier names. Tiers are Classic / Rare / Elite.
##
## Honest effects, two kinds only:
##  * Strikers (from ShopData): REAL small effects — Force raises max
##    shot power, Aim lengthens the aim guide, Time adds seconds to
##    the turn timer in solo/tour matches (online turns stay fixed
##    at 20 s for fairness — see MatchScreen._shot_time). The bars
##    on the Equipment screen show exactly those numbers.
##  * Pucks / Trails / Pockets: COSMETIC ONLY, labelled so on every
##    card. Pucks change only the SHINE (gloss) on the pieces — the
##    pieces stay white / black / red, per Buddhika's 2026-11-27
##    one-colour rule, which BoardView.piece_palette pins in tests.
##    Trails draw a fading trail behind a moving striker. Pockets
##    change the pocket rim colour. None of them touches gameplay.
## Unlock: coins only, through Save.spend_coins. No real money,
## no second currency, no chest gating (chests pay coins — see
## Chests — so a chest win can fund an unlock, but no item is
## locked behind a chest).

const RARITY_CLASSIC := "Classic"
const RARITY_RARE := "Rare"
const RARITY_ELITE := "Elite"

## Rarity badge colours (our own): Classic = warm bronze, Rare =
## bright blue, Elite = violet.
static func rarity_color(rarity: String) -> Color:
	match rarity:
		RARITY_RARE:
			return Color(0.25, 0.55, 0.95)
		RARITY_ELITE:
			return Color(0.62, 0.30, 0.85)
		_:
			return Color(0.72, 0.55, 0.32)

## Rarity of a ShopData striker id. Classic = the starter set,
## Rare = the mid shop, Elite = the top shop.
static func striker_rarity(striker_id: String) -> String:
	match striker_id:
		"bms_gold", "diamond":
			return RARITY_ELITE
		"crimson", "golden", "shadow":
			return RARITY_RARE
		_:
			return RARITY_CLASSIC

## Puck finishes. gloss_mult scales the gloss patch alpha, spec_mult
## scales the specular dot alpha, gloss_rad_mult scales the gloss
## patch radius. Base piece colours NEVER change (see the header).
const PUCKS := [
	{"id": "classic", "name": "Classic Gloss", "desc": "The standard shine on white and black pieces.", "price": 0, "rarity": "Classic",
		"gloss_mult": 1.0, "spec_mult": 1.0, "gloss_rad_mult": 1.0},
	{"id": "pearl", "name": "Pearl Shine", "desc": "A brighter, wider shine. Same white and black pieces.", "price": 600, "rarity": "Rare",
		"gloss_mult": 1.6, "spec_mult": 1.4, "gloss_rad_mult": 1.3},
	{"id": "matte", "name": "Matte Club", "desc": "Almost no shine — flat, quiet pieces. Same colours.", "price": 1200, "rarity": "Rare",
		"gloss_mult": 0.0, "spec_mult": 0.35, "gloss_rad_mult": 1.0},
	{"id": "mirror", "name": "Mirror Polish", "desc": "Maximum shine and sparkle. Same white and black pieces.", "price": 3000, "rarity": "Elite",
		"gloss_mult": 2.0, "spec_mult": 1.8, "gloss_rad_mult": 1.4},
	{"id": "vintage", "name": "Vintage Soft", "desc": "A soft, muted shine, like an old club set.", "price": 6000, "rarity": "Elite",
		"gloss_mult": 0.5, "spec_mult": 0.6, "gloss_rad_mult": 0.9},
]

## Striker trails. "none" is the default (no trail drawn).
const TRAILS := [
	{"id": "none", "name": "No Trail", "desc": "No trail behind the striker.", "price": 0, "rarity": "Classic",
		"color": Color(0, 0, 0, 0)},
	{"id": "gold", "name": "Gold Dust", "desc": "A fading gold trail behind your moving striker.", "price": 500, "rarity": "Classic",
		"color": Color(0.95, 0.78, 0.28)},
	{"id": "ember", "name": "Ember Trail", "desc": "A fading ember-orange trail behind your moving striker.", "price": 1200, "rarity": "Rare",
		"color": Color(1.0, 0.45, 0.10)},
	{"id": "frost", "name": "Frost Trail", "desc": "A fading ice-blue trail behind your moving striker.", "price": 2500, "rarity": "Rare",
		"color": Color(0.55, 0.85, 1.0)},
	{"id": "leaf", "name": "Leaf Trail", "desc": "A fading leaf-green trail behind your moving striker.", "price": 5000, "rarity": "Elite",
		"color": Color(0.30, 0.80, 0.40)},
	{"id": "violet", "name": "Violet Haze", "desc": "A fading violet trail behind your moving striker.", "price": 9000, "rarity": "Elite",
		"color": Color(0.65, 0.40, 0.95)},
]

## Pocket rims. "classic" is the red rim the board has always had.
const POCKETS := [
	{"id": "classic", "name": "Classic Red Rim", "desc": "The standard red rim around each pocket.", "price": 0, "rarity": "Classic",
		"rim": Color(0.85, 0.16, 0.14)},
	{"id": "gold", "name": "Gold Rim", "desc": "A gold rim around each pocket.", "price": 800, "rarity": "Rare",
		"rim": Color(0.85, 0.68, 0.25)},
	{"id": "emerald", "name": "Emerald Rim", "desc": "A green rim around each pocket.", "price": 2000, "rarity": "Rare",
		"rim": Color(0.15, 0.65, 0.35)},
	{"id": "sapphire", "name": "Sapphire Rim", "desc": "A blue rim around each pocket.", "price": 4500, "rarity": "Elite",
		"rim": Color(0.25, 0.45, 0.95)},
	{"id": "violet", "name": "Violet Rim", "desc": "A violet rim around each pocket.", "price": 8000, "rarity": "Elite",
		"rim": Color(0.60, 0.30, 0.90)},
]

static func puck_by_id(id: String) -> Dictionary:
	for p in PUCKS:
		if p["id"] == id:
			return p
	return PUCKS[0]

static func trail_by_id(id: String) -> Dictionary:
	for t in TRAILS:
		if t["id"] == id:
			return t
	return TRAILS[0]

static func pocket_by_id(id: String) -> Dictionary:
	for p in POCKETS:
		if p["id"] == id:
			return p
	return POCKETS[0]

## Items of one tab, in shop order. Category is "strikers" |
## "pucks" | "trails" | "pockets". Strikers come from ShopData so
## the shop and the Equipment screen can never drift apart.
static func items_for(tab: String) -> Array:
	match tab:
		"pucks":
			return PUCKS
		"trails":
			return TRAILS
		"pockets":
			return POCKETS
		_:
			return ShopData.STRIKERS

## Total items across all four tabs (collection progress denominator).
static func total_items() -> int:
	return ShopData.STRIKERS.size() + PUCKS.size() + TRAILS.size() + POCKETS.size()

## How many of the catalogue the player owns (collection progress
## numerator). Pure — takes the four owned arrays so the runner
## can check it without the Save autoload.
static func owned_count(owned_strikers: Array, owned_pucks: Array, owned_trails: Array, owned_pockets: Array) -> int:
	var n := 0
	for s in ShopData.STRIKERS:
		if owned_strikers.has(s["id"]):
			n += 1
	for p in PUCKS:
		if owned_pucks.has(p["id"]):
			n += 1
	for t in TRAILS:
		if owned_trails.has(t["id"]):
			n += 1
	for p in POCKETS:
		if owned_pockets.has(p["id"]):
			n += 1
	return n

## Honest one-line summary of the equipped set, for the Profile
## screen. Takes the four equipped ids so it stays pure.
static func equipped_summary(equipped_striker: String, equipped_puck: String, equipped_trail: String, equipped_pocket: String) -> String:
	return "Striker: %s  ·  Pucks: %s  ·  Trail: %s  ·  Pockets: %s" % [
		ShopData.striker_by_id(equipped_striker).get("name", "Striker"),
		puck_by_id(equipped_puck).get("name", "Pucks"),
		trail_by_id(equipped_trail).get("name", "Trail"),
		pocket_by_id(equipped_pocket).get("name", "Pockets")]
