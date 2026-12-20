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
##    at 25 s for fairness — see MatchScreen._shot_time). The bars
##    on the Equipment screen show exactly those numbers.
##  * Pucks: COSMETIC ONLY, labelled so on every card. A puck SET
##    colours both pieces (light face + dark face, art/puck_*.png)
##    — each piece stays one solid colour, and the queen stays red
##    whatever the set (BoardView.piece_palette pins the Classic
##    set's colours in tests). Trails draw a fading trail behind a
##    moving striker. Pockets change the pocket rim colour. None of
##    them touches gameplay.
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
## Puck SETS (boss, 2026-12-06 08:33 — discs get the same
## what-you-see-is-what-you-buy treatment as boards/strikers).
## Each set colours BOTH pieces: "white" is the set's light face,
## "black" is the set's dark face. Each piece stays ONE solid
## colour (the 2026-11-27 one-colour rule still holds per piece —
## no two-tone pieces); the queen stays red whatever the set.
## The shop's PUCKS tab sells these sets; the art (art/puck_*.png)
## shows the pair, and BoardView draws the same colours in-game.
## gloss_mult stays 1.0: shine is the same on every set.
const PUCKS := [
	{"id": "classic", "name": "Classic Set", "desc": "The standard white and black pieces.", "price": 0, "level": 1, "rarity": "Classic",
		"white": Color(0.98, 0.96, 0.91), "black": Color(0.09, 0.09, 0.10),
		"light_name": "WHITE", "dark_name": "BLACK",
		"gloss_mult": 1.0, "spec_mult": 1.0, "gloss_rad_mult": 1.0},
	{"id": "ember", "name": "Ember Set", "desc": "Burning red pieces, dark as coal.", "price": 150000, "level": 1, "rarity": "Rare",
		"white": Color(0.92, 0.16, 0.16), "black": Color(0.07, 0.06, 0.06),
		"light_name": "RED", "dark_name": "BLACK",
		"gloss_mult": 1.0, "spec_mult": 1.0, "gloss_rad_mult": 1.0},
	{"id": "ocean", "name": "Ocean Set", "desc": "Deep blue pieces, dark as the sea.", "price": 250000, "level": 1, "rarity": "Rare",
		"white": Color(0.20, 0.50, 1.0), "black": Color(0.06, 0.06, 0.08),
		"light_name": "BLUE", "dark_name": "BLACK",
		"gloss_mult": 1.0, "spec_mult": 1.0, "gloss_rad_mult": 1.0},
	{"id": "neon", "name": "Violet Set", "desc": "Glowing violet pieces, dark as night.", "price": 500000, "level": 1, "rarity": "Elite",
		"white": Color(0.55, 0.25, 0.95), "black": Color(0.05, 0.05, 0.06),
		"light_name": "VIOLET", "dark_name": "BLACK",
		"gloss_mult": 1.0, "spec_mult": 1.0, "gloss_rad_mult": 1.0},
	{"id": "royal_gold", "name": "Royal Gold Set", "desc": "Bright gold pieces, dark as night.", "price": 900000, "level": 1, "rarity": "Elite",
		"white": Color(1.0, 0.80, 0.30), "black": Color(0.05, 0.05, 0.06),
		"light_name": "GOLD", "dark_name": "BLACK",
		"gloss_mult": 1.0, "spec_mult": 1.0, "gloss_rad_mult": 1.0},
	{"id": "rose", "name": "Rose Set", "desc": "Soft pink pieces, dark as night.", "price": 1200000, "level": 1, "rarity": "Elite",
		"white": Color(1.0, 0.70, 0.80), "black": Color(0.05, 0.05, 0.06),
		"light_name": "PINK", "dark_name": "BLACK",
		"gloss_mult": 1.0, "spec_mult": 1.0, "gloss_rad_mult": 1.0},
]

## Striker trails. "none" is the default (no trail drawn).
const TRAILS := [
	{"id": "none", "name": "No Trail", "desc": "No trail behind the striker.", "price": 0, "rarity": "Classic",
		"color": Color(0, 0, 0, 0)},
	{"id": "gold", "name": "Gold Dust", "desc": "A fading gold trail behind your moving striker.", "price": 50000, "rarity": "Classic",
		"color": Color(0.95, 0.78, 0.28)},
	{"id": "ember", "name": "Ember Trail", "desc": "A fading ember-orange trail behind your moving striker.", "price": 120000, "rarity": "Rare",
		"color": Color(1.0, 0.45, 0.10)},
	{"id": "frost", "name": "Frost Trail", "desc": "A fading ice-blue trail behind your moving striker.", "price": 250000, "rarity": "Rare",
		"color": Color(0.55, 0.85, 1.0)},
	{"id": "leaf", "name": "Leaf Trail", "desc": "A fading leaf-green trail behind your moving striker.", "price": 500000, "rarity": "Elite",
		"color": Color(0.30, 0.80, 0.40)},
	{"id": "violet", "name": "Violet Haze", "desc": "A fading violet trail behind your moving striker.", "price": 900000, "rarity": "Elite",
		"color": Color(0.65, 0.40, 0.95)},
]

