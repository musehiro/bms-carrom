extends RefCounted

## Threaded art warming with a hard memory governor (Dec 31
## all-screens crash audit). One scene, code-built screens: the
## stall/crash shape is synchronous load() of the next screen's
## textures at tap time, on top of the current screen. This
## helper warms art on loader threads while home idles, but:
##  * STAGGERED: at most _max_inflight loads run at once
##    (1 on 4GB/1GB phones). Requesting 40 paths used to fire
##    40 loader threads at once — decode CPU + RAM spike while
##    the player was tapping around home.
##  * BUDGETED LRU: cached (pinned) textures are capped by
##    estimated bytes; oldest pins drop first. Warming every
##    screen must never pin every screen for the session.
##    A dropped pin only loses the warm copy — a screen using
##    the texture holds its own reference, and a later open
##    re-requests / load()s exactly as before.
## Poll from the owner's _process — never blocks. A failed
## request is dropped; the screen's load() is the fallback.
## No class_name on purpose (loaded via preload).

var _queue: Array = [] # paths waiting for a free load slot
var _pending: Array = [] # paths loading on a loader thread
var _cache: Dictionary = {} # path -> Resource (kept alive)
var _cache_order: Array = [] # LRU order, oldest first
var _cache_bytes := 0
var _max_inflight := 1
var _budget_bytes := 20 * 1024 * 1024
# Pending loads released by release_except (match/login entry)
# are marked ignored — the loader thread cannot be cancelled,
# but poll() discards the result instead of pinning it.
# Re-requesting a path un-ignores it.
var _ignored: Dictionary = {} # path -> true
var _start_delay_ms := 150
var _next_start_msec := 0
var _requested := 0
var _settled := 0

## Tier limits from main: minimal 1 load / 12 MB pins,
## low (4GB) 1 / 20 MB, full 2 / 48 MB.
func set_limits(max_inflight: int, budget_mb: int,
		start_delay_ms: int = 150) -> void:
	_max_inflight = maxi(1, max_inflight)
	_budget_bytes = maxi(4, budget_mb) * 1024 * 1024
	_start_delay_ms = maxi(0, start_delay_ms)
	_enforce_budget()

## Queue resources for background loading, in priority order.
## Safe to call again with overlapping paths.
func request(paths: Array) -> void:
	for p in paths:
		var path := String(p)
		_ignored.erase(path) # wanted again: cache it when it lands
		if path == "" or _cache.has(path) or _pending.has(path) \
				or _queue.has(path):
			continue
		if ResourceLoader.has_cached(path):
			_store(path, ResourceLoader.load(path))
			continue
		_queue.append(path)
		_requested += 1
	_start_next()

func _start_next() -> void:
	# Jan 1: never start decodes back-to-back. One texture upload
	# at a time, with a breath between starts, on every tier.
	if Time.get_ticks_msec() < _next_start_msec:
		return
	while _pending.size() < _max_inflight and not _queue.is_empty():
		var path: String = _queue.pop_front()
		if _cache.has(path):
			_settled += 1
			continue
		if ResourceLoader.has_cached(path):
			_store(path, ResourceLoader.load(path))
			_settled += 1
			continue
		var err := ResourceLoader.load_threaded_request(path, "", true)
		if err == OK:
			_pending.append(path)
			_next_start_msec = Time.get_ticks_msec() + _start_delay_ms
			return
		else:
			_settled += 1 # load() fallback at use time

## Collect finished loads and start the next queued one.
## Call once per frame from _process; never blocks.
func poll() -> void:
	if _pending.is_empty() and _queue.is_empty():
		return
	# Collect at most ONE finished load per frame: load_threaded_get
	# uploads the texture on the main thread, and two uploads in
	# one frame is exactly the home freeze shape.
	var still: Array = []
	var collected := false
	for path in _pending:
		if collected:
			still.append(path)
			continue
		var status := ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			var res: Resource = ResourceLoader.load_threaded_get(path)
			if _ignored.has(path):
				_ignored.erase(path) # released: discard, do not pin
			else:
				_store(path, res)
			_settled += 1
			collected = true
		elif status == ResourceLoader.THREAD_LOAD_FAILED \
				or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			_ignored.erase(path)
			_settled += 1 # dropped; load() fallback at use time
			collected = true
		else:
			still.append(path)
	_pending = still
	_start_next()

func _estimate_bytes(res: Resource) -> int:
	if res is Texture2D:
		var t := res as Texture2D
		# ETC2 VRAM is ~1 byte/px; count 2 for decode headroom.
		return maxi(1, t.get_width()) * maxi(1, t.get_height()) * 2
	return 256 * 1024

func _store(path: String, res: Resource) -> void:
	if res == null:
		return
	if _cache.has(path):
		_cache_order.erase(path)
	else:
		_cache_bytes += _estimate_bytes(res)
	_cache[path] = res
	_cache_order.append(path)
	_enforce_budget()

func _enforce_budget() -> void:
	while _cache_bytes > _budget_bytes and _cache_order.size() > 1:
		var oldest: String = _cache_order.pop_front()
		if _cache.has(oldest):
			_cache_bytes -= _estimate_bytes(_cache[oldest])
			_cache.erase(oldest)
	if _cache_bytes < 0:
		_cache_bytes = 0

## Drop every pin except the keep list (match/login entry),
## cancel queued non-keep work, and stop in-flight non-keep
## loads from landing in the cache. Released paths re-request
## on the next home show.
func release_except(keep: Array) -> int:
	var dropped := 0
	for path in _cache.keys():
		if not keep.has(path):
			_cache_bytes -= _estimate_bytes(_cache[path])
			_cache.erase(path)
			_cache_order.erase(path)
			dropped += 1
	if _cache_bytes < 0:
		_cache_bytes = 0
	var kept_queue: Array = []
	for path in _queue:
		if keep.has(path):
			kept_queue.append(path)
		else:
			_settled += 1
	_queue = kept_queue
	for path in _pending:
		if not keep.has(path):
			_ignored[path] = true
	return dropped

## Drop only these pins/queued loads (login art after entry),
## leaving home/page pins resident. release_except(PAGE) used
## to drop every home pin at the exact login->home reveal.
func release_paths(paths: Array) -> int:
	var dropped := 0
	for path in paths:
		var p := String(path)
		if _cache.has(p):
			_cache_bytes -= _estimate_bytes(_cache[p])
			_cache.erase(p)
			_cache_order.erase(p)
			dropped += 1
		if _queue.has(p):
			_queue.erase(p)
			_settled += 1
		if _pending.has(p):
			_ignored[p] = true
	if _cache_bytes < 0:
		_cache_bytes = 0
	return dropped

## Test observability.
func ignored_count() -> int:
	return _ignored.size()

func is_done() -> bool:
	return _pending.is_empty() and _queue.is_empty()

## 0..1 across everything ever requested (1 when none).
func progress() -> float:
	if _requested == 0:
		return 1.0
	return clampf(float(_settled) / float(_requested), 0.0, 1.0)

func pending_count() -> int:
	return _pending.size() + _queue.size()

func cached_count() -> int:
	return _cache.size()

func cached_bytes() -> int:
	return _cache_bytes
