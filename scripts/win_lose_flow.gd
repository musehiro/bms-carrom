class_name WinLoseFlow
extends Control

## Dec 12 win/lose flow (user videos): win = YOU WIN+confetti+sound ->
## Coin Rewards bonus% -> Ads Break -> ad -> Victory Chest -> Winner VS.
## Lose = OPPONENT WINS -> Coin Rewards refund% -> Ads Break -> ad ->
## VS (winner opponent) -> Support Chest. Art: art/winlose_dec12/.
signal finished(won, coins_awarded)
signal ad_requested(kind)  # "extra" / "small" / "exit" (+ legacy bonus/refund/chest/support)

var won := true
## Dec 15 (user): rewards are CLICKABLE TO CLAIM and every amount
## shown is the REAL amount credited to the balance — no sample
## numbers. win_coins = total coin reward shown (the real pot, or
## the doubled amount when the player doubled on the match screen).
## coins_claimable = the part not yet in the balance (the held pot
## Main hands over); already_credited = the part already paid by
## COLLECT/DOUBLE on the match screen (shown with a tick, tapping
## pays nothing again). win_gems = gems_for_pot(pot), claimed here.
## chest_awarded = a victory chest really went into a free slot.
var win_coins := 0
var coins_claimable := 0
var already_credited := 0
var win_gems := 0
var chest_awarded := false
var entry_fee := 0
var result_info := "" # XP / level / board score line from the match
var bonus_base := 0 # pot the bonus-% applies to (Main sets it)
var player_name := "Bm"
var opponent_name := "Opponent"
var player_avatar: Texture2D = null
var opponent_avatar: Texture2D = null
var _pct := 10
var _pct_index := 0 # Dec 16: index, not find() (find(90) oscillated 90<->100)
var _in_ads_break := false
var _ads_break_kind := "" # Dec 16 audit: X ("close") ends after its ad
var _pct_dir := 1
var _amount_label: Label
var _pct_label: Label
var _t := 0.0
var _banner_active := false # banner buttons/timer race guard
var _coins_claimed := false
var _gems_claimed := false
var _chest_claimed := false
var _credited_coins := 0 # credited by THIS flow (claim + bonus)
var _bonus_amount := -1 # frozen when Collect is tapped (-1 = none)
var _bonus_pct := 0
var _bonus_claimed := false
var _ped_labels: Array = [] # plate labels [coins, gems, chest]
var _ped_buttons: Array = [] # transparent claim buttons, same order
var _ped_images: Array = [] # pedestal images, same order
# Dec 16 (user) win/lose ad flow: optional WATCH AD on the window
# itself (win: middle reward extra; lose: small amount), credited
# once, button then disabled. X/HOME/CONTINUE NEVER close free:
# a long interstitial plays first, exit only after it finishes
# (ad failure/timeout exits honestly instead of trapping forever).
var _ad_amount := 0
var _ad_amount_is_ladder := false
var _ad_claimed := false
var _ad_busy := false
var _exit_busy := false
var _finished_sent := false
var _ad_button: TextureButton = null
var _ad_label: Label = null
var _x_button: Button = null
var _exit_buttons: Array = []
var _ad_started := false # ad really on screen (watchdog stands down)
var _exit_ad_started := false

## Optional-ad amount, frozen when the window opens and shown on it:
## win = +100% of the pot (the middle BONUS reward); practice/pot-0
## win and a no-stake loss pay the normal ad-ladder amount instead;
## a staked loss pays a small 10% of the entry fee. Returns
## [amount, is_ladder] — ladder amounts are recorded against the
## daily ad cap when credited, pot/entry amounts are not.
static func optional_ad_amount(p_won: bool, pot: int, entry: int, ladder: int) -> Array:
	if p_won:
		if pot > 0:
			return [pot, false]
		return [maxi(ladder, 0), true]
	if entry > 0:
		return [maxi(10, int(round(float(entry) * 0.10))), false]
	return [maxi(ladder, 0), true]

func _freeze_ad_amount() -> void:
	var ladder := 0
	var sv = _save()
	if sv != null and sv.has_method("ad_next_reward"):
		ladder = int(sv.ad_next_reward())
	var base := bonus_base if bonus_base > 0 else win_coins
	var r := optional_ad_amount(won, base, entry_fee, ladder)
	_ad_amount = int(r[0])
	_ad_amount_is_ladder = bool(r[1])

## Tap WATCH AD: two rewarded ads (Main passes count=2),
## guarded against double-tap and against X during the ad.
func request_optional_ad() -> void:
	if _ad_claimed or _ad_busy or _exit_busy or _finished_sent:
		return
	if _ad_amount <= 0:
		_set_ad_label("Daily ad limit reached — no ad coins today")
		return
	_ad_busy = true
	_ad_started = false
	_refresh_ad_button()
	_refresh_controls()
	_set_ad_label("Loading ads…")
	_play("tap")
	emit_signal("ad_requested", "extra" if won else "small")
	# Dec 17 (user: tap did nothing, stuck, X dead too): if no ad
	# actually starts within 12 s (guest gate, no fill, SDK hang),
	# settle as failed — button live again, X works, no credit.
	# A started ad stands the watchdog down; its earn/dismiss
	# callbacks settle it.
	get_tree().create_timer(20.0).timeout.connect(func() -> void:
		if is_instance_valid(self) and _ad_busy and not _ad_started and not _ad_claimed:
			on_optional_ad_failed("Ad didn't load — no reward. Tap to try again, or close with ✕"))

## The optional ad earned: credit EXACTLY the shown amount, once,
## stay on the same window, ad button disabled from here on.
func on_optional_ad_earned() -> int:
	if _ad_claimed:
		return 0
	_ad_claimed = true
	_ad_busy = false
	var amt := _ad_amount
	if amt > 0:
		var sv = _save()
		if sv != null:
			sv.add_coins(amt)
			if _ad_amount_is_ladder and sv.has_method("record_ad_reward"):
				sv.record_ad_reward(amt)
		_credited_coins += amt
		_play("coin_drop")
	_refresh_ad_button()
	_refresh_controls()
	_set_ad_label("+" + _fmt(amt) + " coins credited ✓")
	if _ad_button != null and is_instance_valid(_ad_button):
		_sparkles(_ad_button.position + _ad_button.size * 0.5,
			Vector2(_ad_button.size.x * 0.4, _ad_button.size.y * 0.5))
	return amt

## The optional ad failed / was closed early: no credit, button
## live again so the player can retry or just close with X.
func on_optional_ad_started() -> void:
	_ad_started = true
	_set_ad_label("Ad playing…")

func on_exit_ad_started() -> void:
	_exit_ad_started = true
	_set_ad_label("Ad playing…")

func on_optional_ad_failed(msg := "Ad didn't finish — no reward. Tap to try again") -> void:
	if _ad_claimed:
		return
	_ad_busy = false
	_ad_started = false
	_refresh_ad_button()
	_refresh_controls()
	_set_ad_label(msg)

## X / HOME / CONTINUE: NEVER close free. Claim any unclaimed win
## rewards first, play the long interstitial, exit only after it.
func request_exit() -> void:
	if _exit_busy or _finished_sent:
		return
	# Dec 17: X must NEVER be dead because an optional ad is
	# stuck "busy" with nothing on screen. A really-playing ad
	# covers the screen, so a tappable X means no ad is up:
	# cancel the stuck optional request and exit via the long ad.
	if _ad_busy and not _ad_started:
		# Fix 7: cancel the optional sequence in Ads too, so a
		# late load/earn can never pop over the exit ad / home.
		_ad_busy = false
		var ads = get_node_or_null("/root/Ads")
		if ads != null and ads.has_method("cancel_sequence"):
			ads.cancel_sequence()
	elif _ad_busy:
		return
	_exit_busy = true
	_exit_ad_started = false
	_banner_active = false
	if won:
		claim_all_rewards()
	_refresh_ad_button()
	_refresh_controls()
	_set_ad_label("Loading ads…")
	_play("tap")
	emit_signal("ad_requested", "exit")
	# Ad fail must not trap forever: if no ad STARTS in 12 s, exit
	# anyway; a started long ad gets a 90 s absolute backstop.
	get_tree().create_timer(20.0).timeout.connect(func() -> void:
		if is_instance_valid(self) and _exit_busy and not _exit_ad_started and not _finished_sent:
			exit_after_interstitial(true))
	get_tree().create_timer(180.0).timeout.connect(func() -> void:
		if is_instance_valid(self) and _exit_busy and not _finished_sent:
			exit_after_interstitial(true))

