class_name Player
extends Node2D
## The exorcist knight. Only movement is controlled; the Arsenal does the rest.

const SIZE := 0.42

var game: Game
var skin := "default"
var max_hp := 100.0
var hp := 100.0
var radius: float = Db.PLAYER.radius
var facing := 1.0
var heading := Vector2.RIGHT      ## last direction walked, aims spear and whip
var velocity := Vector2.ZERO
var invuln := 0.0
var dead := false

var _chill := 0.0
var _step := 0.0
var _attack := 0.0
var _hit := 0.0
var _swing_alt := false
var _key := ""
var _flash := 0.0

@onready var body: Sprite2D = $Body
@onready var crow: Sprite2D = $Crow

var _crow_pos := Vector2.ZERO


func setup(owner: Game, skin_id: String) -> void:
	game = owner
	skin = skin_id
	body.material = game.actor_material
	body.centered = false
	crow.material = game.actor_material
	crow.centered = false
	var key := "weapons/crow_evolved"
	if skin == "eclipse":
		key = "hero/eclipse/crow"
	elif skin != "default":
		key = "crow/" + skin
	crow.texture = Art.tex(key)
	crow.offset = -Art.anchor(key)
	crow.set_meta(&"size", 0.17 if skin == "default" else (0.22 if skin == "eclipse" else 0.33))
	_crow_pos = Vector2(-60, -8)
	refresh_stats()
	hp = max_hp
	_show("idle")


func refresh_stats() -> void:
	var old := max_hp
	max_hp = Db.PLAYER.hp * (1.0 + game.build.stat("vigor"))
	if max_hp > old:
		hp += max_hp - old


func pickup_radius() -> float:
	return Db.PLAYER.pickup * (1.0 + game.build.stat("pickup"))


func tick(dt: float, input: Vector2) -> void:
	invuln = maxf(0.0, invuln - dt)
	_attack = maxf(0.0, _attack - dt)
	_hit = maxf(0.0, _hit - dt)
	_chill = maxf(0.0, _chill - dt)
	_flash = maxf(0.0, _flash - dt * 6.0)
	body.set_instance_shader_parameter(&"flash", _flash)
	body.set_instance_shader_parameter(&"tint", Color(0.6, 0.8, 1.0, 0.4) if _chill > 0.0 else Color(1, 1, 1, 0))
	if dead:
		return
	var speed: float = Db.PLAYER.speed * (1.0 + game.build.stat("speed")) * (0.6 if _chill > 0.0 else 1.0)
	velocity = velocity.lerp(input.limit_length(1.0) * speed, minf(1.0, dt * 16.0))
	if input.length() > 0.15:
		heading = input.normalized()
		if absf(input.x) > 0.12 and _attack <= 0.0:
			facing = signf(input.x)
	position = game.arena.clamp_inside(game.arena.push_out(position + velocity * dt, radius))
	_animate(dt)


func _animate(dt: float) -> void:
	var moving := velocity.length() > 24.0
	_step += dt * (velocity.length() / 215.0) * 9.5
	body.modulate.a = 0.55 if invuln > 0.0 and fmod(invuln, 0.14) < 0.07 and _hit <= 0.0 else 1.0
	if _hit > 0.0:
		_show("hit")
	elif _attack > 0.0:
		_show("swing" if _swing_alt else "attack")
	elif moving:
		if velocity.y < -absf(velocity.x) * 1.15:
			_show("back")
		elif absf(velocity.x) > absf(velocity.y) * 0.6:
			_show("side")
		else:
			_show("walk%d" % (int(_step / PI * 2.0) % 4 + 1))
	else:
		_show("idle")
	var bob := absf(sin(_step)) if moving else 0.0
	var breathe := sin(game.clock * 2.2) * 0.012
	var lean := 0.0
	if moving:
		lean = sin(_step) * 0.035 + (0.05 * facing if absf(velocity.x) > 60.0 else 0.0)
	body.rotation = lerp_angle(body.rotation, lean, minf(1.0, dt * 14.0))
	body.position.y = 14.0 - bob * 6.0
	body.scale = Vector2(facing * SIZE, SIZE * (1.0 + breathe + (0.03 * bob - 0.015 if moving else 0.0)))

	# the crow trails behind, a little late and a little higher when they run
	var rest := Vector2(-52.0 * facing, 6.0)
	var flying := moving or skin == "default"
	if flying:
		rest.y = -78.0 + sin(game.clock * 3.1) * 7.0
	_crow_pos = _crow_pos.lerp(rest, minf(1.0, dt * 3.2))
	crow.position = _crow_pos
	var cs: float = crow.get_meta(&"size")
	var flap := 1.0 + (sin(game.clock * 15.0) * 0.12 if flying else sin(game.clock * 2.6) * 0.02)
	crow.scale = Vector2(facing * cs, cs * flap)
	crow.rotation = (sin(game.clock * 15.0) * 0.05 + 0.1 * facing) if flying else 0.0


## Each skin owns a different set of poses; the rest fall back to its idle art
## and are carried by lean and bounce.
func _show(pose: String) -> void:
	var key := ""
	match skin:
		"default":
			key = "hero/default/" + pose
		"eclipse":
			if pose == "idle":
				pose = "idle_crow"    # the plain idle pose was drawn without its crown
			elif pose.begins_with("walk"):
				pose = "walk"
			key = "hero/eclipse/" + pose
		_:
			key = "hero/skins/%s_%s" % [skin, "attack" if pose in ["attack", "swing"] else "idle"]
	if key == _key:
		return
	_key = key
	body.texture = Art.tex(key)
	body.offset = -Art.anchor(key)


func swing(dir: Vector2) -> void:
	_attack = 0.24
	_swing_alt = not _swing_alt
	if absf(dir.x) > 0.1:
		facing = signf(dir.x)


func chill(time: float) -> void:
	_chill = maxf(_chill, time)


func heal(amount: float) -> void:
	if dead or amount <= 0.0:
		return
	hp = minf(max_hp, hp + amount)


func hurt(amount: float, source: Enemy, cause := "touch") -> bool:
	if invuln > 0.0 or dead or game.state != Game.State.PLAY:
		return false
	amount *= 1.0 - minf(0.75, game.build.stat("armor"))
	hp -= amount
	if source != null:
		cause = ["touch", "elite", "miniboss", "boss"][source.rank]
	game.hurt_by[cause] = game.hurt_by.get(cause, 0.0) + amount
	invuln = Db.PLAYER.invuln
	_hit = 0.16
	_flash = 0.6
	game.fx.number(position - Vector2(0, 118), amount, false, Color(1.0, 0.36, 0.3))
	game.on_player_hurt(amount)
	var thorns := game.build.stat("thorns")
	if thorns > 0.0 and source != null and source.alive:
		game.strike(source, thorns * (1.0 + game.level * 0.12), "thorns", position, 260.0)
	if hp <= 0.0:
		hp = 0.0
		dead = true
		velocity = Vector2.ZERO
		body.modulate.a = 1.0
		body.rotation = 0.0
		body.position.y = 14.0
		body.scale = Vector2(facing * SIZE, SIZE)
		if skin in ["default", "eclipse"]:
			_show("dead")
		else:
			body.rotation = -1.35 * facing
		game.on_player_dead()
	return true


func celebrate() -> void:
	if skin == "eclipse":
		_show("ultimate")
