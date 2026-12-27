class_name HeroRig
extends Node2D
## The knight as a jointed figure. The sheets hold almost no walk frames, so
## tools/rig_hero.py cuts the standing pictures into an upper body and leg
## parts, and this node walks them: a planted foot moves back exactly as fast
## as the hero moves forward, and the hip follows from what the legs can reach.
##
## Everything here is in picture pixels; origin = the ground between the feet.

enum View { FRONT, SIDE, BACK }
enum Act { NONE, WINDUP, STRIKE }

const SIZE := 0.42                ## picture pixels to world pixels
const FULL_PACE := 512.0          ## the walking speed in picture pixels
const STRIDE := 47.0              ## how far a foot lands ahead of the hip
const PLANTED := 0.57             ## share of a step cycle the foot is down
const LIFT := 25.0
const LANE := [-5.0, 4.0]         ## the far leg stands a little higher on the screen
const TOE := 24.0                 ## ankle to the ball of the foot
const WINDUP := 0.13
const LASH := 0.09                ## the mace flies forward
const STRIKE := 0.27              ## ... and is drawn back by now
const FLARE := 0.20               ## the lantern brightens before a spell flies
const LAMP := Vector2(33, -26)    ## the lantern, from the hip; behind it on the skins that hold a mace of their own
const PAINTED := 0.18             ## how long a painted strike is held; legs cannot move in it

var facing := 1.0
var feet: Array = [Vector3.ZERO, Vector3.ZERO]   ## x, y on the floor and height, in world pixels
var landed: Array = []            ## floor points where a foot came down this tick

var _skin := ""
var _clock := 0.0
var _phase := 0.1
var _amp := 0.0                   ## 0 standing, 1 walking
var _reach := STRIDE
var _spread := 0.0                ## fighting stance
var _view := View.FRONT
var _act := Act.NONE
var _act_t := 0.0
var _hurt := 0.0
var _lean := 0.0
var _push := 0.0
var _crouch := 0.0
var _pelvis := 112.0
var _thrust := 0.0
var _bones: Dictionary = {}
var _legs: Array = []             ## far leg, near leg: [thigh, shin, foot]
var _keys: Dictionary = {}
var _sprites: Array = []
var _plain := ShaderMaterial.new()
var _cloth := ShaderMaterial.new()    ## for the upper body

var _shade: Sprite2D
var _torso: Sprite2D
var _mace: Sprite2D               ## held by the upper body of most skins
var _mace_turn := 0.0             ## how far it is raised in front of the body
var _glow: Sprite2D               ## the light of the lantern
var _lamp_t := 9.0
var _whole: Sprite2D


func setup(skin: String) -> void:
	_skin = skin
	if _sprites.is_empty():
		for m: ShaderMaterial in [_plain, _cloth]:
			m.shader = preload("res://shaders/hero.gdshader")
		_shade = _add(_plain)
		for i in 2:
			_legs.append([_add(_plain), _add(_plain), _add(_plain)])
			for k in 3:
				# the far leg is in the shadow of the cloak
				_legs[i][k].self_modulate = Color(0.62, 0.62, 0.68) if i == 0 else Color.WHITE
			# foot under shin under knee plate
			move_child(_legs[i][2], _legs[i][0].get_index())
			move_child(_legs[i][1], _legs[i][0].get_index())
		_torso = _add(_cloth)
		_mace = Sprite2D.new()
		_mace.centered = false
		_mace.material = _plain
		_torso.add_child(_mace)
		_whole = _add(_plain)
		_glow = Sprite2D.new()
		_glow.texture = Art.tex("effects/holy_light")
		_glow.material = CanvasItemMaterial.new()
		_glow.material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		_glow.visible = false
		_torso.add_child(_glow)
	_keys.clear()
	for bone: String in ["thigh", "shin", "foot"]:
		_bones[bone] = Art.info(_key(bone))
	_act = Act.NONE
	_hurt = 0.0
	rotation = 0.0
	modulate = Color.WHITE
	tick(0.0, Vector2.ZERO)


func _add(mat: Material) -> Sprite2D:
	var s := Sprite2D.new()
	s.centered = false
	s.material = mat
	add_child(s)
	_sprites.append(s)
	return s


