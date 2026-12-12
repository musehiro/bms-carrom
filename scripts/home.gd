class_name HomeScreen
extends Control

## NEON ROYAL ESPORTS ARENA (2026-12-03, user-confirmed — SUPERSEDES
## the wood look and the v101 deep-red look): the home is rebuilt in
## the neon theme ChatGPT designed and the user approved — dark
## midnight-navy lounge background (art/bg_home_user.jpg, Flow),
## the gold crown + BMS + red CARROM ribbon as a real transparent
## logo node (art/logo_neon.png), neon mode colours (DISC POOL blue,
## Carrom emerald, Freestyle PURPLE, Friends blue, 2v2 RUBY RED,
## WORLD TOUR black+gold, second row dark glass), dark glass panels
## and a navy nav bar with the gold Home tab. NO function changed —
## every signal, value and flow is exactly as before; only the look.
##
## Homepage (v12 home redesign, 2026-11-30, user request — match the
## earlier home look with OUR OWN original art): wooden
## background, top bar (avatar + level star, coins + shop, settings
## gear), the big BMS CARROM crown logo flanked by the daily-bonus /
## free-coins / aim-assist / how-to-play icons, FIVE big chunky mode
## buttons right on the home (Carrom, Freestyle, Friends, 2v2,
## WORLD TOUR) — NO separate Play button step — plus SAME 2 PLAYER and
## NEARBY in a second row, the ad-ladder strip, level bar, version +
## sign out, a bottom nav (Friends / Leaderboard / Home / Equipment /
## Store), and a banner-ad slot at the very bottom.
## v8.5: the background + crown logo are the user's own home-page
## image (art/bg_home_user.jpg) — its baked-in buttons and dynamic
## text blanked out with wood cloned from the image itself, so every
## live value (coins, level, ladder progress, sign-in state) is the
## live UI, never baked paint.
## v9-home: the v8.5 clone SMEARED (parent's own eyes: flat orange
## patch right, dark smear left, y 470-900) — art/bg_home_user.jpg is
## rebuilt by tools/rebuild_home_bg.py from the same mock with crisp
## procedural planks everywhere except the crown+board, lantern and
## plants. Plus: the tile row above the modes (Free Rewards / Free
## Coins / Leaderboards, real Save data only), red count badges on
## the Friends nav tab (pending invites) and the Free Rewards tile
## (daily available + chests ready — our nav has NO Events tab to
## badge, so the count lives on the tile; see events_badge_count),
## a red "!" on the daily tile while the bonus is claimable, mode
## tiles with a main name + smaller gold sub-label (ThreeDButton
## .sub_text), and the avatar opens the profile screen.
## Deliberately OMITTED: chest slots (no such feature exists
## — never faked), level-gated modes (Arena/World Tour stay open to
## everyone as a MODE; v10-tourpass gates only the LATER World Tour
## STAGES, by tour wins + level, and says the requirement honestly
## on the locked card). The BMS Pass banner (v10-tourpass) is real:
## it opens the pass screen with live progress, never a fake.
##
## Gems (v10.4, user 2026-12-05 — like the reference video): the
## premium currency, shown as a real balance in the top bar gem pill
## (Save.gems, never invented). Deliberately OMITTED from the
## reference (no fakes): level-gated modes
## (Arena/World Tour stay open to everyone as a MODE; v10-tourpass
## gates only the LATER World Tour STAGES, by tour wins + level, and
## says the requirement honestly on the locked card). The BMS Pass
## banner (v10-tourpass) is real: it opens the pass screen with live
## progress, never a fake.
##
## v101-home (2026-12-03, user: the home buttons' LOOK — including
## the green buttons — and their colours are wrong; "can the colours
## be changed?"): YES — restyled to the reference video's home
## (screen-video-study §1 01:10 + key frame k_70), with OUR art,
## OUR names and OUR BMS buddhika branding, and NO function changed:
## deep-red + gold theme; the three hero modes stacked single-column
## (DISC POOL blue / Carrom green / Freestyle gold, video order),
## each a tall chunky 3-D button with a gold frame + gold corner
## brackets, main label + smaller yellow sub-label, gloss + 3-D lip,
## and a small tilted board illustration on its right end; the tile
## row is the video's brown/gold tiles (Free Rewards / Free Coins /
## Leaderboards / Lucky Shot, real values + real countdowns — the
## Leaderboards value stays the pinned "Match Points: N"); the top
## bar gains the video's mail button (opens the real invite box,
## badged with the real pending-invite count); the right edge gains
## the video's SPIN wheel (opens the real Lucky Shot spin) + victory
## chest (opens the real chests screen, badged with the real ready
## count); the bottom nav is a fixed deep-red bar with the gold Home
## tab + red count badges (the video's fixed nav — the nav + banner
## slot now sit OUTSIDE the scrolling content, so the nav is always
## visible while the modes scroll). The mode colours themselves are
## UNCHANGED (the v9 home-redesign suite pins them: deep green
## Carrom, rich gold Freestyle, deep blue Friends, teal 2v2,
## orange-red World Tour, deep wood local modes) — what changed is
## the buttons' size, shape, frame, gloss and art, i.e. the LOOK
## the user asked about. The user's own background art stays fully
## visible (no blur overlay anywhere — the v9 no-blur rule).

## P2-1: the game's version — ONE constant, the APK's real version
## (project.godot version/name "1.0", versionCode 2). Both footers
## (here and EntryScreen) read HomeScreen.APP_VERSION; never hardcode
## a version string in a label again.
const APP_VERSION := "1.0"

## Mode map — the single source of truth for the home buttons.
## button id -> flow id: "2p" random 1 vs 1, "bot" play with a bot,
## "friends" search / invite, "4p" 4-player doubles, "tour" World
## Tour, "same2p" same-level 1 vs 1, "nearby" nearby play.
const MODE_BUTTONS := {
	"carrom": "2p",
	"discpool": "discpool",
	"freestyle": "bot",
	"friends": "friends",
	"doubles": "4p",
	"arena": "tour",
	"same2p": "same2p",
	"nearby": "nearby",
}

## Which flow a home button id opens ("" for an unknown id).
func mode_flow(button_id: String) -> String:
	return String(MODE_BUTTONS.get(button_id, ""))

# Mode buttons — tapping one goes straight into that mode's flow
# (no Play step in between). Main wires each to the matching handler.
signal carrom_chosen
signal discpool_chosen # v10 Disc Pool: the blue main-mode tile
signal freestyle_chosen
signal friends_chosen
signal doubles_chosen
signal arena_chosen
signal same_level_chosen
signal nearby_chosen
# Bottom nav — each tab opens a real screen (Main wires them).
signal nav_friends
signal nav_leaderboard
signal nav_home
signal nav_equipment
signal nav_store
# Settings popup: achievements live here now (Main shows the Play
# Games UI, or toasts when Play Games is unavailable).
signal achievements_chosen
signal open_shop
signal open_howto
signal open_aim_assist
signal watch_ad_coins
signal watch_ad_daily
# v10-lucky: tapping the Lucky Shot tile opens the free daily spin.
signal lucky_shot_chosen
# v101-home: tapping the chest icon on the right edge opens the
# victory-chests screen (Main shows the Chests popup; same screen
# as after a win, with just_awarded=false).
signal chests_chosen
# v11 re-sign-in entry: the home screen's sign-out button. Main signs
# the player out (Accounts.sign_out clears the saved session) and
# shows the auth screen again, so a player whose saved sign-in could
# not be restored — or who wants a different Gmail — can sign in
# again. The cloud profile is untouched; signing back in with the
# same Gmail restores it.
signal sign_out_requested
## v8.2 entries (replacing the v8.1 register_requested): an anonymous
## player has nothing to sign out of — the SAVE banner + footer pill
## offer the two ways in. save_progress_requested opens Main's link
## sheet (Google attaches to the current anon user); sign_in_requested
## mounts the auth screen for a returning Google player.
signal save_progress_requested
signal sign_in_requested
# v11 coin loop: the OUT OF COINS banner offers a free bot match next to
# the ad — a broke player can play right away while earning back.
signal play_broke_bot
# v9-home: tapping the avatar opens the profile screen (Main mounts
# ProfileScreen; this screen only asks for it).
signal profile_requested
# v10-tourpass: tapping the BMS Pass banner opens the pass screen
# (Main mounts BmsPassScreen; this screen only asks for it).
signal pass_requested
# v7 invites: the invite box lives on this screen; Main owns the stake
# picker + the game-server join, so these signals hand the choice over.
signal invite_accept_chosen(invite: Dictionary)
signal invite_send_chosen(player: Dictionary)
signal group_invite_send_chosen(players: Array)

var _coins_label: Label
var _gems_label: Label # v10.4: top-bar gem pill shows the real Save.gems balance
# v8 home audit: the content scrolls (see _ready) — the root VBox
# keeps a viewport-height minimum so the hero still centres in the
# slack on tall screens.
var _scroll: ScrollContainer = null
var _root: VBoxContainer = null
var _level_label: Label
var _level_star_label: Label
var _xp_bar: ProgressBar
var _daily_button: Button
var _daily_label: Label
var _free_coins_button: Button
var _free_coins_label: Label
var _assist_button: Button
var _assist_label: Label
var _settings_button: Button
var _sign_out_button: Button
var _sign_in_button: Button # v8.2: SIGN IN — shown instead of SIGN OUT when there is no account
var _out_box: PanelContainer
var _verify_box: PanelContainer
var _verify_title: Label # v8.1: banner texts are dynamic (VERIFY GMAIL vs SAVE YOUR PROGRESS)
var _verify_body: Label
var _verify_btn: Button
var _verify_play_icon: PlayIcon = null # v10.4: play triangle on SAVE WITH GOOGLE only (reference screenshot); hidden on VERIFY GMAIL
var _ladder_box: VBoxContainer
var _nav_friends_label: Label
var _nav_friends_badge: Label = null # v9-home: red count badge, pending invites
var _mail_badge: Label = null # v101-home: red count badge on the mail button, pending invites
var _chest_badge: Label = null # v101-home: red count badge on the chest icon, ready chests
var _chest_icon: Control = null # v101-home: the code-drawn chest on the right edge
var _daily_badge: Label = null # v9-home: red "!" while the daily bonus is claimable
var _lucky_badge: Label = null # v10-lucky: red "!" while a free shot is ready
var _lucky_claimable := false # last refresh()'s LuckyShot.is_ready(), for the tick
# v9-home tile row (above the modes): value labels keyed by tile id,
# so refresh() / the 1 s countdown tick update the text in place.
var _tile_value_labels: Dictionary = {}
var _tile_rewards_badge: Label = null # v9-home: events count (daily + chests)
var _daily_claimable := false # last refresh()'s can_claim_daily(), for the tick
var _mode_buttons: Dictionary = {}
var _nav_buttons: Dictionary = {}
# v7 invite box (side panel) + friend search state.
var _invite_dim: ColorRect = null
var _invite_panel: PanelContainer = null
var _invite_content: VBoxContainer = null
var _invite_body: VBoxContainer = null
var _search_edit: LineEdit = null
var _search_results: Array = []
# v8 home audit: the last friend-search error, shown in the invite
# box so a failed search never looks like a dead tap.
var _search_error := ""
# v10-social: the last friend-request error (accept / decline /
# send), shown in the invite box the same way.
var _friends_error := ""
var _selected_4p: Dictionary = {} # player id -> {id, name, level}

