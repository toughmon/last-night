class_name Build
extends RefCounted
## The player's weapons and passives in one run, and the level-up choices.

var weapons: Dictionary = {}   ## id -> level (WEAPON_EVOLVED = final form)
var passives: Dictionary = {}  ## id -> level
var base: Dictionary = {}      ## stat -> bonus from permanent upgrades
var rng := RandomNumberGenerator.new()


func stat(name: String) -> float:
	var total: float = base.get(name, 0.0)
	for id: String in passives:
		if Db.PASSIVES[id].stat == name:
			total += Db.PASSIVES[id].per * passives[id]
	return total


func can_evolve(id: String) -> bool:
	return weapons.get(id, 0) == Db.WEAPON_MAX and passives.has(Db.WEAPONS[id].pair)


func evolvable() -> Array:
	return weapons.keys().filter(can_evolve)


static func is_close(id: String) -> bool:
	return Db.WEAPONS[id].get("close", false)


## How many weapons not yet owned are of the same kind, close or distant: the
## few close ones share as many cards as the many distant ones.
func _kin(id: String) -> int:
	var n := 0
	for other: String in Db.WEAPONS:
		n += int(is_close(other) == is_close(id) and not weapons.has(other))
	return n


## Up to `count` different offers: {kind, id, level}. An available evolution
## always takes the first card.
func roll(count: int) -> Array:
	var picks: Array = []
	for id: String in evolvable():
		if picks.size() < count:
			picks.append({kind = "evolve", id = id, level = Db.WEAPON_EVOLVED})
	var pool: Array = []
	var free := weapons.size() < Db.MAX_WEAPONS
	if free:
		# whoever lacks one of the two kinds always gets to see one
		for close: bool in [true, false]:
			if picks.size() < count and not weapons.keys().any(func(id: String) -> bool: return is_close(id) == close):
				var kin := Db.WEAPONS.keys().filter(func(id: String) -> bool: return is_close(id) == close)
				picks.append({kind = "weapon", id = kin[rng.randi() % kin.size()], level = 1})
	for id: String in Db.WEAPONS:
		if picks.any(func(p: Dictionary) -> bool: return p.id == id):
			continue
		var lv: int = weapons.get(id, 0)
		if lv > 0 and lv < Db.WEAPON_MAX:
			pool.append([{kind = "weapon", id = id, level = lv + 1}, 13.0])
		elif lv == 0 and free:
			pool.append([{kind = "weapon", id = id, level = 1}, (90.0 if weapons.size() < 3 else 58.0) * 0.5 / _kin(id)])
	for id: String in Db.PASSIVES:
		var lv: int = passives.get(id, 0)
		if lv > 0 and lv < Db.PASSIVE_MAX:
			pool.append([{kind = "passive", id = id, level = lv + 1}, 8.0])
		elif lv == 0 and passives.size() < Db.MAX_PASSIVES:
			# nudge towards the partner of a weapon already in hand
			var wanted := Db.partners_of(id).any(func(w: String) -> bool: return weapons.has(w))
			pool.append([{kind = "passive", id = id, level = 1}, 11.0 if wanted else 4.0])
	while picks.size() < count and not pool.is_empty():
		var total := 0.0
		for entry: Array in pool:
			total += entry[1]
		var at := rng.randf() * total
		for i in pool.size():
			at -= pool[i][1]
			if at <= 0.0 or i == pool.size() - 1:
				picks.append(pool[i][0])
				pool.remove_at(i)
				break
	if picks.is_empty():
		picks = [{kind = "heal", id = "chicken", level = 0}, {kind = "gold", id = "coins", level = 0}]
	return picks


func apply(choice: Dictionary) -> void:
	match choice.kind:
		"weapon", "evolve":
			weapons[choice.id] = choice.level
		"passive":
			passives[choice.id] = choice.level


## What a chest gives: an evolution if one is ready, otherwise plain upgrades of
## things already owned.
func open_chest(rolls: int) -> Array:
	var out: Array = []
	for i in rolls:
		var ready := evolvable()
		var pick: Dictionary = {}
		if not ready.is_empty():
			pick = {kind = "evolve", id = ready[0], level = Db.WEAPON_EVOLVED}
		else:
			var pool: Array = []
			for id: String in weapons:
				if weapons[id] < Db.WEAPON_MAX:
					pool.append({kind = "weapon", id = id, level = weapons[id] + 1})
			for id: String in passives:
				if passives[id] < Db.PASSIVE_MAX:
					pool.append({kind = "passive", id = id, level = passives[id] + 1})
			if pool.is_empty():
				out.append({kind = "gold", id = "coins", level = 0})
				continue
			pick = pool[rng.randi() % pool.size()]
		apply(pick)
		out.append(pick)
	return out
