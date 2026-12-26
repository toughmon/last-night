extends Node2D
## Lays the hero's movements out frame by frame, to judge them by eye:
##   godot --path . -- --hero=C:/out.png --skins=default,rose --show=side,strike [--ground=0]
## show: side, front, back, strike (standing), run (striking on the run), kite (striking backwards),
##   other (hit, throwing, fallen, cheering)

const FRAMES := 10
const MOVES := {side = Vector2(215, 0), front = Vector2(0, 215), back = Vector2(0, -215), strike = Vector2.ZERO, run = Vector2(215, 0), kite = Vector2(-215, 0), other = Vector2.ZERO}

var _args: Dictionary


func _init(args: Dictionary) -> void:
	_args = args


func _ready() -> void:
	var room := get_viewport_rect().size
	var back := ColorRect.new()
	back.color = Color(0.36, 0.37, 0.36)
	back.size = room
	add_child(back)
	var rows: Array = []
	for skin: String in _args.get("skins", "default").split(","):
		for show: String in _args.get("show", "side,front,back,strike").split(","):
			rows.append([skin, show])
	var cell := Vector2(room.x / FRAMES, room.y / rows.size())
	var zoom := minf(cell.x / 118.0, cell.y / 158.0)
	for r in rows.size():
		var velocity: Vector2 = MOVES[rows[r][1]]
		var fight: bool = rows[r][1] in ["strike", "run", "kite"]
		for f in FRAMES:
			var spot := Node2D.new()
			spot.position = Vector2((f + 0.5) * cell.x, (r + 0.9) * cell.y)
			spot.scale = Vector2.ONE * zoom
			add_child(spot)
			var floor_line := ColorRect.new()
			floor_line.color = Color(0.2, 0.2, 0.2)
			floor_line.position = Vector2(-50, 0)
			floor_line.size = Vector2(100, 1)
			spot.add_child(floor_line)
			var rig := HeroRig.new()
			spot.add_child(rig)
			rig.setup(rows[r][0])
			if rows[r][1] == "other":
				_other(rig, rows[r][0], f)
				continue
			var warm := 1.0
			var show_time := f * (0.36 / FRAMES)
			if not fight:
				_run(rig, velocity, warm + show_time)
				continue
			_run(rig, velocity, warm)
			show_time = f * (0.48 / FRAMES)
			rig.wind_up()
			_run(rig, velocity, minf(show_time, HeroRig.WINDUP))
			if show_time > HeroRig.WINDUP:
				rig.strike()
				_run(rig, velocity, show_time - HeroRig.WINDUP)
	for i in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_args.hero)
	get_tree().quit()


func _other(rig: HeroRig, skin: String, f: int) -> void:
	_run(rig, Vector2.ZERO, 1.0)
	if f < 3:
		rig.flinch(0.16)
		_run(rig, Vector2.ZERO, 0.04 + f * 0.04)
	elif f < 7:
		rig.thrust()
		_run(rig, Vector2.ZERO, 0.05 * (f - 2))
	elif f == 7 and Art.has("hero/%s/dead" % skin):
		rig.freeze("hero/%s/dead" % skin)
	elif f == 8 and Art.has("hero/rig/%s/whole_ultimate" % skin):
		rig.freeze("hero/rig/%s/whole_ultimate" % skin)
	elif f >= 7:
		rig.topple()


func _run(rig: HeroRig, velocity: Vector2, time: float) -> void:
	while time > 0.0001:
		var dt := minf(time, 1.0 / 60.0)
		rig.tick(dt, velocity)
		time -= dt