## The exit interstitial finished (or failed): leave, exactly once.
func exit_after_interstitial(_failed := false) -> void:
	if _finished_sent:
		return
	_finished_sent = true
	_exit_busy = false
	_refresh_controls()
	if won:
		claim_all_rewards()
	emit_signal("finished", won, total_coins_credited() if won else _credited_coins)

func _set_ad_label(t: String) -> void:
	if _ad_label != null and is_instance_valid(_ad_label):
		_ad_label.text = t

func _refresh_ad_button() -> void:
	if _ad_button == null or not is_instance_valid(_ad_button):
		return
	var off := _ad_claimed or _ad_busy or _exit_busy or _ad_amount <= 0
	_ad_button.disabled = off
	_ad_button.modulate = Color(0.45, 0.45, 0.45, 0.75) if _ad_claimed else Color.WHITE

## Fix 7: pedestals + exit (HOME/CONTINUE/X) are disabled while
## an ad is loading or playing, re-enabled when it settles — no
## tap can stack a second ad or claim behind a full-screen ad.
## (request_exit() itself still cancels a stuck optional load
## if reached programmatically; the 20 s watchdog re-enables
## the window if an optional ad never starts.)
func _refresh_controls() -> void:
	var busy := _ad_busy or _exit_busy
	for b in _ped_buttons:
		if is_instance_valid(b):
			b.disabled = busy
	for b in _exit_buttons:
		if is_instance_valid(b):
			b.disabled = busy
	if _x_button != null and is_instance_valid(_x_button):
		_x_button.disabled = busy

## WATCH AD button v3 (Dec 19, user screenshot 6529: +60,000 read
## as a blurred overlay plaque, not integrated/premium). Redrawn
## FROM SCRATCH (watch_ad_v3, make_button_v3.py in the dec19 log
## folder): the amount bay is BAKED INTO the button art — recessed
## engraved bay, gold bevel rim, coin medallion left, faceted ruby
## right, all part of the design. The dynamic amount is ONE crisp
## Baloo2-Bold label centred in the bay's text zone (asset x
## 430..1170 of 1600, centre-y 530 of 720): no separate plaque
## overlay, no stacked offset labels, no gradient shader — that
## stack is what blurred on his phone. Font shrinks to fit the
## zone, so +100 / +10,000 / +60,000 / +200,000 all sit inside
## the bay. Amount is the frozen _ad_amount, the number credited.
## Press pop + sparkle, disabled-after-credit, guest flow kept.
func _add_ad_button(rect: Rect2) -> void:
	var b := TextureButton.new()
	b.name = "WatchAdButton"
	b.texture_normal = load("res://art/win_user/watch_ad_v3.png")
	b.ignore_texture_size = true
	b.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	b.focus_mode = Control.FOCUS_NONE
	b.position = rect.position
	b.size = rect.size
	b.z_index = 60
	add_child(b)
	_ad_button = b
	var txt := "+" + _fmt(_ad_amount)
	var font: Font = load("res://art/Baloo2-Bold.ttf")
	# Bay text zone in button fractions (baked art geometry).
	var zone_x0 := rect.size.x * 430.0 / 1600.0
	var zone_w := rect.size.x * 740.0 / 1600.0
	var bay_cy := rect.size.y * 530.0 / 720.0
	var afs := int(rect.size.y * 0.26)
	while afs > 12 and font.get_string_size(txt,
			HORIZONTAL_ALIGNMENT_LEFT, -1, afs).x > zone_w - 8.0:
		afs -= 1
	var amt := Label.new()
	amt.name = "WatchAdAmount"
	amt.text = txt
	amt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	amt.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	amt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	amt.add_theme_font_override("font", font)
	amt.add_theme_font_size_override("font_size", afs)
	amt.add_theme_color_override("font_color", Color(1.0, 0.87, 0.42))
	amt.add_theme_color_override("font_outline_color", Color(0.28, 0.13, 0.02))
	amt.add_theme_constant_override("outline_size", clampi(afs / 7, 3, 7))
	amt.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55))
	amt.add_theme_constant_override("shadow_offset_x", 0)
	amt.add_theme_constant_override("shadow_offset_y", 2)
	amt.size = Vector2(zone_w, float(afs) * 1.30)
	b.add_child(amt)
	# Label minimum height can exceed afs*1.30 and grow the box
	# downward, pushing the amount below the bay centre — centre
	# by the ACTUAL size once it is in the tree.
	amt.size = Vector2(zone_w,
		maxf(float(afs) * 1.30, amt.get_minimum_size().y))
	amt.position = Vector2(zone_x0, bay_cy - amt.size.y * 0.5)
	b.pressed.connect(func() -> void: request_optional_ad())
	b.button_down.connect(func() -> void:
		b.pivot_offset = b.size * 0.5
		b.create_tween().tween_property(b, "scale", Vector2(0.94, 0.94), 0.08))
	b.button_up.connect(func() -> void:
		b.create_tween().tween_property(b, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_sparkles(b.position + b.size * 0.5, Vector2(b.size.x * 0.38, b.size.y * 0.5)))
	_refresh_ad_button()

func _add_x_button() -> void:
	var s := get_viewport_rect().size
	# Dec 19 responsive: X scales with the viewport and always
	# sits fully inside the right edge with a safe margin.
	var xw := clampf(s.x * 0.117, 48.0, 84.0)
	var x := _button("✕", Rect2(s.x - xw - 16.0, 26 + RoyalUi.SAFE_TOP,
			xw, xw * 72.0 / 84.0),
		func() -> void: request_exit(),
		load("res://art/lose_user/btn_red.png"), Color(1.0, 0.90, 0.58),
		14.0, int(xw * 0.40))
	x.name = "ExitX"
	x.z_index = 70
	_x_button = x

## Gems for a staked win (user Dec 15, Economy Rev 7: gems scarce,
## ~15-20/month free, 1 gem = 50,000 coins in the shop). Small and
## pot-based: under a 50,000 pot no gems, 50,000+ pays 1, a huge
## 200,000+ pot pays 2 — never more. Solo/practice (pot 0) pays 0,
## so gems can never be farmed from free play.
static func gems_for_pot(pot: int) -> int:
	if pot >= 200000:
		return 2
	if pot >= 50000:
		return 1
	return 0

## Coin Rewards bonus/refund: shown amount = base x landed-%,
## rounded — the exact amount credited when the ad earns.
static func bonus_for(base: int, pct: int) -> int:
	return int(round(float(base) * float(pct) / 100.0))

func _save():
	return get_node_or_null("/root/Save")

## Claim the coin reward: credits EXACTLY coins_claimable, once.
func claim_coins() -> int:
	if _coins_claimed:
		return 0
	_coins_claimed = true
	var amt := coins_claimable
	coins_claimable = 0
	if amt > 0:
		var sv = _save()
		if sv != null:
			sv.add_coins(amt)
			if int(sv.get("pending_pot")) == amt:
				sv.set("pending_pot", 0)
				sv.save()
		_credited_coins += amt
		_play("coin_drop")
	_refresh_pedestals()
	return amt

## Claim the gem reward: credits EXACTLY win_gems, once.
func claim_gems() -> int:
	if _gems_claimed:
		return 0
	_gems_claimed = true
	var amt := win_gems
	if amt > 0:
		var sv = _save()
		if sv != null:
			sv.add_gems(amt)
		_play("coin_drop")
	_refresh_pedestals()
	return amt

## Claim the chest: it already sits in a chest slot (Main awarded
## it); tapping acknowledges it. No slot was free = nothing to claim.
func claim_chest() -> bool:
	if _chest_claimed or not chest_awarded:
		return false
	_chest_claimed = true
	_play("chest")
	_refresh_pedestals()
	return true

## Leaving the banner (CONTINUE/HOME) claims everything first, so a
## reward is never lost by not tapping — and never paid twice.
func claim_all_rewards() -> void:
	claim_coins()
	claim_gems()
	claim_chest()

func _refresh_pedestals() -> void:
	if _ped_labels.size() < 3:
		return
	var coins_lab: Label = _ped_labels[0]
	var gems_lab: Label = _ped_labels[1]
	var chest_lab: Label = _ped_labels[2]
	if is_instance_valid(coins_lab):
		coins_lab.text = "+" + _fmt(win_coins) + (" ✓" if _coins_claimed or coins_claimable <= 0 else "")
	if is_instance_valid(gems_lab):
		gems_lab.text = "+" + str(win_gems) + (" ✓" if _gems_claimed else "")
		# Fix 7: +0 gems (pot under 50,000) reads greyed — what
		# he sees is what he taps; tapping it claims +0, no ad.
		gems_lab.modulate = Color(0.55, 0.55, 0.55) if win_gems <= 0 else Color.WHITE
	if _ped_images.size() >= 2 and is_instance_valid(_ped_images[1]):
		_ped_images[1].modulate = Color(0.6, 0.6, 0.6, 0.85) if win_gems <= 0 else Color.WHITE
	if is_instance_valid(chest_lab):
		chest_lab.text = ("CHEST ✓" if _chest_claimed else ("CHEST" if chest_awarded else "FULL"))

## The bonus/refund ad earned: credit EXACTLY the frozen shown
## amount, once. Called by Main (never the ad ladder on top).
func on_bonus_ad_earned() -> int:
	if _bonus_claimed or _bonus_amount < 0:
		return 0
	_bonus_claimed = true
	var amt := _bonus_amount
	if amt > 0:
		var sv = _save()
		if sv != null:
			sv.add_coins(amt)
		_credited_coins += amt
		_play("coin_drop")
	return amt

## Total coins this result put in the balance (already-paid part +
## claimed here + bonus), for the VS page and the finished signal.
func total_coins_credited() -> int:
	return already_credited + _credited_coins

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_STOP

func _bg(col := Color(0.3, 0.02, 0.06, 0.92)) -> void:
	var r := ColorRect.new()
	r.color = col
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(r)

func _img(path: String, rect: Rect2) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = load(path)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	tr.position = rect.position
	tr.size = rect.size
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tr)
	return tr

