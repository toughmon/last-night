extends Node
## Rule checks for the whole game. Every group is independent:
##   godot --headless --path . -- --test=all --profile=C:/tmp/test.json
##   groups: gacha, build, save, content, input, flow, hero, upgrade, foes

var _ok := 0
var _bad := 0
var _main: Node
var _watch := Watch.new()


## A script error ends a group early without a failed check: count it as one.
class Watch extends Logger:
	var errors := 0

	func _log_error(_f: String, _file: String, _line: int, _code: String, _why: String, _edit: bool, type: int, _trace: Array[ScriptBacktrace]) -> void:
		if type == ERROR_TYPE_SCRIPT:
			errors += 1


func _ready() -> void:
	_main = get_parent()
	OS.add_logger(_watch)
	if Save.path == Save.PATH:
		push_error("Refusing to run without --profile=<file>: tests would overwrite the real save.")
		get_tree().quit(2)
		return
	_run.call_deferred()


func _run() -> void:
	var which := "all"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--test="):
			which = arg.trim_prefix("--test=")
	for group: String in ["gacha", "build", "save", "content", "input", "flow", "hero", "upgrade", "foes", "lucky", "blows", "dodge", "whip"]:
		if which == "all" or which == group:
			await call("_test_" + group)
	check("no script errors", _watch.errors == 0, _watch.errors)
	print("TESTS %s: %d passed, %d failed" % [which, _ok, _bad])
	get_tree().quit(1 if _bad > 0 else 0)


func check(what: String, passed: bool, detail: Variant = "") -> void:
	if passed:
		_ok += 1
	else:
		_bad += 1
		print("FAIL ", what, "  ", detail)


func _fresh() -> void:
	Save.stones = Db.GACHA.start_stones
	Save.gold = 0
	Save.upgrades = {}
	Save.pity = Db.GACHA.pity
	Save.unlocked = ["default"]
	Save.skin = "default"


# ----------------------------------------------------------------------- gacha
func _test_gacha() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261226
	_fresh()
	check("first balance is 3000", Save.stones == 3000)
	check("ten pulls cost 2700", Save.pull_cost(10) == 2700 and Save.pull_cost(1) == 300)
	Save.stones = 299
	check("cannot pull when poor", Save.pull(1, rng).is_empty() and Save.stones == 299)
	var n := 200000
	var by := {legend = 0, skin = 0, stones = 0}
	var early := 0          # legends that were not forced by pity
	var free := 0           # pulls that were not forced
	var gap := 0
	var worst := 0
	var stone_ok := true
	for i in n:
		var r: Dictionary = Save._pull_once(rng)
		by[r.kind] += 1
		gap += 1
		if not r.pity:
			free += 1
		if r.kind == "legend":
			worst = maxi(worst, gap)
			gap = 0
			if not r.pity:
				early += 1
		if r.kind == "stones" and (r.stones < 50 or r.stones > 200):
			stone_ok = false
	var legend := float(early) / free
	check("legend rate is 5%", absf(legend - 0.05) < 0.002, legend)
	check("skin rate is 35% of unforced pulls", absf(float(by.skin) / free - 0.35) < 0.005, float(by.skin) / free)
	check("stone rate is 60% of unforced pulls", absf(float(by.stones) / free - 0.60) < 0.005, float(by.stones) / free)
	check("a legend within every 20 pulls, and pity does reach 20", worst == 20, worst)
	check("stone cards hold 50 to 200", stone_ok)
	check("every skin can be drawn", Save.unlocked.size() == Db.SKINS.size(), Save.unlocked)
	Save.pity = 1
	var before := Save.stones
	var again: Dictionary = Save._pull_once(rng)
	check("pity forces a legend and resets", again.kind == "legend" and Save.pity == 20)
	check("a second legend becomes 1000 stones", again.dupe and Save.stones - before == 1000, Save.stones - before)
	while true:
		before = Save.stones
		again = Save._pull_once(rng)
		if again.kind == "skin":
			break
	check("a second common skin becomes 100 stones", again.dupe and Save.stones - before == 100)


# ----------------------------------------------------------------------- build
func _test_build() -> void:
	for id: String in Db.WEAPONS:
		var w: Dictionary = Db.WEAPONS[id]
		var b := Build.new()
		b.weapons[id] = 5
		b.passives[w.pair] = 1
		check(id + " needs level 6 to evolve", not b.can_evolve(id))
		b.weapons[id] = 6
		check(id + " evolves with its partner", b.can_evolve(id))
		check(id + " evolution is offered first", b.roll(3)[0].kind == "evolve")
		b.passives.clear()
		check(id + " needs its partner", not b.can_evolve(id))
		b.passives[w.pair] = 1
		var got := b.open_chest(1)
		check(id + " evolves from a chest", got[0].kind == "evolve" and b.weapons[id] == 7)
		check(id + " partner link is mutual", Db.partners_of(w.pair).has(id))
		for field: String in w:
			if w[field] is Array and field != "names":
				check("%s.%s has seven levels" % [id, field], w[field].size() == 7, w[field].size())
	var partners: Dictionary = {}
	for id: String in Db.WEAPONS:
		partners[Db.WEAPONS[id].pair] = true
	check("fifteen weapons, and every passive evolves one or two of them", Db.WEAPONS.size() == 15 and partners.size() == Db.PASSIVES.size()
		and Db.PASSIVES.keys().all(func(p: String) -> bool: return Db.partners_of(p).size() in [1, 2]))
	check("the mace is no item", not Db.WEAPONS.has("mace") and Art.has(Db.MELEE.icon))
	# close and distant weapons come up equally often; the shield is not a rarity
	var close := 0
	var distant := 0
	var shield := 0
	for s in 2000:
		var b := Build.new()
		b.rng.seed = s
		var met := false
		for lv in 12:
			var offers := b.roll(3)
			var kinds := {}
			for o: Dictionary in offers:
				if o.kind == "weapon" and o.level == 1:
					kinds[Build.is_close(o.id)] = true
					close += int(Build.is_close(o.id))
					distant += int(not Build.is_close(o.id))
					met = met or o.id == "shield"
			if lv == 0 and kinds.size() < 2:
				check("the first choice holds a close and a distant weapon", false, offers)
			b.apply(offers[b.rng.randi() % offers.size()])
		shield += int(met)
	print("SHIELD offered within 12 levels in %.0f%% of runs; new weapons close %d, distant %d" % [shield / 20.0, close, distant])
	check("close weapons are offered about as often", absf(float(close) / (close + distant) - 0.5) < 0.1, [close, distant])
	check("the shield comes up in most runs", shield > 1500, shield)
	for s in 300:
		var b := Build.new()
		b.rng.seed = s
		for lv in 70:
			var offers := b.roll(3)
			var seen: Dictionary = {}
			for o: Dictionary in offers:
				seen[o.kind + str(o.id)] = true
			if seen.size() != offers.size() or offers.is_empty():
				check("offers are distinct", false, offers)
			b.apply(offers[b.rng.randi() % offers.size()])
		var legal := b.weapons.size() <= Db.MAX_WEAPONS and b.passives.size() <= Db.MAX_PASSIVES
		for id: String in b.weapons:
			legal = legal and b.weapons[id] <= 7
		for id: String in b.passives:
			legal = legal and b.passives[id] <= Db.PASSIVE_MAX
		if not legal or s == 0:
			check("slots and level caps hold", legal, [b.weapons, b.passives])


# ------------------------------------------------------------------------ save
func _test_save() -> void:
	_fresh()
	Save.stones = 1234
	Save.pity = 7
	Save.unlocked = ["default", "eclipse"]
	Save.select_skin("eclipse")
	Save.options.bgm = 0.25
	Save.store()
	_fresh()
	Save.options.bgm = 0.7
	Save.load_profile()
	check("profile survives a restart", Save.stones == 1234 and Save.pity == 7 and Save.skin == "eclipse" and Save.owns("eclipse") and is_equal_approx(Save.options.bgm, 0.25))
	Save.select_skin("rose")
	check("a locked skin cannot be worn", Save.skin == "eclipse")
	var f := FileAccess.open(Save.path, FileAccess.WRITE)
	f.store_string("{ broken")
	f.close()
	_fresh()
	Save.load_profile()
	check("a damaged file starts fresh and is kept aside", Save.stones == 3000 and FileAccess.file_exists(Save.path + ".broken"))
	f = FileAccess.open(Save.path, FileAccess.WRITE)
	f.store_string('{"stones": -50, "pity": 99, "unlocked": ["nonsense"], "skin": "rose"}')
	f.close()
	Save.load_profile()
	check("nonsense values are repaired", Save.stones == 0 and Save.pity == 20 and Save.unlocked == ["default"] and Save.skin == "default")
	DirAccess.remove_absolute(Save.path)
	DirAccess.remove_absolute(Save.path + ".broken")


