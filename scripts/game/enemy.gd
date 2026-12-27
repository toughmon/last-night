class_name Enemy
extends Sprite2D
## One creature. `position` is where it stands; the art hangs above that point.
## Bosses and mini-bosses are Enemies too, steered by a BossBrain.
## Creatures move in strips of frames: a walk that follows the distance covered,
## a blow and a collapse. Bosses strike in single painted poses.

enum Rank { NORMAL, ELITE, MINIBOSS, BOSS }

## When each frame of a blow ends. The arm is back at DRAWN, the blow lands at STRUCK.
const BLOW := [0.10, 0.28, 0.33, 0.46, 0.57, 0.68]
const DRAWN := 0.27
const STRUCK := 0.33
const BRISK := 1.3               ## walking cycles per second; hurried legs lengthen their steps instead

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
var left := 0.0          ## seconds until a fleeing creature is gone for good

var _flash := 0.0
var _shown_flash := -1.0
var _dying := 0.0
var _size := 1.0
var _face := 1.0
var _looks := 1.0                ## -1 when the pictures face left
var walk_key := ""               ## the strip it walks with
var _key := ""
var _strip: Dictionary = {}      ## frame counts of the strip in use, empty for a painted pose
var _mul := 1.0                  ## strips are drawn smaller than their pictures
var _tall := 100.0               ## height of the figure, in picture pixels
var _cycle := 0.0                ## place in the walk, 0..1
var _swing := -1.0               ## time into the blow, below zero: none
var _hold := 0.0                 ## how much longer the arm stays back
var _flinch := 0.0
var _vanished := false           ## it got away: fades without falling
var _struck := 0.0               ## how much longer a lucky monster looks hurt
var _track := 0.0                ## ground covered since its last footprint
var _tint := Color(1, 1, 1, 0)


func setup(id: String, data: Dictionary, new_rank: Rank, scale_mul: float, key: String) -> void:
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
	_looks = data.get("looks", 1)
	walk_key = key
	_key = ""
	_cycle = randf()
	_swing = -1.0
	_hold = 0.0
	_flinch = 0.0
	_vanished = false
	_struck = 0.0
	_track = 0.0
	_tint = Color(1, 1, 1, 0)
	set_instance_shader_parameter(&"tint", _tint)
	set_instance_shader_parameter(&"dissolve", 0.0)
	centered = false
	show_pose(key)
	modulate = Color.WHITE
	rotation = 0.0
	skew = 0.0
	visible = true


## Swap the picture: a strip of frames or a single painted pose.
func show_pose(key: String) -> void:
	if key == _key:
		return
	_key = key
	texture = Art.tex(key)
	var info_: Dictionary = Art.info(key)
	frame = 0
	if info_.has("walk"):
		_strip = info_
		_mul = 1.0 / float(info_.scale)
		_tall = info_.tall
		hframes = int(info_.cols)
		vframes = int(info_.rows)
	else:
		_strip = {}
		_mul = 1.0
		_tall = texture.get_height()
		hframes = 1
		vframes = 1
	set_instance_shader_parameter(&"cloth", Vector2.ZERO)
	stand()


## Put the feet on the ground; also needed after the size or radius changed.
func stand() -> void:
	var m := _size * _mul
	offset = -Art.anchor(_key) + Vector2(0, radius * 0.55 / m)
	scale = Vector2(_face * _looks * m, m)


func body_center() -> Vector2:
	return position - Vector2(0, _tall * _size * 0.42)


func top_y() -> float:
	return position.y - _tall * _size - 8.0


## Strike a blow; the arm stays back for `hold` seconds first.
func swing(hold := 0.0) -> void:
	if _swing < 0.0 and int(_strip.get("hit", 0)) > 0:
		_swing = 0.0
		_hold = hold


func set_face(dir_x: float) -> void:
	if absf(dir_x) > 0.05:
		_face = signf(dir_x)


