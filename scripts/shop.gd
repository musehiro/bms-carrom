class_name ShopScreen
extends Control

## Shop (design doc 6.4 + v10.4 gems): 7 boards + 7 strikers + 6 puck
## sets for coins, coin packs for gems, gem packs for real money.
## Items unlock by level and price; striker stat differences are
## small and capped (+15%).
##
## v10.1 shop-grid: the screen is a 3-COLUMN GRID of item cards, like
## the video's shop (orange ribbon section headers, 3 cards across,
## item art on top, name + price below) — not rows. Same content,
## same prices, same USING states, same buy/equip flow; only the
## layout changed. 7 boards = 3 rows, 7 strikers = 3 rows (scrolls).
##
## v10.4: one CURRENCY tab — coins AND gems on the SAME page
## (boss, 2026-12-05 20:37: "එකම පිටුවේ දැම්මනම් හරි බං
## පිටු දෙකක් ඕනේ නෑ ඒකට"). Coin packs (bought with gems) in a row
## at the top; below them a "BUY GEMS" heading and the gem packs
## (real money through Play Billing) in a row. Until billing is
## wired (needs Play Console sign-in) the gem-pack BUY buttons say
## so plainly — never a dead button, never a fake purchase. Chests
## are NOT sold here: our chests are Bronze victory chests only,
## won in matches — a gem-priced chest tier would need a new chest
## reward system, and is a feature decision, not part of this restyle.
##
## ChatGPT FINAL SHOP DESIGN (2026-12-05 21:08, same neon chat):
## reference images shop-final-f1.png + shop-final-f2.png in
## ~/workspace/carrom-prep/v104-renders/neon-screens/ — the look
## the boss likes and the page must match exactly. Specs: bg
## #080D1B, cards #10182B with GOLD border + royal-purple inner
## glow, section ribbons #852CFF with #FFC94A border, BUY buttons
## gold gradient (#FFE08A/#FFC94A/#B87516, dark text), coin price
## #FFE08A, gem price #00E5FF, dollar price #FFE08A, footer panel
## #10182B with gold border. Cards carry drawn coin-stack /
## crystal-cluster art (PackThumb), never a copied image. Prices
## unchanged. (ChatGPT's first reply also embedded a third-party
## freelancer.com carrom screenshot — ignored, not our design.)
##
## FOUR TABS (boss, 2026-12-06 13:39–13:49 — his three page images
## 5438 boards / 5439 strikers / 5440 puck sets, all ours): COINS &
## GEMS | BOARDS | STRIKERS | PUCKS. Each page matches its image:
## boards show the 7 board designs (art/board_*.png) with the price
## line + BUY/EQUIPPED/LOCKED button, no description; strikers show
## the 7 striker discs (art/striker_*.png — the boss's asset pack +
## 3 Flow replacements) with a rarity pill + Force/Aim/Time row and
## the price ON the gold button; puck sets show the 6 pairs
## (art/puck_*.png) with a rarity pill + price line + BUY button
## and the "Premium Puck Sets" footer panel. The last row's single
## card is CENTRED (3+3+1), and the crown stage stays visible —
## no footer panel on the boards/strikers pages. Names, prices,
## rarities and stats are OURS (boss, 2026-12-06 13:49: "art එක
## විතරක් — නම්/මිල අපේ ඒවා"); only the artwork follows his images.
##
## CURRENCY PAGE = THE IMAGE ITSELF (boss, 2026-12-06 15:58–16:20):
## he made the 4-tab Coins & Gems page himself
## (art/shop_currency_page.jpg, 5443) and it goes in WHOLE — the
## ribbons, cards, art, prices, stage and footer are the image's
## own pixels. Overlay controls are INVISIBLE (his rule, ~16:20:
## nothing may look "stuck on top" — it must look like part of the
## image itself): the image's own drawn buttons ARE the visuals, and
## the working button is a transparent Button at the exact drawn
## rect (no text, no border, no fill). Press feedback is ONLY a
## shape-matched dim while pressed. The balance pill is the one
## exception — it must show the real coins/gems — so it is built
## to look exactly like the drawn pill (near-black panel +
## art/balance_coin.png + art/balance_gem.png, cropped from the
## image itself, + gold/cyan numbers).
##
## ITEM PAGES = THE IMAGE AS THE BACKGROUND + LIVE CARDS (boss's
## 4-tab images, sent 2026-12-07 08:39: 5454 boards / 5456
## strikers / 5460 pucks — the SECOND set; the first set
## 5450/5451/5452 was stopped by him at 08:24, reverted clean):
## the image IS the page's look — header, tabs, ribbon, arena,
## crown stage, footer are the image's own pixels — and the cards
## are LIVE code cards placed at the measured card rects, covering
## the drawn cards completely. They HAVE to be live: the drawn
## cards carry ChatGPT-invented names/prices on strikers (Royal
## Crown 5,000, Neon Star 3,000…) and pucks (Classic 1,000, Royal
## 1,500, Star 2,000, Crown 2,500, Neon 3,000, BMS 3,500, no
## rarity pills) that are NOT ours, and the drawn buttons are
## static showcase labels (BUY everywhere) that cannot show the
## live BUY/EQUIP/EQUIPPED/LOCKED states — the pucks image even
## shows Neon as purple+pink and BMS as white+dark-blue (not the
## black second disc the boss fixed; only Classic/Royal/Star/
## Crown show black). The live cards carry OUR names/prices/
## rarities/stats, OUR art (board/striker/puck PNGs), and the true
## live button state — and they look exactly like the drawn cards
## (same gold border, navy bg, same layout), so the page reads as
## his image. Boards is the one page whose drawn data matches ours
## exactly (same names, prices, levels), and it gets the same
## treatment so all three pages behave the same. Tabs/back stay
## invisible buttons at the drawn rects (same rects as the
## currency page — verified on all three images); the balance pill
## is the live one, as on the currency page. Layouts differ per
## image (measured Dec 7): boards 3+3+1 vertical cards; strikers
## 4+3 (1024x1536, scale 0.7031) with narrower row-1 cards;
## pucks 2 columns of WIDE horizontal cards (art left, text
## right) — the puck live cards are horizontal to match.

signal closed

var _coins_label: Label
var _gems_label: Label # v10.4: gem pill in the top bar, like home
var _status_label: Label = null # buy feedback (packs), gold text
var _grid: GridContainer
var _gems_heading: HBoxContainer = null # "BUY GEMS" ribbon — currency tab only
var _gems_grid: GridContainer = null # gem packs, currency tab only
var _items_box: VBoxContainer = null # rows of item cards — boards/strikers/pucks tabs
var _footer: PanelContainer = null # per-tab footer panel (currency + pucks only)
var _footer_title: Label = null
var _footer_note: Label = null
var _section_ribbon: HBoxContainer = null # v10.1 ribbon header
var _section_title: Label = null # the ribbon's title Label
var _root: VBoxContainer = null # code chrome (header + tabs + scroll + footer) — hidden on the currency image page
var _currency_image: TextureRect = null # the boss's 4-tab currency page, whole (art/shop_currency_page.jpg)
var _currency_overlay: Control = null # invisible overlay buttons + real balance pill, currency page only
var _ov_coins_label: Label = null
var _ov_gems_label: Label = null
var _ov_status_label: Label = null # buy feedback on the image page (bottom strip, over the arena floor)
var _item_image: TextureRect = null # the boss's 4-tab boards/strikers/pucks page, as the background
var _item_overlay: Control = null # invisible tabs/back + real balance pill + live cards, item pages
var _item_cards: Control = null # absolute-positioned live cards on the item image
var _item_coins_label: Label = null
var _item_gems_label: Label = null
var _item_status_label: Label = null # buy feedback on the item image pages

