class_name GachaScreen
extends MenuScreen

var _stones: Label
var _pity: Label
var _one: OrnateButton
var _ten: OrnateButton
var _rng := RandomNumberGenerator.new()
var _results: Control


func heading() -> String:
	return "영혼의 부름"


func backdrop_chapter() -> int:
	return 5


func compose() -> void:
	_rng.randomize()
	var g: Dictionary = Db.GACHA
	_stones = text("", Vector2(430, 100), Vector2(270, 34), 26, Ui.VIOLET, Ui.HEAVY, HORIZONTAL_ALIGNMENT_RIGHT)
	var card := Ui.picture(Art.tex("cards/eclipse"), Vector2(400, 600))
	card.position = Vector2(160, 140)
	stage.add_child(card)
	var sway := card.create_tween().set_loops()
	sway.tween_property(card, "position:y", 130.0, 2.6).set_trans(Tween.TRANS_SINE)
	sway.tween_property(card, "position:y", 144.0, 2.6).set_trans(Tween.TRANS_SINE)
	text("전설  일식 군주", Vector2(0, 742), Vector2(720, 46), 36, Ui.GOLD, Ui.TITLE)

	var box := Ui.panel()
	box.position = Vector2(60, 800)
	box.size = Vector2(600, 210)
	stage.add_child(box)
	var rows := [
		["전설 · 일식 군주", "%d%%" % roundi(g.legend * 100), Ui.GOLD],
		["일반 스킨 카드", "%d%%" % roundi(g.skin * 100), Ui.PARCHMENT],
		["영혼석 %d~%d개" % [g.stone_min, g.stone_max], "%d%%" % roundi(g.stone * 100), Ui.VIOLET],
	]
	for i in rows.size():
		text(rows[i][0], Vector2(100, 816 + i * 38), Vector2(360, 36), 25, rows[i][2], Ui.BODY, HORIZONTAL_ALIGNMENT_LEFT)
		text(rows[i][1], Vector2(480, 816 + i * 38), Vector2(140, 36), 25, rows[i][2], Ui.HEAVY, HORIZONTAL_ALIGNMENT_RIGHT)
	text("이미 가진 스킨은 영혼석 %d개, 전설은 %s개로 바뀐다" % [g.dupe_skin, Ui.commas(g.dupe_legend)], Vector2(60, 932), Vector2(600, 28), 19, Ui.DIM.lightened(0.1))
	_pity = text("", Vector2(60, 962), Vector2(600, 34), 24, Ui.GOLD, Ui.HEAVY)

	_one = Ui.button("1회\n영혼석 %s" % Ui.commas(g.cost_one), Vector2(286, 116), 26)
	_one.position = Vector2(64, 1036)
	_one.pressed.connect(_pull.bind(1))
	stage.add_child(_one)
	_ten = Ui.button("10회\n영혼석 %s" % Ui.commas(g.cost_ten), Vector2(286, 116), 26, true)
	_ten.position = Vector2(370, 1036)
	_ten.pressed.connect(_pull.bind(10))
	stage.add_child(_ten)
	text("영혼석은 밤을 치르며 모을 수 있다", Vector2(0, 1172), Vector2(720, 30), 21, Ui.DIM)
	_refresh()


func _refresh() -> void:
	_stones.text = "영혼석 %s" % Ui.commas(Save.stones)
	_pity.text = "전설 확정까지 %d회" % Save.pity
	_one.set_enabled(Save.can_pull(1))
	_ten.set_enabled(Save.can_pull(10))


func _pull(times: int) -> void:
	if _results != null:
		return
	var got := Save.pull(times, _rng)
	if got.is_empty():
		return
	_refresh()
	_show_results(got)


func _show_results(got: Array) -> void:
	_results = Control.new()
	Ui.full(_results)
	var shade := ColorRect.new()
	shade.color = Color(0.015, 0.01, 0.02, 0.93)
	Ui.full(shade)
	_results.add_child(shade)
	add_child(_results)
	var board := Control.new()
	board.set_anchors_preset(Control.PRESET_CENTER)
	board.offset_left = -360
	board.offset_right = 360
	board.offset_top = -640
	board.offset_bottom = 640
	board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_results.add_child(board)

	var cards: Array = []
	var single := got.size() == 1
	var size_ := Vector2(330, 484) if single else Vector2(164, 242)
	for i in got.size():
		var c := GachaCard.new()
		c.build(got[i], size_)
		if single:
			c.position = Vector2(195, 330)
		else:
			# rows of 4, 4 and 2
			var row := i / 4
			var in_row := 4 if row < 2 else 2
			c.position = Vector2(360 - in_row * 86 + (i % 4) * 172 + 4, 190 + row * 268)
		board.add_child(c)
		cards.append(c)
		Ui.pop_in(c, i * 0.05)
	var done := Ui.button("확인", Vector2(300, 88), 30, true)
	done.position = Vector2(210, 1080)
	done.visible = false
	done.pressed.connect(func() -> void:
		_results.queue_free()
		_results = null)
	board.add_child(done)
	Sfx.ui("draw")
	await get_tree().create_timer(0.55 + got.size() * 0.05).timeout
	for i in cards.size():
		if got[i].kind == "legend":
			await _eclipse(board, got[i])
		cards[i].flip()
		Sfx.ui("flip")
		await get_tree().create_timer(0.5 if single else 0.16).timeout
	done.visible = true
	Ui.pop_in(done)


## The sun goes out, then the legendary card fills the screen.
func _eclipse(board: Control, result: Dictionary) -> void:
	var show := EclipseReveal.new()
	Ui.full(show)
	_results.add_child(show)
	Sfx.ui("eclipse")
	await show.play(result)
	show.queue_free()