func _ready() -> void:
	UiKit.full_rect(self)
	var bg := TextureRect.new()
	# NEON ROYAL (2026-12-03, user-confirmed — supersedes the wood
	# art): the background is the dark neon tournament lounge
	# (art/bg_home_user.jpg, 720x1600, Flow Nano Banana 2.1) — midnight
	# navy/purple walls, warm golden pendant lamps, golden trophies on
	# dark shelves, green plants framing the sides, neon blue/purple LED
	# strips, and the empty carrom board table in the centre. NO UI is
	# baked in: the logo is a separate TextureRect (art/logo_neon.png,
	# transparent) in the hero below, and every button, banner, nav and
	# label is live code on top. The old wood art is backed up in
	# workspace/carrom-prep/v104-backup/.
	bg.name = "HomeArt"
	bg.texture = preload("res://art/bg_home_user.jpg")
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiKit.full_rect(bg)
	add_child(bg)
	# NEON (2026-12-03): the HomeAmbient layer stays (tests pin its
	# presence + state), but it draws NOTHING on the neon home — the
	# lounge photo carries its own light, and the old wood ambience
	# (lantern flame, swaying leaves, ants) would read as dirt on the
	# navy wall. It sits above the background and below every live
	# control, and never eats taps.
	var ambient := HomeAmbient.new()
	ambient.name = "HomeAmbient"
	UiKit.full_rect(ambient)
	add_child(ambient)
	# ---- Scrollable content (v8 home audit) ----
	# The home must fit its 720x1280 design viewport, but the two
	# temporary banners (VERIFY GMAIL + OUT OF COINS) add ~310 px:
	# with both visible the bottom nav sat 64-148 px below the
	# viewport and was untappable. The content now scrolls vertically
	# instead (horizontal scrolling disabled): when everything fits
	# nothing scrolls and the layout is unchanged; when a banner
	# shows, the player scrolls a little and every tab stays
	# reachable. The root VBox keeps a minimum height of the viewport
	# (see _fit_root_height) so the hero still takes the leftover
	# height on tall screens and the logo centres in the slack
	# exactly as before. The 20/14 px margins live on the SCROLL
	# container, not the VBox: a ScrollContainer sizes its child
	# from the child's minimum size / expand flags and ignores the
	# child's anchors and offsets, so margins on the VBox would
	# silently vanish and the content would touch the screen edges.
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UiKit.full_rect(_scroll)
	_scroll.offset_left = 20
	_scroll.offset_right = -20
	# v10.5 top drop (Dec 7, boss — same 30 px as match/entry/shop):
	# the phone's top layer (status bar ~40 px) hid the top of the
	# home's top bar (avatar + coins), which started at y=14. The
	# scroll now starts at y=44, so the top bar clears it. The hero
	# (EXPAND_FILL) absorbs the 30 px on tall phones; _fit_root_height
	# below is reduced by the same 30 px so the home still fits
	# without scrolling.
	_scroll.offset_top = 44
	# v101-home: the bottom nav + banner slot are a FIXED footer
	# (the reference home's fixed bottom nav — built at the end of
	# _ready, below the scroll), so the scroll ends 202 px above the
	# viewport bottom (44 margin + 96 banner + 8 gap + 84 nav) and
	# the nav stays visible while the modes scroll.
	_scroll.offset_bottom = -202
	add_child(_scroll)
	var root := VBoxContainer.new()
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# NEON fit (2026-12-03): 7 px, not 8 — the home must fit 1600 px
	# without scrolling (see the fit note at _fit_root_height).
	root.add_theme_constant_override("separation", 7)
	_scroll.add_child(root)
	_root = root
	_fit_root_height()
	resized.connect(_fit_root_height)
	# ---- Top bar: avatar + level star, name, coins + shop, gear ----
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	root.add_child(top)
	# Avatar with a level star badge straddling its top-right corner
	# (reference top bar): the star carries the level number.
	var avatar_wrap := Control.new()
	avatar_wrap.custom_minimum_size = Vector2(64, 64)
	top.add_child(avatar_wrap)
	var avatar := PanelContainer.new()
	avatar.add_theme_stylebox_override("panel", UiKit.panel_style(Color(1.0, 0.816, 0.267), Color(1.0, 0.816, 0.267), 28, 2))
	var av_label := Label.new()
	av_label.text = Save.player_name.substr(0, 1).to_upper()
	av_label.add_theme_font_size_override("font_size", 28)
	av_label.add_theme_color_override("font_color", UiKit.DARK_TEXT)
	av_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	av_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	avatar.add_child(av_label)
	avatar.position = Vector2(0, 8)
	avatar.size = Vector2(56, 56)
	avatar_wrap.add_child(avatar)
	var star := PlayIcon.new()
	star.kind = "star"
	star.icon_color = UiKit.GOLD_LIGHT
	star.position = Vector2(32, 0)
	star.size = Vector2(32, 32)
	avatar_wrap.add_child(star)
	_level_star_label = Label.new()
	_level_star_label.add_theme_font_size_override("font_size", 14)
	_level_star_label.add_theme_color_override("font_color", UiKit.DARK_TEXT)
	_level_star_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_level_star_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_level_star_label.position = Vector2(32, 0)
	_level_star_label.size = Vector2(32, 32)
	_level_star_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	avatar_wrap.add_child(_level_star_label)
	# v9-home: tapping the avatar opens the profile screen. A
	# transparent button over the avatar wrap (added last, so it
	# takes the tap; it draws nothing, so the star stays visible).
	var avatar_btn := Button.new()
	avatar_btn.text = ""
	var avatar_empty := StyleBoxEmpty.new()
	avatar_btn.add_theme_stylebox_override("normal", avatar_empty)
	avatar_btn.add_theme_stylebox_override("hover", avatar_empty)
	avatar_btn.add_theme_stylebox_override("pressed", avatar_empty)
	avatar_btn.add_theme_stylebox_override("disabled", avatar_empty)
	avatar_btn.add_theme_stylebox_override("focus", avatar_empty)
	UiKit.full_rect(avatar_btn)
	avatar_btn.pressed.connect(func() -> void: profile_requested.emit())
	avatar_wrap.add_child(avatar_btn)
	var id_box := VBoxContainer.new()
	id_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var name_label := Label.new()
	name_label.text = Save.player_name
	name_label.add_theme_font_size_override("font_size", 24)
	name_label.add_theme_color_override("font_color", UiKit.TEXT)
	# Readability: the name + level sit over the dark lounge photo —
	# a dark shadow keeps the white/gold text readable (same pattern
	# as the match message banner).
	name_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	name_label.add_theme_constant_override("shadow_offset_x", 2)
	name_label.add_theme_constant_override("shadow_offset_y", 2)
	id_box.add_child(name_label)
	_level_label = Label.new()
	_level_label.add_theme_font_size_override("font_size", 18)
	_level_label.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	_level_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	_level_label.add_theme_constant_override("shadow_offset_x", 2)
	_level_label.add_theme_constant_override("shadow_offset_y", 2)
	id_box.add_child(_level_label)
	# v10.4: the name + level open the profile too, not just the
	# avatar — the user taps the name. The labels ignore the mouse
	# so the tap falls through to the id_box, which opens the
	# profile on release (same as a button press).
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_level_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	id_box.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
				profile_requested.emit())
	top.add_child(id_box)
	# Gems pill (v10.4, like the reference video top bar): a blue gem
	# glyph + the real balance, then a green "+" that opens the shop.
	var gems_pill := PanelContainer.new()
	var gem_style := StyleBoxFlat.new()
	gem_style.bg_color = Color(0.03, 0.08, 0.16, 0.95)
	gem_style.border_color = Color(0.086, 0.549, 1.0) # #168CFF Friends blue
	gem_style.set_border_width_all(2)
	gem_style.set_corner_radius_all(24)
	gems_pill.add_theme_stylebox_override("panel", gem_style)
	gems_pill.custom_minimum_size = Vector2(0, 52)
	top.add_child(gems_pill)
	var gems_row := HBoxContainer.new()
	gems_row.add_theme_constant_override("separation", 6)
	gems_row.alignment = BoxContainer.ALIGNMENT_CENTER
	gems_pill.add_child(gems_row)
	var gem_glyph := Label.new()
	gem_glyph.text = "◆"
	gem_glyph.add_theme_font_size_override("font_size", 22)
	gem_glyph.add_theme_color_override("font_color", Color(0.0, 0.898, 1.0)) # #00E5FF cyan
	gems_row.add_child(gem_glyph)
	_gems_label = Label.new()
	_gems_label.add_theme_font_size_override("font_size", 24)
	_gems_label.add_theme_color_override("font_color", Color(0.0, 0.898, 1.0))
	gems_row.add_child(_gems_label)
	var gems_plus := UiKit.green_button("+", 30)
	gems_plus.custom_minimum_size = Vector2(52, 52)
	gems_plus.pressed.connect(func() -> void: open_shop.emit())
	top.add_child(gems_plus)
	# Coins pill: a coin glyph + the real balance, then a green "+"
	# that opens the shop (reference top bar).
	var coins_pill := PanelContainer.new()
	var pill_style := StyleBoxFlat.new()
	pill_style.bg_color = Color(0.12, 0.07, 0.03, 0.95)
	pill_style.border_color = UiKit.GOLD
	pill_style.set_border_width_all(2)
	pill_style.set_corner_radius_all(24)
	coins_pill.add_theme_stylebox_override("panel", pill_style)
	coins_pill.custom_minimum_size = Vector2(0, 52)
	top.add_child(coins_pill)
	var coins_row := HBoxContainer.new()
	coins_row.add_theme_constant_override("separation", 6)
	coins_row.alignment = BoxContainer.ALIGNMENT_CENTER
	coins_pill.add_child(coins_row)
	var coin_glyph := Label.new()
	coin_glyph.text = "◉"
	coin_glyph.add_theme_font_size_override("font_size", 22)
	coin_glyph.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	coins_row.add_child(coin_glyph)
	_coins_label = Label.new()
	_coins_label.add_theme_font_size_override("font_size", 24)
	_coins_label.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	coins_row.add_child(_coins_label)
	var coins_plus := UiKit.green_button("+", 30)
	coins_plus.custom_minimum_size = Vector2(52, 52)
	coins_plus.pressed.connect(func() -> void: open_shop.emit())
	top.add_child(coins_plus)
	# v101-home: the reference top bar's mail button — opens the
	# invite box (the real inbox: incoming invites + friend
	# requests live there), badged with the real pending-invite
	# count, hidden at zero like the Friends tab badge.
	var mail_button := UiKit.dark_button("", 24)
	mail_button.custom_minimum_size = Vector2(52, 52)
	_attach_icon(mail_button, "mail", 0, 30.0)
	mail_button.pressed.connect(_on_mail_pressed)
	top.add_child(mail_button)
	_mail_badge = _count_badge(mail_button, 26.0)
	# Settings gear — sound, how to play and achievements live in the
	# popup now; the top bar keeps only the gear.
	_settings_button = UiKit.dark_button("", 24)
	_settings_button.custom_minimum_size = Vector2(52, 52)
	_attach_icon(_settings_button, "gear", 0, 30.0)
	_settings_button.pressed.connect(_open_settings_popup)
	top.add_child(_settings_button)
	Friends.invites_changed.connect(_on_invites_changed)
	# v10-social: friend requests / friends list changed — the same
	# refresh rebuilds the Friends tab (badge + invite-box lists).
	Friends.friends_changed.connect(_on_invites_changed)
	# ---- Verify-Gmail banner (v7, only until the Gmail is proven) ----
	# An unverified account has no cloud profile yet — if the player
	# deletes the app now, there is nothing to restore. The banner
	# stays until verification so the protection is not forgotten.
	# v8.2: the same banner covers the ANONYMOUS case (a guest has the
	# same exposure — progress only on this phone): title / body /
	# button switch to SAVE YOUR PROGRESS and the button emits
	# save_progress_requested instead of opening the verify popup
	# (see refresh()).
	_verify_box = PanelContainer.new()
	_verify_box.add_theme_stylebox_override("panel", UiKit.panel_style(UiKit.PANEL, UiKit.GOLD, 14, 2)) # NEON: dark glass + gold (was brown-gold)
	root.add_child(_verify_box)
	var ver_v := VBoxContainer.new()
	ver_v.add_theme_constant_override("separation", 4)
	_verify_box.add_child(ver_v)
	var ver_title := UiKit.body_label("VERIFY YOUR GMAIL", 22)
	ver_title.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	ver_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ver_v.add_child(ver_title)
	_verify_title = ver_title
	var ver_body := UiKit.body_label("Your coins and level are only saved on this phone until your Gmail is verified — verify now so they come back if you reinstall.", 17)
	ver_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ver_v.add_child(ver_body)
	_verify_body = ver_body
	var ver_btn := UiKit.gold_button("VERIFY GMAIL", 22)
	# Dec 7 (boss): thin long buttons -> the Disc Pool size, 420x96 centred.
	ver_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ver_btn.custom_minimum_size = Vector2(420, 96)
	ver_btn.pressed.connect(_on_verify_button_pressed)
	ver_v.add_child(ver_btn)
	_verify_btn = ver_btn
	# v10.4 home (reference screenshot): a play triangle left of the
	# SAVE WITH GOOGLE label. The gold button keeps dark text, so the
	# triangle is dark too; it shows only in the SAVE state (refresh()
	# toggles it — VERIFY GMAIL has no icon).
	_verify_play_icon = _attach_icon(ver_btn, "play", -1, 30.0, UiKit.DARK_TEXT)
	# ---- OUT OF COINS banner (only at zero — points at the ad ladder) ----
	_out_box = PanelContainer.new()
	_out_box.add_theme_stylebox_override("panel", UiKit.panel_style(Color(0.45, 0.14, 0.12, 0.97), Color(0.95, 0.35, 0.25), 16, 2))
	root.add_child(_out_box)
	var out_v := VBoxContainer.new()
	out_v.add_theme_constant_override("separation", 4)
	_out_box.add_child(out_v)
	var out_title := UiKit.body_label("OUT OF COINS!", 24)
	out_title.add_theme_color_override("font_color", Color(1.0, 0.55, 0.45))
	out_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	out_v.add_child(out_title)
	var out_body := UiKit.body_label("Watch an ad to earn coins and play again.", 18)
	out_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	out_v.add_child(out_body)
	var out_ad := UiKit.gold_button("WATCH AD — EARN COINS", 22)
	# Dec 7 (boss): thin long buttons -> the Disc Pool size, 420x96 centred.
	out_ad.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	out_ad.custom_minimum_size = Vector2(420, 96)
	out_ad.pressed.connect(func() -> void: watch_ad_coins.emit())
	out_v.add_child(out_ad)
	# v11 coin loop: broke-state entry point — free bot match, same
	# banner as the ad, so the player is never stuck with one option.
	var out_bot := UiKit.dark_button("PLAY vs BOT — FREE", 22)
	# Dec 7 (boss): thin long buttons -> the Disc Pool size, 420x96 centred.
	out_bot.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	out_bot.custom_minimum_size = Vector2(420, 96)
	out_bot.pressed.connect(func() -> void: play_broke_bot.emit())
	out_v.add_child(out_bot)
	# ---- Hero: crown logo flanked by the reward / help icons ----
	# The reference home has the big logo in the centre with icon
	# buttons down both sides — gift + watch-ad on the left, aim
	# assist + how to play on the right.
	# NEON ROYAL (2026-12-03): the logo is a REAL node again — the
	# Flow logo (gold crown + BMS + red CARROM ribbon, transparent
	# PNG) in a 506x350 wrap, drawn at 380x350. It is NOT baked into
	# the background (the v8.5 baked board is gone with the wood art),
	# so the crown can never hide behind a banner. The code-drawn
	# PlayLogo + HomeLogoBoard are still not on this screen — keeping
	# them would double the logo — but the classes stay: PlayLogo is
	# still used by the play menu, and HomeLogoBoard's geometry is
	# still pinned by the test runner's pure checks.
	# The wrap stays mouse-transparent so taps pass through to
	# nothing — the side icon columns are the only live controls in
	# the hero row.
	# The hero takes leftover height on tall screens, so the logo
	# centres in the slack instead of leaving empty space below.
	var hero := HBoxContainer.new()
	hero.add_theme_constant_override("separation", 10)
	hero.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(hero)
	var left_col := VBoxContainer.new()
	left_col.add_theme_constant_override("separation", 8)
	left_col.alignment = BoxContainer.ALIGNMENT_CENTER
	hero.add_child(left_col)
	_daily_button = _icon_tile("calendar", UiKit.TILE_GOLD, UiKit.DARK_TEXT)
	_daily_button.pressed.connect(func() -> void: watch_ad_daily.emit())
	left_col.add_child(_daily_button)
	# v9-home: a red "!" on the daily tile while the bonus is ready
	# to claim — the player sees at a glance that a reward waits.
	_daily_badge = _count_badge(_daily_button, 26.0)
	_daily_badge.text = "!"
	_daily_badge.add_theme_font_size_override("font_size", 17)
	_daily_label = _side_label()
	left_col.add_child(_daily_label)
	_free_coins_button = _icon_tile("film", UiKit.TILE_PURPLE, Color.WHITE)
	_free_coins_button.pressed.connect(func() -> void: watch_ad_coins.emit())
	left_col.add_child(_free_coins_button)
	_free_coins_label = _side_label()
	left_col.add_child(_free_coins_label)
	var logo_center := CenterContainer.new()
	logo_center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	logo_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hero.add_child(logo_center)
	var logo_wrap := Control.new()
	# NEON ROYAL (2026-12-03): the logo is a REAL node now, not baked
	# into the background — the Flow logo (gold crown + BMS + red
	# CARROM ribbon, transparent PNG, 790x728) sits in this wrap, so
	# the crown can never hide behind a banner again (the v10.4 crown
	# bug was the baked board). The wrap is 506x320: the logo draws at
	# 347x320 (its own aspect), centred. The hero keeps its height so
	# nothing below moves. (320, not 350: the home must fit 1600 px
	# without scrolling — see the fit note at _fit_root_height.)
	logo_wrap.custom_minimum_size = Vector2(506, 320)
	logo_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	logo_center.add_child(logo_wrap)
	var logo_tex := TextureRect.new()
	logo_tex.name = "NeonLogo"
	logo_tex.texture = preload("res://art/logo_neon.png")
	logo_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	logo_tex.anchor_left = 0.5
	logo_tex.anchor_right = 0.5
	logo_tex.anchor_top = 0.5
	logo_tex.anchor_bottom = 0.5
	logo_tex.offset_left = -173.5
	logo_tex.offset_right = 173.5
	logo_tex.offset_top = -160.0
	logo_tex.offset_bottom = 160.0
	logo_wrap.add_child(logo_tex)
	var right_col := VBoxContainer.new()
	right_col.add_theme_constant_override("separation", 8)
	right_col.alignment = BoxContainer.ALIGNMENT_CENTER
	hero.add_child(right_col)
	_assist_button = _icon_tile("target", UiKit.TILE_GOLD, UiKit.DARK_TEXT)
	_assist_button.pressed.connect(func() -> void: open_aim_assist.emit())
	right_col.add_child(_assist_button)
	_assist_label = _side_label()
	right_col.add_child(_assist_label)
	var howto_btn := _icon_tile("help", UiKit.TILE_BLUE, Color.WHITE)
	howto_btn.pressed.connect(func() -> void: open_howto.emit())
	right_col.add_child(howto_btn)
	var howto_label := _side_label()
	howto_label.text = "HOW TO"
	right_col.add_child(howto_label)
	# ---- Tile row above the modes (v9-home, reference look, our real
	# data only — no fake countdowns, no fake rewards) ----
	# Free Rewards: the daily bonus state — "Collect now! +N" while
	# claimable, else a REAL countdown to the next daily (midnight
	# local, ticked once a second below). Free Coins: the ad-ladder
	# next tier + ads remaining, from Save. Leaderboards: the lifetime
	# match-points total; tapping opens the Play Games leaderboard
	# via the existing nav_leaderboard signal (Main toasts when Play
	# Games is unavailable — never a dead button). The Free Rewards
	# tile also carries the events count badge (see
	# events_badge_count): our bottom nav has no Events tab, so the
	# count lives here, on the reference's own Free Rewards tile.
	var tiles := HBoxContainer.new()
	tiles.add_theme_constant_override("separation", 12)
	root.add_child(tiles)
	# NEON: the reference tile row is dark glass tiles with a small
	# icon, white title and yellow live value — the values and signals
	# are exactly the same.
	var tile_rewards := _info_tile(tiles, "rewards", "Free Rewards", UiKit.TILE_WOOD, "gift")
	tile_rewards.pressed.connect(func() -> void: watch_ad_daily.emit())
	_tile_rewards_badge = _count_badge(tile_rewards, 28.0)
	var tile_coins := _info_tile(tiles, "coins", "Free Coins", UiKit.TILE_WOOD, "coin")
	tile_coins.pressed.connect(func() -> void: watch_ad_coins.emit())
	var tile_leader := _info_tile(tiles, "leader", "Leaderboards", UiKit.TILE_WOOD, "trophy")
	tile_leader.pressed.connect(func() -> void: nav_leaderboard.emit())
	# v10-lucky: fourth tile — the free daily spin. "Free Shot Ready"
	# while claimable (with a red "!" badge), else a real countdown
	# to the next shot. Tapping opens the Lucky Shot wheel.
	var tile_lucky := _info_tile(tiles, "lucky", "Lucky Shot", UiKit.TILE_WOOD, "target")
	tile_lucky.pressed.connect(func() -> void: lucky_shot_chosen.emit())
	_lucky_badge = _count_badge(tile_lucky, 28.0)
	_lucky_badge.text = "!"
	_lucky_badge.add_theme_font_size_override("font_size", 17)
	# ---- BMS Pass banner (v10-tourpass, below the tile row) ----
	# Our own FREE rewards track: the value line is the live progress
	# to the next milestone + the real days left in the season (from
	# BmsPass — never a fake countdown). Tapping opens the pass
	# screen. The text never says "chest" here (the home tests forbid
	# "CHEST" on this screen) — the pass screen itself names the
	# chest rewards.
	var tile_pass := _info_tile(root, "pass", "BMS PASS — FREE rewards", UiKit.TILE_PURPLE, "star")
	tile_pass.custom_minimum_size = Vector2(0, 84)
	tile_pass.pressed.connect(func() -> void: pass_requested.emit())
	# ---- Mode buttons — the modes, right on the home (v101-home) ----
	# No Play step: each button goes straight into its flow (Main
	# wires the signals). The reference home stacks its three modes
	# single-column, biggest first — so do ours: DISC POOL (blue,
	# the main mode) / Carrom (green) / Freestyle (gold), tall
	# chunky buttons with a tilted mini board on the right end, in
	# that order. The second row holds the modes that don't fit the
	# three (Friends, 2v2, World Tour, same-level 1 vs 1, nearby).
	var heroes := HBoxContainer.new()
	heroes.add_theme_constant_override("separation", 12)
	root.add_child(heroes)
	var hero_col := VBoxContainer.new()
	hero_col.add_theme_constant_override("separation", 10)
	hero_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heroes.add_child(hero_col)
	# v9-home: main name + smaller gold sub-label (ThreeDButton
	# .sub_text, reference button style) — the descriptor is no
	# longer a second line of the main label.
	# v10 Disc Pool: the blue main-mode tile — pot all your pucks,
	# no queen. No edge icons: the mini board owns the right end.
	hero_col.add_child(_mode_tile("discpool", "DISC POOL", "Pick all your pucks", UiKit.TILE_BLUE, "", "", 28, false, Color.WHITE, 100, "discpool"))
	hero_col.add_child(_mode_tile("carrom", "Carrom", "1 vs 1 — online", UiKit.TILE_GREEN, "", "", 28, false, Color.WHITE, 100, "carrom"))
	hero_col.add_child(_mode_tile("freestyle", "Freestyle", "Play with a bot", UiKit.TILE_PURPLE, "", "", 28, false, Color.WHITE, 100, "freestyle"))
	# v101-home: the reference home's right edge — SPIN wheel +
	# victory chest, stacked beside the heroes. SPIN opens the real
	# Lucky Shot spin; the chest opens the real chests screen and
	# carries the real ready-chest count (hidden at zero).
	var rail := VBoxContainer.new()
	rail.add_theme_constant_override("separation", 10)
	rail.alignment = BoxContainer.ALIGNMENT_CENTER
	heroes.add_child(rail)
	var spin_btn := UiKit.red_button("", 20)
	spin_btn.custom_minimum_size = Vector2(84, 84)
	_attach_icon(spin_btn, "wheel", 0, 56.0)
	spin_btn.pressed.connect(func() -> void: lucky_shot_chosen.emit())
	rail.add_child(spin_btn)
	var spin_label := Label.new()
	spin_label.text = "SPIN"
	spin_label.add_theme_font_override("font", ThreeDButton.DISPLAY_FONT)
	spin_label.add_theme_font_size_override("font_size", 17)
	spin_label.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	spin_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	spin_label.add_theme_constant_override("shadow_offset_x", 1)
	spin_label.add_theme_constant_override("shadow_offset_y", 1)
	spin_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rail.add_child(spin_label)
	var chest_btn := UiKit.tile_button("", 20, UiKit.TILE_WOOD)
	chest_btn.pill = true
	chest_btn.custom_minimum_size = Vector2(84, 84)
	_chest_icon = Chests.ChestIcon.new()
	_attach_center_control(chest_btn, _chest_icon, 60.0)
	chest_btn.pressed.connect(func() -> void: chests_chosen.emit())
	rail.add_child(chest_btn)
	_chest_badge = _count_badge(chest_btn, 26.0)
	var mode_row2 := HBoxContainer.new()
	mode_row2.add_theme_constant_override("separation", 12)
	root.add_child(mode_row2)
	mode_row2.add_child(_mode_tile("friends", "Friends", "Invite & play", UiKit.TILE_TEAL, "group", ""))
	mode_row2.add_child(_mode_tile("doubles", "2v2", "Doubles — online", UiKit.TILE_RED, "people", "group"))
	var mode_row3 := HBoxContainer.new()
	mode_row3.add_theme_constant_override("separation", 12)
	mode_row3.alignment = BoxContainer.ALIGNMENT_CENTER
	root.add_child(mode_row3)
	var arena := _mode_tile("arena", "WORLD TOUR", "Press to play now", UiKit.TILE_WOOD, "trophy", "")
	arena.custom_minimum_size = Vector2(380, 96)
	arena.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	# NEON: WORLD TOUR is black+gold in the reference (dark glass face,
	# gold frame, GOLD title) — the tile_button default is white text,
	# so re-set the colours with a gold label (set_colors redraws).
	if arena is ThreeDButton:
		(arena as ThreeDButton).set_colors(UiKit.TILE_WOOD["top"], UiKit.TILE_WOOD["bottom"], UiKit.TILE_WOOD["lip"], UiKit.GOLD)
	mode_row3.add_child(arena)
	# ---- Second row: same-level + nearby (dark glass, not cream —
	# user 2026-11-30: the cream pills were too light; white text
	# + gold star on the dark glass now) ----
	var mode_row4 := HBoxContainer.new()
	mode_row4.add_theme_constant_override("separation", 12)
	root.add_child(mode_row4)
	mode_row4.add_child(_mode_tile("same2p", "SAME 2 PLAYER", "Same level only", UiKit.TILE_WOOD, "", "star", 22, false, Color.WHITE))
	mode_row4.add_child(_mode_tile("nearby", "NEARBY", "Play nearby", UiKit.TILE_WOOD, "wifi", "", 22, false, Color.WHITE))
	# ---- Ad-ladder strip (visible tiers, current one highlighted) ----
	# The daily bonus + free coins used to share a row here; they now
	# live as icon tiles flanking the logo (hero row above).
	var ladder_panel := PanelContainer.new()
	ladder_panel.add_theme_stylebox_override("panel", UiKit.panel_style(UiKit.PANEL, UiKit.GOLD, 14, 1))
	root.add_child(ladder_panel)
	_ladder_box = VBoxContainer.new()
	_ladder_box.add_theme_constant_override("separation", 6)
	ladder_panel.add_child(_ladder_box)
	# ---- Level bar + version + sign out ----
	_xp_bar = ProgressBar.new()
	_xp_bar.min_value = 0
	_xp_bar.max_value = Save.XP_PER_LEVEL
	_xp_bar.show_percentage = false
	_xp_bar.custom_minimum_size = Vector2(0, 14)
	var bg_style := StyleBoxFlat.new()
	bg_style.bg_color = Color(0.106, 0.153, 0.259, 0.9) # NEON #1B2742 (was teal)
	bg_style.set_corner_radius_all(7)
	_xp_bar.add_theme_stylebox_override("background", bg_style)
	var fill := StyleBoxFlat.new()
	fill.bg_color = UiKit.GOLD
	fill.set_corner_radius_all(7)
	_xp_bar.add_theme_stylebox_override("fill", fill)
	root.add_child(_xp_bar)
	# v11 re-sign-in entry: one small dark pill beside the version
	# line, at the very bottom — visible but out of the way of PLAY.
	var ver_row := HBoxContainer.new()
	ver_row.add_theme_constant_override("separation", 12)
	root.add_child(ver_row)
	var ver := UiKit.muted_label("BMS Carrom " + APP_VERSION + "  •  Free to play  •  by BMS buddhika", 15)
	ver.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ver_row.add_child(ver)
	_sign_out_button = UiKit.dark_button("SIGN OUT", 16)
	_sign_out_button.custom_minimum_size = Vector2(110, 36)
	_sign_out_button.pressed.connect(_on_sign_out_pressed)
	ver_row.add_child(_sign_out_button)
	# v8.2: the same slot says SIGN IN when there is no account — an
	# anonymous player has nothing to sign out of, and this is the
	# way back to the auth screen for a returning Google player.
	# refresh() picks which pill shows.
	_sign_in_button = UiKit.gold_button("SIGN IN", 16)
	_sign_in_button.custom_minimum_size = Vector2(190, 36)
	_sign_in_button.pressed.connect(func() -> void: sign_in_requested.emit())
	ver_row.add_child(_sign_in_button)
	# ---- Fixed footer: banner slot + bottom nav (v101-home) ----
	# The reference home's nav is a FIXED bottom bar, not scrolled
	# content — so the banner slot + nav live outside the scroll,
	# anchored to the bottom of the screen (the scroll's -202 bottom
	# offset above reserves exactly this space: 14 margin + 96
	# banner + 8 gap + 84 nav). The nav sits on a deep-red bar with
	# the Home tab in solid gold, like the reference.
	var footer := VBoxContainer.new()
	footer.add_theme_constant_override("separation", 8)
	footer.anchor_left = 0.0
	footer.anchor_right = 1.0
	footer.anchor_top = 1.0
	footer.anchor_bottom = 1.0
	footer.offset_left = 20
	footer.offset_right = -20
	footer.offset_top = -202
	footer.offset_bottom = -14
	add_child(footer)
	# ---- Banner-ad slot (bottom; the native banner covers it on Android) ----
	var banner_slot := PanelContainer.new()
	banner_slot.add_theme_stylebox_override("panel", UiKit.panel_style(UiKit.PANEL, Color(1.0, 0.788, 0.290, 0.4), 10, 1))
	banner_slot.custom_minimum_size = Vector2(0, 96)
	banner_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer.add_child(banner_slot)
	var banner_v := VBoxContainer.new()
	banner_v.add_theme_constant_override("separation", 0)
	banner_slot.add_child(banner_v)
	var ad_tag := UiKit.muted_label("AD", 14)
	banner_v.add_child(ad_tag)
	var ad_sub := UiKit.muted_label("Sponsored", 15)
	banner_v.add_child(ad_sub)
	# ---- Bottom nav (reference home screen) ----
	# Friends opens the invite box; Leaderboard opens the Play Games
	# leaderboard (Main toasts when Play Games is unavailable — never
	# a dead button); Home refreshes this screen; Equipment opens the
	# shop at the boards tab; Store opens the shop at the strikers
	# tab. One shop screen serves both — the two tabs land on its two
	# sections. (The centre Home tab is solid gold, not raised: the
	# HBox gives every tab the same height.)
	var nav_bar := PanelContainer.new()
	var nav_bar_style := StyleBoxFlat.new()
	nav_bar_style.bg_color = Color(0.063, 0.094, 0.169, 0.97) # NEON #10182B (was deep-red)
	nav_bar_style.border_color = Color(1.0, 0.788, 0.290, 0.6) # NEON gold #FFC94A
	nav_bar_style.set_border_width_all(1)
	nav_bar_style.set_corner_radius_all(16)
	nav_bar_style.content_margin_left = 4
	nav_bar_style.content_margin_right = 4
	nav_bar_style.content_margin_top = 4
	nav_bar_style.content_margin_bottom = 4
	nav_bar.add_theme_stylebox_override("panel", nav_bar_style)
	footer.add_child(nav_bar)
	var nav := HBoxContainer.new()
	nav.add_theme_constant_override("separation", 6)
	nav_bar.add_child(nav)
	var tab_friends := _nav_tab("friends", "Friends", "people", Color.WHITE, UiKit.TEXT, false)
	tab_friends.pressed.connect(func() -> void: nav_friends.emit())
	nav.add_child(tab_friends)
	# v9-home: red count badge on the Friends tab — pending invites
	# only, real count, hidden at zero (never a "0").
	_nav_friends_badge = _count_badge(tab_friends, 28.0)
	var tab_leaderboard := _nav_tab("leaderboard", "Leaderboard", "trophy", Color.WHITE, UiKit.TEXT, false)
	tab_leaderboard.pressed.connect(func() -> void: nav_leaderboard.emit())
	nav.add_child(tab_leaderboard)
	var tab_home := _nav_tab("home", "Home", "home", UiKit.DARK_TEXT, UiKit.DARK_TEXT, true)
	tab_home.pressed.connect(func() -> void: nav_home.emit())
	nav.add_child(tab_home)
	var tab_equipment := _nav_tab("equipment", "Equipment", "striker", Color.WHITE, UiKit.TEXT, false)
	tab_equipment.pressed.connect(func() -> void: nav_equipment.emit())
	nav.add_child(tab_equipment)
	var tab_store := _nav_tab("store", "Store", "cart", Color.WHITE, UiKit.TEXT, false)
	tab_store.pressed.connect(func() -> void: nav_store.emit())
	nav.add_child(tab_store)
	# v9-home: tick the Free Rewards countdown once a second. The
	# tick only rewrites that one label (never a full refresh, which
	# rebuilds the ladder) — unless the day rolled over, in which
	# case the daily claimability flipped and a full refresh is due.
	var tick := Timer.new()
	tick.wait_time = 1.0
	tick.autostart = true
	tick.timeout.connect(_on_countdown_tick)
	add_child(tick)
	refresh()