## Dec 15 16:25 (user, Win screenshot 6269): text was cut at the
## top / sitting ON window borders because the label box was
## top-aligned around a "centre" point. Now the glyphs are truly
## centred on `centre` (vertical_alignment), and when max_w is
## given the Cinzel size shrinks until the whole line fits INSIDE
## its banner/plate/window — never on a border, never cut.
## 3D royal look: dark outline + drop shadow on every line.
func _text(t: String, centre: Vector2, fs: int, col := Color.WHITE,
		max_w := 680.0) -> Label:
	# Dec 19 (user screenshot 6529: "MIDDLE REWARD..." cut at both
	# edges on his phone): the label box was a FIXED 680 wide and
	# max_w could exceed the actual viewport. Now the effective
	# max width is capped by the real viewport minus safe margins,
	# the box is exactly that width, and its position is clamped
	# fully inside the viewport — no line can extend past either
	# edge at any size.
	var s := get_viewport_rect().size
	var eff_max := minf(max_w, s.x - 32.0)
	var font: Font = load("res://art/royal/Cinzel-Bold.ttf")
	var l := Label.new()
	l.text = t
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", font)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	l.add_theme_color_override("font_outline_color", Color(0.25, 0.1, 0.02))
	l.add_theme_constant_override("shadow_offset_x", 3)
	l.add_theme_constant_override("shadow_offset_y", 3)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# In the tree FIRST: get_minimum_size() is stale/zero before
	# that, which is how the line kept its big font and clipped.
	add_child(l)
	# Shrink by the label's REAL minimum width (font + outline):
	# get_string_size alone underestimated Cinzel and the MIDDLE
	# REWARD line overflowed its box and clipped at 360 wide.
	# Floor 7 so long lines still fit narrow viewports.
	while true:
		l.add_theme_font_size_override("font_size", fs)
		l.add_theme_constant_override("outline_size", clampi(fs / 6, 3, 9))
		if fs <= 7 or l.get_minimum_size().x <= eff_max:
			break
		fs -= 1
	var box_h := clampf(float(fs) * 1.6, 24.0, 80.0)
	var box_w := minf(max_w, s.x - 16.0)
	l.size = Vector2(box_w, box_h)
	l.position = Vector2(
		clampf(centre.x - box_w * 0.5, 8.0, maxf(8.0, s.x - 8.0 - box_w)),
		centre.y - box_h * 0.5)
	return l

## Flat text button, or wearing one of the user's button elements
## (tex given) with the label styled in — content_left shifts the
## text right of a baked glyph (the gold button's refresh mark).
func _button(t: String, rect: Rect2, fn: Callable, tex: Texture2D = null,
		fg := Color.WHITE, content_left := 14.0, target_fs := 40) -> Button:
	var b := Button.new()
	b.flat = tex == null
	b.text = t
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_color_override("font_color", fg)
	b.add_theme_color_override("font_hover_color", fg)
	b.add_theme_color_override("font_pressed_color", fg)
	b.add_theme_color_override("font_disabled_color", fg)
	if tex != null:
		var sb := StyleBoxTexture.new()
		sb.texture = tex
		sb.content_margin_left = content_left
		sb.content_margin_right = 14
		sb.content_margin_top = 6
		sb.content_margin_bottom = 6
		b.add_theme_stylebox_override("normal", sb)
		b.add_theme_stylebox_override("hover", sb)
		b.add_theme_stylebox_override("pressed", sb)
		b.add_theme_stylebox_override("disabled", sb)
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var dark_text := fg.get_luminance() < 0.45
	b.add_theme_color_override("font_outline_color", Color(0.1, 0.3, 0.05))
	b.add_theme_constant_override("outline_size", 8 if tex == null else 0)
	# 3D royal Cinzel on buttons too: carved light shadow under
	# dark-on-gold letters, dark shadow under gold-on-red.
	b.add_theme_color_override("font_shadow_color",
		Color(1.0, 0.96, 0.80, 0.65) if dark_text else Color(0.05, 0.01, 0.02, 0.85))
	b.add_theme_constant_override("shadow_offset_x", 2)
	b.add_theme_constant_override("shadow_offset_y", 2)
	b.z_index = 50
	b.position = rect.position
	b.size = rect.size
	# Shrink until the whole word sits inside the button element
	# (clear of its ornate borders), never spilling over the edge.
	# Dec 19: callers pass their design size as target_fs instead
	# of overriding font_size after (the override defeated this
	# fit and could spill on narrow viewports).
	var bfs := target_fs
	var bfont: Font = load("res://art/royal/Cinzel-Bold.ttf")
	while bfs > 14 and bfont.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT,
			-1, bfs).x > rect.size.x - content_left - 34.0:
		bfs -= 1
	b.add_theme_font_size_override("font_size", bfs)
	b.add_theme_font_override("font", load("res://art/royal/Cinzel-Bold.ttf"))
	add_child(b)
	b.pressed.connect(fn)
	b.button_down.connect(func() -> void:
		b.pivot_offset = b.size * 0.5
		b.create_tween().tween_property(b, "scale", Vector2(0.94, 0.94), 0.08))
	b.button_up.connect(func() -> void:
		b.create_tween().tween_property(b, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT))
	return b