func _key(part: String) -> String:
	return "hero/rig/%s/%s" % [_skin, part]


func _put(s: Sprite2D, key: String) -> void:
	if _keys.get(s) == key:
		return
	_keys[s] = key
	s.texture = Art.tex(key)
	s.offset = -Art.anchor(key)


func paint(flash: float, tint: Color) -> void:
	for m: ShaderMaterial in [_plain, _cloth]:
		m.set_shader_parameter(&"flash", flash)
		m.set_shader_parameter(&"tint", tint)


func set_lift(amount: float) -> void:
	for m: ShaderMaterial in [_plain, _cloth]:
		m.set_shader_parameter(&"lift", amount)


# --------------------------------------------------------------------- orders
## The mace is about to fall: draw it back.
func wind_up() -> void:
	if _act == Act.NONE:
		_act = Act.WINDUP
		_act_t = 0.0


func strike() -> void:
	_act = Act.STRIKE
	_act_t = 0.0


## A spell is about to fly: the lantern lights up in its colour.
func flare(light: Color) -> void:
	_glow.modulate = light
	_lamp_t = 0.0


## Throwing and shooting: a short push of the body, unless the mace is busy.
func thrust(strength := 1.0) -> void:
	_thrust = maxf(_thrust, strength)


func flinch(time: float) -> void:
	_hurt = time


func busy() -> bool:
	return _act != Act.NONE


## One picture instead of the jointed figure (the fall, the victory).
func freeze(key: String) -> void:
	_show_whole(key)
	rotation = 0.0
	scale = Vector2(facing, 1.0) * SIZE


func topple() -> void:
	_act = Act.NONE
	tick(0.0, Vector2.ZERO)
	rotation = -1.35 * facing