## v8 home audit: the root VBox is at least as tall as the viewport
## (minus its own offsets), so on tall screens the hero still grows
## into the slack instead of leaving a dead band at the bottom — and
## when the banners push the content taller, the ScrollContainer
## takes over instead of clipping the nav.
func _fit_root_height() -> void:
	if _root == null:
		return
	var vp := get_viewport()
	if vp == null:
		return
	# v101-home: the scroll viewport is the window minus the 44 px
	# top margin and the 202 px fixed footer (see _ready), so the
	# root minimum is the viewport minus 246 — the hero still grows
	# into the slack on tall screens, and when the banners push the
	# content taller the ScrollContainer takes over.
	# NEON fit (2026-12-03): the linked home (no SAVE banner) must fit
	# 1384 px without scrolling, like the reference — the first neon
	# render overflowed by 71 px (XP bar + version row below the
	# fold). The budget is held by: logo wrap 320 (not 350), hero
	# modes 100 (not 108), mode rows 90 (not 96), root separation 7
	# (not 8). If a future change pushes the content past 1384, the
	# home scrolls — re-check the render, don't just accept it.
	_root.custom_minimum_size = Vector2(0, maxf(0.0, vp.get_visible_rect().size.y - 246.0))

func refresh() -> void:
	# v10-tourpass: a new month resets the pass claims (BmsPass does
	# the rollover; no-op when the season is already current).
	BmsPass.ensure_season()
	_coins_label.text = _fmt(Save.coins)
	_gems_label.text = _fmt(Save.gems)
	_level_label.text = "Lv %d · %s" % [Save.level(), Save.rank_name()]
	_level_star_label.text = str(Save.level())
	_xp_bar.value = Save.xp_into_level()
	_xp_bar.max_value = Save.XP_PER_LEVEL
	var pending := Friends.pending_total_count()
	_nav_friends_label.text = "Friends (%d)" % pending if pending > 0 else "Friends"
	# v9-home: the Friends tab badge carries the same real count —
	# hidden at zero, never a "0".
	if _nav_friends_badge != null:
		_nav_friends_badge.text = str(pending)
		_nav_friends_badge.visible = pending > 0
	# v101-home: the mail button carries the same real count.
	if _mail_badge != null:
		_mail_badge.text = str(pending)
		_mail_badge.visible = pending > 0
	# v9-home: the daily "!" shows exactly while the bonus is ready
	# to claim (the tile itself is hidden otherwise).
	_daily_claimable = Save.can_claim_daily()
	if _daily_badge != null:
		_daily_badge.visible = _daily_claimable
	# v10-lucky: the Lucky Shot "!" shows exactly while a free shot
	# is ready (the tile value + badge update in _update_tile_values).
	_lucky_claimable = LuckyShot.is_ready()
	_update_tile_values()
	# v8.2: the banner stays the VERIFY GMAIL banner for an unverified
	# account (v8 logic) — and becomes the SAVE YOUR PROGRESS banner
	# for an anonymous guest: the same exposure (progress only on
	# this phone), the same slot, the link sheet behind the button.
	# A player with NO identity at all (offline, never signed in)
	# sees no banner — the footer SIGN IN pill is the entry point.
	if Supabase.configured and Accounts.has_account() and not Accounts.is_verified():
		_verify_title.text = "VERIFY YOUR GMAIL"
		_verify_body.text = "Your coins and level are only saved on this phone until your Gmail is verified — verify now so they come back if you reinstall."
		_verify_btn.text = "VERIFY GMAIL"
		_verify_box.visible = true
	elif Accounts.is_anonymous():
		_verify_title.text = "SAVE YOUR PROGRESS"
		_verify_body.text = "Your coins and level are only saved on this phone — link Google once and they come back even if you delete the app."
		_verify_btn.text = "SAVE WITH GOOGLE"
		_verify_box.visible = true
	else:
		_verify_box.visible = false
	# v10.4: the play triangle shows only on SAVE WITH GOOGLE.
	if _verify_play_icon != null:
		_verify_play_icon.visible = _verify_box.visible and _verify_btn.text == "SAVE WITH GOOGLE"
	# v8.2: footer pill follows the account — SIGN IN with no
	# account, SIGN OUT with one. Never both, never neither. An
	# anonymous guest never sees SIGN OUT (there is nothing to sign
	# out of — the anon identity IS the player).
	_sign_in_button.visible = not Accounts.has_account()
	_sign_out_button.visible = Accounts.has_account()
	_out_box.visible = Save.coins == 0
	if Save.can_claim_daily():
		_daily_button.visible = true
		_daily_label.visible = true
		_daily_label.text = "DAILY %s" % Save.daily_bonus_text()
	else:
		_daily_button.visible = false
		_daily_label.visible = false
	if Save.ad_cap_reached():
		_free_coins_label.text = "FREE COINS\ncap reached"
		_free_coins_button.disabled = true
	else:
		# The label states the deal exactly: the coins the tier pays
		# and how many ads it takes (2 for the first tier, then 3, 4,
		# 5, 6). While a tier is part-watched it shows the ads left.
		# Look pass (v10.1): the second line used to read "+150 ·
		# Watch 2 ads", which wrapped mid-phrase in the ~77 px side
		# column. "+150 · 2 ads" states the same deal on one line.
		# The first line names the tile (the auth-flow ladder test
		# finds it by "FREE COINS" — the tile is an icon + caption,
		# not a text button, since the redesign).
		# v10.8 x100: the amount is now 15,000+ so the full number
		# ("+40000 · 6 ads") is 81 px at 12 px — over the 80 px the
		# side column allows. The compact "15k" form fits and reads
		# the same at a glance.
		var amount := Save.ad_claim_amount()
		var remaining := Save.ad_ads_remaining()
		_free_coins_label.text = "FREE COINS\n+%s · %d %s" % [_compact_coins(amount), remaining, "ad" if remaining == 1 else "ads"]
		_free_coins_button.disabled = false
	if Save.aim_assist_active():
		var left := Save.aim_assist_remaining_sec()
		_assist_label.text = "AIM %02d:%02d" % [left / 60, left % 60]
	else:
		_assist_label.text = "AIM-ASSIST"
	_build_ladder()
	if _invite_panel != null:
		_refresh_invite_box()

