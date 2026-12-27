class_name BossBrain
extends RefCounted
## Attack patterns of bosses and mini-bosses. Nobody fires bullets: each has an
## element (Db) that breaks out of the floor in the shape that was marked in red
## before, and every mark leaves time to notice it and walk out: about half a
## second, plus the way to its edge (debug/dodge_check measures it). Lightning runs in chains, fire goes on burning, ice slows, water comes
## in walls, thorns stay. At 40 % health a chapter boss awakens: new silhouette,
## new moves.

## Widths of the "line" picture; 45 % of it is painted.
const PATH := 165.0
const CHARGE := 200.0
## How long things take to come down on their marks.
const FALL := 1.1
## A blow that can be seen coming may hurt.
const FORCE := 1.2

var game: Game
var body: Enemy
var info: Dictionary
var awake := false
var lean := 0.0
var squash := 1.0
var walked := 0.0           ## ground covered on foot during this tick

var _is_boss: bool
var _folder := ""
var _element := ""
var _wait := 1.8            ## until the next move
var _busy := 0.0            ## standing still for a move
var _walking := true
var _dash := Vector2.ZERO
var _dash_time := 0.0
var _pose_time := 0.0
var _queue: Array = []      ## [[seconds, Callable]]
var _last := ""
var _t := 0.0


func _init(owner: Game, enemy: Enemy, data: Dictionary) -> void:
	game = owner
	body = enemy
	info = data
	_is_boss = enemy.rank == Enemy.Rank.BOSS
	_element = data.element
	if _is_boss:
		_folder = "boss/ch%d/" % game.chapter


func tick(dt: float) -> void:
	_t += dt
	walked = 0.0
	squash = lerpf(squash, 1.0, minf(1.0, dt * 9.0))
	lean = lerpf(lean, 0.0, minf(1.0, dt * 7.0))
	for i in range(_queue.size() - 1, -1, -1):
		_queue[i][0] -= dt
		if _queue[i][0] <= 0.0:
			var act: Callable = _queue[i][1]
			_queue.remove_at(i)
			act.call()
	if _pose_time > 0.0:
		_pose_time -= dt
		if _pose_time <= 0.0:
			_rest_pose()
	if _is_boss and not awake and body.hp <= body.max_hp * Db.AWAKEN_AT:
		_awaken()
		return
	var to := game.player.position - body.position
	if _dash_time > 0.0:
		_dash_time -= dt
		body.position = game.arena.clamp_inside(body.position + _dash * dt)
		return
	if _busy > 0.0:
		_busy -= dt
		return
	body.set_face(to.x)
	_wait -= dt
	if _wait <= 0.0:
		_start_move()
		return
	# walk up to the player, then stand until they step away again
	if to.length() > body.radius + (40.0 if _walking else 75.0):
		_walking = true
		walked = body.speed * (1.25 if awake else 1.0) * body.slow_mul * dt
		body.position += to.normalized() * walked
		body.show_pose(body.walk_key)
	elif _walking:
		_walking = false
		_rest_pose()


func after(seconds: float, act: Callable) -> void:
	_queue.append([seconds, act])


func _rest_pose() -> void:
	if _is_boss:
		body.show_pose(_folder + ("awakened" if awake else "idle"))
	else:
		body.show_pose("miniboss/" + body.kind)
	_walking = false


## Wind-up and impact pictures. Once awakened the winged silhouette stays on.
func _act_pose(move: String, delay: float, hold := 0.5) -> void:
	_busy = delay + hold
	_pose_time = delay + hold
	body.set_face(game.player.position.x - body.position.x)
	if _is_boss:
		if awake and game.chapter != 4:
			body.show_pose(_folder + "awakened_act")
			squash = 1.12
			after(delay, func() -> void: squash = 0.86)
		else:
			var special := move in ["chain", "breath", "serpents", "toll", "thorns", "bloom", "conduct", "storm"]
			body.show_pose(_folder + "windup")
			after(delay, func() -> void:
				if body.alive:
					body.show_pose(_folder + ("special" if special else "impact"))
					squash = 0.92)
	else:
		var key: String = info.poses.get(move, "")
		if key == "":
			# nobody painted this blow: the walking figure strikes it
			body.show_pose(body.walk_key)
			body.swing(delay - Enemy.STRUCK)
			return
		_rest_pose()
		squash = 1.1
		after(delay * 0.55, func() -> void:
			if body.alive:
				body.show_pose("miniboss/" + key)
			squash = 0.9)


func _awaken() -> void:
	awake = true
	body.walk_key += "_awake"
	_queue.clear()
	_busy = 1.5
	_pose_time = 1.5
	_wait = 0.4
	body.show_pose(_folder + "awakened_act")
	squash = 1.25
	game.on_boss_awaken(body)
	for i in 6:
		game.spawner.spawn_near(info.minion, body.position, 150.0)