func hit_flash(strength := 1.0) -> void:
	_flash = maxf(_flash, strength * 0.72)
	_flinch = maxf(_flinch, strength)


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
	var pushed := Vector2.ZERO
	var walked := 0.0
	if knock.length_squared() > 16.0:
		pushed = knock * dt
		knock *= exp(-dt * (11.0 if heavy else 7.5))
	if stun > 0.0:
		stun -= dt
	elif not frozen:
		if brain != null:
			brain.tick(dt)
			walked = brain.walked
		else:
			step += _think(dt, game) * slow_mul * dt
			if (game.frame + uid) % 2 == 0:
				step += game.grid.crowding(self) * 210.0 * dt
			walked = step.length()
		if not affixes.is_empty():
			Affixes.tick(self, dt, game)
	position += step + pushed
	if not flying and rank < Rank.MINIBOSS and (game.frame + uid) % 3 == 0:
		position = game.arena.push_out(position, radius * 0.7)
	_touch(game)
	_animate(dt, walked)


func _touch(game: Game) -> void:
	if touch_cd > 0.0 or frozen or stun > 0.0 or damage <= 0.0:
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
						swing(0.42 - DRAWN)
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
					return lunge_dir * speed * 3.6
		"float":
			set_face(dir.x)
			if dist < 130.0:
				swing()
			var side := dir.orthogonal() * sin(age * 2.6 + phase) * 0.75
			return (dir + side) * speed
		"shoot":
			set_face(dir.x)
			shot_cd -= dt
			if shot_cd < STRUCK and (dist >= 520.0 or not game.shots.room()):
				# out of reach, or enough in the air already: hold it back
				shot_cd = STRUCK + (0.0 if dist >= 520.0 else randf_range(0.3, 1.2))
			if shot_cd < STRUCK - 0.03:
				swing()
			if shot_cd <= 0.0:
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
		"flee":
			return _flee(dt, game, dir, dist)
	set_face(dir.x)
	if dist < 95.0:
		swing()
	return dir * speed


## A painted pose of a lucky monster; an unknown one falls back on the run.
func act(pose: String) -> void:
	var key := "lucky/%s/%s" % [kind, pose]
	show_pose(key if Art.has(key) else walk_key)


func startle() -> void:
	_struck = 0.35


## Shows itself, then runs in spurts and catches its breath in between, and stops
## once more to make its exit. It keeps to the edge of the view instead of leaving
## it, and looks ahead so as not to run into a corner.
func _flee(dt: float, game: Game, dir: Vector2, dist: float) -> Vector2:
	left -= dt
	if left <= 0.0:
		game.on_lucky_gone(self)
		return Vector2.ZERO
	position = game.arena.clamp_inside(position)
	_struck -= dt
	if age < Db.LUCKY.greet:
		state_time = 0.0
		act("hurt" if _struck > 0.0 else "greet")
		set_face(dir.x)
		return Vector2.ZERO
	if left < Db.LUCKY.leave:
		if lunging != 2:
			lunging = 2
			game.on_lucky_leaving(self)
		act("hurt" if _struck > 0.0 else "leave")
		return Vector2.ZERO
	if state_time > (info.run if lunging == 0 else info.rest):
		lunging = 1 - lunging
		state_time = 0.0
	if _struck > 0.0:
		act("hurt")
	elif lunging == 1:
		act("rest")
	else:
		show_pose(walk_key)
	if lunging == 1:
		set_face(dir.x)
		return Vector2.ZERO
	_track += speed * dt
	if _track > info.trail:
		_track = 0.0
		phase = -phase
		game.fx.burst("", position + lunge_dir.orthogonal() * 8.0 * signf(phase) + Vector2(0, radius * 0.5), 0.5, Color(1, 1, 1, 0.6), 2.4,
			{key = "lucky/%s/print" % kind, floor = true, grow = 0.0, rot = lunge_dir.angle()})
	shot_cd -= dt
	if shot_cd <= 0.0:
		shot_cd = 0.15
		var best := -INF
		var pick := -dir
		for i in 16:
			var way := Vector2.from_angle(TAU * i / 16.0)
			var at := position + way * 150.0
			var gain := clampf((at.distance_to(game.player.position) - dist) / 150.0, -1.0, 1.0)
			var score := way.dot(lunge_dir) * 0.5 + gain * (1.6 if dist < 290.0 else (0.3 if dist < 400.0 else -1.2))
			score -= at.distance_to(game.arena.clamp_inside(at)) * 0.03 + at.distance_to(game.arena.push_out(at, radius)) * 0.02
			if score > best:
				best = score
				pick = way
		lunge_dir = pick
	set_face(lunge_dir.x)
	return lunge_dir * speed


