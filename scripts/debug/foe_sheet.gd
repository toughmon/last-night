extends Node2D
## Lays the movements of the creatures out frame by frame, as the game draws them:
##   godot --path . -- --foes=C:/out.png --kinds=ch1,elite,mini,boss,ash_wolf
## Columns: walking at its own pace, a blow, the fall. Bosses strike and lie
## down in painted poses.

const WALKS := 5
const BLOWS := 5
const FALLS := 4

var _args: Dictionary


func _init(args: Dictionary) -> void:
	_args = args


func _ready() -> void:
	var room := get_viewport_rect().size
	var back := ColorRect.new()
	back.color = Color(0.36, 0.37, 0.36)
	back.size = room
	add_child(back)
	var skin := ShaderMaterial.new()
	skin.shader = preload("res://shaders/actor.gdshader")
	var rows: Array = []
	for word: String in _args.get("kinds", "ch1").split(","):
		rows.append_array(_rows(word))
	var columns := WALKS + BLOWS + FALLS
	var cell := Vector2(room.x / columns, room.y / rows.size())
	for r in rows.size():
		var row: Dictionary = rows[r]
		var m: Dictionary = Art.info(row.key)
		var zoom := minf(cell.x * 0.94 / (m.tall * row.data.s * row.mul * 0.9), cell.y * 0.86 / (m.tall * row.data.s * row.mul))
		for c in columns:
			var spot := Node2D.new()
			spot.position = Vector2((c + 0.5) * cell.x, (r + 0.93) * cell.y)
			spot.scale = Vector2.ONE * zoom
			add_child(spot)
			var line := ColorRect.new()
			line.color = Color(0.2, 0.2, 0.2)
			line.position = Vector2(-cell.x * 0.45 / zoom, 0)
			line.size = Vector2(cell.x * 0.9, 1.0) / zoom
			spot.add_child(line)
			var e := Enemy.new()
			e.material = skin
			spot.add_child(e)
			e.setup(row.kind, row.data, row.rank, row.mul, row.key)
			_play(e, c, row)
	for i in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_args.foes)
	get_tree().quit()


func _rows(word: String) -> Array:
	var out: Array = []
	for id: String in Db.ENEMIES:
		if word == "ch%d" % Db.ENEMIES[id].ch or word == id:
			out.append({kind = id, data = Db.ENEMIES[id], rank = Enemy.Rank.NORMAL, mul = 1.0, key = Spawner.strip(id)})
		if word == "elite" and Spawner.elite_strip(id) != Spawner.strip(id):
			out.append({kind = id, data = Db.ENEMIES[id], rank = Enemy.Rank.ELITE, mul = 1.06, key = Spawner.elite_strip(id)})
	if word == "lucky":
		for id: String in Db.LUCKY_KINDS:
			out.append({kind = id, data = Db.LUCKY_KINDS[id], rank = Enemy.Rank.NORMAL, mul = 1.0, key = "foes/lucky/" + id})
	for id: String in Db.MINIBOSSES:
		if word == "mini" or word == id:
			out.append({kind = id, data = Db.MINIBOSSES[id], rank = Enemy.Rank.MINIBOSS, mul = 1.0, key = "foes/mini/" + id})
	for n: int in Db.BOSSES:
		if word == "boss" or word == "boss%d" % n:
			for awake: String in ["", "_awake"]:
				out.append({kind = "boss%d" % n, data = Db.BOSSES[n], rank = Enemy.Rank.BOSS, mul = 1.0, key = "foes/boss/ch%d%s" % [n, awake]})
	return out


func _play(e: Enemy, column: int, row: Dictionary) -> void:
	var step := 1.0 / 60.0
	e._cycle = 0.0
	if column < WALKS:
		for i in 6 * column:
			e._animate(step, e.speed * step)
		e._animate(0.0, 0.0)
		return
	column -= WALKS
	if e.rank == Enemy.Rank.BOSS:
		var folder: String = "boss/%s/" % row.kind.replace("boss", "ch")
		var poses := ["idle", "windup", "impact", "special", "attack"] if not row.key.ends_with("_awake") else ["awakened", "awakened_act", "", "", ""]
		if column < BLOWS:
			e.visible = poses[column] != "" and Art.has(folder + poses[column])
			if e.visible:
				e.show_pose(folder + poses[column])
			return
		e.show_pose(folder + "defeat")
	elif column < BLOWS and row.key.begins_with("foes/lucky/"):
		e.act(["greet", "rest", "hurt", "leave", "down"][column])
		return
	elif column < BLOWS:
		e.swing()
		for i in int([0.05, 0.2, 0.3, 0.4, 0.52][column] * 60.0):
			e._animate(step, 0.0)
		e.visible = int(Art.info(row.key).hit) > 0
		return
	column -= BLOWS
	e.start_dying(1.0)
	for i in int([0.05, 0.3, 0.55, 0.8][column] * 60.0):
		e.tick_dying(step)
