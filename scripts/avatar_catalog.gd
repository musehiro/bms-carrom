class_name AvatarCatalog
extends RefCounted

## Dec 17 (user): cartoon avatar icons ONLY — no real-looking face
## pictures anywhere (the old Indian/American face pool is removed,
## so a matchmaking bot wearing one of these icons cannot be told
## apart from a real player who chose the same icon).
##
## 80 icons from his four sheets, in picker order
## (art/avatars_dec17/avatar_01..80.png, transparent PNGs):
##   cute_01..20  sheet 6421 — FREE for anyone, any level
##   epic_01..60  sheets 6423+6422 in his unlock-order montage
##                (mildest -> fiercest), then sheet 6424 judged
##                mildest -> fiercest
## UNLOCK (user, Dec 17 12:42, FINAL): ONE epic icon every
## 10 levels — epic_01 at Lv10, epic_02 at Lv20, epic_03 at
## Lv30, ... epic_60 (fiercest) at Lv600. Never batches.
## The picker shows the exact required level on locked icons.
## His supplied level frame (ProfileFrame) still wraps the icon
## everywhere; the icon itself is never tinted or cropped.

const COUNT := 80
const CUTE_COUNT := 20
const EPIC_COUNT := 60
const LEVELS_PER_EPIC := 10

const NAMES := [
	# cute_01..20 (6421, free)
	"Baby Dragon", "Fox", "Owl", "Crown Slime", "Knight",
	"Elf Archer", "Wizard", "Cat Rogue", "Bear", "Goblin",
	"Unicorn", "Wolf Pup", "Magic Sword", "Treasure Chest",
	"Spell Book", "Potion", "Lion Shield", "Phoenix", "Fairy",
	"Crown",
	# epic_01..40 (6423+6422, his unlock-order montage)
	"Golden Chalice", "War Horn", "Winged Sword", "Lion Crest",
	"Sun Lion", "Dragon Crown", "Crown Axes", "Elf King",
	"Antler Queen", "Elf Ranger", "Angel Valkyrie", "Valkyrie",
	"Paladin", "Lion Helm", "Archer", "Druid", "Hooded Mage",
	"Ice Queen", "Fire Sorceress", "Pharaoh", "Viking",
	"White Eagle", "Wolf", "White Tiger", "Horned Lion",
	"Minotaur", "Orc Warrior", "Green Orc", "Shadow Hood",
	"Red Assassin", "Winged Assassin", "Dark Knight",
	"Sea Dragon", "Fire Phoenix", "Golden Dragon", "Red Dragon",
	"Ice Skull", "Horned Skull", "Dragon Skull", "Fire Demon",
	# epic_41..60 (6424, judged mildest -> fiercest)
	"Dark Crown", "War Hammer", "Green Dragon", "Snake Lion",
	"Werewolf", "Chained Bull", "Orc Brute", "Vampire",
	"Viking Skull", "Ghost Hood", "Lich King", "Zombie",
	"Spiked Knight", "Horned Knight", "Chained Skull",
	"Spiked Skull", "Purple Skull", "Black Dragon",
	"Flame Demon", "Demon King",
]

## Picker index 0..79 -> stable id ("cute_01".."epic_60").
static func id_at(index: int) -> String:
	index = clampi(index, 0, COUNT - 1)
	if index < CUTE_COUNT:
		return "cute_%02d" % (index + 1)
	return "epic_%02d" % (index - CUTE_COUNT + 1)

## Stable id -> picker index, or -1 when not a cartoon icon id
## ("", "google", "uploaded" and junk all give -1).
static func index_of(avatar_id: String) -> int:
	if avatar_id.begins_with("cute_"):
		var n := int(avatar_id.trim_prefix("cute_"))
		return n - 1 if n >= 1 and n <= CUTE_COUNT else -1
	if avatar_id.begins_with("epic_"):
		var n := int(avatar_id.trim_prefix("epic_"))
		return CUTE_COUNT + n - 1 if n >= 1 and n <= EPIC_COUNT else -1
	return -1

static func is_icon_id(avatar_id: String) -> bool:
	return index_of(avatar_id) >= 0

static func name_at(index: int) -> String:
	return NAMES[clampi(index, 0, COUNT - 1)]

static func name_of(avatar_id: String) -> String:
	var i := index_of(avatar_id)
	return NAMES[i] if i >= 0 else ""

## Level needed for a picker index: cute = 0 (free for anyone),
## epic_01 = Lv10, one more every 10 levels, epic_60 = Lv600.
static func unlock_level_at(index: int) -> int:
	if index < CUTE_COUNT:
		return 0
	return (index - CUTE_COUNT + 1) * LEVELS_PER_EPIC

static func unlock_level_of(avatar_id: String) -> int:
	var i := index_of(avatar_id)
	return unlock_level_at(i) if i >= 0 else 0

static func is_unlocked_at(index: int, level: int) -> bool:
	return level >= unlock_level_at(index)

static func is_unlocked(avatar_id: String, level: int) -> bool:
	var i := index_of(avatar_id)
	return i >= 0 and is_unlocked_at(i, level)

## How many icons a level may use: 20 free + one epic per
## 10 levels (Lv9 -> 20, Lv10 -> 21, Lv599 -> 79, Lv600 -> 80).
static func unlocked_count(level: int) -> int:
	return CUTE_COUNT + clampi(level / LEVELS_PER_EPIC, 0, EPIC_COUNT)

static func path_at(index: int) -> String:
	return "res://art/avatars_dec17/avatar_%02d.png" % (clampi(index, 0, COUNT - 1) + 1)

static func path_of(avatar_id: String) -> String:
	var i := index_of(avatar_id)
	return path_at(i) if i >= 0 else ""

static var _tex_cache: Dictionary = {}

static func texture_at(index: int) -> Texture2D:
	var p := path_at(index)
	if not _tex_cache.has(p):
		_tex_cache[p] = load(p)
		# Dec 22 RAM audit: cap the cache (80 avatars pinned
		# forever was ~26 MiB); evict oldest first. Screens
		# holding a texture keep it alive via their own ref.
		while _tex_cache.size() > 16:
			_tex_cache.erase(_tex_cache.keys()[0])
	return _tex_cache[p]

static func texture_of(avatar_id: String) -> Texture2D:
	var i := index_of(avatar_id)
	return texture_at(i) if i >= 0 else null

## One random icon this level has unlocked (matchmaking bots:
## free cute + epic up to floor(level/10), exactly like a real
## player of that level could have chosen).
static func random_unlocked_id(level: int, rng: RandomNumberGenerator) -> String:
	return id_at(rng.randi_range(0, unlocked_count(level) - 1))

## A peer-sent avatar id, trusted only when it is a real icon
## AND unlocked at that player's level (a locked epic from a
## tampered/old client falls back to "" = initial, never shown).
static func validated_peer_id(avatar_id: String, level: int) -> String:
	return avatar_id if is_unlocked(avatar_id, level) else ""