## v9-home: the tile row's live values, from real Save state only.
## Free Rewards: "Collect now! +N" while claimable, else a real
## countdown to the next daily (midnight local). Free Coins: the
## ad-ladder next tier + ads remaining. Leaderboards: the lifetime
## match-points total. The events badge on the Free Rewards tile
## carries events_badge_count() (hidden at zero).
func _update_tile_values() -> void:
	var rewards_label: Label = _tile_value_labels.get("rewards")
	if rewards_label != null:
		if Save.can_claim_daily():
			rewards_label.text = "Collect now! %s" % Save.daily_bonus_text()
		else:
			rewards_label.text = "Next in %s" % format_countdown(seconds_until_next_daily(Time.get_datetime_dict_from_system()))
	var coins_label: Label = _tile_value_labels.get("coins")
	if coins_label != null:
		if Save.ad_cap_reached():
			coins_label.text = "Cap reached"
		else:
			var remaining := Save.ad_ads_remaining()
			coins_label.text = "+%d · %d %s left" % [Save.ad_claim_amount(), remaining, "ad" if remaining == 1 else "ads"]
	var leader_label: Label = _tile_value_labels.get("leader")
	if leader_label != null:
		leader_label.text = "Match Points: %d" % Save.match_points
	# v10-tourpass: the BMS Pass banner value — live progress to the
	# next milestone + real days left in the season.
	var pass_label: Label = _tile_value_labels.get("pass")
	if pass_label != null:
		pass_label.text = BmsPass.banner_text(Save.matches_won, Save.bms_pass_claimed)
	# v10-lucky: "Free Shot Ready" while claimable, else a real
	# countdown to the next shot; the red "!" mirrors the state.
	var lucky_label: Label = _tile_value_labels.get("lucky")
	if lucky_label != null:
		if LuckyShot.is_ready():
			lucky_label.text = "Free Shot Ready"
		else:
			lucky_label.text = "Next in %s" % LuckyShot.format_countdown(LuckyShot.seconds_left())
	if _lucky_badge != null:
		_lucky_badge.visible = LuckyShot.is_ready()
	if _tile_rewards_badge != null:
		var events := events_badge_count()
		_tile_rewards_badge.text = str(events)
		_tile_rewards_badge.visible = events > 0
	# v101-home: the chest icon's badge is the real ready-chest
	# count (hidden at zero), and its glow follows the same state
	# (gold glow while a chest is ready to open). Otherwise the
	# icon shows the plain chest ("unlocking" draws neither the
	# glow nor the padlock — at 60 px the padlock reads as a grey
	# lock and hides the chest itself).
	var ready_chests := chests_ready_count()
	if _chest_badge != null:
		_chest_badge.text = str(ready_chests)
		_chest_badge.visible = ready_chests > 0
	if _chest_icon != null and _chest_icon.has_method("queue_redraw"):
		_chest_icon.set("state", "ready" if ready_chests > 0 else "unlocking")
		_chest_icon.queue_redraw()

