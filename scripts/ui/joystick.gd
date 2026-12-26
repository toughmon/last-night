class_name Joystick
extends Control
## One-finger floating stick: it appears wherever the thumb lands and follows
## when the thumb drags past its rim.

const REACH := 78.0

var value := Vector2.ZERO
var _finger := -1
var _origin := Vector2.ZERO
var _tip := Vector2.ZERO


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed and _finger < 0:
			_finger = event.index
			_origin = event.position
			_tip = event.position
			queue_redraw()
		elif not event.pressed and event.index == _finger:
			release()
	elif event is InputEventScreenDrag and event.index == _finger:
		_tip = event.position
		var d := _tip - _origin
		if d.length() > REACH:
			_origin = _tip - d.normalized() * REACH
			d = _tip - _origin
		value = d / REACH if d.length() > 7.0 else Vector2.ZERO
		queue_redraw()


func release() -> void:
	_finger = -1
	value = Vector2.ZERO
	queue_redraw()


func _draw() -> void:
	if _finger < 0:
		return
	draw_circle(_origin, REACH + 12, Color(0.05, 0.04, 0.06, 0.34))
	draw_arc(_origin, REACH + 12, 0, TAU, 56, Color(0.82, 0.68, 0.42, 0.55), 2.5, true)
	draw_arc(_origin, REACH + 4, 0, TAU, 56, Color(0.82, 0.68, 0.42, 0.22), 1.5, true)
	draw_circle(_tip, 31, Color(0.10, 0.08, 0.10, 0.72))
	draw_arc(_tip, 31, 0, TAU, 40, Color(0.90, 0.74, 0.46, 0.85), 3.0, true)
