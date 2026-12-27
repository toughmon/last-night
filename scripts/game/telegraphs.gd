class_name Telegraphs
extends Node2D
## Attack warnings on the floor. The damage test samples the very picture that
## is drawn, so what looks safe is safe.

const SHADER := preload("res://shaders/telegraph.gdshader")
## Where the shape is pinned to its position (0..1 of the texture). The line is
## painted in the right half of its picture.
const PIVOT := {fan = Vector2(0.5, 0.985), line = Vector2(0.755, 0.99), triple = Vector2(0.5, 0.99)}
const FADE := 0.26
const FROM_BASE := ["fan", "line", "triple"]

var game: Game
var _live: Array = []
var _images: Dictionary = {}
var _shares: Dictionary = {}
var _material := ShaderMaterial.new()


func _ready() -> void:
	_material.shader = SHADER


## size: world width and height of the picture. Line-like shapes point along
## `angle` starting at `at`; the others are centred on it.
## opts: fx (an element of Eruptions, or a lesser effect below), chill (slow
## seconds), then (Callable), quiet, owner (Enemy), hold (goes on hurting for so
## many seconds), leave ([look, radius, how many, seconds]: burning ground)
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


func _image(shape: String) -> Image:
	if not _images.has(shape):
		var img := Art.tex("telegraph/" + shape).get_image()
		if img.is_compressed():
			img.decompress()
		_images[shape] = img
	return _images[shape]


## How much of its picture a shape fills, 0..1.
func share(shape: String) -> float:
	if not _shares.has(shape):
		var img := _image(shape)
		var full := 0
		for y in 32:
			for x in 32:
				full += int(img.get_pixel(int((x + 0.5) / 32.0 * img.get_width()), int((y + 0.5) / 32.0 * img.get_height())).a > 0.4)
		_shares[shape] = full / 1024.0
	return _shares[shape]


func covers(shape: String, node: Sprite2D, point: Vector2) -> bool:
	var image := _image(shape)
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
			var hold: float = g.opts.get("hold", 0.0)
			if g.t < hold:
				node.set_instance_shader_parameter(&"fade", 0.55)
				if g.damage > 0.0 and covers(g.shape, node, game.player.position):
					game.player.hurt(g.damage * 0.6, null, "telegraph")
				continue
			node.set_instance_shader_parameter(&"fade", (1.0 - (g.t - hold) / FADE) * (0.55 if hold > 0.0 else 1.0))
			if g.t > hold + FADE:
				_remove(i)


func _fire(g: Dictionary) -> void:
	var node: Sprite2D = g.node
	var player := game.player
	var element: String = g.opts.get("fx", "") if Eruptions.LOOK.has(g.opts.get("fx", "")) else ""
	var cold: float = g.opts.get("chill", Eruptions.LOOK[element].get("chill", 0.0) if element != "" else 0.0)
	if g.damage > 0.0 and covers(g.shape, node, player.position):
		player.hurt(g.damage, null, "telegraph")
		if cold > 0.0:
			player.chill(cold)
	var centre := node.position
	if g.shape in FROM_BASE:
		centre += Vector2.from_angle(node.rotation - PI / 2) * g.size.y * 0.5
	if element != "":
		_break_out(g, element, centre)
	match g.opts.get("fx", "") if element == "" else "":
		"slam":
			game.fx.burst("shock_ring", centre, g.size.x / 300.0, Color.WHITE, 0.45, {floor = true, grow = 0.25})
			game.shake(9.0)
			Sfx.play("slam", centre)
		"frost":
			game.fx.burst("water_splash", centre, g.size.x / 420.0, Color(0.85, 1.0, 1.2), 0.4)
			Sfx.play("ice", centre)
		"bolt":
			game.fx.lightning(centre, 0.62, Color.WHITE)
		"blast":
			game.fx.burst("levelup_ring", centre, g.size.x / 210.0, Color(1.2, 0.8, 0.6), 0.45, {add = true})
			game.shake(6.0)
			Sfx.play("explode", centre)
	if g.opts.has("then"):
		g.opts.then.call()


func _break_out(g: Dictionary, element: String, centre: Vector2) -> void:
	var from: Vector2 = g.node.position
	var spots := game.eruptions.fill(g.shape, g.node, g.size, element, from, g.opts.get("hold", 0.0))
	if g.shape == "circle":
		game.fx.burst("shock_ring", from, g.size.x / 300.0, Color(Eruptions.LOOK[element].ring, 0.8), 0.45, {floor = true, grow = 0.25})
	if g.opts.has("leave"):
		var leave: Array = g.opts.leave
		for k in mini(leave[2], spots.size()):
			game.zones.hostile(spots[k], leave[1], g.damage * 0.4, leave[3] * randf_range(0.85, 1.1), leave[0])
	if not g.opts.get("quiet", false):
		var look: Dictionary = Eruptions.LOOK[element]
		game.shake(look.shake)
		Sfx.play(look.sound, centre)


func _remove(i: int) -> void:
	_live[i].node.queue_free()
	_live.remove_at(i)


func clear() -> void:
	for i in range(_live.size() - 1, -1, -1):
		_remove(i)


func count() -> int:
	return _live.size()
