class_name Telegraphs
extends Node2D
## Attack warnings on the floor. The damage test samples the very picture that
## is drawn, so what looks safe is safe.

const SHADER := preload("res://shaders/telegraph.gdshader")
## Where the shape is pinned to its position (0..1 of the texture).
const PIVOT := {fan = Vector2(0.5, 0.985), line = Vector2(0.5, 0.99), triple = Vector2(0.5, 0.99)}
const FROM_BASE := ["fan", "line", "triple"]

var game: Game
var _live: Array = []
var _images: Dictionary = {}
var _material := ShaderMaterial.new()


func _ready() -> void:
	_material.shader = SHADER


## size: world width and height of the picture. Line-like shapes point along
## `angle` starting at `at`; the others are centred on it.
## opts: fx, chill (slow seconds), then (Callable), quiet, owner (Enemy)
func add(shape: String, at: Vector2, angle: float, size: Vector2, delay: float, damage: float, opts := {}) -> void:
	var tex := Art.tex("telegraph/" + shape)
	var s := Sprite2D.new()
	s.texture = tex
	s.material = _material
	s.centered = false
	s.offset = -Vector2(tex.get_size()) * PIVOT.get(shape, Vector2(0.5, 0.5))
	s.position = at
	s.rotation = angle + (PI / 2 if shape in FROM_BASE else 0.0)
	s.scale = size / tex.get_size()
	add_child(s)
	s.set_instance_shader_parameter(&"mode", 1.0 if shape in FROM_BASE else 0.0)
	s.set_instance_shader_parameter(&"progress", 0.0)
	_live.append({shape = shape, node = s, t = 0.0, delay = delay, damage = damage, opts = opts, fired = false, size = size,
		owner_uid = opts.owner.uid if opts.get("owner") != null else 0})


func covers(shape: String, node: Sprite2D, point: Vector2) -> bool:
	if not _images.has(shape):
		var img := node.texture.get_image()
		if img.is_compressed():
			img.decompress()
		_images[shape] = img
	var image: Image = _images[shape]
	var px := node.get_transform().affine_inverse() * point - node.offset
	if px.x < 0 or px.y < 0 or px.x >= image.get_width() or px.y >= image.get_height():
		return false
	return image.get_pixel(int(px.x), int(px.y)).a > 0.4


func tick(dt: float) -> void:
	for i in range(_live.size() - 1, -1, -1):
		var g: Dictionary = _live[i]
		var node: Sprite2D = g.node
		g.t += dt
		var owner_enemy: Enemy = g.opts.get("owner")
		if owner_enemy != null and (not owner_enemy.alive or owner_enemy.uid != g.owner_uid) and not g.fired:
			_remove(i)
			continue
		if not g.fired:
			node.set_instance_shader_parameter(&"progress", clampf(g.t / g.delay, 0.0, 1.0))
			if g.t >= g.delay:
				g.fired = true
				g.t = 0.0
				_fire(g)
		else:
			node.set_instance_shader_parameter(&"fade", 1.0 - g.t / 0.18)
			if g.t > 0.18:
				_remove(i)


func _fire(g: Dictionary) -> void:
	var node: Sprite2D = g.node
	var player := game.player
	if g.damage > 0.0 and covers(g.shape, node, player.position):
		player.hurt(g.damage, null, "telegraph")
		if g.opts.has("chill"):
			player.chill(g.opts.chill)
	var centre := node.position
	if g.shape in FROM_BASE:
		centre += Vector2.from_angle(node.rotation - PI / 2) * g.size.y * 0.5
	match g.opts.get("fx", ""):
		"slam":
			game.fx.burst("shock_ring", centre, g.size.x / 300.0, Color.WHITE, 0.45, {floor = true, grow = 0.25})
			game.shake(9.0)
			Sfx.play("slam", centre)
		"ice":
			game.fx.burst("shock_ring", centre, g.size.x / 300.0, Color(0.7, 1.0, 1.35), 0.45, {floor = true, grow = 0.25})
			game.shake(8.0)
			Sfx.play("ice", centre)
		"frost":
			game.fx.burst("water_splash", centre, g.size.x / 420.0, Color(0.85, 1.0, 1.2), 0.4)
			Sfx.play("ice", centre)
		"bolt":
			game.fx.lightning(centre, 0.62, Color.WHITE)
		"blast":
			game.fx.burst("levelup_ring", centre, g.size.x / 210.0, Color(1.2, 0.8, 0.6), 0.45, {add = true})
			game.shake(6.0)
			Sfx.play("explode", centre)
		"thorn":
			game.fx.burst("bone_shards", centre, g.size.x / 330.0, Color(0.75, 0.4, 0.4), 0.35)
			Sfx.play("whip", centre)
		"water":
			game.fx.burst("water_splash", centre, maxf(g.size.x, g.size.y * 0.4) / 380.0, Color.WHITE, 0.5)
			Sfx.play("splash", centre)
		"sweep":
			game.shake(5.0)
			Sfx.play("swing_heavy", centre)
	if g.opts.has("then"):
		g.opts.then.call()


func _remove(i: int) -> void:
	_live[i].node.queue_free()
	_live.remove_at(i)


func clear() -> void:
	for i in range(_live.size() - 1, -1, -1):
		_remove(i)


func count() -> int:
	return _live.size()
