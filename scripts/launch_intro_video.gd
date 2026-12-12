extends Control

## v10.8: the intro VIDEO — the boss's own cartoon intro (6 s, 720x1280,
## made by him in Flow from Nana's prompt). Plays art/intro_video.ogv
## (Theora) via VideoStreamPlayer, then finishes. Skippable on tap.
## If the video file is missing or fails to load, `usable()` returns
## false and main falls back to the code-drawn LaunchIntroScript.
## Same interface as LaunchIntroScript (finished signal, is_finished,
## finish, skip, elapsed) so _show_intro() can use either.
## No class_name on purpose (loaded via preload), like LaunchIntroScript.

signal finished

var _player: VideoStreamPlayer = null
var _finished := false

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP # taps land here -> skip
	UiKit.full_rect(self)
	var stream := load("res://art/intro_video.ogv") as VideoStream
	if stream == null:
		return
	_player = VideoStreamPlayer.new()
	_player.stream = stream
	# Godot 4.3 VideoStreamPlayer has `expand` (bool), not expand_mode:
	# expand=true scales the video to the control's rect. _ready()
	# sizes the control to the aspect-fit rect (no distortion).
	_player.expand = true
	_player.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_player.finished.connect(finish)
	add_child(_player)

## True when the video loaded and can play. Main checks this before
## showing the video intro; false -> code intro fallback.
func usable() -> bool:
	return _player != null and _player.stream != null

func _ready() -> void:
	if _player != null:
		# Centre the 720x1280 video in the viewport, scaled to fit the
		# viewport width (no distortion). On the 720x1640 phone this is
		# 720x1280 centred with ~180 px black bars top/bottom.
		var vp := get_viewport_rect().size
		if vp.x > 0.0 and vp.y > 0.0:
			# COVER full screen (boss Dec 12: no empty top/bottom):
			# scale to viewport height, centre, sides crop evenly.
			var h := vp.y
			var w := 720.0 * h / 1280.0
			if w < vp.x:
				w = vp.x
				h = 1280.0 * w / 720.0
			_player.position = Vector2((vp.x - w) * 0.5, (vp.y - h) * 0.5)
			_player.size = Vector2(w, h)
		_player.play()
		get_tree().create_timer(8.0).timeout.connect(finish)

func _gui_input(event: InputEvent) -> void:
	if _finished:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			finish()
	elif event is InputEventScreenTouch:
		if (event as InputEventScreenTouch).pressed:
			finish()

## End the intro now (tap, or the video's own end). Emits once.
func finish() -> void:
	if _finished:
		return
	_finished = true
	if _player != null:
		_player.stop()
	finished.emit()

## Test seam: skip == finish, by any name.
func skip() -> void:
	finish()

func is_finished() -> bool:
	return _finished

func elapsed() -> float:
	if _player != null:
		return _player.stream_position
	return 0.0
