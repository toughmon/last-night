class_name Affixes
extends RefCounted
## The twelve elite traits. Elites are told apart by size and an icon over their
## health bar, never by an aura.


static func apply(e: Enemy, id: String) -> void:
	e.affixes.append(id)
	match id:
		"swift":
			e.speed *= 1.55
		"armored":
			e.armor = minf(0.8, e.armor + 0.45)
		"giant":
			e._size *= 1.35
			e.radius *= 1.3
			e.max_hp *= 1.7
			e.hp = e.max_hp
			e.damage *= 1.2


static func tick(e: Enemy, dt: float, game: Game) -> void:
	e.affix_cd -= dt
	if e.affixes.has("regen") and e.hp < e.max_hp:
		e.hp = minf(e.max_hp, e.hp + e.max_hp * 0.025 * dt)
	if e.affix_cd > 0.0:
		return
	e.affix_cd = 3.4
	var target := game.player.position
	for id: String in e.affixes:
		match id:
			"poison":
				game.zones.hostile(e.position, 74.0, e.damage * 0.35, 4.0, "poison")
			"frost":
				game.telegraphs.add("circle", target, 0.0, Vector2(170, 170), 0.95, e.damage * 0.6, {chill = 1.6, fx = "frost"})
			"lightning":
				game.telegraphs.add("circle", target, 0.0, Vector2(120, 120), 0.75, e.damage, {fx = "bolt"})
			"summoner":
				for i in 3:
					game.spawner.spawn_near(game.spawner.common_kind(), e.position, 70.0)
				game.fx.burst("soul", e.position - Vector2(0, 40), 0.5, Color(0.8, 0.6, 1.0))


## Reaction when the elite is struck. Returns the damage actually dealt.
static func on_hit(e: Enemy, amount: float, game: Game) -> float:
	if e.affixes.has("reflect") and randf() < 0.12:
		game.shots.enemy_shot("mirror", e.position - Vector2(0, e.radius), game.player.position, e.damage * 0.5)
	return amount


static func on_death(e: Enemy, game: Game) -> void:
	if e.affixes.has("explosive"):
		game.telegraphs.add("circle", e.position, 0.0, Vector2(280, 280), 0.8, e.damage * 1.4, {fx = "blast"})
	if e.affixes.has("split"):
		for i in 4:
			game.spawner.spawn_near(e.kind, e.position, 55.0)