## Currency image page — overlay rects in game coords (720x1280),
## measured off the boss's image (5443, 941x1672, scale 0.7651).
## Tabs: y 103, h 54. BUY buttons: h 30. BACK: y 15, h 68.
## Balance pill: x 327-536, y 21-80 (near-black #01010D).
const OV_TAB_RECTS := {
	"currency": Rect2(24, 103, 176, 54), "boards": Rect2(210, 103, 147, 54),
	"strikers": Rect2(367, 103, 159, 54), "pucks": Rect2(536, 103, 160, 54)}
const OV_BUY_RECTS := {
	"coins_1000": Rect2(23, 488, 214, 30), "coins_2500": Rect2(251, 488, 216, 30),
	"coins_6000": Rect2(482, 488, 213, 30), "gems_50": Rect2(23, 830, 214, 30),
	"gems_150": Rect2(251, 830, 216, 30), "gems_400": Rect2(482, 830, 214, 30)}
const OV_BACK_RECT := Rect2(535, 15, 159, 68)
const OV_BALANCE_RECT := Rect2(327, 21, 209, 59)
## Item pages' pill is WIDER (Dec 7, render check): on the boss's
## new item images the drawn pill runs to game x ~585 and its "20"
## sits at 537-565 — 1 px past the 209-wide pill's right edge, so
## the drawn "20" peeked out on the pucks page (boards showed only
## a sliver, strikers none). The item pill is 250 wide (ends 577),
## covering the drawn "20" with room to spare; the drawn BACK
## button starts at ~585, so 8 px of arena stays between them.
## The currency page keeps the 209 pill — 5443's drawn pill ends
## at 536 and was verified identical.
## User 2026-12-07: the BACK button still looked cramped/stuck
## against the pill (only 8 px) — narrow the item pill to 238
## (ends 565, still covering the drawn "20" at 537-565 exactly),
## so 20 px of arena separates it from the drawn BACK at ~585.
const OV_ITEM_BALANCE_RECT := Rect2(327, 21, 238, 59)

## Item image pages — live card rects in game coords (720x1280),
## measured Dec 7 off the boss's images (5454 boards 941x1672,
## 5456 strikers 1024x1536, 5460 pucks 941x1671). Columns from
## the vertical gold borders (row scans), rows from the top-border
## runs; each rect grown ~6 px so the live card fully covers the
## drawn card. Boards 3+3+1 (7th centred); strikers 4+3 (row 2
## wider + taller, centred group); pucks 2 columns of wide cards.
## STRIKERS Y-SCALE (Dec 7, render check): the strikers image is
## 1024x1536 (2:3), NOT 9:16, so the TextureRect stretches it
## non-uniformly — x 720/1024 = 0.7031 but y 1280/1536 = 0.8333.
## The first rects used 0.7031 for y too, so the drawn stats +
## price buttons peeked below both live rows (the live row-1 card
## ended at 496 while the drawn button runs to 564; row 2 ended
## at 834 while the drawn button runs to 923). Re-measured with
## the true y-scale: row-1 top border image y 308-313 -> game
## 258, bottom border image y 694 -> game 578; row-2 top border
## image y 715 -> game 596, bottom ~image 1130 -> game 940.
## Boards + pucks are 941x1672/1671 (~9:16), so their single
## scale was already right and their rects are unchanged.
## BOARDS RE-MEASURE (Dec 7, 14:00 — the boss's phone screenshots):
## the first boards rects were measured off the drawn cards' INNER
## borders, so the drawn gold rims peeked out top and bottom — the
## 7th card's whole board-thumb top sat ~15 game px above its rect.
## Re-measured by overlaying the rects on the source image (red
## outlines) + a wide-gold-band scan: drawn row 1 is image y
## 332-692, row 2 ~700-1075, 7th ~1090-1459 (game 254-530,
## 536-823, 834-1117). New rects cover those bounds with a 3 px
## margin (row 1 bottom and row 2 top meet at y 533 — the drawn
## gap between the rows is only ~6 px, so a bigger margin would
## overlap them). Strikers + pucks overlays verified clean the
## same way and are untouched.
## PUCKS + STRIKERS RE-MEASURE (Dec 7, 14:20 — same phone check):
## the 1640 pucks render showed the drawn gold top borders peeking
## above the live cards (row 3 worst, ~20 image px). Wide-gold-band
## scan of the source: drawn puck tops are image y 322 / ~644 /
## 958, bottoms ~633 / ~948 / ~1290 (game 246 / 493 / 733,
## 484 / 726 / 987). New rects cover those bounds with a 3 px
## margin (row gaps are 1 px at the tightest — the drawn gap is
## only ~9 px). Strikers scan was nearly clean (top borders 1-2
## image px above the rects), so only +1/+2 px there.
## BLANK TEMPLATES (Dec 7, 15:18 — the boss sent new page images
## with EMPTY cards + layout scripts): the cards in the new
## templates are blank dark panels with gold borders — no drawn
## names/prices/BUY inside, so the live cards are the ONLY content
## and the double-image problem is gone at the source. BUT the
## scripts' CARD_RECTS are the OLD spec rects, and the templates
## do NOT match them: overlay + wide-gold-band scans prove the
## STRIKERS template matches the spec exactly, while the BOARDS
## and PUCKS templates have their cards LOWER and NARROWER
## (boards drawn x 21-288/300-564/577-841, y 358-761/762-1175/
## 1176-1593; pucks drawn x 16-426/436-847, y 346-696/696-1040/
## 1040-1405 — rows share their gold edges, one line, no gap).
## The rects above are re-measured from THOSE drawn bounds (x
## grown 2 px, y exact-touch at the shared edges), and the page
## textures are the new blank PNGs. The scripts themselves are
## saved as reference in ~/workspace/carrom-prep/v104-layout-
## scripts/ — shop.gd already implements the same layout with
## the uniform fit (see _page_scale), so the scripts' non-uniform
## scale_x/scale_y is NOT used: it would re-stretch the cards
## the boss just asked to make normal size.
const ITEM_CARD_RECTS := {
	"boards": [Rect2(14, 274, 209, 309), Rect2(227, 274, 207, 309), Rect2(439, 274, 207, 309),
		Rect2(14, 583, 209, 317), Rect2(227, 583, 207, 317), Rect2(439, 583, 207, 317),
		Rect2(227, 900, 207, 320)],
	"strikers": [Rect2(22, 271, 166, 242), Rect2(195, 271, 164, 242), Rect2(368, 271, 166, 242), Rect2(541, 271, 165, 242),
		Rect2(68, 532, 193, 265), Rect2(270, 532, 189, 265), Rect2(469, 532, 187, 265)],
	"pucks": [Rect2(10, 264, 318, 269), Rect2(331, 264, 320, 269),
		Rect2(10, 533, 318, 264), Rect2(331, 533, 320, 264),
		Rect2(10, 797, 318, 279), Rect2(331, 797, 320, 279)]}
## The page image per item tab (preloaded — a missing texture
## would leave the page blank, so the load is compile-time).
const ITEM_PAGE_TEXTURES := {
	"boards": preload("res://art/shop_boards_page.png"),
	"strikers": preload("res://art/shop_strikers_page.png"),
	"pucks": preload("res://art/shop_pucks_page.png")}
## Live-card thumb heights per card (parallel to ITEM_CARD_RECTS):
## the art grows to fill the measured card — but the card's
## minimum height is its content (thumb + name + pill/stats/price
## + button + separations + the panel's 20 px vertical margins),
## and Godot grows a card past its rect when the content is
## taller, so the thumbs are sized to FIT the rect with a few px
## slack (measured: thumb 150 boards overflows to 299). The old
## strikers rects were TALLER than the content needs (row 1: 320
## vs ~253 content; row 2: 344 vs ~318) — the VBox centred the
## content in the extra space, so the thumbs stayed 80/145 like
## the drawn art. The bright-arena remake (Dec 7 evening) drew
## SHORTER strikers frames (row 1: 242, row 2: 265), so the
## thumbs shrank to fit them (65/88, content ~238/~261, a few
## px slack) — the art reads a little smaller on that tab.
## Pucks are horizontal cards (thumb = the square art at the left).
const ITEM_THUMB_H := {
	"boards": [120.0, 120.0, 120.0, 120.0, 120.0, 120.0, 120.0],
	"strikers": [65.0, 65.0, 65.0, 65.0, 88.0, 88.0, 88.0],
	"pucks": [170.0, 170.0, 170.0, 170.0, 170.0, 170.0]}
