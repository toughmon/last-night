extends Node
## Rule checks for the whole game. Every group is independent:
##   godot --headless --path . -- --test=all --profile=C:/tmp/test.json
##   groups: gacha, build, save, content, input, flow

var _ok := 0
var _bad := 0
var _main: Node


func _ready() -> void:
	_main = get_parent()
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
	for group: String in ["gacha", "build", "save", "content", "input", "flow"]:
		if which == "all" or which == group:
			await call("_test_" + group)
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
		check(id + " partner link is mutual", Db.partner_of(w.pair) == id)
		for field: String in w:
			if w[field] is Array and field != "names":
				check("%s.%s has seven levels" % [id, field], w[field].size() == 7, w[field].size())
	var partners: Dictionary = {}
	for id: String in Db.WEAPONS:
		partners[Db.WEAPONS[id].pair] = true
	check("twelve weapons use twelve different partners", Db.WEAPONS.size() == 12 and partners.size() == 12 and Db.PASSIVES.size() == 12)
	for s in 300:
		var b := Build.new()
		b.rng.seed = s
		b.weapons.mace = 1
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
	var need: Array = []
	for id: String in Db.WEAPONS:
		need.append_array(["icons/%s_1" % id, "icons/%s_2" % id, "icons/%s_3" % id])
	for id: String in Db.PASSIVES:
		need.append("icons/" + id)
	for id: String in Db.PICKUPS:
		need.append("pickups/" + id)
	for id: String in Db.AFFIXES:
		need.append("icons/affix/" + id)
	for id: String in Db.ENEMIES:
		need.append("enemies/ch%d/%s" % [Db.ENEMIES[id].ch, id])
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
	for entry: Array in [["스킨", SkinsScreen], ["진화 도감", CodexScreen], ["설정", SettingsScreen], ["뽑기", GachaScreen]]:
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
	check("a card gives its upgrade and play goes on", not get_tree().paused and (owned == 2 or game.build.weapons.mace == 2), [owned, game.build.weapons])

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
	game.build.weapons = {mace = 6, rune = 3}
	game.level = 12
	for n in range(1, 6):
		check("chapter %d begins" % n, game.chapter == n and game.state == Game.State.PLAY, [game.chapter, game.state])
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
			for i in 60 * 16:
				game.tick(1.0 / 60.0)
				if game.chapter == n + 1:
					break
			check("chapter %d follows" % (n + 1), game.chapter == n + 1 and game.enemies.size() < 10)
			check("level, weapons and health carry over", game.level >= level and game.build.weapons.mace >= 6 and game.player.hp >= hp_before - 0.01, [hp_before, game.player.hp])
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
		if is_instance_valid(game) and not game._stones_paid:
			game.tick(1.0 / 60.0)
	await get_tree().process_frame
	check("falling still pays 100", Save.stones - held == 100, Save.stones - held)
	check("defeat screen appears", _main._screen is ResultScreen and not _main._screen.result.cleared)
	await _press("다시 밤으로")
	check("retry starts over at chapter 1", _main._screen is Game and _main._screen.chapter == 1 and _main._screen.level == 1)
	_main.home()
