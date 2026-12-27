class_name Dodger
extends RefCounted
## A stand-in for a person who dodges boss blows. It sees a mark only after its
## reaction time, then runs at the hero's plain speed to where nothing it knows
## of will strike. Used to tell whether a blow can be avoided at all.

## Moves that send creatures instead of striking.
const CREATURES := ["summon", "murder", "serpents"]

var game: Game
var reaction := 0.3
var hits := 0
var steps := 0
var _hp := 0.0
var _dir := Vector2.ZERO
var _stop := 0.0
var _think := 0.0


func _init(owner: Game, seconds: float) -> void:
	game = owner
	reaction = seconds
	_hp = game.player.hp
	_think = randf() * 0.1


## Blows taken from one move, or from a whole fight if `move` is empty.
static func meet(at: Game, who: String, awake: bool, move: String, seconds: float, ticks: int) -> int:
	at.start_chapter(at.chapter)
	at.spawner.boss_out = true
	at.spawner._debt = -9999.0
	at.arsenal.armed = false
	at.player.position = at.arena.center
	at.player.invuln = 0.0
	at.player._chill = 0.0
	var e: Enemy = at.spawner.spawn_boss() if who.is_valid_int() else at.spawner.spawn_miniboss(who)
	e.max_hp = 1.0e9
	e.hp = e.max_hp
	e.brain.awake = awake
	e.position = at.player.position + Vector2.from_angle(randf() * TAU) * randf_range(150, 300)
	var d := Dodger.new(at, seconds)
	e.brain._wait = 99.0 if move != "" else 0.5
	if move != "":
		e.brain.call("_" + move)
	for i in ticks:
		for other: Enemy in at.enemies.duplicate():
			if other != e and other.alive:
				other.start_dying(0.01)
		d.tick(1.0 / 60.0)
	return d.hits


## One tick of the whole fight. The boss may be told to keep still in between.
func tick(dt: float) -> void:
	_think -= dt
	if _think <= 0.0:
		_think = 0.1
		_decide()
	_stop -= dt
	game.player.tick(dt, _dir if _stop > 0.0 else Vector2.ZERO)
	game.grid.rebuild(game.enemies)
	for e: Enemy in game.enemies:
		if e.alive and e.brain != null:
			e.brain.tick(dt)
	game.zones.tick(dt)
	game.telegraphs.tick(dt)
	game.eruptions.tick(dt)
	game.fx.tick(dt)
	game.shots.tick(dt)
	if game.player.hp < _hp - 0.01:
		hits += 1
	game.player.hp = game.player.max_hp
	_hp = game.player.hp
	steps += 1


func _decide() -> void:
	var p := game.player.position
	var speed: float = Db.PLAYER.speed * (0.6 if game.player._chill > 0.0 else 1.0)
	var known: Array = []
	for g: Dictionary in game.telegraphs._live:
		if g.damage > 0.0 and g.t + (g.delay if g.fired else 0.0) >= reaction and (not g.fired or g.t < g.opts.get("hold", 0.0)):
			known.append([0.0 if g.fired else g.delay - g.t, g.opts.get("hold", 0.0) - (g.t if g.fired else 0.0), g])
	var fires: Array = game.zones._live.filter(func(z: Dictionary) -> bool: return z.hostile and z.t >= reaction)
	var foe: Enemy = game.enemies[0] if not game.enemies.is_empty() else null
	var best := INF
	for i in 17:
		var dir := Vector2.ZERO if i == 16 else Vector2.from_angle(TAU * i / 16.0)
		for run: float in [0.2, 0.4, 0.65, 1.0] if i < 16 else [0.1]:
			var bad := run * 0.15
			for k: Array in known:
				var when: Array = [k[0]]
				if k[1] > 0.0:
					when.append_array([k[0] + k[1] * 0.3, k[0] + k[1] * 0.6, k[0] + k[1]])
				for t: float in when:
					var at := p + dir * speed * minf(run, t)
					if game.telegraphs.covers(k[2].shape, k[2].node, at):
						bad += 10.0
					else:
						# a person keeps some way off the edge
						for q in 4:
							if game.telegraphs.covers(k[2].shape, k[2].node, at + Vector2.from_angle(TAU * q / 4.0) * 16.0):
								bad += 0.6
			for z: Dictionary in fires:
				for t: float in [0.2, 0.5, 0.9]:
					if z.life - z.t > t and (p + dir * speed * minf(run, t)).distance_to(z.node.position) < z.r + 6.0:
						bad += 6.0
			if foe != null:
				var gap := (p + dir * speed * run).distance_to(foe.position)
				bad += 8.0 if gap < foe.radius + 30.0 else absf(gap - 240.0) * 0.002
			var end := p + dir * speed * run
			bad += end.distance_to(game.arena.clamp_inside(end)) * 0.05
			if bad < best:
				best = bad
				_dir = dir
				_stop = run
