extends Node
## Dec 15 win page (6137 design): win/lose banners + flow steps.
const OUT_DIR := "/home/hatch/workspace/carrom-prep/dec15-win-page/shots"
func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	_run()
func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame
func _shot(name: String) -> void:
	await _frames(75)
	var img := get_viewport().get_texture().get_image()
	print("SHOT: %s err=%d size=%s" % [name, img.save_png(OUT_DIR + "/" + name), str(img.get_size())])
func _run() -> void:
	var flow := WinLoseFlow.new()
	flow.won = true
	flow.win_coins = 100000
	flow.entry_fee = 55000
	flow.player_name = "BM"
	flow.opponent_name = "VISHAN"
	add_child(flow)
	await _frames(3)
	flow.show_banner()
	flow._banner_active = false # freeze: no auto-advance mid-shot
	await _shot("win.png")
	flow.show_coin_rewards()
	await _shot("coin-rewards.png")
	flow.show_ads_break("bonus")
	await _shot("ads-break.png")
	flow.ad_finished()
	await _shot("victory-chest.png")
	flow.queue_free()
	await _frames(5)
	var lose := WinLoseFlow.new()
	lose.won = false
	lose.player_name = "BM"
	lose.opponent_name = "VISHAN"
	add_child(lose)
	await _frames(3)
	lose.show_banner()
	lose._banner_active = false # freeze: no auto-advance mid-shot
	await _shot("lose.png")
	lose.show_vs()
	await _shot("winner-vs.png")
	print("WIN_PAGE_SHOTS_DONE")
	get_tree().quit(0)
