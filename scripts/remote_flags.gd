class_name RemoteFlags
extends RefCounted

## Server kill-switches from carrom-version.json. Cached on the
## phone so the NEXT launch knows them before home builds; a
## fresh fetch also applies live through changed_callback, so
## turning a flag off stops work already queued/running in this
## session too (Jan 1 home freeze: defaults-true + async fetch
## meant home FX/preload ran before the server answer arrived).

const FLAGS_URL := "https://buddhikabms.github.io/carrom-version.json"
const CACHE_PATH := "user://remote-flags.json"

static var ads_preload := false # Jan 2: preload removed in code
static var page_preload := true
static var home_fx := true
static var changed_callback := Callable()
static var _fetched := false
static var _cache_loaded := false

static func load_cached() -> void:
	if _cache_loaded:
		return
	_cache_loaded = true
	if not FileAccess.file_exists(CACHE_PATH):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(CACHE_PATH))
	if data is Dictionary:
		_apply(data, false)

static func fetch(parent: Node) -> void:
	load_cached()
	if _fetched or parent == null:
		return
	_fetched = true
	var http := HTTPRequest.new()
	parent.add_child(http)
	http.timeout = 5.0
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
	_apply(flags, true)

static func _apply(flags: Dictionary, notify: bool) -> void:
	var old := [ads_preload, page_preload, home_fx]
	ads_preload = false # Jan 2: server flag can never re-enable preload
	page_preload = bool(flags.get("page_preload", true))
	home_fx = bool(flags.get("home_fx", true))
	var f := FileAccess.open(CACHE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({
			"ads_preload": ads_preload,
			"page_preload": page_preload,
			"home_fx": home_fx}))
		f.close()
	if notify and old != [ads_preload, page_preload, home_fx] \
			and changed_callback.is_valid():
		changed_callback.call()
