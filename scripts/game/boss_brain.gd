class_name BossBrain
extends RefCounted
## Attack patterns of bosses and mini-bosses. Every blow is announced on the
## floor first. At 40 % health a chapter boss awakens: new silhouette, new moves.

const WATER := "water"

var game: Game
var body: Enemy
var info: Dictionary
var awake := false
var lean := 0.0
var squash := 1.0
var walked := 0.0           ## ground covered on foot during this tick

var _is_boss: bool
var _folder := ""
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
			var special := move in ["chain", "breath", "serpents", "toll", "thorns", "petals"]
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
	game.telegraphs.add(shape, at, angle, size, delay, body.damage * mul, opts)


func _to_player() -> Vector2:
	return game.player.position - body.position


func _ring(kind: String, n: int, speed: float, turn := 0.0, from := Vector2.INF) -> void:
	var at := body.position - Vector2(0, 40) if from == Vector2.INF else from
	for i in n:
		game.shots.bullet(kind, at, Vector2.from_angle(turn + TAU * i / n) * speed, body.damage * 0.45)


func _element() -> String:
	if not _is_boss:
		return {seraph = "glass", crow_queen = "feather", archbishop = "petal", grave_keeper = "water", bell_golem = "ice"}.get(body.kind, "ember")
	return ["glass", "ember", "water", "petal", "ice"][game.chapter - 1]


func _hit_fx() -> String:
	return "ice" if game.chapter == 5 else "slam"


# ----------------------------------------------------------------------- moves
func _slam() -> void:
	var delay := 0.95 if not awake else 0.8
	var at := body.position + _to_player().limit_length(300.0)
	_act_pose("slam", delay)
	_mark("circle", at, 0.0, Vector2(350, 350), delay, 1.25, {fx = _hit_fx(), then = func() -> void:
		if awake:
			_ring(_element(), 12, 230.0, randf(), at)})


func _chain() -> void:
	_act_pose("chain", 0.9)
	_mark("circle", body.position, 0.0, Vector2(520, 520), 0.9, 1.1, {fx = "sweep"})
	if awake:
		_mark("ring", body.position, 0.0, Vector2(1000, 1000), 1.7, 1.1, {fx = "sweep"})


func _charge(pose := "charge") -> void:
	var dir := _to_player().normalized()
	var delay := 0.8 if not awake else 0.62
	var length := 640.0
	_act_pose(pose, delay, 0.55)
	_mark("line", body.position, dir.angle(), Vector2(150, length), delay, 1.2, {fx = "sweep", then = func() -> void:
		_dash = dir * length * 0.9 / 0.3
		_dash_time = 0.3
		lean = dir.x * 0.3})
	if awake:
		after(delay + 0.5, func() -> void:
			var again := _to_player().normalized()
			_busy = 1.0
			_mark("line", body.position, again.angle(), Vector2(150, length), 0.55, 1.2, {fx = "sweep", then = func() -> void:
				_dash = again * length * 0.9 / 0.3
				_dash_time = 0.3}))


func _dive() -> void:
	_charge("dive")


func _cross() -> void:
	_act_pose("cross", 1.0)
	_mark("cross", game.player.position, 0.0 if randf() < 0.5 else PI / 4, Vector2(720, 720), 1.0, 1.1, {fx = _hit_fx()})
	if _is_boss:
		var at := game.player.position
		after(0.75, func() -> void: _mark("cross", at.lerp(game.player.position, 0.5), PI / 4, Vector2(720, 720), 0.95, 1.1, {fx = _hit_fx()}))


func _summon() -> void:
	_act_pose("summon", 0.5, 0.4)
	for i in 5 + game.chapter:
		game.spawner.spawn_near(info.minion, body.position, 170.0)
	game.fx.burst("", body.position, 1.3, Color(1, 1, 1, 0.9), 0.9, {key = "decals/summon_circle", floor = true, spin = 0.8, grow = 0.2})
	Sfx.play("roar", body.position)


func _triple() -> void:
	_act_pose("triple", 1.0)
	_mark("triple", body.position, _to_player().angle(), Vector2(440, 700), 1.0, 1.15, {fx = "slam"})


func _breath() -> void:
	var a := _to_player().angle()
	_act_pose("breath", 0.9, 0.8)
	_mark("fan", body.position, a, Vector2(620, 510), 0.9, 1.0, {fx = "sweep"})
	for k in 5:
		after(0.95 + k * 0.1, func() -> void:
			for i in 3:
				game.shots.bullet("ember", body.position - Vector2(0, 90), Vector2.from_angle(a + randf_range(-0.55, 0.55)) * randf_range(230, 360), body.damage * 0.4))


func _embers() -> void:
	_act_pose("embers", 0.6, 0.9)
	_rain(8, 160.0, "blast", "fire")


func _icefall() -> void:
	_act_pose("icefall", 0.6, 0.9)
	_rain(11, 165.0, "frost", "")


