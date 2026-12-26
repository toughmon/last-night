class_name ResultScreen
extends MenuScreen

signal retry_pressed
signal open_pressed(screen: String)

var result: Dictionary


func heading() -> String:
	return ""


func backdrop_chapter() -> int:
	return result.chapter


func compose() -> void:
	stage.get_child(1).visible = false      # no back button here
	var won: bool = result.cleared
	text("새벽이 밝았다" if won else "밤에 스러지다", Vector2(0, 40), Vector2(720, 90), 68, Ui.GOLD if won else Ui.CRIMSON.lightened(0.15), Ui.TITLE)
	text("다섯 수호자가 모두 잠들었다" if won else "%s, %s" % [Db.CHAPTERS[result.chapter].place, Db.CHAPTERS[result.chapter].name], Vector2(0, 134), Vector2(720, 36), 26, Ui.DIM.lightened(0.2))

	var stats := Ui.panel()
	stats.position = Vector2(50, 186)
	stats.size = Vector2(620, 280)
	stage.add_child(stats)
	var lines := [["생존 시간", Ui.clock(result.time)], ["처치", Ui.commas(result.kills)], ["레벨", str(result.level)], ["획득한 영혼석", "+" + Ui.commas(result.stones)], ["획득한 금화", "+" + Ui.commas(result.gold)]]
	for i in lines.size():
		text(lines[i][0], Vector2(96, 200 + i * 50), Vector2(260, 46), 26, Ui.DIM.lightened(0.2), Ui.BODY, HORIZONTAL_ALIGNMENT_LEFT)
		text(lines[i][1], Vector2(364, 200 + i * 50), Vector2(260, 46), 29, [Ui.PARCHMENT, Ui.PARCHMENT, Ui.PARCHMENT, Ui.VIOLET, Ui.GOLD][i], Ui.HEAVY, HORIZONTAL_ALIGNMENT_RIGHT)

	var box := Ui.panel()
	box.position = Vector2(50, 484)
	box.size = Vector2(620, 514)
	stage.add_child(box)
	text("무기별 피해", Vector2(0, 500), Vector2(720, 36), 25, Ui.GOLD, Ui.HEAVY)
	var ids: Array = result.weapons.keys() + ["melee"]
	ids.sort_custom(func(a: String, b: String) -> bool: return result.damage.get(a, 0.0) > result.damage.get(b, 0.0))
	var top: float = maxf(1.0, result.damage.get(ids[0], 0.0))
	for i in ids.size():
		var y := 546.0 + i * 74.0
		var icon := Ui.picture(Art.tex(Db.MELEE.icon) if ids[i] == "melee" else Db.weapon_icon(ids[i], result.weapons[ids[i]]), Vector2(64, 68))
		icon.position = Vector2(82, y)
		stage.add_child(icon)
		var amount: float = result.damage.get(ids[i], 0.0)
		text(Db.MELEE.name if ids[i] == "melee" else Db.weapon_name(ids[i], result.weapons[ids[i]]), Vector2(170, y + 2), Vector2(300, 36), 24, Ui.PARCHMENT, Ui.HEAVY, HORIZONTAL_ALIGNMENT_LEFT)
		text(Ui.commas(roundi(amount)), Vector2(440, y + 2), Vector2(190, 36), 24, Ui.PARCHMENT, Ui.BODY, HORIZONTAL_ALIGNMENT_RIGHT)
		var track := ColorRect.new()
		track.color = Color(0.06, 0.045, 0.05)
		track.position = Vector2(170, y + 44)
		track.size = Vector2(460, 14)
		stage.add_child(track)
		var fill := ColorRect.new()
		fill.color = Color(0.58, 0.15, 0.13)
		fill.position = track.position + Vector2(2, 2)
		fill.size = Vector2(0, 10)
		stage.add_child(fill)
		fill.create_tween().tween_property(fill, "size:x", 456.0 * amount / top, 0.6).set_delay(0.2 + i * 0.08).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	var again := Ui.button("다시 밤으로", Vector2(400, 98), 33, true)
	again.position = Vector2(160, 1024)
	again.pressed.connect(retry_pressed.emit)
	stage.add_child(again)
	var grow := Ui.upgrade_button(Vector2(300, 82), 27)
	grow.position = Vector2(50, 1140)
	grow.pressed.connect(open_pressed.emit.bind("upgrades"))
	stage.add_child(grow)
	var home := Ui.button("처음으로", Vector2(300, 82), 27)
	home.position = Vector2(370, 1140)
	home.pressed.connect(closed.emit)
	stage.add_child(home)