# ------------------------------------------------------------------ every tick
func tick(dt: float, velocity: Vector2) -> void:
	_clock += dt
	_hurt = maxf(0.0, _hurt - dt)
	_thrust = maxf(0.0, _thrust - dt * 5.0)
	_act_t += dt
	_lamp_t += dt
	if _act == Act.WINDUP and _act_t > WINDUP + 0.12 or _act == Act.STRIKE and _act_t > STRIKE:
		_act = Act.NONE
	scale = Vector2(facing, 1.0) * SIZE

	var pace := velocity.length() / SIZE
	var walking := pace > 55.0
	_amp = move_toward(_amp, 1.0 if walking else 0.0, dt * 8.0)
	_reach = STRIDE * clampf(pace / FULL_PACE, 0.55, 1.15)
	var before := _phase
	# striking at something behind while running: the legs step backwards
	var way := -1.0 if velocity.x * facing < -60.0 else 1.0
	_phase = fposmod(_phase + way * dt * pace * PLANTED / (2.0 * _reach), 1.0)

	# which way we look, and what the upper body is doing
	if walking:
		if absf(velocity.x) > absf(velocity.y) * 0.6:
			_view = View.SIDE
		elif velocity.y < 0.0:
			_view = View.BACK if Art.has(_key("torso_back")) else View.SIDE
		else:
			_view = View.FRONT
	elif _amp <= 0.0:
		_view = View.FRONT
	var legs := _view
	var upper: String = ["front", "side", "back"][_view]
	var lean := 0.0
	var push := 0.0
	var crouch := 0.0
	var spread := 0.0
	var mace := 0.18 * sin(_phase * TAU - 0.9) * _amp      # swings with the walk
	var whole := ""
	if _hurt > 0.0:
		lean = -0.22
		push = -9.0
		if Art.has(_key("whole_hit")):
			whole = "whole_hit"
	elif _act == Act.WINDUP:
		legs = View.SIDE
		upper = "windup"
		lean = -0.10 if Art.has(_key("torso_windup")) else -0.24
		push = -9.0
		crouch = 7.0
		spread = 46.0
		mace = 2.35
	elif _act == Act.STRIKE:
		legs = View.SIDE
		upper = "attack"
		var follow := clampf((_act_t - LASH) / (STRIKE - LASH), 0.0, 1.0)
		if _act_t > LASH:
			if Art.has(_key("torso_swing")):
				upper = "swing"
			elif Art.has(_key("whole_swing")) and not walking:
				whole = "whole_swing"
		if Art.has(_key("whole_attack")):
			if _act_t < PAINTED:
				whole = "whole_attack"
			mace = 0.8               # still low and ahead when the painted strike is over
		lean = lerpf(0.10, 0.02, follow)
		push = lerpf(20.0, 6.0, follow)
		crouch = lerpf(9.0, 2.0, follow)
		spread = lerpf(66.0, 50.0, follow)
	if not Art.has(_key("torso_" + upper)):
		upper = "front"
	var ease_in := 1.0 - exp(-dt * (38.0 if _act != Act.NONE or _hurt > 0.0 else 15.0))
	var forward := clampf(velocity.x * facing / 215.0, -1.0, 1.2)
	_lean = lerpf(_lean, lean + 0.075 * forward * _amp, ease_in)
	_push = lerpf(_push, push, ease_in)
	_mace_turn = lerpf(_mace_turn, mace, 1.0 if whole != "" else 1.0 - exp(-dt * (22.0 if _act != Act.NONE else 11.0)))
	_crouch = lerpf(_crouch, crouch, ease_in)
	_spread = lerpf(_spread, spread, ease_in)

	landed.clear()
	if whole != "":
		_show_whole(_key(whole))
		_whole.position = Vector2(_push, 0.0)
		_whole.rotation = _lean * 0.6
		feet = [Vector3(-22, -1, 0), Vector3(26, 0, 0)]
		return
	_whole.visible = false
	_torso.visible = true
	_shade.visible = true
	_put(_torso, _key("torso_" + upper))
	_put(_shade, _key("shade_" + upper))
	if legs == View.SIDE:
		_walk_side()
	else:
		_walk_facing(legs, float(Art.info(_key("torso_" + upper)).get("gap", 17.0)))
	if _amp > 0.6:
		for i in 2:
			if _leg_phase(i, before) > 0.7 and _leg_phase(i, _phase) < 0.3:
				landed.append(Vector2(feet[i].x, feet[i].y))

	var beat := _phase * TAU
	var breath := sin(_clock * 2.2)
	var rock := sin(beat) * _amp
	var hand := sin(_thrust * PI) if _thrust < 1.0 else 0.0
	_torso.position = Vector2(_push + hand * 13.0 + (rock * 3.0 if legs != View.SIDE else 0.0), -_pelvis)
	_torso.rotation = _lean + hand * 0.15 + rock * (0.02 if legs == View.SIDE else 0.035)
	# the cloak arrives late
	_torso.skew = sin(beat - 1.1) * 0.05 * _amp - _lean * 0.35
	_torso.scale = Vector2(1.0, 1.0 + breath * 0.010 * (1.0 - _amp) + sin(beat * 2.0 + 0.6) * 0.012 * _amp)
	_cloth.set_shader_parameter(&"cloth", Vector2(fposmod(_clock * lerpf(2.4, 9.0, _amp), TAU * 5.0), lerpf(1.6, 4.0, maxf(_amp, 1.0 if _act != Act.NONE else 0.0))))
	_mace.visible = upper == "front" and Art.has(_key("mace"))
	if _mace.visible:
		_put(_mace, _key("mace"))
		var at: Array = Art.info(_key("mace")).at
		_mace.position = Vector2(at[0], at[1])
		_mace.rotation = -_mace_turn
	# the lantern swings out of its place while the mace is at work
	_glow.visible = _act == Act.NONE and _lamp_t < FLARE * 1.6
	if _glow.visible:
		var k := smoothstep(0.0, FLARE, _lamp_t) * (1.0 - smoothstep(FLARE, FLARE * 1.6, _lamp_t))
		_glow.position = LAMP * (Vector2(-1, 1) if Art.has(_key("mace")) else Vector2.ONE)
		_glow.scale = Vector2.ONE * (0.12 + 0.30 * k)
		_glow.modulate.a = 0.75 * k
	_shade.position = _torso.position
	_shade.rotation = _torso.rotation
	_shade.skew = _torso.skew


func _leg_phase(i: int, phase: float) -> float:
	return fposmod(phase + 0.5 * i, 1.0)