## Name font per tab: strikers row-1 cards are only ~170 wide,
## so "Golden Striker" needs 15 px to stay on one line (at 17 px
## it still wraps and the card overflows its rect by 18 px).
const ITEM_NAME_FONT := {"boards": 22, "strikers": 15, "pucks": 22}
## Stats font per tab: on the narrow strikers row-1 cards the
## "F 100 • A 100 • T 20s" row wraps to 2 lines at 15 px (the
## card's fixed overhead is ~193 px, so the wrap alone overflows
## the 262 px rect by 18 px); at 13 px it fits on one line.
const ITEM_STATS_FONT := {"boards": -1, "strikers": 13, "pucks": -1}

## Page fit (Dec 7, boss's phone): the page images are full-rect
## TextureRects, but every overlay rect above was measured for the
## 720x1280 base. On a taller phone (boss: 720x1640) the FIRST fix
## scaled every rect by the displayed size / base size — but that
## stretches the page 28% taller, and the boss said the cards look
## stretched ("ඇදිලා වගේ"), make them normal size. So the page is
## NO LONGER stretched to the viewport: it is fitted UNIFORMLY
## (one scale for x and y, the smaller of the two fits) and laid
## out at its natural 720x1280 size, top-anchored, centred
## horizontally. On the boss's 720x1640 phone the scale is 1 and
## the page is exactly the 720x1280 look he approved; the arena
## background (already full-rect behind the pages) fills the
## 360 px band below it. At 720x1280 the scale is (1, 1), the
## origin is (0, 0) and nothing moves; the tests pin the base rects.
func _page_scale() -> Vector2:
	if size.x <= 0.0 or size.y <= 0.0:
		return Vector2.ONE
	var s: float = minf(size.x / 720.0, size.y / 1280.0)
	return Vector2(s, s)

## v10.5 top drop (Dec 7, boss — same 30 px as match/home/entry):
## the phone's top layer (status bar ~40 px) hid the top of the
## shop page's baked-in header (SHOP logo + tabs), which started at
## y=0. The whole page (image + every overlay rect — tabs, balance
## pill, BACK, cards — all derive from this origin) now starts at
## y=30, so the header clears it and everything stays aligned. The
## bottom 30 px of the page image (arena floor) is cut, and the
## arena background shows through the 30 px strip at the top — the
## same bright arena, so the seam is invisible.
func _page_origin() -> Vector2:
	var s := _page_scale().x
	return Vector2((size.x - 720.0 * s) * 0.5, 30.0)

func _scaled_rect(r: Rect2) -> Rect2:
	var s := _page_scale()
	return Rect2(_page_origin() + r.position * s, r.size * s)

## Fit a page image to the same fitted rect as the overlay rects
## (top-anchored, natural 720x1280 proportions — see _page_scale).
## The images keep EXPAND_IGNORE_SIZE + STRETCH_SCALE, so they
## fill the fitted rect exactly as they filled the viewport before.
func _fit_page_image(img: TextureRect) -> void:
	if img == null:
		return
	var s := _page_scale().x
	var o := _page_origin()
	img.anchor_left = 0.0
	img.anchor_top = 0.0
	img.anchor_right = 0.0
	img.anchor_bottom = 0.0
	img.offset_left = o.x
	img.offset_top = o.y
	img.offset_right = o.x + 720.0 * s
	img.offset_bottom = o.y + 1280.0 * s
var _tab := "boards"
const TABS := ["currency", "boards", "strikers", "pucks"]
# Tab button text: the currency tab shows both sections, so its
# button says so; the ribbon header uses the same label.
const TAB_LABELS := {"currency": "COINS & GEMS", "boards": "BOARDS", "strikers": "STRIKERS", "pucks": "PUCKS"}
# Ribbon titles differ from tab labels on two tabs (the boss's page
# images: "CARROM BOARDS" and "PUCK SETS").
const RIBBON_TITLES := {"currency": "COINS & GEMS", "boards": "CARROM BOARDS", "strikers": "STRIKERS", "pucks": "PUCK SETS"}
var _tab_buttons: Dictionary = {}
# v8 home audit: the tab buttons, so the active tab can be styled to
# match the tab shown (Equipment -> boards, Store -> strikers).
var _boards_tab: Button = null
var _strikers_tab: Button = null
var _currency_tab: Button = null
var _pucks_tab: Button = null
## Which tab the shop opens on — the home bottom nav lands
## Equipment on "boards" and Store on "strikers" (one shop screen,
## two sections). Main sets this before add_child.
var start_tab := "boards"

## 3 cards across 720 px: root margins 20 px each side leave 680 px.
## The ScrollContainer reserves 8 px for its vertical scrollbar in
## its minimum size, so the grid itself must stay <= 672 px wide —
## 3 x 216 + 2 x 10 gutters = 668 — or the root VBox grows past
## 680 and the BACK button slides off the right edge (708, caught
## by the windows-look suite). 216 px per card is still wide enough
## for a finger tap at phone size, and the video's grid is 3 across.
const GRID_COLUMNS := 3
const GRID_CARD_WIDTH := 216.0
const GRID_SEPARATION := 10.0

## One item card: a code-drawn preview of the item (mini board /
## striker disc, in the item's own colours — the reference's shop
## shows the item, never bare text), then name + description + the
## price / state line + its button, stacked vertically. Look pass
## (v10.1): the rows used to be bare text, which read empty next to
## the reference's chest cards.
class ItemThumb:
	extends Control
	var kind := "board" # board | striker
	var col_a := Color(0.88, 0.71, 0.47)
	var col_b := Color(0.42, 0.22, 0.11)
	var col_c := Color(0.85, 0.16, 0.16)
	# Generated art (Flow 3D striker images, 2026-12-06): when set, the
	# texture replaces the drawn shape — the card shows the real item.
	var art_path := ""
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		if art_path != "":
			var tex := load(art_path) as Texture2D
			if tex != null:
				var art := TextureRect.new()
				art.name = "ItemArt"
				art.texture = tex
				art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				UiKit.full_rect(art)
				add_child(art)
	func _draw() -> void:
		if kind == "puck":
			# Puck pairs are always texture art (art/puck_*.png) —
			# nothing drawn underneath it.
			return
		if kind == "striker":
			var c := size * 0.5
			var r := minf(size.x, size.y) * 0.42
			draw_circle(c, r, col_a)
			draw_arc(c, r, 0, TAU, 32, col_b, 4.0, true)
			draw_circle(c, r * 0.28, col_b)
			return
		var sb := StyleBoxFlat.new()
		sb.bg_color = col_a
		sb.border_color = col_b
		sb.set_border_width_all(3)
		sb.set_corner_radius_all(8)
		draw_style_box(sb, Rect2(Vector2.ZERO, size))
		var m := 10.0
		for p in [Vector2(m, m), Vector2(size.x - m, m), Vector2(m, size.y - m), Vector2(size.x - m, size.y - m)]:
			draw_circle(p, 4.5, Color(0.08, 0.06, 0.05))
		draw_circle(size * 0.5, 4.5, col_c)