func _clear() -> void:
	_sparkle_budget_used = 0 # sparkle systems die with the screen
	_ad_button = null
	_ad_label = null
	_x_button = null
	_exit_buttons = []
	_ped_labels = []
	_ped_buttons = []
	_ped_images = []
	_amount_label = null
	for c in get_children():
		c.queue_free()

func show_banner() -> void:
	_clear()
	_banner_active = true
	_freeze_ad_amount()
	if won:
		_show_win_banner()
		return
	# Dec 15 (user designs 6132 lose / 6137 win): LOSE = cracked
	# crowned shield + grey stars on the dark-red cracked bg, result
	# inside his gold frame, gold + red buttons. WIN = gold stars +
	# crowned trophy, reward inside the same frame. Elements are
	# his cutouts in art/lose_user/ + art/royal/. Flow unchanged:
	# auto-advances to Coin Rewards after 2.4s; CONTINUE goes there
	# now, HOME exits with the same finished signal as the VS page.
	var s := get_viewport_rect().size
	# Dec 19 (user screenshot 6529, WIN clipped left/right on his
	# phone while desktop 720x1640 fitted): scale derives from
	# BOTH viewport width and height with safe side margins and
	# NO scale floor (the old 0.62/0.60 floors forced oversize
	# elements on narrower/shorter viewports). Every element
	# width below is additionally hard-capped to the available
	# width, so nothing can extend past either edge at any size.
	var margin := clampf(s.x * 0.03, 12.0, 24.0)
	var avail_w := s.x - margin * 2.0
	# Height term keeps frame+ad+mode line clear of the button
	# row (0.83y) on short viewports too.
	var u := clampf(minf(avail_w / 644.0,
		(0.41 * s.y - 14.0) / 638.0), 0.15, 1.0)
	var bg := TextureRect.new()
	bg.texture = load("res://art/lose_user/bg.jpg" if not won else "res://art/royal/palace_bg.jpg")
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	if won:
		var veil := ColorRect.new()
		veil.color = Color(0.16, 0.02, 0.04, 0.45)
		veil.set_anchors_preset(Control.PRESET_FULL_RECT)
		veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(veil)
	# Hero: cracked shield (lose) / crowned trophy (win), drop-in.
	var hero_w := minf((560.0 if not won else 400.0) * u, avail_w * 0.94)
	var hero_h := hero_w * (472.0 / 729.0 if not won else 1.05)
	var hero := _img("res://art/lose_user/shield.png" if not won else "res://art/royal/trophy.png",
		Rect2(s.x * 0.5 - hero_w * 0.5, s.y * 0.055, hero_w, hero_h))
	hero.name = "LoseShield"
	hero.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hero.modulate.a = 0.0
	var hero_y := hero.position.y
	hero.position.y = hero_y - 70.0
	var htw := create_tween().bind_node(hero)
	htw.tween_property(hero, "position:y", hero_y, 0.55) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	htw.parallel().tween_property(hero, "modulate:a", 1.0, 0.35)
	htw.tween_callback(func() -> void: _bob(hero))
	# Stars under the hero: his grey trio on a loss, gold on a win.
	var stars_w := minf(440.0 * u, avail_w * 0.92)
	var stars := _img("res://art/lose_user/stars.png" if not won else "res://art/royal/stars.png",
		Rect2(s.x * 0.5 - stars_w * 0.5, s.y * 0.295, stars_w, stars_w * 161.0 / 448.0))
	stars.name = "LoseStars"
	stars.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	stars.pivot_offset = stars.size * 0.5
	stars.scale = Vector2(0.2, 0.2)
	stars.modulate.a = 0.0
	var stw := create_tween().bind_node(stars)
	stw.tween_interval(0.25)
	stw.tween_property(stars, "scale", Vector2.ONE, 0.5) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	stw.parallel().tween_property(stars, "modulate:a", 1.0, 0.3)
	if won:
		# Win stars keep sparkling (twinkle loop).
		stw.tween_callback(func() -> void:
			var tw2 := create_tween().bind_node(stars).set_loops()
			tw2.tween_property(stars, "scale", Vector2(1.06, 1.06), 0.45).set_trans(Tween.TRANS_SINE)
			tw2.tween_property(stars, "modulate", Color(1.25, 1.15, 0.85), 0.45)
			tw2.tween_property(stars, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_SINE)
			tw2.tween_property(stars, "modulate", Color.WHITE, 0.45))
	# Result frame (transparent centre) with the result text inside.
	# Dec 17 (user): lift the WHOLE bottom set up a bit, same as Win
	# (frame + lines + TAP line + WATCH AD + mode line + HOME/
	# CONTINUE together, spacing between them unchanged; the ad row
	# and mode line derive from frame_y, buttons use the same lift).
	var lift := 30.0 * u
	var frame_w := minf(620.0 * u, avail_w)
	var frame_h := frame_w * 401.0 / 634.0
	var frame_y := s.y * 0.42 - lift
	var frame := _img("res://art/lose_user/frame.png",
		Rect2(s.x * 0.5 - frame_w * 0.5, frame_y, frame_w, frame_h))
	frame.name = "LoseRewardsPanel"
	frame.stretch_mode = TextureRect.STRETCH_SCALE
	frame.modulate.a = 0.0
	var ftw := create_tween().bind_node(frame)
	ftw.tween_interval(0.4)
	ftw.tween_property(frame, "modulate:a", 1.0, 0.4)
	var lines: Array = []
	if won:
		lines = [
			["YOU WIN!", 58, Color(1, 0.85, 0.25)],
			[player_name + "  vs  " + opponent_name, 32, Color(0.98, 0.94, 0.86)],
			["◉  +" + str(win_coins) + " coins", 38, Color(1, 0.9, 0.4)],
			["Victory Chest waiting for you", 22, Color(0.98, 0.94, 0.86)],
		]
	else:
		lines = [
			["OPPONENT WINS", 46, Color(0.95, 0.92, 0.88)],
			[player_name + "  vs  " + opponent_name, 32, Color(0.98, 0.94, 0.86)],
			["Entry fee  ◉ " + str(entry_fee), 32, Color(1, 0.9, 0.4)],
			["Watch an ad for bonus coins", 26, Color(1, 0.86, 0.30)],
		]
	# Lines centred INSIDE the frame's inner window (top rail
	# ornament ends ~16% down, bottom rail starts ~86%): first
	# line clear below the top border, last clear above the
	# bottom border, every line fitted to the inner width.
	var line_y := frame_y + frame_h * 0.27
	for i in range(lines.size()):
		var spec: Array = lines[i]
		var lab := _text(String(spec[0]), Vector2(s.x * 0.5, line_y),
			int(float(spec[1]) * u) + 4, spec[2], frame_w * 0.80)
		lab.modulate.a = 0.0
		var ltw := create_tween().bind_node(lab)
		ltw.tween_interval(0.5 + 0.12 * float(i))
		ltw.tween_property(lab, "modulate:a", 1.0, 0.35)
		line_y += frame_h * 0.125
	# Buttons row: his gold (refresh glyph) + red elements.
	# Pair + gap hard-capped to viewport minus margins (Dec 19).
	var gap := clampf(28.0 * u, 10.0, 28.0)
	var btn_w := minf(290.0 * u, (avail_w - gap) * 0.5)
	var btn_h := btn_w * 114.0 / 309.0
	var btn_y := s.y * 0.83 - lift
	# Dec 17 fix5: HOME left / CONTINUE right — same sides as Win.
	var home := _button("HOME",
		Rect2(s.x * 0.5 - btn_w - gap * 0.5, btn_y, btn_w, btn_h),
		func() -> void: _banner_home(),
		load("res://art/lose_user/btn_red.png"), Color(1.0, 0.90, 0.58),
		14.0, int(34.0 * u) + 4)
	var cont := _button("CONTINUE",
		Rect2(s.x * 0.5 + gap * 0.5, btn_y, btn_w, btn_h),
		func() -> void: _banner_continue(),
		load("res://art/pass_user/claim.png"), Color(0.30, 0.14, 0.02),
		14.0, int(29.0 * u) + 4)
	PolishFx.gold_shimmer(cont, 3.5) # primary CTA only (Dec 18)
	for b in [cont, home]:
		b.modulate.a = 0.0
		var btw := create_tween().bind_node(b)
		btw.tween_interval(0.75)
		btw.tween_property(b, "modulate:a", 1.0, 0.35)
	_exit_buttons = [home, cont]
	# Dec 16 (user): WATCH AD on the Lose window for the small
	# amount; after it credits we return to THIS window with the
	# button disabled, and X still plays the long interstitial.
	# No auto-advance any more — the window waits for the player.
	var ad_w := minf(370.0 * u, avail_w * 0.92)
	var ad_h := ad_w * 720.0 / 1600.0
	var ad_y := frame_y + frame_h + 30.0 * u
	_ad_label = _text("Tap to earn bonus coins",
		Vector2(s.x * 0.5, ad_y - 14.0 * u), int(24.0 * u) + 3,
		Color(1, 0.86, 0.30), s.x * 0.86)
	_add_ad_button(Rect2(s.x * 0.5 - ad_w * 0.5, ad_y + 16.0 * u, ad_w, ad_h))
	if result_info != "":
		_text(result_info, Vector2(s.x * 0.5, ad_y + 16.0 * u + ad_h + 34.0 * u),
			int(21.0 * u) + 3, Color(0.98, 0.94, 0.86), s.x * 0.88)
	_add_x_button()
	_play("lose")

