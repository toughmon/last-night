class_name CodexScreen
extends MenuScreen
## Weapon lines, their three stages and the relic each one needs.


func heading() -> String:
	return "진화 도감"


func backdrop_chapter() -> int:
	return 3


func compose() -> void:
	text("무기를 Lv.6까지 키우고 짝이 되는 유물을 지니면\n레벨업이나 상자에서 최종 진화한다", Vector2(0, 104), Vector2(720, 64), 22, Ui.DIM.lightened(0.15))
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(20, 184)
	scroll.size = Vector2(680, 1070)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	stage.add_child(scroll)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 10)
	list.custom_minimum_size.x = 668
	scroll.add_child(list)
	for id: String in Db.WEAPONS:
		list.add_child(_row(id))


func _row(id: String) -> Control:
	var w: Dictionary = Db.WEAPONS[id]
	var row := Control.new()
	row.custom_minimum_size = Vector2(668, 168)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	var back := Ui.panel(0.7)
	Ui.full(back)
	row.add_child(back)
	_put(row, Ui.label(w.desc, 20, Ui.DIM.lightened(0.2)), Vector2(24, 132), Vector2(620, 26))
	var x := 18.0
	for i in 3:
		var level: int = [1, 4, 7][i]
		var icon := Ui.picture(Db.weapon_icon(id, level), Vector2(84, 84))
		_put(row, icon, Vector2(x + 28, 14), Vector2(84, 84))
		_put(row, Ui.label(w.names[i], 18, Ui.GOLD if i == 2 else Ui.PARCHMENT, Ui.HEAVY), Vector2(x - 4, 100), Vector2(150, 26))
		x += 150
		if i < 2:
			_put(row, Ui.label("›", 34, Ui.DIM), Vector2(x - 24, 34), Vector2(30, 40))
	_put(row, Ui.label("+", 34, Ui.DIM), Vector2(472, 34), Vector2(30, 40))
	_put(row, Ui.picture(Db.passive_icon(w.pair), Vector2(78, 78)), Vector2(530, 17), Vector2(78, 78))
	_put(row, Ui.label(Db.PASSIVES[w.pair].name, 18, Color(0.72, 0.80, 0.92), Ui.HEAVY), Vector2(488, 100), Vector2(162, 26))
	return row


func _put(row: Control, c: Control, at: Vector2, box: Vector2) -> void:
	c.position = at
	c.size = box
	row.add_child(c)
