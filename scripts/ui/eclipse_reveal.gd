class_name EclipseReveal
extends Control

var _k := 0.0
var _burn := 0.0


func play(result: Dictionary) -> void:
	var t := create_tween()
	t.tween_property(self, "_k", 1.0, 1.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_property(self, "_burn", 1.0, 0.35)
	await t.finished
	var box := Vector2(520, 780)
	var card := Ui.picture(Art.tex("cards/eclipse"), box)
	card.position = size * 0.5 - box * 0.5 - Vector2(0, 40)
	add_child(card)
	Ui.pop_in(card)
	var line := Ui.label("일식 군주" if not result.dupe else "일식 군주\n영혼석 +%s" % Ui.commas(result.stones), 52, Ui.GOLD, Ui.TITLE)
	line.position = Vector2(0, size.y * 0.5 + 360)
	line.size = Vector2(size.x, 120)
	add_child(line)
	Ui.pop_in(line, 0.25)
	await get_tree().create_timer(2.4).timeout


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.012, 0.018, 0.97))
	var c := size * 0.5 - Vector2(0, 40)
	var r := 190.0
	var sun := Color(0.98, 0.62, 0.28)
	for i in 5:
		draw_circle(c, r + 14.0 + i * 13.0 + _burn * 30.0, Color(sun.r, sun.g * 0.7, sun.b * 0.5, 0.10 * (0.5 + _burn * 0.5)))
	draw_circle(c, r, sun)
	draw_circle(c + Vector2(lerpf(-430.0, 0.0, _k), lerpf(-90.0, 0.0, _k)), r * 0.965, Color(0.02, 0.012, 0.018))
	if _burn > 0.0:
		for i in 28:
			var a := TAU * i / 28.0 + _k
			var l := r * (0.18 + 0.22 * absf(sin(i * 2.7))) * _burn
			draw_line(c + Vector2.from_angle(a) * r, c + Vector2.from_angle(a) * (r + l), Color(1.0, 0.7, 0.35, 0.7), 3.0, true)