func _start_move() -> void:
	var list: Array = info.awake if awake else info.moves
	var pool := list.filter(func(m: String) -> bool: return m != _last)
	var move: String = pool[randi() % pool.size()]
	# do not stack minions endlessly
	if move in ["summon", "murder"] and game.enemies.size() > 110:
		move = list[0]
	_last = move
	_wait = randf_range(1.0, 1.5) if awake else randf_range(1.7, 2.5)
	call("_" + move)


# --------------------------------------------------------------------- helpers
func _mark(shape: String, at: Vector2, angle: float, size: Vector2, delay: float, mul: float, opts := {}) -> void:
	opts["owner"] = body
	game.telegraphs.add(shape, at, angle, size, delay, body.damage * mul * FORCE, opts)


func _to_player() -> Vector2:
	return game.player.position - body.position


## n paths that run out from one point.
func _star(at: Vector2, n: int, turn: float, length: float, delay: float, mul: float, opts := {}) -> void:
	for i in n:
		var o := opts.duplicate()
		o["quiet"] = i > 0
		_mark("line", at, turn + TAU * i / n, Vector2(PATH, length), delay, mul, o)


## Paths from each point to the next.
func _link(points: Array, delay: float, mul: float, opts := {}) -> void:
	for i in points.size() - 1:
		var way: Vector2 = points[i + 1] - points[i]
		if way.length() < 70.0:
			continue
		var o := opts.duplicate()
		o["quiet"] = i > 0
		_mark("line", points[i], way.angle(), Vector2(PATH, way.length() + 20.0), delay, mul, o)


## Fire that stays where fire has struck: [look, radius, how many, seconds].
func _embers(n: int, radius := 40.0) -> Array:
	return ["fire", radius, n, 2.6]


## Marks that fall around the hero one after another, every third on the hero.
func _rain(n: int, size: float, every: float, mul: float, opts: Dictionary, falling := Callable()) -> void:
	for k in n:
		after(k * every, func() -> void:
			var at := game.arena.clamp_inside(game.player.position + (Vector2.ZERO if k % 3 == 0 else Vector2.from_angle(randf() * TAU) * randf_range(90, 300)))
			_mark("circle", at, 0.0, Vector2(size, size), FALL, mul, opts)
			if falling.is_valid():
				falling.call(at))


# ----------------------------------------------------------------------- moves
func _slam() -> void:
	const DELAY := 1.25
	const SPLIT := 1.05
	var at := body.position + _to_player().limit_length(300.0)
	_act_pose("slam", DELAY, 0.5 if not awake else SPLIT)
	_mark("circle", at, 0.0, Vector2(310, 310), DELAY, 1.25, {fx = _element, then = func() -> void:
		Sfx.play("slam", at)
		if awake:
			# the ground splits, and the element runs along the cracks
			var opts := {fx = _element}
			if _element == "flame":
				opts["leave"] = _embers(2)
			_star(at, 5, randf() * TAU, 470.0, SPLIT, 0.95, opts)})


func _chain() -> void:
	_act_pose("chain", 0.9)
	_mark("circle", body.position, 0.0, Vector2(520, 520), 0.9, 1.1, {fx = _element})
	if awake:
		_mark("ring", body.position, 0.0, Vector2(1000, 1000), 1.7, 1.1, {fx = _element})


func _charge(pose := "charge") -> void:
	var dir := _to_player().normalized()
	const DELAY := 0.9
	var length := 640.0
	_act_pose(pose, DELAY, 0.55)
	_mark("line", body.position, dir.angle(), Vector2(CHARGE, length), DELAY, 1.2, {fx = _element, then = func() -> void: _rush(dir, length)})
	if awake:
		after(DELAY + 0.5, func() -> void:
			var again := _to_player().normalized()
			_busy = DELAY + 0.45
			_mark("line", body.position, again.angle(), Vector2(CHARGE, length), DELAY, 1.2, {fx = _element, then = func() -> void: _rush(again, length)}))


func _rush(dir: Vector2, length: float) -> void:
	_dash = dir * length * 0.9 / 0.3
	_dash_time = 0.3
	lean = dir.x * 0.3
	Sfx.play("swing_heavy", body.position)


func _dive() -> void:
	_charge("dive")


## Lightning spears, each thrown at where the hero stands by then.
func _beams() -> void:
	_act_pose("beams", 0.95, 1.2)
	for k in 3:
		after(k * 0.5, func() -> void:
			var a := _to_player().angle()
			_mark("line", body.position, a, Vector2(CHARGE, 680), 0.95, 1.0, {fx = _element})
			after(0.95, func() -> void: game.fx.arc(body.position - Vector2(0, 80), body.position + Vector2.from_angle(a) * 200.0, 1.3, Eruptions.HUE, 0.35)))


