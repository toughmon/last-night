class_name SettingsScreen
extends MenuScreen


func heading() -> String:
	return "설정"


func backdrop_chapter() -> int:
	return 2


func compose() -> void:
	var box := Ui.panel()
	box.position = Vector2(50, 150)
	box.size = Vector2(620, 620)
	stage.add_child(box)
	_slider("배경음악", "bgm", 200)
	_slider("효과음", "sfx", 310)
	_toggle("화면 흔들림", "shake", 440)
	_toggle("피해 숫자 표시", "numbers", 540)
	_toggle("진동", "vibrate", 640)
	text("이동  화면 드래그 · WASD · 방향키\n일시정지  ESC · P", Vector2(0, 800), Vector2(720, 80), 23, Ui.DIM.lightened(0.1))
	text("글꼴 나눔명조 · 송명 (SIL Open Font License)", Vector2(0, 1200), Vector2(720, 30), 18, Ui.DIM)


func _slider(title: String, key: String, y: float) -> void:
	text(title, Vector2(96, y), Vector2(200, 50), 28, Ui.PARCHMENT, Ui.HEAVY, HORIZONTAL_ALIGNMENT_LEFT)
	var s := HSlider.new()
	s.min_value = 0.0
	s.max_value = 1.0
	s.step = 0.05
	s.value = Save.options[key]
	s.position = Vector2(300, y + 6)
	s.size = Vector2(320, 40)
	s.focus_mode = Control.FOCUS_NONE
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.1, 0.08, 0.09)
	track.border_color = Color(0.5, 0.4, 0.25)
	track.set_border_width_all(2)
	track.set_content_margin_all(7)
	track.set_corner_radius_all(3)
	s.add_theme_stylebox_override("slider", track)
	var fill := track.duplicate() as StyleBoxFlat
	fill.bg_color = Color(0.52, 0.12, 0.11)
	s.add_theme_stylebox_override("grabber_area", fill)
	s.add_theme_stylebox_override("grabber_area_highlight", fill)
	var knob := _knob()
	for state: String in ["grabber", "grabber_highlight"]:
		s.add_theme_icon_override(state, knob)
	s.value_changed.connect(func(v: float) -> void:
		Save.options[key] = v
		Sfx.apply_volume())
	s.drag_ended.connect(func(_changed: bool) -> void:
		Save.store()
		Sfx.ui("click"))
	stage.add_child(s)


func _knob() -> ImageTexture:
	var img := Image.create(38, 38, false, Image.FORMAT_RGBA8)
	for y in 38:
		for x in 38:
			var d := absf(x - 18.5) + absf(y - 18.5)   # a small diamond
			img.set_pixel(x, y, Color(0.92, 0.75, 0.43) if d < 14.0 else (Color(0.08, 0.05, 0.05) if d < 18.0 else Color(0, 0, 0, 0)))
	return ImageTexture.create_from_image(img)


func _toggle(title: String, key: String, y: float) -> void:
	text(title, Vector2(96, y), Vector2(300, 66), 28, Ui.PARCHMENT, Ui.HEAVY, HORIZONTAL_ALIGNMENT_LEFT)
	var b := Ui.button("켜짐" if Save.options[key] else "꺼짐", Vector2(150, 66), 25)
	b.position = Vector2(470, y)
	b.pressed.connect(func() -> void:
		Save.options[key] = not Save.options[key]
		b.text = "켜짐" if Save.options[key] else "꺼짐"
		Save.store())
	stage.add_child(b)
