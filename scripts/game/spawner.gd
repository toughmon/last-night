class_name Spawner
extends RefCounted
## Decides what walks in, when, and from where.

const CAP := 200

var game: Game
var _debt := 0.0
var _elites: Array = []
var _minis: Array = []
var _swarms: Array = []
var _lucky_at := INF             ## when a lucky monster may show up, and which
var _lucky_kind := "toad"
var boss_out := false


func begin(chapter: int) -> void:
	var info: Dictionary = Db.CHAPTERS[chapter]
	_debt = 6.0
	_elites = info.elites.duplicate()
	_minis = info.mini.duplicate()
	_swarms = [38.0, 66.0, 92.0, 118.0, 140.0]
	_lucky_at = randf_range(Db.LUCKY.from, Db.LUCKY.to)
	_lucky_kind = Db.LUCKY_KINDS.keys().pick_random()
	Art.warm(lucky_pictures(_lucky_kind))
	boss_out = false


func tick(dt: float) -> void:
	var info: Dictionary = Db.CHAPTERS[game.chapter]
	var k := clampf(game.time / Db.BOSS_TIME, 0.0, 1.0)
	var calm := 0.3 if boss_out else 1.0
	var want := lerpf(info.alive[0], info.alive[1], k) * calm
	_debt = minf(_debt + lerpf(info.rate[0], info.rate[1], k) * calm * dt, 14.0)
	while _debt >= 1.0:
		_debt -= 1.0
		if game.enemies.size() < minf(want, CAP):
			spawn(pick_kind(), edge_point())
	if boss_out:
		return
	if not _swarms.is_empty() and game.time >= _swarms[0]:
		_swarms.pop_front()
		_swarm()
	if not _elites.is_empty() and game.time >= _elites[0]:
		_elites.pop_front()
		spawn_elite(pick_kind(), edge_point())
	if not _minis.is_empty() and game.time >= _minis[0][0]:
		spawn_miniboss(_minis.pop_front()[1])
	if game.time >= _lucky_at:
		_lucky_at = INF
		if randf() < lucky_chance():
			spawn_lucky(_lucky_kind)
	if game.time >= Db.BOSS_TIME:
		boss_out = true
		spawn_boss()


func unlocked() -> Array:
	var order: Array = Db.CHAPTERS[game.chapter].order
	var out: Array = []
	for i in order.size():
		if game.time >= Db.UNLOCK[i]:
			out.append(order[i])
	return out


## Newer arrivals are likelier, so the look of the horde keeps shifting.
func pick_kind() -> String:
	var list := unlocked()
	var at := randf() * (list.size() * (list.size() + 1) * 0.5 + list.size() * 1.5)
	for i in list.size():
		at -= i + 2.5
		if at <= 0.0:
			return list[i]
	return list[-1]


func common_kind() -> String:
	return Db.CHAPTERS[game.chapter].order[0]


## A point just outside the view that still lies on the map.
func edge_point() -> Vector2:
	var view := game.view_rect(80.0)
	var map := Rect2(Vector2.ZERO, Db.MAP_SIZE).grow(30.0)
	for i in 14:
		var t := randf() * 2.0 * (view.size.x + view.size.y)
		var p := view.position
		if t < view.size.x:
			p += Vector2(t, 0)
		elif t < 2.0 * view.size.x:
			p += Vector2(t - view.size.x, view.size.y)
		elif t < 2.0 * view.size.x + view.size.y:
			p += Vector2(0, t - 2.0 * view.size.x)
		else:
			p += Vector2(view.size.x, t - 2.0 * view.size.x - view.size.y)
		if map.has_point(p):
			return p
	return game.arena.center + Vector2.from_angle(randf() * TAU) * 900.0


func _toughness() -> float:
	return Db.CHAPTERS[game.chapter].hp * (1.0 + 0.7 * clampf(game.time / Db.BOSS_TIME, 0.0, 1.0))


static func strip(kind: String) -> String:
	return "foes/ch%d/%s" % [Db.ENEMIES[kind].ch, kind]


## The elites of the first chapter are drawn on a sheet of their own.
static func elite_strip(kind: String) -> String:
	return "foes/elite/" + kind if Db.ENEMIES[kind].ch == 1 else strip(kind)


## Pictures that will be needed within the chapter.
static func pictures(chapter: int) -> Array:
	var info: Dictionary = Db.CHAPTERS[chapter]
	var out: Array = []
	for kind: String in info.order:
		out.append(strip(kind))
	for kind: String in info.order:
		if elite_strip(kind) != strip(kind):
			out.append(elite_strip(kind))
	for m: Array in info.mini:
		out.append("foes/mini/" + m[1])
	out.append("foes/boss/ch%d" % chapter)
	out.append("foes/boss/ch%d_awake" % chapter)
	return out


func spawn(kind: String, at: Vector2, scale_mul := 1.0, hp_mul := 1.0) -> Enemy:
	var data: Dictionary = Db.ENEMIES[kind]
	var e := game.take_enemy()
	e.setup(kind, data, Enemy.Rank.NORMAL, scale_mul * randf_range(0.95, 1.06), strip(kind))
	e.position = at
	e.max_hp = data.hp * _toughness() * hp_mul
	e.hp = e.max_hp
	e.damage = data.dmg * Db.CHAPTERS[game.chapter].dmg
	game.enter(e)
	return e


