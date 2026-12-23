extends RefCounted

## Dec 17 performance spec (adapted): threaded loading.
## This game is ONE scene (scenes/main.tscn) with every screen
## built in code, so there is no change_scene_to_file to make
## threaded — the equivalent stall is synchronous load() of the
## next screen's textures inside its _ready, on the main thread,
## at tap time. This helper requests those resources on Godot's
## loader threads (ResourceLoader.load_threaded_request) while
## the current screen is up (login screen / splash video), so
## the next screen's load() calls hit the resource cache and
## return instantly. Poll from the owner's _process — polling
## never blocks; a failed request is dropped and the screen's
## own load() remains the fallback, exactly as before.
## No class_name on purpose (loaded via preload), same as
## bms_brand.gd / launch_intro.gd.

var _pending: Array = [] # paths requested, not yet collected
var _cache: Dictionary = {} # path -> Resource (kept alive)
# Dec 23 v14.25: pending loads released by release_except (match
# entry) are marked ignored — the loader thread cannot be
# cancelled, but poll() discards the result instead of caching
# (pinning) it into the match. Re-requesting a path un-ignores it.
var _ignored: Dictionary = {} # path -> true
var _requested := 0
var _settled := 0

## Queue resources for background loading. Safe to call again
## with overlapping paths; already-cached/pending ones skip.
func request(paths: Array) -> void:
	for p in paths:
		var path := String(p)
		_ignored.erase(path) # wanted again: cache it when it lands
		if path == "" or _cache.has(path) or _pending.has(path):
			continue
		if ResourceLoader.has_cached(path):
			_cache[path] = ResourceLoader.load(path)
			continue
		var err := ResourceLoader.load_threaded_request(path, "", true)
		if err == OK:
			_pending.append(path)
			_requested += 1
		# err != OK: leave it — the screen's load() fallback
		# behaves exactly as it did before this helper existed.

## Collect finished loads. Call once per frame from _process;
## returns immediately when nothing is pending.
func poll() -> void:
	if _pending.is_empty():
		return
	var still: Array = []
	for path in _pending:
		var status := ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			var res: Resource = ResourceLoader.load_threaded_get(path)
			if _ignored.has(path):
				_ignored.erase(path) # released for match: discard
			else:
				_cache[path] = res
			_settled += 1
		elif status == ResourceLoader.THREAD_LOAD_FAILED \
				or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			_ignored.erase(path)
			_settled += 1 # dropped; load() fallback at use time
		else:
			still.append(path)
	_pending = still

## Dec 19 night crash-again: drop every cached texture except
## the keep list, freeing RAM before a match (the page art for
## shop/pass/tour/profile was pinned for the whole session by
## this cache). Released paths simply re-request on the next
## home show — request() already dedupes by cache/pending.
func release_except(keep: Array) -> int:
	var dropped := 0
	for path in _cache.keys():
		if not keep.has(path):
			_cache.erase(path)
			dropped += 1
	# Dec 23: also stop pending non-keep loads from landing in
	# the cache mid-match (requested just before the tap).
	for path in _pending:
		if not keep.has(path):
			_ignored[path] = true
	return dropped

## Test observability: pending loads marked discard-on-land.
func ignored_count() -> int:
	return _ignored.size()

func is_done() -> bool:
	return _pending.is_empty()

## 0..1 across everything ever requested (1 when none).
func progress() -> float:
	if _requested == 0:
		return 1.0
	return clampf(float(_settled) / float(_requested), 0.0, 1.0)

func pending_count() -> int:
	return _pending.size()

func cached_count() -> int:
	return _cache.size()
