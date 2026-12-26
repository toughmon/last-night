class_name OrnateBar
extends Control
## Health, experience or boss bar: fill strip under a hollow painted frame.

## Hollow part of each frame, as fractions of the frame picture.
const HOLLOW := {
	hp = Rect2(0.0949, 0.331, 0.8380, 0.388),
	xp = Rect2(0.0691, 0.240, 0.8619, 0.510),
	boss = Rect2(0.0918, 0.3466, 0.8181, 0.4432),
}

var kind := "hp"
var value := 1.0
var _shown := 1.0
var _ghost := 1.0


func setup(which: String, width: float) -> void:
	kind = which
	var tex := Art.tex("ui/%s_frame" % which)
	custom_minimum_size = Vector2(width, width * tex.get_height() / tex.get_width())
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func advance(dt: float) -> void:
	var before := Vector2(_shown, _ghost)
	_shown = lerpf(_shown, clampf(value, 0.0, 1.0), 1.0 - exp(-dt * 14.0))
	_ghost = _shown if _ghost < _shown else move_toward(_ghost, _shown, dt * 0.45)
	if not before.is_equal_approx(Vector2(_shown, _ghost)):
		queue_redraw()


func snap() -> void:
	_shown = value
	_ghost = value
	queue_redraw()


func _draw() -> void:
	var h: Rect2 = HOLLOW[kind]
	var r := Rect2(h.position * size, h.size * size).grow(1.5)
	draw_rect(r, Color(0.07, 0.05, 0.06, 0.92))
	if kind != "xp" and _ghost > _shown:
		draw_rect(Rect2(r.position, Vector2(r.size.x * _ghost, r.size.y)), Color(0.85, 0.72, 0.52, 0.75))
	var fill := Art.tex("ui/%s_fill" % kind)
	if _shown > 0.002:
		var src := Rect2(0, 0, fill.get_width() * (_shown if kind != "boss" else 1.0), fill.get_height())
		draw_texture_rect_region(fill, Rect2(r.position, Vector2(r.size.x * _shown, r.size.y)), src, Color(1.25, 1.2, 1.2))
	draw_texture_rect(Art.tex("ui/%s_frame" % kind), Rect2(Vector2.ZERO, size), false, Color(1.15, 1.12, 1.1))