## Pocket rims. "classic" is the red rim the board has always had.
const POCKETS := [
	{"id": "classic", "name": "Classic Red Rim", "desc": "The standard red rim around each pocket.", "price": 0, "rarity": "Classic",
		"rim": Color(0.85, 0.16, 0.14)},
	{"id": "gold", "name": "Gold Rim", "desc": "A gold rim around each pocket.", "price": 80000, "rarity": "Rare",
		"rim": Color(0.85, 0.68, 0.25)},
	{"id": "emerald", "name": "Emerald Rim", "desc": "A green rim around each pocket.", "price": 200000, "rarity": "Rare",
		"rim": Color(0.15, 0.65, 0.35)},
	{"id": "sapphire", "name": "Sapphire Rim", "desc": "A blue rim around each pocket.", "price": 450000, "rarity": "Elite",
		"rim": Color(0.25, 0.45, 0.95)},
	{"id": "violet", "name": "Violet Rim", "desc": "A violet rim around each pocket.", "price": 800000, "rarity": "Elite",
		"rim": Color(0.60, 0.30, 0.90)},
]

## Dec 16 night (user): the 20 bought puck sets (puckset01..20,
## ShopData.PUCK_NAMES) colour the in-match pieces too — before
## this they fell back to Classic white/black, so a bought set was
## invisible in play. Each pair: light face = bright tint of the
## set's colour, dark face = near-black tint of the same hue, so
## the two sides are unmistakable at a glance (luminance gap wide)
## and neither reads as the red queen. Names match the shop cards.
const PUCK20 := [
	{"name": "Classic Royal", "white": Color(0.97, 0.94, 0.88), "black": Color(0.06, 0.05, 0.05), "light_name": "WHITE", "dark_name": "BLACK"},
	{"name": "Emerald Ring", "white": Color(0.45, 0.95, 0.62), "black": Color(0.03, 0.14, 0.07), "light_name": "GREEN", "dark_name": "DARK GREEN"},
	{"name": "Ocean Wave", "white": Color(0.45, 0.78, 1.00), "black": Color(0.03, 0.08, 0.20), "light_name": "BLUE", "dark_name": "DARK BLUE"},
	{"name": "Jade Ring", "white": Color(0.55, 0.95, 0.80), "black": Color(0.03, 0.16, 0.12), "light_name": "JADE", "dark_name": "DARK JADE"},
	{"name": "Lavender Royal", "white": Color(0.82, 0.70, 1.00), "black": Color(0.12, 0.06, 0.22), "light_name": "LAVENDER", "dark_name": "DARK VIOLET"},
	{"name": "Gold Ring", "white": Color(1.00, 0.84, 0.38), "black": Color(0.16, 0.11, 0.02), "light_name": "GOLD", "dark_name": "DARK GOLD"},
	{"name": "Crimson Royal", "white": Color(1.00, 0.62, 0.66), "black": Color(0.20, 0.03, 0.05), "light_name": "LIGHT RED", "dark_name": "DARK RED"},
	{"name": "Sapphire Ring", "white": Color(0.55, 0.68, 1.00), "black": Color(0.04, 0.06, 0.24), "light_name": "LIGHT BLUE", "dark_name": "DARK BLUE"},
	{"name": "Rose Royal", "white": Color(1.00, 0.76, 0.86), "black": Color(0.20, 0.06, 0.12), "light_name": "PINK", "dark_name": "DARK PINK"},
	{"name": "Midnight Gold", "white": Color(0.98, 0.88, 0.58), "black": Color(0.05, 0.05, 0.14), "light_name": "CREAM", "dark_name": "DARK NAVY"},
	{"name": "Pearl Royal", "white": Color(0.96, 0.96, 0.98), "black": Color(0.10, 0.10, 0.16), "light_name": "PEARL WHITE", "dark_name": "CHARCOAL"},
	{"name": "Ruby Ring", "white": Color(1.00, 0.55, 0.60), "black": Color(0.22, 0.02, 0.08), "light_name": "RUBY", "dark_name": "DARK RUBY"},
	{"name": "Forest Royal", "white": Color(0.62, 0.92, 0.50), "black": Color(0.04, 0.16, 0.04), "light_name": "LIGHT GREEN", "dark_name": "DARK GREEN"},
	{"name": "Amber Ring", "white": Color(1.00, 0.72, 0.34), "black": Color(0.18, 0.09, 0.02), "light_name": "AMBER", "dark_name": "DARK BROWN"},
	{"name": "Violet Royal", "white": Color(0.76, 0.58, 1.00), "black": Color(0.13, 0.04, 0.24), "light_name": "VIOLET", "dark_name": "DARK VIOLET"},
	{"name": "Silver Ring", "white": Color(0.88, 0.90, 0.94), "black": Color(0.12, 0.13, 0.16), "light_name": "SILVER", "dark_name": "DARK GREY"},
	{"name": "Coral Royal", "white": Color(1.00, 0.70, 0.55), "black": Color(0.20, 0.07, 0.04), "light_name": "CORAL", "dark_name": "DARK CORAL"},
	{"name": "Onyx Gold", "white": Color(0.94, 0.80, 0.45), "black": Color(0.04, 0.04, 0.04), "light_name": "GOLD", "dark_name": "BLACK"},
	{"name": "Mint Royal", "white": Color(0.65, 1.00, 0.85), "black": Color(0.03, 0.15, 0.10), "light_name": "MINT", "dark_name": "DARK MINT"},
	{"name": "Imperial Gold", "white": Color(1.00, 0.88, 0.42), "black": Color(0.14, 0.08, 0.01), "light_name": "GOLD", "dark_name": "DARK GOLD"},
]