func _ready() -> void:
	UiKit.full_rect(self)
	# v10.4 NEON, arena background (ChatGPT clean bg, 2026-12-05):
	# the same neon arena as the final Shop reference — crown on a
	# circular stage at the bottom, banners, neon lights, empty dark
	# middle for our own UI (art/bg_shop_arena.jpg, 720x1280).
	# The old flat-navy ColorRect is gone; the arena IS the look
	# the boss wants, and the UI sits on top of it, live.
	var bg := TextureRect.new()
	bg.texture = preload("res://art/bg_shop_arena.jpg")
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	UiKit.full_rect(bg)
	add_child(bg)
	# Currency page = the boss's own image, whole (see the header
	# comment): it sits above the arena bg, below the code chrome.
	_currency_image = TextureRect.new()
	_currency_image.name = "CurrencyImage"
	_currency_image.texture = preload("res://art/shop_currency_page.jpg")
	_currency_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_currency_image.stretch_mode = TextureRect.STRETCH_SCALE
	UiKit.full_rect(_currency_image)
	_currency_image.visible = false
	add_child(_currency_image)
	_root = VBoxContainer.new()
	_root.name = "ShopRoot"
	UiKit.full_rect(_root)
	_root.offset_left = 20
	_root.offset_right = -20
	_root.offset_top = 14
	_root.offset_bottom = -14
	_root.add_theme_constant_override("separation", 12)
	add_child(_root)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	var title := UiKit.gold_title("SHOP", 44)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	top.add_child(title)
	_coins_label = Label.new()
	_coins_label.add_theme_font_size_override("font_size", 24)
	_coins_label.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	top.add_child(_coins_label)
	_gems_label = Label.new()
	_gems_label.add_theme_font_size_override("font_size", 24)
	_gems_label.add_theme_color_override("font_color", Color(0.0, 0.898, 1.0)) # cyan #00E5FF
	top.add_child(_gems_label)
	var back := UiKit.dark_button("BACK", 22)
	# v10.1 look fix: the button's native minimum is just the bare
	# text width, so the pill squeezed to ~53 px and "BACK" touched
	# both edges. Give it real horizontal padding.
	back.custom_minimum_size = Vector2(110, 68)
	back.pressed.connect(func() -> void: closed.emit())
	top.add_child(back)
	_root.add_child(top)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	for tab_id in TABS:
		# Four tabs now — 18 px so "COINS & GEMS" fits its ~160 px share.
		var tb := UiKit.dark_button(String(TAB_LABELS[tab_id]), 18)
		# Tab icons (boss's currency-page image 5400, 2026-12-06):
		# the reference tabs carry a white line icon left of the
		# label — coins / board / crossed strikers / two discs.
		# ThreeDButton draws it tinted with the label colour, so
		# it reads dark on the active gold tab, white on blue.
		tb.icon = load("res://art/tab_%s.png" % tab_id)
		tb.custom_minimum_size = Vector2(0, 72)
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var captured: String = tab_id
		tb.pressed.connect(func() -> void: _set_tab(captured))
		tabs.add_child(tb)
		_tab_buttons[tab_id] = tb
	_boards_tab = _tab_buttons["boards"]
	_strikers_tab = _tab_buttons["strikers"]
	_currency_tab = _tab_buttons["currency"]
	_pucks_tab = _tab_buttons["pucks"]
	_root.add_child(tabs)
	# v10.1: orange ribbon section header, like the video's
	# "Premium Chests" / "Gems" ribbons — names the section below.
	_section_ribbon = UiKit.ribbon_header("BOARDS", 26)
	_section_title = _section_ribbon.find_child("RibbonTitle", true, false) as Label
	_root.add_child(_section_ribbon)
	var scroll := ScrollContainer.new()
	scroll.name = "ShopScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_root.add_child(scroll)
	# v10.4 one-page currency: the scroll holds a VBox — the main
	# grid on top, then (currency tab only) the "BUY GEMS" heading
	# and the gem-packs grid below it. Boards/strikers show only
	# the main grid; the gems section is hidden there.
	var content := VBoxContainer.new()
	content.name = "ShopContent"
	content.add_theme_constant_override("separation", 12)
	scroll.add_child(content)
	_grid = GridContainer.new()
	_grid.name = "ShopGrid"
	_grid.columns = GRID_COLUMNS
	_grid.add_theme_constant_override("h_separation", GRID_SEPARATION)
	_grid.add_theme_constant_override("v_separation", GRID_SEPARATION)
	# Shrink-centre: the grid (668) is narrower than the 680 scroll
	# viewport, so centre the 6 px slack instead of leaving it all
	# on the right.
	_grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	content.add_child(_grid)
	# "BUY GEMS" — a purple-gold ribbon like the section ribbon,
	# not plain text (ChatGPT final shop design, 2026-12-05).
	_gems_heading = UiKit.ribbon_header("BUY GEMS", 26)
	_gems_heading.name = "BuyGemsHeading"
	content.add_child(_gems_heading)
	_gems_grid = GridContainer.new()
	_gems_grid.name = "ShopGemsGrid"
	_gems_grid.columns = GRID_COLUMNS
	_gems_grid.add_theme_constant_override("h_separation", GRID_SEPARATION)
	_gems_grid.add_theme_constant_override("v_separation", GRID_SEPARATION)
	_gems_grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	content.add_child(_gems_grid)
	# Item rows (boards/strikers/pucks): rows of 3 cards, a partial
	# last row CENTRED (the boss's pages: 3+3+1, the 7th card in the
	# middle) — a GridContainer left-aligns a partial row, so rows
	# are built as HBoxes here. Currency keeps the grids above.
	_items_box = VBoxContainer.new()
	_items_box.name = "ShopItemsBox"
	_items_box.add_theme_constant_override("separation", GRID_SEPARATION)
	content.add_child(_items_box)
	# Footer panel: dark navy with a gold border (ChatGPT final shop
	# design, 2026-12-05). Per-tab: the currency tab carries the
	# honest gem-pack status line; the pucks tab carries the
	# "Premium Puck Sets" panel from the boss's image; boards and
	# strikers show NO footer, so the crown stage stays visible.
	_footer = PanelContainer.new()
	_footer.name = "ShopFooter"
	_footer.add_theme_stylebox_override("panel", UiKit.window_panel_style(14, 2))
	var footer_vb := VBoxContainer.new()
	footer_vb.add_theme_constant_override("separation", 2)
	_footer.add_child(footer_vb)
	_footer_title = UiKit.gold_title("", 20)
	_footer_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer_vb.add_child(_footer_title)
	_footer_note = UiKit.muted_label("", 16)
	_footer_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_footer_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	footer_vb.add_child(_footer_note)
	_root.add_child(_footer)
	_status_label = UiKit.body_label("", 18)
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	_root.add_child(_status_label)
	_build_currency_overlay()
	_build_item_overlay()
	# A late layout pass (taller phone, rotation) changes our size
	# after _ready — re-apply the page scale then, deferred so the
	# layout pass itself is never re-entered.
	resized.connect(func() -> void: call_deferred("_refresh"))
	_tab = start_tab
	_refresh()

