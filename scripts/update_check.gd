extends Node
## Dec 30 (user): in-app update check. On launch, fetch the small
## version file; if a newer build exists, show UPDATE popup whose
## button opens the download link. Silent on any failure/offline.
## Bump MY_VERSION_CODE with export_presets version/code each build,
## and publish carrom-version.json with the same numbers.

const MY_VERSION_CODE := 183
const MY_VERSION_NAME := "14.43"
const VERSION_URL := "https://buddhikabms.github.io/carrom-version.json"

var _done := false

func check(parent: Control) -> void:
	if _done:
		return
	_done = true
	var http := HTTPRequest.new()
	parent.add_child(http)
	http.timeout = 8.0
	http.request_completed.connect(_on_done.bind(parent, http))
	if http.request(VERSION_URL) != OK:
		http.queue_free()

func _on_done(result: int, code: int, _h: PackedStringArray,
		body: PackedByteArray, parent: Control, http: HTTPRequest) -> void:
	http.queue_free()
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		return
	var data = JSON.parse_string(body.get_string_from_utf8())
	if not (data is Dictionary):
		return
	var latest := int(data.get("version_code", 0))
	var url := String(data.get("url", ""))
	if latest <= MY_VERSION_CODE or url == "" or not is_instance_valid(parent):
		return
	_show(parent, String(data.get("version_name", "")), url)

func _show(parent: Control, version_name: String, url: String) -> void:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.65)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(dim)
	var size := parent.get_viewport_rect().size
	var card := RoyalUi.card(dim, Rect2(60, size.y * 0.36, size.x - 120, 340))
	var title := RoyalUi.label("UPDATE AVAILABLE", 40, RoyalUi.GOLD_LIGHT)
	title.position = Vector2(30, 30)
	title.size = Vector2(size.x - 180, 56)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card.add_child(title)
	var msg := RoyalUi.label("A new version%s is ready.\nUpdate now for the best game." %
		(" (" + version_name + ")" if version_name != "" else ""), 30)
	msg.position = Vector2(30, 100)
	msg.size = Vector2(size.x - 180, 90)
	msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	card.add_child(msg)
	var update := RoyalUi.button("UPDATE NOW", 34, RoyalUi.GREEN)
	update.position = Vector2(50, 210)
	update.size = Vector2(size.x - 220, 72)
	update.pressed.connect(func() -> void: OS.shell_open(url))
	card.add_child(update)
	var later := RoyalUi.button("LATER", 28)
	later.position = Vector2(size.x / 2 - 110, 292)
	later.size = Vector2(100, 40)
	later.pressed.connect(func() -> void: dim.queue_free())
	card.add_child(later)
