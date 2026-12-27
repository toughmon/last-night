class_name Eruptions
extends Node2D
## Fire, ice, water, thorns and poison that break out of the floor where a boss
## strikes. A blow fills the very shape its warning showed, so what burns is
## what hurts. Sorted in among the actors: one can stand behind the ice.

## per: floor (square pixels) for one sprite, most: sprites for one blow, size:
## smallest and largest, life: seconds they stand, ring: tint of the torn floor,
## light: what falls on the floor around, kinds: that many different pictures
const LOOK := {
	storm = {per = 6000.0, most = 16, shake = 9.0, sound = "thunder", ring = Color(0.95, 0.85, 1.15), light = Color(0.62, 0.42, 1.0, 0.4)},
	flame = {key = "spells/hellfire_", frames = 6, per = 2900.0, most = 40, size = [0.48, 0.82], life = 0.8, color = Color.WHITE, shake = 7.0, sound = "explode", ring = Color(1.1, 0.8, 0.7), light = Color(1.0, 0.34, 0.12, 0.34)},
	ice = {key = "spells/ice_spikes", per = 4200.0, most = 30, size = [0.36, 0.62], life = 0.7, color = Color.WHITE, shake = 8.0, sound = "ice", chill = 1.1, ring = Color(1.5, 2.3, 3.0), light = Color(0.5, 0.75, 1.0, 0.4)},
	water = {key = "effects/water_splash", per = 3300.0, most = 34, size = [0.27, 0.46], life = 0.55, color = Color(0.9, 1.08, 1.12), shake = 5.0, sound = "splash", ring = Color(0.9, 1.6, 1.8), light = Color(0.3, 0.7, 0.75, 0.35)},
	thorn = {key = "spells/briar_", kinds = 2, per = 4000.0, most = 32, size = [0.4, 0.68], life = 0.8, color = Color.WHITE, shake = 6.0, sound = "whip", ring = Color(1.1, 0.8, 0.8), light = Color(0.8, 0.12, 0.12, 0.22)},
	poison = {key = "effects/poison_cloud", per = 7000.0, most = 18, size = [0.3, 0.48], life = 0.95, color = Color(0.95, 1.15, 0.7, 0.85), shake = 4.0, sound = "splash", ring = Color(0.95, 1.1, 0.8), light = Color(0.45, 0.6, 0.15, 0.4)},
}
const RUN := 3400.0              ## how fast a blow spreads from where it starts
const HUE := Color(0.60, 0.36, 1.0)     ## boss lightning is violet; the hero's own is blue
const CAP := 220
## Where the thickest strokes of lightning run, in parts of the picture.
const SPINES := {
	line = [[Vector2(0.755, 0.98), Vector2(0.755, 0.04)]],
	triple = [[Vector2(0.172, 0.98), Vector2(0.172, 0.05)], [Vector2(0.5, 0.98), Vector2(0.5, 0.05)], [Vector2(0.826, 0.98), Vector2(0.826, 0.05)]],
	cross = [[Vector2(0.5, 0.04), Vector2(0.5, 0.96)], [Vector2(0.04, 0.5), Vector2(0.96, 0.5)]],
}

var game: Game
var _live: Array = []
var _pool: Array = []


## Everything the elements are drawn with, to be loaded before the first blow.
static func pictures() -> Array:
	var out: Array = ["effects/storm_bolt", "effects/lightning", "effects/holy_light", "decals/cracks"]
	for element: String in LOOK:
		var look: Dictionary = LOOK[element]
		if look.has("key"):
			for i in int(look.get("frames", look.get("kinds", 1))):
				out.append(look.key + (str(i) if look.has("frames") or look.has("kinds") else ""))
	for i in 4:
		out.append_array(["spells/hellbreath_%d" % i, "spells/meteor_%d" % i])
	return out


## Lets `element` break out all over a warning shape. Returns the places.
func fill(shape: String, node: Sprite2D, size: Vector2, element: String, from: Vector2, life := 0.0) -> Array:
	var look: Dictionary = LOOK[element]
	var ground := size.x * size.y * game.telegraphs.share(shape)
	var n := clampi(ceili(ground / look.per), 4, look.most)
	var spots := _scatter(shape, node, n, sqrt(ground / n) * 0.72)
	for i in range(0, spots.size(), 4):
		game.fx.burst("holy_light", spots[i], sqrt(ground / n) / 62.0, look.light, 0.5, {add = true, floor = true, squash = 0.7, hold = 0.3})
	if element == "storm":
		_storm(shape, node, spots, from, sqrt(ground / n))
		return spots
	# few sprites for much floor: make them bigger
	var k := clampf(sqrt(ground / (look.per * n)), 1.0, 1.45)
	for at: Vector2 in spots:
		_raise(element, at, k * randf_range(look.size[0], look.size[1]), at.distance_to(from) / RUN, life if life > 0.0 else look.life * randf_range(0.85, 1.15))
	return spots


