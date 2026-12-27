extends Node
## Switches between the menus and a run.

const GAME := preload("res://scenes/game.tscn")

var _screen: Node
var _pilot_args: Dictionary = {}


func _ready() -> void:
	get_tree().set_auto_accept_quit(true)
	# test switches exist in debug builds only
	for arg in OS.get_cmdline_user_args() if OS.is_debug_build() else PackedStringArray():
		var kv := arg.trim_prefix("--").split("=")
		_pilot_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if _pilot_args.has("tour"):
		add_child(load("res://scripts/debug/tour.gd").new())
	elif _pilot_args.has("hero"):
		add_child(load("res://scripts/debug/hero_sheet.gd").new(_pilot_args))
	elif _pilot_args.has("dodge"):
		add_child(load("res://scripts/debug/dodge_check.gd").new(_pilot_args))
	elif _pilot_args.has("blows"):
		add_child(load("res://scripts/debug/blow_sheet.gd").new(_pilot_args))
	elif _pilot_args.has("foes"):
		add_child(load("res://scripts/debug/foe_sheet.gd").new(_pilot_args))
	elif _pilot_args.has("test"):
		add_child(load("res://scripts/debug/tests.gd").new())
	elif _pilot_args.has("autoplay"):
		play()
	else:
		home()


func _show(node: Node) -> Node:
	if _screen != null:
		_screen.queue_free()
	_screen = node
	add_child(node)
	return node


func home() -> void:
	get_tree().paused = false
	Sfx.music("title")
	var t := TitleScreen.new()
	t.start_pressed.connect(play)
	t.open_pressed.connect(open)
	_show(t)


func open(which: String) -> void:
	var s: MenuScreen
	match which:
		"skins":
			s = SkinsScreen.new()
			s.open_pressed.connect(open)
		"gacha":
			s = GachaScreen.new()
		"codex":
			s = CodexScreen.new()
		"upgrades":
			s = UpgradeScreen.new()
		_:
			s = SettingsScreen.new()
	s.closed.connect(home)
	_show(s)


func play() -> void:
	get_tree().paused = false
	var g: Game = GAME.instantiate()
	if _pilot_args.has("autoplay"):
		g.pilot = Autopilot.new(g, _pilot_args)
	g.run_ended.connect(_on_run_ended)
	g.quit_requested.connect(home)
	_show(g)


func _on_run_ended(result: Dictionary) -> void:
	if _pilot_args.has("autoplay"):
		return
	var r := ResultScreen.new()
	r.result = result
	r.retry_pressed.connect(play)
	r.closed.connect(home)
	r.open_pressed.connect(open)
	Sfx.music("title")
	_show(r)
