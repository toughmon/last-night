class_name Shots
extends Node2D
## Everything that flies: the player's weapons and enemy fire.

enum Mode { STRAIGHT, HOMING, RETURN, LOB }

const HOSTILE := {
	poison = {key = "effects/poison_cloud", size = 0.17, speed = 0.0, color = Color(0.95, 1.1, 0.8), zone = "poison"},
	flame = {key = "effects/levelup_ring", size = 0.0, speed = 250.0, color = Color(1.0, 0.66, 0.3), glow = true},
	dust = {key = "", size = 0.0, speed = 215.0, color = Color(0.95, 0.72, 0.25), glow = true, fan = 3},
	dawn = {key = "", size = 0.0, speed = 265.0, color = Color(1.0, 0.55, 0.65), glow = true, fan = 2},
	mirror = {key = "", size = 0.0, speed = 330.0, color = Color(0.85, 0.88, 0.95), glow = true},
	glass = {key = "", size = 0.0, speed = 285.0, color = Color(0.66, 0.4, 0.95), glow = true},
	feather = {key = "", size = 0.0, speed = 240.0, color = Color(0.5, 0.36, 0.68), glow = true},
	ember = {key = "", size = 0.0, speed = 225.0, color = Color(1.0, 0.48, 0.18), glow = true},
	petal = {key = "", size = 0.0, speed = 205.0, color = Color(0.92, 0.2, 0.24), glow = true},
	water = {key = "", size = 0.0, speed = 235.0, color = Color(0.4, 0.85, 0.85), glow = true},
	ice = {key = "", size = 0.0, speed = 245.0, color = Color(0.66, 0.88, 1.0), glow = true},
}

var game: Game
var _live: Array = []
var _pool: Array = []
var _orb: Texture2D
var _add := CanvasItemMaterial.new()


func _ready() -> void:
	_add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_orb = _make_orb()


