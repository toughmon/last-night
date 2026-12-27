class_name Arsenal
extends Node2D
## The hero's own blow with the mace, which is always there, and every weapon
## picked up on the way. One function per weapon; numbers come from Db.WEAPONS,
## indexed by level.

## Spells that make the lantern flare before they fly, and their light.
const LIT := {fireball = Color(1.0, 0.56, 0.2), meteor = Color(1.0, 0.42, 0.16), chain = Color(0.5, 0.72, 1.0), frost = Color(0.6, 0.86, 1.0)}

var game: Game
var _cd: Dictionary = {}
var _aura: Sprite2D
var _aura_spin := 0.0
var _shields: Array = []
var _shield_angle := 0.0
var _shield_hits: Dictionary = {}
var _rings: Array = []
var _heart: Sprite2D
var _beat := 0.0
var _add := CanvasItemMaterial.new()
var _whip_turn := 0.0
var _flared := -9.0            ## when the lantern last lit up
var armed := true              ## the hero strikes on their own; tests switch it off
var _blow_cd := 0.35
var _drawn := 0.0              ## until the mace falls


func _ready() -> void:
	_add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD


func tick(dt: float) -> void:
	var haste := 1.0 - minf(0.6, game.build.stat("haste"))
	for id: String in game.build.weapons:
		_cd[id] = _cd.get(id, 0.35) - dt
		if _cd[id] <= 0.0:
			var i: int = game.build.weapons[id] - 1
			var wait: float = call("_" + id, i)
			_cd[id] = wait * (haste if wait > 0.12 else 1.0)
	_tick_melee(dt, haste)
	_flare()
	_tick_aura(dt)
	_tick_shields(dt)
	_tick_rings(dt)
	_tick_heart(dt)


func _n(id: String, field: String, i: int) -> float:
	return float(Db.WEAPONS[id][field][i])


func _dmg(id: String, i: int) -> float:
	return _n(id, "dmg", i) * (1.0 + game.build.stat("might"))


func _hand() -> Vector2:
	return game.player.position - Vector2(0, 42)


## Nearest foe, except that a lucky monster goes first once it is well in reach.
func _aim(reach: float) -> Enemy:
	var prey := game.lucky
	if prey != null and prey.alive and prey.position.distance_to(game.player.position) < reach * 0.85:
		return prey
	return game.grid.nearest(game.player.position, reach)


## The lantern lights up a moment before the next spell, but not at every one.
func _flare() -> void:
	if game.clock - _flared < 0.75:
		return
	for id: String in LIT:
		if game.build.weapons.has(id) and _cd[id] < HeroRig.FLARE:
			if _aim(520.0) != null:
				_flared = game.clock
				game.player.rig.flare(LIT[id])
			return


# ------------------------------------------------------------- the hero's blow
## Takes no weapon slot and grows with the hero's level.
func melee_reach() -> float:
	return minf(Db.MELEE.reach + Db.MELEE.reach_up * (game.level - 1), Db.MELEE.reach_max)


func melee_damage() -> float:
	return (Db.MELEE.dmg + Db.MELEE.dmg_up * (game.level - 1)) * (1.0 + game.build.stat("might"))


func _tick_melee(dt: float, haste: float) -> void:
	if not armed:
		return
	if _drawn > 0.0:
		_drawn -= dt
		if _drawn <= 0.0:
			_blow()
			_blow_cd = Db.MELEE.cd * haste - HeroRig.WINDUP
		return
	_blow_cd -= dt
	if _blow_cd <= 0.0:
		var foe := _aim(melee_reach() * 1.1)
		if foe != null:
			_drawn = HeroRig.WINDUP
			game.player.wind_up(foe.position - game.player.position)


