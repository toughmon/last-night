extends Node
## Persistent profile: gold and upgrades, soul stones, unlocked skins, gacha
## pity and options.

signal changed

const PATH := "user://profile.json"

var stones: int = Db.GACHA.start_stones
var gold := 0
var upgrades: Dictionary = {}      ## id -> levels bought
var pity: int = Db.GACHA.pity     ## pulls left until a guaranteed legendary
var unlocked: Array = ["default"]
var skin: String = "default"
var best := {chapter = 0, time = 0.0, kills = 0, clears = 0}
var options := {bgm = 0.7, sfx = 0.8, shake = true, numbers = true, vibrate = true}

var path := PATH                  ## tests point this somewhere else


func _ready() -> void:
	# test runs must never touch the player's real profile
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--profile="):
			path = arg.trim_prefix("--profile=")
	load_profile()


func load_profile() -> void:
	if not FileAccess.file_exists(path):
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(data) != TYPE_DICTIONARY:
		push_warning("Profile is unreadable; keeping a copy and starting fresh.")
		DirAccess.copy_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(path + ".broken"))
		return
	stones = maxi(0, int(data.get("stones", stones)))
	gold = maxi(0, int(data.get("gold", 0)))
	upgrades = {}
	var bought: Variant = data.get("upgrades", {})
	if typeof(bought) == TYPE_DICTIONARY:
		for id: String in bought:
			if Db.UPGRADES.has(id) and int(bought[id]) > 0:
				upgrades[id] = mini(int(bought[id]), Db.UPGRADES[id].max)
	pity = clampi(int(data.get("pity", pity)), 1, Db.GACHA.pity)
	unlocked = ["default"]
	for id: String in data.get("unlocked", []):
		if Db.SKINS.has(id) and not unlocked.has(id):
			unlocked.append(id)
	skin = data.get("skin", "default")
	if not unlocked.has(skin):
		skin = "default"
	best.merge(data.get("best", {}), true)
	options.merge(data.get("options", {}), true)


func store() -> void:
	var data := {version = 1, gold = gold, upgrades = upgrades, stones = stones, pity = pity, unlocked = unlocked, skin = skin, best = best, options = options}
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_error("Cannot write profile: %s" % error_string(FileAccess.get_open_error()))
		return
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	# replace in one step so a crash cannot leave half a file
	DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(path))
	changed.emit()


func add_stones(amount: int) -> void:
	stones += amount
	store()


func owns(id: String) -> bool:
	return unlocked.has(id)


func select_skin(id: String) -> void:
	if owns(id):
		skin = id
		store()


func record_run(chapter: int, time: float, kills: int, cleared: bool) -> void:
	if chapter > int(best.chapter) or (chapter == int(best.chapter) and kills > int(best.kills)):
		best.chapter = chapter
		best.time = time
		best.kills = kills
	if cleared:
		best.clears = int(best.clears) + 1
	store()


# -------------------------------------------------------------------- upgrades
func upgrade_level(id: String) -> int:
	return upgrades.get(id, 0)


func can_buy_upgrade(id: String) -> bool:
	var level := upgrade_level(id)
	return level < Db.UPGRADES[id].max and gold >= Db.upgrade_cost(id, level)


func buy_upgrade(id: String) -> bool:
	if not can_buy_upgrade(id):
		return false
	gold -= Db.upgrade_cost(id, upgrade_level(id))
	upgrades[id] = upgrade_level(id) + 1
	store()
	return true


## How many different upgrades the player could buy right now.
func upgrades_in_reach() -> int:
	return Db.UPGRADES.keys().filter(can_buy_upgrade).size()


## What a new run starts with: stat -> bonus.
func upgrade_bonus() -> Dictionary:
	var out: Dictionary = {}
	for id: String in upgrades:
		var u: Dictionary = Db.UPGRADES[id]
		out[u.stat] = out.get(u.stat, 0.0) + u.per * upgrades[id]
	return out


# ----------------------------------------------------------------------- gacha
func pull_cost(times: int) -> int:
	return Db.GACHA.cost_ten if times == 10 else Db.GACHA.cost_one * times


func can_pull(times: int) -> bool:
	return stones >= pull_cost(times)


## Spends stones and returns [{kind, skin, stones, dupe, pity}] ; empty when poor.
func pull(times: int, rng: RandomNumberGenerator) -> Array:
	if not can_pull(times):
		return []
	stones -= pull_cost(times)
	var results: Array = []
	for i in times:
		results.append(_pull_once(rng))
	store()
	return results


func _pull_once(rng: RandomNumberGenerator) -> Dictionary:
	var g: Dictionary = Db.GACHA
	var roll := rng.randf()
	var guaranteed := pity <= 1
	pity -= 1
	if guaranteed or roll < g.legend:
		pity = g.pity
		var dupe := owns("eclipse")
		if dupe:
			stones += g.dupe_legend
		else:
			unlocked.append("eclipse")
		return {kind = "legend", skin = "eclipse", dupe = dupe, stones = g.dupe_legend if dupe else 0, pity = guaranteed}
	if roll < g.legend + g.skin:
		var id: String = Db.COMMON_SKINS[rng.randi() % Db.COMMON_SKINS.size()]
		var dupe := owns(id)
		if dupe:
			stones += g.dupe_skin
		else:
			unlocked.append(id)
		return {kind = "skin", skin = id, dupe = dupe, stones = g.dupe_skin if dupe else 0, pity = false}
	var amount := rng.randi_range(g.stone_min / 10, g.stone_max / 10) * 10
	stones += amount
	return {kind = "stones", skin = "", dupe = false, stones = amount, pity = false}
