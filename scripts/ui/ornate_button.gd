class_name OrnateButton
extends Button
## Button dressed in the timer-panel frame. Sounds and press feedback included.

var _frame: NineFrame
var _primary := false


func build(label_text: String, min_size: Vector2, font_size: int, primary: bool) -> void:
	_primary = primary
	text = label_text
	custom_minimum_size = min_size
	size = min_size
	focus_mode = Control.FOCUS_NONE
	for state: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	add_theme_font_override("font", Ui.HEAVY)
	add_theme_font_size_override("font_size", font_size)
	add_theme_color_override("font_color", Ui.GOLD if primary else Ui.PARCHMENT)
	add_theme_color_override("font_hover_color", Color(1.0, 0.93, 0.78))
	add_theme_color_override("font_pressed_color", Color(1.0, 0.93, 0.78))
	add_theme_color_override("font_disabled_color", Color(0.45, 0.42, 0.40))
	add_theme_color_override("font_outline_color", Color(0.04, 0.03, 0.04, 0.95))
	add_theme_constant_override("outline_size", 6)
	_frame = Ui.frame("ui/panel", Vector4(72, 34, 72, 34), minf(0.62, min_size.y / 140.0))
	_frame.show_behind_parent = true
	Ui.full(_frame)
	add_child(_frame)
	pressed.connect(func() -> void: Sfx.ui("click"))
	button_down.connect(_feedback.bind(0.96))
	button_up.connect(_feedback.bind(1.0))
	_restyle()


func _feedback(to: float) -> void:
	pivot_offset = size * 0.5
	create_tween().tween_property(self, "scale", Vector2(to, to), 0.07)


func set_enabled(on: bool) -> void:
	disabled = not on
	_restyle()


func _restyle() -> void:
	if disabled:
		_frame.tint = Color(0.55, 0.52, 0.52)
	else:
		_frame.tint = Color(1.35, 0.92, 0.82) if _primary else Color(1.1, 1.08, 1.05)
