class_name Enemy
extends Sprite2D
## One creature. `position` is where it stands; the art hangs above that point.
## Bosses and mini-bosses are Enemies too, steered by a BossBrain.

enum Rank { NORMAL, ELITE, MINIBOSS, BOSS }

static var _uids := 0

var uid := 0
var alive := false
var kind := ""
var rank := Rank.NORMAL
var info: Dictionary = {}
var brain: BossBrain = null

var hp := 1.0
var max_hp := 1.0
var speed := 0.0
var damage := 0.0
var radius := 24.0
var armor := 0.0
var xp := 1
var heavy := false
var flying := false
var affixes: Array = []

var knock := Vector2.ZERO
var stun := 0.0
var slow := 0.0          ## seconds left
var slow_mul := 1.0
var frozen := false

var ai := "chase"
var age := 0.0
var phase := 0.0         ## random offset so a crowd does not move in step
var state_time := 0.0    ## time in the current ai state
var lunging := 0         ## 0 walk, 1 wind-up, 2 leap
var lunge_dir := Vector2.ZERO
var shot_cd := 0.0
var affix_cd := 0.0
var touch_cd := 0.0

var _flash := 0.0
var _shown_flash := -1.0
var _dying := 0.0
var _size := 1.0
var _face := 1.0
var _move_key := ""
var _attack_key := ""
var _key := ""
var _tint := Color(1, 1, 1, 0)


func setup(id: String, data: Dictionary, new_rank: Rank, scale_mul: float, move_key: String, attack_key := "") -> void:
	_uids += 1
	uid = _uids
	alive = true
	kind = id
	info = data
	rank = new_rank
	brain = null
	affixes = []
	speed = data.speed
	damage = data.dmg
	radius = data.r
	armor = data.get("armor", 0.0)
	xp = data.get("xp", 0)
	heavy = data.get("heavy", false) or rank != Rank.NORMAL
	flying = data.get("fly", false)
	ai = data.get("ai", "chase")
	knock = Vector2.ZERO
	stun = 0.0
	slow = 0.0
	slow_mul = 1.0
	frozen = false
	age = 0.0
	phase = randf() * TAU
	state_time = randf() * 2.0
	lunging = 0
	shot_cd = randf_range(1.5, 3.5)
	affix_cd = randf_range(2.0, 4.0)
	touch_cd = 0.0
	_flash = 0.0
	_shown_flash = -1.0
	_dying = 0.0
	_size = float(data.s) * scale_mul
	_move_key = move_key
	_attack_key = attack_key
	_key = ""
	_tint = Color(1, 1, 1, 0)
	set_instance_shader_parameter(&"tint", _tint)
	set_instance_shader_parameter(&"dissolve", 0.0)
	centered = false
	show_pose(move_key)
	modulate = Color.WHITE
	rotation = 0.0
	skew = 0.0
	visible = true


## Swap the picture. `mul` corrects sheets drawn at another scale.
func show_pose(key: String, mul := 1.0, force := false) -> void:
	if key == _key and not force:
		return
	_key = key
	texture = Art.tex(key)
	var a := Art.anchor(key)
	offset = -a + Vector2(0, radius * 0.55 / (_size * mul))
	set_meta(&"mul", mul)


func body_center() -> Vector2:
	return position - Vector2(0, texture.get_height() * _size * 0.42)


func top_y() -> float:
	return position.y - texture.get_height() * _size - 8.0


func set_face(dir_x: float) -> void:
	if absf(dir_x) > 0.05:
		_face = signf(dir_x)


func hit_flash(strength := 1.0) -> void:
	_flash = maxf(_flash, strength * 0.72)


func set_tint(c: Color) -> void:
	if c != _tint:
		_tint = c
		set_instance_shader_parameter(&"tint", c)


func tick(dt: float, game: Game) -> void:
	age += dt
	touch_cd -= dt
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - dt * 7.0)
	if slow > 0.0:
		slow -= dt
		if slow <= 0.0:
			slow_mul = 1.0
	frozen = game.freeze_time > 0.0 and rank != Rank.BOSS
	if frozen:
		set_tint(Color(0.55, 0.68, 0.85, 0.55))
	elif slow > 0.0:
		set_tint(Color(0.62, 0.78, 0.95, 0.28))
	else:
		set_tint(Color(1, 1, 1, 0))

	var step := Vector2.ZERO
	if knock.length_squared() > 16.0:
		step += knock * dt
		knock *= exp(-dt * (11.0 if heavy else 7.5))
	if stun > 0.0:
		stun -= dt
	elif not frozen:
		if brain != null:
			brain.tick(dt)
		else:
			step += _think(dt, game) * slow_mul * dt
			if (game.frame + uid) % 2 == 0:
				step += game.grid.crowding(self) * 210.0 * dt
		if not affixes.is_empty():
			Affixes.tick(self, dt, game)
	position += step
	if not flying and rank < Rank.MINIBOSS and (game.frame + uid) % 3 == 0:
		position = game.arena.push_out(position, radius * 0.7)
	_touch(game)
	_animate(dt)