## Dec 15 15:25 (user design 6137_14_ot79 + elements 6148-6155):
## WIN page exactly like his image, built from separate elements:
## 3 gold stars on top, crowned trophy + laurel under them,
## confetti/coins/gems sparkle, rewards panel (his red banner plate
## = YOU WIN header, gold frame, coin/gem/chest pedestals with
## amounts on their plates), red HOME + gold CONTINUE buttons.
## Everything animated (star pops + chime, trophy bob, shimmer
## sweep, twinkles), Cinzel numbers, safe area, fits 720x1280 too.
## Flow unchanged: CONTINUE/auto -> Coin Rewards bonus-% ad ->
## Ads Break -> Victory Chest; HOME exits finished.
func _show_win_banner() -> void:
	var s := get_viewport_rect().size
	# Dec 17 fix5: scale so HOME/CONTINUE end above the bottom edge
	# on short phones too (they were cut at 720x1280).
	# Dec 19 (user screenshot 6529: pedestals, hint line and
	# HOME/CONTINUE clipped left/right on his phone): scale from
	# BOTH width and height with safe side margins, NO 0.60 floor,
	# and every element width hard-capped to the available width
	# below — genuinely responsive, not tuned to one size.
	var margin := clampf(s.x * 0.03, 12.0, 24.0)
	var avail_w := s.x - margin * 2.0
	var u := clampf(minf((s.y - 96.0) / 1565.0, avail_w / 676.0),
		0.15, 1.0)
	var bg := TextureRect.new()
	bg.texture = load("res://art/win_user/bg.jpg")
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	# Dec 17 (user 10:10): trophy+stars a bit smaller (~11%) and the
	# WHOLE bottom set (rewards panel + TAP line + WATCH AD + HOME/
	# CONTINUE, spacing unchanged) moved up with clear space below
	# the buttons — it sat too low. The panel derives from the hero
	# height, so the smaller hero lifts the whole set together; the
	# hero itself sits 20u lower so top/bottom margins balance.
	var hero_top := RoyalUi.SAFE_TOP + s.y * 0.018 + 20.0 * u
	# Warm glow behind trophy/stars.
	var glow_w := minf(620.0 * u, avail_w)
	var glow := _img("res://art/win_user/glow.png",
		Rect2(s.x * 0.5 - glow_w * 0.5, hero_top - 40.0 * u, glow_w, glow_w))
	glow.stretch_mode = TextureRect.STRETCH_SCALE
	var gtw := create_tween().bind_node(glow).set_loops()
	gtw.tween_property(glow, "modulate:a", 0.55, 1.1).set_trans(Tween.TRANS_SINE)
	gtw.tween_property(glow, "modulate:a", 1.0, 1.1).set_trans(Tween.TRANS_SINE)
	# 3 stars (his element), pop in one by one with a chime each,
	# then keep sparkling (scale + brightness twinkle).
	var stars_w := minf(516.0 * u, avail_w * 0.92)
	var stars := _img("res://art/win_user/stars.png",
		Rect2(s.x * 0.5 - stars_w * 0.5, hero_top,
			stars_w, stars_w * 483.0 / 924.0))
	stars.name = "WinStars"
	stars.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	stars.pivot_offset = stars.size * 0.5
	stars.scale = Vector2(0.15, 0.15)
	stars.modulate.a = 0.0
	var stw := create_tween().bind_node(stars)
	stw.tween_interval(0.15)
	stw.tween_callback(func() -> void: _play("tap"))
	stw.tween_property(stars, "scale", Vector2.ONE, 0.55) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	stw.parallel().tween_property(stars, "modulate:a", 1.0, 0.3)
	stw.tween_callback(func() -> void:
		_play("win")
		var tw2 := create_tween().bind_node(stars).set_loops()
		tw2.tween_property(stars, "scale", Vector2(1.05, 1.05), 0.5).set_trans(Tween.TRANS_SINE)
		tw2.parallel().tween_property(stars, "modulate", Color(1.3, 1.18, 0.85), 0.5)
		tw2.tween_property(stars, "scale", Vector2.ONE, 0.5).set_trans(Tween.TRANS_SINE)
		tw2.parallel().tween_property(stars, "modulate", Color.WHITE, 0.5))
	# Crowned trophy + laurel, drops in, then sparkles AND pulses
	# big-small like the stars (user Dec 17 10:10).
	var tro_w := minf(525.0 * u, avail_w * 0.94)
	var tro_y := hero_top + stars_w * 483.0 / 924.0 - 64.0 * u
	var trophy := _img("res://art/win_user/trophy.png",
		Rect2(s.x * 0.5 - tro_w * 0.5, tro_y, tro_w, tro_w * 951.0 / 926.0))
	trophy.name = "WinTrophy"
	trophy.pivot_offset = trophy.size * 0.5
	trophy.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	trophy.modulate.a = 0.0
	trophy.position.y = tro_y - 80.0
	var ttw := create_tween().bind_node(trophy)
	ttw.tween_interval(0.35)
	ttw.tween_property(trophy, "position:y", tro_y, 0.6) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	ttw.parallel().tween_property(trophy, "modulate:a", 1.0, 0.35)
	ttw.tween_callback(func() -> void:
		_play("coin_drop")
		_trophy_pulse(trophy))
	# Twinkling sparkle stars around trophy (shimmer/sparkle Dec 14).
	for i in range(14):
		var sp := _text("✦", Vector2(s.x * (0.10 + 0.80 * fmod(float(i) * 0.37, 1.0)),
			s.y * (0.05 + 0.42 * fmod(float(i) * 0.53, 1.0))),
			int(26.0 * u) + 8, Color(1, 0.85, 0.35), 72.0)
		sp.name = "Sparkle"
		sp.add_theme_constant_override("outline_size", 0)
		sp.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
		sp.pivot_offset = sp.size * 0.5
		sp.modulate.a = 0.0
		var tw3 := create_tween().bind_node(sp).set_loops()
		tw3.tween_interval(0.12 * float(i % 5))
		tw3.tween_property(sp, "modulate:a", 1.0, 0.35)
		tw3.parallel().tween_property(sp, "scale", Vector2(1.35, 1.35), 0.35)
		tw3.tween_property(sp, "modulate:a", 0.15, 0.45)
		tw3.parallel().tween_property(sp, "scale", Vector2(0.7, 0.7), 0.45)
	# Rewards panel: deep-red body + his gold frame, banner plate
	# header overlapping the top edge like the design.
	var panel_w := minf(avail_w, 660.0 * u + 40.0)
	var panel_h := 400.0 * u
	var panel_y := tro_y + tro_w * 951.0 / 926.0 + 44.0 * u
	var body := ColorRect.new()
	body.color = Color(0.23, 0.012, 0.04, 0.97)
	body.position = Vector2(s.x * 0.5 - panel_w * 0.5 + 14, panel_y + 14)
	body.size = Vector2(panel_w - 28, panel_h - 28)
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(body)
	var frame := _img("res://art/lose_user/frame.png",
		Rect2(s.x * 0.5 - panel_w * 0.5, panel_y, panel_w, panel_h))
	frame.name = "WinRewardsPanel"
	frame.stretch_mode = TextureRect.STRETCH_SCALE
	var ban_w := minf(470.0 * u, avail_w * 0.96)
	var banner := _img("res://art/win_user/banner.png",
		Rect2(s.x * 0.5 - ban_w * 0.5, panel_y - ban_w * 234.0 / 940.0 * 0.62,
			ban_w, ban_w * 234.0 / 940.0))
	banner.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	# YOU WIN! exactly centred in the banner's maroon plate
	# (plate centre = 49% of the banner image height), fitted to
	# the plate's inner width so no letter touches the gold border.
	var ban_h := ban_w * 234.0 / 940.0
	var title := _text("YOU WIN!", Vector2(s.x * 0.5,
		panel_y - ban_h * 0.62 + ban_h * 0.49),
		int(38.0 * u) + 4, Color(1, 0.86, 0.30), ban_w * 0.68)
	title.pivot_offset = title.size * 0.5
	var titw := create_tween().bind_node(title).set_loops()
	titw.tween_property(title, "scale", Vector2(1.03, 1.03), 0.7).set_trans(Tween.TRANS_SINE)
	titw.tween_property(title, "scale", Vector2.ONE, 0.7).set_trans(Tween.TRANS_SINE)
	# Names INSIDE the rewards window: below the frame's top rail
	# ornament (~16% of panel height), above the pedestals.
	_text(player_name + "  vs  " + opponent_name,
		Vector2(s.x * 0.5, panel_y + panel_h * 0.27), int(26.0 * u) + 4,
		Color(0.98, 0.94, 0.86), panel_w * 0.78)
	if result_info != "":
		_text(result_info, Vector2(s.x * 0.5, panel_y + panel_h * 0.345),
			int(20.0 * u) + 3, Color(0.98, 0.94, 0.86), panel_w * 0.80)
	# Fix 7: middle pedestal claims the gems shown on it; the
	# ad extra is ONLY the WATCH AD button below.
	var hint := _text("Tap a reward to claim it",
		Vector2(s.x * 0.5, panel_y + panel_h * 0.42), int(22.0 * u) + 3,
		Color(1, 0.86, 0.30), panel_w * 0.78)
	hint.pivot_offset = hint.size * 0.5
	var htw2 := create_tween().bind_node(hint).set_loops()
	htw2.tween_property(hint, "scale", Vector2(1.05, 1.05), 0.6).set_trans(Tween.TRANS_SINE)
	htw2.tween_property(hint, "scale", Vector2.ONE, 0.6).set_trans(Tween.TRANS_SINE)
	# Three pedestals with the REAL amounts on their gold plates:
	# coins = the actual pot (or doubled amount), gems = the small
	# gems_for_pot amount, chest = only when a slot really took it.
	_ped_labels = []
	_ped_buttons = []
	_ped_images = []
	var peds := [
		["res://art/win_user/ped_coins.png", "+" + _fmt(win_coins)],
		["res://art/win_user/ped_gems.png", "+" + str(win_gems)],
		["res://art/win_user/ped_chest.png", "CHEST" if chest_awarded else "FULL"],
	]
	var col_w := panel_w / 3.0
	for i in range(3):
		var pw := col_w - 8.0
		var ph := pw * 0.98
		var px := s.x * 0.5 - panel_w * 0.5 + col_w * float(i) + 4.0
		var py := panel_y + panel_h - ph - 30.0 * u
		var ped := _img(peds[i][0], Rect2(px, py, pw, ph))
		_ped_images.append(ped)
		ped.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ped.pivot_offset = ped.size * 0.5
		ped.scale = Vector2(0.3, 0.3)
		ped.modulate.a = 0.0
		var ptw := create_tween().bind_node(ped)
		ptw.tween_interval(0.85 + 0.22 * float(i))
		ptw.tween_callback(func() -> void: _play("tap"))
		ptw.tween_property(ped, "scale", Vector2.ONE, 0.45) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		ptw.parallel().tween_property(ped, "modulate:a", 1.0, 0.3)
		ptw.tween_callback(func() -> void: _bob(ped))
		# Amount centred on the pedestal's gold plate as DRAWN
		# (keep-aspect letterboxes the image inside its box; the
		# plate centre sits at ~85.5% of the drawn image height)
		# and fitted to the plate width — never cut at the bottom
		# or spilling over the plate borders (user Dec 15 16:25).
		var tex_size := Vector2.ZERO
		if ped.texture != null:
			tex_size = (ped.texture as Texture2D).get_size()
		var drawn_h := pw * tex_size.y / tex_size.x if tex_size.x > 0.0 else ph
		var plate_y := py + (ph - drawn_h) * 0.5 + drawn_h * 0.855
		var amt := _text(peds[i][1], Vector2(px + pw * 0.5, plate_y),
			int([27.0, 20.0, 24.0][i] * u) + 3, Color(0.32, 0.16, 0.02),
			pw * 0.60)
		amt.add_theme_color_override("font_shadow_color", Color(1, 0.95, 0.75, 0.6))
		amt.add_theme_constant_override("outline_size", 0)
		_ped_labels.append(amt)
		# The whole pedestal is the claim button (user Dec 15):
		# transparent, press squash + sparkle, credits once.
		var claim_btn := Button.new()
		claim_btn.flat = true
		claim_btn.focus_mode = Control.FOCUS_NONE
		claim_btn.position = Vector2(px, py)
		claim_btn.size = Vector2(pw, ph)
		claim_btn.z_index = 40
		add_child(claim_btn)
		_ped_buttons.append(claim_btn)
		var idx := i
		claim_btn.pressed.connect(func() -> void:
			if not is_instance_valid(ped):
				return
			if _ad_busy or _exit_busy or _finished_sent:
				return # disabled while an ad loads/plays (fix 7)
			ped.pivot_offset = ped.size * 0.5
			var sq := create_tween().bind_node(ped)
			sq.tween_property(ped, "scale", Vector2(0.92, 0.92), 0.08)
			sq.tween_property(ped, "scale", Vector2.ONE, 0.22) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			_sparkles(Vector2(px + pw * 0.5, py + ph * 0.45), Vector2(pw * 0.42, ph * 0.35))
			_play("tap")
			if idx == 0:
				claim_coins()
			elif idx == 1:
				# Fix 7 (user tapped middle gems/chest in 4P win,
				# app froze/exited): middle pedestal claims the
				# gems shown on it (+ tick), NEVER starts an ad.
				# The ad extra is only the WATCH AD button.
				claim_gems()
			else:
				claim_chest())
	# Shimmer sweep across the panel (Dec 14 shimmer), looping.
	var shimmer := ColorRect.new()
	shimmer.name = "PanelShimmer"
	shimmer.color = Color(1, 0.95, 0.8, 0.055)
	shimmer.size = Vector2(56.0 * u, panel_h)
	shimmer.position = Vector2(s.x * 0.5 - panel_w * 0.5 - 120.0, panel_y)
	shimmer.rotation = 0.35
	shimmer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shimmer)
	var shtw := create_tween().bind_node(shimmer).set_loops()
	shtw.tween_interval(1.6)
	shtw.tween_property(shimmer, "position:x",
		s.x * 0.5 + panel_w * 0.5 + 40.0, 0.9).set_trans(Tween.TRANS_SINE)
	shtw.tween_callback(func() -> void:
		shimmer.position.x = s.x * 0.5 - panel_w * 0.5 - 120.0)
	# WATCH AD row under the MIDDLE pedestal (Dec 16): his exact
	# button, amount labelled above it, disabled after crediting.
	var ad_w := minf(320.0 * u, avail_w * 0.92)
	var ad_h := ad_w * 720.0 / 1600.0
	var ad_y := panel_y + panel_h + 16.0 * u
	_ad_label = _text("Tap to earn extra coins",
		Vector2(s.x * 0.5, ad_y - 12.0 * u), int(24.0 * u) + 3,
		Color(1, 0.86, 0.30), s.x * 0.88)
	_add_ad_button(Rect2(s.x * 0.5 - ad_w * 0.5, ad_y + 8.0 * u, ad_w, ad_h))
	_add_x_button()
	# Buttons: red HOME left, gold CONTINUE right (his elements).
	# Both exit through the long interstitial, exactly like X.
	# Pair + gap hard-capped to viewport minus margins (Dec 19:
	# HOME/CONTINUE were cut at both edges in screenshot 6529).
	var gap := clampf(24.0 * u, 10.0, 24.0)
	var btn_w := minf(300.0 * u, (avail_w - gap) * 0.5)
	var btn_h := btn_w * 114.0 / 310.0
	var btn_y := ad_y + 8.0 * u + ad_h + 6.0 * u
	var home := _button("HOME",
		Rect2(s.x * 0.5 - btn_w - gap * 0.5, btn_y, btn_w, btn_h),
		func() -> void: _banner_home(),
		load("res://art/lose_user/btn_red.png"), Color(1.0, 0.90, 0.58),
		14.0, int(34.0 * u) + 4)
	var cont := _button("CONTINUE",
		Rect2(s.x * 0.5 + gap * 0.5, btn_y, btn_w, btn_h),
		func() -> void: _banner_continue(),
		load("res://art/win_user/btn_gold.png"), Color(0.30, 0.14, 0.02),
		14.0, int(30.0 * u) + 4)
	PolishFx.gold_shimmer(cont, 3.5) # primary CTA only (Dec 18)
	_exit_buttons = [home, cont]
	_confetti()
	_sparkles(Vector2(s.x * 0.5, s.y * 0.22), Vector2(280, 240))
	_sparkles(Vector2(s.x * 0.5, panel_y + panel_h * 0.5), Vector2(panel_w * 0.4, panel_h * 0.35))
	_play("cheer")
	_refresh_pedestals()
	# No auto-advance on a win: he taps the rewards to claim them,
	# then CONTINUE/HOME (leaving claims anything unclaimed).