## Where a foot is at `p` of its cycle: x from 1 (ahead) to -1 (behind),
## y how high it is lifted (0..1), z its pitch, toe up negative.
func _path(p: float) -> Vector3:
	if p < PLANTED:
		var u := p / PLANTED
		return Vector3(1.0 - 2.0 * u, 0.0, -0.34 * (1.0 - smoothstep(0.0, 0.2, u)) + 0.66 * smoothstep(0.62, 1.0, u))
	var u := (p - PLANTED) / (1.0 - PLANTED)
	return Vector3(lerpf(-1.0, 1.0, smoothstep(0.0, 1.0, u)), sin(PI * u), lerpf(0.66, -0.34, smoothstep(0.1, 0.9, u)))


func _walk_side() -> void:
	var a: float = _bones.thigh.len
	var b: float = _bones.shin.len
	var sole: float = _bones.foot.len
	var full := (a + b) * 0.992
	var fight := clampf(_spread / 40.0, 0.0, 1.0)
	var hips := [lerpf(7.0, 17.0, fight), lerpf(-5.0, -17.0, fight)]
	var ankles := []
	var pitches := []
	var tall := full + sole
	for i in 2:
		var at := _path(_leg_phase(i, _phase))
		var pitch := at.z * _amp
		var stand: float = lerpf([13.0, -15.0][i], [_spread, -_spread][i], fight)
		var x := lerpf(stand, at.x * _reach, _amp) - 6.0
		var rise := at.y * LIFT * _amp + maxf(0.0, sin(pitch)) * TOE
		ankles.append(Vector2(x, -sole - rise))
		pitches.append(pitch)
		if at.y <= 0.0 or _amp < 0.5:
			var dx: float = x - hips[i] - _push * 0.5
			tall = minf(tall, sqrt(maxf(900.0, full * full - dx * dx)) + sole + rise)
		feet[i] = Vector3((x + 8.0) * facing, LANE[i], rise) * SIZE
	_pelvis = tall - _crouch
	for i in 2:
		var hip := Vector2(hips[i] + _push * 0.5, -_pelvis)
		var d: Vector2 = ankles[i] - hip
		var lane := Vector2(0, LANE[i])
		var l := clampf(d.length(), absf(a - b) + 2.0, a + b - 0.05)
		var way := d.angle()
		var bend := acos(clampf((a * a + l * l - b * b) / (2.0 * a * l), -1.0, 1.0))
		var knee := hip + Vector2.from_angle(way - bend) * a
		var end := hip + Vector2.from_angle(way) * l
		var part: Array = _legs[i]
		var names := ["thigh", "shin", "foot"]
		var spots := [hip, knee, end]
		var turns := [way - bend, (end - knee).angle(), pitches[i]]
		for k in 3:
			var s: Sprite2D = part[k]
			s.visible = true
			_put(s, _key(names[k]))
			s.position = spots[k] + lane
			s.rotation = turns[k] - float(_bones[names[k]].rest)
			s.scale = Vector2.ONE


## Towards or away from the viewer: the legs shorten as they lift, and the
## forward foot lands lower on the screen (higher when walking away).
func _walk_facing(view: View, gap: float) -> void:
	var leg := "front_leg" if view == View.FRONT else "back_leg"
	var length := float(Art.info(_key(leg)).len)
	var depth := 13.0 if view == View.FRONT else -11.0
	_pelvis = length - 4.0 - (3.0 + 3.0 * cos(_phase * TAU * 2.0)) * _amp - _crouch
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var at := _path(_leg_phase(i, _phase))
		var y := at.x * depth * _amp
		var rise := at.y * 26.0 * _amp
		var hip := Vector2(side * gap, -_pelvis)
		var s: Sprite2D = _legs[i][0]
		_put(s, _key(leg))
		s.position = hip
		s.scale = Vector2(side * (1.0 + 0.05 * at.x * signf(depth) * _amp), (y - rise + _pelvis) / length)
		s.rotation = -side * 0.05 * at.y * _amp
		s.visible = true
		_legs[i][1].visible = false
		_legs[i][2].visible = false
		feet[i] = Vector3(side * gap * facing, y, rise) * SIZE


func _show_whole(key: String) -> void:
	for s: Sprite2D in _sprites:
		s.visible = s == _whole
	_whole.position = Vector2.ZERO
	_whole.rotation = 0.0
	_put(_whole, key)