func _blow() -> void:
	var at := game.player.position
	var reach := melee_reach()
	var foe := _aim(reach * 1.4)
	var dir := (foe.position - at).normalized() if foe != null else Vector2(game.player.facing, 0)
	for e: Enemy in game.grid.in_circle(at, reach):
		if e.position.distance_to(at) < 34.0 or absf(dir.angle_to(e.position - at)) < Db.MELEE.arc:
			game.strike(e, melee_damage(), "melee", at, Db.MELEE.knock)
	var trail: Color = Db.SKINS[game.player.skin].trail
	trail.a = 0.9
	game.fx.burst("slash_white", _hand() + dir * reach * 0.22, reach * 2.0 / 262.0 * 0.92, trail, 0.24, {rot = dir.angle() + PI - 0.5, spin = 5.5, grow = 0.12, squash = 0.9})
	game.player.swing(dir)
	Sfx.play("swing", at)


# ------------------------------------------------------------------- fireball
func _fireball(i: int) -> float:
	var foe := _aim(600.0)
	if foe == null:
		return 0.1
	var evolved := i == Db.WEAPON_EVOLVED - 1
	var from := _hand()
	var dir := (foe.position - Vector2(0, foe.radius * 0.6) - from).normalized()
	var n := int(_n("fireball", "count", i))
	for k in n:
		game.shots.fire("fireball", "spells/fireskull_" if evolved else "spells/fireball_", from, dir.rotated((k - (n - 1) * 0.5) * 0.34) * (520.0 if evolved else 600.0),
			0.60 if evolved else 0.58 + i * 0.02, 30.0 if evolved else 17.0, 0.0,
			{frames = 4, life = 1.05, on_hit = _explode.bind("fireball", _n("fireball", "area", i), _dmg("fireball", i), 2.4 if evolved else 0.0)})
	game.player.throw(dir)
	Sfx.play("fireball", from)
	return _n("fireball", "cd", i)


## Fire bursts at `at`; with `burn` seconds the ground keeps burning.
func _explode(at: Vector2, weapon: String, area: float, damage: float, burn: float) -> void:
	for e: Enemy in game.grid.in_circle(at, area):
		game.strike(e, damage, weapon, at, 120.0)
	game.fx.burst("", at, area * 2.0 / 190.0, Color.WHITE if area < 120.0 else Color(1, 1, 1, 0.82), 0.40, {key = "spells/blast_", frames = 7, rot = randf() * TAU, grow = 0.0, hold = 0.8, must = area > 120.0})
	if burn > 0.0:
		game.zones.burn(at, area * 0.8, damage * 0.16, burn, weapon)
	Sfx.play("burst" if area < 90.0 else "explode", at)


# ------------------------------------------------------------ chain lightning
func _chain(i: int) -> float:
	var near := game.grid.nearest(game.player.position, 480.0)
	if near == null:
		return 0.12
	var evolved := i == Db.WEAPON_EVOLVED - 1
	var struck: Dictionary = {}
	for k in int(_n("chain", "count", i)):
		var from := _hand()
		var foe := game.grid.nearest(game.player.position, 480.0, struck)
		var damage := _dmg("chain", i)
		for jump in int(_n("chain", "jumps", i)):
			if foe == null:
				break
			struck[foe.uid] = true
			var at := foe.position - Vector2(0, foe.radius * 0.8)
			game.fx.arc(from, at, 1.25 if evolved else 1.0)
			game.strike(foe, damage, "chain", from, 30.0)
			if evolved and foe.rank < Enemy.Rank.MINIBOSS:
				foe.stun = maxf(foe.stun, 0.35)
			damage *= 0.92
			from = at
			foe = game.grid.nearest(foe.position, _n("chain", "area", i), struck)
	game.player.throw(near.position - game.player.position)
	Sfx.play("zap", _hand())
	return _n("chain", "cd", i)


