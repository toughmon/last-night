class_name Autopilot
extends RefCounted
## Plays the game by itself, for balance checks and screenshots:
##   godot --path . -- --autoplay --steps=8 --chapter=1 --shots=C:/tmp/out --until=900
## Never active in normal play.

var game: Game
var steps := 1                ## game ticks per rendered frame
var skill := 1.0              ## 0 stands still, 1 dodges well

var _shots := ""
var _every := 20.0
var _next_shot := 3.0
var _until := 1200.0
var _log_next := 15.0
var _heading := Vector2.ZERO
var _busy := false
var _peak := 0
var _state := 0
var _ready_to_play := false
var _times: Array = []        ## milliseconds between frames
var _last_frame := 0
var tick_usec := 0            ## game logic only, since the last report
var tick_count := 0
var _god := false
var _start: Dictionary = {}
var _met := 0                 ## --lucky=40: a lucky monster in every chapter at 0:40 (--kind=hyena: that one,
                              ## --shy: it cannot be caught, to see how it gets away)
var _chase := 0.0
var _chased := 1.0
var _prey := ""
var _caught := 0


func _init(owner: Game, args: Dictionary) -> void:
	game = owner
	steps = int(args.get("steps", "1"))
	skill = float(args.get("skill", "1.0"))
	_shots = args.get("shots", "")
	_every = float(args.get("every", "20"))
	_until = float(args.get("until", "1200"))
	_god = args.has("god")
	game.chapter = int(args.get("chapter", "1"))
	_start = args
	if args.has("seed"):
		seed(int(args.seed))
	_setup.call_deferred()


## Jumping to a later chapter needs a build that belongs there.
func _setup() -> void:
	if _start.has("seed"):
		game.build.rng.seed = int(_start.seed)
	if _start.has("skin"):
		game.player.setup(game, _start.skin)
	if _start.has("give"):
		game.build.weapons.clear()
		for item: String in _start.give.split(","):
			var kv := item.split(":")
			if Db.WEAPONS.has(kv[0]):
				game.build.weapons[kv[0]] = int(kv[1])
			else:
				game.build.passives[kv[0]] = int(kv[1])
	elif game.chapter > 1:
		game.level = 1
		for i in [0, 14, 23, 30, 36][game.chapter - 1]:
			game.level += 1
			game.build.apply(choose(game.build.roll(3)))
	if _start.has("upgrades"):      # that many levels of every permanent upgrade
		game.build.base = {}
		for id: String in Db.UPGRADES:
			var u: Dictionary = Db.UPGRADES[id]
			game.build.base[u.stat] = u.per * mini(int(_start.upgrades), u.max)
		game.revives = roundi(game.build.stat("revive"))
	if _start.has("time"):
		game.time = float(_start.time)
	game.player.refresh_stats()
	game.player.hp = game.player.max_hp
	_ready_to_play = true


func choose(choices: Array) -> Dictionary:
	if _start.has("bench") and _ready_to_play:
		return {kind = "gold", id = "coins", level = 0}
	var best: Dictionary = choices[0]
	var best_score := -1.0
	for c: Dictionary in choices:
		var s := randf()
		match c.kind:
			"evolve":
				s += 100.0
			"weapon":
				s += 3.0 if c.level > 1 else (2.5 if game.build.weapons.size() < 4 else 1.0)
			"passive":
				s += 2.8 if Db.partners_of(c.id).any(func(w: String) -> bool: return game.build.weapons.has(w)) and c.level == 1 else 1.6
		if s > best_score:
			best_score = s
			best = c
	return best


## Ten decisions a second, like a person: try sixteen headings, look at where
## each leads half a second from now, and take the least dangerous one.
func steer() -> Vector2:
	if skill <= 0.0:
		return Vector2.ZERO
	if game.frame % 6 != 0:
		return _heading
	var p := game.player.position
	var speed: float = Db.PLAYER.speed * (1.0 + game.build.stat("speed"))
	var goal := game.pickups.nearest(p, game.state == Game.State.CLEARED)
	var chest := game.pickups.chest_position()
	if chest != Vector2.INF and p.distance_to(chest) < 900.0:
		goal = chest
	if game.lucky != null:
		goal = game.lucky.position
	if goal == Vector2.INF:
		goal = game.arena.center
	var near := game.grid.in_circle(p, 260.0)
	var best := -INF
	var pick := Vector2.ZERO
	for i in 17:
		var dir := Vector2.ZERO if i == 16 else Vector2.from_angle(TAU * i / 16.0)
		var score := dir.dot(_heading) * 0.35 + dir.dot((goal - p).normalized()) * 1.3
		for ahead: float in [0.18, 0.42, 0.75]:
			var at := game.arena.push_out(p + dir * speed * ahead, Db.PLAYER.radius)
			score -= _danger(at, ahead, near) * (1.2 - ahead)
			score -= at.distance_to(game.arena.clamp_inside(at)) * 0.05
			score -= maxf(0.0, at.distance_to(game.arena.center) - 700.0) * 0.0006
		if score > best:
			best = score
			pick = dir
	_heading = pick
	return pick