## Currency image page overlay (boss's image 5443): invisible
## buttons at the exact drawn rects + the real balance pill.
## Nothing here has a visible face of its own — the image IS the
## page; the overlay only makes it work.
func _build_currency_overlay() -> void:
	_currency_overlay = Control.new()
	_currency_overlay.name = "CurrencyOverlay"
	UiKit.full_rect(_currency_overlay)
	_currency_overlay.visible = false
	add_child(_currency_overlay)
	# Balance pill — the one visible overlay piece, built to look
	# exactly like the drawn pill (near-black panel + the coin/gem
	# icons cropped from the image itself + gold/cyan numbers).
	var pill := PanelContainer.new()
	pill.name = "OvBalancePill"
	var pill_sb := StyleBoxFlat.new()
	pill_sb.bg_color = Color(0.012, 0.012, 0.05)
	pill_sb.set_corner_radius_all(28)
	pill_sb.content_margin_left = 14
	pill_sb.content_margin_right = 14
	pill_sb.content_margin_top = 6
	pill_sb.content_margin_bottom = 6
	pill.add_theme_stylebox_override("panel", pill_sb)
	pill.position = OV_BALANCE_RECT.position
	pill.size = OV_BALANCE_RECT.size
	var pill_hb := HBoxContainer.new()
	pill_hb.add_theme_constant_override("separation", 6)
	pill_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	pill.add_child(pill_hb)
	var coin_icon := TextureRect.new()
	coin_icon.texture = preload("res://art/balance_coin.png")
	coin_icon.custom_minimum_size = Vector2(34, 34)
	coin_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	coin_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pill_hb.add_child(coin_icon)
	_ov_coins_label = Label.new()
	_ov_coins_label.add_theme_font_size_override("font_size", 24)
	_ov_coins_label.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	pill_hb.add_child(_ov_coins_label)
	var gem_icon := TextureRect.new()
	gem_icon.texture = preload("res://art/balance_gem.png")
	gem_icon.custom_minimum_size = Vector2(34, 34)
	gem_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	gem_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pill_hb.add_child(gem_icon)
	_ov_gems_label = Label.new()
	_ov_gems_label.add_theme_font_size_override("font_size", 24)
	_ov_gems_label.add_theme_color_override("font_color", Color(0.0, 0.898, 1.0))
	pill_hb.add_child(_ov_gems_label)
	_currency_overlay.add_child(pill)
	# Invisible tab buttons (the drawn tabs are the visuals).
	for tab_id in TABS:
		var rect: Rect2 = OV_TAB_RECTS[tab_id]
		var tb := _invisible_button(rect.grow(2), 25)
		tb.name = "OvTab_" + tab_id
		var captured: String = tab_id
		tb.pressed.connect(func() -> void: _set_tab(captured))
		_currency_overlay.add_child(tb)
	# Invisible BUY buttons: coin packs spend gems, gem packs are
	# the honest "open soon" while billing is unwired.
	for pack_id in OV_BUY_RECTS.keys():
		var rect2: Rect2 = OV_BUY_RECTS[pack_id]
		var bb := _invisible_button(rect2.grow(2), 14)
		bb.name = "OvBuy_" + pack_id
		var captured2: String = pack_id
		bb.pressed.connect(func() -> void: _buy_pack(captured2))
		_currency_overlay.add_child(bb)
	# Invisible BACK (the drawn BACK pill is the visual).
	var back := _invisible_button(OV_BACK_RECT.grow(2), 34)
	back.name = "OvBack"
	back.pressed.connect(func() -> void: closed.emit())
	_currency_overlay.add_child(back)
	# Buy feedback on the image page: the bottom strip over the
	# arena floor, below the baked footer (empty = invisible).
	_ov_status_label = UiKit.body_label("", 18)
	_ov_status_label.name = "OvStatusLabel"
	_ov_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ov_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ov_status_label.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	_ov_status_label.position = Vector2(20, 1226)
	_ov_status_label.size = Vector2(680, 28)
	_currency_overlay.add_child(_ov_status_label)

## Item image pages overlay (boss's images 5454/5456/5460): the
## page image as the background, live cards at the measured rects
## on top, invisible tabs/back, and the real balance pill — the
## same invisible-overlay rule as the currency page (see the
## header comment: the drawn cards are covered by the live cards,
## so nothing wrong or static can show through).
func _build_item_overlay() -> void:
	_item_image = TextureRect.new()
	_item_image.name = "ItemImage"
	_item_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_item_image.stretch_mode = TextureRect.STRETCH_SCALE
	UiKit.full_rect(_item_image)
	_item_image.visible = false
	add_child(_item_image)
	_item_overlay = Control.new()
	_item_overlay.name = "ItemOverlay"
	UiKit.full_rect(_item_overlay)
	_item_overlay.visible = false
	add_child(_item_overlay)
	# Live cards layer (absolute rects over the drawn cards).
	_item_cards = Control.new()
	_item_cards.name = "ItemCards"
	UiKit.full_rect(_item_cards)
	_item_overlay.add_child(_item_cards)
	# Balance pill — the same build as the currency page's
	# (near-black panel + the coin/gem icons cropped from the
	# currency image + gold/cyan numbers).
	var pill := PanelContainer.new()
	pill.name = "OvItemBalancePill"
	var pill_sb := StyleBoxFlat.new()
	pill_sb.bg_color = Color(0.012, 0.012, 0.05)
	pill_sb.set_corner_radius_all(28)
	pill_sb.content_margin_left = 14
	pill_sb.content_margin_right = 14
	pill_sb.content_margin_top = 6
	pill_sb.content_margin_bottom = 6
	pill.add_theme_stylebox_override("panel", pill_sb)
	pill.position = OV_ITEM_BALANCE_RECT.position
	pill.size = OV_ITEM_BALANCE_RECT.size
	var pill_hb := HBoxContainer.new()
	pill_hb.add_theme_constant_override("separation", 6)
	pill_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	pill.add_child(pill_hb)
	var coin_icon := TextureRect.new()
	coin_icon.texture = preload("res://art/balance_coin.png")
	coin_icon.custom_minimum_size = Vector2(34, 34)
	coin_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	coin_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pill_hb.add_child(coin_icon)
	_item_coins_label = Label.new()
	_item_coins_label.add_theme_font_size_override("font_size", 24)
	_item_coins_label.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	pill_hb.add_child(_item_coins_label)
	var gem_icon := TextureRect.new()
	gem_icon.texture = preload("res://art/balance_gem.png")
	gem_icon.custom_minimum_size = Vector2(34, 34)
	gem_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	gem_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pill_hb.add_child(gem_icon)
	_item_gems_label = Label.new()
	_item_gems_label.add_theme_font_size_override("font_size", 24)
	_item_gems_label.add_theme_color_override("font_color", Color(0.0, 0.898, 1.0))
	pill_hb.add_child(_item_gems_label)
	_item_overlay.add_child(pill)
	# Invisible tab buttons (the drawn tabs are the visuals —
	# the tab rects are identical on all three images, verified
	# Dec 7 by sampling the gold active tab + blue tabs).
	for tab_id in TABS:
		var rect: Rect2 = OV_TAB_RECTS[tab_id]
		var tb := _invisible_button(rect.grow(2), 25)
		tb.name = "OvItemTab_" + tab_id
		var captured: String = tab_id
		tb.pressed.connect(func() -> void: _set_tab(captured))
		_item_overlay.add_child(tb)
	# Invisible BACK (the drawn BACK pill is the visual).
	var back := _invisible_button(OV_BACK_RECT.grow(2), 34)
	back.name = "OvItemBack"
	back.pressed.connect(func() -> void: closed.emit())
	_item_overlay.add_child(back)
	# Buy feedback on the item image pages: the bottom strip over
	# the arena floor, below the baked footer (empty = invisible).
	_item_status_label = UiKit.body_label("", 18)
	_item_status_label.name = "OvItemStatusLabel"
	_item_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_item_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_item_status_label.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	_item_status_label.position = Vector2(20, 1226)
	_item_status_label.size = Vector2(680, 28)
	_item_overlay.add_child(_item_status_label)

## Invisible overlay button: fully transparent at rest — the
## image's own drawn button is the visual. Pressed state is only
## a shape-matched dim, so the press reads without anything
## looking stuck on (boss, 2026-12-06).
func _invisible_button(rect: Rect2, radius: int) -> Button:
	var b := Button.new()
	b.text = ""
	b.position = rect.position
	b.size = rect.size
	var empty := StyleBoxEmpty.new()
	b.add_theme_stylebox_override("normal", empty)
	b.add_theme_stylebox_override("hover", empty)
	b.add_theme_stylebox_override("focus", empty)
	b.add_theme_stylebox_override("disabled", empty)
	var pressed := StyleBoxFlat.new()
	pressed.bg_color = Color(0, 0, 0, 0.15)
	pressed.set_corner_radius_all(radius)
	b.add_theme_stylebox_override("pressed", pressed)
	return b

