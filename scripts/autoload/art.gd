extends Node
## Lazy texture access for the sliced sprites. Keys are paths below
## res://assets/sprites without extension, e.g. "foes/ch1/shadow_imp".

const ROOT := "res://assets/sprites/"

var _manifest: Dictionary = {}
var _cache: Dictionary = {}
var _warming: Dictionary = {}


func _enter_tree() -> void:
	var text := FileAccess.get_file_as_string(ROOT + "manifest.json")
	_manifest = JSON.parse_string(text)


func has(key: String) -> bool:
	return _manifest.has(key)


func tex(key: String) -> Texture2D:
	var t: Texture2D = _cache.get(key)
	if t == null:
		if _warming.erase(key):
			t = ResourceLoader.load_threaded_get(path(key))      # nearly here: wait for it
		else:
			t = load(path(key))
		assert(t != null, "missing sprite: " + key)
		_cache[key] = t
	return t


func path(key: String) -> String:
	return ROOT + key + "." + _manifest[key].get("ext", "png")


## Start loading in the background, so that a newcomer does not stall the fight.
func warm(keys: Array) -> void:
	for key: String in keys:
		if has(key) and not _cache.has(key) and not _warming.has(key):
			ResourceLoader.load_threaded_request(path(key))
			_warming[key] = true


## Collect what has arrived; called once per frame.
func collect() -> void:
	for key: String in _warming.keys():
		if ResourceLoader.load_threaded_get_status(path(key)) != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			var t := ResourceLoader.load_threaded_get(path(key)) as Texture2D
			if t != null:
				_cache[key] = t
			_warming.erase(key)
			return


## Everything the asset tools noted down about a picture.
func info(key: String) -> Dictionary:
	return _manifest[key]


## Pixel in the texture that stands on the ground.
func anchor(key: String) -> Vector2:
	var a: Array = _manifest[key].anchor
	return Vector2(a[0], a[1])


## Drop textures that belong to a finished chapter.
func forget(prefix: String) -> void:
	for key: String in _cache.keys():
		if key.begins_with(prefix):
			_cache.erase(key)
