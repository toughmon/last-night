class_name TitleScreen
extends Control

signal start_pressed
signal open_pressed(screen: String)

var _stones: Label
var _gold: Label
var _hero: TextureRect


func _ready() -> void:
	Ui.full(self)
	add_child(Ui.backdrop(1, 0.42))
	var stage := Control.new()
	stage.set_anchors_preset(Control.PRESET_CENTER)
	stage.offset_left = -360
	stage.offset_right = 360
	stage.offset_top = -640
	stage.offset_bottom = 640
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stage)

	# the fallen knight looms behind the hero
	var foe := Ui.picture(Art.tex("boss/ch1/awakened"), Vector2(760, 800))
	foe.position = Vector2(-20, 170)
	foe.modulate = Color(0.34, 0.27, 0.36, 0.95)
	stage.add_child(foe)
	var breathe := foe.create_tween().set_loops()
	breathe.tween_property(foe, "position:y", 160.0, 3.2).set_trans(Tween.TRANS_SINE)
	breathe.tween_property(foe, "position:y", 176.0, 3.2).set_trans(Tween.TRANS_SINE)
	_hero = Ui.picture(null, Vector2(470, 500))
	_hero.position = Vector2(125, 396)
	stage.add_child(_hero)
	var fade := TextureRect.new()
	var g := Gradient.new()
	g.colors = [Color(0.03, 0.02, 0.035, 0.0), Color(0.03, 0.02, 0.035, 0.96)]
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_to = Vector2(0, 1)
	fade.texture = gt
	fade.position = Vector2(-1200, 760)
	fade.size = Vector2(3120, 520)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(fade)
	var floor_dark := ColorRect.new()      # tall phones show more below the stage
	floor_dark.color = g.colors[1]
	floor_dark.position = Vector2(-1200, 1280)
	floor_dark.size = Vector2(3120, 1200)
	floor_dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(floor_dark)

	var sub := Ui.label("최후의 밤", 40, Ui.CRIMSON.lightened(0.18), Ui.TITLE)
	sub.position = Vector2(0, 176)
	sub.size = Vector2(720, 50)
	stage.add_child(sub)
	var title := Ui.label("어둠의 성당", 104, Ui.PARCHMENT, Ui.TITLE)
	title.add_theme_constant_override("outline_size", 16)
	title.position = Vector2(0, 58)
	title.size = Vector2(720, 120)
	stage.add_child(title)

	_stones = Ui.label("", 26, Ui.VIOLET, Ui.HEAVY)
	_stones.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_stones.position = Vector2(480, 16)
	_stones.size = Vector2(220, 36)
	stage.add_child(_stones)
	_gold = Ui.label("", 26, Ui.GOLD, Ui.HEAVY)
	_gold.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_gold.position = Vector2(20, 16)
	_gold.size = Vector2(320, 36)
	stage.add_child(_gold)

	var start := Ui.button("밤으로 들어간다", Vector2(460, 104), 36, true)
	start.position = Vector2(130, 872)
	start.pressed.connect(start_pressed.emit)
	stage.add_child(start)
	var grow := Ui.upgrade_button(Vector2(460, 80), 29)
	grow.position = Vector2(130, 984)
	grow.pressed.connect(open_pressed.emit.bind("upgrades"))
	stage.add_child(grow)
	var specs := [["스킨", "skins", Vector2(130, 1072)], ["뽑기", "gacha", Vector2(366, 1072)], ["진화 도감", "codex", Vector2(130, 1152)], ["설정", "settings", Vector2(366, 1152)]]
	for s: Array in specs:
		var b := Ui.button(s[0], Vector2(224, 74), 26)
		b.position = s[2]
		b.pressed.connect(func() -> void: open_pressed.emit(s[1]))
		stage.add_child(b)
	if int(Save.best.chapter) > 0:
		var record := "최고 기록  %s · 처치 %s" % [Db.CHAPTERS[int(Save.best.chapter)].name, Ui.commas(int(Save.best.kills))]
		if int(Save.best.clears) > 0:
			record = "새벽을 본 횟수 %d · 최다 처치 %s" % [int(Save.best.clears), Ui.commas(int(Save.best.kills))]
		var r := Ui.label(record, 21, Ui.DIM)
		r.position = Vector2(0, 1236)
		r.size = Vector2(720, 30)
		stage.add_child(r)
	Save.changed.connect(_refresh)
	_refresh()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		get_tree().quit()


func _refresh() -> void:
	_stones.text = "영혼석 %s" % Ui.commas(Save.stones)
	_gold.text = "금화 %s" % Ui.commas(Save.gold)
	_hero.texture = Art.tex("portrait/" + Save.skin)