func _thorns() -> void:
	_act_pose("thorns", 0.7, 0.7)
	_rain(6 if not awake else 9, 150.0, "thorn", "thorns")


func _rain(n: int, size: float, fx: String, leave: String) -> void:
	for k in n:
		after(k * 0.13, func() -> void:
			var at := game.arena.clamp_inside(game.player.position + (Vector2.ZERO if k % 3 == 0 else Vector2.from_angle(randf() * TAU) * randf_range(90, 300)))
			_mark("circle", at, 0.0, Vector2(size, size), 0.95, 0.85, {fx = fx, then = func() -> void:
				if leave != "":
					game.zones.hostile(at, size * 0.42, body.damage * 0.4, 3.0, leave)}))


func _hands() -> void:
	_act_pose("hands", 0.6, 1.1)
	for k in 6 if not awake else 9:
		after(k * 0.24, func() -> void:
			_mark("circle", game.player.position + game.player.velocity * 0.25, 0.0, Vector2(150, 150), 0.72, 0.9, {fx = WATER}))


## Three walls of water roll across the screen, each with a different gap.
func _wave() -> void:
	_act_pose("wave", 1.0, 0.8)
	var side := -1.0 if randf() < 0.5 else 1.0
	for k in 3:
		after(k * 0.42, func() -> void:
			var y := game.player.position.y + (k - 1) * 190.0 * side
			_mark("line", Vector2(game.player.position.x - 620.0 * side, y), 0.0 if side > 0 else PI, Vector2(150, 1240), 0.95, 1.0, {fx = WATER}))


func _toll() -> void:
	var delay := 1.15
	_act_pose("toll", delay, 0.6)
	_mark("ring", body.position, 0.0, Vector2(900, 900), delay, 1.1, {fx = _hit_fx() if game.chapter != 3 else WATER, then = func() -> void:
		Sfx.play("bell", body.position)
		_ring(_element(), 14 if not awake else 20, 210.0, randf())})


func _serpents() -> void:
	_act_pose("serpents", 0.5, 0.6)
	for i in 2:
		var e := game.spawner.spawn("blue_eel", body.position + Vector2(-110 + 220 * i, 20), 1.7, 6.0)
		e.radius *= 1.4
		e.xp = 8
	Sfx.play("splash", body.position)


func _spiral() -> void:
	var delay := 1.2
	_act_pose("spiral", delay, 1.3)
	_mark("spiral", body.position, randf() * TAU, Vector2(860, 860), delay, 1.0, {fx = "sweep"})
	for k in 16:
		after(delay + k * 0.08, func() -> void:
			for arm in 3:
				game.shots.bullet(_element(), body.position - Vector2(0, 40), Vector2.from_angle(k * 0.33 + TAU * arm / 3.0) * 225.0, body.damage * 0.4))


func _sweep() -> void:
	_act_pose("sweep", 0.75)
	_mark("fan", body.position, _to_player().angle(), Vector2(600, 490), 0.75, 1.15, {fx = "sweep"})


func _petals() -> void:
	_act_pose("petals", 0.6, 1.5)
	for k in 4:
		after(0.5 + k * 0.38, func() -> void: _ring("petal", 13, 190.0 + k * 18.0, k * 0.21))


func _checker() -> void:
	_act_pose("checker", 1.35)
	var at := game.player.position
	_mark("checker", at, 0.0, Vector2(900, 900), 1.35, 1.2, {fx = _hit_fx()})
	if awake:
		# the second beat strikes the squares that were safe
		after(0.9, func() -> void: _mark("checker", at + Vector2(180, 0), 0.0, Vector2(900, 900), 1.35, 1.2, {fx = _hit_fx()}))


func _shardcross() -> void:
	var at := game.player.position
	_act_pose("shardcross", 1.0)
	_mark("cross", at, 0.0, Vector2(760, 760), 1.0, 1.1, {fx = "ice", then = func() -> void: _ring("ice", 8, 240.0, PI / 8, at)})


func _shards() -> void:
	_act_pose("shards", 0.7, 0.9)
	for k in 3:
		after(0.55 + k * 0.32, func() -> void:
			var a := _to_player().angle()
			for i in 7:
				game.shots.bullet("glass", body.position - Vector2(0, 70), Vector2.from_angle(a + (i - 3) * 0.2) * 290.0, body.damage * 0.5))


func _murder() -> void:
	_act_pose("murder", 0.5, 0.5)
	for i in 9:
		game.spawner.spawn("scorched_crow", body.position + Vector2(randf_range(-150, 150), randf_range(-150, 60)), 1.0, 0.7)
	Sfx.play("crow", body.position)


func _plague() -> void:
	_act_pose("plague", 0.5, 0.9)
	for k in 6:
		after(k * 0.14, func() -> void:
			game.shots.enemy_shot("poison", body.position - Vector2(0, 100), game.player.position + Vector2.from_angle(TAU * k / 6.0) * randf_range(40, 190), body.damage * 0.7))
