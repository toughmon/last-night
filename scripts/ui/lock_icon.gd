class_name LockIcon
extends Control


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _draw() -> void:
	var c := size * 0.5 + Vector2(0, 8)
	var gold := Color(0.85, 0.68, 0.38)
	var dark := Color(0.07, 0.05, 0.06)
	draw_arc(c - Vector2(0, 17), 15, PI, TAU, 20, dark, 12.0, true)
	draw_arc(c - Vector2(0, 17), 15, PI, TAU, 20, gold, 6.0, true)
	draw_rect(Rect2(c - Vector2(25, 19), Vector2(50, 42)), dark)
	draw_rect(Rect2(c - Vector2(22, 16), Vector2(44, 36)), gold)
	draw_circle(c - Vector2(0, 2), 5.5, dark)
	draw_rect(Rect2(c - Vector2(2.5, 1), Vector2(5, 13)), dark)
