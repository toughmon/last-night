class_name Player
extends Node2D
## The exorcist knight. Only movement is controlled; the Arsenal does the rest.

const GROUND := 8.0               ## feet stand a little below `position`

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
var _flash := 0.0
var _cheer := false

@onready var rig: HeroRig = $Rig
@onready var crow: Sprite2D = $Crow

var _crow_pos := Vector2.ZERO


func setup(owner: Game, skin_id: String) -> void:
	game = owner
	skin = skin_id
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
	rig.setup(skin)
	rig.position = Vector2(0, GROUND)


func refresh_stats() -> void:
	var old := max_hp
	max_hp = Db.PLAYER.hp * (1.0 + game.build.stat("vigor"))
	if max_hp > old:
		hp += max_hp - old


func pickup_radius() -> float:
	return Db.PLAYER.pickup * (1.0 + game.build.stat("pickup"))


func tick(dt: float, input: Vector2) -> void:
	invuln = maxf(0.0, invuln - dt)
	_chill = maxf(0.0, _chill - dt)
	_flash = maxf(0.0, _flash - dt * 6.0)
	var tint := Color(0.6, 0.8, 1.0, 0.4) if _chill > 0.0 else Color(1, 1, 1, 0)
	if invuln > 0.0 and not dead and fmod(invuln, 0.14) < 0.07:
		tint = Color(1.0, 0.95, 0.9, 0.55)
	rig.paint(_flash, tint)
	if dead or _cheer:
		return
	if game.state == Game.State.PLAY:
		heal(game.build.stat("regen") * dt)
	var speed: float = Db.PLAYER.speed * (1.0 + game.build.stat("speed")) * (0.6 if _chill > 0.0 else 1.0)
	velocity = velocity.lerp(input.limit_length(1.0) * speed, minf(1.0, dt * 16.0))
	if input.length() > 0.15:
		heading = input.normalized()
		if absf(input.x) > 0.12 and not rig.busy():
			facing = signf(input.x)
	position = game.arena.clamp_inside(game.arena.push_out(position + velocity * dt, radius))
	_animate(dt)


func _animate(dt: float) -> void:
	var moving := velocity.length() > 24.0
	rig.facing = facing
	rig.tick(dt, velocity)
	for spot: Vector2 in rig.landed:
		game.shadows.puff(position + Vector2(spot.x, spot.y + GROUND), velocity)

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


## The mace falls in a moment; draw it back towards the foe.
func wind_up(dir: Vector2) -> void:
	if not rig.busy():
		_face(dir)
		rig.wind_up()


func swing(dir: Vector2) -> void:
	_face(dir)
	rig.strike()


## Body language for everything that is thrown or shot.
func throw(dir: Vector2) -> void:
	if not rig.busy():
		if velocity.length() < 24.0:
			_face(dir)
		rig.thrust()


func _face(dir: Vector2) -> void:
	if absf(dir.x) > 0.1:
		facing = signf(dir.x)
	rig.facing = facing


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
	rig.flinch(0.16)
	_flash = 0.6
	game.fx.number(position - Vector2(0, 118), amount, false, Color(1.0, 0.36, 0.3))
	game.on_player_hurt(amount)
	var thorns := game.build.stat("thorns")
	if thorns > 0.0 and source != null and source.alive:
		game.strike(source, thorns * (1.0 + game.level * 0.12), "thorns", position, 260.0)
	if hp <= 0.0 and game.revives > 0:
		game.revives -= 1
		hp = max_hp * 0.5
		invuln = 2.5
		game.on_player_revived()
	elif hp <= 0.0:
		hp = 0.0
		dead = true
		velocity = Vector2.ZERO
		rig.paint(0.0, Color(1, 1, 1, 0))
		if skin in ["default", "eclipse"]:
			rig.freeze("hero/%s/dead" % skin)
		else:
			rig.topple()
		game.on_player_dead()
	return true


func celebrate() -> void:
	if skin == "eclipse":
		_cheer = true
		rig.freeze("hero/rig/eclipse/whole_ultimate")