func _animate(dt: float, moved: float) -> void:
	var sx := 1.0
	var sy := 1.0
	_flinch = maxf(0.0, _flinch - dt * 6.0)
	rotation = 0.0
	if not (frozen or stun > 0.0):
		_step_frames(dt * slow_mul, moved)
	if brain != null:
		sy = (1.0 + sin((age + phase) * 2.4) * 0.012) * (2.0 - brain.squash)
		sx = brain.squash
		rotation = brain.lean
		if _strip.is_empty():
			set_instance_shader_parameter(&"cloth", Vector2(age * 4.2, 3.4))
	elif ai == "flee" and _strip.is_empty():
		# a painted pose: it bounces with glee, and trembles when hurt or in haste
		var beat := sin(age * (30.0 if _struck > 0.0 or lunging == 2 else 11.0))
		sy = 1.0 + beat * 0.03
		sx = 1.0 - beat * 0.022
		rotation = beat * 0.02
	elif _flinch > 0.0:
		# struck: thrown back over the heels
		rotation = clampf(knock.x * 0.0011, -0.24, 0.24) * _flinch
		sy = 1.0 - 0.07 * _flinch
		sx = 1.0 + 0.05 * _flinch
	var m := _size * _mul
	scale = Vector2(_face * _looks * m * sx, m * sy)
	if _flash != _shown_flash:
		_shown_flash = _flash
		set_instance_shader_parameter(&"flash", _flash * 0.85)


## The walk keeps pace with the ground covered, so feet hardly slide.
func _step_frames(dt: float, moved: float) -> void:
	if _strip.is_empty():
		return
	var walk := int(_strip.walk)
	if dt > 0.0:
		var pace := moved / dt / (float(_strip.stride) * _size)
		if pace > BRISK:
			pace = minf(BRISK + (pace - BRISK) * 0.55, 3.2)
		_cycle = fposmod(_cycle + maxf(pace, float(_strip.beat)) * dt, 1.0)
	if _swing >= 0.0:
		if _hold > 0.0 and _swing + dt >= DRAWN:
			_swing = DRAWN
			_hold -= dt
		else:
			_swing += dt
		for i in BLOW.size():
			if _swing < BLOW[i]:
				frame = walk + i
				return
		_swing = -1.0
	frame = mini(int(_cycle * walk), walk - 1)


func start_dying(linger := 0.45) -> void:
	alive = false
	_dying = linger
	rotation = 0.0
	if rank != Rank.BOSS:
		show_pose(walk_key)
		stand()
	set_instance_shader_parameter(&"flash", 0.0)
	set_meta(&"linger", linger)


## A lucky monster is caught: it lies there, and then there is only gold.
func give_up() -> void:
	start_dying(1.6)
	act("down")


## It got away.
func vanish() -> void:
	start_dying(0.4)
	act("leave")
	_vanished = true


## Returns false once the corpse is gone.
func tick_dying(dt: float) -> bool:
	_dying -= dt
	var k := 1.0 - _dying / float(get_meta(&"linger"))
	var falls := int(_strip.get("fall", 0))
	if falls > 0 and not _vanished:
		# collapse first, then turn to ash
		frame = int(_strip.walk) + int(_strip.hit) + mini(int(k * 1.7 * falls), falls - 1)
		k = maxf(0.0, k - 0.35) / 0.65
	elif ai == "flee" and not _vanished:
		k = maxf(0.0, k - 0.6) / 0.4
	set_instance_shader_parameter(&"dissolve", clampf(k, 0.0, 1.0))
	position += knock * dt
	knock *= exp(-dt * 8.0)
	return _dying > 0.0