## Bolts hunt the hero, one after another: each falls where they stood, so it is
## enough to keep walking. Then the places they hit are joined into one chain.
func _storm() -> void:
	const EVERY := 0.42
	const LINK := 1.1
	var n := 5
	var last := 0.1 + n * EVERY + 0.4
	_act_pose("storm", 0.6, last + LINK - 0.6)
	var struck: Array = []
	for k in n:
		after(0.1 + k * EVERY, func() -> void:
			var at := game.player.position
			struck.append(at)
			_mark("circle", at, 0.0, Vector2(155, 155), 1.0, 0.95, {fx = _element}))
	after(last, func() -> void: _link(struck, LINK, 1.0, {fx = _element}))


func _cross() -> void:
	var opts := {fx = _element}
	if _element == "poison":
		opts["leave"] = ["poison", 56.0, 3, 3.0]
	_act_pose("cross", 1.35, 0.5 if not _is_boss else 1.45)
	_mark("cross", game.player.position, 0.0 if randf() < 0.5 else PI / 4, Vector2(720, 720), 1.35, 1.1, opts)
	if _is_boss:
		after(1.4, func() -> void: _mark("cross", game.player.position, PI / 4, Vector2(720, 720), 1.35, 1.1, opts))


func _summon() -> void:
	_act_pose("summon", 0.5, 0.4)
	for i in 5 + game.chapter:
		game.spawner.spawn_near(info.minion, body.position, 170.0)
	game.fx.burst("", body.position, 1.3, Color(1, 1, 1, 0.9), 0.9, {key = "decals/summon_circle", floor = true, spin = 0.8, grow = 0.2})
	Sfx.play("roar", body.position)


func _triple() -> void:
	var opts := {fx = _element, then = func() -> void: Sfx.play("slam", body.position)}
	if _element == "flame":
		opts["leave"] = _embers(5)
	_act_pose("triple", 1.4)
	_mark("triple", body.position, _to_player().angle(), Vector2(320, 700), 1.4, 1.15, opts)


## A stream of fire. The marked cone burns for as long as the breath lasts.
func _breath() -> void:
	const BLOW := 1.0
	const DELAY := 1.3
	var a := _to_player().angle()
	_act_pose("breath", DELAY, BLOW + 0.15)
	_mark("fan", body.position, a, Vector2(560, 510), DELAY, 1.0, {fx = "flame", hold = BLOW, leave = _embers(4 if not awake else 7)})
	for k in 30:
		after(DELAY - 0.02 + k * BLOW / 30.0, func() -> void:
			for i in 2:
				var dir := Vector2.from_angle(a + randf_range(-0.47, 0.47))
				game.fx.burst("", body.position - Vector2(0, 60) + dir * 50.0, randf_range(0.42, 0.6), Color(1, 1, 1, 0.92), 0.42,
					{key = "spells/hellfire_", frames = 6, vel = dir * randf_range(820, 1040) + Vector2(0, 110), rot = dir.angle() + PI / 2, grow = 1.5, hold = 0.4}))


func _meteors() -> void:
	_act_pose("meteors", 0.6, 0.9)
	_rain(8, 175.0, 0.15, 0.9, {fx = "flame", leave = _embers(1, 66.0)}, func(at: Vector2) -> void:
		game.shots.fall("spells/meteor_", 4, at, at + Vector2(-330, -900), FALL, 0.72, Color(1.0, 0.66, 0.58)))


func _icefall() -> void:
	_act_pose("icefall", 0.6, 0.9)
	_rain(11, 170.0, 0.13, 0.85, {fx = "ice"}, func(at: Vector2) -> void:
		game.shots.fall("spells/shard", 0, at, at + Vector2(60, -820), FALL, 0.9, Color.WHITE))


func _thorns() -> void:
	_act_pose("thorns", 0.7, 0.7)
	_rain(6 if not awake else 9, 160.0, 0.13, 0.85, {fx = "thorn", leave = ["thorns", 63.0, 1, 3.0]})


func _hands() -> void:
	_act_pose("hands", 0.6, 1.5 if not awake else 2.4)
	for k in 6 if not awake else 9:
		after(k * 0.32, func() -> void:
			_mark("circle", game.player.position, 0.0, Vector2(150, 150), 1.0, 0.9, {fx = "water"}))


## Three walls of water roll across the screen, each with a different gap.
func _wave() -> void:
	_act_pose("wave", 1.0, 0.8)
	var side := -1.0 if randf() < 0.5 else 1.0
	for k in 3:
		after(k * 0.42, func() -> void:
			var y := game.player.position.y + (k - 1) * 190.0 * side
			_mark("line", Vector2(game.player.position.x - 620.0 * side, y), 0.0 if side > 0 else PI, Vector2(180, 1240), 0.95, 1.0, {fx = "water"}))