# --------------------------------------------------------------------- content
func _test_content() -> void:
	# phones draw garbage from the 17th user of an `instance uniform` on
	for file: String in DirAccess.get_files_at("res://shaders"):
		if file.get_extension() in ["gdshader", "gdshaderinc"]:
			var lines := FileAccess.get_file_as_string("res://shaders/" + file).split("\n")
			check(file + " has no instance uniforms", not Array(lines).any(func(l: String) -> bool: return l.strip_edges().begins_with("instance uniform")))
	var need: Array = []
	for id: String in Db.WEAPONS:
		need.append_array(["icons/%s_1" % id, "icons/%s_2" % id, "icons/%s_3" % id])
	for strip: Array in [["fireball", 4], ["fireskull", 4], ["meteor", 4], ["flame", 4], ["blast", 7]]:
		for i in int(strip[1]):
			need.append("spells/%s_%d" % [strip[0], i])
	need.append_array(["spells/shard", "spells/ice_spikes"])
	for id: String in Db.PASSIVES:
		need.append("icons/" + id)
	for id: String in Db.PICKUPS:
		need.append("pickups/" + id)
	for id: String in Db.AFFIXES:
		need.append("icons/affix/" + id)
	for id: String in Db.ENEMIES:
		need.append(Spawner.strip(id))
		need.append(Spawner.elite_strip(id))
	for id: String in Db.MINIBOSSES:
		need.append("miniboss/" + id)
		need.append("foes/mini/" + id)
		for move: String in Db.MINIBOSSES[id].poses:
			need.append("miniboss/" + Db.MINIBOSSES[id].poses[move])
	for id: String in Db.SKINS:
		need.append("portrait/" + id)
		if id != "default":
			need.append("cards/" + id)
	for n in range(1, 6):
		for pose: String in ["idle", "awakened", "defeat"]:
			need.append("boss/ch%d/%s" % [n, pose])
		for d: String in Db.CHAPTERS[n].decals:
			need.append("decals/" + d)
		for d: String in Db.CHAPTERS[n].props:
			need.append("props/" + d)
	for key: String in need:
		check("picture " + key, Art.has(key))
	for id: String in Sfx.MIX:
		check("sound " + id, ResourceLoader.exists(Sfx.DIR + id + ".wav"))
	for id: String in ["title", "ch1", "ch2", "ch3", "ch4", "ch5", "boss"]:
		check("music " + id, ResourceLoader.exists(Sfx.DIR + "bgm_%s.wav" % id))

	# every monster, trait, skin, item and boss move at least once, live
	var game := await _new_game()
	for n in range(1, 6):
		game.start_chapter(n)
		game.time = 1.0
		game.spawner._elites.clear()
		game.spawner._minis.clear()
		for kind: String in Db.CHAPTERS[n].order:
			for i in 3:
				game.spawner.spawn(kind, game.player.position + Vector2.from_angle(randf() * TAU) * 260.0)
		for affix: String in Db.AFFIXES:
			var e := game.spawner.spawn_elite(Db.CHAPTERS[n].order[0], game.player.position + Vector2(300, 0))
			Affixes.apply(e, affix)
		_ticks(game, 6.0)
		for mini: Array in Db.CHAPTERS[n].mini:
			game.spawner.spawn_miniboss(mini[1])
		_ticks(game, 8.0)
		for e: Enemy in game.enemies.duplicate():
			game.strike(e, 1.0e7, "test", game.player.position, 0.0)
		_ticks(game, 1.0)
		check("chapter %d horde can be wiped out" % n, game.enemies.filter(func(e: Enemy) -> bool: return e.rank >= Enemy.Rank.ELITE).is_empty())
		game.spawner.boss_out = true
		game.build.weapons = {}          # nothing else may wear the boss down
		game.build.passives = {}
		var boss := game.spawner.spawn_boss()
		boss.max_hp *= 1000.0
		boss.hp = boss.max_hp
		for move: String in Db.BOSSES[n].moves:
			boss.brain.call("_" + move)
			_ticks(game, 3.0)
		boss.hp = boss.max_hp * 0.39
		var pose := boss._key
		_ticks(game, 1.0)
		check("boss %d awakens below 40%%" % n, boss._key != pose and boss.brain.awake, boss._key)
		for move: String in Db.BOSSES[n].awake:
			boss.brain.call("_" + move)
			_ticks(game, 3.0)
	for id: String in Db.PICKUPS:
		if not id.begins_with("gem"):
			game.collect(id, game.player.position)
			_ticks(game, 0.3)
	for id: String in Db.SKINS:
		game.player.setup(game, id)
		_ticks(game, 0.6)
	for lv: int in [1, 4, 7]:
		for id: String in Db.WEAPONS:
			game.build.weapons = {id: lv}
			game.damage_by.clear()
			for i in 8:
				game.spawner.spawn("frost_knight", game.player.position + Vector2.from_angle(TAU * i / 8.0) * 90.0)
			_ticks(game, 6.0)
			check("%s level %d deals damage" % [id, lv], game.damage_by.get(id, 0.0) > 0.0)
	# the nearest foe is found at any distance, also right next to a shot
	for reach: float in [20.0, 60.0, 150.0, 500.0]:
		for e: Enemy in game.enemies.duplicate():
			game._recycle(e)
			game.enemies.erase(e)
		var lone := game.spawner.spawn("frost_knight", game.player.position + Vector2(reach * 0.8, 0))
		game.grid.rebuild(game.enemies)
		check("nearest foe within %d is found, none beyond" % reach, game.grid.nearest(game.player.position, reach) == lone and game.grid.nearest(game.player.position, reach * 0.7) == null)
	# what makes the four spells different
	var place := game.player.position
	game.build.passives = {}
	for trial: Array in [["fireball", 1, 300.0], ["chain", 1, 300.0], ["frost", 1, 300.0], ["meteor", 3, 300.0]]:
		for e: Enemy in game.enemies.duplicate():
			game._recycle(e)
			game.enemies.erase(e)
		game.shots.clear()
		game.zones.clear()
		game.build.weapons = {trial[0]: trial[1]}
		game.arsenal._cd.clear()
		game.damage_by.clear()
		var row: Array = []
		for i in 4:
			var e := game.spawner.spawn("frost_knight", place + Vector2(trial[2] + i * 34.0, 0))
			e.max_hp = 1.0e6
			e.hp = e.max_hp
			row.append(e)
		for i in 150:
			for k in 4:
				row[k].position = place + Vector2(trial[2] + k * 34.0, 0)
			game.player.position = place
			game.player.invuln = 9.0
			game.tick(1.0 / 60.0)
		var hurt := row.filter(func(e: Enemy) -> bool: return e.hp < e.max_hp).size()
		check("%s reaches several foes from afar" % trial[0], hurt >= 2 and game.damage_by.get(trial[0], 0.0) > 0.0, [hurt, game.damage_by])
		if trial[0] == "frost":
			check("frost slows", row.any(func(e: Enemy) -> bool: return e.slow > 0.0))
		if trial[0] == "meteor":
			check("the crater burns, and only the horde", game.zones._live.any(func(z: Dictionary) -> bool: return z.look == "blaze" and not z.hostile and z.weapon == "meteor"))
	for shape: String in ["circle", "ring", "fan", "line", "cross", "triple", "spiral", "checker"]:
		game.telegraphs.clear()
		var at := game.arena.center
		game.telegraphs.add(shape, at, 0.0, Vector2(400, 400), 9.0, 1.0)
		var g: Dictionary = game.telegraphs._live[0]
		var hit := 0
		for y in range(-200, 201, 10):
			for x in range(-200, 401, 10):
				hit += int(game.telegraphs.covers(shape, g.node, at + Vector2(x, y)))
		check("telegraph %s covers part of the floor" % shape, hit > 30 and hit < 2000, hit)
		check("telegraph %s misses far away" % shape, not game.telegraphs.covers(shape, g.node, at + Vector2(900, 900)))
	await _close(game)


