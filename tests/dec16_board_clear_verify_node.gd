extends Node
## Dec 16 night (user: board clear resolution, no blur, like
## videos ac8b + 71b7): the in-match board must be the hi-res
## lossless+mipmap texture with anisotropic filtering, the
## static cache must not blit a low-res board over it, and the
## striker art must be lossless+mipmap. Shop thumbnails stay
## on the light boards20c set (freeze-safe: only ONE hi-res
## board is ever resident, in the match).
## xvfb-run godot --resolution 1080x2400 --path . \
##   res://tests/dec16_board_clear_verify.tscn -- <outdir>
var OUT := "/tmp/boardclear"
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

func _shot(nm: String, wait: int = 12) -> void:
	await _frames(wait)
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + "/" + nm)
	print("SHOT: ", nm, " ", img.get_size())

## Centre close-up crop (board centre, fixed board-space box so
## before/after gradient-energy comparison is apples to apples).
func _centre_crop(m: MatchScreen, nm: String) -> void:
	var img := get_viewport().get_texture().get_image()
	var vp := get_viewport().get_visible_rect().size
	var f := float(img.get_width()) / vp.x
	var centre: Vector2 = m.board_view.get_global_transform() * CarromPhysics.BOARD_CENTER
	var c := centre * f
	var half := int(200.0 * f)
	var rect := Rect2i(maxi(0, int(c.x) - half), maxi(0, int(c.y) - half),
		mini(half * 2, img.get_width()), mini(half * 2, img.get_height()))
	img.get_region(rect).save_png(OUT + "/" + nm)
	print("SHOT: ", nm, " rect=", rect)

func _import_params(path: String) -> String:
	var fa := FileAccess.open(path, FileAccess.READ)
	if fa == null:
		return ""
	return fa.get_as_text()

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		OUT = args[0]
	DirAccess.make_dir_recursive_absolute(OUT)
	var snap := {}
	for k in ["player_name", "xp", "coins", "tutorial_seen",
			"world_rank", "matches_played", "equipped_striker",
			"equipped_trail", "equipped_board"]:
		snap[k] = Save.get(k)
	Save.player_name = "Buddhika"
	Save.xp = 56 * 500 + 100
	Save.coins = 125000
	Save.tutorial_seen = true
	Save.world_rank = 0
	Save.equipped_striker = "striker01"
	Save.equipped_trail = "none"
	Save.equipped_board = "board01"

	# Import settings: hi-res board + striker lossless (mode=0)
	# with mipmaps; shop boards stay VRAM-compressed (mode=2)
	# but gain mipmaps for clean thumbnail downscale.
	var bh := _import_params("res://art/boards20h/board01.jpg.import")
	_check("boards20h import: lossless + mipmaps",
		"compress/mode=0" in bh and "mipmaps/generate=true" in bh,
		"len=%d" % bh.length())
	var st := _import_params("res://art/strikers20c/striker01.png.import")
	_check("striker import: lossless + mipmaps",
		"compress/mode=0" in st and "mipmaps/generate=true" in st)
	var bc := _import_params("res://art/boards20c/board01.jpg.import")
	_check("shop board import: light VRAM + mipmaps (freeze-safe)",
		"compress/mode=2" in bc and "mipmaps/generate=true" in bc)
	var pk := _import_params("res://art/pucks20c/set01.png.import")
	_check("puck import: mipmaps on", "mipmaps/generate=true" in pk)

	var BotId = preload("res://scripts/bot_identity.gd")
	var identity: Dictionary = BotId.make_with_index(3, 5, 4 * 500)
	var m := MatchScreen.new()
	m.setup("tour", int(identity["difficulty"]), 1, String(identity["name"]),
		int(identity["level"]), null, 0, 5000, 5000, false, false,
		"classic", identity)
	m.pot_from_pairing = 10000
	m.opponent_is_matchmaking_bot = true
	add_child(m)
	await _frames(25)
	m.turn_time_left = 999.0
	await _frames(240)
	var bv: BoardView = m.board_view

	var board_rect: TextureRect = m._board_root.get_node("BoardImage")
	var btex := board_rect.texture
	print("BOARD tex=", btex.get_size() if btex else Vector2.ZERO,
		" path=", btex.resource_path if btex else "null",
		" filter=", board_rect.texture_filter)
	_check("match board texture is hi-res 1440 (not 720)",
		btex != null and btex.get_width() >= 1440
		and "boards20h" in btex.resource_path,
		"path=%s" % (btex.resource_path if btex else "null"))
	_check("match board anisotropic mipmap filtering",
		board_rect.texture_filter == CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC,
		"filter=%d" % board_rect.texture_filter)
	_check("board view (pieces/lines) anisotropic filtering",
		bv.texture_filter == CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC,
		"filter=%d" % bv.texture_filter)
	# Static cache must NOT paint its own low-res board over the
	# hi-res TextureRect in the match (that blit was a blur layer).
	_check("static cache painter skips board image in match",
		bv._static_painter != null and not bv._static_painter.draw_board_image)
	var stex := bv._striker_art_texture()
	print("STRIKER tex=", stex.get_size() if stex else Vector2.ZERO)
	_check("striker art texture present (256 cap, freeze-safe)", stex != null and stex.get_width() == 256)

	await _shot("board-clear-full.png", 20)
	_centre_crop(m, "board-clear-centre-crop.png")
	# Corner/pocket close-up too (frame lines + pocket rim).
	var img := get_viewport().get_texture().get_image()
	var vp := get_viewport().get_visible_rect().size
	var f := float(img.get_width()) / vp.x
	var tl: Vector2 = bv.get_global_transform() * (CarromPhysics.BOARD_CENTER - Vector2(340, 340))
	var rect := Rect2i(maxi(0, int(tl.x * f)), maxi(0, int(tl.y * f)),
		int(340.0 * f), int(340.0 * f))
	img.get_region(rect).save_png(OUT + "/board-clear-corner-crop.png")
	print("SHOT: board-clear-corner-crop.png rect=", rect)

	for k in snap:
		Save.set(k, snap[k])
	print("RESULT: %d/%d PASS" % [_pass, _pass + _fail])
	get_tree().quit(0 if _fail == 0 else 1)
