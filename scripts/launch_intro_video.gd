extends Control

## Dec 16 (boss, corrected same morning): the splash is ONLY
## the new video he supplied (46c7f07a: gold crown + BMS
## CARROM, then the disc rolls into the pocket) — the earlier
## gameplay-disc splash was wrong and is removed. No logo or
## loading screen before or after: this video, then DIRECTLY
## home. Dec 21 (user: black screen before the video, faster
## entry): the boot-splash image is now this same crown poster
## (was a plain near-black frame — that WAS the black screen),
## so the first frame the phone shows is the crown, seamless
## into the video; and the clip runs 1.25x (4.0 s -> 3.2 s,
## same picture incl. the pocket payoff, ~1.3 MB Theora).
## Tap skips. A poster frame
## of the same video sits behind it, so even a stalled decode
## shows the crown (never a black or logo screen) until
## main's cap sends us home.
## Same interface as before (finished, is_finished, finish,
## skip, elapsed, usable).

signal finished

const VIDEO_PATH := "res://art/splash_crown.ogv"
const POSTER_PATH := "res://art/splash_crown_poster.jpg"
const VIDEO_W := 720.0
const VIDEO_H := 1280.0

var _player: VideoStreamPlayer = null
var _finished := false

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP # taps land here -> skip
	UiKit.full_rect(self)
	# Near-black warm backdrop matching the clip's own edges.
	var bg := ColorRect.new()
	bg.color = Color(0.063, 0.039, 0.016, 1.0)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiKit.full_rect(bg)
	add_child(bg)
	var poster := TextureRect.new()
	poster.texture = load(POSTER_PATH) as Texture2D
	poster.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	poster.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	poster.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiKit.full_rect(poster)
	add_child(poster)
	var stream := load(VIDEO_PATH) as VideoStream
	if stream == null:
		return
	_player = VideoStreamPlayer.new()
	_player.stream = stream
	_player.expand = true
	_player.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_player.finished.connect(finish)
	add_child(_player)

## True when the video loaded and can play. False -> main goes
## straight home (no logo fallback screen, boss Dec 16).
func usable() -> bool:
	return _player != null and _player.stream != null

func _ready() -> void:
	if _player != null:
		# Fit the WHOLE 720x1280 clip inside the viewport,
		# centred, nothing cropped (boss: nothing cut off);
		# dark backdrop fills the rest on tall phones.
		var vp := get_viewport_rect().size
		if vp.x > 0.0 and vp.y > 0.0:
			var w := vp.x
			var h := VIDEO_H * w / VIDEO_W
			if h > vp.y:
				h = vp.y
				w = VIDEO_W * h / VIDEO_H
			_player.position = Vector2((vp.x - w) * 0.5, (vp.y - h) * 0.5)
			_player.size = Vector2(w, h)
		# Dec 21: let the poster paint first, then start decode
		# next frame — no stuck/hitch frame before the video.
		await get_tree().process_frame
		if is_instance_valid(_player) and not _finished:
			_player.play()
		# Watchdog: the clip is 3.2 s; never hold launch past
		# 4.0 s even if decode stalls on a phone.
		get_tree().create_timer(4.0).timeout.connect(finish)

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

## End the splash now (tap, video end, or watchdog). Emits once.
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