## v9-home: the 1 s countdown tick — rewrites only the Free Rewards
## value label (the countdown), unless the daily claimability
## flipped (day rolled over, or a claim landed), in which case the
## whole screen refreshes (badges, tiles, hero). v10-lucky: a Lucky
## Shot flip (shot claimed / cooldown ended) refreshes the same way.
func _on_countdown_tick() -> void:
	if _tile_value_labels.is_empty():
		return
	if Save.can_claim_daily() != _daily_claimable or LuckyShot.is_ready() != _lucky_claimable:
		refresh()
		return
	_update_tile_values()

## v9-home: seconds from a local datetime dict (Time
## .get_datetime_dict_from_system()) to the next midnight — the real
## wait until the next daily bonus. Pure — unit-tested.
static func seconds_until_next_daily(now: Dictionary) -> int:
	var h := int(now.get("hour", 0))
	var m := int(now.get("minute", 0))
	var s := int(now.get("second", 0))
	return (23 - h) * 3600 + (59 - m) * 60 + (60 - s)

## v9-home: HH:MM:SS for a countdown. Pure — unit-tested.
static func format_countdown(total_sec: int) -> String:
	var t := maxi(0, total_sec)
	return "%02d:%02d:%02d" % [t / 3600, (t % 3600) / 60, t % 60]

## v9-home: chests ready to open — the real count off the victory-
## chest slots (v101-home: the rewards workstream HAS landed its
## chest state since this helper was written — Chests.slots() is
## real, so the stub reading a never-written Save field is gone).
## An "unlocking" slot whose countdown has passed counts as ready
## (Chests.is_ready), exactly like the chest popup.
static func chests_ready_count() -> int:
	var n := 0
	for slot in Chests.slots():
		if Chests.is_ready(slot):
			n += 1
	return n

## v9-home: the events count for the red badge — daily bonus
## available (1/0) + chests ready to open. Real counts only.
## NOTE: our bottom nav is Friends / Leaderboard / Home / Equipment
## / Store — there is NO Events tab to badge (the reference nav has
## one; we have no events screen, and a tab with no destination
## would be a dead button). The count therefore lives as the badge
## on the Free Rewards tile (the reference's own Free Rewards tile
## carries a red badge) — and this helper is the seam: if an Events
## tab ever lands, badge it with this count.
static func events_badge_count() -> int:
	return (1 if Save.can_claim_daily() else 0) + chests_ready_count()

func _on_invites_changed() -> void:
	refresh()

## Verify-Gmail popup (v7): sends a fresh code to the account Gmail,
## the player enters it, and the cloud profile is created from the
## local save (verify_code_and_login with allow_create=true).
## v8.2: the banner button branches — an anonymous guest opens the
## link sheet (save_progress_requested); no account at all mounts the
## auth screen (sign_in_requested); an unverified account means the
## verify popup (the code is sent to the Gmail on file).
func _on_verify_button_pressed() -> void:
	if Accounts.is_anonymous():
		save_progress_requested.emit()
		return
	if not Accounts.has_account():
		sign_in_requested.emit()
		return
	_open_verify_popup()

func _open_verify_popup() -> void:
	var pop: Dictionary = UiKit.popup_window("VERIFY YOUR GMAIL", Vector2(560, 520))
	add_child(pop["dim"])
	var box: VBoxContainer = pop["box"]
	box.add_child(UiKit.body_label("We will send a 6-digit code to %s. Enter it below — your coins, level and shop items are then saved to your account." % Save.account_gmail, 20))
	var code_edit := LineEdit.new()
	code_edit.placeholder_text = "6-digit code"
	code_edit.max_length = 6
	code_edit.add_theme_font_size_override("font_size", 26)
	code_edit.custom_minimum_size = Vector2(0, 60)
	box.add_child(code_edit)
	var err := Label.new()
	err.add_theme_font_size_override("font_size", 18)
	err.add_theme_color_override("font_color", UiKit.RED)
	err.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(err)
	var send := UiKit.dark_button("SEND CODE", 22)
	# Dec 7 (boss): thin long buttons -> the Disc Pool size, 420x96 centred.
	send.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	send.custom_minimum_size = Vector2(420, 96)
	send.pressed.connect(func() -> void:
		var res := await Accounts.request_login_code(Save.account_gmail)
		if not bool(res.get("ok", false)):
			err.text = String(res.get("error", "Could not send the code."))
		else:
			err.text = ""
			code_edit.grab_focus())
	box.add_child(send)
	var verify := UiKit.gold_button("VERIFY", 24)
	# Dec 7 (boss): thin long buttons -> the Disc Pool size, 420x96 centred.
	verify.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	verify.custom_minimum_size = Vector2(420, 96)
	verify.pressed.connect(func() -> void:
		var res := await Accounts.verify_code_and_login(Save.account_gmail, code_edit.text, true)
		if not bool(res.get("ok", false)):
			err.text = String(res.get("error", "Wrong code — try again."))
			return
		pop["dim"].queue_free()
		refresh())
	box.add_child(verify)
	pop["close"].pressed.connect(func() -> void: pop["dim"].queue_free())

