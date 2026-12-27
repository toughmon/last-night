class_name Lash
extends Node2D
## One crack of the thorn whip. The grip turns first and every stretch of the
## vine follows a little later, so the bend runs out to the tip and snaps there.
## What the vine touches on its way is struck, once: what is seen is what hits.

const JOINTS := 26
const STEP := 0.012                  ## fine enough that nothing slips through
const HAND := Vector2(0, -30)        ## the vine flies at this height above the floor
const WIDTH := 36.0
const TOUCH := 20.0                  ## half the breadth of vine and thorns

var game: Game
var weapon := "whip"
var damage := 0.0
var reach := 200.0
var aim := 0.0
var side := 1.0                      ## which way it is swung
var whirl := false                   ## all the way round, instead of forward
var rose := 0                        ## petals shed
var _t := 0.0
var _seen: Dictionary = {}
var _vine := Line2D.new()
var _shade := Line2D.new()
var _trail := Line2D.new()
var _snapped := false


func _init(owner: Game, dir: Vector2, length: float, harm: float, turn: float) -> void:
	game = owner
	aim = dir.angle()
	reach = length
	damage = harm
	side = turn


func _ready() -> void:
	for line: Line2D in [_shade, _trail, _vine]:
		line.joint_mode = Line2D.LINE_JOINT_BEVEL
		add_child(line)
	_vine.texture = Art.tex("weapons/whip_lash")
	_vine.texture_mode = Line2D.LINE_TEXTURE_STRETCH
	_vine.width = WIDTH
	_vine.default_color = Color(1.25, 1.18, 1.15)
	_shade.width = 9.0
	_shade.default_color = Color(0.03, 0.02, 0.04, 0.3)
	var thin := Curve.new()
	thin.add_point(Vector2(0, 0))
	thin.add_point(Vector2(1, 1))
	_trail.width = 5.0
	_trail.width_curve = thin
	var pale := Gradient.new()
	pale.set_color(0, Color(0.95, 0.75, 0.7, 0.0))
	pale.set_color(1, Color(1.0, 0.9, 0.86, 0.34))
	_trail.gradient = pale
	_shape(0.0)


func life() -> float:
	return 0.52 if whirl else 0.4


## When the tip arrives.
func snap() -> float:
	return 0.42 if whirl else 0.19


## The run of the vine at a moment, as seen from the hero's feet.
func path(t: float, joints := JOINTS) -> PackedVector2Array:
	var pts := PackedVector2Array([Vector2.ZERO])
	var out := lerpf(0.5, 1.0, smoothstep(0.0, 0.14, t))
	if t > snap() + 0.06:
		out *= 1.0 - 0.35 * smoothstep(snap() + 0.06, life(), t)
	var at := Vector2.ZERO
	for i in range(1, joints):
		var u := float(i) / (joints - 1)
		var a: float
		if whirl:
			var turned := smoothstep(-0.05, snap() + 0.05, t) * (TAU + 1.5)
			a = aim + side * (turned - 1.3 * u - 0.75)
		else:
			var k := smoothstep(0.0, 0.11, t - 0.08 * u)
			a = aim - side * 2.2 * (1.0 - k)
			# slack runs through the vine once it has cracked
			a += side * sin(u * 8.0 - t * 26.0) * 0.5 * u * smoothstep(snap() - 0.03, snap() + 0.1, t)
		at += Vector2.from_angle(a) * reach * out / (joints - 1)
		pts.append(at)
	return pts


## False once it is over.
func tick(dt: float) -> bool:
	position = game.player.position
	var before := _t
	_t += dt
	if before <= snap():
		var t := before
		while t < minf(_t, snap() + 0.02):
			t += STEP
			_touch(path(t, 10))
	if not _snapped and _t >= snap():
		_snapped = true
		_crack()
	_shape(_t)
	return _t < life()


func _shape(t: float) -> void:
	var pts := path(t)
	_shade.points = pts
	for i in pts.size():
		pts[i] += HAND
	_vine.points = pts
	# the way the tip has come in the last moment
	var way := PackedVector2Array()
	for k in 15:
		var past := t - 0.09 * (1.0 - k / 14.0)
		if past > 0.0 and past <= snap() + 0.02:
			way.append(path(past, 14)[-1] + HAND)
	_trail.points = way
	modulate.a = 1.0 - smoothstep(snap() + 0.06, life(), t)


func _touch(pts: PackedVector2Array) -> void:
	for e: Enemy in game.grid.in_circle(position, reach + TOUCH):
		if _seen.has(e.uid):
			continue
		var p := e.position - position
		for i in pts.size() - 1:
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p, pts[i], pts[i + 1])) < TOUCH + e.radius:
				_seen[e.uid] = true
				game.strike(e, damage, weapon, position, 130.0)
				break


func _crack() -> void:
	var tip := position + path(_t)[-1] + HAND
	if not whirl:
		game.fx.burst("shock_ring", tip, 0.13, Color(1.0, 0.88, 0.82, 0.7), 0.16, {grow = 1.2})
	for i in rose:
		var out := Vector2.from_angle(randf() * TAU) if whirl else Vector2.from_angle(aim + randf_range(-0.9, 0.9))
		var from := position + HAND + out * reach * randf_range(0.6, 1.0) if whirl else tip
		game.fx.burst("petal_%d" % (randi() % 4), from, randf_range(0.6, 1.0), Color(1.3, 1.15, 1.15), randf_range(0.5, 0.8),
			{vel = out * randf_range(40, 130) + Vector2(0, 45), spin = randf_range(-7, 7), rot = randf() * TAU, grow = -0.2, hold = 0.5})
