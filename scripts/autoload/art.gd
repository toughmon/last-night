extends Node
## Lazy texture access for the sliced sprites. Keys are paths below
## res://assets/sprites without extension, e.g. "enemies/ch1/shadow_imp".

const ROOT := "res://assets/sprites/"

var _manifest: Dictionary = {}
var _cache: Dictionary = {}


func _enter_tree() -> void:
	var text := FileAccess.get_file_as_string(ROOT + "manifest.json")
	_manifest = JSON.parse_string(text)


func has(key: String) -> bool:
	return _manifest.has(key)


func tex(key: String) -> Texture2D:
	var t: Texture2D = _cache.get(key)
	if t == null:
		t = load(ROOT + key + ".png")
		assert(t != null, "missing sprite: " + key)
		_cache[key] = t
	return t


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
