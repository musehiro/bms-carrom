class_name RemoteFlags
extends RefCounted

## Dec 31 (user: fix from the system/server without a download):
## server kill-switches read from the same small version file the
## update check already fetches. Defaults are ON (current
## behaviour); setting a flag false in carrom-version.json stops
## that background work on every installed phone at next launch —
## no APK download. Silent on any failure/offline (defaults stay).

const FLAGS_URL := "https://buddhikabms.github.io/carrom-version.json"

static var ads_preload := true
static var page_preload := true
static var home_fx := true
static var _fetched := false

static func fetch(parent: Node) -> void:
	if _fetched or parent == null:
		return
	_fetched = true
	var http := HTTPRequest.new()
	parent.add_child(http)
	http.timeout = 8.0
	http.request_completed.connect(_on_done.bind(http))
	if http.request(FLAGS_URL) != OK:
		http.queue_free()

static func _on_done(result: int, code: int, _h: PackedStringArray,
		body: PackedByteArray, http: HTTPRequest) -> void:
	http.queue_free()
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		return
	var data = JSON.parse_string(body.get_string_from_utf8())
	if not (data is Dictionary):
		return
	var flags = data.get("flags", {})
	if flags is Dictionary:
		apply(flags)

static func apply(flags: Dictionary) -> void:
	ads_preload = bool(flags.get("ads_preload", true))
	page_preload = bool(flags.get("page_preload", true))
	home_fx = bool(flags.get("home_fx", true))
