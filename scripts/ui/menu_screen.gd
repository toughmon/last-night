class_name MenuScreen
extends Control
## Base of the full-screen menus: backdrop, heading, back button and a
## 720 x 1280 stage that stays centred on any window shape.

signal closed

var stage: Control


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Ui.full(self)
	add_child(Ui.backdrop(backdrop_chapter(), 0.80))
	stage = Control.new()
	stage.set_anchors_preset(Control.PRESET_CENTER)
	stage.offset_left = -360
	stage.offset_right = 360
	stage.offset_top = -640
	stage.offset_bottom = 640
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stage)
	var title := Ui.label(heading(), 50, Ui.PARCHMENT, Ui.TITLE)
	title.position = Vector2(150, 26)
	title.size = Vector2(420, 66)
	stage.add_child(title)
	var back := Ui.button("뒤로", Vector2(124, 66), 24)
	back.position = Vector2(16, 28)
	back.pressed.connect(closed.emit)
	stage.add_child(back)
	compose()


func backdrop_chapter() -> int:
	return 1


func heading() -> String:
	return ""


func compose() -> void:
	pass


func text(message: String, at: Vector2, box: Vector2, font_size := 24, color := Ui.PARCHMENT, font: Font = Ui.BODY, align := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l := Ui.label(message, font_size, color, font)
	l.horizontal_alignment = align
	l.position = at
	l.size = box
	stage.add_child(l)
	return l


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		closed.emit()
