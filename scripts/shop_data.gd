class_name ShopData
extends RefCounted

## Boards & strikers (design doc 6.4). Boards are cosmetic only.
## Striker stat differences are SMALL and capped at +15% (doc 6.4).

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
	{"id": "classic", "name": "Golden Sun", "desc": "Gold with a sun emblem.", "price": 0, "level": 1, "rarity": "Classic",
		"force": 100, "aim": 100, "time": 20, "color": Color(0.95, 0.78, 0.28), "ring": Color(0.85, 0.55, 0.15)},
	{"id": "ivory", "name": "Ivory Pearl", "desc": "Shiny pearl. Aim line a little longer.", "price": 80000, "gem_price": 2, "level": 1, "rarity": "Classic",
		"force": 102, "aim": 105, "time": 20, "color": Color(0.98, 0.96, 0.92), "ring": Color(0.75, 0.75, 0.78)},
	{"id": "crimson", "name": "Crimson King", "desc": "Red fire trail. Hits harder.", "price": 600000, "gem_price": 12, "level": 3, "rarity": "Rare",
		"force": 108, "aim": 110, "time": 20, "color": Color(0.62, 0.10, 0.14), "ring": Color(0.95, 0.85, 0.55)},
	{"id": "golden", "name": "Golden Striker", "desc": "Gold shine + smoke trail. Long aim line + coin path shown.", "price": 1500000, "gem_price": 30, "level": 5, "rarity": "Rare",
		"force": 105, "aim": 130, "time": 22, "color": Color(0.85, 0.68, 0.25), "ring": Color(0.98, 0.90, 0.55)},
	{"id": "shadow", "name": "Shadow Black", "desc": "Black lightning speed. Longer aim + coin path.", "price": 3000000, "gem_price": 60, "level": 8, "rarity": "Rare",
		"force": 110, "aim": 140, "time": 20, "color": Color(0.12, 0.12, 0.14), "ring": Color(0.85, 0.68, 0.25)},
	{"id": "bms_gold", "name": "BMS Gold", "desc": "BMS gold fire. Very long aim + coin path + rebound.", "price": 8000000, "gem_price": 160, "level": 12, "rarity": "Elite",
		"force": 112, "aim": 160, "time": 24, "color": Color(0.95, 0.78, 0.30), "ring": Color(0.55, 0.42, 0.10)},
	{"id": "diamond", "name": "Diamond Elite", "desc": "Diamond shine, fastest. Longest aim + full coin path.", "price": 20000000, "gem_price": 400, "level": 15, "rarity": "Elite",
		"force": 115, "aim": 190, "time": 25, "color": Color(0.85, 0.93, 0.98), "ring": Color(0.65, 0.85, 1.0)},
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
]

const GEM_PACKS := [
	{"id": "gems_50", "gems": 50, "price": "$0.99", "label": "50 gems", "art": "gem_pack_50"},
	{"id": "gems_150", "gems": 150, "price": "$2.99", "label": "150 gems", "art": "gem_pack_150"},
	{"id": "gems_400", "gems": 400, "price": "$4.99", "label": "400 gems", "art": "gem_pack_400"},
]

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

static func shot_time(striker_id: String) -> float:
	return float(striker_by_id(striker_id)["time"])

## Dec 14 night: the 20 royal strikers / 20 clean boards / 20 puck
## sets / 6 powers approved Dec 14. Art: art/strikers20c,
## art/boards20c (boards_clean2 ONLY), art/pucks20c (circular
## cluster previews), art/royal/powers. Stats grow gently with
## price; FORCE/AIM/TIME/SPIN shown in the striker modal.
const STRIKER_NAMES := ["Golden Sun", "Ivory Pearl", "Crimson Flame", "Ruby Gold",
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
const POWERS := [
	{"id": "freeze", "name": "Freeze", "price": 50000, "desc": "Slow the rival striker for one turn."},
	{"id": "force", "name": "Force", "price": 100000, "desc": "Extra striking power when you need it."},
	{"id": "precision", "name": "Precision", "price": 150000, "desc": "A longer, steadier aim line."},
	{"id": "time", "name": "Time", "price": 200000, "desc": "More seconds on your shot clock."},
	{"id": "shield", "name": "Shield", "price": 250000, "desc": "Protect your queen cover once."},
	{"id": "magnet", "name": "Magnet", "price": 300000, "desc": "Coins near a pocket lean your way."},
]

static func striker20(i: int) -> Dictionary:
	var prices := [0, 80000, 250000, 500000, 800000, 1200000, 1800000, 2500000,
		3500000, 4500000, 5500000, 7000000, 8500000, 10000000, 12000000,
		14000000, 16000000, 18000000, 19000000, 20000000]
	return {"id": "striker%02d" % (i + 1), "name": STRIKER_NAMES[i],
		"price": prices[i], "art": "res://art/strikers20c/striker%02d.png" % (i + 1),
		"force": 100 + i, "aim": 100 + i * 4, "time": 20 + i / 4, "spin": 100 + i * 3}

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
