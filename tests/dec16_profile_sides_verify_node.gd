extends Node
## Dec 16 verify (user): match profiles mirrored both sides —
## left pic/name/Lv/piece, right piece/Lv/name/pic, same sizes,
## divider exact centre; points row mirrored too (colour word
## outer, points, dots innermost filling toward the centre).
## Different levels + long names must not unbalance it.
## Screenshots, NO APK.
## xvfb-run godot --resolution 720x1640 --path . \
##   res://tests/dec16_profile_sides_verify.tscn -- <outdir>
var OUT := "/tmp/profilesides"
var _pass := 0
var _fail := 0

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

func _shot(nm: String) -> void:
	await _frames(45)
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + "/" + nm)
	print("SHOT: ", nm, " ", img.get_size())

func _find(root: Node, nm: String) -> Node:
	if root.name == nm:
		return root
	for c in root.get_children():
		var hit := _find(c, nm)
		if hit != null:
			return hit
	return null

func _rect(root: Node, nm: String) -> Rect2:
	return (_find(root, nm) as Control).get_global_rect()

# Two rects mirror across centre cx when left's distance from
# the centre equals right's, same width, same y/height.
func _mirrored(l: Rect2, r: Rect2, cx: float) -> bool:
	return absf((cx - l.position.x) - r.end.x + cx) <= 1.5 \
		and absf(l.size.x - r.size.x) <= 1.5 \
		and absf(l.position.y - r.position.y) <= 1.5 \
		and absf(l.size.y - r.size.y) <= 1.5

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		OUT = args[0]
	DirAccess.make_dir_recursive_absolute(OUT)
	var snap := {}
	for k in ["player_name", "xp", "coins", "tutorial_seen",
			"world_rank", "matches_played"]:
		snap[k] = Save.get(k)
	Save.player_name = "Buddhika"
	Save.xp = 56 * 500 + 100 # Lv 57
	Save.coins = 125000
	Save.tutorial_seen = true
	Save.world_rank = 0

	var BotId = preload("res://scripts/bot_identity.gd")
	# Bot at a very different level (Lv 5-ish) — balance must hold.
	var identity: Dictionary = BotId.make_with_index(3, 5, 4 * 500)
	var bot_name := String(identity["name"])
	var m := MatchScreen.new()
	m.setup("tour", int(identity["difficulty"]), 1, bot_name,
		int(identity["level"]), null, 0, 5000, 5000, false, false,
		"classic", identity)
	m.pot_from_pairing = 10000
	add_child(m)
	await _frames(25)
	# Show some pocketed coins so the dots/points are alive.
	if m.rules_state.has("pocketed"):
		m.rules_state["pocketed"] = [3, 5]
		m._update_hud()
	await _frames(10)

	var vp := get_viewport().get_visible_rect().size
	var cx := vp.x * 0.5
	var opp_pic := (_find(m, "ProfileTapOpp") as Control) \
		.get_parent() as Control
	var my_pic := (_find(m, "ProfileTapMe") as Control) \
		.get_parent() as Control
	_check("pics mirrored (opp far left, me far right)",
		_mirrored(opp_pic.get_global_rect(),
			my_pic.get_global_rect(), cx),
		"%s vs %s cx=%f" % [opp_pic.get_global_rect(),
			my_pic.get_global_rect(), cx])
	_check("names mirrored, mine right-aligned to my pic",
		_mirrored(_rect(m, "OppName"), _rect(m, "MyTopName"), cx)
		and (_find(m, "MyTopName") as Label).horizontal_alignment \
			== HORIZONTAL_ALIGNMENT_RIGHT
		and (_find(m, "OppName") as Label).horizontal_alignment \
			== HORIZONTAL_ALIGNMENT_LEFT)
	_check("Lv boxes mirrored despite Lv %d vs Lv 57"
			% int(identity["level"]),
		_mirrored(_rect(m, "OppLevel"), _rect(m, "MyTopLevel"), cx),
		"%s vs %s" % [_rect(m, "OppLevel"),
			_rect(m, "MyTopLevel")])
	_check("piece chips mirrored, both innermost by divider",
		_mirrored(_rect(m, "OppColour"),
			_rect(m, "MyPieceColour"), cx)
		and _rect(m, "OppColour").end.x < cx
		and _rect(m, "MyPieceColour").position.x > cx)
	_check("order left pic<name<Lv<piece, right piece<Lv<name<pic",
		opp_pic.get_global_rect().position.x \
			< _rect(m, "OppName").position.x
		and _rect(m, "OppName").position.x \
			< _rect(m, "OppLevel").position.x
		and _rect(m, "OppLevel").position.x \
			< _rect(m, "OppColour").position.x
		and _rect(m, "MyPieceColour").position.x \
			< _rect(m, "MyTopLevel").position.x
		and _rect(m, "MyTopLevel").position.x \
			< _rect(m, "MyTopName").position.x
		and _rect(m, "MyTopName").position.x \
			< my_pic.get_global_rect().position.x)
	# Points row mirrored: word outer, points, dots inner.
	_check("colour words mirrored at outer edges",
		_mirrored(_rect(m, "OppColourWord"),
			_rect(m, "MyColourWord"), cx),
		"%s vs %s" % [_rect(m, "OppColourWord"),
			_rect(m, "MyColourWord")])
	_check("points mirrored, mine right-aligned",
		_mirrored(_rect(m, "OppScore"), _rect(m, "MyScore"), cx)
		and (_find(m, "MyScore") as Label).horizontal_alignment \
			== HORIZONTAL_ALIGNMENT_RIGHT)
	var opp_dots := m._opp_dots.get_global_rect()
	var my_dots := m._my_top_dots.get_global_rect()
	_check("dots mirrored innermost, right fills right-to-left",
		_mirrored(opp_dots, my_dots, cx)
		and opp_dots.end.x <= cx + 1.5
		and my_dots.position.x >= cx - 1.5
		and m._my_top_dots.mirror and not m._opp_dots.mirror,
		"%s vs %s" % [opp_dots, my_dots])
	_check("bot name only, no BOT text in HUD names",
		(_find(m, "OppName") as Label).text == bot_name
		and (_find(m, "MyTopName") as Label).text == "Buddhika")
	await _shot("match-profiles-mirrored.png")
	# Crop the HUD cluster for a close look.
	var img := get_viewport().get_texture().get_image()
	var crop := img.get_region(Rect2i(0, 30,
		int(vp.x), int(minf(300.0, vp.y * 0.30))))
	crop.save_png(OUT + "/match-profiles-mirrored-hud.png")
	print("SHOT: match-profiles-mirrored-hud.png ", crop.get_size())
	m.queue_free()
	await _frames(3)

	for k in snap:
		Save.set(k, snap[k])
	Save.save()
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
