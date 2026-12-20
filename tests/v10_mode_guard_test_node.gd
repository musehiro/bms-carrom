extends Node

## v10 Disc Pool mode-guard tests (2026-12-03, merge fix). The live
## server queue cannot tell a Classic searcher from a Disc Pool
## searcher (same stake, same 2p/4p queue), so the game-level "join"
## carries each phone's game mode and a join whose mode differs from
## mine is refused, never counted toward the both-joined gate:
##   (A) _join_message() carries the mode (default classic).
##   (B) Mismatched join: mode_mismatch fires once (peer mode +
##       match id), the peer is NOT marked joined, the gate does
##       not complete.
##   (C) Matching join: the peer IS marked joined, no mismatch.
##   (D) Missing game_mode = an older build = Classic: counts on a
##       Classic phone, mismatches on a Disc Pool phone.
##   (E) The mismatch flag resets for a new match (white-box: the
##       flag is cleared where _p2p_match_id is set in _begin_p2p_match).
## Run: godot --headless --path . res://tests/v10_mode_guard_test.tscn
## Exit 0 = all pass, 1 = any fail.

var _passed := 0
var _failed := 0
var _mismatch_fired := 0
var _mismatch_mode := ""
var _mismatch_match := ""

func _check(label: String, cond: bool, detail: String = "") -> void:
	if cond:
		_passed += 1
		print("PASS: %s" % label)
	else:
		_failed += 1
		print("FAIL: %s -- %s" % [label, detail])

func _on_mismatch(peer_mode: String, match_id: String) -> void:
	_mismatch_fired += 1
	_mismatch_mode = peer_mode
	_mismatch_match = match_id

func _make_net() -> NetClient:
	var net := NetClient.new()
	add_child(net)
	return net

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run()
	_finish()

func _run() -> void:
	# (A) join message carries the mode.
	var net_a := _make_net()
	_check("guard: default expected mode is classic",
		net_a.expected_game_mode == "classic", net_a.expected_game_mode)
	_check("guard: default join message carries classic",
		# Join also carries board+puck display ids (bought-set sync)
		# + my own disc id (Dec 18: shown only on my turns).
		net_a._join_message() == {"type": "join", "game_mode": "classic", "board": Save.equipped_board, "puck": Save.equipped_puck, "striker": Save.equipped_striker, "avatar_id": Save.shared_avatar_id()},
		str(net_a._join_message()))
	net_a.expected_game_mode = "discpool"
	_check("guard: join message carries discpool once set",
		net_a._join_message() == {"type": "join", "game_mode": "discpool", "board": Save.equipped_board, "puck": Save.equipped_puck, "striker": Save.equipped_striker, "avatar_id": Save.shared_avatar_id()},
		str(net_a._join_message()))
	net_a.queue_free()

	# (B) mismatched join is refused, once.
	var net_b := _make_net()
	net_b.expected_game_mode = "classic"
	net_b._p2p_match_id = "mg-1"
	_mismatch_fired = 0
	net_b.mode_mismatch.connect(_on_mismatch)
	net_b._handle_remote_message({"type": "join", "game_mode": "discpool"}, 0)
	_check("guard: mismatched join fires mode_mismatch once",
		_mismatch_fired == 1, "fired=%d" % _mismatch_fired)
	_check("guard: mismatch carries the peer mode + match id",
		_mismatch_mode == "discpool" and _mismatch_match == "mg-1",
		"%s / %s" % [_mismatch_mode, _mismatch_match])
	_check("guard: mismatched peer is NOT marked joined",
		not bool(net_b._p2p_peer_joined.get(1, false)),
		str(net_b._p2p_peer_joined))
	_check("guard: gate does not complete on a mismatch",
		not net_b._p2p_all_connected, str(net_b._p2p_all_connected))
	net_b._handle_remote_message({"type": "join", "game_mode": "discpool"}, 0)
	_check("guard: a re-sent mismatched join does not re-fire",
		_mismatch_fired == 1, "fired=%d" % _mismatch_fired)
	net_b.queue_free()

	# (C) matching join counts.
	var net_c := _make_net()
	net_c.expected_game_mode = "classic"
	net_c._p2p_match_id = "mg-2"
	_mismatch_fired = 0
	net_c.mode_mismatch.connect(_on_mismatch)
	net_c._handle_remote_message({"type": "join", "game_mode": "classic"}, 0)
	_check("guard: matching join marks the peer joined",
		bool(net_c._p2p_peer_joined.get(1, false)),
		str(net_c._p2p_peer_joined))
	_check("guard: matching join fires no mismatch",
		_mismatch_fired == 0, "fired=%d" % _mismatch_fired)
	net_c.queue_free()

	# (D) missing game_mode = older build = Classic.
	var net_d := _make_net()
	net_d.expected_game_mode = "classic"
	net_d._p2p_match_id = "mg-3"
	_mismatch_fired = 0
	net_d.mode_mismatch.connect(_on_mismatch)
	net_d._handle_remote_message({"type": "join"}, 0)
	_check("guard: join with no mode counts on a Classic phone",
		bool(net_d._p2p_peer_joined.get(1, false)) and _mismatch_fired == 0,
		"joined=%s fired=%d" % [str(net_d._p2p_peer_joined), _mismatch_fired])
	net_d.queue_free()
	var net_e := _make_net()
	net_e.expected_game_mode = "discpool"
	net_e._p2p_match_id = "mg-4"
	_mismatch_fired = 0
	net_e.mode_mismatch.connect(_on_mismatch)
	net_e._handle_remote_message({"type": "join"}, 0)
	_check("guard: join with no mode mismatches on a Disc Pool phone",
		_mismatch_fired == 1 and _mismatch_mode == "classic"
			and not bool(net_e._p2p_peer_joined.get(1, false)),
		"fired=%d mode=%s" % [_mismatch_fired, _mismatch_mode])
	net_e.queue_free()

	# (E) a new match resets the flag.
	var net_f := _make_net()
	net_f.expected_game_mode = "classic"
	net_f._p2p_match_id = "mg-5"
	_mismatch_fired = 0
	net_f.mode_mismatch.connect(_on_mismatch)
	net_f._handle_remote_message({"type": "join", "game_mode": "discpool"}, 0)
	_check("guard: first match mismatch fires", _mismatch_fired == 1, "fired=%d" % _mismatch_fired)
	# New match: _begin_p2p_match clears _mode_mismatch_emitted where
	# it sets _p2p_match_id — simulate exactly that here.
	net_f._mode_mismatch_emitted = false
	net_f._p2p_match_id = "mg-6"
	net_f._handle_remote_message({"type": "join", "game_mode": "discpool"}, 0)
	_check("guard: new match mismatch fires again with the new id",
		_mismatch_fired == 2 and _mismatch_match == "mg-6",
		"fired=%d id=%s" % [_mismatch_fired, _mismatch_match])
	net_f.queue_free()

func _finish() -> void:
	print("=== v10 mode guard: %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
