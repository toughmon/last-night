class_name Arena
extends RefCounted
## One chapter's battlefield: painted map, floor decals, obstacles and bounds.

const CENTER := Vector2(0.49, 0.535)
const RADII := Vector2(0.40, 0.425)
const POWER := 3.2
const PROP_RADIUS := {tombstone = 42, pillar = 48, coffin = 62, candelabra = 20, angel = 42, bones = 58, dead_tree = 46, cart = 60, fence = 66, well = 56, roses = 56, bell_shrine = 56}

var game: Game
var center := Vector2.ZERO
var _radii := Vector2.ZERO
var _props: Array = []       ## {pos, r, node}
var _nodes: Array = []


func build(owner: Game, chapter: int) -> void:
	game = owner
	center = Db.MAP_SIZE * CENTER
	_radii = Db.MAP_SIZE * RADII
	for n: Node in _nodes:
		n.queue_free()
	_nodes.clear()
	_props.clear()
	var info: Dictionary = Db.CHAPTERS[chapter]
	game.ground.texture = load("res://assets/backgrounds/ch%d.webp" % chapter)
	(game.ground.material as ShaderMaterial).set_shader_parameter(&"amount", info.shade)
	game.ground.self_modulate = info.tint
	game.actor_material.set_shader_parameter(&"lift", info.get("lift", 0.0))
	game.gear_material.set_shader_parameter(&"lift", info.get("lift", 0.0))
	game.player.rig.set_lift(info.get("lift", 0.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7717 * chapter
	for i in 20:
		var d := Sprite2D.new()
		d.texture = Art.tex("decals/" + info.decals[i % info.decals.size()])
		d.position = center + Vector2.from_angle(rng.randf() * TAU) * _radii * sqrt(rng.randf()) * 0.92
		d.rotation = rng.randf() * TAU
		d.scale = Vector2.ONE * rng.randf_range(0.42, 0.85)
		d.modulate = Color(1, 1, 1, rng.randf_range(0.35, 0.6))
		game.decal_layer.add_child(d)
		_nodes.append(d)
	var tries := 0
	while _props.size() < 9 and tries < 400:
		tries += 1
		var at := center + Vector2.from_angle(rng.randf() * TAU) * _radii * rng.randf_range(0.42, 0.88)
		if _props.all(func(p: Dictionary) -> bool: return p.pos.distance_to(at) > 380.0):
			_add_prop(info.props[_props.size() % info.props.size()], at, rng)


func _add_prop(id: String, at: Vector2, rng: RandomNumberGenerator) -> void:
	var s := Sprite2D.new()
	var key := "props/" + id
	s.texture = Art.tex(key)
	s.centered = false
	s.offset = -Art.anchor(key) + Vector2(0, 30)
	var size := rng.randf_range(0.50, 0.60)
	s.scale = Vector2(size * (-1.0 if rng.randf() < 0.5 else 1.0), size)
	s.position = at
	game.actors.add_child(s)
	_nodes.append(s)
	_props.append({pos = at, r = float(PROP_RADIUS[id]), node = s, h = s.texture.get_height() * size})
	if id == "candelabra":
		var glow := Sprite2D.new()
		glow.texture = Art.tex("effects/holy_light")
		glow.material = CanvasItemMaterial.new()
		glow.material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		glow.modulate = Color(1.0, 0.6, 0.3, 0.28)
		glow.scale = Vector2(2.4, 1.6)
		glow.position = at
		game.decal_layer.add_child(glow)
		_nodes.append(glow)


func clamp_inside(p: Vector2) -> Vector2:
	var d := (p - center) / _radii
	var v := pow(pow(absf(d.x), POWER) + pow(absf(d.y), POWER), 1.0 / POWER)
	return p if v <= 1.0 else center + d / v * _radii


## Keep a body out of tombs, wells and trees.
func push_out(p: Vector2, radius: float) -> Vector2:
	for o: Dictionary in _props:
		var d: Vector2 = p - o.pos
		d.y *= 1.35        # obstacles are wider than they are deep
		var want: float = o.r + radius
		var l2 := d.length_squared()
		if l2 < want * want and l2 > 0.01:
			var l := sqrt(l2)
			var n := d / l * want
			p = o.pos + Vector2(n.x, n.y / 1.35)
	return p


func random_point(margin := 0.85) -> Vector2:
	return center + Vector2.from_angle(randf() * TAU) * _radii * sqrt(randf()) * margin


## Let the hero show through anything that hides them.
func tick(dt: float) -> void:
	var p := game.player.position
	for o: Dictionary in _props:
		var hides: bool = p.y < o.pos.y and p.y > o.pos.y - o.h and absf(p.x - o.pos.x) < o.r + 34.0
		o.node.modulate.a = move_toward(o.node.modulate.a, 0.45 if hides else 1.0, dt * 4.0)