func _touch(game: Game) -> void:
	if touch_cd > 0.0 or frozen or stun > 0.0:
		return
	var reach := radius + game.player.radius
	if position.distance_squared_to(game.player.position) < reach * reach:
		touch_cd = 0.35
		if game.player.hurt(damage, self) and affixes.has("vampiric"):
			hp = minf(max_hp, hp + max_hp * 0.08)


## Velocity wanted by the simple creature behaviours.
func _think(dt: float, game: Game) -> Vector2:
	var to: Vector2 = game.player.position - position
	var dist := to.length()
	var dir := to / maxf(dist, 0.001)
	state_time += dt
	match ai:
		"lunge":
			match lunging:
				0:
					set_face(dir.x)
					if dist < 210.0 and state_time > 2.2:
						lunging = 1
						state_time = 0.0
						lunge_dir = dir
						_pose(true)
					return dir * speed
				1:
					if state_time > 0.42:
						lunging = 2
						state_time = 0.0
					return -lunge_dir * speed * 0.25
				_:
					if state_time > 0.38:
						lunging = 0
						state_time = randf() * 0.8
						_pose(false)
					return lunge_dir * speed * 3.6
		"float":
			set_face(dir.x)
			_pose(dist < 130.0)
			var side := dir.orthogonal() * sin(age * 2.6 + phase) * 0.75
			return (dir + side) * speed
		"shoot":
			set_face(dir.x)
			shot_cd -= dt
			_pose(shot_cd < 0.45 and dist < 520.0)
			if shot_cd <= 0.0 and dist < 520.0:
				shot_cd = randf_range(3.2, 4.6)
				game.shots.enemy_shot(info.shot, position - Vector2(0, radius), game.player.position, damage)
			if dist < 210.0:
				return dir.orthogonal() * speed * 0.6
			return dir * speed
		"flock":
			# swoop across the screen, then come around again
			if state_time > 2.4 or lunge_dir == Vector2.ZERO:
				state_time = 0.0
				lunge_dir = dir.rotated(randf_range(-0.35, 0.35))
			lunge_dir = lunge_dir.lerp(dir, dt * 0.9).normalized()
			set_face(lunge_dir.x)
			return lunge_dir * speed
		"stalk":
			# moves only while the player looks the other way
			var seen: bool = signf(game.player.facing) == signf(position.x - game.player.position.x)
			set_face(dir.x)
			if seen and dist < 460.0:
				return dir * speed * 0.12
			return dir * speed
	set_face(dir.x)
	_pose(dist < 95.0)
	return dir * speed


func _pose(attacking: bool) -> void:
	if _attack_key != "":
		show_pose(_attack_key if attacking else _move_key)


func _animate(dt: float) -> void:
	var t := age + phase
	var sx := 1.0
	var sy := 1.0
	if frozen or stun > 0.0:
		pass
	elif brain != null:
		sy = 1.0 + sin(t * 2.4) * 0.012
		rotation = brain.lean
		sx = brain.squash
		sy *= 2.0 - brain.squash
	elif lunging == 1:
		sx = 1.08
		sy = 0.9
		rotation = -0.14 * _face
	elif lunging == 2:
		sx = 1.1
		sy = 0.95
		rotation = 0.16 * _face
	elif flying:
		sy = 1.0 + sin(t * 9.0) * 0.045
		rotation = sin(t * 2.3) * 0.06
	else:
		var stride := speed * slow_mul * 0.085
		var s := sin(t * stride)
		rotation = s * 0.055
		sy = 1.0 + absf(cos(t * stride)) * 0.045 - 0.02
	var m: float = _size * float(get_meta(&"mul", 1.0))
	scale = Vector2(_face * m * sx, m * sy)
	if _flash != _shown_flash:
		_shown_flash = _flash
		set_instance_shader_parameter(&"flash", _flash * 0.85)


func start_dying(linger := 0.32) -> void:
	alive = false
	_dying = linger
	set_instance_shader_parameter(&"flash", 0.0)
	set_meta(&"linger", linger)


## Returns false once the corpse is gone.
func tick_dying(dt: float) -> bool:
	_dying -= dt
	var k := 1.0 - _dying / float(get_meta(&"linger"))
	set_instance_shader_parameter(&"dissolve", clampf(k, 0.0, 1.0))
	position += knock * dt
	knock *= exp(-dt * 8.0)
	return _dying > 0.0
