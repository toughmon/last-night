class_name Pickups
extends Node2D
## Experience gems, coins and field items.

const MAX_GEMS := 160
const MAX_COINS := 50

var game: Game
var _live: Array = []
var _gems := 0
var _coins := 0


func gem(at: Vector2, xp: int) -> void:
	if _gems >= MAX_GEMS:
		# too many on the floor: fatten an existing gem instead
		for i in 12:
			var p: Dictionary = _live[randi() % _live.size()]
			if p.xp > 0:
				p.xp += xp
				p.node.texture = Art.tex("pickups/gem_large")
				p.node.scale = Vector2.ONE * minf(0.32, 0.17 + p.xp * 0.004)
				p.size = p.node.scale
				return
	_gems += 1
	_put("gem_large" if xp >= 3 else "gem_small", at, xp)


func drop(id: String, at: Vector2) -> void:
	_put(id, at, 0)


## `from`: thrown out of there, in an arc.
func coin(at: Vector2, worth: int, from := Vector2.INF) -> void:
	if _coins >= MAX_COINS:
		for p: Dictionary in _live:
			if p.gold > 0 and not p.pull:
				p.gold += worth
				return
	_coins += 1
	_put("coins", at, 0, worth)
	if from != Vector2.INF:
		_live[-1].from = from
		_live[-1].node.position = from


func _put(id: String, at: Vector2, xp: int, worth := 0) -> void:
	var s := Sprite2D.new()
	s.texture = Art.tex("pickups/" + id)
	if id.begins_with("chest"):
		at = game.arena.push_out(at, Db.PLAYER.radius)     # the way on depends on it: never inside a tomb
	at = game.arena.clamp_inside(at)
	s.position = at
	s.scale = Vector2.ONE * float(Db.PICKUPS[id].scale) * (0.72 if id == "gem_large" and xp < 8 else 1.0) * (0.58 if worth > 0 else 1.0)
	if id == "coins":
		s.modulate = Color(1.45, 1.3, 0.95)      # old gold drowns on warm floors
	add_child(s)
	_live.append({id = id, node = s, xp = xp, gold = worth, base = at, size = s.scale, t = randf() * 6.0, born = 0.0, pull = false, speed = 0.0, chest = id.begins_with("chest"), from = Vector2.INF})


## `everything`: field items too. Chests always wait to be walked to.
func vacuum(everything := false) -> void:
	for p: Dictionary in _live:
		if p.xp > 0 or p.id == "coins" or (everything and not p.chest):
			p.pull = true


func tick(dt: float) -> void:
	var at := game.player.position - Vector2(0, 30)
	var reach := game.player.pickup_radius()
	var reach2 := reach * reach
	for i in range(_live.size() - 1, -1, -1):
		var p: Dictionary = _live[i]
		var s: Sprite2D = p.node
		p.t += dt
		p.born += dt
		if p.pull:
			p.speed = minf(1500.0, p.speed + 2100.0 * dt)
			p.base = p.base.move_toward(at, p.speed * dt)
			s.position = p.base
			if p.base.distance_squared_to(at) < 500.0:
				_take(i)
			continue
		if p.from != Vector2.INF:
			var k: float = p.born / 0.45
			s.position = p.from.lerp(p.base, k) - Vector2(0, sin(k * PI) * 64.0)
			s.scale = p.size * (0.6 + 0.4 * k)
			if k >= 1.0:
				p.from = Vector2.INF
			continue
		var d2: float = p.base.distance_squared_to(at)
		if p.born > 0.25 and (d2 < reach2 if not p.chest else d2 < 3600.0):
			p.pull = true
			p.speed = -260.0 if p.xp > 0 else 200.0   # a small hop away first
		var pop := minf(1.0, p.born * 5.0)      # at once for what was thrown
		s.position = p.base - Vector2(0, sin(p.t * 3.0) * 3.0 + sin(pop * PI) * 26.0)
		s.scale = p.size * (0.4 + 0.6 * pop)


func _take(i: int) -> void:
	var p: Dictionary = _live[i]
	p.node.queue_free()
	_live.remove_at(i)
	if p.xp > 0:
		_gems -= 1
		game.gain_xp(p.xp)
	elif p.gold > 0:
		_coins -= 1
		game.gain_gold(p.gold)
		Sfx.play("coin", game.player.position)
	else:
		game.collect(p.id, game.player.position)


func has_chest() -> bool:
	return _live.any(func(p: Dictionary) -> bool: return p.chest)


func chest_position() -> Vector2:
	for p: Dictionary in _live:
		if p.chest:
			return p.base
	return Vector2.INF


## Closest thing worth walking to; used by the autopilot.
func nearest(at: Vector2, items_only := false) -> Vector2:
	var best := Vector2.INF
	var best_d := INF
	for p: Dictionary in _live:
		if items_only and p.xp > 0:
			continue
		var d: float = p.base.distance_squared_to(at)
		if d < best_d:
			best_d = d
			best = p.base
	return best


func clear() -> void:
	for p: Dictionary in _live:
		p.node.queue_free()
	_live.clear()
	_gems = 0
	_coins = 0


## Gold still on its way to the hero when the last night ends.
func loose_gold() -> float:
	var sum := 0.0
	for p: Dictionary in _live:
		if p.id == "coins":
			sum += p.gold if p.gold > 0 else Db.GOLD.pile * game.coin_worth()
	return sum


func count() -> int:
	return _live.size()
