extends Node

## Dec 21 night (user, 50,000-stake Freestyle): pieces remained
## on the board, midway he won and the Win page came. Root
## cause: first-to-10 of 19 pieces. Fix: Freestyle ends ONLY
## when all 19 pieces are pocketed (board cleared, queen
## included); more pieces wins. Partial = no win, ever.
## Run: godot --headless --path . res://tests/dec21_freestyle_win_verify.tscn

var _passed := 0
var _failed := 0

func _check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		_passed += 1
		print("PASS: ", name)
	else:
		_failed += 1
		print("FAIL: ", name, (" — " + detail if detail != "" else ""))

func _ready() -> void:
	_run()

func _run() -> void:
	print("=== Freestyle board-clear win verify ===")
	# 1) Partial pocket: reaching 10 with pieces left = NO win.
	var st := CarromRules.fresh_state(0, 2, "freestyle")
	st["pocketed"] = [9, 2]
	CarromRules.resolve_shot(st, ["black"], false)
	_check("10 pieces, board not clear: no win",
		not bool(st["over"]) and int(st["pocketed"][0]) == 10, str(st["pocketed"]))
	_check("no winner yet", int(st["winner"]) == -1)
	# 2) Even 18 of 19 pocketed by one side: still no win.
	var st2 := CarromRules.fresh_state(0, 2, "freestyle")
	st2["pocketed"] = [17, 0]
	CarromRules.resolve_shot(st2, ["white"], false)
	_check("18/19 pocketed: no win", not bool(st2["over"]), str(st2["pocketed"]))
	# 3) Complete: last piece clears the board, more pieces wins.
	CarromRules.resolve_shot(st2, ["queen"], false)
	_check("19/19 board clear: win", bool(st2["over"]) and int(st2["winner"]) == 0,
		str(st2["pocketed"]))
	# 4) Shooter pockets the last piece but holds FEWER: other wins.
	var st3 := CarromRules.fresh_state(0, 2, "freestyle")
	st3["pocketed"] = [8, 10]
	CarromRules.resolve_shot(st3, ["white"], false) # 9-10, board clear
	_check("clear but fewer pieces: opponent wins",
		bool(st3["over"]) and int(st3["winner"]) == 1, str(st3["pocketed"]))
	# 5) Foul on the would-be last piece: piece returns, no win.
	var st4 := CarromRules.fresh_state(0, 2, "freestyle")
	st4["pocketed"] = [10, 8]
	CarromRules.resolve_shot(st4, ["black"], true) # piece + disc in
	_check("foul on last piece: no win, piece back",
		not bool(st4["over"]) and int(st4["pocketed"][0]) == 10
		and int(st4["turn"]) == 1, str(st4["pocketed"]))
	# 6) Due owed + last piece: due settles, piece returns, no win.
	var st5 := CarromRules.fresh_state(0, 2, "freestyle")
	st5["pocketed"] = [10, 8]
	st5["due"] = [1, 0]
	CarromRules.resolve_shot(st5, ["white"], false)
	_check("due on last piece: no win", not bool(st5["over"]), str(st5["pocketed"]))
	# 7) 4P: team counts, clear board, winning team seat.
	var st6 := CarromRules.fresh_state(2, 4, "freestyle")
	st6["pocketed"] = [9, 9]
	CarromRules.resolve_shot(st6, ["black"], false) # seat2 = team0 -> 10-9
	_check("4p board clear: team0 wins via shooter seat",
		bool(st6["over"]) and int(st6["winner"]) == 2, str(st6["pocketed"]))
	var st7 := CarromRules.fresh_state(2, 4, "freestyle")
	st7["pocketed"] = [8, 10]
	CarromRules.resolve_shot(st7, ["white"], false) # team0 9, team1 10
	_check("4p clear but fewer: team1 first seat wins",
		bool(st7["over"]) and int(st7["winner"]) == 1, str(st7["pocketed"]))
	# 8) Classic + Disc Pool unchanged.
	var stc := CarromRules.fresh_state(0, 2, "classic")
	stc["pocketed"] = [8, 0]
	stc["queen"] = "covered"
	stc["queen_owner"] = 0
	CarromRules.resolve_shot(stc, ["white"], false)
	_check("classic last coin + covered queen still wins",
		bool(stc["over"]) and int(stc["winner"]) == 0)
	var std := CarromRules.fresh_state(0, 2, "discpool")
	std["pocketed"] = [3, 0]
	CarromRules.resolve_shot(std, ["white"], false)
	_check("discpool clear own pucks still wins",
		bool(std["over"]) and int(std["winner"]) == 0)
	print("RESULT: %d/%d passed" % [_passed, _passed + _failed])
	get_tree().quit(1 if _failed > 0 else 0)