## Route an overlay BUY press to the right pack flow.
func _buy_pack(pack_id: String) -> void:
	if pack_id.begins_with("coins_"):
		_buy_coin_pack(pack_id)
	else:
		_buy_gem_pack(pack_id)

func _set_tab(t: String) -> void:
	_tab = t
	_refresh()

## v8 home audit: the active tab reads active — gold with dark text —
## and the other tabs read inactive (dark blue, white text). Before
## this, opening via Store landed on the strikers list while BOARDS
## still looked like the active tab.
func _style_tabs() -> void:
	for tab_id in _tab_buttons.keys():
		var b: Button = _tab_buttons[tab_id]
		if not (b is ThreeDButton):
			continue
		var tb := b as ThreeDButton
		if tab_id == _tab:
			tb.set_colors(UiKit.TILE_GOLD["top"], UiKit.TILE_GOLD["bottom"], UiKit.TILE_GOLD["lip"], UiKit.DARK_TEXT)
		else:
			tb.set_colors(UiKit.TILE_BLUE["top"], UiKit.TILE_BLUE["bottom"], UiKit.TILE_BLUE["lip"], Color.WHITE)

func _refresh() -> void:
	_style_tabs()
	if _section_title != null:
		_section_title.text = String(RIBBON_TITLES.get(_tab, _tab.to_upper()))
	_coins_label.text = "◉ %d" % Save.coins
	_gems_label.text = "◆ %d" % Save.gems
	# Every tab is an image page now: the currency image whole,
	# the item images as backgrounds with live cards. The code
	# chrome (_root) stays hidden on all four tabs.
	var on_currency := _tab == "currency"
	var on_item := _tab == "boards" or _tab == "strikers" or _tab == "pucks"
	if _currency_image != null:
		_currency_image.visible = on_currency
	if _currency_overlay != null:
		_currency_overlay.visible = on_currency
	if _item_image != null:
		_item_image.visible = on_item
	if _item_overlay != null:
		_item_overlay.visible = on_item
	if _root != null:
		_root.visible = not (on_currency or on_item)
	if _ov_coins_label != null:
		_ov_coins_label.text = "%d" % Save.coins
	if _ov_gems_label != null:
		_ov_gems_label.text = "%d" % Save.gems
	if _item_coins_label != null:
		_item_coins_label.text = "%d" % Save.coins
	if _item_gems_label != null:
		_item_gems_label.text = "%d" % Save.gems
	# The code layout stays empty on every tab (its grids/rows
	# are built by nothing now — the image pages carry the shop).
	# The code footer is never shown on an image page (the
	# footers are drawn in the images) — hide it explicitly, or
	# it stays at its default visible and peeks under the image.
	_clear_grid(_grid)
	_clear_grid(_gems_grid)
	_clear_box(_items_box)
	_gems_heading.visible = false
	_gems_grid.visible = false
	_grid.visible = false
	_items_box.visible = false
	_footer.visible = false
	_layout_overlays()
	if on_currency:
		return
	if on_item:
		_item_image.texture = ITEM_PAGE_TEXTURES[_tab]
		_refresh_item_cards()

## Reposition every image-page overlay control from its measured
## base rect × the displayed page scale (see _page_scale). The
## builders place them at the base rects; _refresh runs right after
## _ready, so the scaled positions land before anything is shown,
## and every tab change re-applies them. The status labels sit at
## (20, 1226, 680, 28) on both image pages.
func _layout_overlays() -> void:
	_fit_page_image(_currency_image)
	_fit_page_image(_item_image)
	if _currency_overlay != null:
		_place(_currency_overlay, "OvBalancePill", OV_BALANCE_RECT)
		for tab_id in TABS:
			_place(_currency_overlay, "OvTab_" + tab_id, OV_TAB_RECTS[tab_id], true)
		for pack_id in OV_BUY_RECTS.keys():
			_place(_currency_overlay, "OvBuy_" + pack_id, OV_BUY_RECTS[pack_id], true)
		_place(_currency_overlay, "OvBack", OV_BACK_RECT, true)
		_place(_currency_overlay, "OvStatusLabel", Rect2(20, 1226, 680, 28))
	if _item_overlay != null:
		_place(_item_overlay, "OvItemBalancePill", OV_ITEM_BALANCE_RECT)
		for tab_id in TABS:
			_place(_item_overlay, "OvItemTab_" + tab_id, OV_TAB_RECTS[tab_id], true)
		_place(_item_overlay, "OvItemBack", OV_BACK_RECT, true)
		_place(_item_overlay, "OvItemStatusLabel", Rect2(20, 1226, 680, 28))

func _place(parent: Control, node_name: String, base: Rect2, grow2 := false) -> void:
	var n := parent.get_node_or_null(node_name) as Control
	if n == null:
		return
	var r := _scaled_rect(base)
	if grow2:
		r = r.grow(2)
	n.position = r.position
	n.size = r.size

## Live cards on the item image page: the same _make_card output
## as the old rows (same data, same states, same buy/equip flow),
## placed at the measured card rects so each live card fully
## covers the drawn card underneath it (see ITEM_CARD_RECTS).
## Pucks cards are horizontal (art left, text right — the drawn
## puck cards are wide); boards/strikers are vertical.
func _refresh_item_cards() -> void:
	# Clear the old cards (detach-before-free, like _clear_grid:
	# queue_free() alone leaves the name taken until end of frame).
	for c in _item_cards.get_children():
		_item_cards.remove_child(c)
		c.queue_free()
	var items: Array = ShopData.BOARDS if _tab == "boards" else (ShopData.STRIKERS if _tab == "strikers" else EquipmentData.PUCKS)
	var owned_arr: Array = Save.owned_boards if _tab == "boards" else (Save.owned_strikers if _tab == "strikers" else Save.owned_pucks)
	var equipped_id: String = Save.equipped_board if _tab == "boards" else (Save.equipped_striker if _tab == "strikers" else Save.equipped_puck)
	var rects: Array = ITEM_CARD_RECTS[_tab]
	var thumbs: Array = ITEM_THUMB_H[_tab]
	var thumb_scale := _page_scale().y
	for i in items.size():
		var item: Dictionary = items[i]
		var owned: bool = owned_arr.has(item["id"])
		var equipped: bool = equipped_id == item["id"]
		var locked := Save.level() < int(item.get("level", 1))
		var card: PanelContainer
		if _tab == "pucks":
			card = _make_puck_image_card(item, owned, equipped, locked, float(thumbs[i]) * thumb_scale)
		else:
			card = _make_card(item, owned, equipped, locked, float(thumbs[i]) * thumb_scale, int(ITEM_NAME_FONT[_tab]), int(ITEM_STATS_FONT[_tab]))
		# The rows layout forced a 216 px minimum width; the image
		# cards are narrower or wider, so drop the minimum and take
		# the measured rect exactly (scaled to the displayed page —
		# see _page_scale — so the card follows the drawn card on
		# any screen height).
		card.custom_minimum_size = Vector2.ZERO
		var r: Rect2 = _scaled_rect(rects[i])
		card.position = r.position
		card.size = r.size
		_item_cards.add_child(card)

## Empty a grid. Detach BEFORE freeing: queue_free() alone leaves
## the old card in the tree until end of frame, so a new card with
## the same "ShopCard_<id>" name would be auto-renamed to
## "@PanelContainer@N" and lose its name. Detaching frees the name
## at once; the old card itself is freed later.
func _clear_grid(grid: GridContainer) -> void:
	for c in grid.get_children():
		grid.remove_child(c)
		c.queue_free()

## Same detach-before-free for the item rows box (see _clear_grid:
## freeing a row frees its cards, and the row name is freed at once).
func _clear_box(box: VBoxContainer) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()