## Enemy bullets: bright core, dark rim, readable on snow and on black stone.
func _make_orb() -> Texture2D:
	var img := Image.create(64, 64, true, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var d := Vector2(x - 31.5, y - 31.5).length() / 31.5
			var c := Color(0, 0, 0, 0)
			if d < 0.42:
				c = Color(1, 1, 1, 1)
			elif d < 0.70:
				c = Color(0.72, 0.72, 0.72, 1)
			elif d < 0.88:
				c = Color(0.10, 0.10, 0.10, 0.95)
			elif d < 1.0:
				c = Color(0.05, 0.05, 0.05, (1.0 - d) / 0.12 * 0.7)
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## opts: mode, pierce, knock, spin, aim (sprite's own angle), target, life, arc,
## on_land (Callable), color, slow and freeze (seconds), trail, hit_gap,
## frames (the key is the start of that many pictures, flying to the right),
## on_hit (Callable with the place: the shot bursts instead of striking)
func fire(weapon: String, key: String, at: Vector2, vel: Vector2, size: float, radius: float, damage: float, opts := {}) -> void:
	var s := _take()
	var frames: int = opts.get("frames", 0)
	s.texture = Art.tex(key + "0" if frames > 0 else key)
	if frames > 0:
		s.offset = s.texture.get_size() * 0.5 - Art.anchor(key + "0")
		s.flip_v = vel.x < 0.0
	s.modulate = opts.get("color", Color.WHITE)
	s.position = at
	s.scale = Vector2.ONE * size
	s.rotation = vel.angle() + opts.get("aim", 0.0)
	_live.append({node = s, weapon = weapon, vel = vel, r = radius, damage = damage, hostile = false, t = 0.0,
		mode = opts.get("mode", Mode.STRAIGHT), life = opts.get("life", 1.2), pierce = opts.get("pierce", 1), knock = opts.get("knock", 60.0),
		spin = opts.get("spin", 0.0), aim = opts.get("aim", 0.0), target = opts.get("target"), target_uid = opts.target.uid if opts.get("target") != null else 0,
		from = at, to = opts.get("to", at), arc = opts.get("arc", 0.0), land = opts.get("on_land", Callable()), hits = {},
		hit_gap = opts.get("hit_gap", 99.0), speed = vel.length(), trail = opts.get("trail", Color(0, 0, 0, 0)), trail_t = 0.0, slow = opts.get("slow", 0.0), freeze = opts.get("freeze", 0.0),
		key = key, frames = frames, burst = opts.get("on_hit", Callable())})


func enemy_shot(kind: String, from: Vector2, at: Vector2, damage: float) -> void:
	var h: Dictionary = HOSTILE[kind]
	if kind == "poison":
		# lobbed flask: lands where the player stood
		var s := _take()
		s.texture = Art.tex("weapons/holywater_1")
		s.modulate = Color(0.6, 1.0, 0.45)
		s.scale = Vector2.ONE * 0.17
		s.position = from
		_live.append({node = s, hostile = true, mode = Mode.LOB, from = from, to = at, arc = 120.0, t = 0.0, life = 0.95, vel = Vector2.ZERO, r = 0.0, damage = damage, spin = 7.0,
			land = func() -> void: game.zones.hostile(at, 62.0, damage * 0.6, 3.2, "poison")})
		return
	var n: int = h.get("fan", 1)
	for i in n:
		var a := (at - from).angle() + (i - (n - 1) * 0.5) * 0.32
		bullet(kind, from, Vector2.from_angle(a) * float(h.speed), damage)


func bullet(kind: String, from: Vector2, vel: Vector2, damage: float, size := 1.0) -> void:
	if _live.size() > 420:
		return
	var s := _take()
	s.texture = _orb
	s.modulate = HOSTILE[kind].color
	s.position = from
	s.scale = Vector2(0.46, 0.38) * size
	s.rotation = vel.angle()
	_live.append({node = s, hostile = true, mode = Mode.STRAIGHT, vel = vel, r = 9.0 * size, damage = damage, t = 0.0, life = 6.0, spin = 0.0, from = from, land = Callable()})


func _take() -> Sprite2D:
	var s: Sprite2D
	if _pool.is_empty():
		s = Sprite2D.new()
		add_child(s)
	else:
		s = _pool.pop_back()
	s.visible = true
	s.material = null
	s.flip_v = false
	s.offset = Vector2.ZERO
	return s


func tick(dt: float) -> void:
	var player := game.player
	for i in range(_live.size() - 1, -1, -1):
		var b: Dictionary = _live[i]
		var s: Sprite2D = b.node
		b.t += dt
		if b.t >= b.life:
			if b.land.is_valid():
				b.land.call()
			elif not b.hostile and b.burst.is_valid():
				b.burst.call(s.position)
			_drop(i)
			continue
		if not b.hostile and b.frames > 0:
			s.texture = Art.tex(b.key + str(int(b.t * 15.0) % int(b.frames)))
		match b.mode:
			Mode.LOB:
				var k: float = b.t / b.life
				s.position = b.from.lerp(b.to, k) - Vector2(0, sin(k * PI) * b.arc)
				s.rotation += b.spin * dt
				continue
			Mode.HOMING:
				var e: Enemy = b.target
				if e == null or not e.alive or e.uid != b.target_uid:
					e = game.grid.nearest(s.position, 620.0, b.hits)
					b.target = e
					b.target_uid = e.uid if e != null else 0
				if e != null:
					var want: Vector2 = (e.position - Vector2(0, e.radius * 0.6) - s.position).normalized() * b.speed
					b.vel = b.vel.lerp(want, minf(1.0, dt * (5.0 + b.t * 9.0)))
				s.rotation = b.vel.angle() + b.aim
				s.scale.y = absf(s.scale.x) * (0.9 + 0.2 * sin(b.t * 26.0)) * (-1.0 if b.vel.x < 0 else 1.0)
			Mode.RETURN:
				var k: float = b.t / b.life
				if k > 0.42:
					var back: Vector2 = (player.position - Vector2(0, 45) - s.position)
					b.vel = b.vel.lerp(back.normalized() * b.speed * 1.35, minf(1.0, dt * 6.0))
					if back.length() < 40.0 and k > 0.55:
						_drop(i)
						continue
				else:
					b.vel *= exp(-dt * 1.6)
		s.position += b.vel * dt
		if b.spin != 0.0:
			s.rotation += b.spin * dt
		if b.hostile:
			var hit_r: float = b.r + player.radius * 0.62
			if s.position.distance_squared_to(player.position - Vector2(0, 26)) < hit_r * hit_r:
				if not game.arsenal.blocks(s.position):
					player.hurt(b.damage, null, "shot")
				_drop(i)
			elif not game.view_rect(260.0).has_point(s.position):
				_drop(i)
			elif game.arsenal.blocks(s.position):
				game.fx.burst("bone_shards", s.position, 0.16, Color.WHITE, 0.2)
				_drop(i)
			continue
		if b.trail.a > 0.0:
			b.trail_t -= dt
			if b.trail_t <= 0.0:
				b.trail_t = 0.045
				game.fx.burst("soul", s.position, 0.13, b.trail, 0.3, {rot = randf() * TAU, grow = -0.5, hold = 0.0})
		if b.burst.is_valid():
			if not game.grid.in_circle(s.position, b.r).is_empty():
				b.burst.call(s.position)
				_drop(i)
			continue
		var done := false
		for e: Enemy in game.grid.in_circle(s.position, b.r):
			if b.hits.has(e.uid) and b.t - float(b.hits[e.uid]) < b.hit_gap:
				continue
			b.hits[e.uid] = b.t
			game.strike(e, b.damage, b.weapon, s.position - b.vel * 0.05, b.knock)
			if b.slow > 0.0:
				e.slow = b.slow
				e.slow_mul = 0.6
			if b.freeze > 0.0 and e.rank < Enemy.Rank.MINIBOSS and e.stun <= 0.0:
				e.stun = b.freeze
				game.fx.burst("", e.position - Vector2(0, 26), 0.42, Color(1, 1, 1, 0.9), b.freeze, {key = "spells/ice_spikes", grow = 0.08, hold = 0.7})
			b.pierce -= 1
			if b.pierce <= 0:
				done = true
				break
		if done:
			if b.mode == Mode.HOMING and b.weapon == "crow":
				game.fx.burst("feather_swirl", s.position, 0.16, Color(1, 1, 1, 0.8), 0.25, {spin = 5.0})
			_drop(i)


func _drop(i: int) -> void:
	var s: Sprite2D = _live[i].node
	s.visible = false
	_pool.append(s)
	_live.remove_at(i)


func clear_hostile() -> void:
	for i in range(_live.size() - 1, -1, -1):
		if _live[i].hostile:
			_drop(i)


func clear() -> void:
	for i in range(_live.size() - 1, -1, -1):
		_drop(i)


func count() -> int:
	return _live.size()