# ----------------------------------------------------------------------- input
func _touch(at: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.position = at
	e.pressed = down
	get_viewport().push_input(e, true)


func _drag(at: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.position = at
	get_viewport().push_input(e, true)


func _click(at: Vector2) -> void:
	for down: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = at
		e.global_position = at
		e.pressed = down
		get_viewport().push_input(e, true)
		await get_tree().process_frame


func _button(root: Node, label: String) -> Button:
	for b: Node in root.find_children("*", "Button", true, false):
		if b.text.begins_with(label) and b.is_visible_in_tree():
			return b
	return null


func _press(label: String) -> void:
	var b := _button(_main, label)
	check("button '%s' is on screen" % label, b != null)
	if b != null:
		await _click(b.get_global_rect().get_center())
		await get_tree().process_frame


func _test_input() -> void:
	_fresh()
	_main.home()
	await get_tree().process_frame
	await get_tree().process_frame
	for entry: Array in [["능력 강화", UpgradeScreen], ["스킨", SkinsScreen], ["진화 도감", CodexScreen], ["설정", SettingsScreen], ["뽑기", GachaScreen]]:
		await _press(entry[0])
		check("'%s' opens its screen" % entry[0], is_instance_of(_main._screen, entry[1]), _main._screen)
		if entry[1] == GachaScreen:
			await _press("1회")
			check("a pull costs 300 on screen", Save.stones >= 2700 and Save.stones <= 2900, Save.stones)
			await get_tree().create_timer(5.5).timeout
			await _press("확인")
		await _press("뒤로")
		check("back returns to the title", _main._screen is TitleScreen)
	await _press("밤으로")
	check("start opens the game", _main._screen is Game)
	var game: Game = _main._screen
	await get_tree().process_frame
	var from := game.player.position
	_touch(Vector2(360, 900), true)
	_drag(Vector2(480, 900))
	check("stick points right", game.hud._stick.value.x > 0.9, game.hud._stick.value)
	for i in 30:
		await get_tree().process_frame
	check("hero walks right", game.player.position.x > from.x + 20.0, game.player.position - from)
	_touch(Vector2(480, 900), false)
	check("stick springs back", game.hud._stick.value == Vector2.ZERO)
	Input.action_press("move_up")
	from = game.player.position
	for i in 20:
		await get_tree().process_frame
	Input.action_release("move_up")
	check("keys walk too", game.player.position.y < from.y - 5.0, game.player.position - from)
	game.hud._on_pause()
	var frozen := game.time
	await get_tree().create_timer(0.3).timeout
	check("pause stops the clock", get_tree().paused and is_equal_approx(game.time, frozen))
	await _press("계속하기")
	check("resume runs again", not get_tree().paused)
	game.gain_xp(Db.xp_needed(1))
	await get_tree().process_frame
	await get_tree().process_frame
	check("level-up pauses with three cards", get_tree().paused and _main.find_children("*", "ChoiceCard", true, false).size() == 3)
	await get_tree().create_timer(0.6).timeout
	var card: Control = _main.find_children("*", "ChoiceCard", true, false)[0]
	await _click(card.get_global_rect().get_center())
	var owned := game.build.weapons.size() + game.build.passives.size()
	check("a card gives its upgrade and play goes on", not get_tree().paused and owned == 1, [owned, game.build.weapons])

	# the real road to chapter 2: boss falls, chest window, curtain
	game.time = Db.BOSS_TIME - 0.05
	for i in 30:
		await get_tree().process_frame
	check("boss walks in during normal play", game.boss != null and game.hud._boss_box.visible)
	game.strike(game.boss, 1.0e8, "test", game.player.position, 0.0)
	var limit := Time.get_ticks_msec() + 9000
	game.player.position = game.pickups.chest_position()
	while Time.get_ticks_msec() < limit and _button(_main, "받아들인다") == null:
		await get_tree().process_frame
		if _button(_main, "받아들인다") == null and get_tree().paused:
			game.hud.close_modal()       # a level-up came first
	await get_tree().create_timer(0.8).timeout
	await _press("받아들인다")
	limit = Time.get_ticks_msec() + 12000
	while Time.get_ticks_msec() < limit and game.chapter == 1:
		await get_tree().process_frame
		if get_tree().paused:
			game.hud.close_modal()
	check("the curtain lifts on chapter 2", game.chapter == 2 and game.state == Game.State.PLAY, [game.chapter, game.state])
	await get_tree().create_timer(1.0).timeout
	check("the curtain is gone", not game.hud._curtain.visible)
	await _close(game)


# ------------------------------------------------------------------------ flow
func _new_game() -> Game:
	_main.play()
	await get_tree().process_frame
	var game: Game = _main._screen
	game.set_process(false)
	game.pilot = Autopilot.new(game, {skill = "0"})
	await get_tree().process_frame
	return game


## The hero cannot die here unless a test wants it.
func _ticks(game: Game, seconds: float) -> void:
	for i in int(seconds * 60.0):
		if game.state == Game.State.PLAY:
			game.player.hp = game.player.max_hp
		game.tick(1.0 / 60.0)


func _close(game: Game) -> void:
	game.pilot = null
	_main.home()
	await get_tree().process_frame


func _test_flow() -> void:
	_fresh()
	var game := await _new_game()
	game.build.weapons = {fireball = 6, rune = 3}
	game.level = 12
	for n in range(1, 6):
		check("chapter %d begins" % n, game.chapter == n and game.state == Game.State.PLAY, [game.chapter, game.state])
		var sealed := 0
		for o: Dictionary in game.arena._props:
			for k in 8:
				game.pickups.drop("chest_wood", o.pos + Vector2.from_angle(TAU * k / 8.0) * 5.0)
				var lies: Vector2 = game.pickups._live[-1].base
				var stand := game.arena.clamp_inside(game.arena.push_out(lies, Db.PLAYER.radius))
				if (stand - Vector2(0, 30)).distance_to(lies) >= 60.0:
					sealed += 1
		game.pickups.clear()
		check("every chest of chapter %d can be reached" % n, sealed == 0, sealed)
		game.spawner._minis.clear()
		game.spawner._elites.clear()
		game.time = Db.BOSS_TIME - 0.5
		check("no boss before 2:30", game.boss == null)
		_ticks(game, 1.0)
		check("boss %d arrives at 2:30" % n, game.boss != null and game.spawner.boss_out)
		game.player.hp = 61.0
		var level := game.level
		game.strike(game.boss, 1.0e8, "test", game.player.position, 0.0)
		if n < 5:
			check("boss %d leaves a legendary chest" % n, game.state == Game.State.CLEARED and game.pickups.has_chest())
			var hp_before := game.player.hp
			if n == 1:
				# the hero dawdles: chests wait, all the rest comes by itself
				var pilot := game.pilot
				game.pilot = null
				var chest := game.pickups.chest_position()
				game.player.position = game.arena.clamp_inside(Vector2.ZERO if chest.x > Db.MAP_SIZE.x * 0.5 else Db.MAP_SIZE)
				game.pickups.drop("chest_wood", chest + Vector2(200, 0))
				game.pickups.drop("chicken", chest + Vector2(-200, 0))
				game.pickups.vacuum(true)
				_ticks(game, 30.0)
				check("the next chapter waits for the chests", game.chapter == 1 and game.state == Game.State.CLEARED, [game.chapter, game.state])
				check("only chests are left lying", game.pickups.count() == 2 and game.pickups.has_chest(), game.pickups.count())
				game.pilot = pilot
			for i in 60 * 30:
				if game.state == Game.State.CLEARED and game.pickups.has_chest():
					game.player.position = game.pickups.chest_position()
				game.tick(1.0 / 60.0)
				if game.chapter == n + 1:
					break
			check("chapter %d follows" % (n + 1), game.chapter == n + 1 and game.enemies.size() < 10)
			check("level, weapons and health carry over", game.level >= level and game.build.weapons.fireball >= 6 and game.player.hp >= hp_before - 0.01, [hp_before, game.player.hp])
		else:
			check("the last boss ends the run", game.state == Game.State.WON)
	var earned := game.stones
	check("clearing pays at least 500", earned >= 500.0, earned)
	var held := Save.stones
	game.pilot = null
	game._finish(true)
	await get_tree().process_frame
	check("stones reach the profile once", Save.stones - held == roundi(earned), Save.stones - held)
	check("victory screen appears", _main._screen is ResultScreen and _main._screen.result.cleared)

	game = await _new_game()
	game.kills = 0
	held = Save.stones
	game.player.invuln = 0.0
	game.player.hurt(1.0e6, null)
	check("the hero can fall", game.player.dead and game.state == Game.State.DEAD)
	game.pilot = null
	for i in 60 * 6:
		if is_instance_valid(game) and not game._paid:
			game.tick(1.0 / 60.0)
	await get_tree().process_frame
	check("falling still pays 100", Save.stones - held == 100, Save.stones - held)
	check("defeat screen appears", _main._screen is ResultScreen and not _main._screen.result.cleared)
	await _press("다시 밤으로")
	check("retry starts over at chapter 1", _main._screen is Game and _main._screen.chapter == 1 and _main._screen.level == 1)
	_main.home()


# ------------------------------------------------------------------------ hero
## The knight has to walk on the floor, not glide over it, in every armour.
func _test_hero() -> void:
	const DT := 1.0 / 60.0
	for skin: String in Db.SKINS:
		var rig := HeroRig.new()
		add_child(rig)
		rig.setup(skin)
		for dir: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN, Vector2.UP]:
			var v := dir * float(Db.PLAYER.speed)
			rig.facing = signf(dir.x) if dir.x != 0.0 else 1.0
			for i in 40:
				rig.tick(DT, v)
			var slip := 0.0
			var at := 0.0
			var last := rig.feet.duplicate()
			var steps := 0
			var lifted := [0.0, 0.0]
			var both_up := 0
			for i in 120:
				rig.tick(DT, v)
				at = v.x * DT
				steps += rig.landed.size()
				for f in 2:
					lifted[f] = maxf(lifted[f], rig.feet[f].z)
					if dir.x != 0.0 and rig.feet[f].z < 0.01 and last[f].z < 0.01:
						slip = maxf(slip, absf(rig.feet[f].x + at - last[f].x))
				# in profile the height is that of the heel, which rises while the toes still stand
				both_up += int(rig._view != HeroRig.View.SIDE and rig.feet[0].z > 1.0 and rig.feet[1].z > 1.0)
				last = rig.feet.duplicate()
			check("%s %s: planted feet do not slide" % [skin, dir], slip < 0.15, slip)
			check("%s %s: both feet leave the floor in turn" % [skin, dir], minf(lifted[0], lifted[1]) > 4.0 and both_up == 0, [lifted, both_up])
			check("%s %s: four to seven steps a second" % [skin, dir], steps >= 8 and steps <= 14, steps)
		for i in 40:
			rig.tick(DT, Vector2.ZERO)
		var still: Array = rig.feet.duplicate()
		for i in 60:
			rig.tick(DT, Vector2.ZERO)
		check(skin + ": stands still when stopped", still == rig.feet, [still, rig.feet])
		var poses: Array = []
		rig.wind_up()
		var time := 0.0
		while rig.busy() and time < 2.0:
			rig.tick(DT, Vector2.ZERO)
			time += DT
			if time > HeroRig.WINDUP and rig._act == HeroRig.Act.WINDUP:
				rig.strike()
			var pose: String = rig._keys[rig._whole if rig._whole.visible else rig._torso] + (" raised" if rig._mace_turn > 1.0 and rig._mace.visible else "")
			if not poses.has(pose):
				poses.append(pose)
		check(skin + ": draws back, strikes and recovers", poses.size() >= 2 and time > 0.3 and time < 0.6, [poses, time])
		rig.flare(Color.ORANGE)
		var lit := 0
		for i in 40:
			rig.tick(DT, Vector2.ZERO)
			lit += int(rig._glow.visible)
		check(skin + ": the lantern flares and goes out", lit >= 12 and not rig._glow.visible, lit)
		rig.free()

	# the hero strikes from the first second, without any item
	var game := await _new_game()
	game.spawner._elites.clear()
	game.spawner._minis.clear()
	game.spawner.boss_out = true
	# he looks at what he strikes, standing, running at it and running away
	for skin: String in Db.SKINS:
		game.player.setup(game, skin)
		if Art.has("hero/rig/%s/mace" % skin):
			check(skin + ": carries the mace ahead of the body", Art.info("hero/rig/%s/mace" % skin).at[0] > 0.0, Art.info("hero/rig/%s/mace" % skin).at)
		var target := _lone(game, func() -> Enemy: return game.spawner.spawn("frost_knight", game.player.position))
		game.arsenal.armed = true
		var wrong := 0
		var blows := 0
		for side: float in [-1.0, 1.0]:
			for walk: float in [0.0, -1.0, 1.0]:
				for i in 40:          # let the last swing end before the foe changes sides
					game.player.tick(DT, Vector2.ZERO)
				for i in 100:
					target.position = game.player.position + Vector2(62.0 * side, 0)
					game.player.hp = game.player.max_hp
					game.grid.rebuild(game.enemies)
					game.arsenal.tick(DT)
					game.player.tick(DT, Vector2(walk, 0))
					if game.player.rig.busy():
						blows += 1
						wrong += int(game.player.rig.scale.x * side < 0.0)
		check(skin + ": looks at the foe he strikes", blows > 60 and wrong == 0, [blows, wrong])
	game.player.setup(game, "default")
	_lone(game, func() -> Enemy: return game.spawner.spawn("frost_knight", game.player.position)).alive = false
	game._bury(0.0)
	game.arsenal.armed = true
	game.spawner.boss_out = true
	check("a run begins with the mace in hand and five empty slots", game.build.weapons.is_empty() and Db.MAX_WEAPONS == 5)
	var foe := game.spawner.spawn("frost_knight", game.player.position + Vector2(60, 0))
	foe.max_hp = 1.0e9
	foe.hp = foe.max_hp
	var hits := 0
	var drawn := 0
	var rig := game.player.rig
	for i in 1200:
		foe.position = game.player.position + Vector2(60, 0)
		game.player.hp = game.player.max_hp
		var before := rig._act
		game.tick(DT)
		if rig._act == HeroRig.Act.STRIKE and before != HeroRig.Act.STRIKE:
			hits += 1
			drawn += int(before == HeroRig.Act.WINDUP)
	var expected: float = 20.0 / Db.MELEE.cd
	check("the mace keeps its pace", absf(hits - expected) <= 1.5, [hits, expected])
	check("every blow is drawn back first", drawn == hits, [drawn, hits])
	check("the blows hurt", game.damage_by.get("melee", 0.0) > hits * Db.MELEE.dmg * 0.6, game.damage_by)
	# and keeps doing so with a full set of items
	game.build.weapons = {fireball = 6, chain = 6, shield = 6, whip = 6, bell = 6}
	hits = 0
	for i in 600:
		foe.position = game.player.position + Vector2(60, 0)
		game.player.hp = game.player.max_hp
		var before := rig._act
		game.tick(DT)
		hits += int(rig._act == HeroRig.Act.STRIKE and before != HeroRig.Act.STRIKE)
	check("items do not get in the way of the mace", hits >= 9, hits)
	var weak := game.arsenal.melee_damage()
	var short := game.arsenal.melee_reach()
	game.level = 30
	check("the mace grows with the level", game.arsenal.melee_damage() > weak * 2.0 and game.arsenal.melee_reach() > short, [weak, game.arsenal.melee_damage()])
	# out of reach: no swinging at the air
	game.build.weapons = {}
	var idle := 0
	for i in 120:
		foe.position = game.player.position + Vector2(420, 0)
		game.tick(DT)
		idle += int(i > 40 and rig.busy())
	check("no blows at the empty air", idle == 0, idle)
	game.queue_free()
	await get_tree().process_frame


# --------------------------------------------------------------------- upgrades
func _test_upgrade() -> void:
	_fresh()
	# the shop
	check("nothing can be bought without gold", Save.upgrades_in_reach() == 0 and not Save.buy_upgrade("might") and Save.upgrades.is_empty())
	var total := 0
	for id: String in Db.UPGRADES:
		var u: Dictionary = Db.UPGRADES[id]
		check("picture for " + id, Art.has(u.icon))
		var price := Db.upgrade_cost(id, 0)
		Save.gold = price - 1
		check(id + ": one coin short is refused", not Save.buy_upgrade(id) and Save.gold == price - 1)
		var last := 0
		for level in int(u.max):
			price = Db.upgrade_cost(id, level)
			total += price
			Save.gold = price
			check("%s level %d costs exactly its price, more than the last" % [id, level + 1], price > last and Save.buy_upgrade(id) and Save.gold == 0 and Save.upgrade_level(id) == level + 1, price)
			last = price
		Save.gold = 1000000
		check(id + ": stops at the highest level", not Save.buy_upgrade(id) and Save.gold == 1000000 and Save.upgrade_level(id) == u.max)
		check(id + ": bonus reaches the run", is_equal_approx(Save.upgrade_bonus()[u.stat], u.per * u.max))
	print("all upgrades together cost ", total)

	# the profile
	Save.gold = 777
	Save.store()
	_fresh()
	Save.load_profile()
	check("gold and upgrades survive a restart", Save.gold == 777 and Save.upgrade_level("might") == Db.UPGRADES.might.max)
	var f := FileAccess.open(Save.path, FileAccess.WRITE)
	f.store_string('{"stones": 40, "gold": -5, "upgrades": {"might": 999, "nonsense": 3, "vigor": -2}}')
	f.close()
	Save.load_profile()
	check("nonsense upgrades are repaired", Save.gold == 0 and Save.upgrades == {might = Db.UPGRADES.might.max}, Save.upgrades)
	f = FileAccess.open(Save.path, FileAccess.WRITE)
	f.store_string('{"version": 1, "stones": 4321, "pity": 9, "unlocked": ["default", "rose"], "skin": "rose"}')
	f.close()
	Save.load_profile()
	check("a profile from before the upgrades still loads", Save.stones == 4321 and Save.skin == "rose" and Save.gold == 0 and Save.upgrades.is_empty())

	# in a run
	_fresh()
	var game := await _new_game()
	var plain := {hp = game.player.max_hp, reach = game.player.pickup_radius(), dmg = game.arsenal._dmg("fireball", 0)}
	check("no upgrades, no bonus", is_equal_approx(plain.hp, Db.PLAYER.hp) and game.revives == 0)
	await _close(game)
	for id: String in Db.UPGRADES:
		Save.upgrades[id] = Db.UPGRADES[id].max
	game = await _new_game()
	check("health grows", is_equal_approx(game.player.max_hp, plain.hp * 1.5) and is_equal_approx(game.player.hp, game.player.max_hp), game.player.max_hp)
	check("damage grows", is_equal_approx(game.arsenal._dmg("fireball", 0), plain.dmg * 1.4))
	check("reach grows", is_equal_approx(game.player.pickup_radius(), plain.reach * 1.5))
	game.spawner._elites.clear()
	game.player.hp = 50.0
	game.player.invuln = 99.0
	for i in 120:
		game.player.tick(1.0 / 60.0, Vector2.ZERO)
	check("health comes back slowly", absf(game.player.hp - 51.5) < 0.05, game.player.hp)
	var speed := 0.0
	for i in 60:
		game.player.tick(1.0 / 60.0, Vector2.RIGHT)
		speed = game.player.velocity.x
	check("the hero walks faster", is_equal_approx(speed, Db.PLAYER.speed * 1.12), speed)
	game.player.invuln = 0.0
	game.player.hp = 100.0
	game.player.hurt(50.0, null)
	check("armor softens blows", is_equal_approx(game.player.hp, 100.0 - 50.0 * 0.84), game.player.hp)
	game.player.invuln = 0.0
	game.player.hurt(1.0e6, null)
	check("the hero rises once", not game.player.dead and game.state == Game.State.PLAY and is_equal_approx(game.player.hp, game.player.max_hp * 0.5) and game.revives == 0)
	game.player.invuln = 0.0
	game.player.hurt(1.0e6, null)
	check("but only once", game.player.dead and game.state == Game.State.DEAD)
	await _close(game)

	# earning it
	_fresh()
	game = await _new_game()
	game.build.weapons = {}
	var coins := 0
	seed(5)
	for i in 1200:
		game.pickups.clear()
		game.strike(game.spawner.spawn("shadow_imp", game.player.position + Vector2(600, 0)), 1.0e7, "test", game.player.position, 0.0)
		coins += game.pickups._live.filter(func(p: Dictionary) -> bool: return p.gold > 0).size()
	check("about one enemy in twenty-five drops a coin", coins > 25 and coins < 75, coins)
	game.pickups.clear()
	game.gold = 0.0
	game.pickups.coin(game.player.position, game.coin_worth())
	game.pickups.drop("coins", game.player.position)
	for i in 60:
		game.pickups.tick(1.0 / 60.0)
	check("coins and piles are picked up", is_equal_approx(game.gold, Db.GOLD.coin[0] * (1.0 + Db.GOLD.pile)), game.gold)
	for i in 80:
		game.pickups.coin(game.player.position + Vector2(900, 0), 6)
	var worth := game.pickups.loose_gold()
	check("the floor holds a limited number of coins and loses none", game.pickups._coins == Pickups.MAX_COINS and is_equal_approx(worth, 480.0), worth)
	game.gold = 0.0
	game.pickups.vacuum()
	for i in 240:
		game.pickups.tick(1.0 / 60.0)
	check("the magnet brings gold too", is_equal_approx(game.gold, 480.0) and game.pickups._coins == 0, game.gold)
	var stones := Save.stones
	game.stones = 12.0
	game.abandon()
	check("leaving keeps what was earned", Save.gold == 480 and Save.stones == stones + 12, [Save.gold, Save.stones])
	await _close(game)

	# on screen: result, shop, title
	_fresh()
	Save.gold = 250
	_main._on_run_ended({cleared = false, chapter = 1, time = 60.0, kills = 10, level = 2, stones = 110, gold = 250, damage = {fireball = 10.0}, weapons = {fireball = 1}, passives = {}})
	await get_tree().process_frame
	await _press("능력 강화")
	check("the result screen leads to the upgrades", _main._screen is UpgradeScreen)
	await _press("금화 100")
	check("a tap buys an upgrade", Save.gold == 150 and Save.upgrade_level("might") == 1, [Save.gold, Save.upgrades])
	check("what is too dear is greyed out", _button(_main, "금화 5,000").disabled and not _button(_main, "금화 80").disabled)
	await _press("뒤로")
	check("back leads to the title", _main._screen is TitleScreen and _main._screen._gold.text == "금화 150", _main._screen)
	DirAccess.remove_absolute(Save.path)


# ------------------------------------------------------------------------ foes
## Alone with one creature: nobody else spawns, the hero cannot die.
func _lone(game: Game, make: Callable) -> Enemy:
	game.start_chapter(game.chapter)
	game.time = 1.0
	game.spawner._elites.clear()
	game.spawner._minis.clear()
	game.spawner._swarms.clear()
	game.spawner._debt = -9999.0
	game.build.weapons.clear()
	game.arsenal.armed = false
	var e: Enemy = make.call()
	e.max_hp = 1e9
	e.hp = 1e9
	return e


func _test_foes() -> void:
	# the strips themselves
	for n in range(1, 6):
		for key: String in Spawner.pictures(n):
			if not Art.has(key):
				check("strip " + key, false)
				continue
			var m: Dictionary = Art.info(key)
			var boss := key.begins_with("foes/boss/")
			var frames := int(m.walk) + int(m.hit) + int(m.fall)
			var size := Art.tex(key).get_size()
			check(key + " fills its sheet", size == Vector2(m.size[0] * m.cols, m.size[1] * m.rows), size)
			check(key + " has room for its frames", frames <= int(m.cols) * int(m.rows) and m.walk == 10, frames)
			check(key + " covers ground", m.stride > 20.0 and m.tall > 40.0 and m.scale > 0.3)
			check(key + " stands inside its frame", Rect2(Vector2.ZERO, Vector2(m.size[0], m.size[1])).has_point(Art.anchor(key)))
			check(key + " can fall", boss or m.fall == 4)
	for id: String in Db.MINIBOSSES:
		var painted: Dictionary = Db.MINIBOSSES[id].poses
		var all_painted: bool = Db.MINIBOSSES[id].moves.all(func(v: String) -> bool: return painted.has(v))
		check(id + " has a picture for every blow", all_painted or Art.info("foes/mini/" + id).hit == 6)

	var game := await _new_game()
	# what the shader reads out of self_modulate
	var chilled := _lone(game, func() -> Enemy: return game.spawner.spawn("skeleton_knight", game.player.position + Vector2(400, 0)))
	check("a newcomer is drawn plainly", chilled.self_modulate == Color(0, 0, 0, 0), chilled.self_modulate)
	chilled.slow = 1.0
	chilled.hit_flash()
	chilled.tick(1.0 / 60.0, game)
	check("a blow flashes and slowness tints", chilled.self_modulate.r > 0.4 and chilled.self_modulate.b == 1.0, chilled.self_modulate)
	game.freeze_time = 1.0
	chilled.tick(1.0 / 60.0, game)
	check("frozen looks frozen", chilled.self_modulate.b == 2.0, chilled.self_modulate)
	game.freeze_time = 0.0
	chilled.start_dying(1.0)
	chilled.tick_dying(0.9)
	check("the dead burn to ash without a flash", chilled.self_modulate.g > 0.5 and chilled.self_modulate.r == 0.0, chilled.self_modulate)
	# the walk follows the ground covered
	for kind: String in ["skeleton_knight", "ash_wolf", "charcoal_golem"]:
		var e := _lone(game, func() -> Enemy: return game.spawner.spawn(kind, game.player.position + Vector2(600, 0)))
		var from := e.position
		var cycles := 0.0
		var seen := {}
		for i in 60:
			var c := e._cycle
			game.tick(1.0 / 60.0)
			cycles += fposmod(e._cycle - c, 1.0)
			seen[e.frame] = true
		var steps := from.distance_to(e.position) / (float(Art.info(e.walk_key).stride) * e._size)
		check(kind + " does not slide", cycles <= steps * 1.05 and cycles >= steps * 0.72, [cycles, steps])
		check(kind + " moves its legs", seen.size() >= 4, seen.keys())
		check(kind + " looks where it goes", e.scale.x < 0.0 and e.rotation == 0.0)
		# frozen in place
		game.freeze_time = 9.0
		game.tick(1.0 / 60.0)
		var still := e.frame
		var moved := false
		for i in 30:
			game.tick(1.0 / 60.0)
			moved = moved or e.frame != still
		check(kind + " stands still when frozen", not moved)
		game.freeze_time = 0.0
		# and hits when it gets there
		e.position = game.player.position + Vector2(70, 0)
		e.lunging = 0
		e.state_time = 9.0
		seen.clear()
		for i in 60:
			game.tick(1.0 / 60.0)
			seen[e.frame - 10] = true
		check(kind + " strikes up close", range(6).all(func(f: int) -> bool: return seen.has(f)), seen.keys())
		# the collapse plays to its end before the corpse is gone
		e.hp = 1.0
		game.strike(e, 1e6, "fireball", game.player.position, 0.0)
		seen.clear()
		for i in 40:
			if not e.visible:
				break
			seen[e.frame] = true
			game.tick(1.0 / 60.0)
		check(kind + " collapses", range(16, 20).all(func(f: int) -> bool: return seen.has(f)), seen.keys())
		check(kind + " is gone afterwards", not e.visible)

	# hovering and crawling things keep moving on the spot
	for kind: String in Db.ENEMIES:
		if float(Art.info(Spawner.strip(kind)).beat) <= 0.0:
			continue
		var e := _lone(game, func() -> Enemy: return game.spawner.spawn(kind, game.player.position + Vector2(300, 0)))
		var seen := {}
		for i in 90:
			e.speed = 0.0
			game.tick(1.0 / 60.0)
			seen[e.frame] = true
		check(kind + " never freezes", seen.size() >= 5, seen.size())

	# shooters release at the right moment
	for kind: String in Db.ENEMIES:
		if Db.ENEMIES[kind].get("ai", "") != "shoot":
			continue
		var e := _lone(game, func() -> Enemy: return game.spawner.spawn(kind, game.player.position + Vector2(360, 0)))
		e.shot_cd = 0.8
		var at := -1
		for i in 90:
			var before := e.shot_cd
			game.tick(1.0 / 60.0)
			if e.shot_cd > before:
				at = e.frame - 10
				break
		check(kind + " lets go with the arm out", at in [2, 3], at)
	# leapers crouch first, strike in the air
	for kind: String in Db.ENEMIES:
		if Db.ENEMIES[kind].get("ai", "") != "lunge":
			continue
		var e := _lone(game, func() -> Enemy: return game.spawner.spawn(kind, game.player.position + Vector2(180, 0)))
		e.state_time = 9.0
		var crouch := {}
		var leap := {}
		for i in 60:
			game.tick(1.0 / 60.0)
			if e.lunging == 1:
				crouch[e.frame - 10] = true
			elif e.lunging == 2:
				leap[e.frame - 10] = true
		check(kind + " crouches before the leap", crouch.has(1) and not crouch.has(3), crouch.keys())
		check(kind + " strikes in the leap", leap.has(3) and not leap.has(0), leap.keys())

	# size changes keep the feet on the ground and the bar above the head
	for scale_up: float in [0.62, 1.0, 1.65]:
		var e := _lone(game, func() -> Enemy: return game.spawner.spawn("ash_wolf", game.player.position + Vector2(500, 0), scale_up))
		var foot := e.position + (Art.anchor(e._key) + e.offset) * e.scale
		check("feet touch the ground at %.2f" % scale_up, foot.distance_to(e.position) < e.radius, foot - e.position)
		check("head and chest are in place at %.2f" % scale_up, e.top_y() < e.body_center().y and e.body_center().y < e.position.y)

	# bosses walk in frames, strike in painted poses, and awaken into other legs
	for n in range(1, 6):
		game.chapter = n
		var e := _lone(game, func() -> Enemy: return game.spawner.spawn_boss())
		e.position = game.player.position + Vector2(700, 0)
		e.brain._wait = 9.0
		var seen := {}
		for i in 60:
			game.tick(1.0 / 60.0)
			seen[e.frame] = true
		check("boss %d walks" % n, e._key == "foes/boss/ch%d" % n and seen.size() >= 4, [e._key, seen.size()])
		e.position = game.player.position + Vector2(20, 0)
		game.tick(1.0 / 60.0)
		check("boss %d stands when close" % n, e._key == "boss/ch%d/idle" % n and e.hframes == 1, e._key)
		e.brain._wait = 0.0
		_ticks(game, 0.1)
		check("boss %d winds up" % n, e._key == "boss/ch%d/windup" % n, e._key)
		e.hp = e.max_hp * 0.3
		_ticks(game, 0.1)
		check("boss %d awakens" % n, e._key == "boss/ch%d/awakened_act" % n, e._key)
		e.position = game.player.position + Vector2(700, 0)
		e.brain._busy = 0.0
		e.brain._pose_time = 0.0
		e.brain._wait = 9.0
		_ticks(game, 0.5)
		check("boss %d walks on new legs" % n, e._key == "foes/boss/ch%d_awake" % n, e._key)
	# mini-bosses: every blow shows something, then they fall
	game.chapter = 1
	for id: String in Db.MINIBOSSES:
		var e := _lone(game, func() -> Enemy: return game.spawner.spawn_miniboss(id))
		for move: String in e.info.moves:
			e.position = game.player.position + Vector2(260, 0)
			e.brain._wait = 9.0
			_ticks(game, 0.3)
			e.brain.call("_" + move)
			var struck := false
			for i in 100:
				game.tick(1.0 / 60.0)
				struck = struck or e._key == "miniboss/" + str(e.info.poses.get(move, "-")) or (e._key == e.walk_key and e.frame == 13)
			check("%s strikes: %s" % [id, move], struck, e._key)
			_ticks(game, 1.5)
		check(id + " looks at the hero", signf(e.scale.x) == signf(game.player.position.x - e.position.x) * e.info.get("looks", 1), [e.scale.x, e.position.x - game.player.position.x])
		game.strike(e, 1e10, "fireball", game.player.position, 0.0)
		check(id + " falls", not e.alive and e._key == e.walk_key and int(Art.info(e.walk_key).fall) == 4)
		_ticks(game, 0.9)
		check(id + " lies down", e.frame >= 10 + int(Art.info(e.walk_key).hit) + 3, e.frame)
	await _close(game)


# ------------------------------------------------------------- blows of the bosses
## Somebody who needs 0.45 s to notice a mark can walk out of every blow.
func _test_dodge() -> void:
	_fresh()
	var game := await _new_game()
	game.set_process(false)
	var cases: Array = []
	for n: int in Db.BOSSES:
		cases.append([str(n), n, Db.BOSSES[n].moves, false])
		cases.append([str(n), n, Db.BOSSES[n].awake, true])
	for id: String in Db.MINIBOSSES:
		cases.append([id, 3, Db.MINIBOSSES[id].moves, false])
	var all := 0
	var landed := 0
	for c: Array in cases:
		game.chapter = c[1]
		for move: String in c[2]:
			if move in Dodger.CREATURES:
				continue
			var hit := 0
			for i in 12:
				hit += int(Dodger.meet(game, c[0], c[3], move, 0.45, 330) > 0)
			all += 12
			landed += hit
			check("%s%s %s can be dodged" % [c[0], " awake" if c[3] else "", move], hit <= 5, "%d of 12 landed" % hit)
	check("a dodging hero is seldom struck", landed < all * 0.1, "%d of %d" % [landed, all])
	print("DODGE %d of %d blows landed" % [landed, all])
	await _close(game)


## The vine strikes what it touches, once, and nothing beyond its reach.
func _test_whip() -> void:
	_fresh()
	var game := await _new_game()
	game.set_process(false)
	for level in [1, 4, Db.WEAPON_EVOLVED]:
		var reach: float = Db.WEAPONS.whip.area[level - 1]
		var first := _lone(game, func() -> Enemy: return game.spawner.spawn("ash_wolf", game.arena.center + Vector2(reach * 0.6, 0)))
		game.player.position = game.arena.center
		var foes: Array[Enemy] = [first]
		for place: Vector2 in [Vector2(-reach * 0.7, 0), Vector2(0, -reach * 0.7), Vector2(0, reach * 0.7), Vector2(reach + 90, 0), Vector2(-reach - 90, 0)]:
			foes.append(game.spawner.spawn("ash_wolf", game.arena.center + place))
		for e in foes:
			e.speed = 0.0
			e.max_hp = 1e6
			e.hp = 1e6
		_ticks(game, 0.05)
		game.arsenal._whip(level - 1)
		_ticks(game, 0.7)
		var name := "whip %d" % level
		var dmg: float = Db.WEAPONS.whip.dmg[level - 1]
		var lost := foes.map(func(e: Enemy) -> float: return 1e6 - e.hp)
		check(name + " strikes ahead", lost[0] > 0.0, lost)
		check(name + " strikes behind only with a second vine or all round", (lost[1] > 0.0) == (level > 1), lost)
		if level == Db.WEAPON_EVOLVED:
			check(name + " strikes all round", lost[2] > 0.0 and lost[3] > 0.0, lost)
		check(name + " does not reach beyond its tip", lost[4] == 0.0 and lost[5] == 0.0, lost)
		check(name + " strikes each foe once a vine", lost.max() <= dmg * 2.6 * Db.WEAPONS.whip.count[level - 1], lost)
		check(name + " is gone again", game.arsenal._lashes.is_empty() and game.arsenal.get_children().filter(func(n: Node) -> bool: return n is Lash and not n.is_queued_for_deletion()).is_empty())
	# a chapter that ends in the middle of a crack leaves nothing behind
	_lone(game, func() -> Enemy: return game.spawner.spawn("ash_wolf", game.arena.center + Vector2(90, 0)))
	game.player.position = game.arena.center
	_ticks(game, 0.05)
	game.arsenal._whip(3)
	check("two vines crack", game.arsenal._lashes.size() == 2, game.arsenal._lashes.size())
	game.arsenal.clear_transients()
	check("and are cleared away", game.arsenal._lashes.is_empty())
	await _close(game)


func _test_blows() -> void:
	const DT := 1.0 / 60.0
	for key: String in Eruptions.pictures():
		check("picture " + key, Art.has(key))
	for element: String in Eruptions.LOOK:
		check("sound of " + element, Sfx.MIX.has(Eruptions.LOOK[element].sound))
	_fresh()
	var game := await _new_game()
	var harmless := ["summon", "murder", "serpents", "plague"]      # they send creatures or flasks instead
	var cases: Array = []
	for n: int in Db.BOSSES:
		cases.append([n, "", Db.BOSSES[n].moves, false])
		cases.append([n, "", Db.BOSSES[n].awake, true])
	for id: String in Db.MINIBOSSES:
		cases.append([3, id, Db.MINIBOSSES[id].moves, false])
	for c: Array in cases:
		game.chapter = c[0]
		for move: String in c[2]:
			var who: String = "%s%s %s" % [c[1] if c[1] != "" else "boss %d" % c[0], " awake" if c[3] else "", move]
			var e := _lone(game, func() -> Enemy: return game.spawner.spawn_boss() if c[1] == "" else game.spawner.spawn_miniboss(c[1]))
			if c[3]:
				e.brain.awake = true
			game.player.position = game.arena.center
			e.position = game.player.position + Vector2(-190, -130)
			e.brain._wait = 99.0
			game.player.invuln = 1.0e6
			_ticks(game, 0.1)
			game.telegraphs.clear()
			game.fx.clear()
			game.eruptions.clear()
			e.brain.call("_" + move)
			var flying := 0
			var shown := 0.0         # how long the first mark was seen before it struck
			var broke := false
			var stray := 0
			for i in 260:
				var due: Array = game.telegraphs._live.filter(func(g: Dictionary) -> bool: return not g.fired and g.t + DT >= g.delay)
				var before: int = game.eruptions.count()
				game.tick(DT)
				for other: Enemy in game.enemies:
					if other != e and other.alive and move not in harmless:
						other.start_dying(0.01)
				flying += game.shots._live.filter(func(b: Dictionary) -> bool: return b.hostile and b.mode == Shots.Mode.STRAIGHT).size()
				if not due.is_empty():
					if shown == 0.0:
						shown = due[0].delay
					broke = broke or game.eruptions.count() > before or not game.fx._arcs.is_empty()
				for g: Dictionary in game.telegraphs._live:
					stray += int(g.opts.get("owner") != e or not Eruptions.LOOK.has(g.opts.get("fx", "")))
			check(who + ": no bullets", flying == 0, flying)
			check(who + ": every mark has its owner and an element", stray == 0, stray)
			if move not in harmless:
				check(who + ": announced, then breaks out of the floor", shown >= 0.5 and broke, [shown, broke])
			check(who + ": the floor is clear again", game.telegraphs.count() == 0 and game.eruptions.count() == 0, [game.telegraphs.count(), game.eruptions.count()])
	game.player.invuln = 0.0

	# what rises stands on the marked floor, whatever the shape
	game.chapter = 5
	var king := _lone(game, func() -> Enemy: return game.spawner.spawn_boss())
	for shape: String in ["circle", "ring", "fan", "line", "cross", "triple", "spiral", "checker"]:
		for element: String in ["flame", "storm"]:
			game.telegraphs.clear()
			game.eruptions.clear()
			game.telegraphs.add(shape, game.arena.center, 0.7, Vector2(500, 600), 9.0, 1.0)
			var g: Dictionary = game.telegraphs._live[0]
			var spots := game.eruptions.fill(shape, g.node, g.size, element, game.arena.center)
			check("%s fills a %s" % [element, shape], spots.size() >= 4 and spots.all(func(at: Vector2) -> bool: return game.telegraphs.covers(shape, g.node, at)), spots.size())
	# the line starts at the boss and runs along its middle
	game.telegraphs.clear()
	game.telegraphs.add("line", game.arena.center, 0.0, Vector2(200, 600), 9.0, 1.0)
	var line: Dictionary = game.telegraphs._live[0]
	var hit := func(x: float, y: float) -> bool: return game.telegraphs.covers("line", line.node, game.arena.center + Vector2(x, y))
	check("a line runs straight ahead", hit.call(300, 0) and hit.call(300, 30) and hit.call(300, -30) and not hit.call(300, 60) and not hit.call(300, -60))
	game.telegraphs.clear()

	# hurt inside, unhurt outside; ice slows; a breath burns until it ends
	var stand := func(element: String, place: Vector2, opts: Dictionary) -> Array:
		game.telegraphs.clear()
		game.zones.clear()
		game.player.position = game.arena.center + place
		game.player.velocity = Vector2.ZERO
		game.player.hp = game.player.max_hp
		game.player.invuln = 0.0
		game.player._chill = 0.0
		king.position = game.arena.center + Vector2(900, 0)
		king.brain._wait = 99.0
		var o := opts.duplicate()
		o["fx"] = element
		game.telegraphs.add("circle", game.arena.center, 0.0, Vector2(300, 300), 0.3, 5.0, o)
		var blows := 0
		var cold := false
		var last := game.player.hp
		for i in 130:
			game.tick(DT)
			blows += int(game.player.hp < last - 0.5)
			last = game.player.hp
			cold = cold or game.player._chill > 0.0
		return [blows, cold]
	check("fire strikes once", stand.call("flame", Vector2.ZERO, {}) == [1, false])
	check("nobody is hurt beside the mark", stand.call("flame", Vector2(170, 0), {}) == [0, false])
	check("ice strikes and slows", stand.call("ice", Vector2.ZERO, {}) == [1, true])
	check("lightning does not slow", stand.call("storm", Vector2.ZERO, {}) == [1, false])
	check("a held blow goes on hurting", stand.call("flame", Vector2.ZERO, {hold = 1.0})[0] == 2)
	stand.call("flame", Vector2(400, 0), {leave = ["fire", 40.0, 3, 9.0]})
	check("fire stays on the floor", game.zones._live.filter(func(z: Dictionary) -> bool: return z.hostile and z.look == "fire").size() == 3)

	# a crowd of shooters does not fill the air, least of all beside a boss
	for boss_there: bool in [false, true]:
		game.chapter = 3
		var e := _lone(game, func() -> Enemy: return game.spawner.spawn_boss())
		if not boss_there:
			e.start_dying(0.01)
			game.boss = null
		else:
			e.brain._wait = 99.0
		for i in 40:
			game.spawner.spawn("candle_ghost", game.player.position + Vector2.from_angle(TAU * i / 40.0) * 330.0)
		var most := 0
		var sent := 0
		for i in 600:
			game.player.invuln = 1.0
			for ghost: Enemy in game.enemies:
				ghost.hp = ghost.max_hp
			game.tick(DT)
			var now := game.shots._live.filter(func(b: Dictionary) -> bool: return b.hostile).size()
			sent += maxi(0, now - most)
			most = maxi(most, now)
		var limit: int = Db.SHOTS.boss if boss_there else Db.SHOTS.horde
		check("forty shooters keep to %d shots%s" % [limit, " beside a boss" if boss_there else ""], sent > 0 and most <= limit + 1, most)
	king = _lone(game, func() -> Enemy: return game.spawner.spawn_boss())

	# a boss that falls takes its blows with it
	king.brain._meteors()
	_ticks(game, 0.5)
	check("meteors are on their way", game.shots._live.any(func(b: Dictionary) -> bool: return b.foe))
	game.strike(king, 1.0e12, "test", game.player.position, 0.0)
	_ticks(game, 1.5)
	check("a fallen boss leaves no blow behind", game.telegraphs.count() == 0 and game.zones._live.is_empty() and not game.shots._live.any(func(b: Dictionary) -> bool: return b.hostile or b.foe))
	await _close(game)


# ------------------------------------------------------------ the lucky monsters
func _test_lucky() -> void:
	const DT := 1.0 / 60.0
	_fresh()
	var game := await _new_game()
	var kinds: Array = Db.LUCKY_KINDS.keys()
	for kind: String in kinds:
		var m: Dictionary = Art.info("foes/lucky/" + kind)
		check(kind + " runs", m.walk == 10 and m.stride > 60.0 and Art.tex("foes/lucky/" + kind).get_size() == Vector2(m.size[0] * m.cols, m.size[1] * m.rows))
		for part: String in ["greet", "rest", "hurt", "down", "burst", "circle", "pillar", "jackpot", "ring", "remains", "soul", "charm", "print"]:
			check("%s has its %s" % [kind, part], Art.has("lucky/%s/%s" % [kind, part]))
		check(kind + " has a way out", Art.has("lucky/%s/%s" % [kind, "smoke" if kind == "toad" else "vortex"]))
		check(kind + " leaves a crystal", Db.PICKUPS.has("crystal_" + kind) and Art.has("pickups/crystal_" + kind))
		check(kind + " loads ahead", Spawner.lucky_pictures(kind).all(func(key: String) -> bool: return Art.has(key)) and Spawner.lucky_pictures(kind).size() >= 15)
	var tally := {}
	# how often it comes: one roll per chapter, 1 in 10, more with luck
	check("the chance is 10%", is_equal_approx(game.spawner.lucky_chance(), 0.10), game.spawner.lucky_chance())
	for luck: float in [0.0, 0.4]:
		game.build.base = {luck = luck}
		var came := 0
		var early := 0
		for i in 4000:
			game.spawner.begin(1)
			game.spawner._elites.clear()
			game.spawner._minis.clear()
			game.spawner._swarms.clear()
			game.spawner._debt = -9999.0
			var before := game.lucky_seen
			game.time = Db.LUCKY.from - 0.1
			game.spawner.tick(0.0)
			early += game.lucky_seen - before
			game.time = Db.LUCKY.to + 0.1
			for k in 3:
				game.spawner.tick(0.0)
			came += game.lucky_seen - before
			if game.lucky != null:
				tally[game.lucky.kind] = tally.get(game.lucky.kind, 0) + 1
				game.lucky.alive = false
				game._bury(0.0)
		var want := 0.10 * (1.0 + luck)
		check("it comes in %d%% of chapters" % roundi(want * 100.0), absf(came / 4000.0 - want) < 0.018, came / 4000.0)
		check("never before its time", early == 0, early)
	game.build.base = {}
	game.fx.clear()
	check("each of the three gets its turn", tally.size() == 3 and tally.values().min() > 0.75 * tally.values().max() - 20, tally)
	for e: Enemy in game.enemies:
		game._recycle(e)
	game.enemies = []
	game._dying.clear()

	# it runs, harms nobody, stays on the map and near the view, and leaves
	for n in range(1, 6):
		game.chapter = n
		for corner: Vector2 in [Vector2(0.5, 0.5), Vector2(0.02, 0.03), Vector2(0.97, 0.5)]:
			var kind: String = kinds[(n + int(corner.x * 10.0)) % 3]
			var e := _lone(game, func() -> Enemy: return game.spawner.spawn_lucky(kind))
			game.player.position = game.arena.clamp_inside(Db.MAP_SIZE * corner)
			game.lucky = null
			e.alive = false
			game._bury(0.0)
			e = game.spawner.spawn_lucky(kind)
			var seen := {}
			e.max_hp = 1.0e9
			e.hp = e.max_hp
			var label := "%s in chapter %d at %s: " % [kind, n, corner]
			var first := e.position.distance_to(game.player.position)
			var hp := game.player.hp
			var nearest := INF
			var farthest := 0.0
			var outside := 0.0
			var time := 0.0
			var way := 0.0
			while game.lucky != null and time < 20.0:
				var was := e.position
				game.tick(DT)
				time += DT
				if game.lucky != null:
					seen[e._key.get_file() if e._strip.is_empty() else "run"] = true
					way += was.distance_to(e.position)
					nearest = minf(nearest, e.position.distance_to(game.player.position))
					farthest = maxf(farthest, e.position.distance_to(game.player.position))
					outside = maxf(outside, e.position.distance_to(game.arena.clamp_inside(e.position)))
			check(label + "turns up a run away", first > 200.0 and first < 480.0, first)
			check(label + "stays 12 seconds", absf(time - Db.LUCKY.stay) < 0.1, time)
			check(label + "runs about", way > 700.0, way)
			check(label + "keeps its distance", nearest > 110.0 and farthest < 620.0, [nearest, farthest])
			check(label + "greets, runs, rests and leaves", seen.has("greet") and seen.has("run") and seen.has("rest") and (seen.has("leave") or kind == "toad") and not seen.has("hurt"), seen.keys())
			check(label + "stays on the map", outside < 12.0, outside)
			check(label + "does no harm", is_equal_approx(game.player.hp, hp), [hp, game.player.hp])
			check(label + "fades without a reward", not e.alive and game.pickups.count() == 0 and game.lucky_caught == 0)

	# a hero who gives chase gets there
	game.chapter = 1
	var reached := 0
	for i in 12:
		var e := _lone(game, func() -> Enemy: return game.spawner.spawn_lucky(kinds[i % 3]))
		var close := false
		while game.lucky != null and not close:
			game.player.position = game.arena.push_out(game.arena.clamp_inside(game.player.position + game.player.position.direction_to(e.position) * Db.PLAYER.speed * DT), Db.PLAYER.radius)
			game.tick(DT)
			close = e.position.distance_to(game.player.position) < Db.MELEE.reach
		reached += int(close)
	check("it can be run down", reached >= 10, reached)

	# the countdown waits while it is frozen; blows shed coins; death pays out
	var e := _lone(game, func() -> Enemy: return game.spawner.spawn_lucky("weasel"))
	game.freeze_time = 2.0
	var left := e.left
	_ticks(game, 1.0)
	check("the clock stops with the pocket watch", is_equal_approx(e.left, left) and game.lucky == e, [left, e.left])
	game.freeze_time = 0.0
	e.max_hp = 800.0
	e.hp = 800.0
	game.strike(e, 40.0, "fireball", game.player.position, 0.0)
	check("a scratch sheds nothing", game.pickups._coins == int(e.hp < 700.0), [e.hp, game.pickups._coins])
	while e.hp > 420.0:
		game.strike(e, 40.0, "fireball", game.player.position, 0.0)
	check("a coin for every eighth", game.pickups._coins == floori((800.0 - e.hp) / 100.0), [e.hp, game.pickups._coins])
	game.tick(DT)
	check("it looks hurt", e._key == "lucky/weasel/hurt", e._key)
	var gold := game.gold + game.pickups.loose_gold()
	var chests := 0
	game.strike(e, 1.0e6, "fireball", game.player.position, 0.0)
	check("caught", game.lucky == null and game.lucky_caught == 1 and not e.alive and e._key == "lucky/weasel/down", e._key)
	var level := game.level
	check("it leaves its crystal", game.pickups._live.any(func(q: Dictionary) -> bool: return q.id == "crystal_weasel"))
	game.collect("crystal_weasel", game.player.position)
	check("the crystal is worth a level", game.level == level + 1, [level, game.level])
	var paid := game.gold + game.pickups.loose_gold() - gold
	check("twenty coins and what was left in the sack", paid >= Db.LUCKY.coins * game.coin_worth() and paid <= (Db.LUCKY.coins + 8) * game.coin_worth(), paid)
	game.pickups.vacuum()
	_ticks(game, 3.0)
	check("all of it reaches the purse", game.gold >= paid, [game.gold, paid])
	for i in 600:
		game.pickups.clear()
		game.fx.clear()
		var again := _lone(game, func() -> Enemy: return game.spawner.spawn_lucky(kinds[i % 3]))
		game.strike(again, 1.0e12, "fireball", game.player.position, 0.0)
		chests += int(game.pickups.has_chest())
	check("a legendary chest now and then", chests > 30 and chests < 95, chests)

	# weapons go for it; the boss's death and the next chapter leave no trace
	e = _lone(game, func() -> Enemy: return game.spawner.spawn_lucky("hyena"))
	var other := game.spawner.spawn("skeleton_knight", game.player.position + Vector2(60, 0))
	e.position = game.player.position + Vector2(-200, 0)
	game.grid.rebuild(game.enemies)
	check("in reach it is the first target", game.arsenal._aim(400.0) == e and game.arsenal._aim(150.0) == other,
		[game.lucky == e, e.position - game.player.position, other.position - game.player.position, game.arsenal._aim(400.0) == e, game.arsenal._aim(150.0)])
	game.start_chapter(2)
	check("a new chapter starts without it", game.lucky == null and game.enemies.is_empty())
	e = game.spawner.spawn_lucky("toad")
	game.spawner.spawn_boss()
	game.strike(game.boss, 1.0e9, "fireball", game.player.position, 0.0)
	game.tick(DT)
	check("it goes down with the boss", game.lucky == null)
	_close(game)
