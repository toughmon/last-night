class_name NineFrame
extends Control
## Nine-slice picture whose ornaments can be drawn smaller than their pixels.

var tint := Color.WHITE:
	set(v):
		tint = v
		queue_redraw()

var _box := StyleBoxTexture.new()
var _scale := 1.0


func setup(tex: Texture2D, m: Vector4, ornament_scale: float) -> void:
	_box.texture = tex
	_box.texture_margin_left = m.x
	_box.texture_margin_top = m.y
	_box.texture_margin_right = m.z
	_box.texture_margin_bottom = m.w
	_scale = ornament_scale
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(_scale, _scale))
	_box.modulate_color = tint
	draw_style_box(_box, Rect2(Vector2.ZERO, size / _scale))
