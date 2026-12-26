class_name GachaCard
extends Control
## A face-down card that turns over to show what was drawn.

var _back: Control
var _front: Control


func build(result: Dictionary, box: Vector2) -> void:
	size = box
	custom_minimum_size = box
	pivot_offset = box * 0.5
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var small := box.x < 200.0
	_back = Control.new()
	Ui.full(_back)
	var bf := Ui.panel(0.5 if small else 0.9)
	Ui.full(bf)
	bf.tint = Color(0.85, 0.78, 1.05)
	_back.add_child(bf)
	var sigil := Ui.picture(Art.tex("decals/summon_circle"), box * 0.72)
	sigil.position = box * 0.14
	_back.add_child(sigil)
	add_child(_back)

	_front = Control.new()
	Ui.full(_front)
	_front.visible = false
	add_child(_front)
	if result.kind == "stones":
		var f := Ui.panel(0.5 if small else 0.9)
		Ui.full(f)
		_front.add_child(f)
		var gem := Ui.picture(Art.tex("pickups/gem_large"), box * 0.5)
		gem.position = Vector2(box.x * 0.25, box.y * 0.16)
		_front.add_child(gem)
		_caption("영혼석\n+%d" % result.stones, box, Ui.VIOLET, 0.68, small)
	else:
		var art := Ui.picture(Art.tex("cards/" + result.skin), box)
		art.stretch_mode = TextureRect.STRETCH_SCALE
		_front.add_child(art)
		if result.dupe:
			art.modulate = Color(0.55, 0.52, 0.56)
			_caption("보유 중\n영혼석 +%s" % Ui.commas(result.stones), box, Ui.VIOLET, 0.38, small)
		else:
			_caption(Db.SKINS[result.skin].name, box, Ui.GOLD if result.kind == "legend" else Ui.PARCHMENT, 0.78, small)


func _caption(message: String, box: Vector2, color: Color, at: float, small: bool) -> void:
	var l := Ui.label(message, 19 if small else 34, color, Ui.HEAVY)
	l.position = Vector2(-10, box.y * at)
	l.size = Vector2(box.x + 20, box.y * 0.22)
	_front.add_child(l)


func flip() -> void:
	var t := create_tween()
	t.tween_property(self, "scale:x", 0.02, 0.12).set_trans(Tween.TRANS_SINE)
	t.tween_callback(func() -> void:
		_back.visible = false
		_front.visible = true)
	t.tween_property(self, "scale:x", 1.0, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
