extends Node
## Films single boss moves, to judge how they look:
##   godot --path . -- --blows=C:/tmp/out --boss=1 --moves=slam,chain --awake --every=0.12 --skin=frost
## or one of the hero's weapons at the given levels, among dummies:
##   godot --path . -- --blows=C:/tmp/out --weapon=whip --moves=1,4,7 --every=0.034 --for=0.6
## --boss=1..5 or the name of a mini-boss (with --chapter=N for the floor).

var _args: Dictionary
var _game: Game


func _init(args: Dictionary) -> void:
	_args = args


func _ready() -> void:
	seed(int(_args.get("seed", "3")))
	var who: String = _args.get("boss", "1")
	_game = load("res://scenes/game.tscn").instantiate()
	_game.chapter = int(_args.get("chapter", who if who.is_valid_int() else "1"))
	add_child(_game)
	_game.set_process(false)
	_game.player.setup(_game, _args.get("skin", "default"))
	_game.spawner.boss_out = true
	_game.spawner._elites.clear()
	_game.spawner._minis.clear()
	_game.spawner._swarms.clear()
	_game.arsenal.armed = false
	if _args.has("weapon"):
		await _film_weapon(_args.weapon)
		get_tree().quit()
		return
	var e := _game.spawner.spawn_boss() if who.is_valid_int() else _game.spawner.spawn_miniboss(who)
	e.max_hp = 1.0e9
	e.hp = e.max_hp
	if _args.has("awake"):
		e.hp = e.max_hp * 0.3
		_run(1.2)
	var every := float(_args.get("every", "0.12"))
	for move: String in _args.moves.split(","):
		_clear()
		e.position = _game.player.position + Vector2(-190, -150)
		e.brain._wait = 99.0
		e.brain._busy = 0.0
		_run(0.4)
		e.brain.call("_" + move)
		var t := 0.0
		var shot := 0
		while t < float(_args.get("for", "3.4")):
			_run(every)
			t += every
			_game.hud.visible = false
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/%s_%s_%02d.png" % [_args.blows, who, move, shot])
			shot += 1
	get_tree().quit()


func _film_weapon(id: String) -> void:
	var every := float(_args.get("every", "0.034"))
	_game.build.weapons = {}
	for level: String in _args.moves.split(","):
		_clear()
		_run(1.2)
		_game.spawner._debt = -9999.0
		var dummies: Array[Enemy] = []
		for i in 7:
			var e := _game.spawner.spawn("ash_wolf", _game.player.position + Vector2.from_angle(0.3 + TAU * i / 7.0) * (120.0 + 25.0 * (i % 4)))
			e.max_hp = 1.0e9
			e.hp = e.max_hp
			e.speed = 0.0
			dummies.append(e)
		_run(0.1)
		_game.arsenal.call("_" + id, int(level) - 1)
		for shot in int(float(_args.get("for", "0.6")) / every):
			_run(every)
			_game.hud.visible = false
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/%s_%s_%02d.png" % [_args.blows, id, level, shot])


func _clear() -> void:
	_game.telegraphs.clear()
	_game.zones.clear()
	_game.shots.clear()
	_game.fx.clear()
	_game.eruptions.clear()
	for e: Enemy in _game.enemies:
		if e.rank == Enemy.Rank.NORMAL:
			e.start_dying(0.01)


func _run(seconds: float) -> void:
	for i in roundi(seconds * 60.0):
		_game.player.hp = _game.player.max_hp
		_game.tick(1.0 / 60.0)
	_game.shadows.queue_redraw()
	_game.overlay.queue_redraw()