## Thousands separator for coin prices ("◉ 1,500", like the boss's
## page images — never a bare "1500").
static func _fmt_coins(n: int) -> String:
	var s := str(n)
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return s + out

## Rarity pill: a small rounded badge with the rarity name, in the
## rarity's own colour (EquipmentData.rarity_color — our tiers
## Classic / Rare / Elite, white text). The boss's pages show the
## pill under the name on strikers and puck sets; boards have none
## (their level shows in the price line / LOCKED button instead).
func _rarity_pill(rarity: String) -> PanelContainer:
	var pill := PanelContainer.new()
	pill.name = "RarityPill"
	var sb := StyleBoxFlat.new()
	sb.bg_color = EquipmentData.rarity_color(rarity)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	pill.add_theme_stylebox_override("panel", sb)
	pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var lab := Label.new()
	lab.name = "RarityLabel"
	lab.text = rarity.to_upper()
	lab.add_theme_font_size_override("font_size", 15)
	lab.add_theme_color_override("font_color", Color.WHITE)
	lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pill.add_child(lab)
	return pill

## Pack art (ChatGPT final shop design, 2026-12-05; art upgraded
## 2026-12-06): coin packs show the Flow 3D gold coin stack,
## gem packs the Flow 3D blue crystal cluster — generated art,
## never a copied image. One texture per kind, scaled by pack
## size (small/medium/large) like the reference.
class PackThumb:
	extends Control
	var kind := "coins" # coins | gems
	# Per-pack art cut from the boss's currency-page image 5400
	# (2026-12-06 — the image itself, not a re-creation): empty =
	# the kind default (Flow coin_stack / gem_cluster).
	var art_path := ""
	var art_height := 120.0 # set by _make_pack_card per pack size
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var art := TextureRect.new()
		art.name = "PackArt"
		if art_path != "":
			art.texture = load(art_path)
		else:
			art.texture = preload("res://art/coin_stack.png") if kind == "coins" else preload("res://art/gem_cluster.png")
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		UiKit.full_rect(art)
		add_child(art)

## One pack card: a big glyph + amount, the price line, and BUY.
## Coin packs cost gems (granted at once); gem packs cost real money
## (Play Billing — not wired yet, so BUY says so honestly).
func _make_pack_card(pack: Dictionary, kind: String) -> PanelContainer:
	var card := PanelContainer.new()
	card.name = "ShopPack_" + String(pack["id"])
	var sb := UiKit.window_panel_style(14, 2)
	sb.shadow_color = Color(0.85, 0.62, 0.20, 0.45) # Dec 16: gold inner glow, never purple
	sb.shadow_size = 10
	card.add_theme_stylebox_override("panel", sb)
	card.custom_minimum_size = Vector2(GRID_CARD_WIDTH, 0)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	card.add_child(vb)
	var thumb := PackThumb.new()
	thumb.name = "PackThumb"
	thumb.kind = kind
	# The pack's own art from the boss's image (shop_data "art");
	# set before add_child so _ready() loads it.
	if String(pack.get("art", "")) != "":
		thumb.art_path = "res://art/%s.png" % String(pack["art"])
	# Art grows with the pack, like the reference (small/medium/large).
	var art_h := 115.0
	match String(pack["id"]):
		"coins_1000", "gems_50":
			art_h = 100.0
		"coins_6000", "gems_400":
			art_h = 130.0
	thumb.art_height = art_h
	thumb.custom_minimum_size = Vector2(0, art_h)
	vb.add_child(thumb)
	var amt := Label.new()
	amt.name = "PackAmount"
	amt.text = String(pack["label"])
	amt.add_theme_font_size_override("font_size", 24)
	amt.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	amt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	amt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(amt)
	var price := Label.new()
	price.name = "PackPrice"
	price.add_theme_font_size_override("font_size", 20)
	price.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if kind == "coins":
		price.text = "◆ %d gems" % int(pack["gems"])
		price.add_theme_color_override("font_color", Color(0.0, 0.898, 1.0))
	else:
		price.text = String(pack["price"])
		price.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	vb.add_child(price)
	var btn := UiKit.gold_button("BUY", 20)
	btn.name = "PackButton"
	btn.custom_minimum_size = Vector2(0, 52)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var pid := String(pack["id"])
	if kind == "coins":
		btn.pressed.connect(func() -> void: _buy_coin_pack(pid))
	else:
		btn.pressed.connect(func() -> void: _buy_gem_pack(pid))
	vb.add_child(btn)
	return card

## Buy a coin pack with gems: spend the gems, grant the coins, once.
## Refused honestly when short — never a negative balance.
func _buy_coin_pack(id: String) -> void:
	var pack: Dictionary = ShopData.coin_pack_by_id(id)
	if not Save.spend_gems(int(pack["gems"])):
		_set_status("Not enough gems — you have ◆ %d." % Save.gems)
		return
	Save.add_coins(int(pack["coins"]))
	Save.save()
	Sfx.win()
	_set_status("Bought %s for ◆ %d gems!" % [String(pack["label"]), int(pack["gems"])])
	_refresh()

## Buy a gem pack with real money: Play Billing is not wired yet
## (needs Play Console sign-in), so it says so plainly — never a
## dead button, never a fake purchase. When billing lands, this
## opens the real Play Store purchase flow for the pack.
func _buy_gem_pack(id: String) -> void:
	var pack: Dictionary = ShopData.gem_pack_by_id(id)
	_set_status("Gem packs open soon — %s for %s is not on sale yet. Gems are earned free every day meanwhile." % [String(pack["label"]), String(pack["price"])])

func _set_status(text: String) -> void:
	if _status_label != null:
		_status_label.text = text
	if _ov_status_label != null:
		_ov_status_label.text = text
	if _item_status_label != null:
		_item_status_label.text = text

## Opaque card panel (Dec 7, render check): UiKit.WINDOW_BG is
## alpha 0.98 ("glass panel") — on the image pages the drawn
## name/price behind a live card shows faintly through that 2%
## (the pucks "Classic" name and "BUY" button ghosted through).
## Item cards sit on a page image, so their panel must be fully
## opaque; popups elsewhere keep the glass look.
static func _opaque_card_style() -> StyleBoxFlat:
	var sb := UiKit.window_panel_style(14, 2)
	var bg: Color = sb.bg_color
	bg.a = 1.0
	sb.bg_color = bg
	return sb

