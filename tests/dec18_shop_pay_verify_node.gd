extends Node
## Dec 18 (user shop video: every item added free on tap). Money
## packs granted free, so free gems paid for coins/chests. Now:
## coin packs + chests deduct gems or refuse, money items grant
## only through real Play Billing (not wired: refuse, grant
## nothing), free 500 once a day, NO ADS really suppresses forced
## ads, equipment never double-charges.
## xvfb-run godot --resolution 720x1640 --path . res://tests/dec18_shop_pay_verify.tscn -- <outdir>
const SAVE_PATH := "user://bms_carrom_save.cfg"
var OUT := "/tmp/shoppay"
var _pass := 0
var _fail := 0
var _saved_cfg := ""
var _had_save := false
func _check(nm: String, ok: bool, detail: String = "") -> void:
	if ok:
		_pass += 1
		print("PASS: ", nm)
	else:
		_fail += 1
		print("FAIL: ", nm, " ", detail)
func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame
func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		OUT = args[0]
	DirAccess.make_dir_recursive_absolute(OUT)
	_had_save = FileAccess.file_exists(SAVE_PATH)
	if _had_save:
		_saved_cfg = FileAccess.get_file_as_string(SAVE_PATH)
	_run()
func _reset(coins: int, gems: int) -> void:
	Save.coins = coins
	Save.gems = gems
	Save.ad_free_until = 0
	Save.ad_free_last_buy = 0
	Save.shop_free_claim = ""
	Save.save_now()
