extends Node
## Opens every menu once and saves a picture of each:
##   godot --path . -- --tour --shots=C:/tmp/out --profile=C:/tmp/p.json

var _out := ""


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			_out = arg.trim_prefix("--shots=")
	_run.call_deferred()


func _shot(id: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_out, id])
	print("TOUR ", id)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _run() -> void:
	var main := get_parent()
	Save.stones = 9000
	Save.gold = 1250
	Save.upgrades = {might = 4, vigor = 3, armor = 1, pickup = 5, crit = 1}
	main.home()
	await _wait(0.8)
	await _shot("title")
	for id: String in ["upgrades", "skins", "codex", "settings", "gacha"]:
		main.open(id)
		await _wait(0.6)
		await _shot(id)
	var g: GachaScreen = main._screen
	g._show_results([{kind = "skin", skin = "rose", dupe = false, stones = 0}])
	await _wait(1.8)
	await _shot("gacha_one")
	main.open("gacha")
	await _wait(0.3)
	g = main._screen
	var ten: Array = []
	for id: String in Db.COMMON_SKINS:
		ten.append({kind = "skin", skin = id, dupe = ten.size() % 3 == 1, stones = 100 if ten.size() % 3 == 1 else 0})
	for n: int in [50, 120, 200]:
		ten.append({kind = "stones", stones = n})
	ten.insert(3, {kind = "legend", skin = "eclipse", dupe = false, stones = 0})
	g._show_results(ten)
	await _wait(0.9)
	await _shot("gacha_backs")
	await _wait(2.0)
	await _shot("gacha_eclipse_a")
	await _wait(1.6)
	await _shot("gacha_eclipse_b")
	await _wait(3.6)
	await _shot("gacha_ten")

	main.play()
	await _wait(0.5)
	var game: Game = main._screen
	game.build.weapons = {fireball = 6, crossbow = 3, holywater = 7, whip = 2}
	game.build.passives[Db.WEAPONS.fireball.pair] = 2
	game.build.passives[Db.WEAPONS.crossbow.pair] = 1
	var passive: String = Db.WEAPONS.fireball.pair
	game.hud.show_level_up([{kind = "evolve", id = "fireball", level = 7}, {kind = "weapon", id = "shield", level = 1}, {kind = "weapon", id = "chain", level = 1}])
	await _wait(0.8)
	await _shot("levelup")
	game.hud.close_modal()
	game.hud.show_chest("chest_legend", [{kind = "weapon", id = "crossbow", level = 4}, {kind = "evolve", id = "fireball", level = 7}, {kind = "passive", id = passive, level = 3}])
	await _wait(1.0)
	await _shot("chest")
	game.hud.close_modal()
	game.hud._on_pause()
	await _wait(0.4)
	await _shot("pause")
	game.hud.close_modal()
	for won: bool in [false, true]:
		main._on_run_ended({cleared = won, chapter = 5 if won else 3, time = 754.0, kills = 2310, level = 34, stones = 2910, gold = 1385,
			damage = {melee = 30120.0, fireball = 91234.0, crossbow = 40210.0, holywater = 22000.0, spear = 9000.0, bell = 3000.0}, weapons = {fireball = 7, crossbow = 5, holywater = 4, spear = 3, bell = 1}, passives = {}})
		await _wait(1.2)
		await _shot("result_won" if won else "result_dead")
	get_tree().quit()