func _fmt(n: int) -> String:
	var txt := str(n)
	var out := ""
	while txt.length() > 3:
		out = "," + txt.right(3) + out
		txt = txt.left(txt.length() - 3)
	return txt + out

## Dec 16 (user): CONTINUE/HOME/X all leave the same way — long
## interstitial first, exit only after it finishes. The old Coin
## Rewards spinner page is no longer in this path (the optional
## ad now lives on the Win/Lose window itself).
func _banner_continue() -> void:
	request_exit()

func _banner_home() -> void:
	request_exit()

func _confetti() -> void:
	var p := CPUParticles2D.new()
	var s := get_viewport_rect().size
	p.position = Vector2(s.x * 0.5, -20)
	p.amount = 110 # Dec 16 freeze cap (was 160)
	p.lifetime = 2.4
	p.one_shot = true
	p.explosiveness = 0.9
	p.direction = Vector2(0, 1)
	p.spread = 55.0
	p.initial_velocity_min = 260.0
	p.initial_velocity_max = 520.0
	p.gravity = Vector2(0, 420)
	p.color_ramp = _ramp()
	# Dec 18: soft round confetti motes, not hard squares (the
	# multi-colour ramp stays; only texture + scale curve added).
	p.texture = PolishFx.soft_texture()
	p.scale_amount_curve = PolishFx.soft_curve()
	p.scale_amount_min = 12.0 / 64.0
	p.scale_amount_max = 22.0 / 64.0
	add_child(p)
	p.emitting = true