# ------------------------------------------------------- invite box (v7)
# A side panel on the right of the home screen: incoming invites
# (Accept / Decline), sent invites (waiting), and FRIENDS — search by
# display name, invite one friend (2 players) or pick up to 3 friends
# for a 4-player doubles invite. The panel rebuilds whenever the
# invite state changes (Realtime / poll) while it is open.

## v101-home: the mail button toggles the invite box (open / close),
## unlike open_invite_box (open-only, for Main's nav entry).
func _on_mail_pressed() -> void:
	_toggle_invite_box()

## v11: open the invite box from the PLAY menu's PLAY WITH FRIENDS
## button (Main shows home, then calls this). No-op when it is
## already open — never toggles it closed by accident.
func open_invite_box() -> void:
	if _invite_panel == null:
		_toggle_invite_box()

func _toggle_invite_box() -> void:
	if _invite_panel != null:
		_invite_dim.queue_free()
		_invite_panel.queue_free()
		_invite_dim = null
		_invite_panel = null
		_invite_content = null
		_invite_body = null
		_search_edit = null
		return
	_invite_dim = ColorRect.new()
	_invite_dim.color = Color(0, 0, 0, 0.55)
	_invite_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	UiKit.full_rect(_invite_dim)
	_invite_dim.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
			_toggle_invite_box())
	add_child(_invite_dim)
	_invite_panel = PanelContainer.new()
	_invite_panel.add_theme_stylebox_override("panel", UiKit.panel_style(UiKit.PANEL, UiKit.GOLD, 18, 2))
	_invite_panel.anchor_left = 1.0
	_invite_panel.anchor_top = 0.0
	_invite_panel.anchor_right = 1.0
	_invite_panel.anchor_bottom = 1.0
	_invite_panel.offset_left = -580.0
	_invite_panel.offset_top = 0.0
	_invite_panel.offset_right = 0.0
	_invite_panel.offset_bottom = 0.0
	add_child(_invite_panel)
	_invite_content = VBoxContainer.new()
	_invite_content.add_theme_constant_override("separation", 10)
	_invite_panel.add_child(_invite_content)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# No horizontal scrolling: the body must fit the panel width so
	# labels wrap and buttons stay on screen (a ScrollContainer child
	# otherwise grows to its widest content and everything overflows).
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_invite_content.add_child(scroll)
	# The scrollable body is rebuilt by _refresh_invite_box; keep a
	# stable reference to it.
	_invite_body = VBoxContainer.new()
	_invite_body.add_theme_constant_override("separation", 10)
	# Overflow fix (2026-11-27, user phone screenshots): a
	# ScrollContainer child with only SIZE_FILL keeps its CONTENT
	# minimum width (463 px) instead of filling the scroll (548 px),
	# so the search row and close button sat ~85 px left of the panel
	# edge and the panel looked shifted. EXPAND_FILL makes the body
	# fill the scroll width (verified live: 463 -> 548).
	_invite_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_invite_body)
	_refresh_invite_box()
	# v10-social: opening the Friends tab reloads friend requests +
	# friends (fire-and-forget — friends_changed rebuilds the box
	# when the lists land, and a missing server side just shows its
	# plain message in the box).
	Friends.refresh_friends()

func _refresh_invite_box() -> void:
	if _invite_panel == null or _invite_body == null:
		return
	var body: VBoxContainer = _invite_body
	for c in body.get_children():
		c.queue_free()
	var top := HBoxContainer.new()
	body.add_child(top)
	var title := UiKit.title_label("✉  INVITE BOX", 28)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	top.add_child(title)
	var x := UiKit.red_x_button()
	x.pressed.connect(_toggle_invite_box)
	top.add_child(x)
	if not Supabase.configured:
		# The backend is not set up yet (v7 ships with an empty
		# backend_config.json until the Supabase project exists). Say
		# so at the top — but still render any invites below, so the
		# box stays truthful and testable.
		body.add_child(UiKit.body_label("Invites are not connected yet — the account server is still being set up. Play NEARBY together on the same Wi-Fi for now.", 18))
	# ---- Incoming invites ----
	var incoming: Array = []
	for inv in Friends.incoming:
		if not Friends.is_expired(inv):
			incoming.append(inv)
	if incoming.is_empty():
		body.add_child(UiKit.muted_label("No invites yet — search for a friend below and send one!", 17))
	else:
		for inv in incoming:
			var card := PanelContainer.new()
			card.add_theme_stylebox_override("panel", UiKit.panel_style(Color(0.106, 0.153, 0.259), Color(0.086, 0.549, 1.0), 12, 2))
			body.add_child(card)
			var vb := VBoxContainer.new()
			vb.add_theme_constant_override("separation", 6)
			card.add_child(vb)
			var mode_text := "4 players — doubles" if String(inv.get("mode", "2p")) == "4p" else "2 players — 1 vs 1"
			vb.add_child(UiKit.body_label("%s invited you — %s, stake ◉ %d" % [String(inv.get("from_name", "A player")), mode_text, int(inv.get("stake", 0))], 20))
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 10)
			vb.add_child(row)
			var accept := UiKit.gold_button("ACCEPT", 22)
			accept.custom_minimum_size = Vector2(0, 68)
			accept.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var inv_copy: Dictionary = inv
			accept.pressed.connect(func() -> void:
				_toggle_invite_box()
				invite_accept_chosen.emit(inv_copy))
			row.add_child(accept)
			var decline := UiKit.dark_button("DECLINE", 22)
			decline.custom_minimum_size = Vector2(0, 68)
			decline.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			decline.pressed.connect(func() -> void:
				var res := await Friends.decline_invite(inv_copy)
				if not bool(res.get("ok", false)):
					refresh())
			row.add_child(decline)
	# ---- Sent invites (waiting) ----
	# Grouped by group_id (one 4-player invite = one group of 3 rows):
	# each person shows ✓ accepted or • still waiting, and one CANCEL
	# button abandons the whole group (Friends.cancel_invite).
	if not Friends.outgoing.is_empty():
		var waiting := UiKit.muted_label("WAITING FOR…", 17)
		waiting.add_theme_color_override("font_color", UiKit.GOLD_LIGHT) # pending badge gold
		body.add_child(waiting)
		var sent_groups := {}
		var sent_order: Array = []
		for inv in Friends.outgoing:
			var gid := String(inv.get("group_id", ""))
			if gid == "":
				continue
			if not sent_groups.has(gid):
				sent_groups[gid] = []
				sent_order.append(gid)
			(sent_groups[gid] as Array).append(inv)
		for gid in sent_order:
			var rows: Array = sent_groups[gid]
			var mode_text := "4 players" if String(rows[0].get("mode", "2p")) == "4p" else "2 players"
			var parts: Array = []
			for inv in rows:
				var mark := "✓" if String(inv.get("status", "pending")) == "accepted" else "•"
				parts.append("%s %s" % [mark, String(inv.get("to_name", "a player"))])
			var grow := HBoxContainer.new()
			grow.add_theme_constant_override("separation", 10)
			body.add_child(grow)
			var glabel := UiKit.body_label("%s — %s" % [", ".join(parts), mode_text], 18)
			glabel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			grow.add_child(glabel)
			var first_row: Dictionary = rows[0]
			var cancel := UiKit.dark_button("CANCEL", 18)
			cancel.custom_minimum_size = Vector2(110, 60)
			cancel.pressed.connect(func() -> void:
				var res := await Friends.cancel_invite(first_row)
				if not bool(res.get("ok", false)):
					refresh())
			grow.add_child(cancel)
	# ---- v10-social: my friends + friend requests ----
	body.add_child(UiKit.title_label("MY FRIENDS", 24))
	if not Friends.friends_available:
		var not_on := UiKit.body_label(Friends.friends_error, 17)
		not_on.add_theme_color_override("font_color", UiKit.RED)
		body.add_child(not_on)
	if _friends_error != "":
		var ferr := UiKit.body_label(_friends_error, 17)
		ferr.add_theme_color_override("font_color", UiKit.RED)
		body.add_child(ferr)
	# Incoming friend requests first — answering one is the reason
	# the player opened this tab.
	for req in Friends.friend_requests_incoming:
		var rcard := PanelContainer.new()
		rcard.add_theme_stylebox_override("panel", UiKit.panel_style(Color(0.106, 0.153, 0.259), Color(0.086, 0.549, 1.0), 12, 2))
		body.add_child(rcard)
		var rvb := VBoxContainer.new()
		rvb.add_theme_constant_override("separation", 6)
		rcard.add_child(rvb)
		rvb.add_child(UiKit.body_label("%s wants to be your friend" % String(req.get("requester_name", "A player")), 20))
		var rrow := HBoxContainer.new()
		rrow.add_theme_constant_override("separation", 10)
		rvb.add_child(rrow)
		var req_copy: Dictionary = req
		var racc := UiKit.gold_button("ACCEPT", 22)
		racc.custom_minimum_size = Vector2(0, 68)
		racc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		racc.pressed.connect(func() -> void:
			var res := await Friends.accept_friend_request(req_copy)
			if bool(res.get("ok", false)):
				_friends_error = ""
			else:
				_friends_error = String(res.get("error", "Could not accept the friend request."))
			refresh())
		rrow.add_child(racc)
		var rdec := UiKit.dark_button("DECLINE", 22)
		rdec.custom_minimum_size = Vector2(0, 68)
		rdec.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rdec.pressed.connect(func() -> void:
			var res := await Friends.decline_friend_request(req_copy)
			if bool(res.get("ok", false)):
				_friends_error = ""
			else:
				_friends_error = String(res.get("error", "Could not decline the friend request."))
			refresh())
		rrow.add_child(rdec)
	# Accepted friends (live list; the Save cache while offline or
	# before the first refresh). Each row can invite that friend
	# straight into a 1 vs 1 match, like a search hit.
	var shown_friends: Array = Friends.friends_list if not Friends.friends_list.is_empty() else Save.friends_cache
	if shown_friends.is_empty():
		body.add_child(UiKit.muted_label("No friends yet — win a match and tap + ADD FRIEND on the Winner screen, or search below.", 17))
	else:
		for f in shown_friends:
			var fcard := PanelContainer.new()
			fcard.add_theme_stylebox_override("panel", UiKit.panel_style(Color(0.106, 0.153, 0.259), Color(0.086, 0.549, 1.0), 12, 2))
			body.add_child(fcard)
			var frow := HBoxContainer.new()
			frow.add_theme_constant_override("separation", 10)
			fcard.add_child(frow)
			var flabel := UiKit.body_label(String(f.get("name", "Player")), 20)
			flabel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			frow.add_child(flabel)
			var finv := UiKit.gold_button("INVITE", 20)
			# ThreeDButton's minimum width does not grow with its
			# text (a bare (0, 64) renders a gold CIRCLE with the
			# label spilling out both sides) — pin the width.
			finv.custom_minimum_size = Vector2(140, 64)
			var friend_player := {"id": String(f.get("id", "")), "display_name": String(f.get("name", "Player")), "level": 1}
			finv.pressed.connect(func() -> void:
				_toggle_invite_box()
				invite_send_chosen.emit(friend_player))
			frow.add_child(finv)
	# Sent friend requests still waiting for an answer.
	if not Friends.friend_requests_outgoing.is_empty():
		var sent_head := UiKit.muted_label("FRIEND REQUESTS SENT — WAITING…", 17)
		sent_head.add_theme_color_override("font_color", UiKit.GOLD_LIGHT) # pending badge gold
		body.add_child(sent_head)
		for req in Friends.friend_requests_outgoing:
			var wrow := HBoxContainer.new()
			wrow.add_theme_constant_override("separation", 10)
			body.add_child(wrow)
			var wlabel := UiKit.body_label("• %s" % String(req.get("addressee_name", "a player")), 18)
			wlabel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			wrow.add_child(wlabel)
			var wcancel := UiKit.dark_button("CANCEL", 18)
			wcancel.custom_minimum_size = Vector2(110, 60)
			var req_copy2: Dictionary = req
			wcancel.pressed.connect(func() -> void:
				var res := await Friends.cancel_friend_request(req_copy2)
				if bool(res.get("ok", false)):
					_friends_error = ""
				else:
					_friends_error = String(res.get("error", "Could not cancel the friend request."))
				refresh())
			wrow.add_child(wcancel)
	# ---- Friends: search + invite ----
	body.add_child(UiKit.title_label("FRIENDS", 24))
	body.add_child(UiKit.muted_label("Search by display name — never by Gmail.", 16))
	var srow := HBoxContainer.new()
	srow.add_theme_constant_override("separation", 10)
	body.add_child(srow)
	_search_edit = LineEdit.new()
	_search_edit.placeholder_text = "Friend's name…"
	_search_edit.add_theme_font_size_override("font_size", 22)
	_search_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search_edit.custom_minimum_size = Vector2(0, 56)
	srow.add_child(_search_edit)
	var search_btn := UiKit.dark_button("SEARCH", 22)
	search_btn.custom_minimum_size = Vector2(130, 68)
	search_btn.pressed.connect(_on_search_pressed)
	srow.add_child(search_btn)
	# v8 home audit: a failed search says why, right under the search
	# row — tapping SEARCH must never look like a dead tap.
	if _search_error != "":
		var search_err := UiKit.body_label(_search_error, 17)
		search_err.add_theme_color_override("font_color", UiKit.RED)
		body.add_child(search_err)
	for player in _search_results:
		var pcard := PanelContainer.new()
		pcard.add_theme_stylebox_override("panel", UiKit.panel_style(Color(0.106, 0.153, 0.259), Color(0.086, 0.549, 1.0), 12, 2))
		body.add_child(pcard)
		var prow := HBoxContainer.new()
		prow.add_theme_constant_override("separation", 10)
		pcard.add_child(prow)
		var plabel := UiKit.body_label("%s  •  Lv %d" % [String(player.get("display_name", "?")), int(player.get("level", 1))], 20)
		plabel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		prow.add_child(plabel)
		var pid := String(player.get("id", ""))
		var selected := _selected_4p.has(pid)
		var sel_btn := UiKit.dark_button("4P ✓" if selected else "4P", 18)
		sel_btn.custom_minimum_size = Vector2(76, 60)
		sel_btn.pressed.connect(func() -> void:
			if _selected_4p.has(pid):
				_selected_4p.erase(pid)
			elif _selected_4p.size() < Friends.MAX_GROUP_TARGETS:
				_selected_4p[pid] = player
			_refresh_invite_box())
		prow.add_child(sel_btn)
		var inv_btn := UiKit.gold_button("INVITE", 20)
		# Same pinned width as the friends-list INVITE above
		# (bare (0, 64) renders a circle with the label spilling).
		inv_btn.custom_minimum_size = Vector2(140, 64)
		inv_btn.pressed.connect(func() -> void: _show_count_choice(player))
		prow.add_child(inv_btn)
	if not _selected_4p.is_empty():
		# 3-player guard (v11): the invite UI offers only 1-or-3
		# picks — with exactly 2 friends picked there is no valid
		# match (2p takes 1 friend, 4p takes 3), so the send button
		# is disabled and the note says so. Friends.send_group_invite
		# rejects a 2-pick group as well (defence in depth).
		var picked_n := _selected_4p.size()
		var send4 := UiKit.gold_button("SEND 4-PLAYER INVITE (%d)" % picked_n, 20)
		# Dec 7 (boss): thin long buttons -> the Disc Pool size, 420x96 centred.
		send4.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		send4.custom_minimum_size = Vector2(420, 96)
		if picked_n == 2:
			send4.disabled = true
			send4.text = "PICK 1 MORE FRIEND (OR REMOVE 1)"
		send4.pressed.connect(func() -> void:
			var picked: Array = []
			for p in _selected_4p.values():
				picked.append(p)
			_selected_4p.clear()
			_toggle_invite_box()
			group_invite_send_chosen.emit(picked))
		body.add_child(send4)
		var picked_names: Array = []
		for p in _selected_4p.values():
			picked_names.append(String(p.get("display_name", "?")))
		# body_label (autowrap) — a muted_label has no autowrap, so a
		# long note would widen the whole scroll body past the panel.
		var pick_note := "To: %s. Tap 4P on 3 friends, then send — the match starts when all accept. You are the fourth player." % ", ".join(picked_names)
		if picked_n == 1:
			pick_note = "To: %s. Send a 4-player invite to 3 friends — or tap INVITE on one friend for a 1 vs 1 match. Matches are 2 or 4 players only." % ", ".join(picked_names)
		elif picked_n == 2:
			pick_note = "To: %s. Pick 1 more friend for doubles (3 total), or remove 1 — a 3-player match is not supported." % ", ".join(picked_names)
		body.add_child(UiKit.body_label(pick_note, 16))