# --------------------------------------------------------------- frost shards
func _frost(i: int) -> float:
	var foe := _aim(560.0)
	if foe == null:
		return 0.12
	var evolved := i == Db.WEAPON_EVOLVED - 1
	var from := _hand()
	var dir := (foe.position - Vector2(0, foe.radius * 0.6) - from).normalized()
	var n := int(_n("frost", "count", i))
	for k in n:
		var d := dir.rotated(TAU * k / n if evolved else (k - (n - 1) * 0.5) * 0.17)
		game.shots.fire("frost", "spells/shard", from, d * (720.0 if evolved else 780.0), 0.44 if evolved else 0.34, 20.0 if evolved else 15.0, _dmg("frost", i),
			{pierce = int(_n("frost", "pierce", i)), life = 0.62 if evolved else 0.72, knock = 35.0, slow = 1.6, freeze = 0.7 if evolved else 0.0})
	if evolved:
		game.fx.burst("", game.player.position + Vector2(0, 4), 0.55, Color(0.75, 0.9, 1.0, 0.8), 0.4, {key = "effects/shock_ring", floor = true, grow = 1.4})
	game.player.throw(dir)
	Sfx.play("shard", from)
	return _n("frost", "cd", i)


# -------------------------------------------------------------------- meteors
func _meteor(i: int) -> float:
	var pool := _spread_targets(14, 430.0)
	if pool.is_empty():
		return 0.2
	var area := _n("meteor", "area", i)
	# the thickest part of the horde first
	var crowd := func(e: Enemy) -> int: return game.grid.in_circle(e.position, area).size() + (6 if e.rank >= Enemy.Rank.MINIBOSS else 0)
	var spots: Array = pool.map(func(e: Enemy) -> Array: return [crowd.call(e), e.position + e.knock * 0.1])
	spots.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var hit: Array = []
	for spot: Array in spots:
		if hit.size() < int(_n("meteor", "count", i)) and hit.all(func(at: Vector2) -> bool: return at.distance_to(spot[1]) > area * 0.8):
			hit.append(spot[1])
	for k in hit.size():
		var to: Vector2 = game.arena.clamp_inside(hit[k])
		var from := to + Vector2(300, -760)
		var fall := 0.62 + k * 0.13
		var land := func() -> void:
			_explode(to, "meteor", area, _dmg("meteor", i), _n("meteor", "time", i))
			game.fx.burst("shock_ring", to, area * 2.0 / 262.0, Color(1.0, 0.86, 0.76, 0.9), 0.6, {floor = true, grow = 0.25, hold = 0.5})
			game.shake(4.0)
		game.shots.fire("meteor", "spells/meteor_", from, (to - from).normalized(), 0.5 + area * 0.0014, 0.0, 0.0, {mode = Shots.Mode.LOB, frames = 4, to = to, life = fall, on_land = land})
		game.fx.burst("", to, area * 1.5 / 293.0, Color(0.1, 0.05, 0.05, 0.6), fall, {key = "decals/scorch", floor = true, grow = 0.3, hold = 0.9})
	game.player.throw(hit[0] - game.player.position)
	Sfx.play("meteor", hit[0])
	return _n("meteor", "cd", i)


# ----------------------------------------------------------------------- crow
func _crow(i: int) -> float:
	if _aim(640.0) == null:
		return 0.15
	var evolved := i == Db.WEAPON_EVOLVED - 1
	var skin: Dictionary = Db.SKINS[game.player.skin]
	var key := "hero/eclipse/crow_dive" if game.player.skin == "eclipse" else "weapons/crow_evolved"
	var from := game.player.position + game.player.crow.position
	for k in int(_n("crow", "count", i)):
		var out := Vector2.from_angle(randf() * TAU)
		game.shots.fire("crow", key, from, out * (560.0 if not evolved else 700.0), 0.17 if not evolved else 0.3, 20.0 if not evolved else 42.0, _dmg("crow", i),
			{mode = Shots.Mode.HOMING, pierce = int(_n("crow", "pierce", i)), life = 1.5 if not evolved else 1.9, knock = 50.0, aim = -0.35,
			color = skin.crow_tint, hit_gap = 0.4, trail = Color(0.45, 0.32, 0.72, 0.5) if evolved else Color(0, 0, 0, 0)})
	Sfx.play("crow", from)
	return _n("crow", "cd", i)


