extends RefCounted

## v10 launch: OUR brand, one place. Every screen that names the
## maker uses BmsBrand.brand_label() — the text is "BMS buddhika",
## the maker of BMS Carrom — so the name is spelled the same way
## everywhere and never drifts into a copy of another game's name.
## No class_name on purpose (loaded via preload): a new global class
## would need a godot --import refresh + the clobbered-file restore
## dance, and this helper needs none of it.
## The crown art itself lives in art/logo_carrom_loading.png (the
## user's own crown + BMS CARROM logo); this helper adds the maker's
## NAME in our gold type beside/below it.

const BRAND_NAME := "BMS buddhika"
const BRAND_TITLE := "BMS CARROM"

## A centred gold "BMS buddhika" label, Baloo 2 Bold with a dark
## outline so it reads on deep red and on wood alike.
static func brand_label(font_size: int = 20) -> Label:
	var l := UiKit.muted_label(BRAND_NAME, font_size)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	return l

## True when any Label/Button in `root`'s subtree shows the brand
## name (used by the v10 launch suite for home / VS / entry /
## loading screens — the winner screen is proven by its render).
static func has_brand_text(root: Node) -> bool:
	if root == null:
		return false
	if root is Label and String((root as Label).text).contains(BRAND_NAME):
		return true
	if root is Button and String((root as Button).text).contains(BRAND_NAME):
		return true
	for c in root.get_children():
		if has_brand_text(c):
			return true
	return false