func _on_search_pressed() -> void:
	if _search_edit == null:
		return
	var res := await Friends.search(_search_edit.text)
	if not bool(res.get("ok", false)):
		_search_error = String(res.get("error", "Search failed."))
		_search_results = []
		_refresh_invite_box()
		return
	_search_error = ""
	_search_results = res.get("results", [])
	_refresh_invite_box()

## 2-or-4 choice (2026-11-27, user — same as the lobby): tapping INVITE
## on a found friend must NOT jump straight to the 1 vs 1 stake picker —
## the player first chooses how many people play. 2 PLAYERS keeps the old
## flow (close the box, stake picker, send the 1 vs 1 invite). 4 PLAYERS
## pre-selects this friend in the doubles picker and KEEPS the box open,
## so 2 more friends can be picked and the match is set when SEND is tapped.
func _show_count_choice(player: Dictionary) -> void:
	var pop := UiKit.choose_player_count(String(player.get("display_name", "Player")))
	add_child(pop["dim"])
	var close_pop := func() -> void:
		(pop["dim"] as Control).queue_free()
	(pop["close"] as Button).pressed.connect(close_pop)
	(pop["btn2"] as Button).pressed.connect(func() -> void:
		close_pop.call()
		_toggle_invite_box()
		invite_send_chosen.emit(player))
	(pop["btn4"] as Button).pressed.connect(func() -> void:
		close_pop.call()
		var pid := String(player.get("id", ""))
		_selected_4p[pid] = player
		_refresh_invite_box())

# ------------------------------------------------------- invite box (v7)
func _build_ladder() -> void:
	for c in _ladder_box.get_children():
		c.queue_free()
	var head := HBoxContainer.new()
	_ladder_box.add_child(head)
	var title := Label.new()
	title.text = "AD LADDER — more ads, more coins"
	title.add_theme_font_size_override("font_size", 17)
	title.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var today := Label.new()
	today.text = "Today ◉ %d / %d" % [Save.ad_coins_today, Save.DAILY_AD_COIN_CAP]
	today.add_theme_font_size_override("font_size", 16)
	today.add_theme_color_override("font_color", UiKit.MUTED)
	head.add_child(today)
	var chips := HBoxContainer.new()
	chips.add_theme_constant_override("separation", 8)
	_ladder_box.add_child(chips)
	var tier_names := ["1st", "2nd", "3rd", "4th", "5+"]
	var current := Save.ad_current_tier()
	var capped := Save.ad_cap_reached()
	for i in range(5):
		var chip := PanelContainer.new()
		var style := StyleBoxFlat.new()
		style.set_corner_radius_all(10)
		style.content_margin_left = 6
		style.content_margin_right = 6
		style.content_margin_top = 6
		style.content_margin_bottom = 6
		var label := Label.new()
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", 16)
		# Each chip shows its tier, its coins AND its ad count
		# (tier 1: 2 ads, then 3, 4, 5, 6) — the price is visible
		# before the player taps anything.
		var chip_text := "%s +%d\n%d ads" % [tier_names[i], Save.AD_LADDER[i], Save.AD_LADDER_ADS[i]]
		if capped or i + 1 < current:
			# Done: dimmed, ticked.
			style.bg_color = Color(0.10, 0.28, 0.30)
			style.border_color = Color(1.0, 0.816, 0.267, 0.25)
			style.set_border_width_all(1)
			label.text = "✓ " + chip_text
			label.add_theme_color_override("font_color", UiKit.MUTED)
		elif i + 1 == current:
			# Current tier: gold, unmissable.
			style.bg_color = UiKit.GOLD
			style.border_color = UiKit.GOLD_LIGHT
			style.set_border_width_all(2)
			label.text = chip_text
			label.add_theme_color_override("font_color", UiKit.DARK_TEXT)
		else:
			style.bg_color = Color(0.08, 0.38, 0.40)
			style.border_color = UiKit.GOLD
			style.set_border_width_all(1)
			label.text = chip_text
			label.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
		chip.add_theme_stylebox_override("panel", style)
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chip.add_child(label)
		chips.add_child(chip)

func _fmt(n: int) -> String:
	var s := str(n)
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3, 3) + out
		s = s.substr(0, s.length() - 3)
	return s + out

func _on_sound_pressed() -> void:
	Save.sound_on = not Save.sound_on
	Sfx.set_enabled(Save.sound_on)
	Ads.apply_ad_audio_settings() # v10 ads: ad audio follows the game mute.
	Save.save()
	refresh()

## v11 re-sign-in entry: Main owns the screen switch — this screen
## only asks for it.
func _on_sign_out_pressed() -> void:
	sign_out_requested.emit()

## Pin a code-drawn icon to the left (-1), centre (0) or right (+1)
## edge of a button, vertically centred (same pattern as the play
## menu's _attach_icon, plus the centred case for icon-only tiles).
## Icons are mouse-transparent so taps still hit the button.
func _attach_icon(btn: Button, kind: String, side: int, px: float, col: Color = Color.WHITE) -> PlayIcon:
	var ic := PlayIcon.new()
	ic.kind = kind
	ic.icon_color = col
	ic.custom_minimum_size = Vector2(px, px)
	ic.anchor_top = 0.5
	ic.anchor_bottom = 0.5
	ic.offset_top = -px * 0.5
	ic.offset_bottom = px * 0.5
	if side < 0:
		ic.anchor_left = 0.0
		ic.anchor_right = 0.0
		ic.offset_left = 16.0
		ic.offset_right = 16.0 + px
	elif side > 0:
		ic.anchor_left = 1.0
		ic.anchor_right = 1.0
		ic.offset_left = -16.0 - px
		ic.offset_right = -16.0
	else:
		ic.anchor_left = 0.5
		ic.anchor_right = 0.5
		ic.offset_left = -px * 0.5
		ic.offset_right = px * 0.5
	btn.add_child(ic)
	return ic

