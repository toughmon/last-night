extends Node2D
## Soft contact shadows for everything that stands on the floor, in one draw list.

var game: Game
var _blob: Texture2D
var _light: Texture2D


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


func _draw() -> void:
	var view := game.view_rect(120.0)
	var hero := game.player.position - Vector2(0, 26)
	draw_texture_rect(_light, Rect2(hero - Vector2(230, 170), Vector2(460, 340)), false)
	for e: Enemy in game.enemies:
		if view.has_point(e.position):
			var w := e.radius * (2.5 if not e.flying else 1.9)
			draw_texture_rect(_blob, Rect2(e.position.x - w * 0.5, e.position.y + e.radius * 0.5 - w * 0.19 + (8.0 if e.flying else 0.0), w, w * 0.38), false, Color(1, 1, 1, 0.9 if not e.flying else 0.6))
	var p := game.player.position
	draw_texture_rect(_blob, Rect2(p.x - 38, p.y - 2, 76, 28), false)
