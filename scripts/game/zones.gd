class_name Zones
extends Node2D
## Lingering ground: holy water and flames that burn the horde, and the poison,
## fire and spores the horde leaves for the player.

const LOOK := {
	holy = {key = "decals/puddle", color = Color(1.5, 1.9, 2.3, 0.85), glow = Color(0.45, 0.7, 1.0, 0.4)},
	blaze = {key = "decals/scorch", color = Color(1.0, 0.9, 0.85, 0.9), glow = Color(1.0, 0.45, 0.15, 0.28)},
	poison = {key = "effects/poison_cloud", color = Color(0.9, 1.1, 0.7, 0.8), glow = Color(0.5, 0.7, 0.2, 0.2)},
	fire = {key = "decals/ash", color = Color(1.3, 0.9, 0.75, 0.9), glow = Color(1.0, 0.25, 0.12, 0.4)},
	thorns = {key = "spells/briar_0", color = Color(0.9, 0.85, 0.85, 1.0), glow = Color(0.7, 0.08, 0.08, 0.35)},
}

var game: Game
var _live: Array = []
var _add := CanvasItemMaterial.new()


func _ready() -> void:
	_add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD


func holy(at: Vector2, radius: float, damage: float, life: float, slow: bool) -> void:
	_add_zone(at, radius, damage, life, "holy", "holywater", slow)


## The hero's own fire. Not to be mistaken for the horde's, which burns crimson
## within a red rim.
func burn(at: Vector2, radius: float, damage: float, life: float, weapon: String) -> void:
	_add_zone(at, radius, damage, life, "blaze", weapon, false)


## Ground that has just caught fire does not hurt yet: there is time to step off.
const CATCH := 0.8


func hostile(at: Vector2, radius: float, damage: float, life: float, look: String) -> void:
	_add_zone(at, radius, damage, life, look, "", false)


func _add_zone(at: Vector2, radius: float, damage: float, life: float, look: String, weapon: String, slow: bool) -> void:
	var node := Node2D.new()
	node.position = at
	var l: Dictionary = LOOK[look]
	var glow := Sprite2D.new()
	glow.texture = Art.tex("effects/holy_light")
	glow.material = _add
	glow.modulate = l.glow
	glow.scale = Vector2.ONE * radius * 2.5 / 260.0
	node.add_child(glow)
	var body := Sprite2D.new()
	body.texture = Art.tex(l.key)
	body.modulate = l.color
	body.rotation = randf() * TAU if look != "thorns" else 0.0
	body.scale = Vector2.ONE * radius * 2.15 / body.texture.get_width()
	node.add_child(body)
	var flames: Array = []
	if look in ["fire", "thorns"]:
		var rim := Sprite2D.new()
		rim.texture = Art.tex("telegraph/circle")
		rim.modulate = Color(1, 1, 1, 0.4)
		rim.scale = Vector2.ONE * radius * 1.75 / rim.texture.get_width()
		node.add_child(rim)
		node.move_child(rim, 1)
	if look in ["blaze", "fire"]:
		var strip := "spells/flame_0" if look == "blaze" else "spells/hellfire_0"
		for k in 5 if look == "blaze" else 3:
			var f := Sprite2D.new()
			f.texture = Art.tex(strip)
			f.offset = f.texture.get_size() * 0.5 - Art.anchor(strip)
			f.position = Vector2.from_angle(TAU * k / 5.0 + randf()) * radius * randf_range(0.25, 0.75) * Vector2(1.0, 0.8)
			f.scale = Vector2.ONE * (randf_range(0.42, 0.62) if look == "blaze" else radius * randf_range(0.0075, 0.0105))
			flames.append(f)
		flames.sort_custom(func(a: Sprite2D, b: Sprite2D) -> bool: return a.position.y < b.position.y)
		for f: Sprite2D in flames:
			node.add_child(f)
	add_child(node)
	_live.append({node = node, body = body, r = radius, damage = damage, life = life, t = 0.0, next = 0.0, flames = flames, weapon = weapon, hostile = weapon == "", slow = slow, look = look})


func tick(dt: float) -> void:
	for i in range(_live.size() - 1, -1, -1):
		var z: Dictionary = _live[i]
		z.t += dt
		z.next -= dt
		if z.t >= z.life:
			z.node.queue_free()
			_live.remove_at(i)
			continue
		var grow := minf(1.0, z.t * 5.0)
		z.node.scale = Vector2.ONE * grow
		z.node.modulate.a = minf(1.0, (z.life - z.t) * 2.5)
		for k in z.flames.size():
			z.flames[k].texture = Art.tex("spells/flame_%d" % (int(z.t * 11.0 + k * 1.7) % 4) if z.look == "blaze" else "spells/hellfire_%d" % (int(z.t * 13.0 + k * 1.7) % 6))
		if z.look not in ["thorns", "blaze"]:
			z.body.rotation += dt * 0.35
		if z.next <= 0.0:
			var at: Vector2 = z.node.position
			if z.hostile:
				z.next = 0.12
				if z.t > CATCH and at.distance_to(game.player.position) < z.r * 0.85:
					game.player.hurt(z.damage, null, "zone")
			else:
				z.next = 0.42
				for e: Enemy in game.grid.in_circle(at, z.r):
					game.strike(e, z.damage, z.weapon, at, 0.0)
					if z.slow:
						e.slow = 0.7
						e.slow_mul = 0.55


func clear() -> void:
	for z: Dictionary in _live:
		z.node.queue_free()
	_live.clear()
