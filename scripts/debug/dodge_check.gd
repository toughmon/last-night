extends Node
## How often each boss blow lands on somebody who tries to dodge it:
##   godot --headless --path . -- --dodge=1 [--rounds=30] [--awake]      (boss 1..5 or a mini-boss)
## One line per move for quick (0.3 s) and slow (0.45 s) reactions, then whole
## fights of a minute with the boss choosing for itself.

var _args: Dictionary


func _init(args: Dictionary) -> void:
	_args = args


func _ready() -> void:
	seed(7)
	var who: String = _args.dodge
	var awake := _args.has("awake")
	var game: Game = load("res://scenes/game.tscn").instantiate()
	game.chapter = int(who) if who.is_valid_int() else int(_args.get("chapter", "1"))
	add_child(game)
	game.set_process(false)
	var rounds := int(_args.get("rounds", "30"))
	var info: Dictionary = Db.BOSSES[int(who)] if who.is_valid_int() else Db.MINIBOSSES[who]
	for move: String in info.awake if awake else info.moves:
		if move in Dodger.CREATURES:
			continue
		var line := "DODGE %s%s %-9s" % [who, " awake" if awake else "", move]
		for reaction: float in [0.3, 0.45]:
			var hits := 0
			var landed := 0
			for r in rounds:
				var n := Dodger.meet(game, who, awake, move, reaction, 330)
				hits += n
				landed += int(n > 0)
			line += "  %.2fs: %3d%% hit, %.2f blows each" % [reaction, 100 * landed / rounds, float(hits) / rounds]
		print(line)
	var line := "DODGE %s%s fight    " % [who, " awake" if awake else ""]
	for reaction: float in [0.3, 0.45]:
		var hits := 0
		var fights := maxi(2, rounds / 8)
		for r in fights:
			hits += Dodger.meet(game, who, awake, "", reaction, 3600)
		line += "  %.2fs: %.1f blows a minute" % [reaction, float(hits) / fights]
	print(line)
	get_tree().quit()