# -------------------------------------------------------------- blessed lantern
func _lantern(i: int) -> float:
	var evolved := i == Db.WEAPON_EVOLVED - 1
	for e: Enemy in game.grid.in_circle(game.player.position, _n("lantern", "area", i)):
		game.strike(e, _dmg("lantern", i), "lantern", game.player.position, 22.0, true)
		if evolved:
			e.slow = 0.6
			e.slow_mul = 0.62
	return _n("lantern", "cd", i)


func _tick_aura(dt: float) -> void:
	if not game.build.weapons.has("lantern"):
		return
	if _aura == null:
		_aura = Sprite2D.new()
		_aura.texture = Art.tex("effects/holy_light")
		_aura.material = _add
		game.decal_layer.add_child(_aura)
	var i: int = game.build.weapons.lantern - 1
	_aura_spin += dt * 0.25
	_aura.position = game.player.position
	_aura.rotation = _aura_spin
	# the ring drawn in the picture lies 96 px from its centre
	_aura.scale = Vector2.ONE * _n("lantern", "area", i) / 96.0 * (1.0 + sin(game.clock * 3.0) * 0.015)
	_aura.modulate = Color(1.0, 0.86, 0.62, 0.30 if i < 6 else 0.34)


# ----------------------------------------------------------------- blood phial
func _blood(i: int) -> float:
	var area := _n("blood", "area", i)
	var leech := _n("blood", "leech", i)
	if i == Db.WEAPON_EVOLVED - 1:
		var at := game.player.position
		var fed := 0.0
		for e: Enemy in game.grid.in_circle(at, area):
			game.strike(e, _dmg("blood", i), "blood", at, -40.0)
			fed += leech
		game.player.heal(minf(fed, 7.0))
		_beat = 1.0
		game.fx.burst("blood_hit", at - Vector2(0, 20), area * 2.1 / 264.0, Color(1.2, 0.7, 0.7, 0.75), 0.4, {floor = true, grow = 0.15, rot = randf() * TAU})
		Sfx.play("heart", at)
		return _n("blood", "cd", i)
	var foes := _spread_targets(int(_n("blood", "count", i)), 430.0)
	if foes.is_empty():
		return 0.2
	for foe: Enemy in foes:
		var to := foe.position + foe.knock * 0.1
		game.shots.fire("blood", "weapons/blood_1", _hand(), Vector2.RIGHT, 0.21, 0.0, 0.0, {mode = Shots.Mode.LOB, to = to, arc = 95.0, life = 0.42, spin = 9.0,
			on_land = _blood_burst.bind(to, area, _dmg("blood", i), leech)})
	game.player.throw(foes[0].position - game.player.position)
	Sfx.play("throw", _hand())
	return _n("blood", "cd", i)


func _blood_burst(at: Vector2, area: float, damage: float, leech: float) -> void:
	var fed := 0.0
	for e: Enemy in game.grid.in_circle(at, area):
		game.strike(e, damage, "blood", at, 90.0)
		fed += leech
	game.player.heal(minf(fed, 4.0))
	game.fx.burst("blood_hit", at, area * 2.5 / 264.0, Color(1.25, 0.8, 0.8), 0.32, {rot = randf() * TAU})
	game.fx.burst("", at, area * 1.5 / 293.0, Color(1, 1, 1, 0.75), 1.1, {key = "decals/blood_pool", floor = true, grow = 0.1, rot = randf() * TAU, hold = 0.4})
	Sfx.play("glass", at)


func _tick_heart(dt: float) -> void:
	if game.build.weapons.get("blood", 0) < Db.WEAPON_EVOLVED:
		return
	if _heart == null:
		_heart = Sprite2D.new()
		_heart.texture = Art.tex("weapons/blood_evolved")
		add_child(_heart)
	_beat = maxf(0.0, _beat - dt * 3.0)
	_heart.position = _heart.position.lerp(game.player.position + Vector2(46.0 * game.player.facing, -118.0 + sin(game.clock * 2.0) * 5.0), minf(1.0, dt * 6.0))
	_heart.scale = Vector2.ONE * 0.24 * (1.0 + _beat * 0.28)


