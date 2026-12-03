class_name NotEnoughCoinsPopup
extends Control

## "Not enough Coins?" offer (v10-lucky). Shown when the player's
## coins are short for a stage / stake entry fee — instead of a plain
## refusal. Two ways back, both free, both already in the game:
##
##   * WATCH AD — a rewarded ad (the normal ad-ladder grant, via Main)
##   * DAILY BONUS — the daily bonus, claimed by watching its ad
##     (via Main, the existing daily flow)
##
## NO cash offers, NO prices, NO "get more" deals of any kind — the
## popup has no buy button at all. All art is ours (UiKit popups,
## flat colours). Main wires the two signals and closes the popup;
## the popup itself never grants coins and never shows an ad.

signal closed
signal watch_ad_chosen
signal daily_bonus_chosen

## Coins still needed for the fee (0 when the player can afford it).
## Pure — unit-tested.
static func shortfall(balance: int, fee: int) -> int:
	return maxi(0, fee - balance)

## True exactly when the player cannot afford the fee.
static func should_show(balance: int, fee: int) -> bool:
	return balance < fee

var fee := 0
var watch_button: Button = null
var daily_button: Button = null
var body_label: Label = null

func setup(fee_amount: int) -> void:
	fee = fee_amount
	var balance := Save.coins
	var need := shortfall(balance, fee)
	UiKit.full_rect(self)
	var pop: Dictionary = UiKit.popup_window("Not enough Coins?", Vector2(580, 400))
	add_child(pop["dim"])
	var box: VBoxContainer = pop["box"]
	body_label = UiKit.body_label("This entry costs ◉ %d — you have ◉ %d. You need ◉ %d more." % [fee, balance, need], 22)
	body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(body_label)
	# v10.1: the shortfall as a big gold amount display (video style).
	var need_display := UiKit.amount_display("◉ %d more" % need, 40)
	need_display.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(need_display)
	box.add_child(UiKit.muted_label("Earn coins with a short ad or your daily bonus — nothing to buy.", 17))
	watch_button = UiKit.gold_button("WATCH AD — EARN COINS", 24)
	watch_button.custom_minimum_size = Vector2(0, 72)
	watch_button.pressed.connect(func() -> void: watch_ad_chosen.emit())
	box.add_child(watch_button)
	if Save.can_claim_daily():
		daily_button = UiKit.gold_button("DAILY BONUS +%d — WATCH AD" % Save.daily_bonus_amount(), 24)
	else:
		daily_button = UiKit.dark_button("DAILY BONUS — ALREADY CLAIMED", 22)
		daily_button.disabled = true
	daily_button.custom_minimum_size = Vector2(0, 72)
	daily_button.pressed.connect(func() -> void:
		if Save.can_claim_daily():
			daily_bonus_chosen.emit())
	box.add_child(daily_button)
	var close := UiKit.dark_button("CLOSE", 22)
	close.custom_minimum_size = Vector2(0, 64)
	close.pressed.connect(func() -> void:
		closed.emit()
		queue_free())
	box.add_child(close)
	pop["close"].pressed.connect(func() -> void:
		closed.emit()
		queue_free())