func _ramp() -> Gradient:
	var g := Gradient.new()
	g.set_color(0, Color(1, 0.8, 0.2))
	g.add_point(0.35, Color(0.95, 0.25, 0.35))
	g.add_point(0.7, Color(0.25, 0.8, 0.45))
	g.set_color(1, Color(0.3, 0.6, 1))
	return g

## Dec 18 graphics quality: sparkle systems used to stack 2-4
## continuous 28-particle emitters per result screen (plus one
## per ad-button release) and never free until screen exit.
## Budget: <= 80 sparkle particles alive per screen (Gemini
## budget); later systems shrink, then skip. Reset in _clear.
var _sparkle_budget_used := 0
const SPARKLE_BUDGET := 80

func _sparkles(centre: Vector2, spread: Vector2) -> void:
	var amount := mini(28, SPARKLE_BUDGET - _sparkle_budget_used)
	if amount < 8:
		return # budget spent — no stacked emitters
	_sparkle_budget_used += amount
	var p := CPUParticles2D.new()
	p.position = centre
	p.amount = amount # Dec 16 freeze cap 28, Dec 18 screen budget 80
	p.lifetime = 1.6
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = spread
	p.direction = Vector2(0, -1)
	p.spread = 40.0
	p.initial_velocity_min = 30.0
	p.initial_velocity_max = 90.0
	p.gravity = Vector2(0, -40)
	p.color = Color(1, 0.85, 0.3)
	PolishFx.apply_soft(p, 12.0, 24.0) # soft round motes (Dec 18)
	add_child(p)
	p.emitting = true

## Dec 17 (user): the trophy sparkles AND pulses big-small, like
## the stars. Gentle sine scale 1.0 <-> 1.03 about its centre plus
## a soft brightness swell, looping; sparkles + glow keep running
## around it. One bound tween, no particles — freeze-safe.
func _trophy_pulse(node: Control) -> void:
	if node == null or not is_instance_valid(node):
		return
	node.pivot_offset = node.size * 0.5
	var tw := create_tween().bind_node(node).set_loops()
	tw.tween_property(node, "scale", Vector2(1.03, 1.03), 0.85).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_property(node, "modulate", Color(1.08, 1.04, 0.96), 0.85).set_trans(Tween.TRANS_SINE)
	tw.tween_property(node, "scale", Vector2.ONE, 0.85).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_property(node, "modulate", Color.WHITE, 0.85).set_trans(Tween.TRANS_SINE)