# ------------------------------------------------------------------ thorn whip
func _whip(i: int) -> float:
	var length := _n("whip", "area", i)
	var foe := _aim(length * 1.1)
	if foe == null:
		return 0.1
	var at := game.player.position
	var n := int(_n("whip", "count", i))
	var dirs: Array = [(foe.position - at).normalized()]
	if n == 2:
		dirs.append(-dirs[0])
	elif n > 2:
		dirs.clear()
		_whip_turn += 0.45
		for k in n:
			dirs.append(Vector2.from_angle(_whip_turn + TAU * k / n))
	var seen: Dictionary = {}
	for dir: Vector2 in dirs:
		game.fx.lash(_hand() + Vector2(0, 14), dir, length, 40.0, Color(0.42, 0.18, 0.16) if i < 6 else Color(0.55, 0.12, 0.14))
		for e: Enemy in game.grid.in_circle(at + dir * length * 0.5, length * 0.5 + 20.0):
			var d := e.position - at
			var along := d.dot(dir)
			if along > -e.radius and along < length + e.radius and absf(d.dot(dir.orthogonal())) < 40.0 + e.radius and not seen.has(e.uid):
				seen[e.uid] = true
				game.strike(e, _dmg("whip", i), "whip", at, 130.0)
	game.player.throw(dirs[0])
	Sfx.play("whip", at)
	return _n("whip", "cd", i)


# ---------------------------------------------------------------- moon scythe
func _scythe(i: int) -> float:
	var foe := _aim(560.0)
	if foe == null:
		return 0.15
	var evolved := i == Db.WEAPON_EVOLVED - 1
	var size := _n("scythe", "area", i)
	var key := "weapons/scythe_1"
	if evolved:
		key = "hero/eclipse/scythe" if game.player.skin == "eclipse" else "weapons/scythe_evolved"
	var n := int(_n("scythe", "count", i))
	var a := (foe.position - game.player.position).angle()
	for k in n:
		game.shots.fire("scythe", key, _hand(), Vector2.from_angle(a + TAU * k / n) * (640.0 if not evolved else 700.0), size * 2.0 / 195.0 if not evolved else size * 2.0 / 285.0, size, _dmg("scythe", i),
			{mode = Shots.Mode.RETURN, pierce = 999, spin = 17.0, life = 1.7 if not evolved else 2.4, knock = 45.0, hit_gap = 0.32})
	game.player.throw(foe.position - game.player.position)
	Sfx.play("scythe", _hand())
	return _n("scythe", "cd", i)


# ------------------------------------------------------------- silver crossbow
func _crossbow(i: int) -> float:
	var foe := _aim(680.0)
	if foe == null:
		return 0.12
	var from := _hand()
	var dir := (foe.position - Vector2(0, foe.radius * 0.6) - from).normalized()
	if i == Db.WEAPON_EVOLVED - 1:
		game.shots.fire("crossbow", "effects/silver_bolt", from, dir * 1250.0, 0.62, 44.0, _dmg("crossbow", i), {aim = 0.72, pierce = 999, life = 1.0, knock = 240.0, color = Color(1.05, 1.1, 1.25)})
		game.fx.burst("", from + dir * 26.0, 0.24, Color.WHITE, 0.3, {key = "weapons/crossbow_evolved", rot = dir.angle() + 0.58, grow = 0.0, hold = 0.6})
		game.shake(2.5)
		Sfx.play("ballista", from)
	else:
		var n := int(_n("crossbow", "count", i))
		for k in n:
			var d := dir.rotated((k - (n - 1) * 0.5) * 0.2)
			game.shots.fire("crossbow", "effects/silver_bolt", from, d * 940.0, 0.2, 15.0, _dmg("crossbow", i), {aim = 0.72, pierce = int(_n("crossbow", "pierce", i)), life = 0.9, knock = 70.0})
		Sfx.play("bolt", from)
	game.player.throw(dir)
	return _n("crossbow", "cd", i)