## One item card, per the boss's page images (2026-12-06):
##  * boards: big board art, name, price line ("FREE · Lv 1" or
##    "◉ 1,500"), action button. No description.
##  * strikers: big striker art, name, rarity pill, Force/Aim/Time
##    row, and the PRICE on the gold button itself. No description,
##    no separate price line.
##  * pucks: pair art, name, rarity pill, price line ("◉ 2,000";
##    the free set shows no price line, its button says FREE),
##    action button. No description.
## Buttons: EQUIPPED (gold — the boss's pages show it solid gold
## like BUY, never greyed) / EQUIP (gold) / BUY (gold) / LOCKED
## (dark, disabled, "LOCKED · Lv N") — the level lives on the
## LOCKED button now, never as a separate line; the green "USING"
## label is gone (the button carries the state). Tapping EQUIPPED
## just re-equips (a no-op) with a tap sound.
func _make_card(item: Dictionary, owned: bool, equipped: bool, locked: bool, thumb_h_override := -1.0, name_font_override := -1, stats_font_override := -1) -> PanelContainer:
	var card := PanelContainer.new()
	# Unique name per item (siblings cannot share a name — Godot
	# would rename the later ones "ShopCard@2" — and tests find
	# cards by this prefix).
	card.name = "ShopCard_" + String(item["id"])
	card.add_theme_stylebox_override("panel", _opaque_card_style())
	# Fixed column width: 3 × 216 + 2 × 10 gutters = 668, inside the
	# 680 root width (see the GRID_CARD_WIDTH note: the scrollbar
	# reserve eats the other 12 px).
	card.custom_minimum_size = Vector2(GRID_CARD_WIDTH, 0)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	# The strikers rects are taller than the content (see
	# ITEM_CARD_RECTS) — centre the column in the extra space so
	# the art/name/button sit mid-card like the drawing, instead
	# of bunching at the top. No-op on boards (content fills it).
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(vb)
	var thumb := ItemThumb.new()
	thumb.name = "ItemThumb"
	var thumb_h := 150.0
	if _tab == "boards":
		thumb.kind = "board"
		thumb.col_a = item.get("surface", Color(0.88, 0.71, 0.47))
		thumb.col_b = item.get("frame", Color(0.42, 0.22, 0.11))
		thumb.col_c = item.get("accent", Color(0.85, 0.16, 0.16))
		thumb.art_path = "res://art/board_%s.png" % String(item["id"])
		thumb_h = 150.0
	elif _tab == "strikers":
		thumb.kind = "striker"
		thumb.col_a = item.get("color", Color(0.95, 0.78, 0.28))
		thumb.col_b = item.get("ring", Color(0.85, 0.55, 0.15))
		thumb.art_path = "res://art/striker_%s.png" % String(item["id"])
		thumb_h = 140.0
	else: # pucks
		thumb.kind = "puck"
		thumb.art_path = "res://art/puck_%s.png" % String(item["id"])
		thumb_h = 100.0
	# Image pages: taller/shorter cards than the old rows, so the
	# art grows or shrinks to fill them (ITEM_THUMB_H) instead of
	# leaving a gap under the button or overflowing it.
	if thumb_h_override > 0.0:
		thumb_h = thumb_h_override
	thumb.custom_minimum_size = Vector2(0, thumb_h)
	thumb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_child(thumb)
	var nm := Label.new()
	nm.name = "ItemName"
	nm.text = item["name"]
	nm.add_theme_font_size_override("font_size", name_font_override if name_font_override > 0 else 22)
	nm.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(nm)
	if _tab == "strikers" or _tab == "pucks":
		vb.add_child(_rarity_pill(String(item.get("rarity", "Classic"))))
	if _tab == "strikers":
		var stats := Label.new()
		stats.name = "ItemStats"
		stats.text = "F %d • A %d • T %ds" % [int(item["force"]), int(item["aim"]), int(item["time"])]
		stats.add_theme_font_size_override("font_size", stats_font_override if stats_font_override > 0 else 15)
		stats.add_theme_color_override("font_color", UiKit.MUTED)
		stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vb.add_child(stats)
	# Price line: boards + pucks only. Strikers carry the price on
	# the button itself (the boss's strikers image). Boards show
	# "FREE · Lv N" for the free board; pucks show no line when
	# free (the button says FREE).
	if _tab != "strikers":
		var price := Label.new()
		price.name = "ItemPrice"
		price.add_theme_font_size_override("font_size", 20)
		price.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if int(item["price"]) == 0 and _tab == "boards":
			price.text = "FREE · Lv %d" % int(item.get("level", 1))
			price.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
		elif int(item["price"]) == 0:
			price.visible = false
		else:
			price.text = "◉ " + _fmt_coins(int(item["price"]))
			price.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
		vb.add_child(price)
	vb.add_child(_item_action_button(item, owned, equipped, locked))
	return card

## The action button for an item card — EQUIPPED (gold, never
## greyed: the boss's pages show it solid gold like BUY) / EQUIP /
## BUY / LOCKED (dark, disabled, level on the button) / price-on-
## button for strikers / FREE for free items. Shared by the
## vertical card and the horizontal puck image card.
func _item_action_button(item: Dictionary, owned: bool, equipped: bool, locked: bool) -> Button:
	var btn: Button
	var id := String(item["id"])
	if equipped:
		# Solid gold, NOT disabled: a disabled gold button greys
		# out, and the boss's pages show EQUIPPED gold like BUY.
		btn = UiKit.gold_button("EQUIPPED", 20)
		btn.pressed.connect(func() -> void: _equip(id))
	elif locked:
		btn = UiKit.dark_button("LOCKED · Lv %d" % int(item["level"]), 18)
		btn.disabled = true
	elif owned:
		btn = UiKit.gold_button("EQUIP", 20)
		btn.pressed.connect(func() -> void: _equip(id))
	elif _tab == "strikers":
		# Strikers: the price IS the button (the boss's image).
		if int(item["price"]) == 0:
			btn = UiKit.gold_button("FREE", 20)
		else:
			btn = UiKit.gold_button("◉ " + _fmt_coins(int(item["price"])), 20)
		btn.pressed.connect(func() -> void: _buy(id))
	elif int(item["price"]) == 0:
		btn = UiKit.gold_button("FREE", 20)
		btn.pressed.connect(func() -> void: _buy(id))
	else:
		btn = UiKit.gold_button("BUY", 20)
		btn.pressed.connect(func() -> void: _buy(id))
	btn.name = "ItemButton"
	btn.custom_minimum_size = Vector2(0, 52)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return btn

## One puck-set card on the pucks image page: the drawn cards are
## WIDE and horizontal (pair art left, name/price/button right),
## so the live card is horizontal too — art on the left, text
## column on the right — or the drawn name/price would show past
## a vertical card's edges. Same data, pill, price line and
## button as the vertical card; name/price left-aligned like the
## drawing. The content is centred vertically in the tall card.
func _make_puck_image_card(item: Dictionary, owned: bool, equipped: bool, locked: bool, thumb_size: float) -> PanelContainer:
	var card := PanelContainer.new()
	card.name = "ShopCard_" + String(item["id"])
	card.add_theme_stylebox_override("panel", _opaque_card_style())
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(hb)
	var thumb := ItemThumb.new()
	thumb.name = "ItemThumb"
	thumb.kind = "puck"
	thumb.art_path = "res://art/puck_%s.png" % String(item["id"])
	thumb.custom_minimum_size = Vector2(thumb_size, thumb_size)
	thumb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(thumb)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(vb)
	var nm := Label.new()
	nm.name = "ItemName"
	nm.text = item["name"]
	nm.add_theme_font_size_override("font_size", 22)
	nm.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(nm)
	vb.add_child(_rarity_pill(String(item.get("rarity", "Classic"))))
	var price := Label.new()
	price.name = "ItemPrice"
	# v10.8 x100: the biggest price ("◉ 1,200,000") is 104 px at 20 px,
	# which pushed the Rose card 6 px past its measured 320 px rect
	# (the VBox min width drives the card min width). 18 px fits it
	# inside the rect with room to spare and stays readable.
	price.add_theme_font_size_override("font_size", 18)
	price.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	if int(item["price"]) == 0:
		# Free set shows no price line (its button says FREE).
		price.visible = false
	else:
		price.text = "◉ " + _fmt_coins(int(item["price"]))
		price.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	vb.add_child(price)
	vb.add_child(_item_action_button(item, owned, equipped, locked))
	return card

func _buy(id: String) -> void:
	var item: Dictionary = ShopData.board_by_id(id) if _tab == "boards" else (ShopData.striker_by_id(id) if _tab == "strikers" else EquipmentData.puck_by_id(id))
	if Save.level() < int(item.get("level", 1)):
		return
	if not Save.spend_coins(int(item["price"])):
		return
	if _tab == "boards":
		Save.owned_boards.append(id)
		Save.equipped_board = id
	elif _tab == "strikers":
		Save.owned_strikers.append(id)
		Save.equipped_striker = id
	else:
		Save.owned_pucks.append(id)
		Save.equipped_puck = id
	Save.save()
	Sfx.win()
	_refresh()

func _equip(id: String) -> void:
	if _tab == "boards":
		Save.equipped_board = id
	elif _tab == "strikers":
		Save.equipped_striker = id
	else:
		Save.equipped_puck = id
	Save.save()
	Sfx.tap()
	_refresh()