## Far from the bell first, then close to it: in, and out again.
func _toll() -> void:
	const DELAY := 1.15
	var at := body.position
	_act_pose("toll", DELAY, 1.0)
	_mark("ring", at, 0.0, Vector2(900, 900), DELAY, 1.1, {fx = _element, then = func() -> void: Sfx.play("bell", at)})
	after(DELAY + 0.05, func() -> void: _mark("circle", at, 0.0, Vector2(430, 430), 0.95, 1.0, {fx = _element}))
	if awake:
		after(DELAY + 1.05, func() -> void: _star(at, 8, randf() * TAU, 640.0, 1.0, 1.0, {fx = _element}))


func _serpents() -> void:
	_act_pose("serpents", 0.5, 0.6)
	for i in 2:
		var e := game.spawner.spawn("blue_eel", body.position + Vector2(-110 + 220 * i, 20), 1.7, 6.0)
		e.radius *= 1.4
		e.xp = 8
	Sfx.play("splash", body.position)


## Five pools rise around the hero, and lightning leaps from one to the next.
func _conduct() -> void:
	const DELAY := 1.2
	_act_pose("conduct", DELAY, 0.8)
	var turn := randf() * TAU
	var centre := game.arena.clamp_inside(game.player.position + Vector2.from_angle(randf() * TAU) * 150.0)
	var pools: Array = []
	for i in 6:
		pools.append(centre + Vector2.from_angle(turn + TAU * 2.0 * i / 5.0) * 340.0)
	for i in 5:
		_mark("circle", pools[i], 0.0, Vector2(150, 150), 0.6, 0.9, {fx = "water", quiet = i > 0})
		game.fx.burst("", pools[i], 0.62, Color(1.2, 1.5, 1.7, 0.9), DELAY + 1.3, {key = "decals/puddle", floor = true, grow = 0.15, hold = 0.7, rot = randf() * TAU, must = true})
	_link(pools, DELAY, 1.1, {fx = "storm"})


## Arms of the element turn around the boss; the second set fills the gaps.
func _spiral() -> void:
	_act_pose("spiral", 1.1, 1.2)
	_arms(_element, {})


## The rose opens: petals of fire.
func _bloom() -> void:
	_act_pose("bloom", 1.1, 1.2)
	_arms("flame", {leave = _embers(5)})


func _arms(element: String, opts: Dictionary) -> void:
	var at := body.position
	var turn := randf() * TAU
	opts["fx"] = element
	_mark("spiral", at, turn, Vector2(900, 900), 1.1, 1.0, opts)
	after(1.05, func() -> void: _mark("spiral", at, turn + PI / 4.0, Vector2(900, 900), 0.95, 1.0, opts))


func _sweep() -> void:
	_act_pose("sweep", 1.35)
	_mark("fan", body.position, _to_player().angle(), Vector2(540, 480), 1.35, 1.15, {fx = _element, then = func() -> void: Sfx.play("swing_heavy", body.position)})


func _checker() -> void:
	_act_pose("checker", 1.35)
	var at := game.player.position
	_mark("checker", at, 0.0, Vector2(900, 900), 1.35, 1.2, {fx = _element})
	if awake:
		# the second beat strikes the squares that were safe
		after(0.9, func() -> void: _mark("checker", at + Vector2(180, 0), 0.0, Vector2(900, 900), 1.35, 1.2, {fx = _element}))


## A cross of ice, and then the corners it left open.
func _icecross() -> void:
	var at := game.player.position
	_act_pose("icecross", 1.35, 1.1)
	_mark("cross", at, 0.0, Vector2(760, 760), 1.35, 1.1, {fx = _element, then = func() -> void:
		_star(at, 4, PI / 4.0, 520.0, 1.05, 1.0, {fx = _element})})


func _murder() -> void:
	_act_pose("murder", 0.5, 0.5)
	for i in 9:
		game.spawner.spawn("scorched_crow", body.position + Vector2(randf_range(-150, 150), randf_range(-150, 60)), 1.0, 0.7)
	Sfx.play("crow", body.position)


func _plague() -> void:
	_act_pose("plague", 0.5, 1.3)
	for k in 6:
		after(k * 0.22, func() -> void:
			var at := game.player.position + Vector2.from_angle(TAU * k / 6.0) * randf_range(70, 210)
			_mark("circle", at, 0.0, Vector2(135, 135), FALL, 0.7, {fx = "poison", quiet = k % 2 == 1, leave = ["poison", 62.0, 1, 3.2]})
			game.shots.fire("", "weapons/holywater_1", body.position - Vector2(0, 100), Vector2.RIGHT, 0.17, 0.0, 0.0,
				{mode = Shots.Mode.LOB, to = at, arc = 120.0, life = FALL, spin = 7.0, color = Color(0.6, 1.0, 0.45), foe = true}))
