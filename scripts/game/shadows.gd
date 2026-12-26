extends Node2D
## Soft contact shadows for everything that stands on the floor, in one draw list.

var game: Game
var _blob: Texture2D
var _light: Texture2D
var _dust: Texture2D
var _puffs: Array = []           ## dust kicked up by the hero: [where, drift, age]


func _ready() -> void:
	var g := Gradient.new()
	g.offsets = [0.0, 0.45, 1.0]
	g.colors = [Color(0, 0, 0, 0.62), Color(0, 0, 0, 0.42), Color(0, 0, 0, 0)]
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 128
	t.height = 128
	_blob = t
	var warm := Gradient.new()
	warm.offsets = [0.0, 0.5, 1.0]
	warm.colors = [Color(1.0, 0.78, 0.52, 0.22), Color(1.0, 0.72, 0.46, 0.09), Color(1.0, 0.7, 0.45, 0.0)]
	_light = t.duplicate()
	_light.gradient = warm
	var grit := Gradient.new()
	grit.offsets = [0.0, 0.4, 1.0]
	grit.colors = [Color(0.66, 0.6, 0.53, 0.5), Color(0.62, 0.56, 0.5, 0.26), Color(0.6, 0.55, 0.5, 0.0)]
	_dust = t.duplicate()
	_dust.gradient = grit


func puff(at: Vector2, velocity: Vector2) -> void:
	_puffs.append([at, -velocity * 0.12 + Vector2(randf_range(-8, 8), -6), 0.0])


func tick(dt: float) -> void:
	for i in range(_puffs.size() - 1, -1, -1):
		var p: Array = _puffs[i]
		p[2] += dt / 0.42
		p[0] += p[1] * dt
		if p[2] >= 1.0:
			_puffs.remove_at(i)


func _draw() -> void:
	var view := game.view_rect(120.0)
	var hero := game.player.position - Vector2(0, 26)
	draw_texture_rect(_light, Rect2(hero - Vector2(230, 170), Vector2(460, 340)), false)
	for e: Enemy in game.enemies:
		if view.has_point(e.position):
			var w := e.radius * (2.5 if not e.flying else 1.9)
			draw_texture_rect(_blob, Rect2(e.position.x - w * 0.5, e.position.y + e.radius * 0.5 - w * 0.19 + (8.0 if e.flying else 0.0), w, w * 0.38), false, Color(1, 1, 1, 0.9 if not e.flying else 0.6))
	for p: Array in _puffs:
		var w := lerpf(12.0, 34.0, sqrt(p[2]))
		draw_texture_rect(_dust, Rect2(p[0].x - w * 0.5, p[0].y - w * 0.34, w, w * 0.56), false, Color(1, 1, 1, 1.0 - p[2]))
	# one wide shadow for the cloak, a tight one under each foot
	var p := game.player.position + Vector2(0, Player.GROUND)
	draw_texture_rect(_blob, Rect2(p.x - 40, p.y - 15, 80, 26), false, Color(1, 1, 1, 0.75))
	if not game.player.dead:
		for foot: Vector3 in game.player.rig.feet:
			var near := 1.0 - clampf(foot.z / 14.0, 0.0, 0.75)
			var w := 20.0 + 14.0 * near
			draw_texture_rect(_blob, Rect2(p.x + foot.x - w * 0.5, p.y + foot.y - 5.0, w, 10.0), false, Color(1, 1, 1, near))
