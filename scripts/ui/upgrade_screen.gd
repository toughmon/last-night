class_name UpgradeScreen
extends MenuScreen
## Permanent upgrades, paid with the gold brought home from the runs.

const CELL := Vector2(342, 178)

var _gold: Label
var _cells: Dictionary = {}     ## id -> {value, pips, buy, box}


func heading() -> String:
	return "능력 강화"


func backdrop_chapter() -> int:
	return 4


func compose() -> void:
	_gold = text("", Vector2(0, 96), Vector2(720, 38), 28, Ui.GOLD, Ui.HEAVY)
	var i := 0
	for id: String in Db.UPGRADES:
		var cell := _cell(id)
		cell.position = Vector2(12 + (i % 2) * 354, 146 + (i / 2) * 186)
		stage.add_child(cell)
		i += 1
	_refresh()


func _cell(id: String) -> Control:
	var u: Dictionary = Db.UPGRADES[id]
	var box := Control.new()
	box.size = CELL
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var back := Ui.panel(0.7)
	Ui.full(back)
	box.add_child(back)
	var icon := Ui.picture(Art.tex(u.icon), Vector2(76, 76))
	icon.position = Vector2(18, 18)
	box.add_child(icon)
	var name_label := Ui.label(u.name, 25, Ui.PARCHMENT, Ui.HEAVY)
	var value := Ui.label("", 19, Ui.DIM.lightened(0.3))
	for entry: Array in [[name_label, 14.0, 32.0], [value, 45.0, 28.0]]:
		entry[0].horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		entry[0].position = Vector2(106, entry[1])
		entry[0].size = Vector2(224, entry[2])
		box.add_child(entry[0])
	var pips: Array = []
	for k in int(u.max):
		var pip := ColorRect.new()
		pip.position = Vector2(108 + k * 21, 82)
		pip.size = Vector2(16, 9)
		pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(pip)
		pips.append(pip)
	var buy := Ui.button("", Vector2(286, 60), 23, true)
	buy.position = Vector2(28, 103)
	buy.pressed.connect(_buy.bind(id))
	box.add_child(buy)
	_cells[id] = {box = box, value = value, pips = pips, buy = buy}
	return box


func _buy(id: String) -> void:
	if not Save.buy_upgrade(id):
		return
	Sfx.ui("levelup")
	var box: Control = _cells[id].box
	box.modulate = Color(1.7, 1.45, 1.05)
	box.create_tween().tween_property(box, "modulate", Color.WHITE, 0.35)
	_refresh()


func _refresh() -> void:
	_gold.text = "보유 금화 %s" % Ui.commas(Save.gold)
	for id: String in _cells:
		var u: Dictionary = Db.UPGRADES[id]
		var c: Dictionary = _cells[id]
		var level := Save.upgrade_level(id)
		var full: bool = level >= u.max
		c.value.text = u.get("label", "")
		if id != "revive":
			c.value.text += Db.upgrade_text(id, level)
			if not full:
				c.value.text += " → " + Db.upgrade_text(id, level + 1)
		if full:
			c.value.add_theme_color_override("font_color", Ui.GOLD)
		for k in c.pips.size():
			c.pips[k].color = Ui.GOLD if k < level else Color(0.34, 0.30, 0.28)
		c.buy.text = "최고 단계" if full else "금화 %s" % Ui.commas(Db.upgrade_cost(id, level))
		c.buy.set_enabled(Save.can_buy_upgrade(id))