## v9-home: one tile of the row above the modes — a chunky 3D tile
## with an empty text (ThreeDButton draws nothing for it) and a
## mouse-transparent column of labels on top: an icon (when
## `icon_kind` is given) over the title and the live value
## (rewritten by _update_tile_values) — the reference tile row's
## icon-above-title shape. The value label is kept in
## _tile_value_labels under `tile_id`, so refresh() finds it. The
## button text stays empty on purpose: the existing suites join
## button texts to find mode/nav buttons, and a tile titled "Free
## Coins" must never be mistaken for the hero's free-coins tile.
## NEON: the tile row is the reference's dark glass tiles
## with a strong gold frame (the mode buttons keep their faint gold
## edge — the home-redesign suite pins it — but the tiles are not
## pinned there, so they take the full gold frame). Tiles are 84 px
## tall so the icon + two lines fit without clipping (the first
## v101 render clipped "Free Rewards" / "Lucky Shot" at 64 px with
## the icon beside the text).
func _info_tile(parent: Control, tile_id: String, title: String, pair: Dictionary, icon_kind: String = "") -> Button:
	var b := UiKit.tile_button("", 18, pair)
	if b is ThreeDButton:
		(b as ThreeDButton).edge_color = Color(1.0, 0.816, 0.267, 0.85)
		(b as ThreeDButton).edge_width = 3.0
	b.custom_minimum_size = Vector2(0, 84)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(b)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 1)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiKit.full_rect(vb)
	# NEON fit (2026-12-03): the button's 9 px lip eats the bottom of
	# the face — the value line was clipped by it (parent's own eyes
	# on the neon render). Shift the content up 5 px so it centres in
	# the FACE (75 px), not the whole button (84 px).
	vb.offset_top = -5.0
	vb.offset_bottom = -5.0
	b.add_child(vb)
	if icon_kind != "":
		var ic := PlayIcon.new()
		ic.kind = icon_kind
		ic.icon_color = Color(1.0, 0.85, 0.40)
		ic.custom_minimum_size = Vector2(26, 26)
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(ic)
	var t := Label.new()
	t.text = title
	t.add_theme_font_size_override("font_size", 16)
	t.add_theme_color_override("font_color", Color.WHITE)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(t)
	var v := Label.new()
	v.text = ""
	v.add_theme_font_size_override("font_size", 14)
	v.add_theme_color_override("font_color", UiKit.GOLD_LIGHT)
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(v)
	_tile_value_labels[tile_id] = v
	return b

## v9-home: a small red count badge pinned to a control's top-right
## corner (bottom-nav tabs, the Free Rewards tile, the daily tile).
## The caller sets .text and .visible — hidden when the count is 0,
## never a "0". Mouse-transparent, so taps still hit the control.
func _count_badge(parent: Control, diameter: float) -> Label:
	var b := Label.new()
	b.text = ""
	b.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	b.add_theme_font_size_override("font_size", 15)
	b.add_theme_color_override("font_color", Color.WHITE)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.90, 0.12, 0.10)
	sb.border_color = Color.WHITE
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(int(diameter * 0.5))
	sb.content_margin_left = 2
	sb.content_margin_right = 2
	b.add_theme_stylebox_override("normal", sb)
	b.anchor_left = 1.0
	b.anchor_right = 1.0
	b.offset_left = -diameter - 4.0
	b.offset_right = -4.0
	b.offset_top = 2.0
	b.offset_bottom = 2.0 + diameter
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(b)
	return b

## A 72x72 chunky icon tile with a centred code-drawn icon (hero
## side columns: daily bonus, free coins, aim-assist, how to play).
func _icon_tile(kind: String, pair: Dictionary, icon_col: Color) -> Button:
	var b := UiKit.tile_button("", 20, pair)
	b.custom_minimum_size = Vector2(72, 72)
	_attach_icon(b, kind, 0, 40.0, icon_col)
	return b

## Small centred caption under a hero side icon tile.
## Look pass (v10.1): 14 px in a ~77 px column wrapped "AIM-ASSIST"
## into "AIM-" / "ASSIST" and the free-coins line into three ragged
## lines. 12 px fits every caption on its line (the free-coins line
## is shortened in _refresh to match).
## Compact coin amount for the narrow side captions (12 px, ~80 px
## wide): 15,000 -> "15k", 40,000 -> "40k", 250,000 -> "250k".
## Under 1,000 the full number fits, so it is shown as-is.
static func _compact_coins(n: int) -> String:
	if n >= 1000 and n % 1000 == 0:
		return "%dk" % (n / 1000)
	return str(n)

func _side_label() -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", 12)
	l.add_theme_color_override("font_color", UiKit.MUTED)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 1)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l

## One big mode tile: chunky 3D tile + edge icons + a map-driven
## press (MODE_BUTTONS). `dark_text` builds the pale cream tile
## (dark label + dark icons) — retained for pale tiles elsewhere;
## the home screen no longer uses it: every home tile is a rich
## colour with a white label now (v4, user 2026-11-30).
## v9-home: `sub` is the smaller gold descriptor under the main name
## (ThreeDButton.sub_text, reference button style) — e.g. "Carrom"
## / "1 vs 1 — online".
## v101-home: `height` is the tile height (heroes are 108, the rest
## 96) and `mini_board` ("discpool" / "carrom" / "freestyle") pins
## a small tilted board illustration to the tile's right end — the
## reference home's signature detail. Every mode tile gets a STRONG
## gold frame (v10.4: alpha 0.85 — the reference frame is a thick
## bright gold border). The gold corner brackets are OFF (user
## 2026-12-03: on the phone they read as stray line pieces on the
## buttons — "ඉරි කෑලි වගේ"), so the face stays clean gloss only.
func _mode_tile(button_id: String, title: String, sub: String, pair: Dictionary, icon_left: String, icon_right: String, font_size: int = 24, dark_text: bool = false, icon_col: Color = Color.WHITE, height: int = 90, mini_board: String = "") -> Button:
	var b: Button
	if dark_text:
		b = UiKit.cream_tile(title, font_size)
	else:
		b = UiKit.tile_button(title, font_size, pair)
	if b is ThreeDButton:
		(b as ThreeDButton).corner_accent = false
		(b as ThreeDButton).edge_color = Color(1.0, 0.816, 0.267, 0.85)
		(b as ThreeDButton).edge_width = 3.5
	if sub != "" and b is ThreeDButton:
		(b as ThreeDButton).sub_text = sub
	b.custom_minimum_size = Vector2(0, height)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if icon_left != "":
		_attach_icon(b, icon_left, -1, 52.0, icon_col)
	if icon_right != "":
		# The same-level star stays gold even on the dark glass tile.
		var rc := Color(1.0, 0.85, 0.40) if icon_right == "star" else icon_col
		_attach_icon(b, icon_right, 1, 52.0, rc)
	if mini_board != "":
		_attach_mini_board(b, mini_board)
	b.pressed.connect(_on_mode_pressed.bind(button_id))
	_mode_buttons[button_id] = b
	return b

## v101-home: pin a tilted mini board to a mode button's right end
## (the reference home's board illustration). The board is a child
## of the button, mouse-transparent, so taps still hit the button.
func _attach_mini_board(btn: Button, variant: String) -> void:
	var board := HomeMiniBoard.new()
	board.variant = variant
	board.anchor_left = 1.0
	board.anchor_right = 1.0
	board.anchor_top = 0.5
	board.anchor_bottom = 0.5
	board.offset_left = -140.0
	board.offset_right = -12.0
	board.offset_top = -48.0
	board.offset_bottom = 48.0
	btn.add_child(board)

## v101-home: pin an arbitrary mouse-transparent control (the
## code-drawn chest icon) to the centre of a button.
func _attach_center_control(btn: Button, ctrl: Control, px: float) -> void:
	ctrl.custom_minimum_size = Vector2(px, px)
	ctrl.anchor_left = 0.5
	ctrl.anchor_right = 0.5
	ctrl.anchor_top = 0.5
	ctrl.anchor_bottom = 0.5
	ctrl.offset_left = -px * 0.5
	ctrl.offset_right = px * 0.5
	ctrl.offset_top = -px * 0.5
	ctrl.offset_bottom = px * 0.5
	btn.add_child(ctrl)

## One bottom-nav tab: an icon over a caption, the whole tab
## tappable. `highlighted` is the active Home tab (solid gold,
## like the reference nav's active tab).
func _nav_tab(tab_id: String, label_text: String, icon_kind: String, icon_col: Color, label_col: Color, highlighted: bool) -> Button:
	var b := Button.new()
	b.text = ""
	var sb := StyleBoxFlat.new()
	if highlighted:
		sb.bg_color = Color(1.0, 0.75, 0.13)
		sb.border_color = UiKit.GOLD_LIGHT
		sb.set_border_width_all(2)
	else:
		sb.bg_color = Color(0, 0, 0, 0)
		sb.set_border_width_all(0)
	sb.set_corner_radius_all(16)
	sb.content_margin_left = 4
	sb.content_margin_right = 4
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb)
	b.add_theme_stylebox_override("pressed", sb)
	b.add_theme_stylebox_override("disabled", sb)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.custom_minimum_size = Vector2(0, 76)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiKit.full_rect(vb)
	b.add_child(vb)
	var ic := PlayIcon.new()
	ic.kind = icon_kind
	ic.icon_color = icon_col
	ic.custom_minimum_size = Vector2(34, 34)
	ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vb.add_child(ic)
	var lab := Label.new()
	lab.text = label_text
	lab.add_theme_font_size_override("font_size", 15)
	lab.add_theme_color_override("font_color", label_col)
	lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(lab)
	_nav_buttons[tab_id] = b
	if tab_id == "friends":
		_nav_friends_label = lab
	return b

## A mode button was tapped: emit the signal for its flow (Main
## owns the actual screen switch / matchmaking).
func _on_mode_pressed(button_id: String) -> void:
	match mode_flow(button_id):
		"2p":
			carrom_chosen.emit()
		"discpool":
			discpool_chosen.emit()
		"bot":
			freestyle_chosen.emit()
		"friends":
			friends_chosen.emit()
		"4p":
			doubles_chosen.emit()
		"tour":
			arena_chosen.emit()
		"same2p":
			same_level_chosen.emit()
		"nearby":
			nearby_chosen.emit()

## Settings popup (gear): sound toggle, how to play, achievements,
## version. Built on demand — never in _ready, so the home tree
## stays exactly what the tests expect at startup.
func _open_settings_popup() -> void:
	# Look pass (v10.1): 420 px tall left ~85 px of dead space under
	# the credit line — the content (ribbon + 3 x 68 px buttons +
	# footer + gaps + margins) is ~335 px. 350 fits with slack.
	# v10.4 NEON (reference settings.png): dim #030610 at 75%.
	# Dec 7 (boss): the 3 buttons are now 96 tall (was 68), so the popup
	# grows 350 -> 440 to fit them.
	var pop: Dictionary = UiKit.popup_window("SETTINGS", Vector2(560, 440), Color(0.012, 0.024, 0.063, 0.75))
	add_child(pop["dim"])
	var box: VBoxContainer = pop["box"]
	var sound_btn := UiKit.dark_button("SOUND: ON" if Save.sound_on else "SOUND: OFF", 22)
	# Dec 7 (boss): thin long buttons -> the Disc Pool size, 420x96 centred.
	sound_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	sound_btn.custom_minimum_size = Vector2(420, 96)
	# Neon toggle (spec): ON is blue, OFF is grey #39445A.
	var style_sound := func() -> void:
		var tb := sound_btn as ThreeDButton
		if tb == null:
			return
		if Save.sound_on:
			tb.set_colors(UiKit.TILE_BLUE["top"], UiKit.TILE_BLUE["bottom"], UiKit.TILE_BLUE["lip"], Color.WHITE)
		else:
			tb.set_colors(Color(0.224, 0.267, 0.353), Color(0.180, 0.216, 0.282), Color(0.137, 0.169, 0.220), Color.WHITE)
	style_sound.call()
	sound_btn.pressed.connect(func() -> void:
		_on_sound_pressed()
		sound_btn.text = "SOUND: ON" if Save.sound_on else "SOUND: OFF"
		style_sound.call())
	box.add_child(sound_btn)
	var howto := UiKit.gold_button("HOW TO PLAY", 22)
	# Dec 7 (boss): thin long buttons -> the Disc Pool size, 420x96 centred.
	howto.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	howto.custom_minimum_size = Vector2(420, 96)
	howto.pressed.connect(func() -> void:
		pop["dim"].queue_free()
		open_howto.emit())
	box.add_child(howto)
	var ach := UiKit.dark_button("ACHIEVEMENTS", 22)
	# Dec 7 (boss): thin long buttons -> the Disc Pool size, 420x96 centred.
	ach.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ach.custom_minimum_size = Vector2(420, 96)
	ach.pressed.connect(func() -> void:
		pop["dim"].queue_free()
		achievements_chosen.emit())
	box.add_child(ach)
	box.add_child(UiKit.muted_label("BMS Carrom " + APP_VERSION + "  •  Free to play  •  by BMS buddhika", 15))
	pop["close"].pressed.connect(func() -> void: pop["dim"].queue_free())