## Dec 17 fix 1/6: puckset01..20 are the ONLY puck ids the shop
## sells, so they are the ids Save must keep. The old 6-set ids
## (PUCKS above) migrate to the nearest bought set by colour, so a
## player who bought e.g. Ocean/Rose keeps a blue/pink set owned
## and equipped instead of losing it on restart.
const PUCK_LEGACY_MAP := {
	"classic": "puckset01", # Classic Set -> Classic Royal
	"ember": "puckset07", # red -> Crimson Royal
	"ocean": "puckset03", # blue -> Ocean Wave
	"neon": "puckset15", # violet -> Violet Royal
	"royal_gold": "puckset06", # gold -> Gold Ring
	"rose": "puckset09", # pink -> Rose Royal
}
const PUCK_DEFAULT_ID := "puckset01"

static func is_puck20_id(id: String) -> bool:
	if id.begins_with("puckset") and id.length() == 9:
		var n := int(id.right(2))
		return n >= 1 and n <= PUCK20.size() and id == "puckset%02d" % n
	return false

## Any known puck id (bought set or old 6-set id) -> its puckset id.
## Unknown/garbage -> "".
static func migrate_puck_id(id: String) -> String:
	if is_puck20_id(id):
		return id
	return String(PUCK_LEGACY_MAP.get(id, ""))

static func puck20_ids() -> Array:
	var out: Array = []
	for i in range(PUCK20.size()):
		out.append("puckset%02d" % (i + 1))
	return out

## Owned puck ids from a save file / in-memory list: migrate old
## ids, keep every bought puckset01..20, drop duplicates and
## garbage, and always keep the free default set owned.
static func normalize_owned_pucks(raw) -> Array:
	var out: Array = []
	if raw is Array:
		for entry in raw:
			var id := migrate_puck_id(String(entry))
			if id != "" and not out.has(id):
				out.append(id)
	if not out.has(PUCK_DEFAULT_ID):
		out.push_front(PUCK_DEFAULT_ID)
	return out

## Equipped puck: migrate old id, keep it only when owned, else
## fall back to the free default set.
static func normalize_equipped_puck(equipped_id: String, owned: Array) -> String:
	var id := migrate_puck_id(equipped_id)
	return id if id != "" and owned.has(id) else PUCK_DEFAULT_ID

static func puck_by_id(id: String) -> Dictionary:
	id = migrate_puck_id(id)
	if id.begins_with("puckset") and id.length() == 9:
		var n := int(id.right(2))
		if n >= 1 and n <= PUCK20.size() and id == "puckset%02d" % n:
			var e: Dictionary = PUCK20[n - 1]
			return {"id": id, "name": e["name"], "white": e["white"],
				"black": e["black"], "light_name": e.get("light_name", "WHITE"),
				"dark_name": e.get("dark_name", "BLACK"), "gloss_mult": 1.0,
				"spec_mult": 1.0, "gloss_rad_mult": 1.0}
	for p in PUCKS:
		if p["id"] == id:
			return p
	return PUCKS[0]

## Dec 16 night (user): the ACTUAL colour word for one side of a
## puck set — a gold/green bought set must never be labelled
## WHITE in the match HUD. is_light = the breaker's ("white")
## side. Classic set keeps WHITE/BLACK.
static func colour_word(set_id: String, is_light: bool) -> String:
	var e := puck_by_id(set_id)
	return String(e.get("light_name", "WHITE")) if is_light else String(e.get("dark_name", "BLACK"))

## Actual face colour of one side of a puck set (HUD dots/chips).
static func face_color(set_id: String, is_light: bool) -> Color:
	var e := puck_by_id(set_id)
	return e["white"] if is_light else e["black"]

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
	return ShopData.STRIKERS.size() + PUCK20.size() + TRAILS.size() + POCKETS.size()

## How many of the catalogue the player owns (collection progress
## numerator). Pure — takes the four owned arrays so the runner
## can check it without the Save autoload.
static func owned_count(owned_strikers: Array, owned_pucks: Array, owned_trails: Array, owned_pockets: Array) -> int:
	var n := 0
	for s in ShopData.STRIKERS:
		if owned_strikers.has(s["id"]):
			n += 1
	for pid in normalize_owned_pucks(owned_pucks):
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