## Darts thrown at the shape, none too close to another.
func _scatter(shape: String, node: Sprite2D, n: int, gap: float) -> Array:
	var spots: Array = []
	var box := node.get_rect()
	var place := node.get_transform()
	for i in n * 9:
		if spots.size() >= n:
			break
		var at := place * (box.position + box.size * Vector2(randf(), randf()))
		if spots.all(func(p: Vector2) -> bool: return p.distance_squared_to(at) > gap * gap) and game.telegraphs.covers(shape, node, at):
			spots.append(at)
	return spots


## A web of lightning that keeps to the shape, and bolts from the sky into it.
func _storm(shape: String, node: Sprite2D, spots: Array, from: Vector2, gap: float) -> void:
	var inside := func(a: Vector2, b: Vector2) -> bool:
		return [0.25, 0.5, 0.75].all(func(k: float) -> bool: return game.telegraphs.covers(shape, node, a.lerp(b, k)))
	var place := node.get_transform()
	var full := Vector2(node.texture.get_size())
	for spine: Array in SPINES.get(shape, []):
		var a: Vector2 = place * (node.offset + full * spine[0])
		var b: Vector2 = place * (node.offset + full * spine[1])
		game.fx.bolt(a, b, 0.5)
		game.fx.arc(a, b, 0.8, HUE, 0.4)
	var knots := spots.duplicate()
	if game.telegraphs.covers(shape, node, from):
		knots.push_front(from)
	for i in knots.size():
		var near := range(i + 1, knots.size()).filter(func(j: int) -> bool: return knots[i].distance_to(knots[j]) < gap * 2.4 and inside.call(knots[i], knots[j]))
		near.sort_custom(func(a: int, b: int) -> bool: return knots[i].distance_squared_to(knots[a]) < knots[i].distance_squared_to(knots[b]))
		for j: int in near.slice(0, 2):
			game.fx.arc(knots[i], knots[j], randf_range(0.6, 0.95), HUE, 0.42)
	for i in mini(spots.size(), 2 + spots.size() / 4):
		game.fx.lightning(spots[i], randf_range(0.55, 0.75), Color.WHITE)
	for at: Vector2 in spots:
		game.fx.burst("", at, randf_range(0.2, 0.34), Color(0.75, 0.6, 1.0, 0.75), 0.9, {key = "decals/cracks", floor = true, grow = 0.1, hold = 0.4, rot = randf() * TAU})


static func picture(element: String) -> String:
	var look: Dictionary = LOOK[element]
	return look.key + ("0" if look.has("frames") else str(randi() % int(look.kinds)) if look.has("kinds") else "")


func _raise(element: String, at: Vector2, size: float, wait: float, life: float) -> void:
	if _live.size() >= CAP:
		return
	var look: Dictionary = LOOK[element]
	var key := picture(element)
	var s: Sprite2D
	if _pool.is_empty():
		s = Sprite2D.new()
		s.centered = false
		add_child(s)
	else:
		s = _pool.pop_back()
	s.texture = Art.tex(key)
	s.offset = -Art.anchor(key)
	s.position = at
	s.modulate = look.color
	s.scale = Vector2.ZERO
	s.flip_h = randf() < 0.5
	if s.flip_h:
		s.offset.x = Art.anchor(key).x - s.texture.get_width()
	s.visible = true
	_live.append({node = s, t = -wait, life = life, size = size, look = look, seed = randf() * 9.0})


func tick(dt: float) -> void:
	for i in range(_live.size() - 1, -1, -1):
		var b: Dictionary = _live[i]
		var s: Sprite2D = b.node
		b.t += dt
		if b.t >= b.life:
			s.visible = false
			_pool.append(s)
			_live.remove_at(i)
			continue
		if b.t < 0.0:
			continue
		# out of the floor within a tenth of a second, and back into it at the end
		var up := minf(1.0, b.t / 0.1)
		var left: float = b.life - b.t
		var tall := up * (1.0 + 0.35 * sin(up * PI))
		if b.look.has("frames"):
			s.texture = Art.tex(b.look.key + str(int(b.t * 14.0 + b.seed) % int(b.look.frames)))
			tall *= 1.0 + 0.1 * sin(b.t * 17.0 + b.seed)
		s.modulate.a = b.look.color.a * minf(1.0, left / 0.22)
		tall *= lerpf(0.55, 1.0, minf(1.0, left / 0.22))
		s.scale = Vector2(lerpf(0.6, 1.0, up), tall) * b.size


func clear() -> void:
	for b: Dictionary in _live:
		b.node.visible = false
		_pool.append(b.node)
	_live.clear()


func count() -> int:
	return _live.size()