# ----------------------------------------------------------------- holy water
func _holywater(i: int) -> float:
	var evolved := i == Db.WEAPON_EVOLVED - 1
	var foes := _spread_targets(int(_n("holywater", "count", i)), 400.0)
	if foes.is_empty():
		return 0.25
	for foe: Enemy in foes:
		var to := game.arena.clamp_inside(foe.position)
		var land := func() -> void:
			game.zones.holy(to, _n("holywater", "area", i), _dmg("holywater", i), _n("holywater", "time", i), evolved)
			game.fx.burst("water_splash", to - Vector2(0, 30), _n("holywater", "area", i) / 190.0, Color(1.1, 1.15, 1.2), 0.35)
			Sfx.play("splash", to)
		game.shots.fire("holywater", "weapons/holywater_1" if not evolved else "weapons/holywater_evolved", _hand(), Vector2.RIGHT, 0.2, 0.0, 0.0, {mode = Shots.Mode.LOB, to = to, arc = 130.0, life = 0.5, spin = 8.0 if not evolved else 1.0, on_land = land})
	game.player.throw(foes[0].position - game.player.position)
	Sfx.play("throw", _hand())
	return _n("holywater", "cd", i)


# ----------------------------------------------------------------- bone spear
func _spear(i: int) -> float:
	var at := game.player.position
	var foe := _aim(620.0)
	if foe == null:
		return 0.12
	# prefer whatever stands ahead of the hero over what chases from behind
	for e: Enemy in game.grid.in_circle(at + game.player.heading * 230.0, 210.0):
		if absf(game.player.heading.angle_to(e.position - at)) < 0.7:
			foe = e
			break
	var from := _hand()
	var dir := (foe.position - at).normalized()
	if i == Db.WEAPON_EVOLVED - 1:
		game.shots.fire("spear", "weapons/spear_evolved", from, dir * 860.0, 0.62, _n("spear", "area", i), _dmg("spear", i), {aim = 0.727, pierce = 999, life = 1.15, knock = 300.0})
		game.fx.burst("bone_burst", from + dir * 60.0, 0.4, Color(1, 1, 1, 0.8), 0.3, {rot = dir.angle() + 0.727})
		game.shake(2.5)
		Sfx.play("ballista", from)
	else:
		for k in int(_n("spear", "count", i)):
			var d := dir if k == 0 else -dir
			game.shots.fire("spear", "weapons/spear_1", from, d * 860.0, 0.42, _n("spear", "area", i), _dmg("spear", i), {aim = 0.98, pierce = 999, life = 0.85, knock = 110.0})
		Sfx.play("spear", from)
	game.player.throw(dir)
	return _n("spear", "cd", i)


# --------------------------------------------------------------- lightning rune
func _rune(i: int) -> float:
	var foes := _spread_targets(int(_n("rune", "count", i)), 620.0)
	if foes.is_empty():
		return 0.2
	var evolved := i == Db.WEAPON_EVOLVED - 1
	var area := _n("rune", "area", i)
	for foe: Enemy in foes:
		var at := foe.position
		game.fx.lightning(at, 0.5 if not evolved else 0.8, Color.WHITE)
		for e: Enemy in game.grid.in_circle(at, area):
			game.strike(e, _dmg("rune", i), "rune", at, 40.0)
			if evolved:
				e.stun = maxf(e.stun, 0.25 if e.rank == Enemy.Rank.NORMAL else 0.0)
	if evolved:
		game.fx.burst("", game.player.position - Vector2(0, 150), 0.24, Color(1, 1, 1, 0.9), 0.4, {key = "weapons/rune_evolved", grow = 0.1})
	return _n("rune", "cd", i)


## Random enemies in reach, preferring different ones.
func _spread_targets(count: int, reach: float) -> Array:
	var pool := game.grid.in_circle(game.player.position, reach)
	var out: Array = []
	for k in mini(count, pool.size()):
		var j := randi_range(k, pool.size() - 1)
		out.append(pool[j])
		pool[j] = pool[k]
	return out