func _run() -> void:
	await _frames(2)
	# Money items: every gem pack + starter refuses, grants nothing.
	for gp in ShopData.GEM_PACKS:
		_reset(1000, 7)
		var r := ShopData.buy_money_item(Save, String(gp["label"]), String(gp["price"]))
		_check("money pack %s no free grant" % gp["label"],
			not bool(r["ok"]) and Save.gems == 7 and Save.coins == 1000, str(r))
	_reset(1000, 7)
	var rs := ShopData.buy_money_item(Save, String(ShopData.STARTER_PACK["label"]),
		String(ShopData.STARTER_PACK["price"]))
	_check("starter pack no free grant", not bool(rs["ok"])
		and Save.gems == 7 and Save.coins == 1000, str(rs))
	# Coin packs: short refuses untouched; exact balance deducts.
	for cp in ShopData.COIN_PACKS:
		_reset(0, int(cp["gems"]) - 1)
		var r1 := ShopData.buy_coin_pack(Save, int(cp["coins"]))
		_check("coin pack %s refused when short" % cp["label"],
			not bool(r1["ok"]) and Save.gems == int(cp["gems"]) - 1 and Save.coins == 0, str(r1))
		_reset(0, int(cp["gems"]))
		var r2 := ShopData.buy_coin_pack(Save, int(cp["coins"]))
		_check("coin pack %s deducts gems" % cp["label"],
			bool(r2["ok"]) and Save.gems == 0 and Save.coins == int(cp["coins"]), str(r2))
	_reset(0, 999)
	var ru := ShopData.buy_coin_pack(Save, 500)
	_check("unknown coin amount refused", not bool(ru["ok"])
		and Save.gems == 999 and Save.coins == 0, str(ru))
	# Chests cost gems.
	for ch in ShopData.CHESTS:
		_reset(0, int(ch["gems"]) - 1)
		var r1 := ShopData.buy_chest(Save, int(ch["gems"]))
		_check("chest %s refused when short" % ch["name"],
			not bool(r1["ok"]) and Save.coins == 0, str(r1))
		_reset(0, int(ch["gems"]))
		var r2 := ShopData.buy_chest(Save, int(ch["gems"]))
		_check("chest %s deducts gems" % ch["name"],
			bool(r2["ok"]) and Save.gems == 0 and Save.coins == int(ch["coins"]), str(r2))
	# Free 500: once a day only.
	_reset(0, 0)
	var f1 := ShopData.claim_free_coins(Save)
	var f2 := ShopData.claim_free_coins(Save)
	_check("free 500 once a day", bool(f1["ok"]) and not bool(f2["ok"])
		and Save.coins == 500, "%s %s" % [f1, f2])
	# NO ADS: short refuses, buy grants real window, active +
	# cooldown refuse without taking coins, Ads gate honours it.
	_reset(99999, 0)
	var a1 := ShopData.buy_adfree(Save)
	_check("adfree refused when short", not bool(a1["ok"]) and Save.coins == 99999, str(a1))
	_reset(250000, 0)
	var now := int(Time.get_unix_time_from_system())
	var a2 := ShopData.buy_adfree(Save, now)
	_check("adfree buy deducts + grants hour", bool(a2["ok"])
		and Save.coins == 150000 and Save.ad_free_active(now + 60)
		and not Save.ad_free_active(now + 3700), str(a2))
	var a3 := ShopData.buy_adfree(Save, now + 60)
	_check("adfree active refuses, no charge", not bool(a3["ok"])
		and Save.coins == 150000, str(a3))
	var a4 := ShopData.buy_adfree(Save, now + 7200)
	_check("adfree 2-day cooldown refuses, no charge", not bool(a4["ok"])
		and Save.coins == 150000, str(a4))
	var a5 := ShopData.buy_adfree(Save, now + ShopData.ADFREE_COOLDOWN + 1)
	_check("adfree buyable after 2 days", bool(a5["ok"]) and Save.coins == 50000, str(a5))
	Save.ad_free_until = now + 3600
	_check("Ads forced gate off during adfree, rewarded stays",
		not Ads._forced_ads_allowed() and Ads._ads_allowed())
	Save.ad_free_until = 0
	_check("Ads forced gate back after adfree", Ads._forced_ads_allowed())
	# Spend guards: zero/negative never mints currency.
	_reset(100, 10)
	_check("spend guards", not Save.spend_coins(0) and not Save.spend_coins(-500)
		and not Save.spend_gems(-50) and Save.coins == 100 and Save.gems == 10)
	# Live shop screen: tapping $ and coin buttons moves nothing
	# without gems; with gems the coin pack deducts.
	_reset(0, 0)
	var shop = preload("res://scripts/shop_dec12.gd").new()
	add_child(shop)
	await _frames(10)
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + "/shop.png")
	print("SHOT: shop.png ", img.get_size())
	var btns: Array = []
	_collect_buttons(shop, btns)
	var money_btn: Button = null
	var coin_btn: Button = null
	for b in btns:
		if b.text == "$0.99" and money_btn == null:
			money_btn = b
		if b.text == "5 GEMS" and coin_btn == null:
			coin_btn = b
	_check("shop buttons found", money_btn != null and coin_btn != null,
		"%d buttons" % btns.size())
	if money_btn:
		money_btn.pressed.emit()
		await _frames(3)
		_check("tap $0.99 grants nothing", Save.gems == 0 and Save.coins == 0,
			"gems=%d coins=%d" % [Save.gems, Save.coins])
	if coin_btn:
		coin_btn.pressed.emit()
		await _frames(3)
		_check("tap coin pack without gems grants nothing",
			Save.gems == 0 and Save.coins == 0)
		Save.gems = 5
		coin_btn.pressed.emit()
		await _frames(3)
		_check("tap coin pack with gems deducts", Save.gems == 0
			and Save.coins == 250000, "gems=%d coins=%d" % [Save.gems, Save.coins])
	shop.queue_free()
	await _frames(3)
	_restore()
	print("SHOP_PAY_DONE pass=%d fail=%d" % [_pass, _fail])
	get_tree().quit(0 if _fail == 0 else 1)
func _collect_buttons(n: Node, out: Array) -> void:
	if n is Button:
		out.append(n)
	for c in n.get_children():
		_collect_buttons(c, out)
func _restore() -> void:
	if _had_save:
		var fh := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		if fh:
			fh.store_string(_saved_cfg)
			fh.close()
	elif FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(SAVE_PATH)