func spawn_near(kind: String, at: Vector2, spread: float) -> void:
	if game.enemies.size() < CAP + 30:
		spawn(kind, at + Vector2.from_angle(randf() * TAU) * spread, 0.85, 0.7)


func spawn_elite(kind: String, at: Vector2) -> Enemy:
	var data: Dictionary = Db.ENEMIES[kind]
	var e := game.take_enemy()
	if data.ch == 1:
		# drawn on their own sheet, already about 1.5 times as large
		e.setup(kind, data, Enemy.Rank.ELITE, 1.06, elite_strip(kind))
	else:
		e.setup(kind, data, Enemy.Rank.ELITE, 1.65, elite_strip(kind))
	e.position = at
	e.radius = data.r * 1.5
	e.max_hp = maxf(data.hp, 24.0) * 11.0 * _toughness()
	e.hp = e.max_hp
	e.damage = data.dmg * 1.35 * Db.CHAPTERS[game.chapter].dmg
	e.xp = 14 + game.chapter * 4
	var pool: Array = Db.AFFIXES.keys()
	pool.shuffle()
	for i in 1 + int(game.chapter >= 3):
		Affixes.apply(e, pool[i])
	e.stand()      # the size may have changed
	game.enter(e)
	return e


func lucky_chance() -> float:
	return Db.LUCKY.chance * (1.0 + game.build.stat("luck"))


## Everything one of them needs, apart from what is only seen in the menus.
static func lucky_pictures(kind: String) -> Array:
	var out := ["foes/lucky/" + kind, "pickups/crystal_" + kind]
	for part: String in ["greet", "rest", "hurt", "leave", "down", "burst", "circle", "pillar", "smoke", "vortex", "jackpot", "ring", "remains", "soul", "charm", "print"]:
		if Art.has("lucky/%s/%s" % [kind, part]):
			out.append("lucky/%s/%s" % [kind, part])
	return out


## A lucky monster turns up in plain sight, a good run away from the hero.
func spawn_lucky(kind: String) -> Enemy:
	var data: Dictionary = Db.LUCKY_KINDS[kind]
	var e := game.take_enemy()
	e.setup(kind, data, Enemy.Rank.NORMAL, 1.0, "foes/lucky/" + kind)
	var from := randf() * TAU
	for i in 8:
		e.position = game.arena.push_out(game.arena.clamp_inside(game.player.position + Vector2(310, 0).rotated(from + TAU * i / 8.0)), e.radius)
		if e.position.distance_to(game.player.position) > 260.0:
			break
	e.max_hp = data.hp * _toughness()
	e.hp = e.max_hp
	e.left = Db.LUCKY.stay
	e.state_time = 0.0
	e.shot_cd = 0.0
	e.lunge_dir = game.player.position.direction_to(e.position)
	e.act("greet")
	game.enter(e)
	game.announce_lucky(e)
	return e


func spawn_miniboss(id: String) -> Enemy:
	var data: Dictionary = Db.MINIBOSSES[id]
	var e := game.take_enemy()
	e.setup(id, data, Enemy.Rank.MINIBOSS, 1.0, "foes/mini/" + id)
	e.position = game.arena.clamp_inside(game.player.position + Vector2(0, -520).rotated(randf_range(-0.5, 0.5)))
	e.max_hp = data.hp * _toughness()
	e.hp = e.max_hp
	e.damage = data.dmg * Db.CHAPTERS[game.chapter].dmg
	e.xp = 40 + game.chapter * 12
	e.brain = BossBrain.new(game, e, data)
	game.enter(e)
	game.announce_miniboss(e)
	return e


func spawn_boss() -> Enemy:
	var data: Dictionary = Db.BOSSES[game.chapter]
	var e := game.take_enemy()
	e.setup("boss%d" % game.chapter, data, Enemy.Rank.BOSS, 1.0, "foes/boss/ch%d" % game.chapter)
	e.position = game.arena.clamp_inside(game.player.position + Vector2(0, -430))
	e.max_hp = data.hp * Db.CHAPTERS[game.chapter].hp
	e.hp = e.max_hp
	e.damage = data.dmg * Db.CHAPTERS[game.chapter].dmg * 0.8
	e.xp = 0
	e.brain = BossBrain.new(game, e, data)
	game.enter(e)
	game.announce_boss(e)
	return e


## A sudden pack from one side, or a ring closing in.
func _swarm() -> void:
	var kind := pick_kind()
	var n := 12 + game.chapter * 3
	if randf() < 0.5:
		var r := game.view_rect(60.0).size.length() * 0.5
		for i in n:
			var p := game.player.position + Vector2.from_angle(TAU * i / n) * r
			if Rect2(Vector2.ZERO, Db.MAP_SIZE).has_point(p):
				spawn(kind, p, 0.95, 0.8)
	else:
		var from := edge_point()
		for i in n:
			spawn(kind, from + Vector2(randf_range(-150, 150), randf_range(-150, 150)), 0.95, 0.8)