# ---------------------------------------------------------------- skull shield
func _shield(_i: int) -> float:
	return 0.5   # works continuously, see _tick_shields


func _tick_shields(dt: float) -> void:
	if not game.build.weapons.has("shield"):
		return
	var i: int = game.build.weapons.shield - 1
	var evolved := i == Db.WEAPON_EVOLVED - 1
	var n := int(_n("shield", "count", i))
	while _shields.size() < n:
		var s := Sprite2D.new()
		s.material = game.actor_material
		game.actors.add_child(s)
		_shields.append(s)
	var orbit := _n("shield", "area", i)
	_shield_angle += dt * (2.5 if not evolved else 3.3)
	var gap := _n("shield", "cd", i)
	for k in _shields.size():
		var s: Sprite2D = _shields[k]
		s.texture = Art.tex("weapons/shield_1" if not evolved else "weapons/shield_evolved")
		s.scale = Vector2.ONE * (0.25 if not evolved else 0.27)
		s.offset = Vector2(0, -90)
		var a := _shield_angle + TAU * k / _shields.size()
		s.position = game.player.position + Vector2(cos(a) * orbit, sin(a) * orbit * 0.86)
		for e: Enemy in game.grid.in_circle(s.position, 26.0 if not evolved else 36.0):
			if game.clock - _shield_hits.get(e.uid, -9.0) >= gap:
				_shield_hits[e.uid] = game.clock
				game.strike(e, _dmg("shield", i), "shield", game.player.position, 230.0 if not evolved else 340.0)
	if _shield_hits.size() > 400:
		_shield_hits.clear()


## Does a shield stand where this enemy bullet is?
func blocks(at: Vector2) -> bool:
	for s: Sprite2D in _shields:
		if at.distance_squared_to(s.position - Vector2(0, 22)) < 900.0:
			return true
	return false


# ----------------------------------------------------------------- grave bell
func _bell(i: int) -> float:
	if _aim(_n("bell", "area", i) * 1.2) == null:
		return 0.15
	var n := int(_n("bell", "count", i))
	for k in n:
		var s := Sprite2D.new()
		s.texture = Art.tex("effects/bell_wave")
		s.material = _add
		s.visible = false
		game.decal_layer.add_child(s)
		_rings.append({node = s, t = -0.28 * k, at = game.player.position, max = _n("bell", "area", i), damage = _dmg("bell", i) * (1.0 if k == 0 else 0.6), stun = _n("bell", "stun", i), hits = {}})
	game.fx.burst("", game.player.position - Vector2(0, 140), 0.26, Color.WHITE, 0.55, {key = "weapons/bell_1" if i < 6 else "weapons/bell_evolved", spin = 0.9, rot = -0.25, grow = 0.05, hold = 0.6})
	Sfx.play("bell", game.player.position)
	return _n("bell", "cd", i)


func _tick_rings(dt: float) -> void:
	for j in range(_rings.size() - 1, -1, -1):
		var r: Dictionary = _rings[j]
		r.t += dt
		if r.t < 0.0:
			continue
		var k: float = r.t / 0.5
		if k >= 1.0:
			r.node.queue_free()
			_rings.remove_at(j)
			continue
		var reach: float = r.max * (1.0 - (1.0 - k) * (1.0 - k))
		r.node.visible = true
		r.node.position = r.at
		r.node.scale = Vector2.ONE * reach / 178.0
		r.node.modulate.a = 0.95 * (1.0 - k * k)
		for e: Enemy in game.grid.in_circle(r.at, reach):
			if not r.hits.has(e.uid):
				r.hits[e.uid] = true
				game.strike(e, r.damage, "bell", r.at, 260.0)
				if r.stun > 0.0 and e.rank < Enemy.Rank.MINIBOSS:
					e.stun = maxf(e.stun, r.stun)


func clear_transients() -> void:
	for r: Dictionary in _rings:
		r.node.queue_free()
	_rings.clear()
	_shield_hits.clear()