func _danger(at: Vector2, ahead: float, near: Array) -> float:
	var sum := 0.0
	for e: Enemy in near:
		if e == game.lucky:
			continue
		var there := e.position + (at - e.position).limit_length(e.speed * ahead)
		var gap := at.distance_to(there) - e.radius - Db.PLAYER.radius
		if gap < 8.0:
			sum += 6.0
		elif gap < 95.0:
			sum += (1.0 - gap / 95.0) * 0.8 * (3.0 if e.rank >= Enemy.Rank.MINIBOSS else 1.0)
	for b: Dictionary in game.shots._live:
		if b.hostile:
			var there: Vector2 = b.node.position + b.vel * ahead if b.vel != Vector2.ZERO else b.get("to", Vector2.INF)
			var gap := at.distance_to(there)
			if gap < (46.0 if b.vel != Vector2.ZERO else 80.0):
				sum += 5.0
	for g: Dictionary in game.telegraphs._live:
		if g.damage > 0.0 and (not g.fired or g.t < g.opts.get("hold", 0.0)) and game.telegraphs.covers(g.shape, g.node, at):
			sum += 7.0 if g.fired or g.delay - g.t < ahead + 0.5 else 2.0
	for z: Dictionary in game.zones._live:
		if z.hostile and at.distance_to(z.node.position) < z.r + 12.0:
			sum += 5.0
	return sum


func after_tick() -> void:
	if _god:
		game.player.hp = game.player.max_hp
	_peak = maxi(_peak, game.enemies.size())
	if _start.has("lucky") and _met != game.chapter and game.time >= float(_start.lucky):
		_met = game.chapter
		var e := game.spawner.spawn_lucky(_start.get("kind", Db.LUCKY_KINDS.keys()[randi() % 3]))
		if _start.has("shy"):
			e.max_hp = 1.0e9
			e.hp = e.max_hp
	if game.lucky != null:
		_prey = game.lucky.kind
		_chase = game.lucky.age
		_chased = game.lucky.hp / game.lucky.max_hp
	elif _chase > 0.0:
		print("LUCKY ch=%d %s %s after %.1fs, health %d%%, gold %d" % [game.chapter, _prey, "caught" if game.lucky_caught > _caught else "lost", _chase, 100.0 * _chased, game.gold])
		_caught = game.lucky_caught
		_chase = 0.0
	if game.state != _state:
		_state = game.state
		if _state in [Game.State.CLEARED, Game.State.WON]:
			print("BOSS ch=%d took=%d lv=%d hp=%d" % [game.chapter, game.time - Db.BOSS_TIME, game.level, 100.0 * game.player.hp / game.player.max_hp])
	if game.total_time >= _log_next:
		_log_next += 15.0
		report("tick")


func on_frame() -> void:
	var now := Time.get_ticks_usec()
	if _last_frame > 0:
		_times.append((now - _last_frame) / 1000.0)
	_last_frame = now
	if _shots != "" and not _busy and game.total_time >= _next_shot:
		_next_shot = game.total_time + _every
		_busy = true
		await RenderingServer.frame_post_draw
		if is_instance_valid(game) and game.is_inside_tree():
			var img := game.get_viewport().get_texture().get_image()
			var stamp := "%03d" % int(game.time) if _every >= 1.0 else "%06d" % int(game.time * 1000.0)
			img.save_png("%s/c%d_%s.png" % [_shots, game.chapter, stamp])
		_busy = false
	if game.total_time >= _until:
		end("until")


func report(tag: String) -> void:
	var sorted := _times.duplicate()
	sorted.sort()
	var spread := "-"
	if not sorted.is_empty():
		spread = "%.1f/%.1f/%.1f" % [sorted[sorted.size() / 2], sorted[int(sorted.size() * 0.99)], sorted[-1]]
	var tick_ms := tick_usec / 1000.0 / maxi(tick_count, 1)
	tick_usec = 0
	tick_count = 0
	_times.clear()
	print("BOT %s ch=%d t=%d total=%d lv=%d hp=%d/%d gold=%d kills=%d alive=%d peak=%d shots=%d gems=%d boss=%s frame(med/p99/max)=%sms tick=%.2fms build=%s %s" % [tag, game.chapter, game.time, game.total_time, game.level,
		game.player.hp, game.player.max_hp, game.gold, game.kills, game.enemies.size(), _peak, game.shots.count(), game.pickups.count(),
		("%d%%" % (100.0 * game.boss.hp / game.boss.max_hp)) if game.boss != null else "-", spread, tick_ms, str(game.build.weapons).replace(" ", ""), str(game.build.passives).replace(" ", "")])
	_peak = 0


func end(why: String) -> void:
	report("end:" + why)
	var total := 0.0
	for k: String in game.damage_by:
		total += game.damage_by[k]
	var parts: Array = []
	for k: String in game.damage_by:
		parts.append("%s %d%%" % [k, 100.0 * game.damage_by[k] / maxf(total, 1.0)])
	print("BOT damage ", ", ".join(parts))
	if _start.has("bench"):
		var own := 0.0
		for k: String in game.build.weapons:
			own += game.damage_by.get(k, 0.0)
		print("BOT dps %.1f" % (own / maxf(game.total_time, 1.0)))
	parts.clear()
	for k: String in game.hurt_by:
		parts.append("%s %d" % [k, game.hurt_by[k]])
	print("BOT hurt ", ", ".join(parts))
	game.get_tree().quit()