func _bob(node: Control) -> void:
	if node == null or not is_instance_valid(node):
		return
	node.pivot_offset = node.size * 0.5
	var tw := create_tween().bind_node(node).set_loops()
	tw.tween_property(node, "scale", Vector2(1.03, 1.03), 0.7).set_trans(Tween.TRANS_SINE)
	tw.tween_property(node, "scale", Vector2.ONE, 0.7).set_trans(Tween.TRANS_SINE)

func _play(kind: String) -> void:
	# Own synthesized sounds via Sfx autoload (methods: win, tap,
	# cheer, coin_drop, foul...). "lose"/"chest" map to nearest.
	var sfx = get_node_or_null("/root/Sfx")
	if sfx == null:
		return
	var m := kind
	if kind == "lose":
		m = "foul"
	elif kind == "chest":
		m = "coin_drop"
	if sfx.has_method(m):
		sfx.call(m)

func show_coin_rewards() -> void:
	_clear()
	_bg()
	var s := get_viewport_rect().size
	var w := s.x * 0.86
	var panel := _img("res://art/winlose_dec12/coin-rewards-panel.png",
		Rect2(s.x * 0.5 - w * 0.5, s.y * 0.16, w, w * 1.09))
	# no panel bob: text is separate, must move WITH image or not at all
	_sparkles(Vector2(s.x * 0.5, s.y * 0.16 + w * 0.42), Vector2(w * 0.32, w * 0.16))
	# Every line centred in its own plate/bar of the panel art
	# (ribbon 11.5% / dark bar 71% / green pill 86% of panel
	# height = w*1.09) and fitted inside it — nothing on borders.
	_text("Coin Rewards", Vector2(s.x * 0.5, s.y * 0.16 + w * 0.125), 48, Color.WHITE, w * 0.62)
	_amount_label = _text("", Vector2(s.x * 0.5, s.y * 0.16 + w * 0.560), 56, Color(1, 0.9, 0.4), w * 0.70)
	_pct_label = _text("", Vector2(s.x * 0.5, s.y * 0.16 + w * 0.636), 38, Color.WHITE, w * 0.70)
	_text("Get extra coins by watching an ad" if won else "Watch an ad for entry-fee refund",
		Vector2(s.x * 0.5, s.y * 0.16 + w * 0.729), 27, Color(0.95, 0.9, 0.8), w * 0.76)
	var collect_w := minf(300.0, s.x - 48.0)
	_button("Collect  ▶ AD", Rect2(s.x * 0.5 - collect_w * 0.5, s.y * 0.16 + w * 0.877 - 36, collect_w, 72),
		func() -> void:
			# Freeze the spinner: the amount shown at this tap is
			# the exact amount credited when the ad earns.
			_bonus_pct = _pct
			_bonus_amount = bonus_for(_base_amount(), _pct)
			show_ads_break("bonus" if won else "refund"))
	# Dec 16 (user): X also shows an ad first — it closes only AFTER
	# the ad (no bonus/refund granted on the X path).
	_button("✕", Rect2(s.x - 88, 36 + RoyalUi.SAFE_TOP, 72, 72), func() -> void:
		_bonus_amount = -1
		show_ads_break("close"))
	_update_amount()

func _base_amount() -> int:
	if not won:
		return entry_fee
	return bonus_base if bonus_base > 0 else win_coins

func _update_amount() -> void:
	if _amount_label == null:
		return
	var amt := bonus_for(_base_amount(), _pct)
	_amount_label.text = _fmt(amt)
	_pct_label.text = ("Bonus " if won else "Refund ") + str(_pct) + "%"

func _process(delta: float) -> void:
	if _amount_label == null or not is_instance_valid(_amount_label):
		return
	_t += delta
	if _t > 0.16:
		_t = 0.0
		# Dec 16 (user): EVERY value shows — 10,20,...,100 then back
		# down. Index-based (the old find(_pct) stuck at 90<->100).
		var steps := [10, 20, 30, 40, 50, 60, 70, 80, 90, 100, 90, 80, 70, 60, 50, 40, 30, 20]
		_pct_index = (_pct_index + 1) % steps.size()
		_pct = steps[_pct_index]
		_update_amount()

func show_ads_break(kind: String) -> void:
	_in_ads_break = true
	_ads_break_kind = kind
	_amount_label = null
	_clear()
	_bg()
	var s := get_viewport_rect().size
	var w := s.x * 0.8
	_img("res://art/winlose_dec12/ads-break.png",
		Rect2(s.x * 0.5 - w * 0.5, s.y * 0.2, w, w * 1.09))
	_text("Ads Break", Vector2(s.x * 0.5, s.y * 0.2 - 52), 52, Color(1, 0.86, 0.30), w * 0.8)
	# Subtitle centred inside the panel's dark bar (83% of panel
	# height), fitted to the bar — never across the gold border.
	_text("Please wait while an ad is being set up", Vector2(s.x * 0.5, s.y * 0.2 + w * 1.09 * 0.83 - 30), 30, Color(0.98, 0.94, 0.86), w * 0.74)
	if _bonus_amount >= 0 and (kind == "bonus" or kind == "refund"):
		_text(("%s +%s coins after the ad" % ["Bonus" if won else "Refund", _fmt(_bonus_amount)]),
			Vector2(s.x * 0.5, s.y * 0.2 + w * 1.09 + 46), 30, Color(1, 0.9, 0.4), w * 0.9)
	_button("✕", Rect2(s.x - 88, 36 + RoyalUi.SAFE_TOP, 72, 72), func() -> void: ad_finished())
	emit_signal("ad_requested", kind)
	# never get stuck: if ad never returns, move on after 10s
	get_tree().create_timer(10.0).timeout.connect(func() -> void:
		if is_instance_valid(self) and _in_ads_break:
			ad_finished())

func ad_finished() -> void:
	if not _in_ads_break:
		return
	_in_ads_break = false
	# Dec 16 audit (user): Coin Rewards X shows an ad first and
	# closes right after it — no chest page in between. Collect
	# (bonus/refund) still continues to the chest as before.
	if _ads_break_kind == "close":
		finish_flow()
		return
	show_chest()

func show_chest() -> void:
	_clear()
	_bg()
	var s := get_viewport_rect().size
	var w := s.x * 0.84
	var chest := _img("res://art/winlose_dec12/" + ("victory-chest.png" if won else "support-chest.png"),
		Rect2(s.x * 0.5 - w * 0.5, s.y * 0.18, w, w))
	_bob(chest)
	_sparkles(Vector2(s.x * 0.5, s.y * 0.18 + w * 0.45), Vector2(w * 0.36, w * 0.3))
	_text("Victory Chest" if won else "Support Chest", Vector2(s.x * 0.5, s.y * 0.14), 56, Color(1, 0.9, 0.4))
	_play("chest")
	var watch_w := minf(340.0, s.x - 48.0)
	_button("Watch  ▶ AD", Rect2(s.x * 0.5 - watch_w * 0.5, s.y * 0.18 + w + 30, watch_w, 100),
		func() -> void:
			emit_signal("ad_requested", "chest" if won else "support")
			get_tree().create_timer(6.0).timeout.connect(func() -> void: finish_flow()),
		load("res://art/win_user/btn_gold.png"), Color(0.30, 0.14, 0.02))
	_button("✕", Rect2(s.x - 96, 60 + RoyalUi.SAFE_TOP, 80, 80), func() -> void: request_exit())

## Dec 16 (user): the OLD Winner VS page is REMOVED — after the
## chest the flow finishes straight to Home. The proper Win/Lose
## banner at the start of this flow is the result page.
func finish_flow() -> void:
	if _finished_sent:
		return
	_finished_sent = true
	if won:
		claim_all_rewards()
	emit_signal("finished", won, total_coins_credited() if won else _credited_coins)

## Kept name for old callers/tests: never shows the old page.
func show_vs() -> void:
	finish_flow()
